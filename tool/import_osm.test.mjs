import test from 'node:test';
import assert from 'node:assert/strict';
import {
  toDirectoryRows, classifyElements, multiPolygonFromRelation, toSql, osmKey,
} from './import_osm.mjs';

// Poligon sederhana [lng, lat]. Kota: kotak 0..10. Dua kecamatan membagi dua kota.
const sq = (x0, y0, x1, y1) => [[[[x0, y0], [x1, y0], [x1, y1], [x0, y1], [x0, y0]]]];
const boundary = sq(0, 0, 10, 10);
const districts = { 'Medan Kota': sq(0, 0, 5, 10), 'Medan Barat': sq(5, 0, 10, 10) };

const node = (id, name, lat, lon, amenity = 'clinic', extra = {}) =>
  ({ type: 'node', id, lat, lon, tags: { amenity, ...(name ? { name } : {}), ...extra } });
const rows = (elements) => toDirectoryRows({ elements }, boundary, districts);

test('titik valid diberi kecamatan lewat point-in-polygon', () => {
  const r = rows([node(1, 'Klinik A', 5, 2), node(2, 'Klinik B', 5, 8)]);
  assert.deepEqual(r.map((x) => [x.osm_id, x.name, x.lat, x.lng, x.district]), [
    [1, 'Klinik A', 5, 2, 'Medan Kota'],
    [2, 'Klinik B', 5, 8, 'Medan Barat'],
  ]);
});

test('way memakai center dan kunci osm_id tidak bertabrakan dengan node', () => {
  const way = { type: 'way', id: 1, center: { lat: 1, lon: 1 }, tags: { amenity: 'dentist', name: 'Gigi W' } };
  const r = rows([node(1, 'Klinik N', 5, 2), way]);
  assert.equal(r.length, 2);
  assert.notEqual(r[0].osm_id, r[1].osm_id);
  assert.equal(r[0].osm_id, 1);
  assert.equal(r[1].osm_id, osmKey('way', 1));
});

test('entri tanpa nama dibuang', () => {
  assert.equal(rows([node(1, null, 5, 2), node(2, '   ', 5, 2)]).length, 0);
});

test('puskesmas dan puskemas dibuang, huruf besar-kecil bebas', () => {
  const r = rows([
    node(1, 'Puskesmas Medan Kota', 5, 2), node(2, 'PUSKEMAS Helvetia', 5, 2),
    node(3, 'UPT puskesmas Sunggal', 5, 2), node(4, 'Klinik Sehat', 5, 2),
  ]);
  assert.deepEqual(r.map((x) => x.osm_id), [4]);
});

test('hospital dan amenity lain dibuang, doctors/dentist/clinic dipertahankan', () => {
  const r = rows([
    node(1, 'RS Besar', 5, 2, 'hospital'), node(2, 'Toko', 5, 2, 'pharmacy'),
    node(3, 'Praktek dr. X', 5, 2, 'doctors'), node(4, 'Drg Y', 5, 2, 'dentist'),
  ]);
  assert.deepEqual(r.map((x) => x.osm_id), [3, 4]);
});

test('titik di luar poligon kota atau di luar semua kecamatan dibuang', () => {
  const partial = { 'Medan Kota': sq(0, 0, 5, 10) };
  const el = [node(1, 'Luar', 50, 50), node(2, 'Tanpa kecamatan', 5, 8)];
  const res = classifyElements({ elements: el }, boundary, partial);
  assert.equal(res.rows.length, 0);
  assert.equal(res.dropped.outsideCity, 1);
  assert.equal(res.dropped.noDistrict, 1);
});

test('lubang pada poligon dihormati', () => {
  const withHole = [[[[0, 0], [10, 0], [10, 10], [0, 10], [0, 0]], [[4, 4], [6, 4], [6, 6], [4, 6], [4, 4]]]];
  const r = toDirectoryRows({ elements: [node(1, 'Di lubang', 5, 5)] }, boundary, { 'Medan Kota': withHole });
  assert.equal(r.length, 0);
});

test('osm_id ganda dibuang (yang pertama dipakai)', () => {
  const r = rows([node(1, 'Pertama', 5, 2), node(1, 'Kedua', 5, 2)]);
  assert.deepEqual(r.map((x) => x.name), ['Pertama']);
});

test('nama dirapikan dan entri berbau rumah pribadi dibuang', () => {
  const r = rows([node(1, '  Klinik   Sehat\t\n', 5, 2), node(2, 'Rumah Bapak Budi', 5, 2)]);
  assert.deepEqual(r.map((x) => x.name), ['Klinik Sehat']);
});

test('classifyElements menghitung alasan pembuangan', () => {
  const { dropped } = classifyElements({ elements: [
    node(1, null, 5, 2), node(2, 'Puskesmas A', 5, 2), node(3, 'RS', 5, 2, 'hospital'),
    node(4, 'Luar', 50, 50), node(5, 'Ok', 5, 2), node(5, 'Ok lagi', 5, 2),
  ] }, boundary, districts);
  assert.equal(dropped.noName, 1);
  assert.equal(dropped.puskesmas, 1);
  assert.equal(dropped.otherAmenity, 1);
  assert.equal(dropped.outsideCity, 1);
  assert.equal(dropped.duplicate, 1);
});

test('toSql meloloskan kutip tunggal dan idempoten', () => {
  const sql = toSql(
    [{ osm_id: 7, name: "Klinik Ibu & Anak 'Sehati'", lat: 3.5, lng: 98.6, district: 'Medan Kota' }],
    { date: '2026-12-10', query: 'q' },
  );
  assert.match(sql, /'Klinik Ibu & Anak ''Sehati'''/);
  assert.match(sql, /on conflict \(osm_id\) do nothing/);
  assert.match(sql, /ODbL/);
  assert.match(sql, /2026-12-10/);
  assert.match(sql, /1 baris/);
});

test('multiPolygonFromRelation menyambung way outer menjadi cincin tertutup', () => {
  const g = (pts) => pts.map(([lon, lat]) => ({ lat, lon }));
  const rel = { type: 'relation', id: 1, members: [
    { type: 'way', role: 'outer', geometry: g([[0, 0], [10, 0], [10, 5]]) },
    { type: 'way', role: 'outer', geometry: g([[0, 10], [0, 0]]) },
    { type: 'way', role: 'outer', geometry: g([[10, 10], [0, 10]]) },
    { type: 'way', role: 'outer', geometry: g([[10, 5], [10, 10]]) },
    { type: 'node', role: 'admin_centre', lat: 1, lon: 1 },
  ] };
  const mp = multiPolygonFromRelation(rel);
  assert.equal(mp.length, 1);
  const ring = mp[0][0];
  assert.deepEqual(ring[0], ring[ring.length - 1]);
  assert.equal(toDirectoryRows({ elements: [node(1, 'A', 5, 5)] }, mp, { 'Medan Kota': mp }).length, 1);
});

test('kantor pemerintah yang salah tag dibuang', () => {
  assert.equal(rows([node(1, 'Kantor Camat Medan Kota', 5, 2)]).length, 0);
});
