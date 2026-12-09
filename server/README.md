# 짐비아 API 서버 (server/)

네이버클라우드 **Cloud Functions(Node.js 22)** 에 올리는 서버 코드. 계획: `docs/GYMVIA-4_구축계획서_r2.docx` 4-13 (N2) · 4-14 (N3).

| 명령 | 하는 일 |
|---|---|
| `npm ci` | 의존성 설치 |
| `npm run check` | TypeScript 타입 검사 |
| `npm run gen` | `db/migrations/*.sql` → `src/migrations.gen.ts` (SQL을 고친 뒤 꼭 실행) |
| `npm test` | 자동 테스트 — `TEST_DATABASE_URL`이 있으면 그 PostgreSQL(CI), 없으면 PGlite(설치 없이 메모리에서 도는 PostgreSQL) |
| `npm run build` | 액션마다 한 파일로 묶기 → `dist/<액션>/index.js` + `package.json` (Cloud Functions에 올릴 파일) |

## 비밀값 (D-027)

- DB 접속 정보는 **액션의 디폴트 파라미터**로 콘솔에서 책임자가 입력하고 **암호화**를 켠다: `DB_HOST`, `DB_PORT`(기본 5432), `DB_NAME`, `DB_USER`, `DB_PASSWORD`
- 저장소·코드·응답·로그에 비밀번호·DB 주소를 두지 않는다 (오류는 종류만: password · access · no-database · ssl · timeout …)

## 액션

| 액션 | 파일 | 하는 일 |
|---|---|---|
| `health` (N2) | `src/health.ts` | `GET /health` → DB에 `SELECT 1` → `200 {"db":"ok","ms":..}` / DB 오류 `503 {"db":"error","reason":..}` / 설정 없음 `500 {"db":"not-configured","missing":[..]}` — 웹 액션 |
| `api` (N3) | `src/api-action.ts` → `src/app-api.ts` | 앱용 API (아래 표) — 웹 액션, 디폴트 파라미터에 `JWT_SECRET`(32자 이상, 암호화) 추가 |
| `migrate` (N3) | `src/migrate-action.ts` | DB 표 정의 적용 → `{"ok":true,"applied":[..],"version":N,"ahead":[]}` / `{"ok":false,"error":..}` — **웹 액션 아님**, API Gateway에 연결하지 않음 (배포 후 실행) |

- 올리는 파일: CI 결과물 `gymvia-function-<액션>` (또는 `npm run build`의 `dist/<액션>/`) — 런타임 `nodejs:22`, VPC 연결은 KR-2 함수 서브넷

## 앱용 API (`api` 액션, 구축 계획서 4-14 라)

| API | 인증 | 하는 일 |
|---|---|---|
| `POST /auth/anonymous` `{deviceId}` | 없음 | 기기 ID(16~128자, 영문·숫자·`-_`) → 익명 사용자 + 토큰(JWT HS256, 30일). 기기 ID는 해시로만 저장 |
| `GET /gear-reports?since=` | 토큰 | 제보 목록 `{reports:[{gym,gear,present,at,mine}],serverTime,full}` — 다른 사람의 사용자 ID는 내보내지 않음 |
| `PUT /gear-reports/{gym}/{gear}` `{present}` | 토큰 | 내 제보 쓰기 (같은 헬스장·기구는 한 줄, 다시 보내면 바뀜) |
| `DELETE /gear-reports/mine` | 토큰 | 내 제보 모두 지우기 `{deleted}` |
| `GET /catalog?version=` | 토큰 | 기준 데이터 — 앱 버전이 최신이면 `{version,changed:false}`, 아니면 헬스장·기구·운동·보유 기구 전체 |
| `GET /app-config` | 없음 | 설정값 `{config}` + 지금 보이는 공지 `{notices}` |

- 요청은 NCP Cloud Functions(OpenWhisk) 방식: `__ow_method` · `__ow_path` · `__ow_headers` · `__ow_query` · `__ow_body` — JSON 본문은 params에 합쳐져 와도 되고 원문(`__ow_body`, base64 포함)이어도 됨. 경로는 끝부분으로 맞춰 앞에 스테이지가 붙어도 됨 (`src/http.ts`)
- 오류는 `{code, message}` (code 영문, message 한국어) — 401 `unauthenticated`·`unknown-user`, 400 `invalid-argument`, 404 `not-found`, 405, 500 `not-configured`, 503 `unavailable`. DB 주소·오류 원문은 응답에 넣지 않음
- 없는 주소·설정 오류는 DB에 연결하기 전에 답함

## DB 표 정의 (마이그레이션)

- `db/migrations/NNN_이름.sql` (번호 3자리, 소문자·숫자·밑줄) — 번호 순서로 한 번씩, **파일 하나 = 트랜잭션 하나** (실패하면 그 파일 전체 취소)
- 적용 기록은 `schema_version` 표 (번호·이름·체크섬). **이미 적용한 파일은 고치지 않는다** — 체크섬이 다르면 `changed`로 멈춘다. 바꿀 것은 다음 번호 파일로.
- Cloud DB는 Superuser·확장 설치가 안 되므로 PostgreSQL 기본 기능만 쓴다 (CI는 PostgreSQL 17(Cloud DB와 같은 판), PGlite는 최신판으로 같은 테스트)
- 동시에 두 번 실행해도 잠금(`pg_advisory_xact_lock`)으로 한 번씩만 적용
