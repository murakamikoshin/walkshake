// Walkshake のサーバー（Cloudflare Worker + D1）
// すれ違いの判定は3つ：
//   area   … 同じ時間（前後5分）に同じマス目かとなり（約150m四方）にいた
//   ble    … Bluetoothで相手の合言葉を読めた
//   nearby … 「近くの人と」で見つけた
// 判定したら、両方の側に記録する（どちらかが拾えれば、お互いにすれ違ったことになる）

const WINDOW = 300;              // マス目の照合は前後5分
const TOKEN_TTL = 2 * 3600;      // 合言葉は2時間まで有効
const BASE32 = "0123456789bcdefghjkmnpqrstuvwxyz";

const json = (o, s = 200) => new Response(JSON.stringify(o), { status: s, headers: { "content-type": "application/json" } });
const bad = (m) => json({ error: m }, 400);
const okUid = (u) => typeof u === "string" && /^[0-9a-f-]{36}$/.test(u);

// 日本時間の朝4時で日付を区切る（アプリと同じ）
function dayOf(t) {
  const d = new Date((t + 9 * 3600 - 4 * 3600) * 1000);
  return d.toISOString().slice(0, 10);
}

// geohash を中心の緯度経度とマスの大きさに戻して、となり8マスを作る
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

async function record(env, a, b, method, t) {
  if (a === b) return;
  const day = dayOf(t);
  const up = `INSERT INTO enc (a, b, day, method, first, last) VALUES (?1, ?2, ?3, ?4, ?5, ?5)
              ON CONFLICT (a, b, day, method) DO UPDATE SET last = max(last, ?5), first = min(first, ?5)`;
  await env.DB.batch([env.DB.prepare(up).bind(a, b, day, method, t), env.DB.prepare(up).bind(b, a, day, method, t)]);
}

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    const now = Math.floor(Date.now() / 1000);
    try {
      if (req.method === "GET" && url.pathname === "/") return new Response("walkshake ok");

      if (req.method === "GET" && url.pathname === "/v1/encounters") {
        const uid = url.searchParams.get("uid"), day = url.searchParams.get("day") || dayOf(now);
        if (!okUid(uid)) return bad("uid");
        const { results } = await env.DB.prepare(
          `SELECT e.b AS other, COALESCE(u.name, 'だれか') AS name, group_concat(e.method) AS methods, min(e.first) AS first, max(e.last) AS last,
                  (SELECT count(DISTINCT day) FROM enc x WHERE x.a = e.a AND x.b = e.b AND x.day <= ?2) AS times
           FROM enc e LEFT JOIN users u ON u.uid = e.b
           WHERE e.a = ?1 AND e.day = ?2 GROUP BY e.b ORDER BY last DESC`).bind(uid, day).all();
        return json(results.map((r) => ({ ...r, methods: [...new Set(String(r.methods).split(","))] })));
      }

      if (req.method !== "POST") return bad("method");
      const body = await req.json().catch(() => ({}));
      const uid = body.uid;
      if (!okUid(uid)) return bad("uid");
      const t = Math.min(now, Math.floor(Number(body.t) || now));

      switch (url.pathname) {
        case "/v1/register": {
          const name = String(body.name || "").trim().slice(0, 20) || "だれか";
          await env.DB.prepare(`INSERT INTO users (uid, name, created) VALUES (?1, ?2, ?3) ON CONFLICT (uid) DO UPDATE SET name = ?2`).bind(uid, name, now).run();
          return json({ ok: true });
        }
        case "/v1/token": {
          const token = String(body.token || "");
          if (!/^[0-9a-f]{16}$/.test(token)) return bad("token");
          await env.DB.prepare(`INSERT OR REPLACE INTO tokens (token, uid, at) VALUES (?1, ?2, ?3)`).bind(token, uid, now).run();
          return json({ ok: true });
        }
        case "/v1/seen": {
          const token = String(body.token || "");
          const row = await env.DB.prepare(`SELECT uid FROM tokens WHERE token = ?1 AND at > ?2`).bind(token, now - TOKEN_TTL).first();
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
          const q = `SELECT DISTINCT uid FROM cells WHERE cell IN (${near.map((_, i) => `?${i + 4}`).join(",")}) AND t BETWEEN ?1 AND ?2 AND uid != ?3`;
          const { results } = await env.DB.prepare(q).bind(t - WINDOW, t + WINDOW, uid, ...near).all();
          for (const r of results) await record(env, uid, r.uid, "area", t);
          return json({ ok: true, matched: results.length });
        }
      }
      return json({ error: "not found" }, 404);
    } catch (e) {
      return json({ error: String(e) }, 500);
    }
  },

  async scheduled(_ev, env) {
    const now = Math.floor(Date.now() / 1000);
    await env.DB.batch([
      env.DB.prepare(`DELETE FROM cells WHERE t < ?1`).bind(now - 86400),
      env.DB.prepare(`DELETE FROM tokens WHERE at < ?1`).bind(now - 2 * 86400),
    ]);
  },
};
