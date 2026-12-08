import AdCore
import AppKit
import ServiceManagement
import Sparkle
import SwiftUI

@main
struct AdZero: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        MenuBarExtra {
            MenuView(model: model)
        } label: {
            Label("Ad Zero", systemImage: model.symbol)
        }
        .menuBarExtraStyle(.window)
    }
}

struct AppRow: Identifiable {
    let id: String
    let name: String
    let appURL: URL
    let state: RemovalState
    let version: String
    let updated: Bool

    var usesSystemCopy: Bool {
        guard id == "com.kakao.KakaoTalkMac", appURL.path == "/Applications/KakaoTalk.app" else {
            return false
        }
        return [appURL, appURL.appendingPathComponent("Contents/Resources")].contains { url in
            let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
            return (attributes?[.ownerAccountID] as? NSNumber)?.intValue == 0
        }
    }
}

@MainActor
final class AppModel: NSObject, ObservableObject, SPUUpdaterDelegate {
    @Published private(set) var rows: [AppRow] = []
    @Published private(set) var busy = false
    @Published private(set) var message: String?
    @Published private(set) var needsPermission = false
    @Published private(set) var loginEnabled = false
    @Published private(set) var autoUpdate = true
    @Published private(set) var autoReapply = UserDefaults.standard.bool(forKey: "autoReapply")
    @Published private(set) var canCheckUpdates = false
    @Published private(set) var updateStatus: String?
    private var modules: [AdModule] { [KakaoTalkModule()] }
    private let defaults = UserDefaults.standard
    private var pendingInstall: (() -> Void)?
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil
    )

    var symbol: String {
        if busy { return "arrow.triangle.2.circlepath" }
        if rows.contains(where: { $0.updated || [.recoverable, .unsupported, .unreadable].contains($0.state) }) {
            return "exclamationmark.shield"
        }
        return rows.contains(where: { $0.state == .applied }) ? "checkmark.shield.fill" : "shield"
    }

    override init() {
        super.init()
        let updater = controller.updater
        autoUpdate = updater.automaticallyChecksForUpdates && updater.automaticallyDownloadsUpdates
        updater.publisher(for: \.canCheckForUpdates)
            .receive(on: RunLoop.main).assign(to: &$canCheckUpdates)
        refresh()
        Task {
            try? await Task.sleep(for: .seconds(3))
            while true {
                monitor()
                try? await Task.sleep(for: .seconds(60))
            }
        }
    }

    func refresh() {
        guard !busy else { return }
        loginEnabled = SMAppService.mainApp.status == .enabled
        rows = modules.map { module in
            let snapshot = module.inspect()
            let last = defaults.string(forKey: "applied." + module.id)
            let updated = last != nil && last != snapshot.version && snapshot.state == .ready
            if snapshot.state == .applied {
                defaults.set(snapshot.version, forKey: "applied." + module.id)
            }
            return AppRow(id: module.id, name: module.name, appURL: module.appURL,
                          state: snapshot.state, version: snapshot.version, updated: updated)
        }
    }

    private func monitor() {
        guard !busy else { return }
        refresh()
        guard autoReapply else { return }
        let targets = rows.filter {
            $0.updated && running($0).isEmpty && defaults.string(forKey: "attempt." + $0.id) != $0.version
        }
        if !targets.isEmpty { change(targets, enabled: true, automatic: true) }
    }

    private func running(_ row: AppRow) -> [NSRunningApplication] {
        NSRunningApplication.runningApplications(withBundleIdentifier: row.id).filter {
            $0.bundleURL?.standardizedFileURL.path == row.appURL.standardizedFileURL.path && !$0.isTerminated
        }
    }

    func change(_ selection: [AppRow], enabled: Bool, automatic: Bool = false) {
        guard !busy, !selection.isEmpty else { return }
        busy = true
        message = nil
        needsPermission = false
        let open = selection.filter { !running($0).isEmpty }
        let explainCopy = enabled && !defaults.bool(forKey: "explainedKakaoCopy")
            && selection.contains(where: \.usesSystemCopy)
        var skipOpen = automatic
        if !automatic && (!open.isEmpty || explainCopy) {
            let alert = NSAlert()
            let canSkip = !open.isEmpty && open.count < selection.count
            alert.messageText = open.isEmpty ? "카카오톡 광고를 제거할까요?" : "실행 중인 앱을 다시 열까요?"
            var details: [String] = []
            if !open.isEmpty {
                details.append(open.map(\.name).joined(separator: ", ") + "을 종료하고 작업 후 다시 엽니다.")
            }
            if explainCopy {
                details.append("원본을 보관하고 Dock에서 사용하던 경로에 복사본을 설치합니다. 카카오톡이 두 번 열릴 수 있어요. macOS에서 앱 관리 권한을 요청하면 허용해 주세요.")
            }
            alert.informativeText = details.joined(separator: "\n\n")
            alert.addButton(withTitle: open.isEmpty ? "광고 제거" : (enabled ? "종료 후 적용" : "종료 후 복원"))
            if canSkip { alert.addButton(withTitle: "실행 중인 앱 건너뛰기") }
            alert.addButton(withTitle: "취소").keyEquivalent = "\u{1b}"
            NSApp.activate(ignoringOtherApps: true)
            let response = alert.runModal()
            if response != .alertFirstButtonReturn {
                guard canSkip && response == .alertSecondButtonReturn else {
                    busy = false
                    refresh()
                    installWhenIdle()
                    return
                }
                skipOpen = true
            }
        }
        Task {
            var results: [String] = []
            for row in selection {
                let wasOpen = open.contains { $0.id == row.id }
                if skipOpen && wasOpen {
                    results.append(row.name + " · 건너뜀")
                    continue
                }
                let result = await process(row, enabled: enabled, mayClose: wasOpen, automatic: automatic)
                results.append(row.name + " · " + result)
            }
            message = results.joined(separator: "\n")
            if needsPermission && !automatic { openPermissions() }
            busy = false
            refresh()
            installWhenIdle()
        }
    }

    private func process(_ row: AppRow, enabled: Bool, mayClose: Bool, automatic: Bool) async -> String {
        guard let module = modules.first(where: { $0.id == row.id && $0.appURL == row.appURL }) else { return "지원 모듈 없음" }
        let apps = running(row)
        if !apps.isEmpty {
            guard mayClose, !automatic else { return "종료 후 다시 시도해 주세요." }
            for app in apps { app.terminate() }
            for _ in 0..<60 where !running(row).isEmpty {
                try? await Task.sleep(for: .milliseconds(200))
            }
            guard running(row).isEmpty else { return "앱 종료를 기다리다 중단했어요." }
        }
        let checkCopy = enabled && row.usesSystemCopy
        let current = module.inspect()
        var result: String
        var changed = false
        if current.version != row.version || current.state != row.state || !running(row).isEmpty {
            result = "상태가 바뀌어 건너뛰었어요. 다시 검사해 주세요."
        } else {
            if automatic { defaults.set(row.version, forKey: "attempt." + row.id) }
            do {
                if checkCopy { message = "카카오톡 원본을 보관하고 복사본을 준비하고 있어요." }
                try await write(module, enabled: enabled)
                changed = true
                result = enabled ? "광고 제거 완료" : "원본 복원 완료"
            } catch {
                result = error.localizedDescription
            }
        }

        let verifyLaunch = changed && enabled
        let shouldReopen = !apps.isEmpty || (changed && checkCopy)
        if shouldReopen && [.ready, .applied].contains(module.inspect().state) {
            if let failure = await openApp(row, verifyLaunch: verifyLaunch) {
                if verifyLaunch {
                    return await restoreAfterLaunchFailure(row, module: module, failure: failure)
                }
                result += "\n" + failure
            }
        }
        if changed {
            if checkCopy && !automatic { defaults.set(true, forKey: "explainedKakaoCopy") }
            defaults.set(enabled ? row.version : nil, forKey: "applied." + row.id)
            defaults.removeObject(forKey: "attempt." + row.id)
        }
        return result
    }

    private func write(_ module: AdModule, enabled: Bool) async throws {
        do {
            try await Task.detached(priority: .userInitiated) {
                try module.setEnabled(enabled)
            }.value
        } catch {
            if let issue = error as? LayoutError, issue.requiresAppManagement { needsPermission = true }
            throw error
        }
    }

    private func openApp(_ row: AppRow, verifyLaunch: Bool) async -> String? {
        do {
            if running(row).isEmpty {
                _ = try await NSWorkspace.shared.openApplication(at: row.appURL, configuration: .init())
            }
            if verifyLaunch {
                message = row.name + " 실행을 확인하고 있어요."
                try await Task.sleep(for: .seconds(5))
                if running(row).isEmpty { return "앱이 실행 직후 종료됐어요." }
            }
            return nil
        } catch {
            return "앱을 다시 열 수 없어요. " + error.localizedDescription
        }
    }

    private func restoreAfterLaunchFailure(_ row: AppRow, module: AdModule, failure: String) async -> String {
        defaults.set(row.version, forKey: "attempt." + row.id)
        guard running(row).isEmpty, module.inspect() == AppSnapshot(state: .applied, version: row.version) else {
            return failure + "\n앱 상태가 바뀌어 자동 복원을 중단했어요."
        }
        message = row.name + " 원본을 복원하고 있어요."
        do {
            try await write(module, enabled: false)
        } catch {
            return failure + "\n자동 복원 실패 · " + error.localizedDescription
        }
        guard module.inspect() == AppSnapshot(state: .ready, version: row.version) else {
            return failure + "\n원본 상태를 확인할 수 없어요."
        }
        if running(row).isEmpty, let error = await openApp(row, verifyLaunch: false) {
            return failure + "\n원본 복원 완료 · " + error
        }
        return failure + "\n원본을 복원하고 다시 열었어요."
    }

    func setLogin(_ enabled: Bool) {
        do {
            let service = SMAppService.mainApp
            if enabled { try service.register() } else { try service.unregister() }
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            loginEnabled = service.status == .enabled
        } catch { message = error.localizedDescription }
    }

    func setAutoReapply(_ enabled: Bool) {
        defaults.set(enabled, forKey: "autoReapply")
        autoReapply = enabled
    }

    func openPermissions() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AppBundles") {
            NSWorkspace.shared.open(url)
        }
    }

    func quit() { if !busy { NSApp.terminate(nil) } }

    func setAutoUpdate(_ enabled: Bool) {
        controller.updater.automaticallyChecksForUpdates = enabled
        controller.updater.automaticallyDownloadsUpdates = enabled
        autoUpdate = enabled
    }

    func checkUpdates() {
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        updateStatus = "Ad Zero \(item.displayVersionString) 업데이트 가능"
    }

    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock install: @escaping () -> Void) -> Bool {
        updateStatus = "Ad Zero \(item.displayVersionString) 설치 준비 완료"
        pendingInstall = install
        installWhenIdle()
        return true
    }

    private func installWhenIdle() {
        guard !busy, autoUpdate, let install = pendingInstall else { return }
        pendingInstall = nil
        DispatchQueue.main.async { install() }
    }

    func updater(_ updater: SPUUpdater, shouldPostponeRelaunchForUpdate item: SUAppcastItem,
                 untilInvokingBlock install: @escaping () -> Void) -> Bool {
        guard busy else { return false }
        Task {
            while busy { try? await Task.sleep(for: .milliseconds(300)) }
            install()
        }
        return true
    }
}
