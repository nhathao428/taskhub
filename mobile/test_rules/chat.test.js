// Chat nội bộ: ai đọc, ai gửi được gì, trên Firestore Emulator.
import { after, before, beforeEach, test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import {
  assertFails, assertSucceeds, initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  arrayRemove, arrayUnion, collection, deleteDoc, deleteField, doc, getDoc, getDocs,
  limit, onSnapshot, orderBy, query, serverTimestamp, setDoc, updateDoc, where, writeBatch,
} from 'firebase/firestore';

let env;
const sessions = new Map();
const db = (uid) => {
  if (!sessions.has(uid)) {
    sessions.set(uid, env.authenticatedContext(uid, { email: `${uid}@x.vn` }).firestore());
  }
  return sessions.get(uid);
};
const admin = (action) => env.withSecurityRulesDisabled((ctx) => action(ctx.firestore()));
const setRole = (uid, role) => admin((d) => updateDoc(doc(d, `users/${uid}`), { role }));

const ROOM = 'project_10';
const DM = 'dm_an_binh';
const messages = (uid, room) => getDocs(
  query(collection(db(uid), `chats/${room}/messages`), orderBy('sentAt', 'desc'), limit(30)));

const names = { an: 'An', binh: 'Bình', la: 'Lạ', sep: 'Sếp', sep2: 'Sếp Hai' };
const send = (uid, room, { id = `m${Math.random()}`, text = 'Chào', message = {}, last = {} } = {}) => {
  const d = db(uid);
  const data = { text, senderUid: uid, senderName: names[uid], sentAt: serverTimestamp(), ...message };
  return writeBatch(d)
    .set(doc(d, `chats/${room}/messages/${id}`), data)
    .update(doc(d, `chats/${room}`), { lastMessage: { ...data, id, ...last } })
    .commit();
};
const direct = (a, b, extra = {}) => {
  const memberUids = [a, b].sort();
  return {
    type: 'direct', projectId: null, projectName: null, memberUids,
    people: { [a]: names[a], [b]: names[b] }, viaChatId: null,
    createdAt: serverTimestamp(), lastMessage: null, ...extra,
  };
};
const openDirect = (uid, a, b, extra) => {
  const chat = direct(a, b, extra);
  return setDoc(doc(db(uid), `chats/dm_${chat.memberUids.join('_')}`), chat);
};
const projectChat = (extra = {}) => ({
  type: 'project', projectId: 11, projectName: 'Q', memberUids: ['an'],
  people: { sep: 'Sếp', an: 'An' }, viaChatId: null,
  createdAt: serverTimestamp(), lastMessage: null, ...extra,
});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-taskhub-chat',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
});
after(() => env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await admin(async (d) => {
    const now = new Date();
    const batch = writeBatch(d);
    Object.entries(names).forEach(([uid, name], i) => batch.set(doc(d, `users/${uid}`), {
      username: uid, email: `${uid}@x.vn`, role: uid.startsWith('sep') ? 'MANAGER' : 'EMPLOYEE',
      employeeId: i + 1, employeeName: name, createdAt: now,
    }));
    for (const [id, name] of [[10, 'P'], [11, 'Q']]) {
      batch.set(doc(d, `projects/${id}`), {
        name, description: null, startDate: '2026-12-01', endDate: null, status: 'ongoing', group: null,
      });
    }
    batch.set(doc(d, `chats/${ROOM}`), projectChat({
      projectId: 10, projectName: 'P', memberUids: ['an', 'binh'],
      people: { an: 'An', binh: 'Bình', sep: 'Sếp' }, createdAt: now,
    }));
    batch.set(doc(d, `chats/${DM}`), { ...direct('an', 'binh'), createdAt: now });
    for (const room of [ROOM, DM]) {
      batch.set(doc(d, `chats/${room}/messages/cu`), { text: 'Cũ', senderUid: 'an', senderName: 'An', sentAt: now });
    }
    await batch.commit();
  });
});

test('chat dự án: thành viên và quản lý đọc, gửi được; người ngoài thì không', async () => {
  for (const uid of ['an', 'binh', 'sep', 'sep2']) {
    await assertSucceeds(getDoc(doc(db(uid), `chats/${ROOM}`)));
    await assertSucceeds(messages(uid, ROOM));
    await assertSucceeds(send(uid, ROOM));
  }
  await assertFails(getDoc(doc(db('la'), `chats/${ROOM}`)));
  await assertFails(getDoc(doc(db('la'), `chats/${ROOM}/messages/cu`)));
  await assertFails(messages('la', ROOM));
  await assertFails(send('la', ROOM));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), `chats/${ROOM}`)));
});

test('chat riêng: chỉ hai người trong cuộc, quản lý cũng không đọc được', async () => {
  await assertSucceeds(messages('binh', DM));
  await assertSucceeds(send('binh', DM));
  for (const uid of ['la', 'sep']) {
    await assertFails(getDoc(doc(db(uid), `chats/${DM}`)));
    await assertFails(messages(uid, DM));
    await assertFails(send(uid, DM));
  }
});

test('danh sách chat: chỉ hỏi được chat của mình, quản lý thêm mọi chat dự án', async () => {
  const mine = (uid, who = uid) => getDocs(
    query(collection(db(uid), 'chats'), where('memberUids', 'array-contains', who)));
  const projects = (uid) => getDocs(query(collection(db(uid), 'chats'), where('type', '==', 'project')));
  assert.equal((await mine('an')).size, 2);
  assert.equal((await mine('la')).size, 0);
  assert.equal((await projects('sep')).size, 1);
  await assertFails(mine('la', 'an'));
  await assertFails(mine('sep', 'an'));
  await assertFails(projects('an'));
  await assertFails(getDocs(collection(db('sep'), 'chats')));
});

test('tin nhắn: không giả tên, giả giờ, gửi rỗng hay quá dài', async () => {
  await assertFails(send('an', DM, { message: { senderUid: 'binh', senderName: 'Bình' } }));
  await assertFails(send('an', DM, { message: { senderName: 'Sếp' } }));
  await assertFails(send('an', DM, { message: { sentAt: new Date(2020, 1, 1) } }));
  await assertFails(send('an', DM, { text: '' }));
  await assertFails(send('an', DM, { text: ' \n ' }));
  await assertFails(send('an', DM, { text: 'a'.repeat(2001) }));
  await assertFails(send('an', DM, { message: { link: 'x' } }));
  await assertSucceeds(send('an', DM, { text: 'ạ'.repeat(2000) }));
});

test('tin nhắn: gửi rồi thì không ai sửa, xoá hay ghi đè được', async () => {
  const ref = (uid) => doc(db(uid), `chats/${ROOM}/messages/cu`);
  for (const uid of ['an', 'binh', 'sep']) {
    await assertFails(updateDoc(ref(uid), { text: 'Sửa' }));
    await assertFails(deleteDoc(ref(uid)));
  }
  await assertFails(send('an', ROOM, { id: 'cu' }));
});

test('tin cuối phải khớp tin vừa gửi', async () => {
  await assertFails(send('an', DM, { last: { text: 'Khác' } }));
  await assertFails(send('an', DM, { last: { id: 'cu' } }));
  await assertFails(setDoc(doc(db('an'), `chats/${DM}/messages/le`),
    { text: 'Lẻ', senderUid: 'an', senderName: 'An', sentAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(db('an'), `chats/${DM}`), {
    lastMessage: { id: 'cu', text: 'Cũ', senderUid: 'an', senderName: 'An', sentAt: serverTimestamp() },
  }));
  await assertFails(updateDoc(doc(db('an'), `chats/${DM}`), { lastMessage: null }));
});

test('mở chat riêng: quản lý với bất kỳ ai, nhân viên với quản lý', async () => {
  await assertSucceeds(openDirect('sep', 'sep', 'la'));
  await assertSucceeds(openDirect('la', 'la', 'sep2'));
  await assertSucceeds(openDirect('sep', 'sep', 'sep2'));
});

test('mở chat riêng: hai nhân viên phải cùng một chat dự án', async () => {
  await admin((d) => deleteDoc(doc(d, `chats/${DM}`)));
  await assertFails(openDirect('an', 'an', 'binh'));
  await assertFails(openDirect('la', 'an', 'la', { viaChatId: ROOM }));
  await assertSucceeds(openDirect('an', 'an', 'binh', { viaChatId: ROOM }));
  await assertFails(openDirect('la', 'binh', 'la', { viaChatId: 'dm_an_binh' }));
});

test('mở chat riêng: không mở hộ người khác, không giả tên, không tạo trùng', async () => {
  await assertFails(openDirect('la', 'an', 'sep'));
  await assertFails(openDirect('an', 'an', 'sep', { people: { an: 'An', sep: 'Giả' } }));
  await assertFails(openDirect('sep', 'sep', 'sep'));
  await assertFails(setDoc(doc(db('an'), 'chats/dm_khac'), direct('an', 'sep')));
  await assertFails(setDoc(doc(db('an'), 'chats/dm_an_sep'),
    { ...direct('an', 'sep'), memberUids: ['an', 'sep', 'la'] }));
  await assertSucceeds(openDirect('an', 'an', 'sep'));
  await assertFails(openDirect('sep', 'an', 'sep'));
});

test('chat dự án: chỉ quản lý tạo, phải khớp dự án có thật', async () => {
  const create = (uid, id, extra) => setDoc(doc(db(uid), `chats/${id}`), projectChat(extra));
  await assertFails(create('an', 'project_11'));
  await assertFails(create('sep', 'project_11', { projectName: 'Tên khác' }));
  await assertFails(create('sep', 'project_99', { projectId: 99 }));
  await assertFails(create('sep', 'tu_do'));
  await assertFails(create('sep', 'project_11', { memberUids: ['an', 'binh'] }));
  await assertSucceeds(create('sep', 'project_11'));
  await assertFails(create('sep2', 'project_11'));
});

test('thành viên: chỉ quản lý thêm bớt, và chỉ ở chat dự án', async () => {
  const add = (uid, room) => updateDoc(doc(db(uid), `chats/${room}`),
    { memberUids: arrayUnion('la'), 'people.la': 'Lạ' });
  await assertFails(add('la', ROOM));
  await assertFails(add('an', ROOM));
  await assertFails(add('an', DM));
  await assertFails(add('sep', DM));
  await assertSucceeds(add('sep', ROOM));
  await assertSucceeds(messages('la', ROOM));
});

test('bị đưa ra khỏi chat dự án thì mất quyền ngay', async () => {
  await assertSucceeds(messages('binh', ROOM));
  await assertSucceeds(updateDoc(doc(db('sep'), `chats/${ROOM}`),
    { memberUids: arrayRemove('binh'), 'people.binh': deleteField() }));
  await assertFails(messages('binh', ROOM));
  await assertFails(send('binh', ROOM));
});

test('đổi vai trò: quản lý bị hạ thì mất chat dự án, nhân viên được nâng thì có', async () => {
  await assertSucceeds(messages('sep2', ROOM));
  await setRole('sep2', 'EMPLOYEE');
  await assertFails(messages('sep2', ROOM));
  await assertFails(send('sep2', ROOM));
  await assertFails(updateDoc(doc(db('sep2'), `chats/${ROOM}`), { 'people.sep2': 'Sếp Hai' }));

  await assertFails(messages('la', ROOM));
  await setRole('la', 'MANAGER');
  await assertSucceeds(messages('la', ROOM));
});

test('đổi vai trò: không ảnh hưởng chat riêng đang có', async () => {
  await assertSucceeds(openDirect('an', 'an', 'sep'));
  await setRole('sep', 'EMPLOYEE');
  await assertSucceeds(send('sep', 'dm_an_sep'));
  await assertSucceeds(messages('an', 'dm_an_sep'));
});

test('mốc đã đọc: của ai người nấy đọc và ghi', async () => {
  const mark = (uid, who) => setDoc(doc(db(uid), `chatReads/${who}`),
    { marks: { [DM]: serverTimestamp() } }, { merge: true });
  await assertSucceeds(mark('an', 'an'));
  await assertFails(mark('binh', 'an'));
  await assertFails(getDoc(doc(db('sep'), 'chatReads/an')));
  await assertSucceeds(getDoc(doc(db('an'), 'chatReads/an')));
});

test('tin mới tới máy người kia ngay, không cần làm mới', async () => {
  let stop;
  const seen = new Promise((resolve) => {
    // Emulator có thể bỏ sót lệnh ghi tới đúng lúc listener đang được mở.
    const listening = new Promise((ready) => {
      const latest = query(collection(db('binh'), `chats/${DM}/messages`), orderBy('sentAt', 'desc'), limit(30));
      stop = onSnapshot(latest, { includeMetadataChanges: true }, (s) => {
        if (s.metadata.fromCache) return;
        ready();
        if (s.docs[0]?.data().text === 'Mới') resolve(true);
      });
    });
    listening.then(() => send('an', DM, { text: 'Mới' }));
  });
  assert.equal(await seen, true);
  stop();
});

test('hai người gửi cùng lúc: giữ đủ tin, tin cuối là một trong hai', async () => {
  const jobs = Array.from({ length: 10 }, (_, i) =>
    send(i % 2 ? 'an' : 'binh', ROOM, { id: `c${i}`, text: `Tin ${i}` }));
  await Promise.all(jobs);
  assert.equal((await messages('an', ROOM)).size, 11);
  const last = (await getDoc(doc(db('an'), `chats/${ROOM}`))).data().lastMessage;
  assert.match(last.id, /^c\d$/);
});
