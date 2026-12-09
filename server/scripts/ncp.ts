// 네이버클라우드 API 호출 도구 (배포용, GitHub Actions에서만) — 서명 v2, Cloud Functions v3, zip 만들기
// 인증키는 환경 변수 NCP_ACCESS_KEY · NCP_SECRET_KEY (GitHub Secrets, gymvia-deploy 서브 계정) — 출력에 남기지 않는다.
import { createHmac } from 'node:crypto';
import { crc32, deflateRawSync } from 'node:zlib';

/** 서명: base64(HMAC-SHA256(secret, "METHOD uri\ntimestamp\naccessKey")) — uri는 경로+쿼리 (호스트 없음) */
export function signature(method: string, uri: string, timestamp: string, accessKey: string, secretKey: string): string {
  return createHmac('sha256', secretKey).update(`${method} ${uri}\n${timestamp}\n${accessKey}`).digest('base64');
}

export interface NcpKeys {
  accessKey: string;
  secretKey: string;
}

export interface NcpResponse {
  status: number;
  body: any;
}

export type Fetch = (url: string, init: { method: string; headers: Record<string, string>; body?: string }) => Promise<{ status: number; text(): Promise<string> }>;

export async function ncpRequest(keys: NcpKeys, method: string, host: string, uri: string, body?: unknown, fetchFn: Fetch = fetch as unknown as Fetch): Promise<NcpResponse> {
  const timestamp = String(Date.now());
  const headers: Record<string, string> = {
    'x-ncp-apigw-timestamp': timestamp,
    'x-ncp-iam-access-key': keys.accessKey,
    'x-ncp-apigw-signature-v2': signature(method, uri, timestamp, keys.accessKey, keys.secretKey),
    'x-ncp-lang': 'ko-KR',
  };
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  const res = await fetchFn(`${host}${uri}`, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
  const text = await res.text();
  let parsed: unknown = text;
  try {
    parsed = text ? JSON.parse(text) : {};
  } catch {
    // 그대로 글자로
  }
  return { status: res.status, body: parsed };
}

/* ---------- zip (압축, 폴더 없이 파일 몇 개) — Cloud Functions에 올리는 함수 파일 ---------- */

export function zip(files: { name: string; data: Buffer }[]): Buffer {
  const parts: Buffer[] = [];
  const central: Buffer[] = [];
  let offset = 0;
  for (const f of files) {
    const name = Buffer.from(f.name, 'utf8');
    const packed = deflateRawSync(f.data);
    const crc = crc32(f.data);
    const local = Buffer.alloc(30);
    local.writeUInt32LE(0x04034b50, 0);
    local.writeUInt16LE(20, 4); // 필요한 버전
    local.writeUInt16LE(0x0800, 6); // 파일 이름 UTF-8
    local.writeUInt16LE(8, 8); // deflate
    local.writeUInt32LE(0, 10); // 시각 (0)
    local.writeUInt32LE(crc, 14);
    local.writeUInt32LE(packed.length, 18);
    local.writeUInt32LE(f.data.length, 22);
    local.writeUInt16LE(name.length, 26);
    local.writeUInt16LE(0, 28);
    parts.push(local, name, packed);
    const dir = Buffer.alloc(46);
    dir.writeUInt32LE(0x02014b50, 0);
    dir.writeUInt16LE(20, 4);
    dir.writeUInt16LE(20, 6);
    dir.writeUInt16LE(0x0800, 8);
    dir.writeUInt16LE(8, 10);
    dir.writeUInt32LE(0, 12);
    dir.writeUInt32LE(crc, 16);
    dir.writeUInt32LE(packed.length, 20);
    dir.writeUInt32LE(f.data.length, 24);
    dir.writeUInt16LE(name.length, 28);
    dir.writeUInt32LE(offset, 42);
    central.push(dir, name);
    offset += local.length + name.length + packed.length;
  }
  const dirBuf = Buffer.concat(central);
  const end = Buffer.alloc(22);
  end.writeUInt32LE(0x06054b50, 0);
  end.writeUInt16LE(files.length, 8);
  end.writeUInt16LE(files.length, 10);
  end.writeUInt32LE(dirBuf.length, 12);
  end.writeUInt32LE(offset, 16);
  return Buffer.concat([...parts, dirBuf, end]);
}
