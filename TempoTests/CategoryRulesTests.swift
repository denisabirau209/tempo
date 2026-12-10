import Foundation
import SwiftData
import Testing
@testable import Tempo

@MainActor
struct CategoryRulesTests {
    let container: ModelContainer
    let rules: CategoryRules

    init() throws {
        container = try SessionDatabase.makeContainer(inMemory: true)
        rules = CategoryRules(context: ModelContext(container))
    }

    @Test func firstLaunchCreatesTheDefaultRules() {
        rules.addMissingDefaults()

        #expect(rules.category(for: "com.jetbrains.CLion") == .university)
        #expect(rules.category(for: "com.jetbrains.pycharm") == .university)
        #expect(rules.category(for: "com.figma.Desktop") == .design)
        #expect(rules.category(for: "com.canva.affinity") == .design)
        #expect(rules.category(for: "com.seriflabs.affinitydesigner2") == .design)
        #expect(rules.category(for: "com.adobe.illustrator") == .design)
        #expect(rules.category(for: "com.apple.dt.Xcode") == .coding)
        #expect(rules.category(for: "com.apple.Terminal") == .coding)
        #expect(rules.category(for: "com.utmapp.UTM") == .coding)
        #expect(rules.category(for: "com.microsoft.teams2") == .university)
        #expect(rules.category(for: "net.whatsapp.WhatsApp") == .socials)
        #expect(rules.all() == CategoryRules.defaults)
    }

    /// A database created before a default was added (Xcode and Terminal came
    /// after the first version) gets the new defaults on the next launch.
    @Test func newDefaultsReachAnExistingDatabase() {
        rules.assign(.university, to: "com.jetbrains.CLion")
        rules.assign(.personal, to: "com.figma.Desktop")

        rules.addMissingDefaults()
        #expect(rules.category(for: "com.apple.dt.Xcode") == .coding)
        #expect(rules.category(for: "com.apple.Terminal") == .coding)
        // Rules that were already there stay as they are.
        #expect(rules.category(for: "com.figma.Desktop") == .personal)
        #expect(rules.all().count == CategoryRules.defaults.count)
    }

    @Test func appTakenOutOfItsDefaultStaysOut() {
        rules.addMissingDefaults()
        rules.assign(.uncategorized, to: "com.apple.Terminal")

        rules.addMissingDefaults()
        #expect(rules.category(for: "com.apple.Terminal") == .uncategorized)
    }

    @Test func appWithoutARuleIsUncategorized() {
        rules.addMissingDefaults()
        #expect(rules.category(for: "com.apple.Safari") == .uncategorized)
    }

    @Test func noRulesMeansEverythingIsUncategorized() {
        #expect(rules.all().isEmpty)
        #expect(rules.category(for: "com.jetbrains.CLion") == .uncategorized)
    }

    @Test func defaultsDoNotOverwriteLaterChanges() {
        rules.addMissingDefaults()
        rules.assign(.personal, to: "com.figma.Desktop")

        // The next launch.
        rules.addMissingDefaults()
        #expect(rules.category(for: "com.figma.Desktop") == .personal)
        #expect(rules.all().count == CategoryRules.defaults.count)
    }

    @Test func assigningAddsOrReplacesARule() {
        rules.assign(.personal, to: "com.apple.Safari")
        rules.assign(.university, to: "com.apple.Safari")
        #expect(rules.all() == ["com.apple.Safari": .university])
    }

    @Test func rulesAreSavedInTheDatabase() throws {
        rules.addMissingDefaults()
        // A fresh context only sees what was actually saved.
        let saved = try ModelContext(container).fetch(FetchDescriptor<CategoryRule>())
        #expect(saved.count == CategoryRules.defaults.count)
    }

    @Test func unknownStoredCategoryCountsAsUncategorized() {
        let rule = CategoryRule(bundleID: "com.example.app", category: .design)
        rule.categoryID = "something-removed"
        #expect(rule.category == .uncategorized)
    }

    /// The database from earlier versions had only sessions. Opening it with the
    /// new list of models must keep them and add room for the rules.
    @Test func databaseFromBeforeCategoriesKeepsItsSessions() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "TempoMigrationTest-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let configuration = ModelConfiguration(url: folder.appending(path: "Test.store"))

        do {
            let old = try ModelContainer(for: Session.self, configurations: configuration)
            let context = ModelContext(old)
            context.insert(Session(appName: "CLion", bundleID: "com.jetbrains.CLion", start: time(10), end: time(11)))
            try context.save()
        }

        let new = try ModelContainer(for: Schema(SessionDatabase.models), configurations: configuration)
        let context = ModelContext(new)
        #expect(try context.fetch(FetchDescriptor<Session>()).map(\.appName) == ["CLion"])

        let newRules = CategoryRules(context: context)
        newRules.addMissingDefaults()
        #expect(newRules.category(for: "com.jetbrains.CLion") == .university)
    }
}
