# 요트 다이스 온라인 — Render 배포 안내

## 구성

이 프로젝트는 Godot 4 웹 게임과 Node.js 22 + `ws` 기반 WebSocket 서버를 한 Render Web Service에서 제공합니다. Render가 HTTPS를 종료하고, 같은 호스트의 `/ws` 경로에서 WSS 연결을 처리합니다. `/multiplayer/bootstrap.json`은 현재 Render 호스트에 맞는 접속 주소를 반환하므로 별도 프론트엔드 도메인이나 계정은 필요하지 않습니다.

## Render에 올리기

1. 이 프로젝트 전체를 GitHub 저장소에 올립니다. 제공된 Render ZIP에는 Godot의 WASM/PCK 로컬 사본이 있는 `render-site/`가 포함되어 있습니다. Manus 호스팅 전용 파일 URL은 로컬 상대 경로로 바뀌어 있습니다.
2. Render Dashboard에서 **New → Blueprint**를 선택하고 저장소의 `render.yaml`을 연결합니다.
3. Blueprint가 `yacht-dice-online` Web Service를 만들도록 확인합니다. WebSocket 주소는 Render 요청 호스트에서 자동 구성됩니다. 별도 도메인을 쓰는 경우에만 Render 대시보드에서 선택적으로 `PUBLIC_WS_URL=wss://도메인/ws`를 추가합니다.
4. 배포 후 `https://<서비스주소>/healthz`를 열어 `ok: true`인지 확인합니다. `/multiplayer/bootstrap.json`에서 `build`와 `wss://<서비스주소>/ws`가 나오는지도 확인합니다.
5. 게임 주소를 친구에게 보내거나 로비에서 만든 방 코드를 공유합니다. 초대 링크에는 방 코드만 포함되며 재접속 토큰은 포함되지 않습니다.

## 로컬 서버 개발

```bash
cd server
corepack enable
pnpm install --frozen-lockfile
pnpm test
STATIC_ROOT=../render-site PORT=8787 pnpm start
```

브라우저 빌드의 bootstrap endpoint는 서버가 제공하며, Render 배포는 `render.yaml`의 `STATIC_ROOT=render-site`를 통해 독립형 `render-site/`를 서비스합니다. `site/`는 Manus 관리 Preview용이며, Manus 전용 CDN URL이 포함되므로 Render에서는 사용하지 않습니다. 새 버전을 만들려면 Manus Game Preview를 빌드하고, 해당 release의 `dist/.release/index.wasm` 및 `index.pck`를 준비한 뒤 `node tools/package_render.mjs`를 실행합니다.

## 게임 규칙과 운영상 제한

새 방은 로비에서 정원을 2–15명으로 설정할 수 있으며, 방 코드를 통해 입장합니다. 정원이 찬 뒤 입장한 사람은 관전자로 연결됩니다. 서버가 주사위 결과·턴·홀드·점수 계산을 결정합니다. 참가자가 각 카테고리를 한 번씩 기록하면 게임이 끝나고 총점으로 승자를 정합니다. 점수는 게임 동안만 유지됩니다. 이 첫 버전은 로그인, 순위표, 데이터베이스와 영구 저장을 포함하지 않습니다. Render 프로세스가 재시작되거나 새 배포가 일어나면 메모리에 있는 진행 중인 방과 점수가 초기화됩니다.

이 저장소에는 Manus 프로젝트 메타데이터와 원본 Godot 소스도 포함되어 있습니다. Render에서 실행할 정적 게임은 `render-site/`, 서버 코드는 `server/`에 있습니다. 비공개 키나 재접속 토큰을 저장소에 커밋하지 마세요.
