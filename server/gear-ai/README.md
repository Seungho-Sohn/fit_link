# 기구 사진 판단 서버 (gear-ai)

헬스장 찾기의 사진 인식(F-SIG-2.1)을 실제로 하는 작은 서버. 2026-12-26 4차 시험(실제 헬스장 사진 47장)에서 처음 보는 헬스장 기준 85%, 후보 2개 안에 정답 94%.

- 모델: SigLIP 2 so400m 이미지 부분(ONNX, fp32 1.7GB — int8 압축은 정확도가 절반이라 안 씀) + 종류 분류기(랫풀다운·로우·체스트 프레스·레그 프레스·기타)
- 위치: NCP 사설 서브넷 서버 1대 (2 vCPU · 4GB, Ubuntu, 월 73,620원 — 2026-12-26 책임자 확인). 공인 IP 없음, api 함수만 접속
- 흐름: 앱 → `POST /ai/gear` (api 액션, 하루 횟수 확인) → 이 서버 `POST /classify` (`X-Gear-Key`) → 종류별 확률 → api가 카탈로그 후보로 바꿈 → 앱 확인 화면(회원이 고름)
- 사진은 메모리에서 판단만 하고 저장·로그 안 함. 사진 1장 약 1~1.5초 (CPU 2개), 메모리 약 2GB

| 파일 | 내용 |
|---|---|
| `gear_ai.py` | 서버 (표준 라이브러리 http.server + onnxruntime) |
| `build_model.py` | 개발 PC에서 `vision.onnx` · `classifier.json` 만들기 (torch·transformers·scikit-learn) |
| `install.sh` | Ubuntu 설치 (venv · systemd `gymvia-gear` · `/etc/gymvia-gear.env`의 키) |
| `test_gear_ai.py` | 작은 가짜 모델로 시험 (CI) |

api 액션 디폴트 파라미터: `GEAR_AI_URL` (`http://<사설 IP>:8080`) · `GEAR_AI_KEY` (서버의 `/etc/gymvia-gear.env`와 같은 값). 없으면 `/ai/gear`는 예전처럼 HCX-005(관리자 웹 앱 설정 `ai.gear.on`이 꺼져 있으면 앱은 데모 후보).
