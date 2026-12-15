export const visibleGathering =
    "NOT EXISTS(SELECT 1 FROM blocks WHERE (uid=?1 AND other=g.owner) OR (other=?1 AND uid=g.owner)) AND NOT EXISTS(SELECT 1 FROM event_flags WHERE event=g.id AND uid=?1) AND (SELECT count(*) FROM event_flags WHERE event=g.id)<3";

const tiers = { mini: 30, light: 100, standard: 500, premium: 2000 };
const bundle = "com.koshin.walkshake";
const ready = (e) =>
  !!(e.APPLE_IAP_KEY && e.APPLE_IAP_KID && e.APPLE_IAP_ISSUER);
const b64 = (s) =>
  btoa(s).replaceAll("+", "-").replaceAll("/", "_").replace(/=+$/, "");
const packed = (o) => b64(JSON.stringify(o));
const bytes = (s) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));

// Use only the transaction retrieved from Apple over HTTPS, never a client-supplied payload.
async function purchase(env, uid, tx, now) {
  if (!ready(env) || !/^\d{1,24}$/.test(tx)) return;
  const sandbox = env.APPLE_IAP_SANDBOX === "1";
  const host = sandbox
    ? "api.storekit-sandbox.apple.com"
    : "api.storekit.apple.com";
  const unsigned =
    packed({ alg: "ES256", kid: env.APPLE_IAP_KID, typ: "JWT" }) +
    "." +
    packed({
      iss: env.APPLE_IAP_ISSUER,
      iat: now,
      exp: now + 300,
      aud: "appstoreconnect-v1",
      bid: bundle,
    });
  const key = await crypto.subtle.importKey(
    "pkcs8",
    bytes(env.APPLE_IAP_KEY.replace(/-----[^-]+-----|\s/g, "")),
    { name: "ECDSA", namedCurve: "P-256" },
    false,
    ["sign"],
  );
  const sig = await crypto.subtle.sign(
    { name: "ECDSA", hash: "SHA-256" },
    key,
    new TextEncoder().encode(unsigned),
  );
  const res = await fetch("https://" + host + "/inApps/v1/transactions/" + tx, {
    headers: {
      Authorization:
        "Bearer " +
        unsigned +
        "." +
        b64(String.fromCharCode(...new Uint8Array(sig))),
    },
    redirect: "error",
  });
  if (!res.ok) return;
  const part = (await res.json()).signedTransactionInfo.split(".")[1];
  const p = JSON.parse(
    new TextDecoder().decode(
      bytes(part.replaceAll("-", "+").replaceAll("_", "/")),
    ),
  );
  if (
    p.transactionId !== tx ||
    p.bundleId !== bundle ||
    p.environment !== (sandbox ? "Sandbox" : "Production") ||
    p.appAccountToken?.toLowerCase() !== uid ||
    p.revocationDate ||
    p.type !== "Consumable" ||
    p.quantity !== 1
  )
    return;
  return Object.keys(tiers).find((k) => p.productId === bundle + ".event." + k);
}

export async function community(
  env,
  prof,
  b,
  now,
  { json, bad, notice, sha, ngBad, rid, relation, dayOf, isMinor },
) {
  const u = prof.uid,
    q = (sql, ...args) => env.DB.prepare(sql).bind(...args);
  const all = async (...a) => (await q(...a).all()).results;
  const one = (...a) => q(...a).first(),
    run = (...a) => q(...a).run();
  const ok = () => json({ ok: true }),
    fail = (m = "invalid") => bad(m, 400);
  const slot = Math.floor(now / 1800);
  const text = (x, n) =>
    typeof x === "string" && x.length <= n && !ngBad(x) ? x.trim() : "";
  const id = String(b.event || "");
  const visible = visibleGathering;
  // Keep only the latest update per event and attendee. Never copy the message into the inbox.
  const eventNotice = (kind) => q(
    `INSERT INTO notices (id,uid,kind,other,post,t)
     SELECT lower(hex(randomblob(16))),uid,?2,?3,?1,?4 FROM attendance WHERE event=?1 AND uid!=?3`,
    id,kind,u,now
  );
  const clearNews = () => q("DELETE FROM notices WHERE post=?1 AND kind='event_news'", id);
  const voter = async (k) => sha("pulse/" + k + "/" + u + "/" + prof.key);
  switch (b.op) {
    case "heat":
      await run(
        "INSERT INTO social_prefs(uid,heat) VALUES(?1,?2) ON CONFLICT(uid) DO UPDATE SET heat=excluded.heat",
        u,
        +!!b.on,
      );
      if (!b.on) {
        const hashes = await Promise.all(
          Array.from({ length: 12 }, (_, i) => voter(slot - i)),
        );
        await run(
          "DELETE FROM area_pulses WHERE voter IN (SELECT value FROM json_each(?1))",
          JSON.stringify(hashes),
        );
      }
      return ok();
    case "pulse": {
      if (
        !Number.isInteger(b.x) ||
        !Number.isInteger(b.y) ||
        Math.abs(b.x) >= 14400 ||
        Math.abs(b.y) >= 8500
      )
        return fail();
      await run(
        "INSERT OR IGNORE INTO area_pulses SELECT ?1,?2,?3,?4 WHERE EXISTS(SELECT 1 FROM social_prefs WHERE uid=?5 AND heat=1)",
        slot,
        await voter(slot),
        b.x,
        b.y,
        u,
      );
      return ok();
    }
    case "fandom":
      await run(
        "INSERT INTO social_prefs(uid,fandom) VALUES(?1,?2) ON CONFLICT(uid) DO UPDATE SET fandom=excluded.fandom",
        u,
        +!!b.on,
      );
      return ok();
    case "follow": {
      const v = String(b.other || "");
      if (v === u) return fail();
      if (!b.on) {
        await run("DELETE FROM follows WHERE src=?1 AND dst=?2", u, v);
        return ok();
      }
      const rel = await relation(env, u);
      const target = await one(
        "SELECT birthyear FROM profiles WHERE uid=?1",
        v,
      );
      if (
        !target ||
        isMinor(prof.birthyear, now) !== isMinor(target.birthyear, now)
      )
        return fail("age");
      if (await one("SELECT 1 FROM follows WHERE src=?1 AND dst=?2", u, v))
        return ok();
      if (
        rel.blocked.has(v) ||
        !(await one("SELECT 1 FROM profiles WHERE uid=?1", v))
      )
        return fail();
      if (
        !rel.friends.has(v) &&
        !(await one(
          "SELECT 1 FROM enc WHERE a=?1 AND b=?2 UNION ALL SELECT 1 FROM official_accounts WHERE uid=?2 UNION ALL SELECT 1 FROM follows WHERE src=?2 AND dst=?1",
          u,
          v,
        ))
      )
        return fail("meet_first");
      const [insert] = await env.DB.batch([
        q("INSERT OR IGNORE INTO follows VALUES(?1,?2,?3)", u, v, now),
        q(
          "UPDATE friends SET status='ok',t=?3 WHERE status!='ok' AND ((a=?1 AND b=?2) OR (b=?1 AND a=?2)) AND EXISTS(SELECT 1 FROM follows WHERE src=?2 AND dst=?1)",
          u,
          v,
          now,
        ),
        q(
          "INSERT OR IGNORE INTO friends SELECT ?1,?2,'ok',?3 WHERE EXISTS(SELECT 1 FROM follows WHERE src=?2 AND dst=?1) AND NOT EXISTS(SELECT 1 FROM friends WHERE a=?2 AND b=?1)",
          u,
          v,
          now,
        ),
      ]);
      if (insert.meta?.changes) await notice(env, v, "follow", u);
      return ok();
    }
    case "network": {
      const prefs = await one(
        "SELECT heat,fandom FROM social_prefs WHERE uid=?1",
        u,
      );
      const users = await all(
        `SELECT p.uid,p.name,p.iconv, o.uid IS NOT NULL AS official,f.src IS NOT NULL AS following,r.src IS NOT NULL AS follower,
   (SELECT count(*) FROM follows WHERE dst=p.uid) AS fans
   FROM profiles p LEFT JOIN follows f ON f.src=?1 AND f.dst=p.uid LEFT JOIN follows r ON r.dst=?1 AND r.src=p.uid
   LEFT JOIN official_accounts o ON o.uid=p.uid WHERE p.uid!=?1 AND (f.src IS NOT NULL OR r.src IS NOT NULL OR o.uid IS NOT NULL)
   AND NOT EXISTS(SELECT 1 FROM blocks WHERE (uid=?1 AND other=p.uid) OR (other=?1 AND uid=p.uid)) ORDER BY max(coalesce(f.since,0),coalesce(r.since,0)) DESC`,
        u,
      );
      const shared = prefs?.fandom
        ? await all(
            `SELECT DISTINCT e.b AS uid,p.name FROM enc e JOIN social_prefs s ON s.uid=e.b AND s.fandom=1 JOIN follows x ON x.src=e.b JOIN follows y ON y.dst=x.dst AND y.src=?1 JOIN official_accounts a ON a.uid=x.dst JOIN profiles p ON p.uid=a.uid WHERE e.a=?1 AND e.day=?2 AND NOT EXISTS(SELECT 1 FROM blocks WHERE (uid=?1 AND other IN(e.b,p.uid)) OR (other=?1 AND uid IN(e.b,p.uid)))`,
            u,
            dayOf(now),
          )
        : [];
      const stats = await one(
        `SELECT
       (SELECT count(DISTINCT b) FROM enc WHERE a=?1 AND day>=?2) AS week,
       (SELECT count(DISTINCT b) FROM enc WHERE a=?1 AND day>=?3 AND day<?2) AS previous,
       (SELECT count(*) FROM (SELECT b FROM enc WHERE a=?1 GROUP BY b HAVING max(day)>=?2 AND min(day)<max(day))) AS reunions,
       (SELECT count(*) FROM (SELECT p.pref FROM enc e JOIN profiles p ON p.uid=e.b WHERE e.a=?1 AND p.pref!='' GROUP BY p.pref HAVING min(e.day)>=?2)) AS newPrefs,
       (SELECT count(*) FROM likes WHERE owner=?1) AS hearts,
       (SELECT count(*) FROM follows WHERE dst=?1 AND since>=?4) AS newFans`,
        u,
        dayOf(now - 6 * 86400),
        dayOf(now - 13 * 86400),
        Math.floor((now + 32400) / 86400) * 86400 - 32400,
      );
      return json({
        stats,
        users,
        shared,
        heat: !!prefs?.heat,
        fandom: !!prefs?.fandom,
      });
    }
    case "city": {
      // One vote per account per fixed window. Only completed, delayed buckets; never return raw totals.
      const k = Math.floor((now - 900) / 1800) - 1;
      const zones = await all(
        `WITH safe AS (SELECT slot,x,y,count(*) n FROM area_pulses WHERE slot BETWEEN ?1-3 AND ?1 GROUP BY slot,x,y HAVING count(*)>=10)
   SELECT a.x,a.y,?1-a.slot AS age,CASE WHEN a.n>=100 THEN 5 WHEN a.n>=60 THEN 4 WHEN a.n>=35 THEN 3 WHEN a.n>=20 THEN 2 ELSE 1 END AS level,
   CASE WHEN a.n>=2*b.n THEN 1 ELSE 0 END AS rising FROM safe a LEFT JOIN safe b ON b.slot=a.slot-1 AND a.x=b.x AND a.y=b.y WHERE a.slot>=?1-2 ORDER BY age,level DESC,a.x,a.y LIMIT 600`,
        k,
      );
      const events = await all(
        `SELECT g.id,g.title,g.cover,g.venue,g.detail,g.lat,g.lon,g.start,g.end,g.capacity,g.badge,g.announcement,g.question,g.choiceA,g.choiceB,
   g.owner=?1 AS mine, CASE WHEN g.owner=?1 THEN g.secret END AS code, m.uid IS NOT NULL AS joined,m.vote, o.uid IS NOT NULL AS official,
   (SELECT count(*) FROM attendance WHERE event=g.id) AS participants,
   (SELECT count(*) FROM attendance WHERE event=g.id AND vote=0) AS votesA,
   (SELECT count(*) FROM attendance WHERE event=g.id AND vote=1) AS votesB,
   (SELECT count(*) FROM event_photos WHERE event=g.id) AS photos
   FROM gatherings g LEFT JOIN attendance m ON m.event=g.id AND m.uid=?1 LEFT JOIN official_accounts o ON o.uid=g.owner
   WHERE g.cancelled=0 AND (g.owner=?1 OR m.uid IS NOT NULL OR (g.lat IS NOT NULL AND g.end>?2)) AND ${visible}
   ORDER BY mine DESC,joined DESC,g.start LIMIT 300`,
        u,
        now,
      );
      return json({
        zones,
        events,
        asOf: (k + 1) * 1800,
        paid: ready(env),
        trial: !(await one(
          "SELECT 1 FROM gatherings WHERE ticket=?1",
          "trial:" + u,
        )),
      });
    }
    case "host": {
      const title = text(b.title, 60),
        venue = text(b.venue, 90),
        detail = text(b.detail, 500),
        start = b.start,
        end = b.end;
      if (
        !title ||
        !venue ||
        (!detail && b.detail) ||
        !Number.isInteger(start) ||
        !Number.isInteger(end) ||
        start < now - 3600 ||
        end <= Math.max(start, now) ||
        end - start > 7 * 86400 ||
        start > now + 366 * 86400
      )
        return fail("event_input");
      if (
        b.listed &&
        (!Number.isFinite(b.lat) ||
          !Number.isFinite(b.lon) ||
          Math.abs(b.lat) > 85 ||
          Math.abs(b.lon) > 180)
      )
        return fail("location");
      const tx = String(b.transaction || ""),
        ticket = tx ? "iap:" + tx : "trial:" + u;
      const prev = await one(
        "SELECT id,owner FROM gatherings WHERE ticket=?1",
        ticket,
      );
      if (prev)
        return tx && prev.owner === u
          ? json({ id: prev.id })
          : fail("trial_used");
      const tier = tx ? await purchase(env, u, tx, now) : "mini";
      if (!tier) return fail("purchase");
      const eid = rid();
      const opts = [b.question, b.a, b.b].map((x) => text(x, 36));
      if (opts.some(Boolean) && (!opts.every(Boolean) || opts[1] === opts[2]))
        return fail("poll");
      await env.DB.batch([
        q(
          "INSERT INTO gatherings(id,owner,title,venue,detail,lat,lon,start,end,capacity,secret,ticket,badge,question,choiceA,choiceB,cover) VALUES(?1,?2,?3,?4,?5,?6,?7,?8,?9,?10,?11,?12,?13,?14,?15,?16,?17)",
          eid,
          u,
          title,
          venue,
          detail,
          b.listed ? b.lat : null,
          b.listed ? b.lon : null,
          start,
          end,
          tiers[tier],
          rid().slice(0, 16),
          ticket,
          ["star", "music.note", "leaf", "camera", "heart"].includes(b.badge)
            ? b.badge
            : "star",
          ...opts,
          ["HomeMorning", "HomeDay", "HomeEvening", "HomeNight"].includes(
            b.cover,
          )
            ? b.cover
            : "HomeEvening",
        ),
        q(
          "INSERT INTO attendance(event,uid,joined) VALUES(?1,?2,?3)",
          eid,
          u,
          now,
        ),
      ]);
      return json({ id: eid });
    }
  }
  const e = await one(
    `SELECT g.*,m.uid AS member FROM gatherings g LEFT JOIN attendance m ON m.event=g.id AND m.uid=?1
  WHERE g.cancelled=0 AND (g.id=?2 OR (g.secret=?3 AND ?2='')) AND (g.lat IS NOT NULL OR m.uid IS NOT NULL OR g.secret=?3) AND ${visible}`,
    u,
    id,
    String(b.code || ""),
  );
  if (!e) return fail("unavailable");
  if (b.op === "flag" && e.owner !== u) {
    await run(
      "INSERT OR IGNORE INTO event_flags VALUES(?1,?2,?3)",
      e.id,
      u,
      "reported",
    );
    return ok();
  }
  if (b.op === "join" && now < e.end) {
    await run(
      "INSERT OR IGNORE INTO attendance(event,uid,joined) SELECT ?1,?2,?3 WHERE (SELECT count(*) FROM attendance WHERE event=?1)<?4",
      e.id,
      u,
      now,
      e.capacity,
    );
    return (await one(
      "SELECT 1 FROM attendance WHERE event=?1 AND uid=?2",
      e.id,
      u,
    ))
      ? json({ id: e.id })
      : fail("full");
  }
  if (!e.member) return fail("member");
  if (b.op === "recap" && now >= e.end) {
    const participants = await one(
      "SELECT count(*) AS n FROM attendance WHERE event=?1",
      e.id,
    );
    if (participants.n < 10) return json({ limited: true });
    const data = await one(
      `WITH members AS (SELECT uid,joined FROM attendance WHERE event=?1)
      SELECT (SELECT count(*) FROM (SELECT DISTINCT x.a,x.b FROM enc x JOIN members l ON l.uid=x.a JOIN members r ON r.uid=x.b WHERE x.a<x.b AND (x.first BETWEEN max(?2,l.joined,r.joined) AND ?3 OR x.last BETWEEN max(?2,l.joined,r.joined) AND ?3))) AS pairs,
      (SELECT count(*) FROM friends f JOIN members l ON l.uid=f.a JOIN members r ON r.uid=f.b WHERE f.status='ok' AND f.t BETWEEN max(?2,l.joined,r.joined) AND ?3) AS friends`,
      e.id,
      e.start,
      e.end - 1,
    );
    return json({ limited: false, ...data });
  }
  if (b.op === "leave" && u !== e.owner) {
    await env.DB.batch([
      q("DELETE FROM notices WHERE post=?1 AND uid=?2 AND kind='event_news'",id,u),
      q("DELETE FROM attendance WHERE event=?1 AND uid=?2", id, u),
      q("DELETE FROM event_photos WHERE event=?1 AND uid=?2", id, u),
    ]);
    return ok();
  }
  if (b.op === "cancel" && e.owner === u) {
    await env.DB.batch([
      q("UPDATE gatherings SET cancelled=1 WHERE id=?1", id),
      clearNews(), eventNotice("event_cancel"),
      q("DELETE FROM event_photos WHERE event=?1", id),
    ]);
    return ok();
  }
  if (b.op === "gallery") {
    const rows = await all(
      `SELECT p.id,p.img,p.uid=?1 AS mine FROM event_photos p WHERE event=?2 AND NOT EXISTS(SELECT 1 FROM blocks WHERE (uid=?1 AND other=p.uid) OR (other=?1 AND uid=p.uid)) AND NOT EXISTS(SELECT 1 FROM mutes WHERE uid=?1 AND other=p.uid) ORDER BY created DESC,id LIMIT 6 OFFSET ?3`,
      u,
      id,
      Math.max(0, Number(b.offset) || 0),
    );
    return json({ rows });
  }
  if (b.op === "remove") {
    await run(
      "DELETE FROM event_photos WHERE event=?1 AND id=?2 AND (uid=?3 OR ?3=?4)",
      id,
      String(b.photo),
      u,
      e.owner,
    );
    return ok();
  }
  if (now >= e.end) return fail("ended");
  if (b.op === "announce" && e.owner === u && text(b.message, 240)) {
    const message = text(b.message, 240);
    if (message !== e.announcement) {
      await env.DB.batch([
        q("UPDATE gatherings SET announcement=?1 WHERE id=?2",message,id),
        clearNews(), eventNotice("event_news"),
      ]);
    }
    return ok();
  }
  if (now < e.start) return fail("early");
  if (b.op === "vote" && e.question && [0, 1].includes(b.vote)) {
    await run(
      "UPDATE attendance SET vote=?1 WHERE event=?2 AND uid=?3",
      b.vote,
      id,
      u,
    );
    return ok();
  }
  if (
    b.op === "photo" &&
    typeof b.img === "string" &&
    b.img.length <= 500000 &&
    /^\/9j\/[\w+/]+=*$/.test(b.img)
  ) {
    const r = await run(
      "INSERT INTO event_photos SELECT ?1,?2,?3,?4,?5 WHERE (SELECT count(*) FROM event_photos WHERE event=?2 AND uid=?3)<20",
      rid(),
      id,
      u,
      now,
      b.img,
    );
    return r.meta.changes ? ok() : fail("limit");
  }
  return fail();
}
