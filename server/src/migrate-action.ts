// migrate 액션 (구축 계획서 4-14) — 배포 뒤 GitHub Actions가 실행. API Gateway에는 연결하지 않는다(웹 액션 아님).
// 결과에 접속 정보·오류 원문을 넣지 않는다.
import { dbErrorReason, errorCode, readDbConfig, withPg, type DbConfig } from './db.ts';
import { migrate, MigrationError, type MigrateResult, type MigrationFile } from './migrate.ts';
import { migrationFiles } from './migrations.gen.ts';

export type MigrateOutcome =
  | ({ ok: true } & MigrateResult)
  | { ok: false; error: string; migration?: string; code?: string; missing?: string[] };

export type Runner = (config: DbConfig, files: MigrationFile[]) => Promise<MigrateResult>;

const pgRunner: Runner = (config, files) => withPg(config, (sql) => migrate(sql, files), 10_000);

export async function runMigrate(params: Record<string, unknown>, run: Runner = pgRunner, files = migrationFiles): Promise<MigrateOutcome> {
  const { config, missing } = readDbConfig(params);
  if (!config) return { ok: false, error: 'not-configured', missing };
  try {
    return { ok: true, ...(await run(config, files)) };
  } catch (e) {
    if (e instanceof MigrationError) {
      console.error('migrate:', e.kind, e.migration, e.pgCode);
      return { ok: false, error: e.kind, migration: e.migration, ...(e.pgCode ? { code: e.pgCode } : {}) };
    }
    const reason = dbErrorReason(e);
    console.error('migrate: db error', reason, errorCode(e));
    return { ok: false, error: reason };
  }
}

/** Cloud Functions 진입점 */
export function main(params: Record<string, unknown>): Promise<MigrateOutcome> {
  return runMigrate(params);
}
