import Darwin
import Foundation

/// Both sides of RENAME_SWAP must be siblings for a read-only, root-owned original.
struct BundleExchange {
    let app: URL
    let backup: URL
    var retire: (URL) throws -> Void = { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }

    func install(staged: URL, verifyOriginal: (URL) throws -> Void,
                 verifyReplacement: (URL) throws -> Void) throws {
        try verifyOriginal(app)
        try verifyReplacement(staged)
        try move(staged, backup, flags: RENAME_EXCL)
        do {
            try exchange(current: verifyOriginal, incoming: verifyReplacement)
        } catch {
            // Never move an unrecognized item into the staging directory.
            if (try? verifyReplacement(backup)) != nil {
                try move(backup, staged, flags: RENAME_EXCL)
            }
            throw error
        }
    }

    func restore(verifyOriginal: (URL) throws -> Void, verifyReplacement: (URL) throws -> Void) throws {
        try exchange(current: verifyReplacement, incoming: verifyOriginal)
        // Only the verified, generated copy is retired. Preserve any unrelated item.
        try verifyReplacement(backup)
        try retire(backup)
    }

    private func exchange(current: (URL) throws -> Void, incoming: (URL) throws -> Void) throws {
        try current(app)
        try incoming(backup)
        try move(app, backup, flags: RENAME_SWAP)
        do {
            try current(backup)
            try incoming(app)
        } catch {
            do { try move(app, backup, flags: RENAME_SWAP) }
            catch { throw LayoutError.rollback }
            throw error
        }
    }

    private func move(_ from: URL, _ to: URL, flags: Int32) throws {
        guard renamex_np(from.path, to.path, UInt32(flags)) == 0 else {
            switch errno {
            case EPERM, EACCES: throw LayoutError.permission
            case EEXIST: throw LayoutError.conflict
            default: throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
            }
        }
    }
}
