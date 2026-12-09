// 테스트용 빈 DB — CI는 PostgreSQL 컨테이너(TEST_DATABASE_URL, 테스트마다 새 스키마), PC는 PGlite(설치 없이 메모리에서 도는 PostgreSQL)
import pg from 'pg';
import { PGlite } from '@electric-sql/pglite';
import { pgSql } from '../../src/db.ts';
import type { Sql } from '../../src/sql.ts';

export interface TestDb {
  sql: Sql;
  close(): Promise<void>;
}

export const usingPostgres = !!process.env.TEST_DATABASE_URL;

export async function freshDb(): Promise<TestDb> {
  const url = process.env.TEST_DATABASE_URL;
  if (url) {
    const client = new pg.Client({ connectionString: url });
    await client.connect();
    const schema = `t_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 8)}`;
    await client.query(`CREATE SCHEMA ${schema}`);
    await client.query(`SET search_path TO ${schema}`);
    return {
      sql: pgSql(client),
      close: async () => {
        await client.query(`DROP SCHEMA ${schema} CASCADE`).catch(() => undefined);
        await client.end();
      },
    };
  }
  const db = new PGlite();
  return {
    sql: {
      query: async <R>(text: string, params?: unknown[]) => ({ rows: (await db.query<R>(text, params)).rows }),
      exec: async (text) => {
        await db.exec(text);
      },
    },
    close: () => db.close(),
  };
}

/** PostgreSQL 오류 코드 (23505 고유 키 위반 등) */
export async function pgCodeOf(p: Promise<unknown>): Promise<string> {
  try {
    await p;
  } catch (e) {
    return typeof e === 'object' && e !== null && 'code' in e ? String((e as { code: unknown }).code) : 'no-code';
  }
  return 'no-error';
}
