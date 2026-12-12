// Uji Firestore Security Rules dengan emulator.
// Jalankan dari root repo:  npm --prefix test/rules install && npm --prefix test/rules test
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds, initializeTestEnvironment } from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDoc, getDocs, query, runTransaction, serverTimestamp, setDoc, updateDoc, where, writeBatch,
} from 'firebase/firestore';

let env;
const C1 = 'clinic1';
const C2 = 'clinic2';
const as = (uid) => env.authenticatedContext(uid).firestore();
const anon = () => env.unauthenticatedContext().firestore();
const user = (role, clinicId, name = role) => ({ name, email: `${name}@x.id`, phone: '0812', role, clinicId });

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-klinikku',
    firestore: { rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(() => env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, 'clinics', C1), { name: 'Klinik Satu', code: 'AAA111', ownerId: 'owner', slotMinutes: 30, colorValue: 1 });
    await setDoc(doc(db, 'clinics', C2), { name: 'Klinik Dua', code: 'BBB222', ownerId: 'owner2', slotMinutes: 30, colorValue: 1 });
    await setDoc(doc(db, 'clinicCodes', 'AAA111'), { clinicId: C1 });
    await setDoc(doc(db, 'users', 'owner'), user('owner', C1, 'owner'));
    await setDoc(doc(db, 'users', 'admin'), user('admin', C1, 'admin'));
    await setDoc(doc(db, 'users', 'recep'), user('receptionist', C1, 'recep'));
    await setDoc(doc(db, 'users', 'doc'), user('doctor', C1, 'doc'));
    await setDoc(doc(db, 'users', 'p1'), user('patient', C1, 'p1'));
    await setDoc(doc(db, 'users', 'p2'), user('patient', C1, 'p2'));
    await setDoc(doc(db, 'users', 'outsider'), user('owner', C2, 'outsider'));
    await setDoc(doc(db, `clinics/${C1}/patients/p1`), { name: 'p1', mrn: 'RM-000001', userId: 'p1' });
    await setDoc(doc(db, `clinics/${C1}/records/r1`), { patientId: 'p1', assessment: 'ISPA' });
    await setDoc(doc(db, `clinics/${C1}/invoices/i1`), { patientId: 'p1', status: 'unpaid', total: 50000, items: [] });
    await setDoc(doc(db, `clinics/${C1}/appointments/a1`), {
      patientId: 'p1', doctorId: 'd1', date: '2030-01-01', time: '08:00', status: 'pending', createdBy: 'p1',
    });
    await setDoc(doc(db, `clinics/${C1}/slots/d1_2030-01-01_0800`), { doctorId: 'd1', date: '2030-01-01', time: '08:00', appointmentId: 'a1' });
  });
});

const book = (db, { id, patientId, status = 'pending', createdBy = patientId, time = '09:00', withSlot = true }) =>
  runTransaction(db, async (tx) => {
    const appt = doc(db, `clinics/${C1}/appointments/${id}`);
    if (withSlot) {
      tx.set(doc(db, `clinics/${C1}/slots/d1_2030-01-01_${time.replace(':', '')}`), { doctorId: 'd1', date: '2030-01-01', time, appointmentId: id });
    }
    tx.set(appt, { patientId, patientName: 'x', doctorId: 'd1', doctorName: 'dr', date: '2030-01-01', time, status, complaint: '', createdBy });
  });

describe('pendaftaran & onboarding', () => {
  test('akun baru hanya boleh role patient', async () => {
    await assertSucceeds(setDoc(doc(as('new'), 'users/new'), { ...user('patient', null, 'new'), createdAt: serverTimestamp() }));
    await assertFails(setDoc(doc(as('new2'), 'users/new2'), user('owner', null, 'new2')));
    await assertFails(setDoc(doc(as('new3'), 'users/new3'), user('admin', C1, 'new3')));
  });

  test('pemilik baru membuat klinik dalam satu batch', async () => {
    const db = as('boss');
    await setDoc(doc(db, 'users/boss'), user('patient', null, 'boss'));
    const b = writeBatch(db);
    b.set(doc(db, 'clinics/c9'), { name: 'Baru', code: 'NEW999', ownerId: 'boss', slotMinutes: 30, colorValue: 1 });
    b.set(doc(db, 'clinicCodes/NEW999'), { clinicId: 'c9' });
    b.update(doc(db, 'users/boss'), { clinicId: 'c9', role: 'owner' });
    await assertSucceeds(b.commit());
  });

  test('tidak bisa mengangkat diri jadi owner klinik orang lain', async () => {
    const db = as('sneaky');
    await setDoc(doc(db, 'users/sneaky'), user('patient', null, 'sneaky'));
    await assertFails(updateDoc(doc(db, 'users/sneaky'), { clinicId: C1, role: 'owner' }));
  });

  test('gabung via kode: buat profil pasien + nomor RM', async () => {
    const db = as('joiner');
    await assertSucceeds(setDoc(doc(db, 'users/joiner'), user('patient', C1, 'joiner')));
    await assertSucceeds(runTransaction(db, async (tx) => {
      const counter = doc(db, `clinics/${C1}/counters/mrn`);
      const n = ((await tx.get(counter)).data()?.value ?? 0) + 1;
      tx.set(counter, { value: n });
      tx.set(doc(db, `clinics/${C1}/patients/joiner`), { name: 'joiner', mrn: `RM-${n}`, userId: 'joiner' });
    }));
  });

  test('kode klinik bisa dibaca tanpa login tapi tidak bisa didaftar', async () => {
    await assertSucceeds(getDoc(doc(anon(), 'clinicCodes/AAA111')));
    await assertFails(getDocs(collection(anon(), 'clinicCodes')));
  });
});

describe('isolasi tenant & role', () => {
  test('pengguna klinik lain tidak bisa membaca data klinik ini', async () => {
    await assertFails(getDoc(doc(as('outsider'), `clinics/${C1}`)));
    await assertFails(getDoc(doc(as('outsider'), `clinics/${C1}/patients/p1`)));
    await assertFails(getDocs(collection(as('outsider'), `clinics/${C1}/appointments`)));
  });

  test('pasien tidak bisa mengubah role sendiri', async () => {
    await assertFails(updateDoc(doc(as('p1'), 'users/p1'), { role: 'admin' }));
    await assertSucceeds(updateDoc(doc(as('p1'), 'users/p1'), { name: 'Nama Baru' }));
  });

  test('manajer mengatur role, tapi tidak bisa membuat/mengubah owner', async () => {
    await assertSucceeds(updateDoc(doc(as('admin'), 'users/recep'), { role: 'doctor' }));
    await assertFails(updateDoc(doc(as('admin'), 'users/p1'), { role: 'owner' }));
    await assertFails(updateDoc(doc(as('admin'), 'users/owner'), { role: 'patient' }));
    await assertFails(updateDoc(doc(as('recep'), 'users/p1'), { role: 'receptionist' }));
  });

  test('daftar anggota hanya untuk manajer', async () => {
    await assertSucceeds(getDocs(query(collection(as('owner'), 'users'), where('clinicId', '==', C1))));
    await assertFails(getDocs(query(collection(as('recep'), 'users'), where('clinicId', '==', C1))));
  });
});

describe('janji temu', () => {
  test('pasien booking untuk dirinya dengan kunci slot', async () => {
    await assertSucceeds(book(as('p1'), { id: 'a2', patientId: 'p1' }));
  });

  test('slot yang sama tidak bisa dipesan dua kali', async () => {
    await assertFails(book(as('p2'), { id: 'a3', patientId: 'p2', time: '08:00' }));
  });

  test('janji tanpa kunci slot ditolak', async () => {
    await assertFails(book(as('recep'), { id: 'a4', patientId: 'p2', withSlot: false }));
  });

  test('pasien tidak bisa booking untuk orang lain atau langsung confirmed', async () => {
    await assertFails(book(as('p1'), { id: 'a5', patientId: 'p2', createdBy: 'p1' }));
    await assertFails(book(as('p1'), { id: 'a6', patientId: 'p1', status: 'confirmed' }));
  });

  test('pasien hanya melihat janji miliknya', async () => {
    await assertSucceeds(getDocs(query(collection(as('p1'), `clinics/${C1}/appointments`), where('patientId', '==', 'p1'))));
    await assertFails(getDocs(collection(as('p1'), `clinics/${C1}/appointments`)));
    await assertFails(getDoc(doc(as('p2'), `clinics/${C1}/appointments/a1`)));
  });

  test('pasien membatalkan janji sendiri dan melepas slot; tidak bisa milik orang lain', async () => {
    const p2 = as('p2');
    const other = writeBatch(p2);
    other.update(doc(p2, `clinics/${C1}/appointments/a1`), { status: 'cancelled' });
    await assertFails(other.commit());

    const db = as('p1');
    const b = writeBatch(db);
    b.update(doc(db, `clinics/${C1}/appointments/a1`), { status: 'cancelled', updatedAt: serverTimestamp() });
    b.delete(doc(db, `clinics/${C1}/slots/d1_2030-01-01_0800`));
    await assertSucceeds(b.commit());
  });

  test('pasien tidak bisa mengubah status selain batal', async () => {
    await assertFails(updateDoc(doc(as('p1'), `clinics/${C1}/appointments/a1`), { status: 'confirmed' }));
  });

  test('counter antrean hanya staf', async () => {
    await assertFails(setDoc(doc(as('p1'), `clinics/${C1}/counters/queue_2030-01-01`), { value: 1 }));
    await assertSucceeds(setDoc(doc(as('recep'), `clinics/${C1}/counters/queue_2030-01-01`), { value: 1 }));
  });
});

describe('rekam medis & tagihan', () => {
  test('rekam medis: dokter & pasien pemilik boleh baca; resepsionis & pasien lain tidak', async () => {
    await assertSucceeds(getDoc(doc(as('doc'), `clinics/${C1}/records/r1`)));
    await assertSucceeds(getDoc(doc(as('p1'), `clinics/${C1}/records/r1`)));
    await assertFails(getDoc(doc(as('recep'), `clinics/${C1}/records/r1`)));
    await assertFails(getDoc(doc(as('p2'), `clinics/${C1}/records/r1`)));
    await assertFails(setDoc(doc(as('recep'), `clinics/${C1}/records/r2`), { patientId: 'p1' }));
    await assertSucceeds(setDoc(doc(as('doc'), `clinics/${C1}/records/r2`), { patientId: 'p1', assessment: 'x' }));
  });

  test('tagihan: kasir buat & bayar; dokter tidak; total tidak bisa diubah saat bayar', async () => {
    await assertSucceeds(setDoc(doc(as('recep'), `clinics/${C1}/invoices/i2`), { patientId: 'p1', status: 'unpaid', total: 1000, items: [] }));
    await assertFails(setDoc(doc(as('doc'), `clinics/${C1}/invoices/i3`), { patientId: 'p1', status: 'unpaid', total: 1000, items: [] }));
    await assertFails(updateDoc(doc(as('recep'), `clinics/${C1}/invoices/i1`), { status: 'paid', total: 1 }));
    await assertSucceeds(updateDoc(doc(as('recep'), `clinics/${C1}/invoices/i1`), { status: 'paid', method: 'cash', paidAt: serverTimestamp() }));
    await assertFails(getDoc(doc(as('p2'), `clinics/${C1}/invoices/i1`)));
    await assertSucceeds(getDocs(query(collection(as('p1'), `clinics/${C1}/invoices`), where('patientId', '==', 'p1'))));
  });

  test('pasien tidak bisa menghapus data klinik', async () => {
    await assertFails(deleteDoc(doc(as('p1'), `clinics/${C1}/patients/p1`)));
    await assertFails(setDoc(doc(as('p1'), `clinics/${C1}/doctors/dx`), { name: 'palsu' }));
  });
});
