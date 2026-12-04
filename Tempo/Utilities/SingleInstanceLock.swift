import Foundation

/// Makes sure only one copy of Tempo tracks at a time, so two copies never
/// write to the same database. The lock lives as long as this object (or the
/// process: the system releases it even if Tempo is killed).
final class SingleInstanceLock {
    enum LockError: Error, Equatable {
        case alreadyLocked
        case cannotOpen(errno: Int32)
    }

    private let fileDescriptor: Int32

    init(url: URL) throws {
        let fd = open(url.path, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0 else {
            throw LockError.cannotOpen(errno: errno)
        }
        guard flock(fd, LOCK_EX | LOCK_NB) == 0 else {
            close(fd)
            throw LockError.alreadyLocked
        }
        fileDescriptor = fd
    }

    deinit {
        close(fileDescriptor)
    }

    /// Next to the database, in Tempo's Application Support folder.
    static var defaultURL: URL {
        let folder = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder.appending(path: "Tempo.lock")
    }
}
