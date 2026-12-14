// DB 접속 정보 — 액션의 디폴트 파라미터(콘솔에서 책임자가 입력·암호화, D-027)로 받는다. 코드·저장소에는 두지 않는다.
import pg from 'pg';
import type { Sql } from './sql.ts';

export interface DbConfig {
  host: string;
  port: number;
  database: string;
  user: string;
  password: string;
}

/** 파라미터에서 접속 정보를 읽는다. 빠진 항목이 있으면 그 이름들을 돌려준다(값은 절대 돌려주지 않음). */
export function readDbConfig(params: Record<string, unknown>): { config?: DbConfig; missing: string[] } {
  const keys = ['DB_HOST', 'DB_NAME', 'DB_USER', 'DB_PASSWORD'] as const;
  const missing: string[] = keys.filter((k) => typeof params[k] !== 'string' || (params[k] as string).trim() === '');
  const port = Number(params.DB_PORT ?? 5432);
  if (!Number.isInteger(port) || port <= 0 || port > 65535) missing.push('DB_PORT');
  if (missing.length > 0) return { missing };
  return {
    missing: [],
    config: {
      host: (params.DB_HOST as string).trim(),
      port,
      database: (params.DB_NAME as string).trim(),
      user: (params.DB_USER as string).trim(),
      password: params.DB_PASSWORD as string,
    },
  };
}

/** 오류 종류 — 응답에 넣어도 되는 구분만 (접속 정보·오류 원문은 넣지 않는다) */
export type DbErrorReason = 'timeout' | 'refused' | 'dns' | 'password' | 'access' | 'no-database' | 'ssl' | 'other';

export const errorCode = (e: unknown): string =>
  typeof e === 'object' && e !== null && 'code' in e ? String((e as { code: unknown }).code) : '';

/** 응답에 넣는 짧은 원인 표시 — 'password', 'other:42P01'(PostgreSQL 오류 코드), 'other:TypeError'처럼. 접속 정보·오류 원문은 넣지 않는다. */
export function errorTag(e: unknown): string {
  const reason = dbErrorReason(e);
  if (reason !== 'other') return reason;
  const code = errorCode(e);
  if (/^[0-9A-Z]{5}$/.test(code)) return `other:${code}`;
  const name = e instanceof Error ? e.name : typeof e;
  return `other:${/^[A-Za-z]{1,40}$/.test(name) ? name : 'unknown'}`;
}

export function dbErrorReason(e: unknown): DbErrorReason {
  const code = errorCode(e);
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

/** pg 클라이언트를 Sql로 */
export const pgSql = (client: pg.ClientBase): Sql => ({
  query: async <R>(text: string, params?: unknown[]) => ({ rows: (await client.query(text, params)).rows as R[] }),
  exec: async (text) => {
    await client.query(text); // 자리 값이 없으면 여러 문장을 한 번에 보낼 수 있음
  },
});

/** 접속 → 일 → 접속 끊기 (함수 실행마다 짧게, 시스템 설계서 3-3) */
export async function withPg<T>(config: DbConfig, work: (sql: Sql) => Promise<T>, timeoutMs = 5000): Promise<T> {
  const client = new pg.Client({ ...config, connectionTimeoutMillis: timeoutMs, ssl: false });
  await client.connect();
  try {
    return await work(pgSql(client));
  } finally {
    await client.end().catch(() => undefined);
  }
}
