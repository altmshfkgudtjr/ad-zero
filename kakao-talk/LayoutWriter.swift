import AppKit
import Foundation

public enum LayoutError: LocalizedError {
    case unsafe, changed, backup, permission, cancelled, rollback
    case terminal, timeout, running, terminalPermission, systemWrite(Int)

    public var requiresAppManagement: Bool {
        switch self {
        case .permission, .terminalPermission: return true
        default: return false
        }
    }

    public var errorDescription: String? {
        switch self {
        case .running: return "작업 중 카카오톡이 열렸어요. 종료한 뒤 다시 시도해 주세요."
        case .terminalPermission:
            return "터미널에서 파일을 교체할 수 없어요. 앱 관리에서 ‘터미널’을 켜고 터미널을 완전히 종료한 뒤 다시 시도해 주세요."
        case .terminal: return "터미널을 열 수 없어요. 기본 터미널 앱을 확인해 주세요."
        case .timeout: return "인증 시간이 지났어요. 터미널 창을 닫고 다시 시도해 주세요."
        case .systemWrite(let code):
            return "카카오톡 파일 교체에 실패했어요(코드 \(code)). 터미널에서 오류를 확인해 주세요."
        case .unsafe: return "지원 버전과 카카오톡 설치 파일을 확인해 주세요."
        case .changed: return "카카오톡 파일이 변경되었습니다. 다시 검사해 주세요."
        case .backup: return "원본 백업을 확인할 수 없습니다. 백업 파일과 저장 공간을 확인해 주세요."
        case .permission: return "시스템 설정 → 개인정보 보호 및 보안 → 앱 관리에서 Ad Zero를 허용하고 다시 시도해 주세요."
        case .cancelled: return "관리자 인증을 완료하지 못했어요. 암호를 확인하고 다시 시도해 주세요."
        case .rollback: return "복구에 실패했습니다. 다시 검사한 뒤 원본을 복원해 주세요."
        }
    }
}

enum LayoutWriter {
    static let systemApp = URL(fileURLWithPath: "/Applications/KakaoTalk.app")

    static func replace(_ file: URL, in app: URL, old: Data?, new: Data, info: Data) throws {
        let folder = file.deletingLastPathComponent()
        if FileManager.default.isWritableFile(atPath: folder.path) {
            do {
                try new.write(to: file, options: .atomic)
            } catch let error as CocoaError where error.code == .fileWriteNoPermission {
                throw LayoutError.permission
            }
        } else {
            guard app.path == systemApp.path else { throw LayoutError.permission }
            try replaceSystemLayout(old: old, new: new, info: info)
        }
    }

    // Only hash strings and Base64 data cross the privilege boundary. All paths and commands are fixed.
    static func replacementScript(old: Data?, new: Data, info: Data) -> String {
        """
        set -eu
        export PATH=/usr/bin:/bin
        umask 077
        cd -P /Applications/KakaoTalk.app/Contents/Resources || exit 75
        test "$PWD" = /Applications/KakaoTalk.app/Contents/Resources || exit 75
        for dir in . .. ../..; do
            test "$(stat -f %u "$dir")" = 0 || exit 75
            test $((0$(stat -f %Lp "$dir") & 022)) -eq 0 || exit 75
        done
        target=FSMainViewController.nib
        digest() {
            test ! -L "$1" || return 1
            if test -f "$1"; then
                shasum -a 256 < "$1" | cut -d ' ' -f 1
            elif test ! -e "$1"; then
                echo missing
            else
                return 1
            fi
        }
        verify() {
            test "$(digest ../Info.plist)" = '\(info.digest)' || exit 71
            test "$(digest "$target")" = '\(old?.digest ?? "missing")' || exit 71
            if /usr/bin/pgrep -x KakaoTalk >/dev/null; then exit 72; fi
        }
        verify
        stage=$(mktemp .ad-zero.XXXXXXXX) || exit 73
        trap 'rm -f "$stage"' EXIT
        printf '%s' '\(new.base64EncodedString())' | base64 -D > "$stage" || exit 76
        test "$(digest "$stage")" = '\(new.digest)' || exit 76
        chmod 644 "$stage" || exit 73
        verify
        mv -f "$stage" "$target" || exit 73
        """
    }

    // Terminal owns the login session for sudo. Ad Zero never receives the password.
    private static func replaceSystemLayout(old: Data?, new: Data, info: Data) throws {
        let manager = FileManager.default
        let directory = manager.temporaryDirectory.appendingPathComponent("AdZero-" + UUID().uuidString)
        try manager.createDirectory(at: directory, withIntermediateDirectories: false,
                                    attributes: [.posixPermissions: 0o700])
        defer { try? manager.removeItem(at: directory) }
        let command = directory.appendingPathComponent("Ad Zero.command")
        let result = directory.appendingPathComponent("result")
        let expiry = Int(Date().timeIntervalSince1970) + 180
        let script = """
        test "$(/bin/date +%s)" -lt \(expiry) || exit 74
        kill -0 \(getpid()) || exit 74
        """ + "\n" + replacementScript(old: old, new: new, info: info)
        let quoted = script.replacingOccurrences(of: "'", with: "'\\''")
        let wrapper = """
        #!/bin/sh
        cd -P "$(/usr/bin/dirname "$0")" || exit 1
        result=1
        finish() { printf '%s\\n' "$result" > result; }
        trap finish EXIT
        trap 'exit 1' HUP INT TERM
        echo 'Ad Zero · 카카오톡 레이아웃 변경'
        echo 'Mac 로그인 암호를 입력하고 Return을 누르세요. 입력 중에는 글자가 보이지 않습니다.'
        echo '시스템 설정 → 개인정보 보호 및 보안 → 앱 관리에서 터미널의 변경 권한이 필요합니다.'
        /usr/bin/sudo -k /bin/sh -c '\(quoted)'
        result=$?
        if [ "$result" -eq 0 ]; then
            echo '파일 교체 완료. 이 창을 닫아도 됩니다.'
        else
            echo "작업 중단 (코드 $result). Ad Zero에서 결과를 확인하세요."
        fi
        exit "$result"
        """
        try Data(wrapper.utf8).write(to: command, options: .atomic)
        try manager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: command.path)
        let terminal = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
        NSWorkspace.shared.open([command], withApplicationAt: terminal, configuration: .init()) { _, error in
            if error != nil { try? Data("77".utf8).write(to: result) }
        }
        let deadline = Date(timeIntervalSince1970: TimeInterval(expiry + 5))
        while Date() < deadline {
            if let string = try? String(contentsOf: result, encoding: .utf8),
               let status = Int(string.trimmingCharacters(in: .whitespacesAndNewlines)) {
                switch status {
                case 0: return
                case 1, 130: throw LayoutError.cancelled
                case 71: throw LayoutError.changed
                case 72: throw LayoutError.running
                case 73: throw LayoutError.terminalPermission
                case 74: throw LayoutError.timeout
                case 75: throw LayoutError.unsafe
                case 77: throw LayoutError.terminal
                default: throw LayoutError.systemWrite(status)
                }
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
        throw LayoutError.timeout
    }
}
