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
        return { first: () => statement.get(params), all: () => ({ results: statement.all(params) }) };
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
  return { post, me };
}

test("4時の切り替えと年またぎ。本人の公開可能な写真だけを取得し、カレンダーの期間は変えない", async t => {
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
  const before = await me("2027-01-05T03:59:59");
  assert.equal(before.todayPost.id, "yesterday");
  assert.deepEqual(before.memories, []);
  const after = await me("2027-01-05T04:00:00");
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
