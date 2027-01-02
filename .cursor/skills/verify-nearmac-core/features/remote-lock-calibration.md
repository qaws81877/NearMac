# 원격 잠금과 보정

## Sub-features

- iPhone **Mac 지금 잠그기**는 `lock-v1` HMAC이 맞을 때만 수동 잠금과 같이 `manualHold`로 들어간다.
- 변조된 원격 잠금은 화면을 잠그지 않는다.
- 페어링 직후 또는 설정에서 **책상 보정**을 시작하면 10초 동안 RSSI를 모은다.
- 10초가 지나고 샘플이 충분하면 seated median으로 `fineTuneRSSI`를 적용한다.
- 10초 전 `finishCalibration`은 `calibrationInsufficient`다.

## How to get to it (user POV)

1. 페어링된 iPhone 상태 화면 아래 **Mac 지금 잠그기**를 누른다. 연결이 되어 있어야 버튼이 활성화된다.
2. Mac 설정 → 페어링의 **보정 다시 하기**, 또는 근접 탭의 **책상 보정 시작**을 누른다.
3. **책상 앞에 앉으세요** 시트에서 10초를 기다린다. 샘플이 부족하면 다시 시도하라는 메시지가 나온다.

Core 검증은 BLE write 대신 `RemoteLockRequest.sign` / `handleRemoteLock`을 호출하고, 보정은 `startCalibration` → `ingestRSSI` → `finishCalibration` → `applyCalibration` 순서로 진행한다.

## Driving it with nearmac-scenario

```bash
.cursor/skills/verify-nearmac-core/helpers/drive.sh remote-lock
.cursor/skills/verify-nearmac-core/helpers/drive.sh calibration
```

기대:

- `remote-lock`: 변조 요청 후 `screenLocked=false`, 정상 요청 후 `state=manualHold`, `passwordLoadCount=0`
- `calibration`: 5초 시점 finish 실패, 10초 뒤 `fineTuneRSSI=2` (입력 RSSI -56, 3 m 프리셋), `passwordLoadCount=0`

## Gotchas

- 원격 잠금 TTL은 15초다.
- 보정 기본 마진은 seated median − 10 dB enter, 히스테리시스 6 dB다. 3 m 프리셋 enter −68과의 차이가 `fineTuneRSSI`다.
- 실제 10초 UI 타이머와 iPhone RSSI 주기는 앱 코드에 있다. Core는 `ManualClock`으로 시간을 진행한다.
- 원격 잠금도 수동 잠금과 같이 이탈 전 자동 해제를 막는다.
