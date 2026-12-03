import SwiftData

/// Creates the database: on disk for the app, in memory for tests.
enum SessionDatabase {
    static func makeContainer(inMemory: Bool) throws -> ModelContainer {
        let configuration = inMemory
            ? ModelConfiguration(isStoredInMemoryOnly: true)
            : ModelConfiguration("Tempo")
        return try ModelContainer(for: Session.self, configurations: configuration)
    }
}
