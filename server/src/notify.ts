// 알림 (D-037) — api·admin이 알림함에 쌓으면 push 액션(Cron)이 FCM으로 보낸다. 여기서는 쌓기만.
// 문구에는 전화번호·메모 같은 개인정보를 넣지 않는다 (FCM을 거쳐 구글 서버를 지나감).
import type { Sql } from './sql.ts';

export interface Notice {
  kind: string;
  title: string;
  body?: string;
  target?: string; // pt.mine · pt.gym:{gymId} · operator · comm:{postId}
}

const cut = (s: string, n: number) => ([...s].length > n ? [...s].slice(0, n - 1).join('') + '…' : s);

/** 알림 쌓기 — 받는 사람이 없으면 아무것도 안 함 */
export async function notify(sql: Sql, userIds: Iterable<string>, n: Notice, at: Date): Promise<number> {
  const ids = [...new Set(userIds)];
  if (ids.length === 0) return 0;
  await sql.query(
    `INSERT INTO notifications (user_id, kind, title, body, target, created_at)
     SELECT u, $2, $3, $4, $5, $6 FROM unnest($1::uuid[]) AS u`,
    [ids, n.kind, cut(n.title, 60), cut(n.body ?? '', 200), n.target ?? '', at.toISOString()],
  );
  return ids.length;
}

/** 헬스장의 승인된 운영자 */
export async function gymOperators(sql: Sql, gymId: string): Promise<string[]> {
  const { rows } = await sql.query<{ user_id: string }>("SELECT user_id FROM operators WHERE gym_id = $1 AND status = 'approved'", [gymId]);
  return rows.map((r) => r.user_id);
}

const wd = ['일', '월', '화', '수', '목', '금', '토'];
/** 한국 시간으로 12월 23일(수) 18:00 */
export function kstWhen(t: Date | string): string {
  const k = new Date(new Date(t).getTime() + 9 * 3600_000);
  const hh = String(k.getUTCHours()).padStart(2, '0'), mm = String(k.getUTCMinutes()).padStart(2, '0');
  return `${k.getUTCMonth() + 1}월 ${k.getUTCDate()}일(${wd[k.getUTCDay()]}) ${hh}:${mm}`;
}
