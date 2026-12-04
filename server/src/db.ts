// DB 접속 정보 — 함수의 기본 파라미터(콘솔에서 책임자가 입력)로 받는다. 코드·저장소에는 두지 않는다.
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
