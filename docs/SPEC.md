# NearMac 확정 스펙

이 문서는 잠긴 제품 요구사항, 수용 기준, Apple HIG 기준 UI 구조를 고정한다. 실험으로 고를 수 없는 취향 항목은 `docs/ARCHITECTURE.md`의 결정 대기 목록에만 둔다.

## 제품 범위

- macOS 메뉴바 앱과 iOS 동반 앱을 하나의 모노레포에서 SwiftUI로 만든다.
- iPhone 16 Pro와 Mac을 QR로 1:1 페어링한다.
- 카페·사무실처럼 BLE 광고가 많은 환경에서도 해당 아이폰과의 연결을 유지한다.
- 사용자가 멀어지면 Mac을 잠그고, 돌아오면 정책에 따라 잠금을 해제한다.
- iOS 앱은 Apple Developer 계정으로 TestFlight 배포를 전제로 한다.

## 페어링

- Mac이 일회용 QR을 표시하고 iPhone이 스캔한다.
- QR에는 버전, Mac 기기 ID, 세션 ID, 256-bit 공유 시크릿, 페어링 전용 Service UUID, 발급 시각, TTL(기본 120초)이 들어간다.
- 인코딩은 `nearmac://pair?p=<base64url>` 이다.
- 만료된 QR, 잘린 페이로드, 지원하지 않는 버전은 거부한다.
- 공유 시크릿은 Mac 로그인 Keychain과 iOS Keychain에만 저장한다. 네트워크 서버로 보내지 않는다.
- 페어링은 1 Mac : 1 iPhone 이다. 새 페어링은 기존 세션을 교체하기 전에 명시적 해제가 필요하다.

수용 기준:

- 유효한 QR을 스캔하면 양쪽이 같은 `SessionID`와 32바이트 시크릿을 가진다.
- TTL이 지난 QR은 페어링을 시작하지 않는다.
- 페어링 해제 시 양쪽 시크릿과 Mac 잠금 해제 비밀번호가 즉시 삭제된다.

## 근접 잠금

- 거리 프리셋: 1 m / 3 m / 5 m. 기본값은 3 m.
- 프리셋 위에 RSSI 미세 조정 오프셋을 둔다. 미터-RSSI 변환은 현장 보정 전까지 근사값이다.
- 페어링 직후 “책상 앞에 앉으세요” 10초 RSSI 측정으로 첫 보정을 한다. 설정에서 다시 보정할 수 있다.
- 이탈 유예 시간 기본 5초.
- 신호 소실 타임아웃 기본 15초.
- 잠자기 복귀처럼 샘플 간격이 30초 이상이면 필터를 리셋하고 밴드를 `unknown`으로 되돌린다.

수용 기준:

- 착석 중 짧은 몸 가림 스파이크와 복도 통과만으로 잠그지 않는다.
- 5 m 이탈이 필터·연속 샘플·유예 시간을 지나면 잠근다.
- 15초 동안 RSSI가 없으면 신호 소실로 보고 잠금 경로로 들어간다.
- 일시정지 중에는 자동 잠금·해제를 수행하지 않는다.

## 복귀 잠금 해제

- Mac 로그인 비밀번호는 Mac 로그인 Keychain에만 저장한다.
- 입력은 손쉬운 사용 및 macOS 27의 Device Control and Data Access 권한(27.3부터 System & App Protection Override / Accessibility로 분리)을 사용한다.
- 해제 모드 두 가지를 설정에서 고른다.
  1. 근접 상태에서 키보드·트랙패드 입력 시 해제. 기본값.
  2. 근접 감지 즉시 자동 해제.
- 자동 해제를 끄거나 페어링을 해제하면 Keychain 비밀번호를 즉시 삭제한다.
- 화면이 잠겨 있지 않으면 비밀번호를 읽지 않는다.
- 사용자가 직접 잠근 뒤에는 아이폰이 한 번 이탈했다가 다시 근접하기 전까지 자동 해제하지 않는다.

수용 기준:

- 잠금 해제 직전에 1회용 Nonce를 발급하고 HMAC-SHA256 Challenge-Response를 통과해야만 비밀번호를 읽는다.
- Nonce 재사용, TTL 만료, HMAC 변조는 해제를 거부한다.
- 비잠금 상태에서 Keychain 비밀번호 조회 횟수는 0이다.

## 권한과 고지

macOS:

- Bluetooth
- 로그인 Keychain
- Device Control and Data Access / 이후 분리된 입력 제어 권한
- 필요 시 알림

iOS:

- Bluetooth (`NSBluetoothAlwaysUsageDescription`)
- Camera (`NSCameraUsageDescription`)
- Background Modes: `bluetooth-central`
- State Preservation & Restoration

권한 문구는 수집 목적(근접 잠금, QR 페어링)을 한 문장으로 밝힌다.

## Apple HIG 기준 UI 구조

### macOS

HIG의 메뉴바 엑스트라 지침을 따른다.

- 앱이 실행 중이면 메뉴바에 심볼 아이콘을 둔다. 메뉴바 높이는 24 pt이고, 아이콘은 흑백 템플릿으로 라이트/다크 메뉴바에 맞춘다.
- 아이콘을 클릭하면 팝오버가 아니라 메뉴를 연다.
- 메뉴 항목은 현재 상태, 일시정지, 지금 잠금, 설정…, NearMac 종료 순으로 둔다.
- 설정 창은 표준 macOS Settings 창이다. 섹션은 일반, 페어링, 근접, 잠금 해제, 권한.
- 페어링 중에는 설정 창에 QR과 남은 TTL을 보여 준다.
- 앱 메뉴에는 About, Settings…, Quit을 둔다.
- 메뉴바 아이콘은 SF Symbol `laptopcomputer`와 상태 점을 쓴다. 상태 문구는 “근처에 있음 / 자리 비움 / 잠김”이다.
- 일시정지 기본값은 직접 다시 켤 때까지이다.
- 앱은 메뉴바 전용이다 (`LSUIElement = YES`). Dock 아이콘은 두지 않는다.
- 권한 요청은 해당 기능을 처음 켤 때 이유를 설명한 뒤 시스템 설정을 연다. macOS 27.3부터 입력 주입은 System & App Protection Override의 모든 앱 제어가 필요하다.

### iOS

- 첫 실행은 페어링 안내 → 카메라 스캔 → Bluetooth 권한 순이다.
- 기본 화면은 연결 상태, 마지막 근접 시각, 하단의 큰 “Mac 지금 잠그기” 버튼 하나이다. 잠금 해제는 Mac 정책에 맡긴다.
- 설정은 iOS Settings 패턴의 그룹 리스트로 거리 표시 여부, 알림, 페어링 해제를 둔다.
- 백그라운드에서도 상태를 유지해야 하므로, 사용자가 앱을 강제 종료하면 자동 잠금이 약해질 수 있음을 상태 화면에 짧게 알린다.
- Dynamic Type, VoiceOver 레이블, 44 pt 터치 타깃을 지킨다.

## 비범위

- 여러 Mac 또는 여러 iPhone 동시 페어링
- 클라우드 계정, 원격 서버 인증
- Apple Watch 동반 앱
