import XCTest
@testable import AdCore

final class KakaoTalkModuleTests: XCTestCase {
    private var root: URL!
    private var app: URL!
    private var layout: URL!
    private var backups: URL!
    private var module: KakaoTalkModule!
    private var spec: LayoutSpec!
    private var original: Data!
    private var patched: Data!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        app = root.appendingPathComponent("KakaoTalk.app")
        backups = root.appendingPathComponent("Backups")
        layout = app.appendingPathComponent("Contents/Resources/FSMainViewController.nib")
        try FileManager.default.createDirectory(at: layout.deletingLastPathComponent(), withIntermediateDirectories: true)
        try writeInfo(build: "2010")
        original = Data([19, 0, 0, 0, 185, 0, 4, 131, 0, 4])
        patched = Data([8, 0, 0, 0, 185, 0, 3, 131, 0, 3])
        spec = LayoutSpec(version: "26.10.0", build: "2010", offset: 0,
                          original: original.digest, patched: patched.digest)
        module = KakaoTalkModule(appURL: app, backupRoot: backups, catalog: [spec])
        try original.write(to: layout)
    }

    override func tearDownWithError() throws {
        if let root { try FileManager.default.removeItem(at: root) }
    }

    private func writeInfo(build: String) throws {
        let plist = ["CFBundleIdentifier": "com.kakao.KakaoTalkMac",
                     "CFBundleShortVersionString": "26.10.0", "CFBundleVersion": build]
        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0)
        try data.write(to: app.appendingPathComponent("Contents/Info.plist"))
    }

    func testApplyRestoreAndRepeatedOperations() throws {
        XCTAssertEqual(module.inspect().state, .ready)
        try module.setEnabled(true)
        try module.setEnabled(true)
        XCTAssertEqual(module.inspect().state, .applied)
        XCTAssertEqual(try Data(contentsOf: layout), patched)
        try module.setEnabled(false)
        try module.setEnabled(false)
        XCTAssertEqual(try Data(contentsOf: layout), original)
        XCTAssertEqual(module.inspect().state, .ready)
    }

    func testUpdateAndUnknownChangesPreserved() throws {
        try module.setEnabled(true)
        try writeInfo(build: "9999")
        XCTAssertEqual(module.inspect().state, .unsupported)
        XCTAssertThrowsError(try module.setEnabled(false))
        XCTAssertEqual(try Data(contentsOf: layout), patched)
        try writeInfo(build: "2010")
        let unknown = Data([0, 1, 2])
        try unknown.write(to: layout)
        XCTAssertEqual(module.inspect().state, .unsupported)
        XCTAssertThrowsError(try module.setEnabled(false))
        XCTAssertEqual(try Data(contentsOf: layout), unknown)
    }

    func testMissingAndPartiallyModifiedLayoutCanBeRestored() throws {
        try module.setEnabled(true)
        try FileManager.default.removeItem(at: layout)
        XCTAssertEqual(module.inspect().state, .recoverable)
        XCTAssertThrowsError(try module.setEnabled(true))
        try module.setEnabled(false)
        var partial: Data = original
        partial[6] = 3
        try partial.write(to: layout)
        XCTAssertEqual(module.inspect().state, .recoverable)
        try module.setEnabled(false)
        XCTAssertEqual(try Data(contentsOf: layout), original)
    }

    func testExistingPatchCanBeReversedUsingVerifiedOriginalDigest() throws {
        try patched.write(to: layout)
        try module.setEnabled(false)
        XCTAssertEqual(try Data(contentsOf: layout), original)
    }

    func testRejectsCorruptBackupAndSymbolicLink() throws {
        try module.setEnabled(true)
        let backup = backups.appendingPathComponent(spec.original + ".nib")
        try Data([0]).write(to: backup)
        XCTAssertThrowsError(try module.setEnabled(false))
        XCTAssertEqual(try Data(contentsOf: layout), patched)
        try FileManager.default.removeItem(at: layout)
        try FileManager.default.createSymbolicLink(at: layout, withDestinationURL: backup)
        XCTAssertEqual(module.inspect().state, .unreadable)
        XCTAssertThrowsError(try module.setEnabled(false))
        XCTAssertEqual(try Data(contentsOf: backup), Data([0]))
    }

    func testInstalledLayoutOnTemporaryCopy() throws {
        let source = URL(fileURLWithPath: "/Applications/KakaoTalk.app/Contents")
        let installed = source.appendingPathComponent("Resources/FSMainViewController.nib")
        guard let bytes = try? Data(contentsOf: installed),
              let supported = LayoutSpec.supported.first(where: { $0.original == bytes.digest || $0.patched == bytes.digest }) else {
            throw XCTSkip("A supported KakaoTalk layout is required for this optional integration test.")
        }
        try bytes.write(to: layout)
        try Data(contentsOf: source.appendingPathComponent("Info.plist"))
            .write(to: app.appendingPathComponent("Contents/Info.plist"))
        let copy = KakaoTalkModule(appURL: app, backupRoot: backups)
        if bytes.digest == supported.patched { try copy.setEnabled(false) }
        XCTAssertEqual(copy.inspect().state, .ready)
        XCTAssertEqual(try Data(contentsOf: layout).digest, supported.original)
        try copy.setEnabled(true)
        XCTAssertEqual(try Data(contentsOf: layout).digest, supported.patched)
        XCTAssertEqual(copy.inspect().state, .applied)
        try copy.setEnabled(bytes.digest == supported.patched)
        XCTAssertEqual(try Data(contentsOf: layout), bytes)
    }
}
