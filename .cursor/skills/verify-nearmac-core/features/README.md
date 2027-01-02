# verify-nearmac-core feature map

Core 검증 기능을 사용자 행동 단위로 나눈다. 각 파일의 명령은 `nearmac-scenario`로 실행한다.

| 파일 | 사용자 기능 | 시나리오 |
| --- | --- | --- |
| [pairing-qr-ttl.md](pairing-qr-ttl.md) | QR 페어링과 TTL | `pairing-qr-ttl` |
| [proximity-lock.md](proximity-lock.md) | 착석 유지, 5 m 이탈, 신호 소실, 잠자기 복귀 | `proximity-seated`, `proximity-leave-5m`, `proximity-signal-loss`, `proximity-sleep-wake` |
| [unlock-auth.md](unlock-auth.md) | 잠금 해제 인증, 모드 2가지, 재사용/만료/변조 거부 | `unlock-near-and-input`, `unlock-immediate`, `unlock-reject-reuse`, `unlock-reject-expired`, `unlock-reject-tamper` |
| [manual-lock-pause.md](manual-lock-pause.md) | 수동 잠금과 일시정지 | `manual-lock`, `pause-resume` |
| [remote-lock-calibration.md](remote-lock-calibration.md) | 원격 잠금과 책상 보정 | `remote-lock`, `calibration` |

공통 실행:

```bash
.cursor/skills/verify-nearmac-core/helpers/drive.sh <scenario>
```

증거: `/tmp/verify-nearmac-core-evidence/<scenario>.json`
