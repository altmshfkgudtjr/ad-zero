# Ad Zero

macOS 메뉴 막대에서 앱별 광고 레이아웃을 제거하고 원본을 복원합니다. Apple Silicon과 macOS 13 이상을 지원합니다.

[최신 DMG 다운로드](https://github.com/altmshfkgudtjr/ad-zero/releases/latest/download/Ad-Zero.dmg) · [변경 내역](https://github.com/altmshfkgudtjr/ad-zero/releases)

## 설치와 사용

1. DMG를 열고 **Ad Zero**를 **Applications** 폴더로 드래그합니다.
2. 응용 프로그램에서 Ad Zero를 실행하고 메뉴 막대의 방패 아이콘을 누릅니다.
3. **모든 광고 제거** 또는 앱별 스위치를 누릅니다. 실행 중인 앱은 확인 후 종료하고 작업이 끝나면 다시 엽니다.
4. App Store 설치본처럼 관리자 소유인 경우 터미널에서 **Ad Zero.command** 창이 열립니다. 3분 안에 Mac 로그인 암호를 입력하고 Return을 누릅니다. 입력 중에는 글자가 보이지 않습니다. 인증이 끝나면 Ad Zero가 결과를 검사하고 카카오톡을 다시 엽니다.
5. 원래 화면으로 돌아가려면 스위치를 끄거나 **모두 복원**을 누릅니다. Ad Zero 삭제 전에도 먼저 복원해 주세요.

### 관리자 인증 후 광고가 남아 있을 때

메뉴에서 **앱 관리 설정 열기**를 누릅니다. **개인정보 보호 및 보안 → 앱 관리**에서 오류 메시지에 표시된 앱의 권한을 확인합니다.

- 관리자 소유 카카오톡은 **터미널**에서 파일을 교체합니다. 터미널의 권한을 켠 뒤 macOS 안내에 따라 터미널을 종료하고 다시 시도합니다. 앱 관리 권한은 터미널에서 실행하는 다른 명령에도 적용되므로 작업 후 필요에 따라 끌 수 있습니다.
- 사용자 소유 폴더에 직접 쓰는 경우에는 **Ad Zero** 권한을 확인합니다.

메뉴가 **광고 제거됨**으로 바뀌면 파일 검증까지 끝난 상태입니다. 인증 중 카카오톡을 직접 열거나 버전이 바뀌면 작업을 중단합니다.

## 지원 앱

| 앱 | 버전과 빌드 | 적용 영역 |
| --- | --- | --- |
| Mac 카카오톡 | 26.9.0 (2006), 26.10.0 (2010) | 메인 창 하단 배너와 여백 |

카카오톡 앱 번들 안의 `FSMainViewController.nib`에 있는 레이아웃 제약만 변경합니다. 광고 네트워크 요청은 계속 발생할 수 있습니다. 번들 리소스가 바뀌어 카카오톡의 코드 서명 검증이 실패할 수 있습니다. 실행 문제가 생기면 **모두 복원**을 사용하세요. 원본과 적용본의 SHA-256 및 빌드가 알려진 경우에만 작업합니다.

원본 백업은 `~/Library/Application Support/Ad Zero/Backups/`에 저장됩니다. 복원 시 현재 빌드에 해당하는 원본을 검증합니다. 복구가 어려운 경우 카카오톡 공식 배포본을 다시 설치하세요.

## 업데이트

Ad Zero는 Sparkle을 통해 GitHub Releases에서 6시간 간격으로 업데이트를 확인합니다. 설정에서 자동 업데이트를 끄거나 수동으로 확인할 수 있습니다. 피드와 DMG의 Ed25519 서명을 각각 검증합니다.

카카오톡 상태는 메뉴를 열 때와 실행 중 1분마다 검사합니다. **앱 업데이트 후 광고 다시 제거**는 기본적으로 꺼져 있습니다. 켜면 이전에 적용한 앱이 새 지원 버전으로 업데이트된 뒤 해당 앱이 종료된 상태에서 한 번 자동으로 시도합니다. 관리자 인증이 필요할 수 있습니다.

## 개발

Xcode와 Swift Package Manager가 필요합니다. DMG는 uv로 dmgbuild를 실행해 만듭니다.

```sh
swift test
scripts/build.sh
scripts/build-dmg.sh
```

빌드 결과는 `.build/package/Ad Zero.app`과 저장소 최상위의 `Ad-Zero.dmg`입니다. 카카오톡 통합 테스트는 로컬 설치본의 리소스를 임시 폴더에 복사합니다. 지원하는 원본이 없는 환경에서는 해당 테스트를 건너뜁니다.

추가 앱은 `kakao-talk/`과 같은 위치에 폴더를 만들고 `core/Protocol.swift`의 `AdModule`을 구현합니다. `Package.swift`의 AdCore 소스와 `AppModel.modules`에 등록하세요.

## 배포

관리자는 최신 main에서 `ADZERO_IDENTITY`와 `ADZERO_NOTARY_PROFILE`에 Developer ID Application 서명 ID와 notarytool 키체인 프로필 이름을 지정한 뒤 `scripts/release.sh 1.0.1`처럼 실행합니다. Sparkle 계정은 `io.github.altmshfkgudtjr.AdZero`입니다.

로컬 키체인으로 서명 및 공증을 마치고 릴리스 초안을 업로드한 뒤 태그를 푸시합니다. GitHub Actions가 테스트와 빌드를 수행하고 체크섬, 피드 서명, DMG 내용과 앱의 Developer ID를 검증한 뒤 공개합니다. 포크에서 배포할 경우 업데이트 URL, 번들 ID, 키와 서명 검증 설정을 교체하세요.

## 라이선스

MIT. 카카오톡 레이아웃 정보는 [Talk Zero](https://github.com/UbiClaw/talk-zero)에서 가져왔습니다. [오픈소스 고지](THIRD_PARTY_NOTICES.md)
