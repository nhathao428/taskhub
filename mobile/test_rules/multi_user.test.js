// Nhiều quản lý và nhiều nhân viên dùng cùng lúc, trên Firestore Emulator.
import { after, before, beforeEach, test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import {
  assertFails, assertSucceeds, initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDoc, getDocs, onSnapshot, query,
  serverTimestamp, setDoc, updateDoc, where, writeBatch,
} from 'firebase/firestore';

const STAFF = 40;
const uids = Array.from({ length: STAFF }, (_, i) => `nv${i + 1}`);
const idOf = (uid) => 100 + Number(uid.slice(2));

let env;
const sessions = new Map();
const db = (uid) => {
  if (!sessions.has(uid)) {
    sessions.set(uid, env.authenticatedContext(uid, { email: `${uid}@x.vn` }).firestore());
  }
  return sessions.get(uid);
};
const read = async (path) => {
  let data;
  await env.withSecurityRulesDisabled(async (ctx) => {
    data = (await getDoc(doc(ctx.firestore(), path))).data();
  });
  return data;
};
const settle = async (jobs) => {
  const results = await Promise.allSettled(jobs);
  return {
    ok: results.filter((r) => r.status === 'fulfilled').length,
    failed: results.filter((r) => r.status === 'rejected').length,
  };
};

const task = (extra = {}) => ({
  title: 'Việc', description: null, requiredSkills: null, dueDate: null,
  status: 'pending', completedAt: null, projectId: null, projectName: null,
  assignedToId: 101, assignedToUid: 'nv1', assignedToName: 'nv1', ...extra,
});
const project = (extra = {}) => ({
  name: 'Dự án', description: null, startDate: '2026-12-24', endDate: null,
  status: 'ongoing', group: null, ...extra,
});
const checkIn = (uid, extra = {}) => ({
  uid, employeeId: idOf(uid), employeeName: uid, checkInAt: serverTimestamp(),
  checkOutAt: null, officeId: 'hq', officeName: 'HQ', distanceMeters: 20,
  isMocked: false, inOffice: true, photo: 'refused', photoAt: null,
  reviewStatus: 'PENDING_REVIEW', ...extra,
});
const outside = { distanceMeters: 900, inOffice: false };

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-taskhub-multi',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(() => env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const d = ctx.firestore();
    const now = new Date();
    const batch = writeBatch(d);
    const add = (path, data) => batch.set(doc(d, path), data);
    const employee = (uid) => ({
      uid, firstName: uid, lastName: '', position: null, department: null,
      group: null, skills: null, hiredAt: now,
    });
    ['ql1', 'ql2', 'ql3'].forEach((uid, i) => {
      add(`users/${uid}`, { username: uid, email: `${uid}@x.vn`, role: 'MANAGER', employeeId: 900 + i, employeeName: uid, createdAt: now });
      add(`employees/${900 + i}`, employee(uid));
    });
    uids.forEach((uid) => {
      add(`users/${uid}`, { username: uid, email: `${uid}@x.vn`, role: 'EMPLOYEE', employeeId: idOf(uid), employeeName: uid, createdAt: now });
      add(`employees/${idOf(uid)}`, employee(uid));
    });
    add('officeLocations/hq', { name: 'HQ', latitude: 10.8, longitude: 106.7, radiusMeters: 100, status: 'ACTIVE' });
    await batch.commit();
  });
});

test('quản lý này thấy và sửa được công việc của quản lý kia, không ai xoá được', async () => {
  await assertSucceeds(setDoc(doc(db('ql1'), 'tasks/1'), task()));
  await assertSucceeds(setDoc(doc(db('ql1'), 'projects/1'), project()));
  assert.equal((await getDocs(collection(db('ql2'), 'tasks'))).size, 1);
  assert.equal((await getDocs(collection(db('ql2'), 'projects'))).size, 1);
  await assertSucceeds(updateDoc(doc(db('ql2'), 'tasks/1'), { title: 'Quản lý 2 sửa' }));
  await assertFails(deleteDoc(doc(db('ql2'), 'tasks/1')));
  await assertFails(deleteDoc(doc(db('ql1'), 'tasks/1')));
});

test('dự án tạo xong thì không quản lý nào sửa được, kể cả người tạo', async () => {
  await setDoc(doc(db('ql1'), 'projects/1'), project());
  await assertFails(updateDoc(doc(db('ql1'), 'projects/1'), { name: 'Sửa' }));
  await assertFails(updateDoc(doc(db('ql2'), 'projects/1'), { name: 'Sửa' }));
  await assertFails(deleteDoc(doc(db('ql2'), 'projects/1')));
});

test('quản lý không đổi được vai trò của nhau hay của nhân viên', async () => {
  await assertFails(updateDoc(doc(db('ql1'), 'users/ql2'), { role: 'EMPLOYEE' }));
  await assertFails(updateDoc(doc(db('ql1'), 'users/ql1'), { role: 'ADMIN' }));
  await assertFails(updateDoc(doc(db('ql1'), 'users/nv1'), { role: 'MANAGER' }));
});

test('quản lý kia thấy công việc mới ngay, không cần làm mới', async () => {
  let stop;
  const seen = new Promise((resolve) => {
    // Emulator có thể bỏ sót lệnh ghi tới đúng lúc listener đang được mở, nên
    // chờ kết quả đầu tiên từ server rồi mới ghi.
    const listening = new Promise((ready) => {
      stop = onSnapshot(collection(db('ql2'), 'tasks'), { includeMetadataChanges: true }, (s) => {
        if (s.metadata.fromCache) return;
        ready();
        if (s.size === 1) resolve(s.docs[0].data().title);
      });
    });
    listening.then(() => setDoc(doc(db('ql1'), 'tasks/1'), task({ title: 'Mới' })));
  });
  assert.equal(await seen, 'Mới');
  stop();
});

test(`${STAFF} nhân viên: mỗi người chỉ thấy và đổi được việc của mình`, async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const batch = writeBatch(ctx.firestore());
    uids.forEach((uid) => batch.set(doc(ctx.firestore(), `tasks/${idOf(uid)}`),
      task({ assignedToId: idOf(uid), assignedToUid: uid, assignedToName: uid })));
    await batch.commit();
  });
  await Promise.all(uids.map(async (uid, i) => {
    const other = uids[(i + 1) % STAFF];
    const mine = await getDocs(query(collection(db(uid), 'tasks'), where('assignedToUid', '==', uid)));
    assert.deepEqual(mine.docs.map((d) => d.id), [`${idOf(uid)}`]);
    await assertSucceeds(updateDoc(doc(db(uid), `tasks/${idOf(uid)}`), { status: 'in_progress', completedAt: null }));
    await assertFails(updateDoc(doc(db(uid), `tasks/${idOf(other)}`), { status: 'in_progress', completedAt: null }));
    await assertFails(updateDoc(doc(db(uid), `tasks/${idOf(uid)}`), { assignedToUid: other }));
    await assertFails(getDoc(doc(db(uid), `employees/${idOf(other)}`)));
    await assertFails(updateDoc(doc(db(uid), `users/${uid}`), { role: 'MANAGER' }));
  }));
});

test(`${STAFF} nhân viên check-in cùng lúc: đủ bản ghi, ba quản lý cùng thấy`, async () => {
  const { ok } = await settle(uids.map((uid, i) =>
    setDoc(doc(db(uid), `attendance/${i + 1}`), checkIn(uid, i % 4 === 0 ? outside : {}))));
  assert.equal(ok, STAFF);
  for (const manager of ['ql1', 'ql2', 'ql3']) {
    const pending = await getDocs(query(collection(db(manager), 'attendance'), where('reviewStatus', '==', 'PENDING_REVIEW')));
    assert.equal(pending.size, STAFF);
  }
  await assertFails(updateDoc(doc(db('nv1'), 'attendance/1'), { reviewStatus: 'APPROVED' }));
});

test('hai quản lý duyệt cùng một lượt chấm công: chỉ một người thành công', async () => {
  for (let i = 1; i <= 10; i++) {
    const path = `attendance/${i}`;
    await setDoc(doc(db('nv1'), path), checkIn('nv1', outside));
    const { ok, failed } = await settle([
      updateDoc(doc(db('ql1'), path), { reviewStatus: 'APPROVED' }),
      updateDoc(doc(db('ql2'), path), { reviewStatus: 'REJECTED' }),
    ]);
    assert.deepEqual({ ok, failed }, { ok: 1, failed: 1 });
  }
});

test('quản lý không tự duyệt chấm công của mình, quản lý khác duyệt được', async () => {
  await setDoc(doc(db('ql1'), 'attendance/1'), checkIn('ql1', { ...outside, employeeId: 900 }));
  await assertFails(updateDoc(doc(db('ql1'), 'attendance/1'), { reviewStatus: 'APPROVED' }));
  await assertFails(updateDoc(doc(db('ql1'), 'attendance/1'), { reviewStatus: 'REJECTED' }));
  await assertSucceeds(updateDoc(doc(db('ql2'), 'attendance/1'), { reviewStatus: 'APPROVED' }));
});

test('giao, đổi người và bỏ giao: chỉ người đang được giao thấy việc', async () => {
  const mine = async (uid) => (await getDocs(query(collection(db(uid), 'tasks'), where('assignedToUid', '==', uid)))).size;
  const assign = (uid) => updateDoc(doc(db('ql2'), 'tasks/1'), {
    assignedToId: uid && idOf(uid), assignedToUid: uid, assignedToName: uid,
  });
  await setDoc(doc(db('ql1'), 'tasks/1'), task({ assignedToId: null, assignedToUid: null, assignedToName: null }));
  assert.deepEqual([await mine('nv1'), await mine('nv2')], [0, 0]);
  await assertSucceeds(assign('nv1'));
  assert.deepEqual([await mine('nv1'), await mine('nv2')], [1, 0]);
  await assertSucceeds(assign('nv2'));
  assert.deepEqual([await mine('nv1'), await mine('nv2')], [0, 1]);
  await assertSucceeds(assign(null));
  assert.deepEqual([await mine('nv1'), await mine('nv2')], [0, 0]);
});

test('hai quản lý sửa hai ô khác nhau của một việc: giữ được cả hai', async () => {
  await setDoc(doc(db('ql1'), 'tasks/1'), task());
  const { ok } = await settle([
    updateDoc(doc(db('ql1'), 'tasks/1'), { title: 'Tên mới' }),
    updateDoc(doc(db('ql2'), 'tasks/1'), { status: 'completed', completedAt: serverTimestamp() }),
  ]);
  assert.equal(ok, 2);
  const saved = await read('tasks/1');
  assert.equal(saved.title, 'Tên mới');
  assert.equal(saved.status, 'completed');
});

test('việc vừa bị giao cho người khác thì người cũ không đổi được nữa', async () => {
  await setDoc(doc(db('ql1'), 'tasks/1'), task());
  await updateDoc(doc(db('ql1'), 'tasks/1'), { assignedToId: 102, assignedToUid: 'nv2', assignedToName: 'nv2' });
  await assertFails(updateDoc(doc(db('nv1'), 'tasks/1'), { status: 'in_progress', completedAt: null }));
  await assertSucceeds(updateDoc(doc(db('nv2'), 'tasks/1'), { status: 'in_progress', completedAt: null }));
});
