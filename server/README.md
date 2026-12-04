# 짐비아 API 서버 (server/)

네이버클라우드 **Cloud Functions(Node.js 22)** 에 올리는 서버 코드. 계획: `docs/GYMVIA-4_구축계획서_r2.docx` 4-13 (N2).

| 명령 | 하는 일 |
|---|---|
| `npm ci` | 의존성 설치 |
| `npm run check` | TypeScript 타입 검사 |
| `npm test` | 자동 테스트 (실제 DB 없이) |
| `npm run build` | `dist/index.js` 한 파일로 묶기 (Cloud Functions에 올릴 파일) |

## health 액션 (N2)

- `GET /health` → DB에 `SELECT 1` → `200 {"db":"ok","ms":..}` / DB 오류 `503 {"db":"error"}` / 설정 없음 `500 {"db":"not-configured","missing":[..]}`
- 접속 정보는 **액션의 기본 파라미터**로 콘솔에서 입력: `DB_HOST`, `DB_PORT`(기본 5432), `DB_NAME`, `DB_USER`, `DB_PASSWORD`
  - 저장소·코드·응답에 비밀번호·DB 주소를 두지 않는다
- 올리는 파일: CI의 `gymvia-function-health` 결과물(또는 `npm run build`의 `dist/`) — 런타임 `nodejs:22`, 웹 액션, VPC 연결은 KR-2 함수 서브넷
