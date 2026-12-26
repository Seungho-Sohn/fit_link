# -*- coding: utf-8 -*-
"""gear_ai.py 시험 — 진짜 모델 대신 작은 ONNX(색 평균 3개 = 특징)로. 실행: python -m unittest test_gear_ai (numpy·pillow·onnxruntime·onnx)"""
import base64, io, json, os, tempfile, threading, unittest, urllib.error, urllib.request
from http.server import ThreadingHTTPServer

import numpy as np
import onnx
from onnx import TensorProto, helper
from PIL import Image

import gear_ai

KEY = 'k' * 40
LABELS = ['랫풀다운', '로우', '체스트 프레스', '레그 프레스', '기타']


def tiny_model(folder):
    g = helper.make_graph(
        [helper.make_node('GlobalAveragePool', ['pixel_values'], ['p']), helper.make_node('Flatten', ['p'], ['emb'])],
        'tiny', [helper.make_tensor_value_info('pixel_values', TensorProto.FLOAT, ['n', 3, 224, 224])],
        [helper.make_tensor_value_info('emb', TensorProto.FLOAT, ['n', 3])])
    m = helper.make_model(g, opset_imports=[helper.make_opsetid('', 17)])
    m.ir_version = 9
    onnx.save(m, os.path.join(folder, 'vision.onnx'))
    # 빨강이 강하면 랫풀다운, 초록이면 로우, 파랑이면 체스트 프레스
    coef = [[5, -5, -5], [-5, 5, -5], [-5, -5, 5], [0, 0, 0], [0, 0, 0]]
    json.dump({'name': 'tiny', 'labels': LABELS, 'coef': coef, 'intercept': [0] * 5,
               'preprocess': {'size': 224, 'mean': [0.5] * 3, 'std': [0.5] * 3, 'resample': 2}}, open(os.path.join(folder, 'classifier.json'), 'w', encoding='utf-8'))


def photo(color, fmt='JPEG'):
    b = io.BytesIO(); Image.new('RGB', (300, 400), color).save(b, fmt); return b.getvalue()


class GearAiTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.dir = tempfile.TemporaryDirectory()
        tiny_model(cls.dir.name)
        cls.model = gear_ai.Model(cls.dir.name, threads=1)
        cls.srv = ThreadingHTTPServer(('127.0.0.1', 0), gear_ai.make_handler(cls.model, KEY))
        threading.Thread(target=cls.srv.serve_forever, daemon=True).start()
        cls.url = f'http://127.0.0.1:{cls.srv.server_port}'

    @classmethod
    def tearDownClass(cls):
        cls.srv.shutdown(); cls.srv.server_close(); cls.dir.cleanup()

    def post(self, body, key=KEY):
        data = body if isinstance(body, bytes) else json.dumps(body).encode()
        r = urllib.request.Request(self.url + '/classify', data, {'X-Gear-Key': key, 'Content-Type': 'application/json'})
        try:
            with urllib.request.urlopen(r) as res:
                return res.status, json.load(res)
        except urllib.error.HTTPError as e:
            return e.code, json.load(e)

    def test_classify_colors(self):
        for color, want in [((255, 0, 0), '랫풀다운'), ((0, 255, 0), '로우'), ((0, 0, 255), '체스트 프레스')]:
            st, body = self.post({'image': base64.b64encode(photo(color)).decode()})
            self.assertEqual(st, 200)
            self.assertEqual(body['classes'][0]['label'], want)
            self.assertEqual(len(body['classes']), 5)
            self.assertAlmostEqual(sum(c['p'] for c in body['classes']), 1, places=2)
        st, body = self.post({'image': base64.b64encode(photo((255, 0, 0), 'PNG')).decode()})
        self.assertEqual((st, body['classes'][0]['label']), (200, '랫풀다운'))

    def test_rejects(self):
        img = base64.b64encode(photo((255, 0, 0))).decode()
        self.assertEqual(self.post({'image': img}, key='wrong')[0], 401)
        self.assertEqual(self.post({'image': img}, key='')[0], 401)
        self.assertEqual(self.post({'image': '###'})[1]['code'], 'invalid-argument')
        self.assertEqual(self.post({'nope': 1})[1]['code'], 'invalid-argument')
        self.assertEqual(self.post({'image': base64.b64encode(b'not an image').decode()})[1]['code'], 'bad-image')
        b = io.BytesIO(); Image.new('RGB', (10, 10)).save(b, 'GIF')
        self.assertEqual(self.post({'image': base64.b64encode(b.getvalue()).decode()})[1]['code'], 'bad-image')  # jpg·png만
        try:  # 너무 큰 요청은 본문을 읽지 않고 413 + 끊기 (보내던 쪽은 연결 끊김으로 볼 수도 있음)
            self.assertEqual(self.post(b'x' * (gear_ai.MAX_BODY + 1))[0], 413)
        except (ConnectionError, urllib.error.URLError):
            pass

    def test_health_and_paths(self):
        with urllib.request.urlopen(self.url + '/health') as r:
            self.assertEqual(json.load(r), {'ok': True, 'model': 'tiny'})
        with self.assertRaises(urllib.error.HTTPError) as e:
            urllib.request.urlopen(self.url + '/nope')
        self.assertEqual(e.exception.code, 404)


if __name__ == '__main__':
    unittest.main()
