---
name: verify-nearmac-core
description: Verify NearMacCore pairing, proximity lock, HMAC unlock, pause, remote lock, and calibration with the nearmac-scenario CLI on Linux or macOS. Use when changing Packages/NearMacCore, SessionController, RSSI, GATT codecs, or unlock policy. This skill proves Core behavior only.
---

# verify-nearmac-core

NearMacCore의 공개 API를 합성 RSSI와 가짜 Clock/Keychain/Screen으로 구동해, 상태 전이와 비밀번호 조회 횟수를 JSON 증거로 남긴다.

## Scope

이 스킬이 증명하는 것:

- QR 페이로드 왕복과 TTL 만료 (`PairingPayload`)
- 합성 RSSI 기반 근접 잠금 (`SessionController.ingestRSSI`, `RSSIExperiment` 트레이스)
- HMAC 잠금 해제와 재사용/만료/변조 거부
- 수동 잠금, 외부 잠금, 일시정지/재개
- 원격 잠금 HMAC, 10초 보정 적용

이 스킬이 증명하지 않는 것:

- 실제 BLE 광고·스캔·RSSI 측정
- macOS 화면 잠금/해제와 비밀번호 입력 주입
- 실제 Keychain
- 메뉴바, Settings, 보정 시트, iOS UI
- iPhone 카메라 QR 스캔

앱 타깃(`Apps/NearMacMac`, `Apps/NearMacPhone`)은 이 스킬의 실행 대상이 아니다.

## Launch

저장소 루트에서:

```bash
.cursor/skills/verify-nearmac-core/helpers/launch.sh
```

Linux:

1. Swift가 없거나 버전이 다르면 CI와 같이 Swift 6.4.4를 설치한다.
2. `Packages/NearMacCore`에서 `swift build --product nearmac-scenario`와 `swift test`를 수행한다.

macOS:

1. `swift --version`이 동작하는지 확인한다. Xcode 또는 Swift toolchain이 필요하다.
2. 같은 패키지 빌드와 `swift test`를 수행한다.

성공 기준: `swift test` 종료 코드 0, `nearmac-scenario` 바이너리 생성.

## Doctor

읽기 전용 점검이다. 시나리오를 실행하지 않는다.

```bash
.cursor/skills/verify-nearmac-core/helpers/doctor.sh
```

확인 항목:

- Swift 버전 문자열
- `Packages/NearMacCore/Package.swift`에 `nearmac-scenario` executable이 있는지
- 패키지 빌드 성공
- `swift run nearmac-scenario list`가 시나리오 이름 목록을 출력하는지

실패하면 Drive로 넘어가지 않는다.

## Drive

기능 하나를 구동할 때:

```bash
.cursor/skills/verify-nearmac-core/helpers/drive.sh proximity-seated
```

전체 시나리오:

```bash
.cursor/skills/verify-nearmac-core/helpers/drive.sh --all
```

직접 호출:

```bash
cd Packages/NearMacCore
swift run nearmac-scenario run proximity-seated --evidence /tmp/verify-nearmac-core-evidence/proximity-seated.json
swift run nearmac-scenario run-all --evidence-dir /tmp/verify-nearmac-core-evidence
```

시나리오 이름:

- `pairing-qr-ttl`
- `proximity-seated`
- `proximity-leave-5m`
- `proximity-signal-loss`
- `proximity-sleep-wake`
- `unlock-near-and-input`
- `unlock-immediate`
- `unlock-reject-reuse`
- `unlock-reject-expired`
- `unlock-reject-tamper`
- `manual-lock`
- `pause-resume`
- `remote-lock`
- `calibration`

기대와 다르면 CLI가 0이 아닌 종료 코드를 반환한다.

피처별 사용자 흐름과 명령은 [features/README.md](features/README.md)를 본다.

## Evidence

기본 저장 위치: `/tmp/verify-nearmac-core-evidence/`

환경 변수 `NEARMAC_CORE_EVIDENCE_DIR`로 바꿀 수 있다.

남는 파일:

- `<scenario>.json` — 시나리오별 이벤트 로그
- `summary.json` — `--all` 실행 요약
- `swift-test.log` — Launch 단계 테스트 출력
- `doctor.log` — Doctor 점검 출력

증명 기준:

- JSON `"ok": true`
- 행동 이후의 결과 상태 (`state`, `band`, `screenLocked`)
- 부수 효과: `passwordLoadCount`, `lockAttempts`, `unlockAttempts`
- 잠금만 하는 경로에서는 `passwordLoadCount == 0`
- 성공한 해제 경로에서는 `passwordLoadCount == 1`이고 `unlockAttempts >= 1`
- 거부된 해제 경로에서는 화면이 잠긴 채이고 비밀번호 조회가 늘지 않음

`swift test` 통과만으로는 Drive 증거를 대체하지 않는다. 시나리오 JSON의 최종 상태와 부수 효과를 확인한다.

## Cleanup

```bash
.cursor/skills/verify-nearmac-core/helpers/cleanup.sh
```

정리 대상:

- 이 스킬이 만든 임시 파일 (`/tmp/nearmac-scenario-build.log` 등)
- Launch가 Linux에서 Swift를 새로 설치했다면 그 설치 자체는 유지한다. 시스템 툴체인을 지우지 않는다.

보존 대상:

- `/tmp/verify-nearmac-core-evidence/` 아래 증거 파일
- 저장소 소스

Cleanup 이후에도 증거 JSON이 남아 있어야 한다.

## Helpers

모든 스크립트는 저장소 루트에서 실행한다.

| 스크립트 | 역할 |
| --- | --- |
| `helpers/launch.sh` | Swift 확인/설치, 패키지 빌드, `swift test` |
| `helpers/doctor.sh` | 읽기 전용 환경·시나리오 목록 점검 |
| `helpers/drive.sh` | 시나리오 실행과 증거 저장 |
| `helpers/cleanup.sh` | 임시 파일만 삭제, 증거 보존 |

예:

```bash
.cursor/skills/verify-nearmac-core/helpers/launch.sh
.cursor/skills/verify-nearmac-core/helpers/doctor.sh
.cursor/skills/verify-nearmac-core/helpers/drive.sh pairing-qr-ttl
.cursor/skills/verify-nearmac-core/helpers/cleanup.sh
ls /tmp/verify-nearmac-core-evidence
```
