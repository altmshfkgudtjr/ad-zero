import CryptoKit
import Darwin
import Foundation

extension Data {
    var digest: String {
        SHA256.hash(data: self).map { String(format: "%02x", $0) }.joined()
    }
}

// Layout constraints and known digests from UbiClaw/talk-zero (MIT).
struct LayoutSpec {
    let version: String
    let build: String
    let offset: Int
    let original: String
    let patched: String

    static let supported = [
        LayoutSpec(version: "26.9.0", build: "2006", offset: 16623,
                   original: "21842c678fde4ce88583ad7c3b42863e7ac91daba7b5f6d106b06714020257be",
                   patched: "5b390fa1f15830ca2d32f332aa38c8f50f2551f6b761d71d2bc8a07c7d16e4c5"),
        LayoutSpec(version: "26.10.0", build: "2010", offset: 16683,
                   original: "06bc6a9d67960a1933b6098094c39b56596e3c41afe41531bb50c03d1ee1eabe",
                   patched: "91472299031e71b6e5715cbda2000fe2cb28c84e9c9d19839299cdf45c663499")
    ]

    func transform(_ data: Data, enabled: Bool) throws -> Data {
        guard data.count > offset + 9 else { throw LayoutError.unsafe }
        var bytes = data
        bytes[offset] = enabled ? 8 : 19
        bytes[offset + 6] = enabled ? 3 : 4
        bytes[offset + 9] = enabled ? 3 : 4
        guard bytes.digest == (enabled ? patched : original) else { throw LayoutError.unsafe }
        return bytes
    }
}

public struct KakaoTalkModule: AdModule {
    public let id = "com.kakao.KakaoTalkMac"
    public let name = "카카오톡"
    public let appURL: URL
    private let backupRoot: URL
    private let catalog: [LayoutSpec]

    public init() {
        let userApp = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/KakaoTalk.app")
        let system = LayoutWriter.systemApp
        let location = FileManager.default.fileExists(atPath: system.path) ? system : userApp
        let support = URL.applicationSupportDirectory.appendingPathComponent("Ad Zero/Backups/com.kakao.KakaoTalkMac")
        self.init(appURL: location, backupRoot: support)
    }

    public init(appURL: URL, backupRoot: URL) {
        self.init(appURL: appURL, backupRoot: backupRoot, catalog: LayoutSpec.supported)
    }

    init(appURL: URL, backupRoot: URL, catalog: [LayoutSpec]) {
        self.appURL = appURL
        self.backupRoot = backupRoot
        self.catalog = catalog
    }

    private var contents: URL { appURL.appendingPathComponent("Contents") }
    private var resources: URL { contents.appendingPathComponent("Resources") }
    private var layout: URL { resources.appendingPathComponent("FSMainViewController.nib") }

    private struct Installation: Equatable {
        let info: Data
        let version: String
        let build: String
        let data: Data?
    }

    private func readInstallation() throws -> Installation {
        for directory in [appURL, contents, resources] {
            guard try fileType(directory) == S_IFDIR else { throw LayoutError.unsafe }
        }
        let infoURL = contents.appendingPathComponent("Info.plist")
        guard try fileType(infoURL) == S_IFREG else { throw LayoutError.unsafe }
        let info = try Data(contentsOf: infoURL)
        guard let plist = try PropertyListSerialization.propertyList(from: info, format: nil) as? [String: Any],
              plist["CFBundleIdentifier"] as? String == id,
              let version = plist["CFBundleShortVersionString"] as? String,
              let build = plist["CFBundleVersion"] as? String else { throw LayoutError.unsafe }
        let type = try fileType(layout)
        guard type == nil || type == S_IFREG else { throw LayoutError.unsafe }
        return Installation(info: info, version: version, build: build, data: type == nil ? nil : try Data(contentsOf: layout))
    }

    private func specification(for app: Installation) -> LayoutSpec? {
        catalog.first { $0.version == app.version && $0.build == app.build }
    }

    public func inspect() -> AppSnapshot {
        do {
            if try fileType(appURL) == nil { return AppSnapshot(state: .missing, version: "") }
            let app = try readInstallation()
            return AppSnapshot(state: state(of: app), version: app.version)
        } catch {
            return AppSnapshot(state: .unreadable, version: "")
        }
    }

    private func state(of app: Installation) -> RemovalState {
        guard let spec = specification(for: app) else { return .unsupported }
        guard let data = app.data else { return backup(for: spec) == nil ? .unreadable : .recoverable }
        switch data.digest {
        case spec.original: return .ready
        case spec.patched: return .applied
        default:
            guard let original = backup(for: spec),
                  let patched = try? spec.transform(original, enabled: true),
                  data.count == original.count else { return .unsupported }
            // Only an interrupted write at the three known positions can be recovered.
            let recognized = data.indices.allSatisfy { data[$0] == original[$0] || data[$0] == patched[$0] }
            return recognized ? .recoverable : .unsupported
        }
    }

    private func backupURL(for spec: LayoutSpec) -> URL {
        backupRoot.appendingPathComponent(spec.original + ".nib")
    }

    private func backup(for spec: LayoutSpec) -> Data? {
        let url = backupURL(for: spec)
        guard (try? fileType(backupRoot)) == S_IFDIR, (try? fileType(url)) == S_IFREG,
              let data = try? Data(contentsOf: url), data.digest == spec.original else { return nil }
        return data
    }

    private func saveOriginal(_ app: Installation, spec: LayoutSpec) throws -> Data {
        if let saved = backup(for: spec) { return saved }
        let url = backupURL(for: spec)
        guard try fileType(url) == nil, let data = app.data else { throw LayoutError.backup }
        let original = data.digest == spec.original ? data : try spec.transform(data, enabled: false)
        try original.write(to: url, options: .atomic)
        guard backup(for: spec) == original else { throw LayoutError.backup }
        return original
    }

    public func setEnabled(_ enabled: Bool) throws {
        try FileManager.default.createDirectory(at: backupRoot, withIntermediateDirectories: true)
        guard try fileType(backupRoot) == S_IFDIR else { throw LayoutError.backup }
        let lock = backupRoot.appendingPathComponent(".lock")
        let fd = open(lock.path, O_CREAT | O_RDWR | O_NOFOLLOW | O_EXLOCK | O_NONBLOCK | O_CLOEXEC, 0o600)
        guard fd >= 0 else { throw LayoutError.backup }
        defer { close(fd) }

        let app = try readInstallation()
        guard let spec = specification(for: app) else { throw LayoutError.unsafe }
        let current = state(of: app)
        if current == (enabled ? .applied : .ready) { return }
        guard enabled ? current == .ready : (current == .applied || current == .recoverable) else {
            throw LayoutError.unsafe
        }
        let original = try saveOriginal(app, spec: spec)
        let next = enabled ? try spec.transform(original, enabled: true) : original
        guard try readInstallation() == app else { throw LayoutError.changed }
        try LayoutWriter.replace(layout, in: appURL, old: app.data, new: next, info: app.info, spec: spec)
        let result = try readInstallation()
        guard result.info == app.info else { throw LayoutError.changed }
        guard result.data != next else { return }
        if result.data == app.data { throw LayoutError.changed }
        guard state(of: result) == .recoverable else { throw LayoutError.rollback }
        try LayoutWriter.replace(layout, in: appURL, old: result.data, new: original, info: result.info, spec: spec)
        guard try readInstallation().data == original else { throw LayoutError.rollback }
        throw LayoutError.changed
    }

    private func fileType(_ url: URL) throws -> mode_t? {
        var attributes = stat()
        guard lstat(url.path, &attributes) == 0 else {
            if errno == ENOENT { return nil }
            throw LayoutError.unsafe
        }
        return attributes.st_mode & S_IFMT
    }
}
