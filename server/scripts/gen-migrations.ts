// db/migrations/*.sql → src/migrations.gen.ts
// Cloud Functions에는 파일 하나(dist/…/index.js)만 올라가므로 SQL을 코드에 넣어 함께 묶는다.
// 직접 고치지 말고 SQL을 고친 뒤 `npm run gen` — test/migrate.test.ts가 둘이 다르면 실패한다.
import { readdirSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';

const root = fileURLToPath(new URL('..', import.meta.url));

export function readMigrationFiles(dir = join(root, 'db', 'migrations')): { name: string; sql: string }[] {
  return readdirSync(dir)
    .filter((f) => f.endsWith('.sql'))
    .sort()
    .map((f) => ({ name: f.replace(/\.sql$/, ''), sql: readFileSync(join(dir, f), 'utf8').replace(/\r\n/g, '\n') }));
}

export function renderMigrations(files: { name: string; sql: string }[]): string {
  const items = files.map((f) => `  { name: ${JSON.stringify(f.name)}, sql: ${JSON.stringify(f.sql)} },`).join('\n');
  return [
    '// 자동 생성 — 직접 고치지 말 것. db/migrations/*.sql을 고친 뒤 `npm run gen`',
    "import type { MigrationFile } from './migrate.ts';",
    '',
    'export const migrationFiles: MigrationFile[] = [',
    items,
    '];',
    '',
  ].join('\n');
}

export const generatedPath = join(root, 'src', 'migrations.gen.ts');

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  writeFileSync(generatedPath, renderMigrations(readMigrationFiles()));
  console.log('wrote', generatedPath);
}
