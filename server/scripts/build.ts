// 액션마다 파일 하나로 묶기 → dist/<액션>/index.js + package.json (Cloud Functions에 올리는 단위)
import { build } from 'esbuild';
import { mkdirSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';

const root = fileURLToPath(new URL('..', import.meta.url));

export const actions: Record<string, string> = {
  health: 'src/health.ts',
  migrate: 'src/migrate-action.ts',
  api: 'src/api-action.ts',
  admin: 'src/admin-action.ts',
  push: 'src/push-action.ts',
};

for (const [name, entry] of Object.entries(actions)) {
  const out = join(root, 'dist', name);
  mkdirSync(out, { recursive: true });
  await build({
    entryPoints: [join(root, entry)],
    bundle: true,
    platform: 'node',
    target: 'node22',
    format: 'cjs',
    external: ['pg-native'],
    outfile: join(out, 'index.js'),
    logLevel: 'warning',
  });
  writeFileSync(join(out, 'package.json'), JSON.stringify({ type: 'commonjs', main: 'index.js' }));
  console.log('built', name);
}
