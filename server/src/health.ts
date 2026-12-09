// GET /health — API Gateway → Cloud Functions → Cloud DB 한 번 왕복 (구축 계획서 4-13 N2).
// 응답에 접속 정보나 오류 원문을 넣지 않는다 (DB 주소·사용자 이름이 새지 않게).
import pg from 'pg';
import { readDbConfig, type DbConfig } from './db.ts';

export interface Http {
  statusCode: number;
  headers: Record<string, string>;
  body: string;
}

/** DB에 SELECT 1을 보내는 함수 (테스트에서 바꿔 끼움) */
export type Ping = (config: DbConfig) => Promise<void>;

export const pgPing: Ping = async (config) => {
  const client = new pg.Client({ ...config, connectionTimeoutMillis: 5000, query_timeout: 5000, ssl: false });
  try {
    await client.connect();
    await client.query('SELECT 1');
  } finally {
    await client.end().catch(() => undefined);
  }
};

const json = (statusCode: number, body: unknown): Http => ({
  statusCode,
  headers: { 'Content-Type': 'application/json; charset=utf-8', 'Cache-Control': 'no-store' },
  body: JSON.stringify(body),
});

/** 오류 종류 — 응답에 넣어도 되는 구분만 (접속 정보·오류 원문은 넣지 않는다) */
export type DbErrorReason = 'timeout' | 'refused' | 'dns' | 'password' | 'access' | 'no-database' | 'ssl' | 'other';

export function dbErrorReason(e: unknown): DbErrorReason {
  const code = typeof e === 'object' && e !== null && 'code' in e ? String((e as { code: unknown }).code) : '';
  const msg = e instanceof Error ? e.message.toLowerCase() : '';
  if (code === '28P01') return 'password'; // 비밀번호가 틀림
  if (code === '28000') return msg.includes('ssl') ? 'ssl' : 'access'; // 접속 허용 목록(Client CIDR)에 없음 · SSL 필요
  if (code === '3D000') return 'no-database'; // DB 이름이 없음
  if (code === 'ETIMEDOUT' || code === 'EHOSTUNREACH' || code === 'ENETUNREACH' || msg.includes('timeout')) return 'timeout'; // ACG·VPC 연결
  if (code === 'ECONNREFUSED') return 'refused';
  if (code === 'ENOTFOUND' || code === 'EAI_AGAIN') return 'dns'; // 도메인을 못 찾음
  if (msg.includes('ssl')) return 'ssl';
  return 'other';
}

export async function health(params: Record<string, unknown>, ping: Ping = pgPing): Promise<Http> {
  const { config, missing } = readDbConfig(params);
  if (!config) return json(500, { db: 'not-configured', missing });
  const started = Date.now();
  try {
    await ping(config);
    return json(200, { db: 'ok', ms: Date.now() - started });
  } catch (e) {
    // 로그에는 종류만 (Cloud Functions 실행 로그) — 응답에는 원문을 넣지 않는다
    const reason = dbErrorReason(e);
    const code = typeof e === 'object' && e !== null && 'code' in e ? String((e as { code: unknown }).code) : '';
    console.error('health: db error', reason, code);
    return json(503, { db: 'error', reason });
  }
}

/** Cloud Functions 진입점 (웹 액션) */
export function main(params: Record<string, unknown>): Promise<Http> {
  return health(params);
}
