import XCTest
@testable import AdCore

final class AdministratorTests: XCTestCase {
    private let original = Data(repeating: 0x42, count: 20_891)
    private let replacement = Data(repeating: 0x63, count: 20_891)
    private let metadata = Data("fixture metadata".utf8)
    private let app = URL(fileURLWithPath: "/private/tmp")
        .appendingPathComponent("AdZeroTests-\(UUID().uuidString).app")
    private var resources: URL { app.appendingPathComponent("Contents/Resources") }
    private var layout: URL { resources.appendingPathComponent("FSMainViewController.nib") }
    private var info: URL { app.appendingPathComponent("Contents/Info.plist") }

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: false)
        try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)
        try metadata.write(to: info)
        try original.write(to: layout)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: app)
    }

    private func runReplacement(changeDuringStaging: Bool = false) throws -> Int32 {
        let production = LayoutWriter.replacementScript(old: original, new: replacement, info: metadata)
        let ownerCheck = #"test "$(stat -f %u "$dir")" = 0"#
        var script = production
            .replacingOccurrences(of: "/Applications/KakaoTalk.app", with: app.path)
            .replacingOccurrences(of: ownerCheck, with: #"test "$(stat -f %u "$dir")" = \#(getuid())"#)
            .replacingOccurrences(of: "/usr/bin/pgrep -x KakaoTalk", with: "/usr/bin/pgrep -x AdZeroTestDummy")
        if changeDuringStaging {
            // Simulate an update after the new file has been staged and before the second check.
            script = script.replacingOccurrences(of: #"chmod 644 "$stage""#,
                                                 with: #"chmod 644 "$stage"; printf updated > ../Info.plist"#)
        }
        let safe = production.contains(ownerCheck) && script.contains("cd -P " + resources.path)
            && !script.contains("/Applications/")
        let fixtureScript = try XCTUnwrap(safe ? script : nil, "Check the fixture path and ownership substitutions.")
        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        shell.arguments = ["-c", fixtureScript]
        shell.currentDirectoryURL = app
        try shell.run()
        shell.waitUntilExit()
        XCTAssertEqual(shell.terminationReason, .exit)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: resources.path), [layout.lastPathComponent])
        return shell.terminationStatus
    }

    func testVerifiedReplacement() throws {
        XCTAssertEqual(try runReplacement(), 0)
        XCTAssertEqual(try Data(contentsOf: layout), replacement)
        XCTAssertEqual(try Data(contentsOf: info), metadata)
    }

    func testRefusesChangedLayout() throws {
        let changed = Data("a different build".utf8)
        try changed.write(to: layout)
        XCTAssertEqual(try runReplacement(), 71)
        XCTAssertEqual(try Data(contentsOf: layout), changed)
    }

    func testRefusesChangedInfo() throws {
        let changed = Data("updated metadata".utf8)
        try changed.write(to: info)
        XCTAssertEqual(try runReplacement(), 71)
        XCTAssertEqual(try Data(contentsOf: layout), original)
        XCTAssertEqual(try Data(contentsOf: info), changed)
    }

    func testConcurrentUpdateRemovesStagedFile() throws {
        XCTAssertEqual(try runReplacement(changeDuringStaging: true), 71)
        XCTAssertEqual(try Data(contentsOf: layout), original)
        XCTAssertEqual(try Data(contentsOf: info), Data("updated".utf8))
    }
}
