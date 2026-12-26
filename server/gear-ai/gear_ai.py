# -*- coding: utf-8 -*-
"""짐비아 기구 사진 판단 서버 (구축 계획서 4-17 자, 2026-12-26 4차 시험 85%).

NCP 사설 서브넷의 서버 1대(2 vCPU · 4GB, Ubuntu)에서 돈다. 인터넷에 공개하지 않고 api 함수만 부른다.
  POST /classify  {"image": "<base64 jpg/png>"}  헤더 X-Gear-Key: <GEAR_AI_KEY>
  → 200 {"classes": [{"label": "랫풀다운", "p": 0.91}, ...(확률 높은 순, 5개)], "ms": 950}
  GET /health → 200 {"ok": true, "model": "..."}
사진은 메모리에서 판단만 하고 저장·기록하지 않는다 (로그에도 남기지 않음).

파일 (저장소 밖, 서버의 /opt/gymvia-gear/):
  vision.onnx     SigLIP 2 so400m 이미지 부분 (export_model.py로 만듦, Apache 2.0)
  classifier.json 종류 분류기 (카탈로그 + 실제 헬스장 사진으로 학습 — 제조사 사진 허락 전이라 공개 저장소에 넣지 않음)
환경 변수: GEAR_AI_KEY(필수, 32자 이상) · GEAR_AI_DIR(기본 /opt/gymvia-gear) · GEAR_AI_PORT(기본 8080) · GEAR_AI_THREADS(기본 CPU 수)
의존: python3, numpy, pillow, onnxruntime (requirements.txt)
"""
import base64, binascii, hmac, io, json, os, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

import numpy as np
import onnxruntime as ort
from PIL import Image, ImageOps

MAX_BODY = 1_500_000  # api가 보내는 base64 최대 1,000,000자 + 여유
MAX_PIXELS = 40_000_000  # 압축 폭탄 막기
Image.MAX_IMAGE_PIXELS = MAX_PIXELS


class Model:
    def __init__(self, folder, threads=None):
        with open(os.path.join(folder, 'classifier.json'), encoding='utf-8') as f:
            pp = json.load(f)
        self.labels = pp['labels']
        self.coef = np.asarray(pp['coef'], np.float32)  # (종류 수, 특징 수)
        self.bias = np.asarray(pp['intercept'], np.float32)
        self.size = int(pp['preprocess']['size'])
        self.mean = np.asarray(pp['preprocess']['mean'], np.float32)
        self.std = np.asarray(pp['preprocess']['std'], np.float32)
        self.resample = Image.Resampling(int(pp['preprocess']['resample']))
        self.name = pp.get('name', '')
        so = ort.SessionOptions()
        so.intra_op_num_threads = threads or os.cpu_count() or 2
        so.inter_op_num_threads = 1
        self.session = ort.InferenceSession(os.path.join(folder, 'vision.onnx'), so, providers=['CPUExecutionProvider'])
        self.lock = threading.Lock()  # CPU 2개 — 한 번에 한 장씩

    def prep(self, data: bytes):
        im = Image.open(io.BytesIO(data))
        if im.format not in ('JPEG', 'PNG'):
            raise ValueError('format')
        im = ImageOps.exif_transpose(im).convert('RGB').resize((self.size, self.size), self.resample)
        a = (np.asarray(im, np.float32) / 255.0 - self.mean) / self.std
        return a.transpose(2, 0, 1)[None]

    def classify(self, data: bytes):
        x = self.prep(data)
        with self.lock:
            emb = self.session.run(None, {'pixel_values': x})[0][0]
        z = self.coef @ emb + self.bias
        p = np.exp(z - z.max()); p /= p.sum()
        order = np.argsort(-p)
        return [{'label': self.labels[i], 'p': round(float(p[i]), 4)} for i in order]


def make_handler(model, key):
    class H(BaseHTTPRequestHandler):
        server_version = 'gymvia-gear'
        sys_version = ''

        def log_message(self, *a):  # 요청 기록 안 남김 (사진·주소)
            pass

        def send(self, code, body):
            b = json.dumps(body, ensure_ascii=False).encode('utf-8')
            self.send_response(code)
            self.send_header('Content-Type', 'application/json; charset=utf-8')
            self.send_header('Content-Length', str(len(b)))
            self.end_headers()
            self.wfile.write(b)

        def do_GET(self):
            if self.path == '/health':
                return self.send(200, {'ok': True, 'model': model.name})
            self.send(404, {'code': 'not-found'})

        def do_POST(self):
            if self.path != '/classify':
                return self.send(404, {'code': 'not-found'})
            if not hmac.compare_digest(self.headers.get('X-Gear-Key', ''), key):
                return self.send(401, {'code': 'unauthenticated'})
            n = int(self.headers.get('Content-Length') or 0)
            if n <= 0 or n > MAX_BODY:
                self.close_connection = True  # 본문을 읽지 않고 끊음
                return self.send(413, {'code': 'too-large'})
            try:
                body = json.loads(self.rfile.read(n))
                data = base64.b64decode(body['image'], validate=True)
            except (ValueError, KeyError, TypeError, binascii.Error):
                return self.send(400, {'code': 'invalid-argument'})
            t0 = time.perf_counter()
            try:
                classes = model.classify(data)
            except Exception:  # 깨진 사진·지원 안 하는 형식
                return self.send(400, {'code': 'bad-image'})
            self.send(200, {'classes': classes, 'ms': round((time.perf_counter() - t0) * 1000)})
    return H


def main():
    key = os.environ.get('GEAR_AI_KEY', '')
    if len(key) < 32:
        sys.exit('GEAR_AI_KEY(32자 이상)를 설정하세요')
    folder = os.environ.get('GEAR_AI_DIR', '/opt/gymvia-gear')
    threads = int(os.environ.get('GEAR_AI_THREADS') or 0) or None
    model = Model(folder, threads)
    port = int(os.environ.get('GEAR_AI_PORT', '8080'))
    srv = ThreadingHTTPServer(('0.0.0.0', port), make_handler(model, key))
    print(f'gymvia-gear: {model.name} · 포트 {port}', flush=True)
    srv.serve_forever()


if __name__ == '__main__':
    main()
