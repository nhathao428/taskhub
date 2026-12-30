// Ảnh khuôn mặt lúc check-in: ai xem được, có thay được không, xoá khi nào.
import { after, before, beforeEach, test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import {
  assertFails, assertSucceeds, initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Bytes, collection, deleteDoc, doc, getDoc, getDocs, query, serverTimestamp,
  setDoc, updateDoc, where, writeBatch,
} from 'firebase/firestore';

let env;
const db = (uid) => env.authenticatedContext(uid, { email: `${uid}@x.vn` }).firestore();
const bytes = (size) => Bytes.fromUint8Array(new Uint8Array(size).fill(7));
const daysAgo = (days) => new Date(Date.now() - days * 24 * 3600 * 1000);
const people = { an: 1, binh: 2, sep: 9, sep2: 8 };

const record = (uid, extra = {}) => ({
  uid, employeeId: people[uid], employeeName: uid, checkInAt: serverTimestamp(),
  checkOutAt: null, officeId: 'hq', officeName: 'HQ', distanceMeters: 40,
  isMocked: false, inOffice: true, photo: 'taken', photoAt: serverTimestamp(),
  reviewStatus: 'PENDING_REVIEW', ...extra,
});
const photo = (uid, extra = {}) => ({
  uid, takenAt: serverTimestamp(), image: bytes(20000), ...extra,
});
const checkIn = (uid, id, { attendance = {}, image = {} } = {}) => {
  const d = db(uid);
  return writeBatch(d)
    .set(doc(d, `attendance/${id}`), record(uid, attendance))
    .set(doc(d, `attendancePhotos/${id}`), photo(uid, image))
    .commit();
};
const clean = (uid, id) => {
  const d = db(uid);
  return writeBatch(d)
    .delete(doc(d, `attendancePhotos/${id}`))
    .update(doc(d, `attendance/${id}`), { photoAt: null })
    .commit();
};
const seedPhoto = (uid, id, at) => env.withSecurityRulesDisabled(async (ctx) => {
  const d = ctx.firestore();
  await setDoc(doc(d, `attendance/${id}`), record(uid, { checkInAt: at, photoAt: at }));
  await setDoc(doc(d, `attendancePhotos/${id}`), photo(uid, { takenAt: at }));
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-taskhub-photo',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(() => env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const d = ctx.firestore();
    for (const [uid, employeeId] of Object.entries(people)) {
      await setDoc(doc(d, `users/${uid}`), {
        username: uid, email: `${uid}@x.vn`, employeeId, employeeName: uid,
        role: uid.startsWith('sep') ? 'MANAGER' : 'EMPLOYEE', createdAt: new Date(),
      });
    }
    await setDoc(doc(d, 'officeLocations/hq'), { name: 'HQ', latitude: 10.8, longitude: 106.7, radiusMeters: 100, status: 'ACTIVE' });
  });
});

test('check-in kèm ảnh: chính mình và quản lý xem được, người khác thì không', async () => {
  await assertSucceeds(checkIn('an', 1));
  const saved = await assertSucceeds(getDoc(doc(db('an'), 'attendancePhotos/1')));
  assert.equal(saved.data().image.toUint8Array().length, 20000);
  await assertSucceeds(getDoc(doc(db('sep'), 'attendancePhotos/1')));
  await assertFails(getDoc(doc(db('binh'), 'attendancePhotos/1')));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'attendancePhotos/1')));
});

test('không ai tải được cả danh sách ảnh', async () => {
  await checkIn('an', 1);
  await assertFails(getDocs(collection(db('sep'), 'attendancePhotos')));
  await assertFails(getDocs(query(collection(db('an'), 'attendancePhotos'), where('uid', '==', 'an'))));
  await assertFails(getDocs(query(collection(db('sep'), 'attendancePhotos'), where('takenAt', '>', daysAgo(1)))));
});

test('ảnh đã gửi thì không thay, không sửa, không xoá sớm được', async () => {
  await checkIn('an', 1);
  for (const uid of ['an', 'sep']) {
    const ref = doc(db(uid), 'attendancePhotos/1');
    await assertFails(setDoc(ref, photo(uid)));
    await assertFails(updateDoc(ref, { image: bytes(10) }));
    await assertFails(deleteDoc(ref));
    await assertFails(clean(uid, 1));
    await assertFails(updateDoc(doc(db(uid), 'attendance/1'), { photoAt: null }));
  }
  await assertFails(checkIn('an', 1));
});

test('ảnh phải nhỏ và đúng dạng', async () => {
  await assertSucceeds(checkIn('an', 1, { image: { image: bytes(150 * 1024) } }));
  await assertFails(checkIn('an', 2, { image: { image: bytes(150 * 1024 + 1) } }));
  await assertFails(checkIn('an', 3, { image: { image: bytes(0) } }));
  await assertFails(checkIn('an', 4, { image: { image: 'data:image/jpeg' } }));
  await assertFails(checkIn('an', 5, { image: { ghiChu: 'x' } }));
  await assertFails(checkIn('an', 6, { image: { takenAt: daysAgo(1) } }));
});

test('không gửi ảnh thay người khác, không gắn ảnh vào lượt của người khác', async () => {
  await assertFails(checkIn('an', 1, { image: { uid: 'binh' } }));
  await assertFails(checkIn('an', 2, { attendance: { uid: 'binh', employeeId: 2, employeeName: 'binh' } }));
  await assertSucceeds(setDoc(doc(db('binh'), 'attendance/3'), record('binh', { photo: 'refused', photoAt: null })));
  await assertFails(setDoc(doc(db('an'), 'attendancePhotos/3'), photo('an')));
});

test('khai đã chụp thì phải có ảnh; đã không chụp thì không bổ sung sau', async () => {
  const put = (id, extra) => setDoc(doc(db('an'), `attendance/${id}`), record('an', extra));
  await assertFails(put(1, {}));
  await assertFails(put(2, { photo: 'taken', photoAt: null }));
  await assertFails(put(3, { photo: 'refused' }));
  await assertFails(put(4, { photo: 'gi do', photoAt: null }));
  const { photo: _, photoAt: __, ...old } = record('an');
  await assertFails(setDoc(doc(db('an'), 'attendance/5'), old));
  await assertSucceeds(put(6, { photo: 'refused', photoAt: null }));
  await assertSucceeds(put(7, { photo: 'failed', photoAt: null }));
  await assertFails(setDoc(doc(db('an'), 'attendancePhotos/6'), photo('an')));
  await assertFails(checkIn('an', 8, { attendance: { photo: 'refused', photoAt: null } }));
  await assertFails(updateDoc(doc(db('an'), 'attendance/6'), { photo: 'failed' }));
});

test('quản lý không tự duyệt lượt có ảnh của mình, quản lý khác duyệt được', async () => {
  await assertSucceeds(checkIn('sep', 1));
  await assertFails(checkIn('sep', 2, { attendance: { reviewStatus: 'APPROVED' } }));
  await assertFails(updateDoc(doc(db('sep'), 'attendance/1'), { reviewStatus: 'APPROVED' }));
  await assertSucceeds(updateDoc(doc(db('sep2'), 'attendance/1'), { reviewStatus: 'APPROVED' }));
});

test('quá hạn thì không ai xem được, kể cả khi chưa xoá', async () => {
  await seedPhoto('an', 1, daysAgo(7.01));
  await seedPhoto('an', 2, daysAgo(6.9));
  await assertFails(getDoc(doc(db('sep'), 'attendancePhotos/1')));
  await assertFails(getDoc(doc(db('an'), 'attendancePhotos/1')));
  await assertSucceeds(getDoc(doc(db('sep'), 'attendancePhotos/2')));
});

test('dọn ảnh quá hạn: chính chủ hoặc quản lý, xoá ảnh và bỏ dấu cùng lúc', async () => {
  for (const id of [1, 2, 3]) await seedPhoto('an', id, daysAgo(8));
  await seedPhoto('an', 4, daysAgo(6));
  await assertFails(clean('binh', 1));
  await assertFails(deleteDoc(doc(db('sep'), 'attendancePhotos/1')));
  await assertFails(updateDoc(doc(db('sep'), 'attendance/1'), { photoAt: null }));
  await assertSucceeds(clean('an', 1));
  await assertFails(setDoc(doc(db('an'), 'attendancePhotos/1'), photo('an')));
  await assertFails(setDoc(doc(db('binh'), 'attendancePhotos/1'), photo('binh')));
  await assertFails(clean('sep', 4));
  const expired = await assertSucceeds(getDocs(query(
    collection(db('sep'), 'attendance'), where('photoAt', '<', daysAgo(7)))));
  assert.deepEqual(expired.docs.map((d) => d.id).sort(), ['2', '3']);
  await assertSucceeds(clean('sep', 2));
  await env.withSecurityRulesDisabled(async (ctx) => {
    assert.equal((await getDoc(doc(ctx.firestore(), 'attendancePhotos/2'))).exists(), false);
    const kept = (await getDoc(doc(ctx.firestore(), 'attendance/2'))).data();
    assert.deepEqual([kept.photo, kept.photoAt], ['taken', null]);
  });
});

test('check-out vẫn chạy với lượt có ảnh và với lượt cũ chưa có trường ảnh', async () => {
  await checkIn('an', 1);
  await assertSucceeds(updateDoc(doc(db('an'), 'attendance/1'), { checkOutAt: serverTimestamp() }));
  await env.withSecurityRulesDisabled((ctx) => {
    const { photo: _, photoAt: __, inOffice: ___, ...old } = record('an', { reviewStatus: 'APPROVED' });
    return setDoc(doc(ctx.firestore(), 'attendance/2'), old);
  });
  await assertSucceeds(updateDoc(doc(db('an'), 'attendance/2'), { checkOutAt: serverTimestamp() }));
  await assertSucceeds(getDoc(doc(db('sep'), 'attendance/2')));
});
