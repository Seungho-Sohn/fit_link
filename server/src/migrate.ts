// DB 표 정의 적용 (구축 계획서 4-14 다) — db/migrations/NNN_이름.sql을 번호 순서로 한 번씩.
// 파일 하나 = 트랜잭션 하나: 중간에 실패하면 그 파일의 변경은 모두 취소되고 기록도 남지 않는다.
// 이미 적용한 파일을 고치면(체크섬이 다르면) 멈춘다 — 고칠 것은 다음 번호 파일로.
import { createHash } from 'node:crypto';
import { errorCode } from './db.ts';
import type { Sql } from './sql.ts';

export interface MigrationFile {
  name: string; // '001_init'
  sql: string;
}

export interface Migration extends MigrationFile {
  version: number;
  checksum: string;
}

export type MigrationErrorKind = 'bad-name' | 'duplicate' | 'changed' | 'failed';

export class MigrationError extends Error {
  readonly kind: MigrationErrorKind;
  readonly migration: string;
  readonly pgCode: string;
  constructor(kind: MigrationErrorKind, migration: string, pgCode = '') {
    super(`migration ${kind}: ${migration}${pgCode ? ` (${pgCode})` : ''}`);
    this.kind = kind;
    this.migration = migration;
    this.pgCode = pgCode;
  }
}

const namePattern = /^(\d{3})_[a-z0-9_]+$/;

export const checksum = (sql: string): string => createHash('sha256').update(sql.replace(/\r\n/g, '\n')).digest('hex');

/** 파일 이름 검사 + 번호 순 정렬 */
export function prepare(files: MigrationFile[]): Migration[] {
  const seen = new Set<number>();
  return files
    .map((f) => {
      const m = namePattern.exec(f.name);
      if (!m) throw new MigrationError('bad-name', f.name);
      const version = Number(m[1]);
      if (version === 0 || seen.has(version)) throw new MigrationError('duplicate', f.name);
      seen.add(version);
      return { ...f, version, checksum: checksum(f.sql) };
    })
    .sort((a, b) => a.version - b.version);
}

export interface MigrateResult {
  applied: string[]; // 이번에 적용한 파일
  version: number; // 적용 후 DB 버전 (가장 큰 번호)
  ahead: number[]; // DB에는 있는데 이 코드에는 없는 번호 (옛 코드로 실행한 경우)
}

// 두 곳에서 동시에 실행해도 한 번씩만 적용되도록 잠금 (트랜잭션이 끝나면 풀림)
const lockKey = 7302811;

export async function migrate(sql: Sql, files: MigrationFile[]): Promise<MigrateResult> {
  const migrations = prepare(files);
  await sql.exec(`CREATE TABLE IF NOT EXISTS schema_version (
    version    integer PRIMARY KEY,
    name       text NOT NULL,
    checksum   text NOT NULL,
    applied_at timestamptz NOT NULL DEFAULT now()
  )`);
  const applied: string[] = [];
  for (const m of migrations) {
    await sql.exec('BEGIN');
    try {
      await sql.query('SELECT pg_advisory_xact_lock($1)', [lockKey]);
      const { rows } = await sql.query<{ checksum: string }>('SELECT checksum FROM schema_version WHERE version = $1', [m.version]);
      if (rows.length > 0) {
        if (rows[0].checksum !== m.checksum) throw new MigrationError('changed', m.name);
      } else {
        try {
          await sql.exec(m.sql);
        } catch (e) {
          throw new MigrationError('failed', m.name, errorCode(e));
        }
        await sql.query('INSERT INTO schema_version (version, name, checksum) VALUES ($1, $2, $3)', [m.version, m.name, m.checksum]);
        applied.push(m.name);
      }
      await sql.exec('COMMIT');
    } catch (e) {
      await sql.exec('ROLLBACK').catch(() => undefined);
      throw e;
    }
  }
  const { rows } = await sql.query<{ version: number }>('SELECT version FROM schema_version ORDER BY version');
  const known = new Set(migrations.map((m) => m.version));
  return {
    applied,
    version: rows.length > 0 ? Number(rows[rows.length - 1].version) : 0,
    ahead: rows.map((r) => Number(r.version)).filter((v) => !known.has(v)),
  };
}
