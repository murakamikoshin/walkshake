import { community, visibleGathering } from './community.js';
// Walkshake のサーバー（Cloudflare Worker + D1）
//
// すれ違いの判定は3つ：
//   area   … 同じ時間（前後5分）に同じマス目かとなり（約150m四方）にいた
//   ble    … Bluetoothで相手の合言葉を読めた
//   nearby … 「近くの人と」で見つけた（このときだけ遅延なしで見える）
// 判定したら、両方の側に記録する（どちらかが拾えれば、お互いにすれ違ったことになる）
//
// 完全版（12/12）で足したもの：プロフィール、今日の1枚・ストーリー（投票つき）、♡・リアクション・コメント、
// 友達（ID・QR・招待リンク）、見ないようにする・ブロック・通報（証拠を保存）、お知らせ

const WINDOW = 300;              // マス目の照合は前後5分
const TOKEN_TTL = 2 * 3600;      // 合言葉は2時間まで有効
const DAY = 86400;
const BASE32 = "0123456789bcdefghjkmnpqrstuvwxyz";
const EMOJIS = ["😂", "😍", "🔥", "👏", "😮", "🥹"];
const HIDE_AFTER_REPORTS = 3;    // 別々の人から3件通報されたら、その投稿は出さない

const json = (o, s = 200) => new Response(JSON.stringify(o), { status: s, headers: { "content-type": "application/json" } });
const bad = (m, s = 400) => json({ error: m }, s);
const okUid = (u) => typeof u === "string" && /^[0-9a-f-]{36}$/.test(u);
const rid = () => crypto.randomUUID().replace(/-/g, "");

// 日本時間の午前0時で日付を区切る（アプリと同じ）
function dayOf(t) {
  return new Date((t + 9 * 3600) * 1000).toISOString().slice(0, 10);
}

// ---------- geohash ----------
function decode(gh) {
  let lat = [-90, 90], lon = [-180, 180], even = true;
  for (const c of gh) {
    const v = BASE32.indexOf(c);
    for (let b = 4; b >= 0; b--) {
      const bit = (v >> b) & 1, r = even ? lon : lat, mid = (r[0] + r[1]) / 2;
      if (bit) r[0] = mid; else r[1] = mid;
      even = !even;
    }
  }
  return { lat: (lat[0] + lat[1]) / 2, lon: (lon[0] + lon[1]) / 2, h: lat[1] - lat[0], w: lon[1] - lon[0] };
}
function encode(lat, lon, p) {
  let la = [-90, 90], lo = [-180, 180], even = true, bit = 0, ch = 0, out = "";
  while (out.length < p) {
    const r = even ? lo : la, v = even ? lon : lat, mid = (r[0] + r[1]) / 2;
    if (v >= mid) { ch = (ch << 1) | 1; r[0] = mid; } else { ch <<= 1; r[1] = mid; }
    even = !even;
    if (++bit === 5) { out += BASE32[ch]; bit = 0; ch = 0; }
  }
  return out;
}
function around(gh) {
  const { lat, lon, h, w } = decode(gh), out = [];
  for (const dy of [-1, 0, 1]) for (const dx of [-1, 0, 1]) out.push(encode(lat + dy * h, lon + dx * w, gh.length));
  return [...new Set(out)];
}

// ---------- 文字のチェック（連絡先・URL・SNSのID・会う誘い） ----------
function norm(s) {
  return String(s).normalize("NFKC").toLowerCase()
    .replace(/[ァ-ヶ]/g, (c) => String.fromCharCode(c.charCodeAt(0) - 0x60))
    .replace(/[\s　・._\-ー〜~]/g, "");
}
const NG = [/\d{8,}/, /https?/, /www/, /\.(com|jp|net|me|io)/, /@/, /line|らいん/, /insta|いんすた/, /twitter|ついったー|えっくす/, /tiktok|てぃっくとっく/, /discord|でぃすこ/,
  /あおう|あおっ|あいたい|あえる/, /まちあわせ/, /のもう|のみいこ|のみにいこ/, /でーと|ごはんいこ/, /dm|でぃーえむ/, /idおしえ|でんわばんごう|れんらくさき/];
const ngBad = (s) => { const n = norm(s); return NG.some((r) => r.test(n)); };


// ---------- メール（確認コード） ----------
const okEmail = (e) => typeof e === "string" && e.length <= 120 && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(e);
async function sha(s) {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
async function sendMail(env, to, code) {
  if (!env.RESEND_API_KEY) throw new Error("mail not configured");
  const from = env.MAIL_FROM || "Walkshake <no-reply@send.koshinstudio.com>";
  const r = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { authorization: `Bearer ${env.RESEND_API_KEY}`, "content-type": "application/json" },
    body: JSON.stringify({
      from, to: [to], subject: `Walkshakeの確認コード ${code}`,
      text: `Walkshakeの確認コードは ${code} です。\n10分で使えなくなります。\n心当たりがなければ、このメールは消してください。`,
      html: `<div style="font-family:-apple-system,sans-serif;padding:24px"><p>Walkshakeの確認コード</p><p style="font-size:34px;font-weight:800;letter-spacing:6px">${code}</p><p style="color:#777">10分で使えなくなります。心当たりがなければ、このメールは消してください。</p></div>`,
    }),
  });
  if (!r.ok) throw new Error("mail " + r.status + " " + (await r.text()).slice(0, 200));
}


// ---------- Apple・Googleでログイン（IDトークンを確かめる） ----------
const b64url = (s) => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/") + "===".slice((s.length + 3) % 4)), (c) => c.charCodeAt(0));
const JWKS = {
  apple: { url: "https://appleid.apple.com/auth/keys", iss: ["https://appleid.apple.com"] },
  google: { url: "https://www.googleapis.com/oauth2/v3/certs", iss: ["https://accounts.google.com", "accounts.google.com"] },
};
async function verifyIdToken(provider, token, aud) {
  const [h, p, sig] = String(token || "").split(".");
  if (!h || !p || !sig) throw new Error("token");
  const header = JSON.parse(new TextDecoder().decode(b64url(h)));
  const claims = JSON.parse(new TextDecoder().decode(b64url(p)));
  const { keys } = await (await fetch(JWKS[provider].url, { cf: { cacheTtl: 3600 } })).json();
  const jwk = keys.find((k) => k.kid === header.kid);
  if (!jwk || header.alg !== "RS256") throw new Error("key");
  const key = await crypto.subtle.importKey("jwk", jwk, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["verify"]);
  const ok = await crypto.subtle.verify("RSASSA-PKCS1-v1_5", key, b64url(sig), new TextEncoder().encode(h + "." + p));
  if (!ok) throw new Error("sig");
  const now = Math.floor(Date.now() / 1000);
  if (!JWKS[provider].iss.includes(claims.iss)) throw new Error("iss");
  const auds = String(aud || "").split(",").filter(Boolean);
  if (!auds.includes(claims.aud)) throw new Error("aud");
  if (claims.exp < now) throw new Error("exp");
  return claims;
}
// ログインの共通：登録済みならそのアカウントに入る。新しければこの端末のアカウントにつなぐ
async function signIn(env, uid, key, provider, sub, email) {
  const now = Math.floor(Date.now() / 1000);
  const known = await env.DB.prepare(`SELECT i.uid, p.key, p.name, p.handle FROM identities i JOIN profiles p ON p.uid = i.uid WHERE i.provider = ?1 AND i.sub = ?2`).bind(provider, sub).first();
  if (known) return json({ ok: true, existing: true, uid: known.uid, key: known.key, name: known.name, handle: known.handle });
  const hasProfile = await env.DB.prepare(`SELECT 1 FROM profiles WHERE uid = ?1`).bind(uid).first();
  if (hasProfile && !(await auth(env, uid, key))) return bad("auth", 401);
  await env.DB.prepare(`INSERT OR REPLACE INTO identities (provider, sub, uid, email, t) VALUES (?1, ?2, ?3, ?4, ?5)`).bind(provider, sub, uid, email || null, now).run();
  return json({ ok: true, existing: false });
}

// ---------- 共通 ----------
function vis(a, b, day, first, methods) {
  // 12/12：すれ違いは見つけた瞬間に見える（遅延なし）
  return first;
}
async function auth(env, uid, key) {
  if (!okUid(uid) || typeof key !== "string" || key.length < 16) return null;
  return await env.DB.prepare(`SELECT * FROM profiles WHERE uid = ?1 AND key = ?2`).bind(uid, key).first();
}
async function notice(env, uid, kind, other, post, text) {
  if (uid === other) return;
  await env.DB.prepare(`INSERT INTO notices (id, uid, kind, other, post, text, t) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)`)
    .bind(rid(), uid, kind, other || null, post || null, text || null, Math.floor(Date.now() / 1000)).run();
}
async function relation(env, me) {
  const [fr, bl, mu] = await env.DB.batch([
    env.DB.prepare(`SELECT a, b, status FROM friends WHERE a = ?1 OR b = ?1`).bind(me),
    env.DB.prepare(`SELECT uid, other FROM blocks WHERE uid = ?1 OR other = ?1`).bind(me),
    env.DB.prepare(`SELECT other FROM mutes WHERE uid = ?1`).bind(me),
  ]);
  const friends = new Set(), sent = new Set(), got = new Set();
  for (const r of fr.results) {
    const o = r.a === me ? r.b : r.a;
    if (r.status === "ok") friends.add(o); else if (r.a === me) sent.add(o); else got.add(o);
  }
  const blocked = new Set(bl.results.map((r) => (r.uid === me ? r.other : r.uid)));
  const muted = new Set(mu.results.map((r) => r.other));
  return { friends, sent, got, blocked, muted };
}
const isMinor = (by, now) => new Date(now * 1000).getUTCFullYear() - by < 18;

async function record(env, a, b, method, t) {
  if (a === b) return;
  const [pa, pb, bl] = await env.DB.batch([
    env.DB.prepare(`SELECT birthyear FROM profiles WHERE uid = ?1`).bind(a),
    env.DB.prepare(`SELECT birthyear FROM profiles WHERE uid = ?1`).bind(b),
    env.DB.prepare(`SELECT 1 FROM blocks WHERE (uid = ?1 AND other = ?2) OR (uid = ?2 AND other = ?1)`).bind(a, b),
  ]);
  if (bl.results.length) return;                                    // ブロックした相手とは二度とすれ違わない
  const ya = pa.results[0]?.birthyear, yb = pb.results[0]?.birthyear;
  if (ya && yb && isMinor(ya, t) !== isMinor(yb, t)) return;        // 18歳未満は大人とすれ違わない
  const day = dayOf(t);
  const before = await env.DB.prepare(`SELECT count(DISTINCT day) AS n, max(day = ?3) AS today FROM enc WHERE a = ?1 AND b = ?2`).bind(a, b, day).first();
  const up = `INSERT INTO enc (a, b, day, method, first, last) VALUES (?1, ?2, ?3, ?4, ?5, ?5)
              ON CONFLICT (a, b, day, method) DO UPDATE SET last = max(last, ?5), first = min(first, ?5)`;
  await env.DB.batch([env.DB.prepare(up).bind(a, b, day, method, t), env.DB.prepare(up).bind(b, a, day, method, t)]);
  // 同じ人と5日すれ違ったら、本人どうしに知らせる（ワンタップでその人とすれ違わないようにできる）
  if (!before?.today && (before?.n || 0) + 1 === 5) {
    await notice(env, a, "often", b);
    await notice(env, b, "often", a);
  }
}

function postOut(p, extra) {
  return {
    id: p.id, uid: p.uid, kind: p.kind, created: p.created, scope: p.scope,
    poll: p.poll_a ? { a: p.poll_a, b: p.poll_b } : null, ...extra,
  };
}

// アルバムの一覧・枚数・未読は、閲覧できる写真だけから作る。
// 画像や写真単位の操作でも、現在の公開範囲と午前0時の境界を再確認する。
async function canReadPhoto(env, viewer, photo, now) {
  if (!photo || photo.deleted || photo.hidden) return false;
  if (viewer === photo.uid) return true;
  const day = dayOf(now);
  if (photo.day !== day) return false;
  const rel = await relation(env, viewer);
  if (rel.blocked.has(photo.uid) || rel.muted.has(photo.uid)) return false;
  const reported = await env.DB.prepare("SELECT 1 FROM reports WHERE uid = ?1 AND post = ?2").bind(viewer, photo.id).first();
  if (reported) return false;
  if (rel.friends.has(photo.uid)) return true;
  if (photo.scope === "extended" && await env.DB.prepare("SELECT 1 FROM follows WHERE src=?1 AND dst=?2").bind(viewer,photo.uid).first()) return true;
  if (photo.scope !== "all" && photo.scope !== "extended") return false;
  // 旧版の今日の1枚は「人が写っていたら友達だけ」で投稿されたので、その範囲を変えない
  if (photo.kind === "today" && photo.person) return false;
  return !!(await env.DB.prepare("SELECT 1 FROM enc WHERE a = ?1 AND b = ?2 AND day = ?3 AND first <= ?4")
    .bind(viewer, photo.uid, day, now).first());
}

// 同日・同一投稿者の集合が1件の記録。既存の今日の1枚をそのまま引き継ぐ。
// 画像本体は含めない。並びは撮影順で同秒の追加には挿入順を使う。
function groupDays(rows) {
  const days = new Map();
  for (const { id, day, created, scope } of rows) {
    const record = days.get(day) || { day, photos: [] };
    record.id = id;
    record.photos.push({ id, created, scope });
    days.set(day, record);
  }
  return [...days.values()];
}

const postFields = "id, uid, kind, created, scope, person, poll_a, poll_b";
async function home(env, me, nodelay, albums) {
  const now = Math.floor(Date.now() / 1000), today = dayOf(now);
  const rel = await relation(env, me);
  const { results: encs } = await env.DB.prepare(
    `SELECT b, day, group_concat(method) AS methods, min(first) AS first, max(last) AS last FROM enc
     WHERE a = ?1 AND last >= ?2 GROUP BY b, day`).bind(me, now - 2 * DAY).all();
  // 旧クライアントだけが過去24時間のストーリー用に昨日の時刻を必要とする。
  const ppl = new Map();
  for (const e of encs) {
    if (rel.blocked.has(e.b) || (albums && e.day !== today)) continue;
    const methods = String(e.methods).split(",");
    const v = nodelay ? e.first : vis(me, e.b, e.day, e.first, methods);
    if (v > now) continue;
    const p = ppl.get(e.b) || { uid: e.b, today: false, last: 0, first: Infinity };
    if (e.day === today) { p.today = true; p.first = Math.min(p.first, e.first); }
    if (e.last >= now - DAY) p.last = Math.max(p.last, e.last);
    ppl.set(e.b, p);
  }
  const following = new Set(albums ? (await env.DB.prepare("SELECT dst FROM follows WHERE src=?1").bind(me).all()).results.map(r=>r.dst) : []);
  const uids = [...new Set([...ppl.keys(), ...rel.friends,...following])].filter((u) => !rel.blocked.has(u));
  if (!uids.length) return { people: [], feed: [], now };
  // すれ違いの多い日も、人数に比例してSQLのバインド数が増えないようにする。
  const candidates = JSON.stringify(uids);
  const ph = "SELECT value FROM json_each(?1)";
  const [profs, times, todayPosts, stories, myLikes, myReacts, myVotes, interacted, reported] = await env.DB.batch([
    env.DB.prepare(`SELECT uid, name, handle, iconv FROM profiles WHERE uid IN (${ph})`).bind(candidates),
    env.DB.prepare(`SELECT b, count(DISTINCT day) AS n FROM enc WHERE a = ?2 AND b IN (${ph}) GROUP BY b`).bind(candidates, me),
    env.DB.prepare(`SELECT ${postFields} FROM posts WHERE uid IN (${ph}) AND kind IN (${albums ? "'today','album'" : "'today'"}) AND day = ?2 AND deleted = 0 AND hidden = 0 ORDER BY created, rowid`).bind(candidates, today),
    env.DB.prepare(`SELECT ${postFields} FROM posts WHERE ${albums ? 0 : 1} AND uid IN (${ph}) AND kind = 'story' AND created > ?2 AND deleted = 0 AND hidden = 0 ORDER BY created`).bind(candidates, now - DAY),
    env.DB.prepare(`SELECT post FROM likes WHERE uid = ?1 AND t > ?2`).bind(me, now - 3 * DAY),
    env.DB.prepare(`SELECT post, emoji FROM reactions WHERE uid = ?1 AND t > ?2`).bind(me, now - 3 * DAY),
    env.DB.prepare(`SELECT post, choice FROM votes WHERE uid = ?1`).bind(me),
    env.DB.prepare(`SELECT owner, count(*) AS n FROM (SELECT owner FROM likes WHERE uid = ?1 UNION ALL SELECT owner FROM comments WHERE uid = ?1) GROUP BY owner`).bind(me),
    env.DB.prepare(`SELECT post FROM reports WHERE uid = ?1 AND post IS NOT NULL`).bind(me),
  ]);
  const prof = new Map(profs.results.map((p) => [p.uid, p]));
  const tm = new Map(times.results.map((r) => [r.b, r.n]));
  const liked = new Set(myLikes.results.map((r) => r.post));
  const reacted = new Map(myReacts.results.map((r) => [r.post, r.emoji]));
  const voted = new Map(myVotes.results.map((r) => [r.post, r.choice]));
  const inter = new Map(interacted.results.map((r) => [r.owner, r.n]));
  const rep = new Set(reported.results.map((r) => r.post));

  const pollIds = [...todayPosts.results, ...stories.results].filter((p) => p.poll_a && voted.has(p.id)).map((p) => p.id);
  const pollRes = new Map();
  for (let offset = 0; offset < pollIds.length; offset += 90) {
    const ids = pollIds.slice(offset, offset + 90);
    const { results } = await env.DB.prepare(`SELECT post, choice, count(*) AS n FROM votes WHERE post IN (${ids.map((_, i) => `?${i + 1}`).join(",")}) GROUP BY post, choice`).bind(...ids).all();
    for (const r of results) { const v = pollRes.get(r.post) || [0, 0]; v[r.choice] = r.n; pollRes.set(r.post, v); }
  }
  const canSee = (p, friend) => !rep.has(p.id) && (friend || p.scope === "extended" || (p.scope === "all" && !(p.kind === "today" && p.person)));
  const decorate = (p, friend) => {
    const pr = prof.get(p.uid) || {};
    const v = pollRes.get(p.id);
    return postOut(p, {
      name: pr.name || "だれか", iconv: pr.iconv || 0, friend, times: tm.get(p.uid) || 0,
      liked: liked.has(p.id), reaction: reacted.get(p.id) || null, canComment: friend,
      vote: voted.has(p.id) ? voted.get(p.id) : -1,
      pollPct: v ? [Math.round((100 * v[0]) / Math.max(1, v[0] + v[1])), Math.round((100 * v[1]) / Math.max(1, v[0] + v[1]))] : null,
    });
  };

  // すれ違った人は投稿の有無に関係なく一覧に残す。stories は旧クライアント専用。
  const people = [];
  for (const [u, p] of ppl) {
    if (!p.today || rel.muted.has(u)) continue;
    const friend = rel.friends.has(u), pr = prof.get(u) || {};
    const st = stories.results.filter((s) => s.uid === u && p.last && s.created <= p.last && canSee(s, friend)).map((s) => decorate(s, friend));
    people.push({ uid: u, name: pr.name || "だれか", iconv: pr.iconv || 0, friend, times: tm.get(u) || 1, first: p.first, stories: st });
  }
  people.sort((x, y) => (y.friend - x.friend) || (y.first - x.first));

  // 今日の写真を人ごとにまとめる。最新の見られる写真で枠の順序を決める。
  const records = new Map();
  for (const p of todayPosts.results) {
    if (rel.muted.has(p.uid)) continue;
    const friend = rel.friends.has(p.uid);
    if (!friend && !ppl.get(p.uid)?.today && !(p.scope === "extended" && following.has(p.uid))) continue;
    if (!canSee(p, friend)) continue;
    const score = (friend ? 100 : 0) + Math.min(50, (inter.get(p.uid) || 0) * 10) + Math.min(40, (tm.get(p.uid) || 0) * 8) - (now - p.created) / 3600;
    const record = records.get(p.uid) || { photos: [], friend };
    record.photos.push(decorate(p, friend));
    record.score = score;
    records.set(p.uid, record);
  }
  let feed = [...records.values()];
  feed.sort((a, b) => b.score - a.score);
  // 友達が2つ続いたら、すれ違った人を1つはさむ
  const fr = feed.filter((p) => p.friend), st = feed.filter((p) => !p.friend), out = [];
  let run = 0, fi = 0, si = 0;
  while (fi < fr.length || si < st.length) {
    const takeFriend = fi < fr.length && (si === st.length || (run < 2 && fr[fi].score >= st[si].score));
    if (takeFriend) { out.push(fr[fi++]); run++; } else { out.push(st[si++]); run = 0; }
  }
  feed = out.flatMap(record => albums ? record.photos : record.photos.slice(-1));
  return { people, feed, now };
}

async function me(env, prof, albums) {
  const kinds = albums ? "'today','album'" : "'today'";
  const now = Math.floor(Date.now() / 1000), today = dayOf(now), uid = prof.uid;
  // 午前0時区切りの日付から同じ日付を作る。存在しない日（2月31日など）はヒットしない。
  const [year, month, day] = today.split("-");
  const monthAgo = month === "01" ? `${Number(year) - 1}-12-${day}` : `${year}-${String(Number(month) - 1).padStart(2, "0")}-${day}`;
  const yearAgo = `${Number(year) - 1}-${month}-${day}`;
  // 次の日本時間9:30に対応する1年前の写真を確認。30日分の一覧からは判定できない。
  const morning = dayOf(now + DAY - (9 * 3600 + 30 * 60));
  const anniversary = String(Number(morning.slice(0, 4)) - 1) + morning.slice(4);
  const [tot, todayN, prefs, cal, stories, fr, likes, todayPost, memories, reminder, starts] = await env.DB.batch([
    env.DB.prepare(`SELECT count(DISTINCT b) AS n, count(*) AS rows, (SELECT count(DISTINCT p.country) FROM profiles p JOIN enc e ON e.b=p.uid WHERE e.a=?1 AND p.country != '') AS countries FROM enc WHERE a = ?1`).bind(uid),
    env.DB.prepare(`SELECT count(DISTINCT b) AS n FROM enc WHERE a = ?1 AND day = ?2`).bind(uid, today),
    env.DB.prepare(`SELECT p.pref AS pref, count(DISTINCT e.b) AS n FROM enc e JOIN profiles p ON p.uid = e.b WHERE e.a = ?1 AND p.pref != '' GROUP BY p.pref ORDER BY n DESC`).bind(uid),
    env.DB.prepare(`SELECT id, day, created, scope FROM posts WHERE uid = ?1 AND kind IN (${kinds}) AND deleted = 0 AND hidden = 0 AND day >= ?2 ORDER BY day, created, rowid`).bind(uid, dayOf(now - 30 * DAY)),
    env.DB.prepare(`SELECT id, created, poll_a, poll_b FROM posts WHERE ${albums ? 0 : 1} AND uid = ?1 AND kind = 'story' AND deleted = 0 AND created > ?2 ORDER BY created DESC`).bind(uid, now - DAY),
    env.DB.prepare(`SELECT f.a, f.b, f.status, p.name, p.handle, p.iconv, p.uid FROM friends f JOIN profiles p ON p.uid = (CASE WHEN f.a = ?1 THEN f.b ELSE f.a END) WHERE f.a = ?1 OR f.b = ?1`).bind(uid),
    env.DB.prepare(`SELECT count(*) AS n FROM likes l JOIN posts p ON p.id = l.post WHERE l.owner = ?1 AND p.day = ?2`).bind(uid, today),
    env.DB.prepare(`SELECT id, created, scope FROM posts WHERE uid = ?1 AND kind IN (${kinds}) AND day = ?2 AND deleted = 0 AND hidden = 0 ORDER BY created DESC, rowid DESC LIMIT 1`).bind(uid, today),
    // 本人用。プロフィールのカレンダーの期間や他の人のフィードは変えない。
    env.DB.prepare(`SELECT id, day, created, scope FROM posts WHERE uid = ?1 AND kind IN (${kinds}) AND deleted = 0 AND hidden = 0
                    AND day IN (?2, ?3, ?4, ?5) ORDER BY day DESC, created, rowid`).bind(uid, dayOf(now - DAY), dayOf(now - 7 * DAY), monthAgo, yearAgo),
    env.DB.prepare(`SELECT 1 FROM posts WHERE uid = ?1 AND day = ?2 AND kind IN (${kinds}) AND deleted = 0 AND hidden = 0 LIMIT 1`).bind(uid, anniversary),
    env.DB.prepare(`SELECT g.id, g.start FROM attendance a JOIN gatherings g ON g.id=a.event
       WHERE a.uid=?1 AND g.cancelled=0 AND g.start>?2 AND g.start<=?3 AND ${visibleGathering}
       AND NOT EXISTS(SELECT 1 FROM mutes WHERE uid=?1 AND other=g.owner)
       ORDER BY g.start,g.id LIMIT 100`).bind(uid, now+1800, now+7*DAY),
  ]);
  const friends = [], requests = [], sent = [];
  for (const r of fr.results) {
    const o = { uid: r.uid, name: r.name, handle: r.handle, iconv: r.iconv };
    if (r.status === "ok") friends.push(o); else if (r.b === uid) requests.push(o); else sent.push(o);
  }
  return {
    profile: { uid, name: prof.name, handle: prof.handle, pref: prof.pref, country: prof.country, birthyear: prof.birthyear, searchable: !!prof.searchable, iconv: prof.iconv },
    total: tot.results[0]?.n || 0, today: todayN.results[0]?.n || 0, prefs: prefs.results,
    countries: tot.results[0]?.countries || 0, likesToday: likes.results[0]?.n || 0,
    memories: albums ? groupDays(memories.results) : memories.results.map(({ id, day }) => ({ id, day })),
    calendar: albums ? groupDays(cal.results) : cal.results.map(({ id, day }) => ({ id, day })), stories: stories.results.map((s) => ({ id: s.id, created: s.created, poll: s.poll_a ? { a: s.poll_a, b: s.poll_b } : null })),
    todayPost: todayPost.results[0] || null, friends, requests, sent, now,
    eventStarts: starts.results,
    reminderDay: reminder.results.length ? morning : null,
    email: (await env.DB.prepare(`SELECT email FROM emails WHERE uid = ?1`).bind(uid).first())?.email || null,
    handleChangeAt: ((await env.DB.prepare(`SELECT max(t) AS t FROM handle_changes WHERE uid = ?1`).bind(uid).first())?.t || 0) + 30 * DAY,
    logins: (await env.DB.prepare(`SELECT provider FROM identities WHERE uid = ?1`).bind(uid).all()).results.map((r) => r.provider),
  };
}

// 自分の投稿についた反応（本人にだけ見える）。♡は人数だけ、名前はお互いに♡したときだけ
async function activity(env, me, postId) {
  const p = await env.DB.prepare(`SELECT id, uid, poll_a, poll_b FROM posts WHERE id = ?1 AND uid = ?2 AND deleted = 0 AND hidden = 0`).bind(postId, me).first();
  if (!p) return null;
  const rel = await relation(env, me);
  const [lk, rc, cm, vt, mine] = await env.DB.batch([
    env.DB.prepare(`SELECT l.uid, p.name FROM likes l JOIN profiles p ON p.uid = l.uid WHERE l.post = ?1`).bind(postId),
    env.DB.prepare(`SELECT r.uid, r.emoji, p.name FROM reactions r JOIN profiles p ON p.uid = r.uid WHERE r.post = ?1`).bind(postId),
    env.DB.prepare(`SELECT c.id, c.uid, c.text, c.t, p.name FROM comments c JOIN profiles p ON p.uid = c.uid WHERE c.post = ?1 ORDER BY c.t`).bind(postId),
    env.DB.prepare(`SELECT choice, count(*) AS n FROM votes WHERE post = ?1 GROUP BY choice`).bind(postId),
    env.DB.prepare(`SELECT DISTINCT owner FROM likes WHERE uid = ?1`).bind(me),
  ]);
  const iLiked = new Set(mine.results.map((r) => r.owner));
  const known = (u) => rel.friends.has(u) || iLiked.has(u);
  const v = [0, 0]; for (const r of vt.results) v[r.choice] = r.n;
  const sum = Math.max(1, v[0] + v[1]);
  return {
    likes: lk.results.length,
    likers: lk.results.filter((r) => known(r.uid)).map((r) => r.name),
    reactions: rc.results.map((r) => ({ emoji: r.emoji, name: known(r.uid) ? r.name : null })),
    comments: cm.results.map((r) => ({ id: r.id, name: r.name, text: r.text, t: r.t })),
    poll: p.poll_a ? { a: p.poll_a, b: p.poll_b, pct: [Math.round((100 * v[0]) / sum), Math.round((100 * v[1]) / sum)], n: v[0] + v[1] } : null,
  };
}

async function notices(env, me) {
  const rel = await relation(env, me);
  const [ns, mine] = await env.DB.batch([
    env.DB.prepare(`SELECT n.*,p.name,p.iconv,g.title AS eventTitle
      FROM notices n JOIN profiles p ON p.uid=n.other
      LEFT JOIN gatherings g ON n.kind IN ('event_news','event_cancel') AND g.id=n.post AND g.owner=n.other
      WHERE n.uid=?1 AND n.other!=?1
        AND NOT EXISTS (SELECT 1 FROM mutes WHERE uid=?1 AND other=n.other)
        AND NOT EXISTS (SELECT 1 FROM blocks WHERE (uid=?1 AND other=n.other) OR (uid=n.other AND other=?1))
        AND (n.kind!='follow' OR EXISTS (SELECT 1 FROM follows WHERE src=n.other AND dst=?1))
        AND (n.kind!='like' OR EXISTS (SELECT 1 FROM likes WHERE uid=n.other AND post=n.post))
        AND (n.kind!='react' OR EXISTS (SELECT 1 FROM reactions WHERE uid=n.other AND post=n.post AND emoji=n.text))
        AND (n.kind NOT IN ('comment','like','react') OR EXISTS
          (SELECT 1 FROM posts WHERE uid=?1 AND id=n.post AND deleted=0 AND hidden=0))
        AND (n.kind NOT IN ('event_news','event_cancel') OR (
          g.id IS NOT NULL AND g.cancelled=(n.kind='event_cancel') AND ${visibleGathering}
          AND EXISTS(SELECT 1 FROM attendance WHERE uid=?1 AND event=g.id)))
      ORDER BY n.t DESC,n.rowid DESC LIMIT 120`).bind(me),
    env.DB.prepare(`SELECT DISTINCT owner FROM likes WHERE uid = ?1`).bind(me),
  ]);
  const iLiked = new Set(mine.results.map((r) => r.owner));
  const seen = new Set();
  return ns.results.filter((n) => {
    if (n.kind === "friend_req" && !rel.got.has(n.other)) return false;
    if (["friend_ok","comment"].includes(n.kind) && !rel.friends.has(n.other)) return false;
    if (n.kind === "comment") return true;
    const group = JSON.stringify([n.kind,n.other,n.post]);
    if (seen.has(group)) return false;
    seen.add(group);
    return true;
  }).slice(0,60).map((n) => {
    const known = rel.friends.has(n.other) || iLiked.has(n.other) || ["follow", "friend_req", "friend_ok", "comment", "often"].includes(n.kind);
    return { id: n.id, kind: n.kind, other: known || n.eventTitle ? n.other : null,
      name: n.eventTitle ?? (known ? n.name : null), iconv: known && !n.eventTitle ? n.iconv : null,
      post: n.post, text: n.text, t: n.t };
  });
}

function invitePage(h, name) {
  const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);
  return new Response(`<!doctype html><html lang="ja"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Walkshakeで友達になる</title><style>body{margin:0;background:#0c0c0d;color:#f4f1ec;font:16px -apple-system,system-ui,sans-serif;display:grid;place-items:center;min-height:100vh;text-align:center}
b{font:900 28px ui-rounded,system-ui}i{color:#2be36f;font-style:normal}a{display:inline-block;margin-top:26px;background:#f4f1ec;color:#000;padding:16px 34px;border-radius:99px;font-weight:800;text-decoration:none}p{color:#a9a6a0}</style>
<div><b>walkshake<i>.</i></b><h2>${esc(name)}（@${esc(h)}）から友達の招待</h2><p>アプリを入れてから、下のボタンを押してね</p><a href="walkshake://u/${esc(h)}">Walkshakeで開く</a></div></html>`,
    { headers: { "content-type": "text/html; charset=utf-8" } });
}

const RESERVED = new Set(["walkshake", "walk_shake", "walk.shake", "walkshakeapp", "walkshake_app", "walkshake.app", "walkshake_jp", "walkshakejp", "walkshake.jp", "walkshake_official", "walkshakeofficial", "walkshake_team", "walkshake_support", "walkshake_news", "walkshake_info", "walkshake_help", "walkshake_staff", "walkshake_admin", "official", "team", "staff", "support", "help", "info", "news", "contact", "admin", "administrator", "root", "system", "sysadmin", "owner", "operator", "moderator", "mod", "mods", "security", "safety", "trust", "privacy", "legal", "terms", "policy", "report", "reports", "abuse", "api", "app", "apps", "ios", "android", "web", "www", "mail", "email", "noreply", "no_reply", "no.reply", "postmaster", "webmaster", "hostmaster", "null", "undefined", "none", "nil", "anonymous", "unknown", "guest", "user", "users", "test", "tester", "demo", "sample", "example", "bot", "bots", "everyone", "all", "here", "friends", "friend", "me", "you", "my", "settings", "account", "accounts", "login", "logout", "signin", "signup", "register", "home", "record", "records", "today", "now", "search", "explore", "discover", "notice", "notices", "notification", "notifications", "about", "blog", "press", "media", "jobs", "careers", "shop", "store", "pay", "billing", "premium", "plus", "pro", "verified", "invite", "share", "camera", "photo", "photos", "album", "albums", "map", "near", "nearby", "encounter", "encounters", "koshin", "koshinstudio", "koshin_studio", "koshin.studio", "murakamikoshin", "murakami_koshin", "walkshak", "walkshaker", "walkshakers", "walkshakes", "wlkshake", "walksheik", "walkshaku", "walkshaek", "wallkshake", "walkshakee", "walk_shak", "walkshake1", "surechigai", "sure_chigai", "surechigau", "kiroku", "kyounokiroku", "kyou_no_kiroku", "todaysrecord", "unei", "unei_jimukyoku", "jimukyoku", "kanri", "kanrisha", "koushiki", "kousiki", "shien", "sapo_to", "support_team", "customer", "cs", "ceo", "cto", "coo", "cfo", "founder", "cofounder", "dev", "devs", "developer", "developers", "engineer", "engineering", "design", "designer", "ops", "operations", "appstore", "apple", "google", "googleplay", "line", "instagram", "insta", "twitter", "x_official", "tiktok", "youtube", "facebook", "meta", "threads", "bereal", "discord", "police", "keisatsu", "government", "gov", "city", "payment", "payments", "refund", "refunds", "prize", "prizes", "campaign", "giveaway", "present", "tousen", "lottery", "reward", "rewards", "gift", "gifts", "coupon", "status", "health", "metrics", "debug", "staging", "stage", "prod", "production", "beta", "alpha", "cdn", "static", "assets", "img", "image", "images", "upload", "uploads", "download", "downloads", "callback", "oauth", "auth", "token", "tokens", "sso", "graphql", "rest", "console", "dashboard", "ad", "ads", "advert", "advertising", "partner", "partners", "sponsor", "sponsors", "business", "biz", "enterprise", "school", "schools", "japan", "nippon", "tokyo", "osaka", "official_jp", "jp", "en"]);
/** 運営が使う・運営と紛らわしいID。ADMIN_UIDS の人だけが取れる */
/** 予約のIDでも、その人に解放してあれば使える */
async function grantedHandle(env, h, uid) {
  return !!(await env.DB.prepare(`SELECT 1 FROM handle_grants WHERE handle = ?1 AND uid = ?2`).bind(h, uid).first());
}

function reservedHandle(h, uid, env) {
  const admins = String(env.ADMIN_UIDS || "").split(",").map((x) => x.trim()).filter(Boolean);
  if (admins.includes(uid)) return false;
  const bare = h.replace(/[._]/g, "");
  return RESERVED.has(h) || RESERVED.has(bare) || bare.includes("walkshake") || bare.includes("official") || bare.startsWith("koshin")
    || /^(admin|staff|support|moderat|official|system|root|unei|kanri|koushiki|kousiki|jimukyoku|security|verified|walkshak|surechigai)/.test(bare)
    || /(admin|staff|support|official|unei|kanri|koushiki|jimukyoku|verified)$/.test(bare)
    || /^(apple|google|line|instagram|twitter|tiktok|youtube|anthropic|claude)(official|jp|japan|support|help|team)?$/.test(bare);
}

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    const now = Math.floor(Date.now() / 1000);
    const path = url.pathname, q = url.searchParams;
    try {
      if (req.method === "GET") {
        if (path === "/") return new Response("walkshake ok");
        let m;
        if ((m = path.match(/^\/u\/([a-z0-9_.]{3,20})$/))) {
          const p = await env.DB.prepare(`SELECT name, handle FROM profiles WHERE handle = ?1`).bind(m[1]).first();
          return p ? invitePage(p.handle, p.name) : new Response("見つからない", { status: 404 });
        }
        if ((m = path.match(/^\/v1\/img\/([0-9a-f]{32})$/))) {
          const p = await env.DB.prepare(`SELECT id, kind, uid, day, scope, person, hidden, deleted FROM posts WHERE id = ?1 AND deleted = 0 AND hidden = 0`).bind(m[1]).first();
          if (!p) return bad("photo", 404);
          if (p.kind === "album" || (p.kind === "today" && (p.day !== dayOf(now) || req.headers.has("X-Walkshake-User")))) {
            const viewer = await auth(env, req.headers.get("X-Walkshake-User"), req.headers.get("Authorization")?.replace(/^Bearer /, ""));
            if (!viewer || !(await canReadPhoto(env, viewer.uid, p, now))) return bad("photo", 404);
          }
          const image = await env.DB.prepare("SELECT img FROM posts WHERE id = ?1 AND deleted = 0 AND hidden = 0").bind(p.id).first();
          if (!image) return bad("photo", 404);
          const bin = Uint8Array.from(atob(image.img), (c) => c.charCodeAt(0));
          return new Response(bin, { headers: { "content-type": "image/jpeg", "cache-control": "private, no-store" } });
        }
        if ((m = path.match(/^\/v1\/icon\/([0-9a-f-]{36})$/))) {
          const p = await env.DB.prepare(`SELECT icon FROM profiles WHERE uid = ?1`).bind(m[1]).first();
          if (!p?.icon) return new Response("", { status: 404 });
          const bin = Uint8Array.from(atob(p.icon), (c) => c.charCodeAt(0));
          return new Response(bin, { headers: { "content-type": "image/jpeg", "cache-control": "private, max-age=86400" } });
        }
        if (path === "/v1/encounters") {
          const uid = q.get("uid"), day = q.get("day") || dayOf(now);
          if (!okUid(uid)) return bad("uid");
          const { results } = await env.DB.prepare(
            `SELECT e.b AS other, COALESCE(p.name, u.name, 'だれか') AS name, group_concat(e.method) AS methods, min(e.first) AS first, max(e.last) AS last,
                    (SELECT count(DISTINCT day) FROM enc x WHERE x.a = e.a AND x.b = e.b AND x.day <= ?2) AS times
             FROM enc e LEFT JOIN users u ON u.uid = e.b LEFT JOIN profiles p ON p.uid = e.b
             WHERE e.a = ?1 AND e.day = ?2 GROUP BY e.b ORDER BY last DESC`).bind(uid, day).all();
          return json(results.map((r) => ({ ...r, methods: [...new Set(String(r.methods).split(","))] })));
        }
        // ここから下はログインが要る
        const prof = await auth(env, q.get("uid"), q.get("key"));
        if (!prof) return bad("auth", 401);
        if (path === "/v1/home") return json(await home(env, prof.uid, q.get("nodelay") === "1", q.get("albums") === "1"));
        if (path === "/v1/me") return json(await me(env, prof, q.get("albums") === "1"));
        if (path === "/v1/notices") return json(await notices(env, prof.uid));
        if (path === "/v1/activity") { const a = await activity(env, prof.uid, q.get("post")); return a ? json(a) : bad("post", 404); }
        if (path === "/v1/user") {
          // ID検索は「IDで検索できる」をオンにした人だけ。QR・招待リンクからは設定に関係なく引ける
          const h = String(q.get("handle") || "").toLowerCase().replace(/^@/, "");
          const p = await env.DB.prepare(`SELECT uid, name, handle, iconv, searchable, birthyear FROM profiles WHERE handle = ?1`).bind(h).first();
          if (!p || p.uid === prof.uid || (q.get("via") !== "link" && !p.searchable && !(await env.DB.prepare("SELECT 1 FROM official_accounts WHERE uid=?1").bind(p.uid).first()))) return json({ found: false });
          const rel = await relation(env, prof.uid);
          if (rel.blocked.has(p.uid)) return json({ found: false });
          return json({ found: true, uid: p.uid, name: p.name, handle: p.handle, iconv: p.iconv, friend: rel.friends.has(p.uid), sent: rel.sent.has(p.uid), got: rel.got.has(p.uid) });
        }
        return bad("not found", 404);
      }

      if (req.method !== "POST") return bad("method");
      const body = await req.json().catch(() => ({}));
      const uid = body.uid;
      if (!okUid(uid)) return bad("uid");
      const t = Math.min(now, Math.floor(Number(body.t) || now));

      // ---------- すれ違い（0.1 と同じ） ----------
      switch (path) {
        case "/v1/token": {
          const token = String(body.token || "");
          if (!/^[0-9a-f]{16}$/.test(token)) return bad("token");
          await env.DB.prepare(`INSERT OR REPLACE INTO tokens (token, uid, at) VALUES (?1, ?2, ?3)`).bind(token, uid, now).run();
          return json({ ok: true });
        }
        case "/v1/seen": {
          const row = await env.DB.prepare(`SELECT uid FROM tokens WHERE token = ?1 AND at > ?2`).bind(String(body.token || ""), now - TOKEN_TTL).first();
          if (row) await record(env, uid, row.uid, "ble", t);
          return json({ ok: true, matched: !!row });
        }
        case "/v1/met": {
          if (!okUid(body.other)) return bad("other");
          await record(env, uid, body.other, "nearby", t);
          return json({ ok: true });
        }
        case "/v1/area": {
          const cell = String(body.cell || "");
          if (!/^[0-9b-hjkmnp-z]{7}$/.test(cell)) return bad("cell");
          await env.DB.prepare(`INSERT INTO cells (uid, cell, t) VALUES (?1, ?2, ?3)`).bind(uid, cell, t).run();
          const near = around(cell);
          const sql = `SELECT DISTINCT uid FROM cells WHERE cell IN (${near.map((_, i) => `?${i + 4}`).join(",")}) AND t BETWEEN ?1 AND ?2 AND uid != ?3`;
          const { results } = await env.DB.prepare(sql).bind(t - WINDOW, t + WINDOW, uid, ...near).all();
          for (const r of results) await record(env, uid, r.uid, "area", t);
          return json({ ok: true, matched: results.length });
        }
        case "/v1/email/start": {
          // 確認コードを送る。同じアドレスへは1分に1回・1日10回まで
          const email = String(body.email || "").trim().toLowerCase();
          if (!okEmail(email)) return bad("email");
          const today = dayOf(now);
          const ex = await env.DB.prepare(`SELECT sent, count, day FROM email_codes WHERE email = ?1`).bind(email).first();
          if (ex && now - ex.sent < 60) return bad("wait", 429);
          if (ex && ex.day === today && ex.count >= 10) return bad("limit", 429);
          const code = String(100000 + (crypto.getRandomValues(new Uint32Array(1))[0] % 900000));
          try { await sendMail(env, email, code); } catch (e) { return json({ error: "mail", detail: String(e.message || e) }, 502); }
          const count = ex && ex.day === today ? ex.count + 1 : 1;
          await env.DB.prepare(`INSERT OR REPLACE INTO email_codes (email, hash, exp, tries, sent, count, day) VALUES (?1, ?2, ?3, 0, ?4, ?5, ?6)`)
            .bind(email, await sha(email + ":" + code), now + 600, now, count, today).run();
          const known = await env.DB.prepare(`SELECT 1 FROM emails WHERE email = ?1`).bind(email).first();
          return json({ ok: true, existing: !!known });
        }
        case "/v1/email/verify": {
          // コードが合えば：登録済みのアドレスならそのアカウントに入る（機種変更・入れ直し）。新しいアドレスならこの端末のアカウントにつなぐ
          const email = String(body.email || "").trim().toLowerCase();
          const row = await env.DB.prepare(`SELECT hash, exp, tries FROM email_codes WHERE email = ?1`).bind(email).first();
          if (!row || row.exp < now) return bad("expired");
          if (row.tries >= 5) return bad("tries", 429);
          if ((await sha(email + ":" + String(body.code || "").trim())) !== row.hash) {
            await env.DB.prepare(`UPDATE email_codes SET tries = tries + 1 WHERE email = ?1`).bind(email).run();
            return bad("code");
          }
          await env.DB.prepare(`DELETE FROM email_codes WHERE email = ?1`).bind(email).run();
          const known = await env.DB.prepare(`SELECT e.uid, p.key, p.name, p.handle FROM emails e JOIN profiles p ON p.uid = e.uid WHERE e.email = ?1`).bind(email).first();
          if (known) return json({ ok: true, existing: true, uid: known.uid, key: known.key, name: known.name, handle: known.handle });
          // もう登録してある端末のアカウントにつなぐときは、その端末の合言葉も要る（他人のアカウントにメールをつながせない）
          const hasProfile = await env.DB.prepare(`SELECT 1 FROM profiles WHERE uid = ?1`).bind(uid).first();
          if (hasProfile && !(await auth(env, uid, body.key))) return bad("auth", 401);
          await env.DB.batch([
            env.DB.prepare(`DELETE FROM emails WHERE uid = ?1`).bind(uid),
            env.DB.prepare(`INSERT INTO emails (email, uid, t) VALUES (?1, ?2, ?3)`).bind(email, uid, now),
          ]);
          return json({ ok: true, existing: false });
        }
        case "/v1/auth/apple":
        case "/v1/auth/google": {
          const provider = path.endsWith("apple") ? "apple" : "google";
          let c;
          try { c = await verifyIdToken(provider, body.idToken, provider === "apple" ? (env.APPLE_AUD || "com.koshin.walkshake") : env.GOOGLE_CLIENT_ID); }
          catch (e) { return bad("token: " + (e.message || e), 401); }
          return await signIn(env, uid, body.key, provider, c.sub, c.email);
        }
        case "/v1/register": {
          // 名前・ID・県・生まれた年。key はアプリが作った合言葉（以後の操作に使う）
          const name = String(body.name || "").trim().slice(0, 20);
          const handle = String(body.handle || "").toLowerCase();
          const key = String(body.key || "");
          if (!name) return bad("name");
          if (!/^[a-z0-9_.]{3,20}$/.test(handle)) return bad("handle");
          if (reservedHandle(handle, uid, env) && !(await grantedHandle(env, handle, uid))) return bad("handle_reserved", 409);
          if (key.length < 16) return bad("key");
          const by = Math.floor(Number(body.birthyear) || 0);
          if (by < 1900 || new Date().getUTCFullYear() - by < 16) return bad("age");
          const ex = await env.DB.prepare(`SELECT uid, key FROM profiles WHERE uid = ?1`).bind(uid).first();
          if (ex && ex.key !== key) return bad("auth", 401);
          const taken = await env.DB.prepare(`SELECT uid FROM profiles WHERE handle = ?1 AND uid != ?2`).bind(handle, uid).first()
            || await env.DB.prepare(`SELECT 1 FROM handle_changes WHERE old = ?1 AND uid != ?2 AND t > ?3`).bind(handle, uid, now - 14 * DAY).first();
          if (taken) return bad("handle_taken", 409);
          await env.DB.batch([
            env.DB.prepare(`INSERT INTO profiles (uid, key, handle, name, pref, birthyear, created) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7)
                            ON CONFLICT (uid) DO UPDATE SET handle = ?3, name = ?4, pref = ?5, birthyear = ?6`).bind(uid, key, handle, name, String(body.pref || "").slice(0, 10), by, now),
            env.DB.prepare(`INSERT INTO users (uid, name, created) VALUES (?1, ?2, ?3) ON CONFLICT (uid) DO UPDATE SET name = ?2`).bind(uid, name, now),
          ]);
          return json({ ok: true });
        }
      }

      // ---------- ここから下はログインが要る ----------
      const prof = await auth(env, uid, body.key);
      if (!prof) return bad("auth", 401);

      if (path === "/v1/community") return await community(env,prof,body,now,{json,bad,notice,sha,ngBad,rid,relation,dayOf,isMinor});

      if (["/v1/like", "/v1/react", "/v1/comment", "/v1/vote"].includes(path)) {
        const photo = await env.DB.prepare("SELECT id, kind, uid, day, scope, person, hidden, deleted FROM posts WHERE id = ?1").bind(String(body.post)).first();
        if (!photo || photo.deleted || photo.hidden || (photo.kind !== "story" && !(await canReadPhoto(env, uid, photo, now)))) return bad("post", 404);
      }
      switch (path) {
        case "/v1/profile": {
          const sets = [], args = [];
          if (body.name !== undefined) { const n = String(body.name).trim().slice(0, 20); if (!n) return bad("name"); sets.push("name"); args.push(n); }
          if (body.handle !== undefined) {
            const h = String(body.handle).toLowerCase();
            if (!/^[a-z0-9_.]{3,20}$/.test(h)) return bad("handle");
            if (h !== prof.handle) {
              const granted = await grantedHandle(env, h, uid);
              if (reservedHandle(h, uid, env) && !granted) return bad("handle_reserved", 409);
              const taken = await env.DB.prepare(`SELECT uid FROM profiles WHERE handle = ?1 AND uid != ?2`).bind(h, uid).first();
              if (taken) return bad("handle_taken", 409);
              const reserved = await env.DB.prepare(`SELECT 1 FROM handle_changes WHERE old = ?1 AND uid != ?2 AND t > ?3`).bind(h, uid, now - 14 * DAY).first();
              if (reserved) return bad("handle_taken", 409);
              const last = await env.DB.prepare(`SELECT max(t) AS t FROM handle_changes WHERE uid = ?1`).bind(uid).first();
              // 問い合わせで解放したIDは、30日待たずに変えられる
              if (!granted && last?.t && now - last.t < 30 * DAY) return json({ error: "handle_wait", days: Math.ceil((30 * DAY - (now - last.t)) / DAY) }, 429);
              sets.push("handle"); args.push(h);
              if (prof.handle) await env.DB.prepare(`INSERT INTO handle_changes (uid, old, t) VALUES (?1, ?2, ?3)`).bind(uid, prof.handle, now).run();
            }
          }
          if (body.pref !== undefined) { sets.push("pref"); args.push(String(body.pref).slice(0, 10)); }
          if (body.searchable !== undefined) { sets.push("searchable"); args.push(body.searchable ? 1 : 0); }
          if (body.icon !== undefined) {
            if (body.icon && body.icon.length > 400000) return bad("too big");
            sets.push("icon"); args.push(body.icon || null);
            sets.push("iconv"); args.push(body.icon ? prof.iconv + 1 : 0);
          }
          if (sets.length) {
            await env.DB.prepare(`UPDATE profiles SET ${sets.map((s, i) => `${s} = ?${i + 2}`).join(", ")} WHERE uid = ?1`).bind(uid, ...args).run();
            if (body.name !== undefined) await env.DB.prepare(`UPDATE users SET name = ?2 WHERE uid = ?1`).bind(uid, args[0]).run();
          }
          return json({ ok: true });
        }
        case "/v1/album/photo":
        case "/v1/post": {
          const album = path === "/v1/album/photo";
          const kind = album ? "album" : body.kind === "story" ? "story" : "today";
          if (album && !/^[a-f0-9-]{36}$/i.test(body.shotID || "")) return bad("shotID");
          // 人物の検出結果は公開範囲に影響しない。アルバムには写真ごとに選んだ範囲を保存する。
          if (album && !["all", "friends","extended"].includes(body.scope)) return bad("scope");
          const img = String(body.img || "");
          if (img.length < 100 || img.length > 1500000) return bad("img");
          const day = dayOf(now);
          if (kind === "today") {
            const ex = await env.DB.prepare(`SELECT id FROM posts WHERE uid = ?1 AND kind = 'today' AND day = ?2 AND deleted = 0`).bind(uid, day).first();
            if (ex) return bad("already", 409);   // 今日の1枚は上げたら変えられない
          }
          let pa = null, pb = null;
          if (kind !== "today" && body.poll && body.poll.a && body.poll.b) {
            pa = Array.from(String(body.poll.a).trim()).slice(0, 18).join("");
            pb = Array.from(String(body.poll.b).trim()).slice(0, 18).join("");
            if (!pa || !pb || pa === pb) return bad("poll");
            if (ngBad(pa) || ngBad(pb)) return bad("ng");
          }
          // 同じ撮影を通信エラー後に再送しても二重投稿しない。削除した写真も復元しない。
          const id = album ? (await sha(uid + ":" + body.shotID.toLowerCase())).slice(0, 32) : rid();
          if (album && body.day !== day) {
            const old = await env.DB.prepare("SELECT day FROM posts WHERE id = ?1 AND uid = ?2").bind(id, uid).first();
            return old ? json({ ok: true, id, day: old.day }) : bad("day_changed", 409);
          }
          await env.DB.prepare(`INSERT INTO posts (id, uid, kind, day, created, scope, person, img, poll_a, poll_b) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10) ON CONFLICT(id) DO NOTHING`)
            .bind(id, uid, kind, day, now, album ? body.scope : body.scope === "friends" ? "friends" : "all", body.person ? 1 : 0, img, pa, pb).run();
          return json({ ok: true, id, day });
        }
        case "/v1/post/delete": {
          await env.DB.prepare(`UPDATE posts SET deleted = 1 WHERE id = ?1 AND uid = ?2`).bind(String(body.post), uid).run();
          return json({ ok: true });
        }
        case "/v1/like": {
          const p = await env.DB.prepare(`SELECT uid FROM posts WHERE id = ?1 AND deleted = 0`).bind(String(body.post)).first();
          if (!p || p.uid === uid) return bad("post");
          if (body.on === false) {
            await env.DB.prepare(`DELETE FROM likes WHERE post = ?1 AND uid = ?2`).bind(body.post, uid).run();
          } else {
            const r = await env.DB.prepare(`INSERT OR IGNORE INTO likes (post, uid, owner, t) VALUES (?1, ?2, ?3, ?4)`).bind(body.post, uid, p.uid, now).run();
            if (r.meta?.changes) await notice(env, p.uid, "like", uid, body.post);
          }
          return json({ ok: true });
        }
        case "/v1/react": {
          const p = await env.DB.prepare(`SELECT uid FROM posts WHERE id = ?1 AND deleted = 0`).bind(String(body.post)).first();
          if (!p || p.uid === uid) return bad("post");
          if (!body.emoji) { await env.DB.prepare(`DELETE FROM reactions WHERE post = ?1 AND uid = ?2`).bind(body.post, uid).run(); return json({ ok: true }); }
          if (!EMOJIS.includes(body.emoji)) return bad("emoji");
          await env.DB.prepare(`INSERT INTO reactions (post, uid, owner, emoji, t) VALUES (?1, ?2, ?3, ?4, ?5) ON CONFLICT (post, uid) DO UPDATE SET emoji = ?4, t = ?5`).bind(body.post, uid, p.uid, body.emoji, now).run();
          await notice(env, p.uid, "react", uid, body.post, body.emoji);
          return json({ ok: true });
        }
        case "/v1/comment": {
          const p = await env.DB.prepare(`SELECT uid FROM posts WHERE id = ?1 AND deleted = 0`).bind(String(body.post)).first();
          if (!p || p.uid === uid) return bad("post");
          const rel = await relation(env, uid);
          if (!rel.friends.has(p.uid)) return bad("friends only", 403);   // コメントは友達だけ。上げた本人にだけ届く
          const text = String(body.text || "").trim().slice(0, 140);
          if (!text) return bad("text");
          if (ngBad(text)) return bad("ng");
          await env.DB.prepare(`INSERT INTO comments (id, post, uid, owner, text, t) VALUES (?1, ?2, ?3, ?4, ?5, ?6)`).bind(rid(), body.post, uid, p.uid, text, now).run();
          await notice(env, p.uid, "comment", uid, body.post, text);
          return json({ ok: true });
        }
        case "/v1/vote": {
          const choice = body.choice === 1 ? 1 : 0;
          const p = await env.DB.prepare(`SELECT uid FROM posts WHERE id = ?1 AND poll_a IS NOT NULL`).bind(String(body.post)).first();
          if (!p || p.uid === uid) return bad("post");
          await env.DB.prepare(`INSERT OR IGNORE INTO votes (post, uid, choice) VALUES (?1, ?2, ?3)`).bind(body.post, uid, choice).run();
          const { results } = await env.DB.prepare(`SELECT choice, count(*) AS n FROM votes WHERE post = ?1 GROUP BY choice`).bind(body.post).all();
          const v = [0, 0]; for (const r of results) v[r.choice] = r.n;
          const s = Math.max(1, v[0] + v[1]);
          return json({ ok: true, pct: [Math.round((100 * v[0]) / s), Math.round((100 * v[1]) / s)] });
        }
        case "/v1/friend": {
          const other = body.other;
          if (!okUid(other) || other === uid) return bad("other");
          const rel = await relation(env, uid);
          if (rel.blocked.has(other)) return bad("blocked", 403);
          if (body.action === "remove") {
            await env.DB.prepare(`DELETE FROM friends WHERE (a = ?1 AND b = ?2) OR (a = ?2 AND b = ?1)`).bind(uid, other).run();
            return json({ ok: true });
          }
          const op = await env.DB.prepare(`SELECT birthyear FROM profiles WHERE uid = ?1`).bind(other).first();
          if (!op) return bad("other", 404);
          if (isMinor(prof.birthyear, now) !== isMinor(op.birthyear, now)) return bad("age", 403);   // 18歳未満は大人と友達になれない
          if (rel.got.has(other)) {   // 相手から申請が来ているなら成立
            await env.DB.prepare(`UPDATE friends SET status = 'ok', t = ?3 WHERE a = ?2 AND b = ?1`).bind(uid, other, now).run();
            await notice(env, other, "friend_ok", uid);
            return json({ ok: true, status: "ok" });
          }
          if (body.action === "accept") return bad("no request");
          if (!rel.friends.has(other) && !rel.sent.has(other)) {
            await env.DB.prepare(`INSERT OR IGNORE INTO friends (a, b, status, t) VALUES (?1, ?2, 'pending', ?3)`).bind(uid, other, now).run();
            await notice(env, other, "friend_req", uid);
          }
          return json({ ok: true, status: rel.friends.has(other) ? "ok" : "pending" });
        }
        case "/v1/mute": {
          if (!okUid(body.other)) return bad("other");
          if (body.on === false) await env.DB.prepare(`DELETE FROM mutes WHERE uid = ?1 AND other = ?2`).bind(uid, body.other).run();
          else await env.DB.prepare(`INSERT OR IGNORE INTO mutes (uid, other) VALUES (?1, ?2)`).bind(uid, body.other).run();
          return json({ ok: true });
        }
        case "/v1/block": {
          if (!okUid(body.other)) return bad("other");
          if (body.on === false) { await env.DB.prepare(`DELETE FROM blocks WHERE uid = ?1 AND other = ?2`).bind(uid, body.other).run(); return json({ ok: true }); }
          await env.DB.batch([
            env.DB.prepare("DELETE FROM follows WHERE (src=?1 AND dst=?2) OR (src=?2 AND dst=?1)").bind(uid,body.other),
            env.DB.prepare(`INSERT OR IGNORE INTO blocks (uid, other) VALUES (?1, ?2)`).bind(uid, body.other),
            env.DB.prepare(`DELETE FROM friends WHERE (a = ?1 AND b = ?2) OR (a = ?2 AND b = ?1)`).bind(uid, body.other),
          ]);
          return json({ ok: true });
        }
        case "/v1/report": {
          // 通報：相手には伝わらない。消える前の写真（投稿ID・画像はそのまま残す）・名前・すれ違った日時を保存して、ブロックもする
          if (!okUid(body.other)) return bad("other");
          const post = body.post ? String(body.post) : null;
          const [op, ps, en] = await env.DB.batch([
            env.DB.prepare(`SELECT name, handle FROM profiles WHERE uid = ?1`).bind(body.other),
            env.DB.prepare(`SELECT id, kind, created, scope, person, poll_a, poll_b FROM posts WHERE id = ?1`).bind(post),
            env.DB.prepare(`SELECT day, method, first, last FROM enc WHERE a = ?1 AND b = ?2 ORDER BY first DESC LIMIT 30`).bind(uid, body.other),
          ]);
          const evidence = JSON.stringify({ reason: String(body.reason || "").slice(0, 200), profile: op.results[0] || null, post: ps.results[0] || null, encounters: en.results });
          await env.DB.batch([
            env.DB.prepare(`INSERT INTO reports (id, uid, other, post, evidence, t) VALUES (?1, ?2, ?3, ?4, ?5, ?6)`).bind(rid(), uid, body.other, post, evidence, now),
            env.DB.prepare("DELETE FROM follows WHERE (src=?1 AND dst=?2) OR (src=?2 AND dst=?1)").bind(uid,body.other),
            env.DB.prepare(`INSERT OR IGNORE INTO blocks (uid, other) VALUES (?1, ?2)`).bind(uid, body.other),
          ]);
          if (post) {
            const n = await env.DB.prepare(`SELECT count(DISTINCT uid) AS n FROM reports WHERE post = ?1`).bind(post).first();
            if ((n?.n || 0) >= HIDE_AFTER_REPORTS) await env.DB.prepare(`UPDATE posts SET hidden = 1 WHERE id = ?1`).bind(post).run();
          }
          return json({ ok: true });
        }
      }
      return bad("not found", 404);
    } catch (e) {
      return json({ error: String(e && e.stack || e) }, 500);
    }
  },

  async scheduled(_ev, env) {
    const now = Math.floor(Date.now() / 1000);
    await env.DB.batch([
      env.DB.prepare("DELETE FROM area_pulses WHERE slot < ?1").bind(Math.floor(now/1800)-6),
      env.DB.prepare(`DELETE FROM cells WHERE t < ?1`).bind(now - DAY),
      env.DB.prepare(`DELETE FROM tokens WHERE at < ?1`).bind(now - 2 * DAY),
      env.DB.prepare(`DELETE FROM notices WHERE t < ?1`).bind(now - 30 * DAY),
    ]);
  },
};
