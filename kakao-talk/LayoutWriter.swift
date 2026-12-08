import AppKit
import Foundation

public enum LayoutError: LocalizedError {
    case unsafe, changed, backup, permission, rollback, conflict, launch, running

    public var requiresAppManagement: Bool {
        if case .permission = self { return true }
        return false
    }

    public var errorDescription: String? {
        switch self {
        case .unsafe: return "지원 버전과 카카오톡 설치 파일을 확인해 주세요."
        case .changed: return "카카오톡 파일이 변경되었습니다. 다시 검사해 주세요."
        case .backup: return "원본 백업을 확인할 수 없습니다. 백업 파일과 저장 공간을 확인해 주세요."
        case .permission: return "Ad Zero에서 카카오톡을 변경할 수 없어요. 앱 관리에서 Ad Zero를 허용하고 응용 프로그램 폴더의 쓰기 권한을 확인해 주세요."
        case .rollback: return "복구에 실패했습니다. 원본 백업과 카카오톡 설치 상태를 확인해 주세요."
        case .conflict: return "같은 버전의 백업이 이미 있어요. 원본을 확인한 뒤 다시 시도해 주세요."
        case .launch: return "카카오톡 복사본의 실행을 확인할 수 없어 작업을 중단했어요."
        case .running: return "카카오톡이 실행 중입니다. 종료한 뒤 다시 시도해 주세요."
        }
    }
}

enum LayoutWriter {
    static let systemApp = URL(fileURLWithPath: "/Applications/KakaoTalk.app")
    private static let manager = FileManager.default

    static func replace(_ file: URL, in app: URL, old: Data?, new: Data,
                        info: Data, spec: LayoutSpec) throws {
        do {
            if app.path == systemApp.path {
                let backup = app.deletingLastPathComponent()
                    .appendingPathComponent(".AdZero-KakaoTalk-\(spec.build).backup")
                let exchange = BundleExchange(app: app, backup: backup)
                if new.digest == spec.original && manager.fileExists(atPath: backup.path) {
                    try requireStopped()
                    try exchange.restore(
                        verifyOriginal: { try verify($0, info: info, layout: new, original: true) },
                        verifyReplacement: { try verify($0, info: info, layout: old, original: false) }
                    )
                    return
                }
                if try owner(app) == 0 {
                    guard let old, old.digest == spec.original, new.digest == spec.patched else {
                        throw LayoutError.unsafe
                    }
                    try installCopy(exchange, info: info, old: old, new: new)
                    return
                }
            }
            try new.write(to: file, options: .atomic)
        } catch let error as CocoaError where error.code == .fileWriteNoPermission {
            throw LayoutError.permission
        }
    }

    private static func installCopy(_ exchange: BundleExchange, info: Data, old: Data, new: Data) throws {
        guard !manager.fileExists(atPath: exchange.backup.path) else { throw LayoutError.conflict }
        try requireStopped()
        try verify(exchange.app, info: info, layout: old, original: true)
        let folder = manager.temporaryDirectory.appendingPathComponent("AdZero-\(UUID().uuidString)")
        try manager.createDirectory(at: folder, withIntermediateDirectories: false,
                                    attributes: [.posixPermissions: 0o700])
        let copy = folder.appendingPathComponent("KakaoTalk.app")
        defer {
            if !running().contains(where: { $0.bundleURL?.path == copy.path }) {
                try? manager.removeItem(at: folder)
            }
        }
        try manager.copyItem(at: exchange.app, to: copy)
        try verifySignature(copy)
        // Confirm that the intact App Store copy can start before changing its layout.
        try checkLaunch(copy)
        try verify(copy, info: info, layout: old, original: false)
        try new.write(to: copy.appendingPathComponent("Contents/Resources/FSMainViewController.nib"), options: .atomic)
        try requireStopped()
        try exchange.install(staged: copy, verifyOriginal: {
            try verify($0, info: info, layout: old, original: true)
        }, verifyReplacement: {
            try verify($0, info: info, layout: new, original: false)
        })
    }

    private static func owner(_ url: URL) throws -> uid_t {
        var statInfo = stat()
        guard lstat(url.path, &statInfo) == 0, statInfo.st_mode & S_IFMT == S_IFDIR else {
            throw LayoutError.unsafe
        }
        return statInfo.st_uid
    }

    private static func verify(_ url: URL, info: Data, layout: Data?, original: Bool) throws {
        let contents = url.appendingPathComponent("Contents")
        let resources = contents.appendingPathComponent("Resources")
        let nib = resources.appendingPathComponent("FSMainViewController.nib")
        for folder in [url, contents, resources] {
            guard try owner(folder) == (original ? 0 : getuid()) else { throw LayoutError.unsafe }
        }
        guard try Data(contentsOf: contents.appendingPathComponent("Info.plist")) == info else {
            throw LayoutError.changed
        }
        if let layout {
            guard try nib.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false,
                  try Data(contentsOf: nib) == layout else { throw LayoutError.changed }
        } else if manager.fileExists(atPath: nib.path) {
            throw LayoutError.changed
        }
        if original { try verifySignature(url) }
    }

    private static func verifySignature(_ url: URL) throws {
        let check = Process()
        check.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        check.arguments = ["--verify", "--strict", "-R",
                           #"=anchor apple generic and identifier "com.kakao.KakaoTalkMac" and certificate leaf[field.1.2.840.113635.100.6.1.9] exists"#, url.path]
        try check.run()
        check.waitUntilExit()
        guard check.terminationStatus == 0 else { throw LayoutError.unsafe }
    }

    private static func running() -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: "com.kakao.KakaoTalkMac")
            .filter { !$0.isTerminated }
    }

    private static func requireStopped() throws {
        guard running().isEmpty else { throw LayoutError.running }
    }

    // AdModule writes run off the main actor. Let Launch Services perform normal validation.
    private static func checkLaunch(_ copy: URL) throws {
        try requireStopped()
        let launch = Process()
        launch.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        launch.arguments = ["-g", copy.path]
        try launch.run()
        launch.waitUntilExit()
        guard launch.terminationStatus == 0 else { throw LayoutError.launch }
        for _ in 0..<100 {
            if let process = running().first(where: { $0.bundleURL?.resolvingSymlinksInPath().path == copy.resolvingSymlinksInPath().path }),
               process.isFinishedLaunching {
                guard process.terminate() else { throw LayoutError.running }
                for _ in 0..<60 where !process.isTerminated { Thread.sleep(forTimeInterval: 0.2) }
                try requireStopped()
                return
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
        throw LayoutError.launch
    }
}
