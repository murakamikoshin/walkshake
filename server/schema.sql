-- すれ違いの照合用。位置そのものは持たない（マス目と時刻だけ、1日で消す）
CREATE TABLE IF NOT EXISTS users (uid TEXT PRIMARY KEY, name TEXT NOT NULL, created INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS tokens (token TEXT PRIMARY KEY, uid TEXT NOT NULL, at INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS cells (uid TEXT NOT NULL, cell TEXT NOT NULL, t INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS cells_cell_t ON cells (cell, t);
CREATE TABLE IF NOT EXISTS enc (a TEXT NOT NULL, b TEXT NOT NULL, day TEXT NOT NULL, method TEXT NOT NULL, first INTEGER NOT NULL, last INTEGER NOT NULL, PRIMARY KEY (a, b, day, method));
CREATE INDEX IF NOT EXISTS enc_a_day ON enc (a, day);

-- 完全版（12/12）：プロフィール・投稿・反応・友達・安全
CREATE TABLE IF NOT EXISTS profiles (uid TEXT PRIMARY KEY, key TEXT NOT NULL, handle TEXT UNIQUE, name TEXT NOT NULL, pref TEXT NOT NULL DEFAULT '', country TEXT NOT NULL DEFAULT 'JP', birthyear INTEGER NOT NULL DEFAULT 2000, searchable INTEGER NOT NULL DEFAULT 0, icon TEXT, iconv INTEGER NOT NULL DEFAULT 0, created INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS posts (id TEXT PRIMARY KEY, uid TEXT NOT NULL, kind TEXT NOT NULL, day TEXT NOT NULL, created INTEGER NOT NULL, scope TEXT NOT NULL, person INTEGER NOT NULL DEFAULT 0, img TEXT NOT NULL, poll_a TEXT, poll_b TEXT, deleted INTEGER NOT NULL DEFAULT 0, hidden INTEGER NOT NULL DEFAULT 0);
CREATE INDEX IF NOT EXISTS posts_uid_day ON posts (uid, day);
CREATE INDEX IF NOT EXISTS posts_uid_created ON posts (uid, created);
CREATE TABLE IF NOT EXISTS likes (post TEXT NOT NULL, uid TEXT NOT NULL, owner TEXT NOT NULL, t INTEGER NOT NULL, PRIMARY KEY (post, uid));
CREATE INDEX IF NOT EXISTS likes_owner ON likes (owner, uid);
CREATE TABLE IF NOT EXISTS reactions (post TEXT NOT NULL, uid TEXT NOT NULL, owner TEXT NOT NULL, emoji TEXT NOT NULL, t INTEGER NOT NULL, PRIMARY KEY (post, uid));
CREATE TABLE IF NOT EXISTS comments (id TEXT PRIMARY KEY, post TEXT NOT NULL, uid TEXT NOT NULL, owner TEXT NOT NULL, text TEXT NOT NULL, t INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS comments_post ON comments (post);
CREATE TABLE IF NOT EXISTS votes (post TEXT NOT NULL, uid TEXT NOT NULL, choice INTEGER NOT NULL, PRIMARY KEY (post, uid));
CREATE TABLE IF NOT EXISTS friends (a TEXT NOT NULL, b TEXT NOT NULL, status TEXT NOT NULL, t INTEGER NOT NULL, PRIMARY KEY (a, b));
CREATE TABLE IF NOT EXISTS mutes (uid TEXT NOT NULL, other TEXT NOT NULL, PRIMARY KEY (uid, other));
CREATE TABLE IF NOT EXISTS blocks (uid TEXT NOT NULL, other TEXT NOT NULL, PRIMARY KEY (uid, other));
CREATE TABLE IF NOT EXISTS reports (id TEXT PRIMARY KEY, uid TEXT NOT NULL, other TEXT NOT NULL, post TEXT, evidence TEXT NOT NULL, t INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS notices (id TEXT PRIMARY KEY, uid TEXT NOT NULL, kind TEXT NOT NULL, other TEXT, post TEXT, text TEXT, t INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS notices_uid_t ON notices (uid, t);

-- メールアドレスで登録（12/12）：確認コードで本人確認。機種変更・入れ直しでも同じアカウントに戻れる
CREATE TABLE IF NOT EXISTS emails (email TEXT PRIMARY KEY, uid TEXT NOT NULL UNIQUE, t INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS email_codes (email TEXT PRIMARY KEY, hash TEXT NOT NULL, exp INTEGER NOT NULL, tries INTEGER NOT NULL DEFAULT 0, sent INTEGER NOT NULL, count INTEGER NOT NULL DEFAULT 1, day TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS identities (provider TEXT NOT NULL, sub TEXT NOT NULL, uid TEXT NOT NULL, email TEXT, t INTEGER NOT NULL, PRIMARY KEY (provider, sub));
CREATE INDEX IF NOT EXISTS identities_uid ON identities (uid);
-- IDの変更：30日に1回まで。古いIDは14日間ほかの人が取れない（なりすまし対策）
CREATE TABLE IF NOT EXISTS handle_changes (uid TEXT NOT NULL, old TEXT NOT NULL, t INTEGER NOT NULL);
CREATE INDEX IF NOT EXISTS handle_changes_old ON handle_changes (old, t);
CREATE INDEX IF NOT EXISTS handle_changes_uid ON handle_changes (uid, t);

-- 予約したIDを、問い合わせのあった人にだけ使わせる（運営が GitHub の「ID を解放」から足す）
CREATE TABLE IF NOT EXISTS handle_grants (handle TEXT PRIMARY KEY, uid TEXT NOT NULL, note TEXT, t INTEGER NOT NULL);

-- Community: all sharing opt-in, no backfill.
CREATE TABLE IF NOT EXISTS social_prefs(uid TEXT PRIMARY KEY, heat INTEGER DEFAULT 0, fandom INTEGER DEFAULT 0);
CREATE TABLE IF NOT EXISTS follows(src TEXT, dst TEXT, since INTEGER NOT NULL, PRIMARY KEY(src,dst));
CREATE INDEX IF NOT EXISTS follows_reverse ON follows(dst,src);
CREATE TABLE IF NOT EXISTS official_accounts(uid TEXT PRIMARY KEY);
CREATE TABLE IF NOT EXISTS area_pulses(slot INTEGER, voter TEXT, x INTEGER, y INTEGER, PRIMARY KEY(slot,voter));
CREATE TABLE IF NOT EXISTS gatherings(
 id TEXT PRIMARY KEY, owner TEXT NOT NULL, title TEXT NOT NULL, venue TEXT NOT NULL,
 detail TEXT NOT NULL, lat REAL, lon REAL, start INTEGER, end INTEGER, capacity INTEGER,
 secret TEXT UNIQUE NOT NULL, ticket TEXT UNIQUE NOT NULL, cancelled INTEGER DEFAULT 0,
 cover TEXT DEFAULT 'HomeEvening', announcement TEXT DEFAULT '', badge TEXT, question TEXT DEFAULT '', choiceA TEXT DEFAULT '', choiceB TEXT DEFAULT ''
);
CREATE INDEX IF NOT EXISTS gathering_end ON gatherings(end);
CREATE TABLE IF NOT EXISTS attendance(event TEXT, uid TEXT, joined INTEGER, vote INTEGER, PRIMARY KEY(event,uid));
CREATE INDEX IF NOT EXISTS my_events ON attendance(uid,event);
CREATE TABLE IF NOT EXISTS event_photos(id TEXT PRIMARY KEY,event TEXT,uid TEXT,created INTEGER,img TEXT);
CREATE INDEX IF NOT EXISTS gallery ON event_photos(event,created);
CREATE TABLE IF NOT EXISTS event_flags(event TEXT,uid TEXT,reason TEXT,PRIMARY KEY(event,uid));
