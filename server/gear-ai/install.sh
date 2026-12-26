#!/usr/bin/env bash
# 짐비아 기구 사진 판단 서버 설치 (Ubuntu, root로 한 번 실행). 다시 실행해도 됨.
#   sudo bash install.sh
# 미리 /opt/gymvia-gear/ 에 vision.onnx · classifier.json 을 넣어 두거나, 설치 뒤에 넣고 재시작.
set -euo pipefail
DIR=/opt/gymvia-gear
SRC="$(cd "$(dirname "$0")" && pwd)"

apt-get update -q
DEBIAN_FRONTEND=noninteractive apt-get install -y -q python3 python3-venv
id gymvia-gear >/dev/null 2>&1 || useradd --system --home "$DIR" --shell /usr/sbin/nologin gymvia-gear
mkdir -p "$DIR"
install -m 644 "$SRC/gear_ai.py" "$SRC/requirements.txt" "$DIR/"
python3 -m venv "$DIR/venv"
"$DIR/venv/bin/pip" install -q --upgrade pip
"$DIR/venv/bin/pip" install -q -r "$DIR/requirements.txt"

# 비밀 키 (처음 한 번 만들고, 같은 값을 api 액션의 GEAR_AI_KEY에 넣는다)
ENV=/etc/gymvia-gear.env
if [ ! -f "$ENV" ]; then
  umask 077
  echo "GEAR_AI_KEY=$(head -c 32 /dev/urandom | base64 | tr -d '/+=' | head -c 40)" > "$ENV"
  echo "GEAR_AI_THREADS=2" >> "$ENV"
fi
chmod 600 "$ENV"
chown -R gymvia-gear:gymvia-gear "$DIR"

cat > /etc/systemd/system/gymvia-gear.service <<UNIT
[Unit]
Description=GYMVIA gear photo classifier
After=network.target

[Service]
User=gymvia-gear
EnvironmentFile=$ENV
Environment=GEAR_AI_DIR=$DIR
ExecStart=$DIR/venv/bin/python $DIR/gear_ai.py
Restart=always
RestartSec=5
MemoryMax=3500M
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true

[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable gymvia-gear >/dev/null
if [ -f "$DIR/vision.onnx" ] && [ -f "$DIR/classifier.json" ]; then
  systemctl restart gymvia-gear
  echo "시작함 — 확인: curl -s localhost:8080/health (모델을 읽는 데 30초쯤 걸림)"
else
  echo "모델 파일이 아직 없음 — $DIR 에 vision.onnx · classifier.json 을 넣고: sudo chown gymvia-gear $DIR/*; sudo systemctl restart gymvia-gear"
fi
