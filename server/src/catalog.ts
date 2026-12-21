// 기준 데이터(헬스장·기구·운동·보유 기구) 읽기·바꾸기 — 앱 /catalog와 관리자 웹이 함께 쓴다
import { HttpError } from './http.ts';
import type { Sql } from './sql.ts';

export const idPattern = /^[a-z0-9][a-z0-9-]{0,63}$/;

export interface GymIn {
  id: string;
  name: string;
  lat: number;
  lng: number;
  area: number | null;
  rating: number | null;
  hours: string;
  perk: string;
  chain: string;
}
export interface GearIn {
  id: string;
  brand: string;
  line: string;
  nameKo: string;
  nameEn: string;
  category: string;
  drive: string;
  target: string;
}
export interface ExerciseIn {
  id: string;
  name: string;
  part: string;
  needs: string[];
}
export interface Catalog {
  version: number;
  gyms: GymIn[];
  gear: GearIn[];
  exercises: ExerciseIn[];
  gymGear: Record<string, string[]>;
  /** 승인된 운영자가 보유 기구를 등록한 헬스장 (N7-2) — gymGear가 운영자 목록, 회원 제보로 빼지 않음 */
  operatorGyms: string[];
}

export async function catalogVersion(sql: Sql): Promise<number> {
  const { rows } = await sql.query<{ version: number }>('SELECT version FROM catalog_meta');
  return Number(rows[0]?.version ?? 0);
}

export const bumpCatalog = (sql: Sql) => sql.query('UPDATE catalog_meta SET version = version + 1, updated_at = now()');

export async function loadCatalog(sql: Sql, { operators = true } = {}): Promise<Catalog> {
  const version = await catalogVersion(sql);
  const gyms = await sql.query<Record<string, unknown>>('SELECT id, name, lat, lng, area, rating, hours, perk, chain FROM gyms ORDER BY id');
  const gear = await sql.query<Record<string, unknown>>('SELECT id, brand, line, name_ko, name_en, category, drive, target FROM gear_catalog ORDER BY id');
  const exercises = await sql.query<ExerciseIn>('SELECT id, name, part, needs FROM exercises ORDER BY id');
  const owned = await sql.query<{ gym_id: string; gear_id: string }>('SELECT gym_id, gear_id FROM gym_gear ORDER BY gym_id, gear_id');
  const gymGear: Record<string, string[]> = {};
  for (const r of owned.rows) (gymGear[r.gym_id] ??= []).push(r.gear_id);
  // 운영자 등록이 있으면 기본 목록을 통째로 대신 (목록에서 빠진 기구는 거름)
  const known = new Set(gear.rows.map((g) => g.id as string));
  const operated = operators ? await sql.query<{ gym_id: string; gear: string[] }>('SELECT gym_id, gear FROM operator_gyms ORDER BY gym_id') : { rows: [] };
  for (const r of operated.rows) gymGear[r.gym_id] = r.gear.filter((g) => known.has(g)).sort();
  return {
    version,
    gyms: gyms.rows.map((g) => ({
      id: g.id as string,
      name: g.name as string,
      lat: Number(g.lat),
      lng: Number(g.lng),
      area: g.area === null ? null : Number(g.area),
      rating: g.rating === null ? null : Number(g.rating),
      hours: g.hours as string,
      perk: g.perk as string,
      chain: g.chain as string,
    })),
    gear: gear.rows.map((g) => ({
      id: g.id as string,
      brand: g.brand as string,
      line: g.line as string,
      nameKo: g.name_ko as string,
      nameEn: g.name_en as string,
      category: g.category as string,
      drive: g.drive as string,
      target: g.target as string,
    })),
    exercises: exercises.rows.map((e) => ({ id: e.id, name: e.name, part: e.part, needs: e.needs })),
    gymGear,
    operatorGyms: operated.rows.map((r) => r.gym_id),
  };
}

/* ---------- 입력 검사 (관리자 웹 → 서버) ---------- */

const bad = (msg: string) => new HttpError(400, 'invalid-argument', msg);

function text(v: unknown, what: string, { max = 100, empty = false } = {}): string {
  if (typeof v !== 'string') throw bad(`${what}을(를) 글자로 보내 주세요.`);
  const s = v.trim();
  if (!empty && s === '') throw bad(`${what}이(가) 비어 있어요.`);
  if (s.length > max) throw bad(`${what}은(는) ${max}자까지예요.`);
  return s;
}

function num(v: unknown, what: string, min: number, max: number): number {
  if (typeof v !== 'number' || !Number.isFinite(v) || v < min || v > max) throw bad(`${what}은(는) ${min}~${max} 사이 숫자여야 해요.`);
  return v;
}

export function checkId(id: unknown, what = 'ID'): string {
  if (typeof id !== 'string' || !idPattern.test(id)) throw bad(`${what} "${String(id)}"은(는) 영문 소문자·숫자·-만 쓸 수 있어요.`);
  return id;
}

export function gymIn(id: string, b: Record<string, unknown>): GymIn {
  return {
    id: checkId(id, '헬스장ID'),
    name: text(b.name, '헬스장 이름', { max: 60 }),
    lat: num(b.lat, '위도', 33, 39),
    lng: num(b.lng, '경도', 124, 132),
    area: b.area === null || b.area === undefined ? null : Math.round(num(b.area, '면적(평)', 1, 100000)),
    rating: b.rating === null || b.rating === undefined ? null : Math.round(num(b.rating, '평점', 0, 5) * 10) / 10,
    hours: text(b.hours ?? '', '운영시간', { max: 60, empty: true }),
    perk: text(b.perk ?? '', '대표편의', { max: 60, empty: true }),
    chain: text(b.chain ?? '', '체인', { max: 60, empty: true }),
  };
}

export function gearIn(id: string, b: Record<string, unknown>): GearIn {
  return {
    id: checkId(id, '기구ID'),
    brand: text(b.brand, '브랜드', { max: 60 }),
    line: text(b.line, '제품라인', { max: 60 }),
    nameKo: text(b.nameKo, '이름(한글)', { max: 60 }),
    nameEn: text(b.nameEn, '이름(영문)', { max: 60 }),
    category: text(b.category, '종류', { max: 40 }),
    drive: text(b.drive, '구동방식', { max: 40 }),
    target: text(b.target, '타겟부위', { max: 40 }),
  };
}

export function exerciseIn(id: string, b: Record<string, unknown>): ExerciseIn {
  if (!Array.isArray(b.needs) || b.needs.length === 0 || b.needs.length > 10) throw bad('필요기구종류를 1~10개 보내 주세요.');
  return {
    id: checkId(id, '운동ID'),
    name: text(b.name, '운동', { max: 60 }),
    part: text(b.part, '부위', { max: 20 }),
    needs: b.needs.map((n) => text(n, '필요기구종류', { max: 40 })),
  };
}

export function gearList(v: unknown): string[] {
  if (!Array.isArray(v) || v.length > 500) throw bad('보유 기구 목록(기구ID 배열)을 보내 주세요.');
  return [...new Set(v.map((g) => checkId(g, '기구ID')))];
}

/* ---------- 쓰기 ---------- */

export const upsertGym = (sql: Sql, g: GymIn) =>
  sql.query(
    `INSERT INTO gyms (id, name, lat, lng, area, rating, hours, perk, chain) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
     ON CONFLICT (id) DO UPDATE SET name = EXCLUDED.name, lat = EXCLUDED.lat, lng = EXCLUDED.lng, area = EXCLUDED.area, rating = EXCLUDED.rating,
       hours = EXCLUDED.hours, perk = EXCLUDED.perk, chain = EXCLUDED.chain, updated_at = now()`,
    [g.id, g.name, g.lat, g.lng, g.area, g.rating, g.hours, g.perk, g.chain],
  );

export const upsertGear = (sql: Sql, g: GearIn) =>
  sql.query(
    `INSERT INTO gear_catalog (id, brand, line, name_ko, name_en, category, drive, target) VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
     ON CONFLICT (id) DO UPDATE SET brand = EXCLUDED.brand, line = EXCLUDED.line, name_ko = EXCLUDED.name_ko, name_en = EXCLUDED.name_en,
       category = EXCLUDED.category, drive = EXCLUDED.drive, target = EXCLUDED.target, updated_at = now()`,
    [g.id, g.brand, g.line, g.nameKo, g.nameEn, g.category, g.drive, g.target],
  );

export const upsertExercise = (sql: Sql, e: ExerciseIn) =>
  sql.query(
    `INSERT INTO exercises (id, name, part, needs) VALUES ($1, $2, $3, $4)
     ON CONFLICT (id) DO UPDATE SET name = EXCLUDED.name, part = EXCLUDED.part, needs = EXCLUDED.needs`,
    [e.id, e.name, e.part, e.needs],
  );

/** 헬스장 보유 기구를 이 목록으로 바꾼다 (운영자 등록분은 그대로) */
export async function setGymGear(sql: Sql, gymId: string, gear: string[]): Promise<void> {
  await sql.query("DELETE FROM gym_gear WHERE gym_id = $1 AND source = 'base'", [gymId]);
  for (const g of gear) await sql.query("INSERT INTO gym_gear (gym_id, gear_id, source) VALUES ($1, $2, 'base') ON CONFLICT DO NOTHING", [gymId, g]);
}
