import AdCore
import AppKit
import SwiftUI

struct MenuView: View {
    @ObservedObject var model: AppModel
    @State private var showingSettings = false

    private var installed: [AppRow] { model.rows.filter { $0.state != .missing } }
    private var ready: [AppRow] { installed.filter { $0.state == .ready } }
    private var applied: [AppRow] { installed.filter { $0.state == .applied } }
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if showingSettings {
                settings
            } else {
                applications
            }
            if let status = model.updateStatus {
                Button(status, action: model.checkUpdates)
                    .disabled(!model.canCheckUpdates || model.busy)
            }
            if let message = model.message, !message.isEmpty {
                Text(message)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityLabel("작업 결과, \(message)")
                if model.needsPermission {
                    Button("앱 관리 설정 열기", action: model.openPermissions)
                }
            }
            Divider()
            footer
        }
        .padding(16)
        .frame(width: 340, alignment: .leading)
        .onAppear { model.refresh() }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(showingSettings ? "설정" : "Ad Zero")
                    .font(.system(size: 17, weight: .semibold))
                if showingSettings {
                    Text("Ad Zero \(version)").font(.callout).foregroundStyle(.secondary)
                } else if !installed.isEmpty {
                    Text("설치된 앱 \(installed.count)개 중 \(applied.count)개 광고 제거됨")
                        .font(.callout).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if model.busy {
                ProgressView().controlSize(.small).accessibilityLabel("작업 중")
            } else if !showingSettings {
                Button(action: model.refresh) {
                    Label("다시 검사", systemImage: "arrow.clockwise")
                        .labelStyle(.iconOnly)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.borderless)
                .help("설치된 앱 다시 검사")
                .keyboardShortcut("r")
            }
        }
    }

    @ViewBuilder private var applications: some View {
        if installed.isEmpty {
            Text("설치된 지원 앱을 찾지 못했어요. 앱을 설치한 뒤 다시 검사해 주세요.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            if installed.count > 4 {
                ScrollView { appList }.frame(height: 240)
            } else {
                appList
            }
            if !ready.isEmpty || !applied.isEmpty {
                HStack {
                    if !ready.isEmpty {
                        Button {
                            model.change(ready, enabled: true)
                        } label: {
                            Text("모든 광고 제거").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    if !applied.isEmpty {
                        Button {
                            model.change(applied, enabled: false)
                        } label: {
                            Text("모두 복원")
                                .frame(maxWidth: ready.isEmpty ? .infinity : nil)
                        }
                    }
                }
                .controlSize(.large)
                .disabled(model.busy)
            }
        }
    }

    private var appList: some View {
        VStack(spacing: 0) {
            ForEach(installed) { row in
                if row.id != installed.first?.id { Divider().padding(.leading, 54) }
                HStack(spacing: 10) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: row.appURL.path))
                        .resizable().frame(width: 34, height: 34)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(row.name).fontWeight(.semibold)
                            Text(row.version).font(.caption).foregroundStyle(.secondary)
                        }
                        Text(row.statusText)
                            .font(.callout)
                            .foregroundStyle(row.state == .applied ? Color.green : Color.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    switch row.state {
                    case .ready, .applied:
                        Toggle("\(row.name) 광고 제거", isOn: Binding(
                            get: { row.state == .applied },
                            set: { model.change([row], enabled: $0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .help(row.state == .applied ? "원본 복원" : "광고 제거")
                    case .recoverable:
                        Button("원본 복구") { model.change([row], enabled: false) }
                    case .unreadable:
                        Button("권한 설정", action: model.openPermissions)
                    case .unsupported, .missing:
                        Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                    }
                }
                .padding(10)
                .disabled(model.busy)
            }
        }
        .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("로그인 시 실행", isOn: Binding(get: { model.loginEnabled }, set: model.setLogin))
            Toggle("Ad Zero 자동 업데이트", isOn: Binding(get: { model.autoUpdate }, set: model.setAutoUpdate))
            Toggle("앱 업데이트 후 광고 다시 제거", isOn: Binding(get: { model.autoReapply }, set: model.setAutoReapply))
            Text("이전에 광고를 제거한 앱이 지원 버전으로 업데이트되면 다시 적용합니다. 복사본을 설치할 때 카카오톡이 두 번 열릴 수 있어요.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Divider()
            Button("지금 업데이트 확인", action: model.checkUpdates)
                .disabled(!model.canCheckUpdates)
            Button("앱 관리 권한 설정 열기", action: model.openPermissions)
        }
        .toggleStyle(.switch)
        .disabled(model.busy)
    }

    private var footer: some View {
        HStack {
            Button {
                showingSettings.toggle()
            } label: {
                Label(showingSettings ? "돌아가기" : "설정", systemImage: showingSettings ? "chevron.left" : "gearshape")
            }
            .keyboardShortcut(",")
            Spacer()
            Button("Ad Zero 종료", action: model.quit)
                .keyboardShortcut("q")
                .disabled(model.busy)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
    }
}

private extension AppRow {
    var statusText: String {
        switch state {
        case .missing: return "설치되지 않음"
        case .ready: return updated ? "업데이트 감지 · 다시 적용 가능" : "광고 제거 가능"
        case .applied: return "광고 제거됨"
        case .unsupported: return "지원하지 않는 버전 또는 변경된 파일"
        case .recoverable: return "원본 복구 필요"
        case .unreadable: return "파일 또는 접근 권한 확인 필요"
        }
    }
}
