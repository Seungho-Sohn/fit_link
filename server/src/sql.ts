// DB에 SQL을 보내는 최소 인터페이스 — 운영은 pg(Cloud DB), 테스트는 CI PostgreSQL 또는 PGlite
export interface Sql {
  /** 문장 하나, $1… 자리 값 */
  query<R = Record<string, unknown>>(text: string, params?: unknown[]): Promise<{ rows: R[] }>;
  /** 여러 문장 (자리 값 없음) — 마이그레이션 파일, BEGIN/COMMIT */
  exec(text: string): Promise<void>;
}
