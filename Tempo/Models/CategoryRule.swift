import Foundation
import SwiftData

/// "This app counts towards this category". Persisted with SwiftData, so the
/// rules can later be edited from Settings.
@Model
final class CategoryRule {
    @Attribute(.unique) var bundleID: String
    /// Stored as text (`AppCategory.rawValue`): SwiftData predicates can't compare enums.
    var categoryID: String

    init(bundleID: String, category: AppCategory) {
        self.bundleID = bundleID
        self.categoryID = category.rawValue
    }

    /// A rule whose stored text is no longer a category counts as Uncategorized.
    var category: AppCategory {
        get { AppCategory(rawValue: categoryID) ?? .uncategorized }
        set { categoryID = newValue.rawValue }
    }
}
