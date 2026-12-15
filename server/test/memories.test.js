// node --test server/test/memories.test.js (Node 22.13+)
import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { DatabaseSync } from "node:sqlite";
import worker from "../src/index.js";

const uid = "12345678-1234-1234-1234-123456789abc";
const key = "local-example-only";

function fixture(t) {
  const db = new DatabaseSync(":memory:");
  t.after(() => db.close());
  db.exec(readFileSync(new URL("../schema.sql", import.meta.url), "utf8"));
  db.prepare("INSERT INTO profiles (uid,key,name,created) VALUES (?,?,?,0)").run(uid, key, "test");
  // D1 uses numbered parameters. Bind the same parameters to the in-memory SQLite driver.
  const DB = {
    prepare(sql) {
      const statement = db.prepare(sql);
      return { bind(...args) {
        const params = Object.fromEntries(args.map((v, i) => ["?" + (i + 1), v]));
        return { first: () => statement.get(params), all: () => ({ results: statement.all(params) }),
          run: () => ({ meta: statement.run(params) }) };
      }};
    },
    batch: queries => queries.map(q => q.all()),
  };
  const insert = db.prepare("INSERT INTO posts (id,uid,day,kind,deleted,hidden,scope,img,created) VALUES (?,?,?,?,?,?,'all','',0)");
  function post(id, day, { owner = uid, kind = "today", deleted = 0, hidden = 0 } = {}) {
    insert.run(id, owner, day, kind, deleted, hidden);
  }
  const now = t.mock.method(Date, "now", () => 0);
  async function me(time) {
    now.mock.mockImplementation(() => Date.parse(time + "+09:00"));
    const res = await worker.fetch(new Request(`https://local.test/v1/me?uid=${uid}&key=${key}`), { DB });
    const body = await res.json();
    assert.equal(res.status, 200, body.error);
    return body;
  }
  return { post, me, db, DB, now };
}

test("日本時間0時の切り替えと年またぎ。本人の公開可能な写真だけを取得し、カレンダーの期間は変えない", async t => {
  const { post, me } = fixture(t);
  post("today", "2027-01-05");
  post("yesterday", "2027-01-04");
  post("week", "2026-12-29");
  post("month", "2026-12-05");
  post("year", "2026-01-05");
  post("other", "2026-01-05", { owner: "other" });
  post("story", "2026-01-05", { kind: "story" });
  post("removed", "2026-01-05", { deleted: 1 });
  post("hidden", "2026-01-05", { hidden: 1 });
  const before = await me("2027-01-04T23:59:59");
  assert.equal(before.todayPost.id, "yesterday");
  assert.deepEqual(before.memories, []);
  const after = await me("2027-01-05T00:00:00");
  assert.equal(after.todayPost.id, "today");
  assert.deepEqual(after.memories.map(p => p.id), ["yesterday", "week", "month", "year"]);
  assert.deepEqual(after.calendar.map(p => p.id), ["week", "yesterday", "today"]);
});

test("存在しない月日を別の日に繰り上げない", async t => {
  const { post, me } = fixture(t);
  post("feb", "2027-02-28");
  post("mar", "2027-03-01");
  post("leap", "2028-02-29");
  assert.deepEqual((await me("2027-03-31T08:00:00")).memories, []);
  assert.deepEqual((await me("2028-02-29T08:00:00")).memories, []);
});

const guest = "aaaaaaaa-1111-1111-1111-111111111111";
const pal = "bbbbbbbb-2222-2222-2222-222222222222";
function album(t) {
  const { db, DB, now } = fixture(t);
  for (const id of [guest, pal]) db.prepare("INSERT INTO profiles (uid,key,name,created) VALUES (?,?,?,0)").run(id, key, id);
  db.prepare("INSERT INTO friends (a,b,status,t) VALUES (?,?,'ok',0)").run(uid, pal);
  const at = iso => now.mock.mockImplementation(() => Date.parse(iso + "+09:00"));
  const meet = day => db.prepare("INSERT INTO enc VALUES (?,?,?,'ble',?,?)").run(guest, uid, day, Date.now()/1000, Date.now()/1000);
  const call = async (id, path, data) => {
    const endpoint = "https://local.test/v1/" + path;
    const req = data ? new Request(endpoint, { method: "POST", body: JSON.stringify({ uid:id, key, ...data }) })
      : new Request(endpoint + "?albums=1&uid=" + id + "&key=" + key);
    const r = await worker.fetch(req, {DB});
    return { status:r.status, ...(await r.json()) };
  };
  const photo = (id, post) => worker.fetch(new Request("https://local.test/v1/img/" + post, {
    headers: id ? { "X-Walkshake-User":id, Authorization:"Bearer " + key } : {}
  }), {DB});
  const add = (options={}) => call(uid, "album/photo", {
    img:"YWFh".repeat(40), day:"2026-12-15", shotID:crypto.randomUUID(), scope:"all", ...options
  });
  return { db, at, meet, call, photo, add };
}

test("すれ違う前と後の写真をまとめ、写真別の公開範囲・投票・二重送信を守る", async t=>{
  const { db, at, meet, call, photo, add } = album(t);
  at("2026-12-15T00:00:00");
  const first = await add();
  assert.equal(first.status,200);
  assert.deepEqual((await call(guest,"home")).feed,[]);
  assert.equal((await photo(guest,first.id)).status,404);
  at("2026-12-15T17:00:00");
  meet("2026-12-15");
  at("2026-12-15T19:00:00");
  const limited = await add({scope:"friends"});
  const face = await add({person:true,scope:"friends"});
  const shot = {shotID:crypto.randomUUID(),poll:{a:"朝",b:"夜"}};
  const last = await add(shot);
  assert.equal((await add(shot)).id,last.id);
  const ids = (await call(guest,"home")).feed.map(x=>x.id);
  assert.deepEqual(ids,[first.id,last.id]);
  assert.deepEqual((await call(pal,"home")).feed.map(x=>x.id),[first.id,limited.id,face.id,last.id]);
  const mine = await call(uid,"me");
  assert.equal(mine.calendar.length,1);
  assert.equal(mine.calendar[0].photos.length,4);
  assert.equal(mine.todayPost.id,last.id);
  assert.equal((await photo(null,last.id)).status,404);
  assert.equal((await photo(guest,limited.id)).status,404);
  assert.equal((await photo(guest,face.id)).status,404);
  assert.equal((await photo(pal,face.id)).status,200);
  assert.equal((await call(guest,"like",{post:limited.id,on:true})).status,404);
  assert.equal((await call(guest,"like",{post:first.id,on:true})).status,200);
  assert.deepEqual((await call(guest,"vote",{post:last.id,choice:1})).pct,[0,100]);
  const feed = (await call(guest,"home")).feed;
  assert.ok(feed[0].liked && !feed[1].liked && feed[1].vote===1);
  assert.equal((await call(uid,"post/delete",{post:first.id})).status,200);
  assert.deepEqual((await call(guest,"home")).feed.map(x=>x.id),[last.id]);
  db.prepare("UPDATE posts SET hidden=1 WHERE id=?").run(last.id);
  assert.deepEqual((await call(guest,"home")).feed,[]);
  assert.equal((await photo(guest,last.id)).status,404);
});

test("23:59のすれ違いでも当日の朝から見られ、翌0時に終了。本人の記録は残る",async t=>{
  const { at, meet, call, photo, add } = album(t);
  at("2026-12-15T00:12:00");
  const early = await add();
  at("2026-12-15T23:59:59");
  meet("2026-12-15");
  assert.equal((await photo(guest,early.id)).status,200);
  assert.equal((await call(guest,"home")).feed[0].id,early.id);
  at("2026-12-16T00:00:00");
  assert.deepEqual((await call(guest,"home")).feed,[]);
  assert.deepEqual((await call(guest,"home")).people,[]);
  assert.equal((await photo(guest,early.id)).status,404);
  assert.equal((await photo(pal,early.id)).status,404);
  assert.equal((await photo(uid,early.id)).status,200);
  assert.equal((await call(uid,"me")).memories[0].id,early.id);
  assert.equal((await call(uid,"me")).todayPost,null);
  assert.equal((await add()).error,"day_changed");
  const morning=await add({day:"2026-12-16"});
  meet("2026-12-16");
  assert.deepEqual((await call(guest,"home")).feed.map(p=>p.id),[morning.id]);
});

test("非表示・ブロック後は一覧と画像と操作が同時に閉じる", async t => {
  const { at, meet, call, photo, add } = album(t);
  at("2026-12-15T09:00:00");
  meet("2026-12-15");
  const post = await add();
  assert.equal((await call(guest, "comment", {post:post.id, text:"いいね"})).status, 403);
  assert.equal((await call(pal, "comment", {post:post.id, text:"いいね"})).status, 200);
  assert.equal((await call(guest, "mute", {other:uid})).status, 200);
  assert.deepEqual((await call(guest,"home")).feed, []);
  assert.equal((await photo(guest,post.id)).status, 404);
  await call(guest, "mute", {other:uid, on:false});
  assert.equal((await photo(guest,post.id)).status, 200);
  assert.equal((await call(uid, "block", {other:guest})).status, 200);
  assert.deepEqual((await call(guest, "home")).people, []);
  assert.equal((await photo(guest,post.id)).status, 404);
  assert.equal((await call(guest,"react",{post:post.id, emoji:"👏"})).status, 404);
});

test("多数のすれ違い、同秒の追加、表紙だけの削除でも記録を保つ", async t => {
  const { db, at, meet, call, photo, add } = album(t);
  at("2026-12-15T10:00:00");
  meet("2026-12-15");
  const insert=db.prepare("INSERT INTO enc VALUES (?,?,?,'ble',?,?)");
  for(let i=0;i<125;i++) insert.run(guest,crypto.randomUUID(),"2026-12-15",Date.now()/1000,Date.now()/1000);
  const first = await add(), second = await add();
  const h=await call(guest,"home");
  assert.equal(h.people.length,126);
  assert.deepEqual(h.feed.map(x=>x.id),[first.id,second.id]);
  await call(uid,"post/delete",{post:second.id});
  assert.equal((await photo(guest,second.id)).status,404);
  const me=await call(uid,"me");
  assert.equal(me.todayPost.id,first.id);
  assert.equal(me.calendar[0].id,first.id);
  assert.equal(me.calendar[0].photos.length,1);
  await call(uid,"post/delete",{post:first.id});
  assert.deepEqual((await call(uid,"me")).calendar,[]);
  assert.equal((await call(guest,"home")).people.length,126);
});

test("1年前の記録のお知らせは日本時間の次の朝9時半が対象。過去の写真を他人に返さない", async t => {
  const { at, call, add } = album(t);
  at("2026-12-15T08:00:00");
  const post = await add();
  at("2027-12-14T09:29:59");
  assert.equal((await call(uid,"me")).reminderDay,null);
  at("2027-12-14T09:30:00");
  assert.equal((await call(uid,"me")).reminderDay,"2027-12-15");
  at("2027-12-15T00:00:00");
  const mine = await call(uid,"me");
  assert.equal(mine.reminderDay,"2027-12-15");
  assert.equal(mine.memories[0].id,post.id);
  assert.deepEqual((await call(pal,"home")).feed,[]);
  at("2027-12-15T09:30:00");
  assert.equal((await call(uid,"me")).reminderDay,null);
});

test("人物の有無によらず選んだ公開範囲を一覧・画像・反応・自分の記録に反映する", async t => {
  const { at, meet, call, photo, add } = album(t);
  at("2026-12-15T07:00:00");
  const shotID = crypto.randomUUID();
  const all = await add({ person: true, scope: "all" });
  const limited = await add({ person: true, scope: "friends", shotID });
  assert.equal(all.status, 200);
  assert.equal(limited.status, 200);
  assert.equal((await add({ person: true, scope: "unknown" })).error, "scope");
  assert.equal((await photo(guest, all.id)).status, 404);
  assert.deepEqual((await call(guest, "home")).feed, []);
  at("2026-12-15T09:00:00");
  meet("2026-12-15");
  const later = await add({ person: true, scope: "all" });
  // 同じ撮影の再送で、すでに友達限定の写真が別の範囲で公開されることはない。
  assert.equal((await add({ person: true, scope: "all", shotID })).id, limited.id);
  const mine = await call(uid, "me");
  assert.deepEqual(mine.calendar[0].photos.map(p => p.scope), ["all", "friends", "all"]);
  assert.equal(mine.todayPost.scope, "all");
  assert.deepEqual((await call(guest, "home")).feed.map(p => p.id), [all.id, later.id]);
  assert.deepEqual((await call(pal, "home")).feed.map(p => p.id), [all.id, limited.id, later.id]);
  assert.equal((await photo(null, all.id)).status, 404);
  assert.equal((await photo(guest, all.id)).status, 200);
  assert.equal((await photo(guest, limited.id)).status, 404);
  assert.equal((await photo(pal, limited.id)).status, 200);
  assert.equal((await call(guest, "like", { post: all.id, on: true })).status, 200);
  assert.equal((await call(guest, "like", { post: limited.id, on: true })).status, 404);
  at("2026-12-16T00:00:00");
  assert.equal((await photo(guest, later.id)).status, 404);
  assert.equal((await photo(pal, limited.id)).status, 404);
  assert.deepEqual((await call(uid, "me")).memories[0].photos.map(p => p.scope), ["all", "friends", "all"]);
});

test('フォロワーは明示した写真だけ。相互で友達、ブロックで双方解除',async t=>{
 const {at,meet,call,add,photo}=album(t);
 at('2026-12-14T12:00:00');meet('2026-12-14');
 at('2026-12-15T10:00:00');
 const follow=(x,y)=>call(x,'community',{op:'follow',other:y,on:true});
 assert.equal((await follow(guest,uid)).status,200);
 const ordinary=await add(), shared=await add({scope:'extended'}),limited=await add({scope:'friends'});
 assert.deepEqual((await call(guest,'home')).feed.map(p=>p.id),[shared.id]);
 assert.equal((await photo(guest,ordinary.id)).status,404);
 assert.equal((await photo(guest,shared.id)).status,200);
 assert.equal((await photo(guest,limited.id)).status,404);
 assert.equal((await follow(uid,guest)).status,200);
 assert.equal((await photo(guest,limited.id)).status,200);
 await call(uid,'block',{other:guest,on:true});
 assert.equal((await photo(guest,shared.id)).status,404);
 assert.deepEqual((await call(guest,'community',{op:'network'})).users,[]);
});
test('推しは双方の許可、公式は運営登録、未成年の友達制限も維持',async t=>{
 const {db,at,meet,call}=album(t);
 at('2026-12-15T12:00:00');meet('2026-12-15');
 db.prepare('INSERT INTO official_accounts VALUES (?)').run(pal);
 for(const x of [uid,guest])await call(x,'community',{op:'follow',on:true,other:pal});
 await call(guest,'community',{op:'fandom',on:true});
 const shared=async()=> (await call(guest,'community',{op:'network'})).shared;
 assert.deepEqual(await shared(),[]);
 await call(uid,'community',{op:'fandom',on:true});
 assert.equal((await shared())[0].uid,uid);
 db.prepare('UPDATE profiles SET birthyear=2009 WHERE uid=?').run(guest);
 assert.equal((await call(guest,'community',{op:'follow',on:true,other:uid})).error,'age');
});
test('街の集計は任意。重複・10人未満・15分未満・解除後を非表示',async t=>{
 const {db,at,call}=album(t);
 at('2026-12-15T12:02:00');
 const pulse={op:'pulse',x:11000,y:3500};
 await call(uid,'community',pulse);
 assert.equal(db.prepare('SELECT count(*) n FROM area_pulses').get().n,0);
 for(let i=0;i<9;i++){
 const id=crypto.randomUUID();
 db.prepare("INSERT INTO profiles (uid,key,name,created) VALUES (?,?,?,0)").run(id,key,'test');
 await call(id,'community',{op:'heat',on:true});await call(id,'community',pulse);await call(id,'community',pulse)
 }
 const city=async()=>await call(uid,'community',{op:'city'});
 at('2026-12-15T12:45:00');assert.deepEqual((await city()).zones,[]);
 at('2026-12-15T12:27:00');
 await call(uid,'community',{op:'heat',on:true});await call(uid,'community',pulse);
 at('2026-12-15T12:44:59');assert.deepEqual((await city()).zones,[]);
 at('2026-12-15T12:45:00');assert.deepEqual((await city()).zones,[{x:11000,y:3500,age:0,level:1,rising:0}]);
 await call(uid,'community',{op:'heat',on:false});assert.deepEqual((await city()).zones,[])
});
test('招待限定・参加枠・投票・終了後のアルバム・無効な購入',async t=>{
 const {db,at,call}=album(t);at('2026-12-15T12:00:00');
 const api=(x,op,extra={})=>call(x,'community',{op,...extra});
 const body={title:'散歩',venue:'公園',start:Date.now()/1000,end:Date.now()/1000+3600,question:'好きなのは',a:'朝',b:'夕方'};
 const r=await api(uid,'host',body);assert.equal(r.status,200,JSON.stringify(r));
 const event=r.id;
 assert.equal((await api(uid,'host',body)).error,'trial_used');
 assert.equal((await api(uid,'host',{...body,transaction:'123'})).error,'purchase');
 assert.deepEqual((await api(guest,'city')).events,[]);
 const e=(await api(uid,'city')).events[0];assert.equal(e.capacity,30);
 assert.equal((await api(guest,'join',{event})).status,400);
 assert.equal((await api(guest,'join',{code:e.code})).status,200);
 assert.equal((await api(guest,'city')).events[0].code,null);
 db.prepare('UPDATE gatherings SET capacity=2').run();
 assert.equal((await api(pal,'join',{code:e.code})).error,'full');
 assert.equal((await api(guest,'vote',{event,vote:0})).status,200);
 assert.equal((await api(guest,'vote',{event,vote:1})).status,200);
 assert.equal((await api(uid,'city')).events[0].votesA,0);
 assert.equal((await api(guest,'photo',{event,img:'/9j/AAAA'})).status,200);
 at('2026-12-15T13:00:00');assert.equal((await api(guest,'vote',{event,vote:1})).error,'ended');
 assert.equal((await api(uid,'gallery',{event})).rows.length,1);
 assert.equal((await api(pal,'gallery',{event})).status,400);
 await api(guest,'leave',{event});assert.deepEqual((await api(uid,'gallery',{event})).rows,[]);
});

test('公開イベントの招待コードは主催者のみ、第三者の投稿・操作を拒否',async t=>{
 const {at,call}=album(t);at('2026-12-15T14:00:00');
 const api=(x,op,extra={})=>call(x,'community',{op,...extra});
 const {id:event}=await api(uid,'host',{title:'街歩き',venue:'広場',listed:true,lat:35,lon:139,start:Date.now()/1000,end:Date.now()/1000+3600});
 const [visible]=(await api(guest,'city')).events;
 assert.equal(visible.lat,35);assert.equal(visible.code,null);assert.equal(visible.joined,0);
 assert.equal((await api(guest,'gallery',{event})).status,400);
 await api(guest,'join',{event});
 assert.equal((await api(guest,'cancel',{event})).status,400);
 assert.equal((await api(guest,'announce',{event,message:'a'})).status,400);
 await api(guest,'flag',{event});assert.deepEqual((await api(guest,'city')).events,[]);
 await api(uid,'cancel',{event});assert.deepEqual((await api(pal,'city')).events,[]);
});

test('課金枠はApple応答・購入者・商品で照合、リトライで二重発行しない',async t=>{
 const {db,DB,now}=fixture(t);
 now.mock.mockImplementation(()=>Date.parse("2026-12-15T14:00:00+09:00"));
 const {privateKey}=await crypto.subtle.generateKey({name:'ECDSA',namedCurve:'P-256'},true,['sign','verify']);
 const env={DB,APPLE_IAP_KID:'sample',APPLE_IAP_ISSUER:'sample',APPLE_IAP_KEY:Buffer.from(await crypto.subtle.exportKey('pkcs8',privateKey)).toString('base64')};
 const tx={transactionId:'1234',bundleId:'com.koshin.walkshake',environment:'Production',appAccountToken:guest,type:'Consumable',quantity:1,productId:'com.koshin.walkshake.event.light'};
 t.mock.method(globalThis,'fetch',async(url,opts)=>{
  assert.equal(url,'https://api.storekit.apple.com/inApps/v1/transactions/1234');assert.match(opts.headers.Authorization,/^Bearer /);
  return Response.json({signedTransactionInfo:'header.'+Buffer.from(JSON.stringify(tx)).toString('base64url')+'.mock'})
 });
 const host=async()=>await (await worker.fetch(new Request('https://local.test/v1/community',{method:'POST',body:JSON.stringify({uid,key,op:'host',title:'ライブ',venue:'広場',start:Date.now()/1000,end:Date.now()/1000+3600,transaction:'1234'})}),env)).json();
 assert.equal((await host()).error,'purchase');
 tx.appAccountToken=uid;tx.environment='Sandbox';assert.equal((await host()).error,'purchase');
 tx.environment='Production';tx.revocationDate=1;assert.equal((await host()).error,'purchase');
 delete tx.revocationDate;
 const first=await host();assert.ok(first.id,JSON.stringify(first));assert.equal((await host()).id,first.id);
 assert.deepEqual(db.prepare("SELECT capacity FROM gatherings").all().map(x=>x.capacity),[100])
});

test('イベントの集計は終了後の参加者のみ、少人数のすれ違いと友達は非表示',async t=>{
 const {db,at,call}=album(t);
 at('2026-12-15T12:00:00');
 const api=(x,op,extra={})=>call(x,'community',{op,...extra});
 const start=Date.now()/1000;
 const {id:event}=await api(uid,'host',{title:'交流会',venue:'会場',listed:true,lat:35,lon:139,start,end:start+3600,cover:"HomeMorning"});
 assert.equal((await api(uid,'city')).events[0].cover,"HomeMorning");
 await api(guest,'join',{event});
 assert.equal((await api(uid,'recap',{event})).status,400);
 at('2026-12-15T13:00:00');
 assert.equal((await api(pal,'recap',{event})).status,400);
 assert.deepEqual(await api(uid,'recap',{event}),{status:200,limited:true});
 for(let i=0;i<8;i++)db.prepare("INSERT INTO attendance(event,uid,joined) VALUES(?,?,?)").run(event,crypto.randomUUID(),start);
 db.prepare("INSERT INTO enc VALUES (?,?,?,'ble',?,?)").run(uid,guest,'2026-12-15',start+60,start+60);
 db.prepare("INSERT INTO enc VALUES (?,?,?,'area',?,?)").run(uid,guest,'2026-12-15',start+80,start+80);
 db.prepare("INSERT INTO friends VALUES (?,?,'ok',?)").run(uid,guest,start+150);
 assert.deepEqual(await api(guest,'recap',{event}),{status:200,limited:false,pairs:1,friends:1});
});

test("参加者だけに最新の告知と開始予定を返し、退出・ミュート・中止で取り消す", async t => {
  const {call,at}=album(t);
  at("2026-12-15T12:00:00");
  const api=(x,op,extra={})=>call(x,"community",{op,...extra});
  const start=Date.now()/1000+7200;
  const {id:event}=await api(uid,"host",{title:"交流会",venue:"広場",listed:true,lat:35,lon:139,start,end:start+3600});
  assert.ok(event);
  await api(guest,"join",{event});
  assert.deepEqual((await call(guest,"me")).eventStarts,[{id:event,start}]);
  await api(uid,"announce",{event,message:"ひとつ目"});
  await api(uid,"announce",{event,message:"新しいメッセージ"});
  const ns=await call(guest,"notices");
  assert.equal(ns[0].kind,"event_news");
  assert.equal(ns[0].name,"交流会");
  assert.equal(ns[0].text,null);
  assert.equal(ns[1],undefined);
  assert.equal((await call(pal,"notices"))[0],undefined);
  assert.equal((await call(uid,"notices"))[0],undefined);
  await call(guest,"mute",{other:uid});
  assert.deepEqual((await call(guest,"me")).eventStarts,[]);
  assert.equal((await call(guest,"notices"))[0],undefined);
  await call(guest,"mute",{other:uid,on:false});
  await api(guest,"leave",{event});
  assert.deepEqual((await call(guest,"me")).eventStarts,[]);
  assert.equal((await call(guest,"notices"))[0],undefined);
  await api(guest,"join",{event});
  await api(uid,"cancel",{event});
  assert.deepEqual((await call(guest,"me")).eventStarts,[]);
  assert.equal((await call(guest,"notices"))[0].kind,"event_cancel");
  assert.equal((await call(guest,"notices"))[1],undefined);
});

test("重複・撤回・非表示の通知を省き、初回と再会を日単位で数える", async t => {
  const {db,call,at,meet,add}=album(t);
  at("2026-12-15T12:00:00");
  const {id:post}=await add();
  meet("2026-12-15");
  db.prepare("UPDATE profiles SET pref='東京' WHERE uid=?").run(uid);
  const stats=async()=> (await call(guest,"community",{op:"network"})).stats;
  assert.equal((await stats()).newPrefs,1);
  assert.equal((await stats()).reunions,0);
  meet("2026-12-01");
  assert.equal((await stats()).newPrefs,0);
  assert.equal((await stats()).reunions,1);
  const update=async on=>call(pal,"like",{post,on});
  const list=()=>call(uid,"notices");
  await update(true);await update(false);await update(true);
  assert.equal((await list())[0].kind,"like");
  assert.equal((await list())[1],undefined);
  await update(false);
  assert.equal((await list())[0],undefined);
  await update(true);await call(uid,"block",{other:pal});
  assert.equal((await list())[0],undefined);
});

test("匿名のいいねはIDとアイコンも隠す。申請の取り消しと承認を一覧に反映", async t => {
  const {db,call,at,meet,add}=album(t);
  at("2026-12-15T15:00:00");
  meet("2026-12-15");
  const {id:post}=await add();
  db.prepare("UPDATE profiles SET iconv=7 WHERE uid=?").run(guest);
  await call(guest,"like",{post,on:true});
  const list=async ()=>(await call(uid,"notices"))[0];
  const n=await list();
  assert.equal(n.kind,"like");
  assert.deepEqual([n.other,n.name,n.iconv],[null,null,null]);
  db.prepare("INSERT INTO friends VALUES (?,?,'pending',0)").run(guest,uid);
  db.prepare("INSERT INTO notices (id,uid,kind,other,t) VALUES ('req',?,'friend_req',?,?)").run(uid,guest,Date.now()/1000+1);
  assert.equal((await list()).kind,"friend_req");
  assert.equal((await list()).iconv,7);
  db.prepare("DELETE FROM friends WHERE a=? AND b=?").run(guest,uid);
  assert.equal((await list()).kind,"like");
  db.prepare("INSERT INTO friends VALUES (?,?,'ok',0)").run(guest,uid);
  assert.equal((await list()).kind,"like");
  assert.equal((await list()).iconv,7);
});
