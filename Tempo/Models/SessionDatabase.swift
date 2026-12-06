import SwiftData

/// Creates the database: on disk for the app, in memory for tests.
enum SessionDatabase {
    /// Everything stored in the database. Adding a model to an existing database
    /// only adds a table: SwiftData migrates it on its own and keeps the sessions.
    static let models: [any PersistentModel.Type] = [Session.self, CategoryRule.self]

    static func makeContainer(inMemory: Bool) throws -> ModelContainer {
        let configuration = inMemory
            ? ModelConfiguration(isStoredInMemoryOnly: true)
            : ModelConfiguration("Tempo")
        return try ModelContainer(for: Schema(models), configurations: configuration)
    }
}
