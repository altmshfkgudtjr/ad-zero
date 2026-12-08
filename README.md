# Ad Zero

macOS 메뉴 막대에서 앱별 광고 레이아웃을 제거하고 원본을 복원합니다. Apple Silicon과 macOS 13 이상을 지원합니다.

[최신 DMG 다운로드](https://github.com/altmshfkgudtjr/ad-zero/releases/latest/download/Ad-Zero.dmg) · [변경 내역](https://github.com/altmshfkgudtjr/ad-zero/releases)

## 설치와 사용

1. DMG를 열고 **Ad Zero**를 **Applications** 폴더로 드래그합니다.
2. 응용 프로그램에서 Ad Zero를 실행하고 메뉴 막대의 방패 아이콘을 누릅니다.
3. **모든 광고 제거** 또는 앱별 스위치를 누릅니다. 실행 중인 앱은 확인 후 종료하고 작업이 끝나면 다시 엽니다.
4. App Store 설치본은 서명된 원본을 보관하고 같은 경로에 복사본을 설치합니다. 복사본의 실행 확인을 위해 카카오톡이 두 번 열릴 수 있습니다. 기존 Dock 아이콘으로 실행하세요.
5. 메뉴에서 **광고 제거됨**을 확인합니다. 원래 화면으로 돌아가려면 스위치를 끄거나 **모두 복원**을 누릅니다. Ad Zero를 삭제하기 전에 먼저 복원하세요.

### macOS가 앱 변경을 차단한 경우

**앱 관리 설정 열기**를 누르고 **시스템 설정 → 개인정보 보호 및 보안 → 앱 관리**에서 **Ad Zero**를 허용하세요. macOS가 재실행을 요청하면 Ad Zero를 다시 열고 적용합니다. 앱 관리 권한은 다른 앱의 변경도 허용합니다. 응용 프로그램 폴더에 쓸 수 있는 Mac 계정이 필요합니다.

## 지원 앱

| 앱 | 버전과 빌드 | 적용 영역 |
| --- | --- | --- |
| Mac 카카오톡 | 26.9.0 (2006), 26.10.0 (2010) | 메인 창 하단 배너와 여백 |

카카오톡 앱 번들 안의 `FSMainViewController.nib`에 있는 레이아웃 제약만 변경합니다. 광고 네트워크 요청은 계속 발생할 수 있습니다. 번들 리소스가 바뀌어 카카오톡의 코드 서명 검증이 실패할 수 있습니다. 실행 문제가 생기면 **모두 복원**을 사용하세요. 원본과 적용본의 SHA-256 및 빌드가 알려진 경우에만 작업합니다.

레이아웃 백업은 `~/Library/Application Support/Ad Zero/Backups/`에 저장됩니다. 관리자 소유 App Store 설치본은 원본 전체를 `/Applications/.AdZero-KakaoTalk-<빌드>.backup`에 보관하고, 사용자 소유 복사본을 기존 앱 경로에 놓습니다. 복원 시 해당 빌드의 서명과 파일을 검사한 뒤 원본을 다시 배치하고 사용한 복사본은 휴지통으로 보냅니다. 새 버전으로 업데이트되면 이전 빌드의 백업은 별도로 남습니다. 사용자 소유 설치본은 기존 경로에서 레이아웃만 교체합니다.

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
