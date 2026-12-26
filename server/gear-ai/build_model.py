# -*- coding: utf-8 -*-
"""개발 PC에서 한 번: 서버에 올릴 vision.onnx + classifier.json 만들기 (torch·transformers·scikit-learn 필요, 서버에는 불필요).

  python build_model.py --catalog-emb <카탈로그 특징 .npz> --catalog-labels <종류 .npy> --real <실제 사진 폴더> --out <출력 폴더>

- vision.onnx: SigLIP 2 so400m 이미지 부분 (fp32 — int8 압축은 4차 시험에서 정확도가 절반으로 떨어져 쓰지 않음, 2026-12-26)
- classifier.json: 카탈로그 특징(종류가 분명한 것) + 실제 헬스장 사진 특징(5배 비중)으로 로지스틱 회귀
  실제 사진 폴더: <폴더>/<랫풀다운|시티드로우|체스트프레스|레그프레스|기타>/*.jpg
결과 파일은 저장소에 넣지 않는다 (제조사 사진 학습 허락 전).
"""
import argparse, json, os, sys
import numpy as np

MODEL = 'google/siglip2-so400m-patch14-224'
DIR2CLS = {'랫풀다운': '랫풀다운', '시티드로우': '로우', '체스트프레스': '체스트 프레스', '레그프레스': '레그 프레스', '기타': '기타'}
LABELS = ['랫풀다운', '로우', '체스트 프레스', '레그 프레스', '기타']  # 서버 카탈로그 category와 같은 글자 ('기타' = 목록에 없는 기구)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--catalog-emb', required=True)
    ap.add_argument('--catalog-labels', required=True)
    ap.add_argument('--real', required=True)
    ap.add_argument('--out', required=True)
    a = ap.parse_args()
    sys.stdout.reconfigure(encoding='utf-8', errors='replace')
    os.makedirs(a.out, exist_ok=True)
    import torch
    from transformers import AutoModel, AutoProcessor
    from sklearn.linear_model import LogisticRegression
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import gear_ai

    proc = AutoProcessor.from_pretrained(MODEL)
    onnx_path = os.path.join(a.out, 'vision.onnx')
    if not os.path.exists(onnx_path):
        model = AutoModel.from_pretrained(MODEL).eval()

        class Vision(torch.nn.Module):
            def __init__(s, m):
                super().__init__(); s.m = m

            def forward(s, pixel_values):
                f = s.m.get_image_features(pixel_values=pixel_values)
                f = f.pooler_output if hasattr(f, 'pooler_output') else f
                return torch.nn.functional.normalize(f, dim=-1)
        torch.onnx.export(Vision(model).eval(), (torch.randn(1, 3, 224, 224),), onnx_path, input_names=['pixel_values'], output_names=['emb'],
                          dynamic_axes={'pixel_values': {0: 'n'}, 'emb': {0: 'n'}}, opset_version=17, dynamo=False)
    ip = proc.image_processor
    pre = {'size': 224, 'mean': list(ip.image_mean), 'std': list(ip.image_std), 'resample': int(ip.resample)}

    G = np.load(a.catalog_emb)['emb'].astype(np.float32)
    cl = np.load(a.catalog_labels)
    assert len(G) == len(cl)
    keep = cl != ''
    # 실제 사진 특징은 서버와 같은 길(gear_ai.Model.prep + onnx)로
    tmp = os.path.join(a.out, 'classifier.json')
    json.dump({'labels': LABELS, 'coef': [[0.0] * G.shape[1]] * len(LABELS), 'intercept': [0.0] * len(LABELS), 'preprocess': pre}, open(tmp, 'w'))
    m = gear_ai.Model(a.out)
    Xr, yr = [], []
    for d, c in DIR2CLS.items():
        folder = os.path.join(a.real, d)
        for f in sorted(os.listdir(folder)) if os.path.isdir(folder) else []:
            if f.lower().endswith(('.jpg', '.jpeg', '.png')):
                Xr.append(m.session.run(None, {'pixel_values': m.prep(open(os.path.join(folder, f), 'rb').read())})[0][0]); yr.append(c)
    Xr, yr = np.array(Xr, np.float32), np.array(yr)
    print('카탈로그', int(keep.sum()), '장 · 실제 사진', len(yr), '장')
    clf = LogisticRegression(C=10.0, class_weight='balanced', max_iter=5000).fit(
        np.concatenate([G[keep]] + [Xr] * 5), np.concatenate([cl[keep]] + [yr] * 5))
    idx = [list(clf.classes_).index(c) for c in LABELS]
    json.dump({'name': f'siglip2-so400m + 카탈로그 {int(keep.sum())} + 실제 {len(yr)}', 'labels': LABELS,
               'coef': clf.coef_[idx].round(6).tolist(), 'intercept': clf.intercept_[idx].round(6).tolist(), 'preprocess': pre},
              open(tmp, 'w', encoding='utf-8'), ensure_ascii=False)
    print('만듦:', onnx_path, tmp)


if __name__ == '__main__':
    main()
