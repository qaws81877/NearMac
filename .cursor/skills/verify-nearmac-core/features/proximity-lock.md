# 근접 잠금

## Sub-features

- 착석 중 짧은 몸 가림 스파이크와 복도 통과만으로는 잠그지 않는다.
- 5 m 이탈이 필터·연속 샘플·유예 5초를 지나면 잠근다.
- 15초 동안 RSSI가 없으면 신호 소실로 보고 잠금 경로로 들어간다.
- 잠자기 시 화면을 잠그고 필터를 리셋한다. 복귀 후 30초 이상 갭이면 밴드를 `unknown`으로 되돌리고, 먼 RSSI를 `near`로 보지 않는다.

## How to get to it (user POV)

1. Mac과 iPhone을 페어링한 뒤 책상 앞에 앉는다. 메뉴바는 **근처에 있음**을 보여 준다.
2. 잠깐 몸을 가리거나 복도를 지나도 Mac은 잠기지 않아야 한다.
3. 자리를 떠나 약 5 m 밖으로 나가면 유예 뒤 Mac이 잠기고 메뉴바는 **잠김**이 된다.
4. iPhone 신호가 끊기면 타임아웃 뒤 같은 잠금 경로로 들어간다.
5. Mac이 잠자기에 들어가면 잠기고, 깨어난 뒤에는 근접을 다시 평가한다.

Core 검증은 실제 보행 대신 `RSSIExperiment` 합성 트레이스를 `SessionController.ingestRSSI`에 넣는다.

## Driving it with nearmac-scenario

```bash
.cursor/skills/verify-nearmac-core/helpers/drive.sh proximity-seated
.cursor/skills/verify-nearmac-core/helpers/drive.sh proximity-leave-5m
.cursor/skills/verify-nearmac-core/helpers/drive.sh proximity-signal-loss
.cursor/skills/verify-nearmac-core/helpers/drive.sh proximity-sleep-wake
```

기대:

- `proximity-seated`: `screenLocked=false`, `lockAttempts=0`, `passwordLoadCount=0`
- `proximity-leave-5m`: 최종 `state=locked`, `lockAttempts>=1`, `passwordLoadCount=0`
- `proximity-signal-loss`: `band=signalLost`, `state=locked`, `passwordLoadCount=0`
- `proximity-sleep-wake`: sleep 직후 `state=locked`와 `band=unknown`, 이후 far 샘플이 `near`가 아님, `passwordLoadCount=0`

## Gotchas

- 합성 RSSI는 실제 아이폰 측정값이 아니다. 현장 보정은 별도 기능이다.
- 잠금 경로에서는 Keychain 비밀번호를 읽으면 안 된다.
- 유예 만료는 `tick()`과 `ManualClock.advance`로 진행한다.
- 실제 화면 잠금 API(`SACLockScreenImmediate`)는 호출하지 않는다. `InMemoryScreen`만 사용한다.
