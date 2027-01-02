# QR 페어링과 TTL

## Sub-features

- Mac이 `nearmac://pair?p=<base64url>` QR 페이로드를 만든다.
- 유효한 QR은 session ID, 32바이트 시크릿, Service UUID를 복원한다.
- TTL 120초가 지난 QR은 `payloadExpired`로 거부한다.
- 페어링 확인 후 세션은 `monitoring`이 되고, 이 경로에서 잠금 해제 비밀번호는 읽지 않는다.

## How to get to it (user POV)

1. Mac 메뉴바에서 설정…을 연다.
2. 페어링 탭에서 **페어링 QR 만들기**를 누른다.
3. iPhone 앱에서 **Mac QR 코드 스캔**으로 코드를 읽는다.
4. 120초가 지나면 Mac이 QR을 만료 처리하고 다시 만들라고 안내한다.

Core 검증은 QR 이미지와 카메라 대신 `PairingPayload.encodeURI` / `decodeURI`와 `SessionController.startPairing` / `completePairing(confirm:)`을 사용한다.

## Driving it with nearmac-scenario

```bash
.cursor/skills/verify-nearmac-core/helpers/drive.sh pairing-qr-ttl
```

기대:

- 신선한 URI 디코드 성공
- 121초 뒤 `payloadExpired`
- 최종 `state=monitoring`
- `passwordLoadCount=0`

증거: `/tmp/verify-nearmac-core-evidence/pairing-qr-ttl.json`

## Gotchas

- 실제 카메라 스캔과 Keychain 저장은 이 시나리오 범위 밖이다.
- TTL 판정은 `ManualClock`을 사용한다. 벽시계 120초를 기다리지 않는다.
- 이미 페어링된 세션에서 `startPairing`은 `alreadyPaired`가 된다. 이 시나리오는 unpaired에서 시작한다.
