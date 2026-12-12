// Impor satu kali direktori klinik Kota Medan dari OpenStreetMap menjadi migrasi SQL.
//   node tool/import_osm.mjs [berkas-keluaran.sql]
// Aplikasi tidak pernah memanggil Overpass; hanya skrip ini, sekali, lalu SQL-nya di-commit.
// Data © kontributor OpenStreetMap, lisensi ODbL (https://www.openstreetmap.org/copyright).
import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

export const DISTRICT_NAMES = [
  'Medan Amplas', 'Medan Area', 'Medan Barat', 'Medan Baru', 'Medan Belawan', 'Medan Deli', 'Medan Denai',
  'Medan Helvetia', 'Medan Johor', 'Medan Kota', 'Medan Labuhan', 'Medan Maimun', 'Medan Marelan',
  'Medan Perjuangan', 'Medan Petisah', 'Medan Polonia', 'Medan Selayang', 'Medan Sunggal', 'Medan Tembung',
  'Medan Timur', 'Medan Tuntungan',
];

// Hanya praktik/klinik. Rumah sakit dan puskesmas bukan sasaran produk ini.
const ALLOWED_AMENITIES = new Set(['clinic', 'doctors', 'dentist']);
const PUSKESMAS = /pusk(?:es|e)?mas/i;
const PRIVATE_HOME = /^\s*rumah\b|\brumah (?:pribadi|tinggal)\b/i;
const NOT_A_CLINIC = /\bkantor\b/i; // salah tag di OSM, mis. kantor camat

// id OSM hanya unik per tipe (node 1 dan way 1 berbeda), sedangkan kolom osm_id satu ruang angka.
const TYPE_OFFSET = { node: 0, way: 1e15, relation: 2e15 };
export const osmKey = (type, id) => TYPE_OFFSET[type] + id;

// ---- Geometri: poligon = [cincin luar, ...lubang]; multipoligon = [poligon]; titik = [lng, lat] ----
function inRing(lng, lat, ring) {
  let inside = false;
  for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
    const [xi, yi] = ring[i];
    const [xj, yj] = ring[j];
    if ((yi > lat) !== (yj > lat) && lng < ((xj - xi) * (lat - yi)) / (yj - yi) + xi) inside = !inside;
  }
  return inside;
}

export function inMultiPolygon(lng, lat, multi) {
  return multi.some(([outer, ...holes]) =>
    inRing(lng, lat, outer) && !holes.some((h) => inRing(lng, lat, h)));
}

const same = (a, b) => a[0] === b[0] && a[1] === b[1];

function stitchRings(ways) {
  const pool = ways.filter((w) => w.length > 1).map((w) => [...w]);
  const rings = [];
  while (pool.length) {
    let cur = pool.shift();
    let grew = true;
    while (grew && !same(cur[0], cur[cur.length - 1])) {
      grew = false;
      for (let i = 0; i < pool.length; i++) {
        const w = pool[i];
        const end = cur[cur.length - 1];
        if (same(end, w[0])) cur = cur.concat(w.slice(1));
        else if (same(end, w[w.length - 1])) cur = cur.concat([...w].reverse().slice(1));
        else continue;
        pool.splice(i, 1);
        grew = true;
        break;
      }
    }
    if (same(cur[0], cur[cur.length - 1]) && cur.length >= 4) rings.push(cur);
  }
  return rings;
}

// Relasi administratif Overpass (out geom) -> multipoligon. Cincin yang tidak tertutup dibuang.
export function multiPolygonFromRelation(rel) {
  const toWay = (m) => m.geometry.map((p) => [p.lon, p.lat]);
  const ways = (role) => (rel.members ?? [])
    .filter((m) => m.type === 'way' && m.geometry && (m.role || 'outer') === role).map(toWay);
  const outers = stitchRings(ways('outer'));
  const inners = stitchRings(ways('inner'));
  const polys = outers.map((o) => [o]);
  for (const hole of inners) {
    const owner = polys.find(([o]) => inRing(hole[0][0], hole[0][1], o));
    if (owner) owner.push(hole);
  }
  return polys;
}

// ---- Transformasi murni ----
const cleanName = (s) =>
  String(s ?? '').replace(/[\u0000-\u001f\u007f]+/g, ' ').replace(/\s+/g, ' ').trim();

export function classifyElements(overpassJson, boundary, districts) {
  const dropped = {
    noName: 0, puskesmas: 0, otherAmenity: 0, privateHome: 0,
    notClinic: 0, noCoords: 0, outsideCity: 0, noDistrict: 0, duplicate: 0,
  };
  const rows = [];
  const seen = new Set();
  for (const el of overpassJson.elements ?? []) {
    const tags = el.tags ?? {};
    if (!ALLOWED_AMENITIES.has(tags.amenity)) { dropped.otherAmenity++; continue; }
    const name = cleanName(tags.name);
    if (!name) { dropped.noName++; continue; }
    if (PUSKESMAS.test(name)) { dropped.puskesmas++; continue; }
    if (PRIVATE_HOME.test(name)) { dropped.privateHome++; continue; }
    if (NOT_A_CLINIC.test(name)) { dropped.notClinic++; continue; }
    const lat = el.lat ?? el.center?.lat;
    const lng = el.lon ?? el.center?.lon;
    if (typeof lat !== 'number' || typeof lng !== 'number') { dropped.noCoords++; continue; }
    if (!inMultiPolygon(lng, lat, boundary)) { dropped.outsideCity++; continue; }
    const district = DISTRICT_NAMES.find((d) => districts[d] && inMultiPolygon(lng, lat, districts[d]));
    if (!district) { dropped.noDistrict++; continue; }
    const osm_id = osmKey(el.type, el.id);
    if (seen.has(osm_id)) { dropped.duplicate++; continue; }
    seen.add(osm_id);
    rows.push({ osm_id, name, lat, lng, district });
  }
  return { rows, dropped };
}

export const toDirectoryRows = (overpassJson, boundary, districts) =>
  classifyElements(overpassJson, boundary, districts).rows;

const lit = (s) => `'${String(s).replaceAll("'", "''")}'`;

export function toSql(rows, { date, query }) {
  const header = [
    '-- Direktori awal klinik Kota Medan dari OpenStreetMap (diimpor sekali oleh tool/import_osm.mjs).',
    '-- Data © kontributor OpenStreetMap, lisensi ODbL (https://www.openstreetmap.org/copyright).',
    `-- Tanggal impor: ${date}`,
    '-- Sumber: Overpass API (https://overpass-api.de); batas kota/kecamatan dari relasi administratif OSM.',
    '-- Jenis: amenity clinic, doctors, dentist. Rumah sakit, puskesmas, dan titik di luar kecamatan dibuang.',
    '-- osm_id: node = id OSM; way = 1e15 + id; relation = 2e15 + id (agar unik lintas tipe).',
    `-- Kueri titik: ${query.replace(/\s+/g, ' ').trim()}`,
    `-- Jumlah: ${rows.length} baris`,
    '',
  ].join('\n');
  const chunks = [];
  for (let i = 0; i < rows.length; i += 100) {
    const values = rows.slice(i, i + 100)
      .map((r) => `  (${r.osm_id}, ${lit(r.name)}, ${r.lat}, ${r.lng}, ${lit(r.district)})`)
      .join(',\n');
    chunks.push(
      `insert into public.directory_clinics (osm_id, name, lat, lng, district) values\n${values}\n` +
      'on conflict (osm_id) do nothing;\n');
  }
  return `${header}\n${chunks.join('\n')}`;
}

// ---- Jaringan (hanya dipakai saat skrip dijalankan langsung) ----
const ENDPOINT = 'https://overpass-api.de/api/interpreter';
const USER_AGENT = 'klinikku-directory-import/1.0';
const BBOX = '3.40,98.50,3.90,98.85';
const CITY_RELATION = 8484616; // Kota Medan
export const POINTS_QUERY =
  '[out:json][timeout:90][bbox:3.40,98.50,3.90,98.85];' +
  '(nwr["amenity"="clinic"];nwr["amenity"="doctors"];nwr["amenity"="dentist"];);out tags center;';
const CITY_QUERY = `[out:json][timeout:90];rel(${CITY_RELATION});out geom;`;
const DISTRICTS_QUERY =
  `[out:json][timeout:90][bbox:${BBOX}];` +
  'rel["boundary"="administrative"]["admin_level"="6"]["name"~"Medan"];out geom;';

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

export async function fetchOverpass(query, { fetchImpl = fetch, retries = 6, baseDelayMs = 5000 } = {}) {
  let lastError;
  for (let attempt = 0; attempt < retries; attempt++) {
    try {
      const res = await fetchImpl(ENDPOINT, {
        method: 'POST',
        headers: { 'User-Agent': USER_AGENT, 'Content-Type': 'application/x-www-form-urlencoded' },
        body: `data=${encodeURIComponent(query)}`,
      });
      const text = await res.text();
      if (res.ok) return JSON.parse(text);
      lastError = new Error(`HTTP ${res.status}`);
    } catch (e) {
      lastError = e;
    }
    await sleep(baseDelayMs * 2 ** attempt);
  }
  throw lastError;
}

export function normalizeDistrictName(raw) {
  const name = String(raw ?? '').replace(/^kecamatan\s+/i, '').replace(/\s+/g, ' ').trim().toLowerCase();
  return DISTRICT_NAMES.find((d) => d.toLowerCase() === name);
}

async function main() {
  const out = process.argv[2] ?? 'supabase/migrations/20261210000300_directory_data.sql';
  const city = (await fetchOverpass(CITY_QUERY)).elements.find((e) => e.type === 'relation');
  if (!city) throw new Error('Relasi Kota Medan tidak ditemukan');
  const boundary = multiPolygonFromRelation(city);
  await sleep(5000);
  const dj = await fetchOverpass(DISTRICTS_QUERY);
  const districts = {};
  for (const rel of dj.elements.filter((e) => e.type === 'relation')) {
    const name = normalizeDistrictName(rel.tags?.name);
    if (!name) continue;
    const mp = multiPolygonFromRelation(rel);
    if (mp.length) districts[name] = mp;
  }
  const missing = DISTRICT_NAMES.filter((d) => !districts[d]);
  console.error(`Kecamatan ditemukan: ${DISTRICT_NAMES.length - missing.length}/21`);
  if (missing.length) console.error(`Kecamatan TIDAK lengkap, titik di sana dibuang: ${missing.join(', ')}`);
  await sleep(5000);
  const points = await fetchOverpass(POINTS_QUERY);
  const { rows, dropped } = classifyElements(points, boundary, districts);
  console.error(`Elemen: ${points.elements.length}; dipertahankan: ${rows.length}`);
  console.error(`Dibuang: ${JSON.stringify(dropped)}`);
  const date = new Date().toISOString().slice(0, 10);
  writeFileSync(out, toSql(rows, { date, query: POINTS_QUERY }));
  console.error(`Ditulis: ${out}`);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) await main();
