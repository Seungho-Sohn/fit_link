# -*- coding: utf-8 -*-
"""서버 안에서 판단 서버 확인 (설치 직후): sudo /opt/gymvia-gear/venv/bin/python selftest.py 사진.jpg [사진2.jpg ...]
/etc/gymvia-gear.env의 키로 localhost:8080/classify에 보내고 1·2순위를 보여 준다. 사진은 보내기만 하고 저장하지 않음."""
import base64, json, sys, urllib.request


def key():
    for line in open('/etc/gymvia-gear.env', encoding='utf-8'):
        if line.startswith('GEAR_AI_KEY='):
            return line.split('=', 1)[1].strip()
    sys.exit('GEAR_AI_KEY 없음')


def main():
    k = key()
    with urllib.request.urlopen('http://127.0.0.1:8080/health', timeout=10) as r:
        print('health', json.load(r))
    for path in sys.argv[1:]:
        body = json.dumps({'image': base64.b64encode(open(path, 'rb').read()).decode()}).encode()
        req = urllib.request.Request('http://127.0.0.1:8080/classify', body, {'X-Gear-Key': k, 'Content-Type': 'application/json'})
        with urllib.request.urlopen(req, timeout=60) as r:
            o = json.load(r)
        top = ', '.join(f"{c['label']} {c['p']:.0%}" for c in o['classes'][:2])
        print(f"{path}: {top} ({o['ms']} ms)")


if __name__ == '__main__':
    main()
