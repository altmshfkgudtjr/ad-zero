import Foundation

enum LayoutError: LocalizedError {
    case unsafe, changed, backup, permission, cancelled, rollback

    var errorDescription: String? {
        switch self {
        case .unsafe: return "지원 버전과 카카오톡 설치 파일을 확인해 주세요."
        case .changed: return "카카오톡 파일이 변경되었습니다. 다시 검사해 주세요."
        case .backup: return "원본 백업을 확인할 수 없습니다. 백업 파일과 저장 공간을 확인해 주세요."
        case .permission: return "시스템 설정 → 개인정보 보호 및 보안 → 앱 관리에서 Ad Zero를 허용하고 다시 시도해 주세요."
        case .cancelled: return "관리자 인증을 취소했습니다."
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
    private static func replaceSystemLayout(old: Data?, new: Data, info: Data) throws {
        let script = """
        set -eu
        export PATH=/usr/bin:/bin
        umask 077
        cd -P /Applications/KakaoTalk.app/Contents/Resources
        test "$PWD" = /Applications/KakaoTalk.app/Contents/Resources
        for dir in . .. ../..; do
            test "$(stat -f %u "$dir")" = 0
            test $((0$(stat -f %Lp "$dir") & 022)) -eq 0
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
            test "$(digest ../Info.plist)" = '\(info.digest)'
            test "$(digest "$target")" = '\(old?.digest ?? "missing")'
        }
        verify
        stage=$(mktemp .ad-zero.XXXXXXXX)
        trap 'rm -f "$stage"' EXIT
        printf '%s' '\(new.base64EncodedString())' | base64 -D > "$stage"
        test "$(digest "$stage")" = '\(new.digest)'
        chmod 644 "$stage"
        verify
        mv -f "$stage" "$target"
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = [
            "-e", "on run argv",
            "-e", "do shell script (item 1 of argv) with administrator privileges",
            "-e", "end run", script
        ]
        let errors = Pipe()
        process.standardError = errors
        process.standardOutput = FileHandle.nullDevice
        try process.run()
        let message = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            let cancelled = String(decoding: message, as: UTF8.self).contains("(-128)")
            throw cancelled ? LayoutError.cancelled : LayoutError.permission
        }
    }
}
