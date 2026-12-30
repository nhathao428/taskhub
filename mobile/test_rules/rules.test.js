// Kiểm tra firestore.rules trên Firestore Emulator. Chạy: npm install && npm test
import { after, before, beforeEach, test } from 'node:test';
import { readFileSync } from 'node:fs';
import {
  assertFails, assertSucceeds, initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDoc, getDocs, query, serverTimestamp,
  setDoc, updateDoc, where, writeBatch,
} from 'firebase/firestore';

let env;
const db = (uid) => env.authenticatedContext(uid, { email: `${uid}@x.vn` }).firestore();
const guest = () => env.unauthenticatedContext().firestore();

const newEmployee = (extra = {}) => ({
  uid: null, firstName: 'Lan', lastName: 'Trần', position: null, department: null,
  group: null, skills: null, hiredAt: serverTimestamp(), ...extra,
});
const newUser = (uid, employeeId, extra = {}) => ({
  username: uid, email: `${uid}@x.vn`, role: 'EMPLOYEE', employeeId,
  employeeName: 'Lan Trần', createdAt: serverTimestamp(), ...extra,
});
const newTask = (extra = {}) => ({
  title: 'Việc', description: null, requiredSkills: null, dueDate: '2026-12-31',
  status: 'pending', completedAt: null, projectId: null, projectName: null,
  assignedToId: 1, assignedToUid: 'an', assignedToName: 'An', ...extra,
});
const checkIn = (extra = {}) => ({
  uid: 'an', employeeId: 1, employeeName: 'An', checkInAt: serverTimestamp(),
  checkOutAt: null, officeId: 'hq', officeName: 'HQ', distanceMeters: 40,
  isMocked: false, inOffice: true, photo: 'refused', photoAt: null,
  reviewStatus: 'PENDING_REVIEW', ...extra,
});
const register = (uid, id, { user = {}, employee = {} } = {}) => {
  const d = db(uid);
  return writeBatch(d)
    .set(doc(d, `users/${uid}`), newUser(uid, id, user))
    .set(doc(d, `employees/${id}`), newEmployee({ uid, ...employee }))
    .commit();
};

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-taskhub-rules',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(() => env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const d = ctx.firestore();
    const now = new Date();
    const seed = {
      'users/sep': { username: 'sep', email: 'sep@x.vn', role: 'MANAGER', employeeId: 9, employeeName: 'Sếp', createdAt: now },
      'users/admin': { username: 'admin', email: 'admin@x.vn', role: 'ADMIN', employeeId: 8, employeeName: 'Admin', createdAt: now },
      'users/an': { username: 'an', email: 'an@x.vn', role: 'EMPLOYEE', employeeId: 1, employeeName: 'An', createdAt: now },
      'users/binh': { username: 'binh', email: 'binh@x.vn', role: 'EMPLOYEE', employeeId: 2, employeeName: 'Bình', createdAt: now },
      'employees/1': { ...newEmployee({ uid: 'an', firstName: 'An', group: 'Nhóm A' }), hiredAt: now },
      'employees/2': { ...newEmployee({ uid: 'binh', firstName: 'Bình' }), hiredAt: now },
      'projects/10': { name: 'P', description: null, startDate: '2026-12-01', endDate: null, status: 'ongoing', group: 'Nhóm A' },
      'projects/11': { name: 'Q', description: null, startDate: '2026-12-01', endDate: null, status: 'ongoing', group: null },
      'tasks/20': newTask(),
      'officeLocations/hq': { name: 'HQ', latitude: 10.8, longitude: 106.7, radiusMeters: 100, status: 'ACTIVE' },
      'attendance/30': { ...checkIn(), checkInAt: now },
    };
    for (const [path, data] of Object.entries(seed)) await setDoc(doc(d, path), data);
  });
});

test('khách chưa đăng nhập không đọc được gì', async () => {
  for (const path of ['users/an', 'employees/1', 'projects/10', 'tasks/20', 'officeLocations/hq', 'attendance/30']) {
    await assertFails(getDoc(doc(guest(), path)));
  }
});

test('đăng ký: tạo tài khoản kèm hồ sơ của chính mình', () => assertSucceeds(register('moi', 3)));
test('đăng ký: không tự phong MANAGER', () =>
  assertFails(register('moi', 3, { user: { role: 'MANAGER' } })));
test('đăng ký: không khai email người khác', () =>
  assertFails(register('moi', 3, { user: { email: 'sep@x.vn' } })));
test('đăng ký: không tự điền nhóm để xem dự án', () =>
  assertFails(register('moi', 3, { employee: { group: 'Nhóm A' } })));
test('đăng ký: không chiếm hồ sơ của người khác', () => assertFails(register('moi', 1)));
test('đăng ký: không tạo tài khoản mà thiếu hồ sơ', () =>
  assertFails(setDoc(doc(db('moi'), 'users/moi'), newUser('moi', 3))));
test('đã có tài khoản thì không tạo thêm hồ sơ', () =>
  assertFails(setDoc(doc(db('an'), 'employees/77'), newEmployee({ uid: 'an' }))));

test('vai trò: không tự nâng quyền, quản lý cũng không đổi được', async () => {
  await assertFails(updateDoc(doc(db('an'), 'users/an'), { role: 'ADMIN' }));
  await assertFails(updateDoc(doc(db('sep'), 'users/an'), { role: 'MANAGER' }));
});
test('vai trò: ADMIN nâng nhân viên lên MANAGER, không phong ADMIN', async () => {
  await assertSucceeds(updateDoc(doc(db('admin'), 'users/an'), { role: 'MANAGER' }));
  await assertFails(updateDoc(doc(db('admin'), 'users/binh'), { role: 'ADMIN' }));
  await assertFails(updateDoc(doc(db('admin'), 'users/admin'), { role: 'EMPLOYEE' }));
});

test('nhân viên: chỉ đọc hồ sơ mình, quản lý đọc tất cả', async () => {
  await assertSucceeds(getDoc(doc(db('an'), 'employees/1')));
  await assertFails(getDoc(doc(db('an'), 'employees/2')));
  await assertFails(getDocs(collection(db('an'), 'employees')));
  await assertSucceeds(getDocs(collection(db('sep'), 'employees')));
});
test('nhân viên: chỉ quản lý được thêm hồ sơ', async () => {
  await assertSucceeds(setDoc(doc(db('sep'), 'employees/50'), newEmployee()));
  await assertFails(setDoc(doc(db('an'), 'employees/51'), newEmployee()));
});

test('nhân viên: quản lý xếp nhóm xong thì thấy dự án cùng nhóm', async () => {
  const mine = (group) => getDocs(query(collection(db('binh'), 'projects'), where('group', '==', group)));
  await assertFails(mine('Nhóm A'));
  await assertSucceeds(updateDoc(doc(db('sep'), 'employees/2'), { group: 'Nhóm A' }));
  await assertSucceeds(mine('Nhóm A'));
  await assertSucceeds(updateDoc(doc(db('sep'), 'employees/2'), { group: null }));
  await assertFails(mine('Nhóm A'));
});
test('nhân viên: không tự xếp nhóm, quản lý không sửa được trường khác', async () => {
  await assertFails(updateDoc(doc(db('binh'), 'employees/2'), { group: 'Nhóm A' }));
  await assertFails(updateDoc(doc(db('sep'), 'employees/2'), { group: 'Nhóm A', uid: 'sep' }));
  await assertFails(updateDoc(doc(db('sep'), 'employees/2'), { firstName: 'Khác' }));
  await assertFails(updateDoc(doc(db('sep'), 'employees/2'), { group: 'x'.repeat(101) }));
});

test('dự án: nhân viên chỉ xem dự án cùng nhóm', async () => {
  const of = (uid, ...c) => getDocs(query(collection(db(uid), 'projects'), ...c));
  await assertSucceeds(of('an', where('group', '==', 'Nhóm A')));
  await assertFails(of('binh', where('group', '==', 'Nhóm A')));
  await assertFails(of('an'));
  await assertFails(getDoc(doc(db('an'), 'projects/11')));
  await assertSucceeds(of('sep'));
});
test('dự án: chỉ quản lý tạo, dữ liệu phải hợp lệ', async () => {
  const p = { name: 'Mới', description: null, startDate: '2026-12-24', endDate: null, status: 'ongoing', group: null };
  await assertSucceeds(setDoc(doc(db('sep'), 'projects/12'), p));
  await assertFails(setDoc(doc(db('an'), 'projects/13'), p));
  await assertFails(setDoc(doc(db('sep'), 'projects/14'), { ...p, startDate: '24/12/2026' }));
  await assertFails(setDoc(doc(db('sep'), 'projects/15'), { ...p, name: '' }));
});

test('công việc: nhân viên chỉ thấy việc của mình', async () => {
  const mine = (uid) => getDocs(query(collection(db(uid), 'tasks'), where('assignedToUid', '==', 'an')));
  await assertSucceeds(mine('an'));
  await assertFails(mine('binh'));
  await assertFails(getDocs(collection(db('an'), 'tasks')));
  await assertSucceeds(getDocs(collection(db('sep'), 'tasks')));
});
test('công việc: người được giao chỉ đổi được trạng thái', async () => {
  const ref = (uid) => doc(db(uid), 'tasks/20');
  await assertSucceeds(updateDoc(ref('an'), { status: 'completed', completedAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(ref('an'), { status: 'in_progress', completedAt: null }));
  await assertFails(updateDoc(ref('an'), { status: 'completed', completedAt: new Date(2020, 1, 1) }));
  await assertFails(updateDoc(ref('an'), { status: 'xong', completedAt: null }));
  await assertFails(updateDoc(ref('an'), { title: 'Sửa đề' }));
  await assertFails(updateDoc(ref('binh'), { status: 'completed', completedAt: serverTimestamp() }));
});
test('công việc: chỉ quản lý được tạo', async () => {
  await assertSucceeds(setDoc(doc(db('sep'), 'tasks/21'), newTask()));
  await assertFails(setDoc(doc(db('an'), 'tasks/22'), newTask()));
});

test('văn phòng: ai cũng xem được, chỉ quản lý được thêm', async () => {
  const office = { name: 'CN2', latitude: 10.7, longitude: 106.6, radiusMeters: 50, status: 'ACTIVE' };
  await assertSucceeds(getDocs(collection(db('an'), 'officeLocations')));
  await assertSucceeds(setDoc(doc(db('sep'), 'officeLocations/cn2'), office));
  await assertFails(setDoc(doc(db('an'), 'officeLocations/cn3'), office));
});

test('check-in: chỉ được ghi trong vùng khi thật sự trong bán kính', async () => {
  const put = (id, extra, uid = 'an') => setDoc(doc(db(uid), `attendance/${id}`), checkIn(extra));
  await assertSucceeds(put(31, {}));
  await assertSucceeds(put(32, { distanceMeters: 900, inOffice: false }));
  await assertSucceeds(put(33, { officeId: null, officeName: null, distanceMeters: null, inOffice: false }));
  await assertSucceeds(put(34, { isMocked: true, inOffice: false }));
  await assertFails(put(35, { distanceMeters: 900 }));
  await assertFails(put(36, { isMocked: true }));
  await assertFails(put(37, { officeId: null }));
  await assertFails(put(38, { officeId: 'khong-co' }));
});
test('check-in: không ai tự duyệt được, dù đang trong vùng', () =>
  assertFails(setDoc(doc(db('an'), 'attendance/31'), checkIn({ reviewStatus: 'APPROVED' }))));
test('check-in: không chấm công hộ, không tự khai giờ', async () => {
  const put = (id, extra, uid = 'an') => setDoc(doc(db(uid), `attendance/${id}`), checkIn(extra));
  await assertFails(put(38, {}, 'binh'));
  await assertFails(put(39, { uid: 'binh', employeeId: 2, employeeName: 'Bình' }));
  await assertFails(put(40, { employeeName: 'Bình' }));
  await assertFails(put(41, { checkInAt: new Date(2026, 11, 24, 8) }));
});
test('check-out: một lần, không tự duyệt cho mình', async () => {
  const ref = (uid) => doc(db(uid), 'attendance/30');
  await assertFails(updateDoc(ref('an'), { checkOutAt: serverTimestamp(), reviewStatus: 'APPROVED' }));
  await assertFails(updateDoc(ref('binh'), { checkOutAt: serverTimestamp() }));
  await assertSucceeds(updateDoc(ref('an'), { checkOutAt: serverTimestamp() }));
  await assertFails(updateDoc(ref('an'), { checkOutAt: serverTimestamp() }));
});
test('duyệt chấm công: chỉ quản lý, chỉ bản ghi đang chờ', async () => {
  const ref = (uid) => doc(db(uid), 'attendance/30');
  await assertFails(updateDoc(ref('an'), { reviewStatus: 'APPROVED' }));
  await assertSucceeds(updateDoc(ref('sep'), { reviewStatus: 'APPROVED' }));
  await assertFails(updateDoc(ref('sep'), { reviewStatus: 'REJECTED' }));
});
test('chấm công: nhân viên chỉ đọc của mình', async () => {
  const of = (uid, who) => getDocs(query(collection(db(uid), 'attendance'), where('uid', '==', who)));
  await assertSucceeds(of('an', 'an'));
  await assertFails(of('binh', 'an'));
  await assertSucceeds(getDocs(collection(db('sep'), 'attendance')));
});

test('không ai xoá được từ app, collection lạ bị cấm', async () => {
  await assertFails(deleteDoc(doc(db('sep'), 'tasks/20')));
  await assertFails(deleteDoc(doc(db('an'), 'attendance/30')));
  await assertFails(setDoc(doc(db('sep'), 'linhtinh/1'), { a: 1 }));
});
