# NearMac 아키텍처

## 1. 시스템 경계와 실패 모드

원자료: Apple Core Bluetooth Background Processing, `CBPeripheralManager`/`CBCentralManager`, Keychain Services, macOS 27 Device Control and Data Access 및 2026-11-16 권한 분리 공지, HIG Menu bar extras.

| 경계 | 플랫폼 | 정상 경로 | 실패 모드 | 완화 |
| --- | --- | --- | --- | --- |
| CoreBluetooth Central 스캔 | iOS | 페어링된 Service UUID만 스캔 | 백그라운드에서 UUID 필터 없는 스캔은 결과가 비거나 합쳐짐. 중복 광고 옵션 무시 | 항상 Service UUID 필터. `bluetooth-central` |
| CoreBluetooth Peripheral 광고 | iOS | 포그라운드에서 로컬 이름+UUID 광고 | 백그라운드에서 Local Name 생략, Service UUID가 overflow로 이동. overflow는 iOS 스캐너만 검색 가능 | iOS를 Peripheral로 두지 않음 |
| CoreBluetooth Peripheral 광고 | macOS | 메뉴바 앱이 GATT 서비스 광고 | Bluetooth 꺼짐, 잠자기, 권한 거부 시 광고 중단 | 상태 감시 후 광고 재시작. 잠자기 진입 시 잠금 |
| State Preservation & Restoration | iOS | restore identifier로 스캔·연결 복원 | 강제 종료, Bluetooth 재시작, 복원 콜백 누락 시 세션 유실 | `willRestoreState`에서 주변기기·구독 재연결 |
| RSSI | iOS Central | 연결 후 `readRSSI` | 혼잡 채널, 주머니, 몸 가림으로 스파이크 | EWMA + 히스테리시스 + 연속 샘플. 현장 보정 |
| 혼잡 환경 1:1 | 공통 | 페어링 UUID로만 연결 | 다른 BLE 기기 오인, 동일 UUID 충돌 | 페어링마다 고유 Service UUID. 연결 후 HMAC 세션 |
| QR / Camera | iOS | 포그라운드 스캔 | 권한 거부, 만료 QR, 화면 반사 | TTL 120초, 페이로드 검증 |
| Keychain 시크릿 | 양쪽 | 로그인/기기 Keychain | 잠금 상태 접근 실패, 항목 삭제 | 실패 시 자동 해제 중단, 재페어링 유도 |
| Keychain 비밀번호 | macOS | 로그인 Keychain, 잠금 해제 직전에만 읽기 | 자동 해제 꺼짐 뒤에도 남는 비밀번호 | 기능 해제·언페어 시 즉시 삭제 |
| 화면 잠금 | macOS | 세션 잠금 | 공개 Lock API 부재, Fast User Switch, 외장 모니터 | Screen adapter로 격리. 잠금 실패 시 재시도·상태 유지 |
| 화면 잠금 해제 | macOS | 권한 하에 비밀번호 입력 | 권한 없음, FileVault 로그인 화면, 잠자기 직후 | 권한 없으면 자동 해제 비활성. FileVault 첫 잠금은 수동 |
| Device Control and Data Access | macOS 27 | 입력 주입 | 사용자가 권한 철회. 27.3부터 System & App Protection Override와 Accessibility로 분리 | 실행 시 권한 재확인. 없으면 해제 시도 금지 |
| 잠자기 / 깨우기 | macOS | 잠자기 전 잠금, 깨운 뒤 근접 재평가 | 타임스탬프 갭 동안 RSSI 공백 | 30초 이상 갭이면 필터 리셋 후 재분류 |
| 외장 모니터 | macOS | 세션 단위 잠금 | 모니터 분리 시 화면만 꺼지고 세션은 유지 | 잠금은 디스플레이가 아니라 세션 상태로 판단 |
| FileVault | macOS | 로그인 이후 세션 잠금 | 부팅 직후 Unlock UI가 다름 | 로그인 완료 전에는 자동 해제하지 않음 |
| 수동 잠금 | macOS | 사용자 Lock | 바로 자동 해제되면 수동 잠금이 무의미 | `manualHold`: 이탈 전 재해제 금지 |
| iOS 백그라운드 시간 | iOS | 연결 유지, notify로 기상 | 약 10초 내 작업 후 다시 suspend. 메모리 압박 시 종료 | 짧은 처리, restoration, 연결 요청은 타임아웃 없음 |
| TestFlight | iOS | 개발자 계정 배포 | 백그라운드 모드·권한 문구 누락 시 심사/설치 실패 | Info.plist와 권한 카피를 스펙에 고정 |

## 2. 아키텍처 스케치 비교

### 안 A. macOS Central / iOS Peripheral

```swift
protocol MacCentralRadio: Sendable {
    func scan(service: UUID) async
    func connect(peripheralID: UUID) async throws
    func readRSSI() async throws -> Double
}

protocol PhonePeripheralRadio: Sendable {
    func advertise(service: UUID) async throws
    func publishChallengeCharacteristic() async
}

// 상태 소유
// Mac: 스캔, RSSI, 근접 상태, 잠금 상태, Keychain
// iPhone: 광고, Challenge 서명
```

문제:

- iPhone 앱이 백그라운드로 가면 Service UUID가 overflow로 빠지고, Apple 문서상 overflow는 **명시적으로 그 UUID를 스캔하는 iOS 기기만** 찾을 수 있다. Mac Central은 카페에서 끊긴 뒤 아이폰을 다시 찾지 못할 가능성이 크다.
- iOS Peripheral 백그라운드 광고 주기가 느려지고 Local Name이 빠진다.
- 연결이 유지되는 동안에만 RSSI가 안정적이다. 재발견이 실패하면 1:1 안정성이 무너진다.

### 안 B. iOS Central / macOS Peripheral  ← 채택

```swift
protocol PhoneCentralRadio: Sendable {
    func scan(service: UUID) async
    func connect(macPeripheral: UUID) async throws
    func readRSSI() async throws -> Double
    func writeRSSI(_ sample: RSSISample) async throws
    func answerChallenge(_ challenge: AuthChallenge) async throws
}

protocol MacPeripheralRadio: Sendable {
    func advertise(service: UUID) async throws
    func notifyChallenge(_ challenge: AuthChallenge) async throws
}

public actor SessionController {
    public func ingestRSSI(_ sample: RSSISample) async
    public func noteUserInput() async
    public func issueUnlockChallenge() throws -> AuthChallenge
    public func verifyUnlockResponse(_ response: AuthResponse) async throws
}

// 상태 소유
// Mac SessionController: 페어링 레코드, 근접 밴드, 잠금 상태 머신, Keychain 비밀번호, Challenge 발급·검증
// iPhone: 스캔/연결, RSSI 샘플 송신, Challenge 서명
// NearMacCore: 플랫폼 비의존 상태·암호·필터
```

호출자가 알아야 할 것:

- iPhone은 “광고 중인 내 Mac UUID에 연결하고, RSSI와 서명만 보낸다.”
- Mac UI는 `SessionController` 이벤트만 넣는다. CoreBluetooth 역할, overflow, Keychain 조회 조건을 몰라도 된다.

### 선택 근거

1. **재발견 가능성.** Apple은 백그라운드 iOS Peripheral UUID를 overflow에 넣고 iOS 스캐너만 찾게 한다. 잠금 대상이 Mac이므로, 항상 켜져 광고할 수 있는 Mac을 Peripheral로 두는 편이 카페 재연결에 맞다.
2. **Apple 예시와 같은 방향.** Core Bluetooth 장기 백그라운드 문서는 문 잠금처럼 Central이 범위 복귀를 기다리는 모델을 든다. iPhone Central + pending connect는 타임아웃이 없다.
3. **상태 소유자가 하나.** 잠금·비밀번호·Challenge 검증은 Mac만 한다. 아이폰은 센서와 서명기다. 비밀번호가 아이폰으로 가지 않는다.
4. **RSSI 위치.** Central인 iPhone이 `readRSSI`로 측정해 Mac에 올린다. Mac은 필터와 정책만 소유한다. 측정과 정책이 한 경로로 모인다.
5. **혼잡 환경.** 페어링 때 만든 고유 Service UUID로 iPhone이 필터 스캔한다. 주변 비콘 수가 많아도 후보가 하나로 줄어든다.

안 A는 Mac이 RSSI를 직접 읽는 장점이 있지만, iPhone 백그라운드 재발견이 제품의 핵심 실패 모드라서 채택하지 않는다.

## 3. 모듈 경계

```
NearMacMac (SwiftUI, AppKit adapters)
  BLE Peripheral, Keychain, Screen lock/unlock, Menu bar
        │
        ▼
NearMacCore  ← 이번 PR의 프로토타입. CoreBluetooth/AppKit/UIKit 없음
  PairingPayload, ChallengeAuthenticator, RSSIFilter,
  SessionController, Clock/Keychain/BLE/Screen protocols
        ▲
        │
NearMacPhone (SwiftUI, UIKit adapters)
  QR scan, BLE Central, RSSI, Challenge signer, iOS Keychain
```

`NearMacCore` 규칙:

- Swift 6 language mode
- 외부 패키지 없음
- SHA-256 / HMAC-SHA256는 순수 Swift
- macOS와 Linux에서 `swift test`

## 4. 상태 전이

```mermaid
stateDiagram-v2
    [*] --> unpaired
    unpaired --> pairing: beginPairing
    pairing --> monitoring: pairingSucceeded
    pairing --> unpaired: pairingFailed
    monitoring --> awayGrace: far or signalLost
    awayGrace --> monitoring: near before grace
    awayGrace --> locked: graceExpired
    monitoring --> manualHold: manualLock
    manualHold --> awayGrace: far or signalLost
    locked --> unlockChallenge: near and policy allows
    unlockChallenge --> monitoring: HMAC ok and password unlock
    unlockChallenge --> locked: HMAC fail or TTL
    monitoring --> paused: pause
    locked --> paused: pause
    paused --> monitoring: resume
    monitoring --> unpaired: unpair
    locked --> unpaired: unpair
    manualHold --> unpaired: unpair
```

잠금 해제 직전 경로:

1. 밴드가 `near`이고 화면이 잠겨 있다.
2. 모드가 `immediateOnNear`이거나, `nearAndInput`에서 입력이 들어온다.
3. Mac이 1회용 Nonce를 발급한다.
4. iPhone이 `HMAC-SHA256(secret, unlock-v1 || sessionID || nonce || issuedAt)`로 응답한다.
5. Mac이 검증에 성공한 뒤에만 Keychain 비밀번호를 읽고 화면을 해제한다.

## 5. RSSI 필터 실험

합성 1 Hz 시계열:

- 착석: 기준 약 -58 dBm, 2샘플 스파이크와 일부 3샘플 스파이크(-84 dBm)
- 복도 통과: 5초 동안 -77 dBm, 사용자는 여전히 자리 근처
- 5 m 이탈: 10초에 걸쳐 -58 → -86
- 신호 소실: 20초 샘플 후 20초 공백, 타임아웃 15초
- 잠자기 복귀: 7200초 갭 뒤 -86 dBm으로 재개

비교 축: EWMA 단독 vs Median+EWMA, alpha 0.20/0.30/0.40, 히스테리시스 4/6/8/10 dB, 연속 샘플 2/3/4/5, median window 3/5/7.

관측 수치 (`swift test`의 `RSSIExperiment.markdownSummary`):

| rank | candidate | penalty | seated falseAway | hallway falseAway | leave delay s | sleep falseNear | signalLoss |
| ---: | --- | ---: | ---: | ---: | ---: | ---: | --- |
| 1 | `ewma/w1/a0.30/h6/n2` | 100.0 | 0 | 0 | 9 | 0 | true |
| 2 | `ewma/w1/a0.40/h8/n2` | 100.0 | 0 | 0 | 9 | 0 | true |
| 3 | `ewma/w1/a0.20/h4/n2` | 111.0 | 0 | 0 | 10 | 0 | true |
| 6 | `medianThenEWMA/w3/a0.20/h4/n2` | 122.0 | 0 | 0 | — | 0 | true |

- EWMA 단독 48개 중 착석 falseAway > 0 은 3개.
- Median+EWMA 144개 중 착석 falseAway > 0 은 35개. 이번 합성 스파이크에서는 median window가 3샘플 가림을 따라가며 이탈 판정이 더 늦거나 흔들렸다.
- 최고 Median+EWMA penalty 122, 최고 EWMA penalty 100.

추천 기본값:

- 필터: EWMA only
- alpha: 0.30
- 3 m 프리셋 임계값: enter -68 dBm, exit -74 dBm (히스테리시스 6 dB)
- 연속 샘플: 2
- 신호 소실: 15초
- 잠자기 갭 리셋: 30초
- 유예: 5초

이 기본값은 합성 데이터 기준이다. 실제 아이폰 16 Pro / Mac 조합에서는 책상 위 보정 화면으로 enter/exit를 다시 잡아야 한다. Median+EWMA는 필드에서 고립 스파이크가 EWMA를 뚫을 때 다시 비교할 후보로 남긴다.

## 6. 보안 불변식

단위 테스트로 고정한 항목:

- Nonce 재사용 거부
- TTL 만료 거부
- HMAC 변조 거부, 실패 시도도 nonce 소모
- 화면이 잠겨 있지 않으면 비밀번호 조회 0회
- 수동 잠금 후 이탈 전 재해제 금지
- 자동 해제 해제 또는 언페어 시 Keychain 비밀번호 삭제

## 7. 사용자 결정 대기

실험으로 고를 수 없는 항목이다. 구현 전에 선택이 필요하다.

1. **메뉴바 아이콘과 문구**
   - A. SF Symbol `laptopcomputer` + 상태 점
   - B. SF Symbol `lock.laptopcomputer` 계열의 잠금 강조
   - C. 텍스트 없이 아이콘만, 상태는 메뉴 첫 줄에만 표시
2. **메뉴바 상태 문구 톤**
   - A. “근처에 있음 / 자리 비움 / 잠김”
   - B. “연결됨”만 보이고 거리는 설정에서만 표시
3. **일시정지 기본 프리셋**
   - A. 15분
   - B. 1시간
   - C. 직접 다시 켤 때까지
4. **iOS 수동 원격 잠금·해제 버튼**
   - A. 상태 화면 하단 큰 버튼 하나(잠금) + 해제는 Mac 정책에 맡김
   - B. 잠금과 해제 버튼을 나란히 배치
   - C. 수동 버튼 없이 자동만 제공
5. **Dock 아이콘**
   - A. 메뉴바 전용(`LSUIElement`)
   - B. Dock에도 표시
6. **첫 보정 흐름**
   - A. 페어링 직후 “책상 앞에 앉으세요” 10초 측정
   - B. 설정에서만 수동 보정

권장 초안은 1-A, 2-A, 3-C, 4-A, 5-A, 6-A 이지만 이번 PR에서는 고정하지 않는다.
