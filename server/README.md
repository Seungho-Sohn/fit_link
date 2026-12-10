# 짐비아 API 서버 (server/)

네이버클라우드 **Cloud Functions(Node.js 22)** 에 올리는 서버 코드. 계획: `docs/GYMVIA-4_구축계획서_r2.docx` 4-13 (N2) · 4-14 (N3).

| 명령 | 하는 일 |
|---|---|
| `npm ci` | 의존성 설치 |
| `npm run check` | TypeScript 타입 검사 |
| `npm run gen` | `db/migrations/*.sql` → `src/migrations.gen.ts` (SQL을 고친 뒤 꼭 실행) |
| `npm test` | 자동 테스트 — `TEST_DATABASE_URL`이 있으면 그 PostgreSQL(CI), 없으면 PGlite(설치 없이 메모리에서 도는 PostgreSQL) |
| `npm run build` | 액션마다 한 파일로 묶기 → `dist/<액션>/index.js` + `package.json` (Cloud Functions에 올릴 파일) |

## 배포 (`.github/workflows/deploy-ncp.yml`, Actions 탭에서 손으로 실행)

- `scripts/deploy.ts`: `dist/<액션>/` → zip → Cloud Functions **v3 PATCH**(`kr-cloudfunctions.apigw.ntruss.com/api/v3`, 서명 v2)로 **코드만** 바꿈 — 디폴트 파라미터·VPC 연결은 그대로(JSON Merge Patch) → `migrate` 액션 실행(`/invoke`) 결과 확인
- 콘솔에서 **파라미터를 암호화한 액션은 API로 바꿀 수 없음(409)** → 그 액션은 "콘솔에서 올릴 것"으로 표시 (결과물 `gymvia-functions`)
- 관리자 웹: `admin/` 빌드(`API_BASE`) → Object Storage(S3 호환, `kr.object.ncloudstorage.com`, 리전 `kr-standard`; 기존 Object Storage는 파일 단위 공개(ACL) — 버킷은 '공개 안 함', 파일만 `--acl public-read`, Global Edge 원본 = 버킷) `aws s3 sync`
- 필요한 설정: Secrets `NCP_ACCESS_KEY`·`NCP_SECRET_KEY`(gymvia-deploy), Variables `NCP_FUNCTIONS_PACKAGE`·`NCP_API_BASE`·`NCP_ADMIN_BUCKET`

## 비밀값 (D-027)

- DB 접속 정보는 **액션의 디폴트 파라미터**로 콘솔에서 책임자가 입력하고 **암호화**를 켠다: `DB_HOST`, `DB_PORT`(기본 5432), `DB_NAME`, `DB_USER`, `DB_PASSWORD`
- 저장소·코드·응답·로그에 비밀번호·DB 주소를 두지 않는다 (오류는 종류만: password · access · no-database · ssl · timeout …)

## 액션

| 액션 | 파일 | 하는 일 |
|---|---|---|
| `health` (N2) | `src/health.ts` | `GET /health` → DB에 `SELECT 1` → `200 {"db":"ok","ms":..}` / DB 오류 `503 {"db":"error","reason":..}` / 설정 없음 `500 {"db":"not-configured","missing":[..]}` — 웹 액션 |
| `api` (N3) | `src/api-action.ts` → `src/app-api.ts` | 앱용 API (아래 표) — 웹 액션, 디폴트 파라미터에 `JWT_SECRET`(32자 이상, 암호화) 추가 |
| `admin` (N3) | `src/admin-action.ts` → `src/admin-api.ts` | 관리자 API (아래) — 웹 액션, 디폴트 파라미터에 `ADMIN_SECRET`(32자 이상, 암호화), 첫 관리자 만들 때만 `ADMIN_BOOTSTRAP`(16자 이상, 만든 뒤 바로 지움) |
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

- **경로는 머리글 `X-Gymvia-Path`로 받는다:** NCP API Gateway(Cloud Functions 연결)는 요청 주소를 함수에 넘기지 않는다(`__ow_path`가 `/`, 경로 변수도 안 옴 — 2026-12-10 실제 확인). 부르는 쪽(관리자 웹·앱)이 주소를 머리글에 한 번 더 담고, 브라우저 시험은 `?_path=/app-config`. 어느 함수로 갈지는 API Gateway 리소스가 정한다(앱 경로 → `api`, `/admin/{proxy+}` → `admin`). 경로를 못 찾으면 404에 `received`(경로·칸 이름만)를 붙인다
- 요청은 NCP Cloud Functions(OpenWhisk) 방식: `__ow_method` · `__ow_path` · `__ow_headers` · `__ow_query` · `__ow_body` — JSON 본문은 params에 합쳐져 와도 되고 원문(`__ow_body`, base64 포함)이어도 됨. 경로는 끝부분으로 맞춰 앞에 스테이지가 붙어도 됨 (`src/http.ts`)
- 오류는 `{code, message}` (code 영문, message 한국어) — 401 `unauthenticated`·`unknown-user`, 400 `invalid-argument`, 404 `not-found`, 405, 500 `not-configured`, 503 `unavailable`. DB 주소·오류 원문은 응답에 넣지 않음
- 없는 주소·설정 오류는 DB에 연결하기 전에 답함

## 관리자 API (`admin` 액션, 구축 계획서 4-8 다 · 4-14)

- **로그인:** `POST /admin/login` `{email, password}` → `{ticket, next: enroll|totp}` (5분) → 처음이면 `POST /admin/totp/enroll`(티켓) → `{otpauthUri, secret}`를 OTP 앱에 등록 → `POST /admin/totp/verify` `{code}`(티켓) → `{token}` (8시간)
  - 비밀번호 scrypt 해시, OTP는 RFC 6238(30초·6자리·SHA1, 앞뒤 30초, 같은 코드 재사용 불가), OTP 비밀은 AES-256-GCM으로 암호화해 저장
  - 비밀번호·OTP를 합쳐 5번 틀리면 15분 잠금, 비밀번호를 바꾸거나 OTP를 초기화하면 이전 토큰 무효
- **첫 관리자:** 디폴트 파라미터에 `ADMIN_BOOTSTRAP`을 넣고 `POST /admin/bootstrap` `{token, email, password}` — 관리자가 하나도 없을 때만, 만든 뒤 값을 지우면 주소가 사라짐(404)
- **권한:** `view`(보기) < `ops`(운영: 기준 데이터·제보 정리·공지·설정) < `full`(+ 관리자 계정). 권한은 요청마다 DB에서 읽음
- **경로:** `/admin/me` · `/admin/password` · `/admin/dashboard`(집계만) · `/admin/catalog` · `/admin/gyms/{id}` · `/admin/gear/{id}` · `/admin/exercises/{id}` · `/admin/catalog/import`(CSV 한 번에, `dryRun` 미리 보기) · `/admin/reports` · `/admin/reports/{gym}/{gear}` · `/admin/notices[/{id}]` · `/admin/config[/{key}]` · `/admin/admins[/{id}[/reset-otp|/password]]` · `/admin/audit`
- **감사 기록:** 모든 변경·로그인·실패를 `audit_logs`에 (누가·무엇을·대상·사유·내용). 지우기·제보 정리·CSV 교체·OTP 초기화는 사유 필수. 비밀번호는 기록하지 않음

## DB 표 정의 (마이그레이션)

- `db/migrations/NNN_이름.sql` (번호 3자리, 소문자·숫자·밑줄) — 번호 순서로 한 번씩, **파일 하나 = 트랜잭션 하나** (실패하면 그 파일 전체 취소)
- 적용 기록은 `schema_version` 표 (번호·이름·체크섬). **이미 적용한 파일은 고치지 않는다** — 체크섬이 다르면 `changed`로 멈춘다. 바꿀 것은 다음 번호 파일로.
- Cloud DB는 Superuser·확장 설치가 안 되므로 PostgreSQL 기본 기능만 쓴다 (CI는 PostgreSQL 17(Cloud DB와 같은 판), PGlite는 최신판으로 같은 테스트)
- 동시에 두 번 실행해도 잠금(`pg_advisory_xact_lock`)으로 한 번씩만 적용
