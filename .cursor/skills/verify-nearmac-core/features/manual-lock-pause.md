# 수동 잠금과 일시정지

## Sub-features

- **지금 잠금**은 `manualHold`로 들어가고 화면을 잠근다.
- 수동 잠금 뒤에는 아이폰이 한 번 이탈하기 전까지 자동 해제하지 않는다.
- 사용자가 Mac을 직접 잠그면 `noteExternalLock`이 `manualHold`로 맞춘다.
- 일시정지 중에는 자동 잠금·해제와 잠자기 자동 잠금을 수행하지 않는다.
- 다시 시작하면 `monitoring`으로 돌아가고, 이후 이탈은 다시 잠근다.

## How to get to it (user POV)

1. 메뉴바 메뉴에서 **지금 잠금**을 누른다. Mac이 잠기고, 바로 앞에 있어도 자동으로 풀리지 않는다.
2. 한 번 멀어졌다가 다시 가까이 온 뒤에야 정책에 따라 해제된다.
3. 메뉴바 또는 설정 일반 탭에서 **일시정지**를 켠다. 다시 켤 때까지 자동 잠금·해제가 멈춘다.
4. **다시 시작**을 누르면 근접 잠금이 재개된다.

## Driving it with nearmac-scenario

```bash
.cursor/skills/verify-nearmac-core/helpers/drive.sh manual-lock
.cursor/skills/verify-nearmac-core/helpers/drive.sh pause-resume
```

기대:

- `manual-lock`: `handleManualLock` 뒤 `state=manualHold`, `screenLocked=true`, 이탈 전 `passwordLoadCount=0`
- `pause-resume`: 일시정지 중 far RSSI와 sleep 뒤에도 `state=paused`, `lockAttempts=0`. 재개 후 far + grace면 `state=locked`

## Gotchas

- 일시정지는 `SessionSettings.paused`를 `updateSettings`로 바꾼다. 별도 pause 메서드는 없다.
- 아키텍처 상태도는 재개 후 `monitoring`으로 돌아간다고 적혀 있다. 잠긴 화면 표시는 앱이 `screenLocked`를 함께 본다.
- 메뉴바 클릭 자체는 이 스킬이 구동하지 않는다.
