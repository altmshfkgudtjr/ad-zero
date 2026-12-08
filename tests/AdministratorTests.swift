import XCTest
@testable import AdCore

final class BundleExchangeTests: XCTestCase {
    private enum FixtureError: Error {
        case unexpectedBundle, failedVerification
    }

    private let manager = FileManager.default
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private var app: URL { root.appendingPathComponent("Fixture.app") }
    private var backup: URL { root.appendingPathComponent(".original.backup") }
    private var staged: URL { root.appendingPathComponent(".replacement") }
    private var exchange: BundleExchange {
        BundleExchange(app: app, backup: backup, retire: { try self.manager.moveItem(at: $0, to: self.staged) })
    }

    override func setUpWithError() throws {
        try manager.createDirectory(at: root, withIntermediateDirectories: false)
        try makeBundle(app, marker: "original")
        try makeBundle(staged, marker: "replacement")
    }

    override func tearDownWithError() throws {
        try manager.removeItem(at: root)
    }

    private func makeBundle(_ url: URL, marker: String) throws {
        try manager.createDirectory(at: url, withIntermediateDirectories: false)
        try Data(marker.utf8).write(to: url.appendingPathComponent("marker"))
    }

    private func verifyOriginal(_ url: URL) throws {
        guard try String(contentsOf: url.appendingPathComponent("marker"), encoding: .utf8) == "original" else {
            throw FixtureError.unexpectedBundle
        }
    }

    private func verifyReplacement(_ url: URL) throws {
        guard try String(contentsOf: url.appendingPathComponent("marker"), encoding: .utf8) == "replacement" else {
            throw FixtureError.unexpectedBundle
        }
    }

    private func install() throws {
        try exchange.install(staged: staged, verifyOriginal: verifyOriginal, verifyReplacement: verifyReplacement)
    }

    private func inode(_ url: URL) throws -> UInt64 {
        let attributes = try manager.attributesOfItem(atPath: url.path)
        return try XCTUnwrap(attributes[.systemFileNumber] as? NSNumber).uint64Value
    }

    func testInstallAndRestoreSwapOriginalDirectoryBack() throws {
        let originalID = try inode(app)
        let replacementID = try inode(staged)
        try install()
        XCTAssertEqual(try inode(app), replacementID)
        XCTAssertEqual(try inode(backup), originalID)
        XCTAssertFalse(manager.fileExists(atPath: staged.path))

        try exchange.restore(verifyOriginal: verifyOriginal, verifyReplacement: verifyReplacement)
        XCTAssertEqual(try inode(app), originalID)
        try verifyOriginal(app)
        XCTAssertFalse(manager.fileExists(atPath: backup.path))
    }

    func testExistingBackupSurvivesCollision() throws {
        try makeBundle(backup, marker: "previous backup")
        let backupID = try inode(backup)
        XCTAssertThrowsError(try install())
        try verifyOriginal(app)
        XCTAssertEqual(try inode(backup), backupID)
        XCTAssertEqual(try String(contentsOf: backup.appendingPathComponent("marker"), encoding: .utf8),
                       "previous backup")
    }

    func testFailedVerificationAfterInstallRestoresOriginal() throws {
        let originalID = try inode(app)
        var sawSwap = false
        XCTAssertThrowsError(try exchange.install(staged: staged, verifyOriginal: verifyOriginal) { url in
            try self.verifyReplacement(url)
            if url.path == self.app.path {
                sawSwap = true
                throw FixtureError.failedVerification
            }
        })
        XCTAssertTrue(sawSwap)
        XCTAssertEqual(try inode(app), originalID)
        try verifyOriginal(app)
        XCTAssertFalse(manager.fileExists(atPath: backup.path))
    }

    func testFailedVerificationAfterRestoreKeepsBothBundles() throws {
        try install()
        let replacementID = try inode(app)
        let originalID = try inode(backup)
        var sawSwap = false
        XCTAssertThrowsError(try exchange.restore(verifyOriginal: { url in
            try self.verifyOriginal(url)
            if url.path == self.app.path {
                sawSwap = true
                throw FixtureError.failedVerification
            }
        }, verifyReplacement: verifyReplacement))
        XCTAssertTrue(sawSwap)
        XCTAssertEqual(try inode(app), replacementID)
        XCTAssertEqual(try inode(backup), originalID)
        try verifyReplacement(app)
        try verifyOriginal(backup)
    }
}
