/// What an app's time counts towards.
enum AppCategory: String, CaseIterable, Codable {
    // The raw values are what the database stores: don't rename them.
    case university
    case design
    case coding
    case socials
    case personal
    /// Any app without a rule.
    case uncategorized

    var name: String {
        switch self {
        case .university: "University"
        case .design: "Design"
        case .coding: "Coding"
        case .socials: "Socials"
        case .personal: "Personal"
        case .uncategorized: "Uncategorized"
        }
    }
}
