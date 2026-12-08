# 개발 및 배포

## 로컬 실행과 테스트

Xcode와 Swift Package Manager가 필요합니다. DMG를 만들 때는 `uv`로 `dmgbuild`를 실행합니다. 저장소 루트에서 필요한 명령을 실행하세요.

| 명령 | 결과 |
| --- | --- |
| `swift test` | 모듈 테스트와 앱 교체·복원 테스트 실행 |
| `scripts/build.sh` | `.build/package/Ad Zero.app` 생성 |
| `scripts/build-dmg.sh` | 앱을 빌드하고 저장소 루트에 `Ad-Zero.dmg` 생성 |

카카오톡 통합 테스트는 설치본에서 레이아웃과 앱 정보를 임시 폴더로 복사해 사용합니다. 지원하는 원본 또는 적용본이 없으면 이 테스트를 건너뜁니다.

## 앱 모듈 추가

1. [kakao-talk](../kakao-talk/)과 같은 위치에 새 앱 폴더를 만듭니다.
2. [AdModule](../core/Protocol.swift)을 구현합니다. `inspect()`는 실제 설치 상태를 읽고, `setEnabled(_:)`는 광고 제거와 복원을 담당합니다.
3. [Package.swift](../Package.swift)의 `AdCore` 소스 목록과 [AppModel.modules](../app/AdZero.swift)에 등록합니다.

메뉴를 열 때와 실행 중 1분마다 설치 상태를 검사합니다. 같은 작업을 반복해도 이미 적용되거나 복원된 파일은 다시 변경하지 않습니다.

## 카카오톡 변경 및 복원 규칙

- [KakaoTalkModule.swift](../kakao-talk/KakaoTalkModule.swift)에서 버전, 빌드, `FSMainViewController.nib`의 SHA-256을 대조합니다. 새 빌드를 지원할 때는 제약 조건 위치와 원본·적용본 해시를 함께 확인하세요.
- 원본 레이아웃은 `~/Library/Application Support/Ad Zero/Backups/` 아래에 보관합니다. 사용자 소유 설치본은 레이아웃 파일만 교체합니다.
- 관리자 소유 App Store 설치본은 복사본의 서명과 실행을 확인한 뒤 레이아웃을 변경합니다. [BundleExchange.swift](../kakao-talk/BundleExchange.swift)가 같은 폴더에서 원본과 복사본을 교환해 기존 Dock 경로를 유지합니다.
- 원본 앱은 `/Applications/.AdZero-KakaoTalk-<빌드>.backup`에 보관합니다. 복원 시 해당 빌드의 서명과 파일을 검증하고 원본을 다시 배치한 뒤 사용한 복사본을 휴지통으로 보냅니다. 업데이트 전 빌드의 백업은 별도로 남습니다.

레이아웃 정보의 출처는 [Talk Zero](https://github.com/UbiClaw/talk-zero)입니다. [오픈소스 고지](../THIRD_PARTY_NOTICES.md)에 라이선스를 포함합니다.

## 릴리스 배포

GitHub CLI로 로그인하고 로컬 키체인에 Developer ID Application 인증서, 공증 프로필, Sparkle 서명 키를 준비합니다. Sparkle 키체인 계정은 `io.github.altmshfkgudtjr.AdZero`입니다.

| 환경 변수 | 값 |
| --- | --- |
| `ADZERO_IDENTITY` | Developer ID Application 서명 ID |
| `ADZERO_NOTARY_PROFILE` | `notarytool` 키체인 프로필 이름 |

작업 트리가 깨끗하고 현재 커밋이 최신 `origin/main`과 일치하는지 확인합니다. 아래 예시의 버전을 새 릴리스 번호로 바꿔 실행하세요.

```sh
scripts/release.sh 1.0.3
```

[배포 스크립트](../scripts/release.sh)가 테스트, 빌드, 서명, 공증을 마치고 GitHub 릴리스 초안에 DMG와 업데이트 피드, 체크섬을 올린 뒤 태그를 푸시합니다. [GitHub Actions](../.github/workflows/release.yml)가 테스트와 빌드를 다시 수행하고 체크섬, 서명, DMG 내용과 앱의 Developer ID를 검증한 뒤 공개합니다.

Sparkle은 GitHub Releases에서 내려받은 피드와 DMG의 Ed25519 서명을 각각 검증합니다. 포크에서 배포할 때는 [앱 설정](../Resources/Info.plist), [피드 생성 스크립트](../scripts/prepare-update.sh), [릴리스 검증 스크립트](../scripts/verify-release.py)의 URL, 번들 ID, 키와 서명 검증 정보를 함께 변경하세요.

[README로 돌아가기](../README.md)
