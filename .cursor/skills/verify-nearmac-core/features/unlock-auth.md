# 잠금 해제 인증

## Sub-features

- 기본 모드 `nearAndInput`: 잠긴 화면 + 근접 + 키보드/트랙패드 입력 후에만 챌린지를 발급한다.
- 모드 `immediateOnNear`: 잠긴 화면에서 근접이 회복되면 입력 없이 챌린지를 발급한다.
- 해제 직전에 1회용 nonce를 만들고 HMAC-SHA256 응답이 맞을 때만 비밀번호를 읽는다.
- nonce 재사용, TTL 만료, HMAC 변조는 해제를 거부한다.
- 화면이 잠겨 있지 않으면 비밀번호 조회 횟수는 0이다.

## How to get to it (user POV)

1. 설정 → 잠금 해제에서 자동 잠금 해제를 켜고 Mac 로그인 비밀번호를 저장한다.
2. 해제 모드를 **근처 + 입력 (기본)** 또는 **근처에 오면 즉시 해제**로 고른다.
3. 자리를 비워 Mac이 잠기게 한 뒤 다시 앉는다.
4. 기본 모드에서는 키보드나 트랙패드를 건드린 뒤에 잠금이 풀린다. 즉시 모드에서는 근처에 오면 풀린다.
5. 잘못된 응답이나 늦은 응답이면 Mac은 잠긴 채로 남는다.

Core 검증은 `issueUnlockChallenge`가 아니라 정책 경로(`noteUserInput` / `tick`)로 챌린지를 만들고, iPhone 역할은 `SessionController.respond(to:)`로 서명한다.

## Driving it with nearmac-scenario

```bash
.cursor/skills/verify-nearmac-core/helpers/drive.sh unlock-near-and-input
.cursor/skills/verify-nearmac-core/helpers/drive.sh unlock-immediate
.cursor/skills/verify-nearmac-core/helpers/drive.sh unlock-reject-reuse
.cursor/skills/verify-nearmac-core/helpers/drive.sh unlock-reject-expired
.cursor/skills/verify-nearmac-core/helpers/drive.sh unlock-reject-tamper
```

기대:

- 성공 해제: `screenLocked=false`, `passwordLoadCount=1`, `unlockAttempts>=1`
- `nearAndInput`에서 입력 전: challenge 없음, `passwordLoadCount=0`
- 재사용/만료/변조: `screenLocked=true`, 성공 해제 이후에만 조회 횟수가 늘고 거부 시에는 늘지 않음
- 만료·변조: `passwordLoadCount=0`

## Gotchas

- Challenge TTL 기본값은 8초다. 만료 시나리오는 9초를 진행한다.
- 변조 실패도 nonce를 소모한다. 같은 nonce로 다시 성공시킬 수 없다.
- 실제 손쉬운 사용 권한과 키 입력 주입은 증명하지 않는다.
- `unlockHardwareReady`가 false이면 챌린지를 만들지 않는다. 시나리오 기본값은 true다.
