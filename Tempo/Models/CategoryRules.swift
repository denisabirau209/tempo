import Foundation
import SwiftData

/// Reads and changes the "bundle ID → category" rules in the database.
final class CategoryRules {
    /// Added to the database for every app that has no rule yet.
    static let defaults: [String: AppCategory] = [
        "com.jetbrains.CLion": .university,
        "com.jetbrains.pycharm": .university, // PyCharm (Professional and the unified edition)
        "com.jetbrains.pycharm.ce": .university, // PyCharm Community
        "com.microsoft.teams2": .university, // Microsoft Teams (the current app)
        "com.microsoft.teams": .university, // Microsoft Teams classic
        "com.figma.Desktop": .design,
        "com.canva.affinity": .design, // Affinity (the 2025 app that replaced Designer, Photo and Publisher)
        "com.seriflabs.affinitydesigner2": .design, // Affinity Designer 2
        "com.seriflabs.affinitydesigner": .design, // Affinity Designer 1
        "com.adobe.illustrator": .design,
        "com.apple.dt.Xcode": .coding,
        "com.apple.Terminal": .coding,
        "com.utmapp.UTM": .coding,
        "net.whatsapp.WhatsApp": .socials,
    ]

    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    /// Adds the default rule of every app that has no rule yet: all of them on
    /// the first launch, and defaults added in later versions after that.
    /// A rule that exists is never changed. To take an app out of its default
    /// category, assign it `.uncategorized` instead of deleting its rule,
    /// or the default comes back on the next launch.
    func addMissingDefaults() {
        let existing = all()
        let missing = Self.defaults.filter { existing[$0.key] == nil }
        guard !missing.isEmpty else { return }
        for (bundleID, category) in missing {
            context.insert(CategoryRule(bundleID: bundleID, category: category))
        }
        save()
    }

    /// Every rule, as bundle ID → category.
    func all() -> [String: AppCategory] {
        do {
            let rules = try context.fetch(FetchDescriptor<CategoryRule>())
            return Dictionary(rules.map { ($0.bundleID, $0.category) }, uniquingKeysWith: { first, _ in first })
        } catch {
            print("[Tempo] Failed to read category rules: \(error)")
            return [:]
        }
    }

    func category(for bundleID: String) -> AppCategory {
        all()[bundleID] ?? .uncategorized
    }

    /// Puts an app in a category, replacing its earlier rule if it had one.
    func assign(_ category: AppCategory, to bundleID: String) {
        let existing = try? context.fetch(FetchDescriptor<CategoryRule>(
            predicate: #Predicate { $0.bundleID == bundleID }))
        if let rule = existing?.first {
            rule.category = category
        } else {
            context.insert(CategoryRule(bundleID: bundleID, category: category))
        }
        save()
    }

    private func save() {
        do {
            try context.save()
        } catch {
            print("[Tempo] Failed to save category rules: \(error)")
        }
    }
}
