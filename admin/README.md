# GYMVIA 관리자 웹 (admin/)

짐비아 서버 데이터를 PC 브라우저에서 관리하는 **Flutter 웹**. 계획: `docs/GYMVIA-4_구축계획서_r2.docx` 4-8 다 · 4-14 마. 서버는 `server/`의 `admin` 액션(`/admin/...`).

| 명령 (admin/ 에서) | 하는 일 |
|---|---|
| `flutter pub get` | 의존성 (앱 패키지 `fit_link`를 경로로 — CSV 검사 규칙·기구 종류를 앱과 같게) |
| `flutter analyze` · `flutter test` | 분석 · 테스트 (가짜 서버) |
| `flutter run -d chrome` | PC에서 열어 보기 — 로그인 화면에 서버 주소를 직접 적음 |
| `flutter build web --release --dart-define=API_BASE=https://…/gymvia-api/dev` | 배포용 (`build/web/` → Object Storage 버킷 → Global Edge HTTPS, D-028) |

## 화면

- **로그인:** 이메일·비밀번호 → 처음이면 OTP 앱 등록(QR 또는 키 입력) → OTP 6자리. 토큰은 메모리에만 (새로고침하면 다시 로그인, 8시간)
- **처음 설치:** 로그인 화면의 "첫 관리자 만들기" — 콘솔에서 `admin` 액션 디폴트 파라미터에 `ADMIN_BOOTSTRAP`(16자 이상)을 넣고 그 값으로 만든 뒤, **값을 바로 지운다**
- **대시보드**(집계만, D-022) · **헬스장·기구·운동**(추가·고치기·지우기 — 종류·구동방식은 앱이 아는 값만) · **CSV 가져오기**(data/*.csv 4개 → 앱과 같은 검사 → 미리 보기 → 사유 → 적용) · **제보 검토**(정리는 사유 필수) · **공지** · **앱 설정**(JSON) · **관리자 계정**(전체 권한만) · **감사 기록** · **내 계정**(비밀번호 바꾸기)
- 권한: 보기(view) · 운영(ops) · 전체(full) — 메뉴와 버튼이 권한대로 보이고, 서버가 다시 확인

## 주의

- 비밀번호·OTP·토큰은 저장소·브라우저 저장소에 두지 않는다
- 한글 글꼴은 앱의 Pretendard(`packages/fit_link/Pretendard`)를 함께 묶어 쓴다
- 대화상자 입력 칸 컨트롤러는 `Disposer`로 닫힘 애니메이션 뒤에 정리한다 (바로 dispose하면 오류)
