// Neon Strike サーバー（Cloudflare Workers + Durable Objects・無料プランで動く）
//  /hub          … プレイヤー登録・フレンド・オンライン表示・招待・パーティ・クイックマッチ（1つだけのHub）
//  /room/<id>    … 試合の部屋。メンバーどうしのメッセージを中継する（1部屋ごとに1つ）
import { DurableObject } from "cloudflare:workers";

const MAX_HUMANS = 10;
// 部屋のIDの1文字目 = モード（a: 2v2 / b: 5v5 / c: ランク2v2 / d: ランク5v5）
const MODE_CODES = { "2v2": "a", "5v5": "b", rank2: "c", rank5: "d" };
function capacityOf(roomId) {
  const c = String(roomId || "")[0];
  return c === "a" || c === "c" ? 4 : MAX_HUMANS;
}
const CODE_CHARS = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
const MAX_MSG = 8192;
const PARTY_MAX = 5;
const INVITE_TTL = 10 * 60_000;     // パーティ招待は10分で消える
const OFFLINE_GRACE = 90_000;       // 切れてから90秒もどらなければパーティから外す
function teamCapOf(roomId) {
  return capacityOf(roomId) / 2;
}

function cleanName(s) {
  s = String(s || "").replace(/[\u0000-\u001f<>\[\]{}"\\]/g, "").trim();
  if (s.length === 0) s = "プレイヤー";
  return s.slice(0, 12);
}

function randomString(chars, n) {
  const a = new Uint8Array(n);
  crypto.getRandomValues(a);
  let s = "";
  for (const v of a) s += chars[v % chars.length];
  return s;
}

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    if (url.pathname === "/hub") {
      return env.HUB.get(env.HUB.idFromName("hub")).fetch(req);
    }
    const m = url.pathname.match(/^\/room\/([A-Za-z0-9]{6,16})$/);
    if (m) {
      return env.ROOM.get(env.ROOM.idFromName(m[1])).fetch(req);
    }
    if (url.pathname === "/") {
      return new Response("Neon Strike server: OK", { headers: { "content-type": "text/plain; charset=utf-8" } });
    }
    return new Response("not found", { status: 404 });
  },
};

// ============================================================ Hub
export class Hub extends DurableObject {
  constructor(ctx, env) {
    super(ctx, env);
    this.sql = ctx.storage.sql;
    this.sql.exec(`CREATE TABLE IF NOT EXISTS players(id TEXT PRIMARY KEY, secret TEXT, name TEXT, code TEXT UNIQUE, created INTEGER)`);
    this.sql.exec(`CREATE TABLE IF NOT EXISTS friends(a TEXT, b TEXT, status TEXT, PRIMARY KEY(a, b))`);
    this.sql.exec(`CREATE TABLE IF NOT EXISTS rooms(id TEXT PRIMARY KEY, humans INTEGER, created INTEGER, updated INTEGER)`);
    this.sql.exec(`CREATE TABLE IF NOT EXISTS parties(id TEXT PRIMARY KEY, leader TEXT, mode TEXT, created INTEGER)`);
    this.sql.exec(`CREATE TABLE IF NOT EXISTS party_members(id TEXT PRIMARY KEY, party TEXT, joined INTEGER)`);
    this.sql.exec(`CREATE TABLE IF NOT EXISTS party_invites(party TEXT, target TEXT, created INTEGER, PRIMARY KEY(party, target))`);
    // あとから足した列（すでにあればエラーになるので無視）
    for (const q of [`ALTER TABLE rooms ADD COLUMN blue INTEGER DEFAULT 0`, `ALTER TABLE rooms ADD COLUMN red INTEGER DEFAULT 0`,
                     `ALTER TABLE players ADD COLUMN look TEXT DEFAULT ''`]) {
      try { this.sql.exec(q); } catch (e) { /* もうある */ }
    }
  }

  async fetch(req) {
    const url = new URL(req.url);
    if (url.pathname === "/room_update" && req.method === "POST") {
      const b = await req.json();
      const now = Date.now();
      if (b.humans <= 0) {
        this.sql.exec(`DELETE FROM rooms WHERE id = ?`, b.id);
      } else {
        this.sql.exec(`INSERT INTO rooms(id, humans, blue, red, created, updated) VALUES(?, ?, ?, ?, ?, ?)
          ON CONFLICT(id) DO UPDATE SET humans = excluded.humans, blue = excluded.blue, red = excluded.red, updated = excluded.updated`,
          b.id, b.humans, b.blue | 0, b.red | 0, now, now);
      }
      return new Response("ok");
    }
    if (req.headers.get("Upgrade") !== "websocket") {
      return new Response("expected websocket", { status: 426 });
    }
    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({ id: null });
    return new Response(null, { status: 101, webSocket: client });
  }

  send(ws, obj) {
    try { ws.send(JSON.stringify(obj)); } catch (e) { /* 切れている */ }
  }

  socketsOf(id) {
    // その人のつながっているソケット（休止から戻っても attachment は残る）
    const out = [];
    for (const ws of this.ctx.getWebSockets()) {
      const a = ws.deserializeAttachment();
      if (a && a.id === id && !a.closed) out.push(ws);
    }
    return out;
  }

  roomOf(id) {
    for (const ws of this.socketsOf(id)) {
      const a = ws.deserializeAttachment();
      if (a && a.room) return a.room;
    }
    return null;
  }

  friendList(me) {
    const rows = this.sql.exec(
      `SELECT f.a, f.b, f.status, p.id, p.name, p.code FROM friends f
       JOIN players p ON p.id = CASE WHEN f.a = ? THEN f.b ELSE f.a END
       WHERE f.a = ? OR f.b = ?`, me, me, me).toArray();
    const friends = [], incoming = [], outgoing = [];
    for (const r of rows) {
      const online = this.socketsOf(r.id).length > 0;
      const item = { id: r.id, name: r.name, code: r.code, online, room: online ? this.roomOf(r.id) : null, party: this.partyOf(r.id) };
      if (r.status === "accepted") friends.push(item);
      else if (r.b === me) incoming.push(item);
      else outgoing.push(item);
    }
    return { t: "friends", friends, incoming, outgoing };
  }

  pushFriends(id) {
    const socks = this.socketsOf(id);
    if (socks.length === 0) return;
    const fl = this.friendList(id);
    for (const ws of socks) this.send(ws, fl);
  }

  pushFriendsOfFriends(id) {
    const rows = this.sql.exec(`SELECT CASE WHEN a = ? THEN b ELSE a END AS other FROM friends WHERE a = ? OR b = ?`, id, id, id).toArray();
    for (const r of rows) this.pushFriends(r.other);
  }

  // ------------------------------------------------------------ パーティ
  partyOf(id) {
    const r = this.sql.exec(`SELECT party FROM party_members WHERE id = ?`, id).toArray()[0];
    return r ? r.party : null;
  }

  partyMembers(pid) {
    return this.sql.exec(`SELECT id FROM party_members WHERE party = ? ORDER BY joined`, pid).toArray().map((r) => r.id);
  }

  partyState(pid) {
    const p = this.sql.exec(`SELECT id, leader, mode FROM parties WHERE id = ?`, pid).toArray()[0];
    if (!p) return { t: "party", id: null };
    const rows = this.sql.exec(
      `SELECT m.id, p.name, p.look FROM party_members m JOIN players p ON p.id = m.id WHERE m.party = ? ORDER BY m.joined`, pid).toArray();
    const members = rows.map((r) => {
      const online = this.socketsOf(r.id).length > 0;
      return { id: r.id, name: r.name, look: r.look || "", online, room: online ? this.roomOf(r.id) : null, leader: r.id === p.leader };
    });
    return { t: "party", id: p.id, leader: p.leader, mode: p.mode || "5v5", members };
  }

  pushParty(pid) {
    if (!pid) return;
    const st = this.partyState(pid);
    for (const id of this.partyMembers(pid)) {
      for (const s of this.socketsOf(id)) this.send(s, st);
    }
  }

  pushPartyOf(id) {
    const pid = this.partyOf(id);
    if (pid) this.pushParty(pid);
  }

  createParty(leader) {
    const pid = randomString("abcdefghijklmnopqrstuvwxyz0123456789", 12);
    this.sql.exec(`INSERT INTO parties(id, leader, mode, created) VALUES(?, ?, '5v5', ?)`, pid, leader, Date.now());
    this.sql.exec(`INSERT OR REPLACE INTO party_members(id, party, joined) VALUES(?, ?, ?)`, leader, pid, Date.now());
    return pid;
  }

  leaveParty(id, kicked = false) {
    const pid = this.partyOf(id);
    if (!pid) return;
    this.sql.exec(`DELETE FROM party_members WHERE id = ?`, id);
    for (const s of this.socketsOf(id)) this.send(s, { t: "party", id: null, kicked });
    const rest = this.partyMembers(pid);
    if (rest.length <= 1) {
      // ひとりだけになったらパーティはおしまい
      this.sql.exec(`DELETE FROM party_members WHERE party = ?`, pid);
      this.sql.exec(`DELETE FROM parties WHERE id = ?`, pid);
      this.sql.exec(`DELETE FROM party_invites WHERE party = ?`, pid);
      for (const other of rest) {
        for (const s of this.socketsOf(other)) this.send(s, { t: "party", id: null });
        this.pushFriendsOfFriends(other);
      }
    } else {
      const p = this.sql.exec(`SELECT leader FROM parties WHERE id = ?`, pid).toArray()[0];
      if (p && p.leader === id) this.sql.exec(`UPDATE parties SET leader = ? WHERE id = ?`, rest[0], pid);
      this.pushParty(pid);
    }
    this.pushFriendsOfFriends(id);
  }

  async alarm() {
    // 切れたまま戻ってこない人をパーティから外す
    const rows = this.sql.exec(`SELECT id FROM party_members`).toArray();
    let waiting = false;
    for (const r of rows) {
      if (this.socketsOf(r.id).length > 0) continue;
      const gone = (await this.ctx.storage.get("off:" + r.id)) || 0;
      if (gone && Date.now() - gone >= OFFLINE_GRACE) {
        await this.ctx.storage.delete("off:" + r.id);
        this.leaveParty(r.id);
      } else {
        waiting = true;
      }
    }
    this.sql.exec(`DELETE FROM party_invites WHERE created < ?`, Date.now() - INVITE_TTL);
    if (waiting) await this.ctx.storage.setAlarm(Date.now() + 30_000);
  }

  async webSocketMessage(ws, raw) {
    if (typeof raw !== "string" || raw.length > MAX_MSG) return;
    let m;
    try { m = JSON.parse(raw); } catch (e) { return; }
    const att = ws.deserializeAttachment() || {};
    if (m.t === "hello") return this.onHello(ws, m);
    if (!att.id) return this.send(ws, { t: "error", msg: "hello_first" });
    const me = att.id;
    switch (m.t) {
      case "set_name": {
        const name = cleanName(m.name);
        this.sql.exec(`UPDATE players SET name = ? WHERE id = ?`, name, me);
        att.name = name;
        ws.serializeAttachment(att);
        this.send(ws, { t: "name", name });
        this.pushFriendsOfFriends(me);
        break;
      }
      case "friend_add": {
        const code = String(m.code || "").toUpperCase().replace(/[^A-Z0-9]/g, "");
        const row = this.sql.exec(`SELECT id, name FROM players WHERE code = ?`, code).toArray()[0];
        if (!row) return this.send(ws, { t: "error", msg: "code_not_found" });
        if (row.id === me) return this.send(ws, { t: "error", msg: "self" });
        const rev = this.sql.exec(`SELECT status FROM friends WHERE a = ? AND b = ?`, row.id, me).toArray()[0];
        if (rev) {
          this.sql.exec(`UPDATE friends SET status = 'accepted' WHERE a = ? AND b = ?`, row.id, me);
        } else {
          this.sql.exec(`INSERT OR IGNORE INTO friends(a, b, status) VALUES(?, ?, 'pending')`, me, row.id);
        }
        this.send(ws, { t: "info", msg: rev ? "friend_added" : "request_sent", name: row.name });
        this.pushFriends(me);
        this.pushFriends(row.id);
        break;
      }
      case "friend_accept": {
        this.sql.exec(`UPDATE friends SET status = 'accepted' WHERE a = ? AND b = ?`, String(m.id), me);
        this.pushFriends(me);
        this.pushFriends(String(m.id));
        break;
      }
      case "friend_remove": {
        this.sql.exec(`DELETE FROM friends WHERE (a = ? AND b = ?) OR (a = ? AND b = ?)`, me, String(m.id), String(m.id), me);
        this.pushFriends(me);
        this.pushFriends(String(m.id));
        break;
      }
      case "quick_match": {
        const now = Date.now();
        const code = MODE_CODES[String(m.mode || "5v5")] || "b";
        const cap = capacityOf(code);
        const tcap = cap / 2;
        // パーティなら全員いっしょに
        const pid = this.partyOf(me);
        let group = [me];
        if (pid) {
          const ms = this.partyMembers(pid);
          if (ms.length > 1) {
            const p = this.sql.exec(`SELECT leader FROM parties WHERE id = ?`, pid).toArray()[0];
            if (!p || p.leader !== me) return this.send(ws, { t: "error", msg: "not_leader" });
            if (ms.length > tcap) return this.send(ws, { t: "error", msg: "party_too_big", n: tcap });
            const offline = ms.filter((x) => this.socketsOf(x).length === 0);
            if (offline.length) return this.send(ws, { t: "error", msg: "member_offline" });
            const busy = ms.filter((x) => x !== me && this.roomOf(x));
            if (busy.length) {
              const nm = this.sql.exec(`SELECT name FROM players WHERE id = ?`, busy[0]).toArray()[0];
              return this.send(ws, { t: "error", msg: "member_busy", name: nm ? nm.name : "" });
            }
            group = ms;
          }
        }
        const k = group.length;
        // 同じモードで、空きがあって、始まったばかりの部屋をさがす
        const rows = this.sql.exec(
          `SELECT id, humans, blue, red FROM rooms WHERE substr(id, 1, 1) = ? AND humans + ? <= ? AND updated > ? AND created > ? ORDER BY humans DESC LIMIT 20`,
          code, k, cap, now - 90_000, now - 6 * 60_000).toArray();
        let id = null, team = null;
        for (const r of rows) {
          if (k === 1) { id = r.id; break; }
          const fb = tcap - (r.blue | 0), fr = tcap - (r.red | 0);
          if (fb >= k || fr >= k) { id = r.id; team = fb >= fr ? "blue" : "red"; break; }
        }
        if (id) {
          const col = team === "red" ? "red" : team === "blue" ? "blue" : null;
          if (col) this.sql.exec(`UPDATE rooms SET humans = humans + ?, ${col} = ${col} + ?, updated = ? WHERE id = ?`, k, k, now, id);
          else this.sql.exec(`UPDATE rooms SET humans = humans + ?, updated = ? WHERE id = ?`, k, now, id);
        } else {
          // 2文字目 = マップ（p: ネオンシティ / q: ハーバー / r: スノーベース / s: サンセット遺跡）
          const mapCode = "pqrs"[Math.floor(Math.random() * 4)];
          id = code + mapCode + randomString(CODE_CHARS, 8);
          if (k > 1) team = "blue";
          this.sql.exec(`INSERT INTO rooms(id, humans, blue, red, created, updated) VALUES(?, ?, ?, 0, ?, ?)`, id, k, k > 1 ? k : 0, now, now);
        }
        const msg = { t: "match", room: id, team, party: k > 1 ? pid : null };
        for (const x of group) for (const s of this.socketsOf(x)) this.send(s, msg);
        break;
      }
      case "party_invite": {
        const to = String(m.to || "");
        const ok = this.sql.exec(`SELECT 1 FROM friends WHERE status = 'accepted' AND ((a = ? AND b = ?) OR (a = ? AND b = ?))`, me, to, to, me).toArray().length > 0;
        if (!ok) return this.send(ws, { t: "error", msg: "not_friend" });
        if (this.socketsOf(to).length === 0) return this.send(ws, { t: "error", msg: "friend_offline" });
        let pid = this.partyOf(me);
        if (!pid) pid = this.createParty(me);
        const ms = this.partyMembers(pid);
        if (ms.includes(to)) return this.send(ws, { t: "error", msg: "already_in_party" });
        if (ms.length >= PARTY_MAX) return this.send(ws, { t: "error", msg: "party_full" });
        this.sql.exec(`INSERT OR REPLACE INTO party_invites(party, target, created) VALUES(?, ?, ?)`, pid, to, Date.now());
        for (const s of this.socketsOf(to)) this.send(s, { t: "party_invite", from: { id: me, name: att.name }, party: pid });
        const tn = this.sql.exec(`SELECT name FROM players WHERE id = ?`, to).toArray()[0];
        this.send(ws, { t: "info", msg: "party_invited", name: tn ? tn.name : "" });
        this.pushParty(pid);
        break;
      }
      case "party_join": {
        const pid = String(m.party || "");
        const inv = this.sql.exec(`SELECT created FROM party_invites WHERE party = ? AND target = ?`, pid, me).toArray()[0];
        if (!inv || Date.now() - inv.created > INVITE_TTL) return this.send(ws, { t: "error", msg: "invite_expired" });
        const p = this.sql.exec(`SELECT id FROM parties WHERE id = ?`, pid).toArray()[0];
        if (!p) return this.send(ws, { t: "error", msg: "invite_expired" });
        if (this.partyMembers(pid).length >= PARTY_MAX) return this.send(ws, { t: "error", msg: "party_full" });
        if (this.partyOf(me) && this.partyOf(me) !== pid) this.leaveParty(me);
        this.sql.exec(`INSERT OR REPLACE INTO party_members(id, party, joined) VALUES(?, ?, ?)`, me, pid, Date.now());
        this.sql.exec(`DELETE FROM party_invites WHERE party = ? AND target = ?`, pid, me);
        this.pushParty(pid);
        this.pushFriendsOfFriends(me);
        break;
      }
      case "party_decline": {
        const pid = String(m.party || "");
        this.sql.exec(`DELETE FROM party_invites WHERE party = ? AND target = ?`, pid, me);
        const p = this.sql.exec(`SELECT leader FROM parties WHERE id = ?`, pid).toArray()[0];
        if (p) for (const s of this.socketsOf(p.leader)) this.send(s, { t: "info", msg: "party_declined", name: att.name });
        break;
      }
      case "party_leave": {
        this.leaveParty(me);
        break;
      }
      case "party_kick": {
        const pid = this.partyOf(me);
        const who = String(m.id || "");
        if (!pid || who === me || this.partyOf(who) !== pid) return;
        const p = this.sql.exec(`SELECT leader FROM parties WHERE id = ?`, pid).toArray()[0];
        if (!p || p.leader !== me) return this.send(ws, { t: "error", msg: "not_leader" });
        this.leaveParty(who, true);
        break;
      }
      case "party_mode": {
        const pid = this.partyOf(me);
        const mode = String(m.mode || "");
        if (!pid || !(mode in MODE_CODES)) return;
        const p = this.sql.exec(`SELECT leader FROM parties WHERE id = ?`, pid).toArray()[0];
        if (!p || p.leader !== me) return;
        this.sql.exec(`UPDATE parties SET mode = ? WHERE id = ?`, mode, pid);
        this.pushParty(pid);
        break;
      }
      case "look": {
        const look = String(m.look || "").replace(/[^a-z0-9_]/g, "").slice(0, 16);
        this.sql.exec(`UPDATE players SET look = ? WHERE id = ?`, look, me);
        this.pushPartyOf(me);
        break;
      }
      case "status": {
        att.room = m.room ? String(m.room).slice(0, 16) : null;
        ws.serializeAttachment(att);
        this.pushFriendsOfFriends(me);
        this.pushPartyOf(me);
        break;
      }
      case "invite": {
        const to = String(m.to || "");
        const ok = this.sql.exec(`SELECT 1 FROM friends WHERE status = 'accepted' AND ((a = ? AND b = ?) OR (a = ? AND b = ?))`, me, to, to, me).toArray().length > 0;
        if (!ok || !att.room) return;
        for (const s of this.socketsOf(to)) this.send(s, { t: "invite", from: { id: me, name: att.name }, room: att.room });
        break;
      }
      case "ping":
        this.send(ws, { t: "pong", time: m.time });
        break;
    }
  }

  onHello(ws, m) {
    let id = String(m.id || "");
    const secret = String(m.secret || "");
    let row = id ? this.sql.exec(`SELECT id, secret, name, code FROM players WHERE id = ?`, id).toArray()[0] : null;
    if (row && row.secret !== secret) row = null, id = "";
    let fresh = false;
    if (!row) {
      id = randomString("abcdefghijklmnopqrstuvwxyz0123456789", 16);
      const newSecret = randomString("abcdefghijklmnopqrstuvwxyz0123456789", 24);
      let code = randomString(CODE_CHARS, 6);
      while (this.sql.exec(`SELECT 1 FROM players WHERE code = ?`, code).toArray().length) code = randomString(CODE_CHARS, 6);
      const name = cleanName(m.name);
      this.sql.exec(`INSERT INTO players(id, secret, name, code, created) VALUES(?, ?, ?, ?, ?)`, id, newSecret, name, code, Date.now());
      row = { id, secret: newSecret, name, code };
      fresh = true;
    } else if (m.name && cleanName(m.name) !== row.name) {
      row.name = cleanName(m.name);
      this.sql.exec(`UPDATE players SET name = ? WHERE id = ?`, row.name, id);
    }
    ws.serializeAttachment({ id: row.id, name: row.name, room: null });
    this.send(ws, { t: "welcome", id: row.id, secret: fresh ? row.secret : undefined, name: row.name, code: row.code });
    this.send(ws, this.friendList(row.id));
    this.pushFriendsOfFriends(row.id);
    this.ctx.storage.delete("off:" + row.id);
    const pid = this.partyOf(row.id);
    if (pid) this.pushParty(pid);
    // まだ返事していないパーティ招待
    const invs = this.sql.exec(
      `SELECT i.party, p.leader, pl.name FROM party_invites i JOIN parties p ON p.id = i.party JOIN players pl ON pl.id = p.leader
       WHERE i.target = ? AND i.created > ?`, row.id, Date.now() - INVITE_TTL).toArray();
    for (const v of invs) this.send(ws, { t: "party_invite", from: { id: v.leader, name: v.name }, party: v.party });
  }

  async webSocketClose(ws) {
    const att = ws.deserializeAttachment() || {};
    if (att.id) {
      att.closed = true;
      ws.serializeAttachment(att);
      this.pushFriendsOfFriends(att.id);
      if (this.socketsOf(att.id).length === 0 && this.partyOf(att.id)) {
        await this.ctx.storage.put("off:" + att.id, Date.now());
        this.pushPartyOf(att.id);
        const cur = await this.ctx.storage.getAlarm();
        if (!cur) await this.ctx.storage.setAlarm(Date.now() + OFFLINE_GRACE);
      }
    }
  }

  async webSocketError(ws) {
    await this.webSocketClose(ws);
  }
}

// ============================================================ Room
export class Room extends DurableObject {
  async fetch(req) {
    const url = new URL(req.url);
    if (req.headers.get("Upgrade") !== "websocket") {
      return new Response("expected websocket", { status: 426 });
    }
    const roomId = url.pathname.split("/").pop();
    const id = String(url.searchParams.get("id") || "").slice(0, 32);
    const name = cleanName(url.searchParams.get("name"));
    const skins = String(url.searchParams.get("skins") || "").slice(0, 200);
    const wantTeam = String(url.searchParams.get("team") || "");
    const party = String(url.searchParams.get("party") || "").slice(0, 16);
    if (!id) return new Response("id required", { status: 400 });
    // 同じ人の古い接続は閉じる
    for (const ws of this.ctx.getWebSockets()) {
      const a = ws.deserializeAttachment();
      if (a && a.id === id) {
        a.gone = true;
        ws.serializeAttachment(a);
        try { ws.close(1000, "replaced"); } catch (e) {}
      }
    }
    const members = this.members();
    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    this.ctx.acceptWebSocket(server);
    if (members.length >= capacityOf(roomId)) {
      server.serializeAttachment({ gone: true });
      server.send(JSON.stringify({ t: "full" }));
      server.close(1000, "full");
      return new Response(null, { status: 101, webSocket: client });
    }
    const blue = members.filter((m) => m.team === "blue").length;
    const red = members.filter((m) => m.team === "red").length;
    const tcap = teamCapOf(roomId);
    const free = (t) => (t === "blue" ? blue : red) < tcap;
    let team = blue <= red ? "blue" : "red";
    if (!free(team)) team = team === "blue" ? "red" : "blue";
    // パーティのなかまと同じチームに
    const mate = party ? members.find((m) => m.party === party) : null;
    if (mate && free(mate.team)) team = mate.team;
    else if ((wantTeam === "blue" || wantTeam === "red") && free(wantTeam)) team = wantTeam;
    server.serializeAttachment({ id, name, team, skins, party, joined: Date.now(), seq: (await this.nextSeq()) });
    await this.ctx.storage.put("room", roomId);
    this.broadcastRoom();
    await this.reportHub();
    return new Response(null, { status: 101, webSocket: client });
  }

  async nextSeq() {
    const n = ((await this.ctx.storage.get("seq")) || 0) + 1;
    await this.ctx.storage.put("seq", n);
    return n;
  }

  members(exclude) {
    const out = [];
    for (const ws of this.ctx.getWebSockets()) {
      if (ws === exclude) continue;
      const a = ws.deserializeAttachment();
      if (!a || !a.id || a.gone) continue;
      out.push({ ws, ...a });
    }
    out.sort((x, y) => x.seq - y.seq);
    return out;
  }

  broadcastRoom(exclude) {
    const ms = this.members(exclude);
    const msg = JSON.stringify({
      t: "room",
      host: ms.length ? ms[0].id : null,
      members: ms.map((m) => ({ id: m.id, name: m.name, team: m.team, skins: m.skins, party: m.party || "" })),
    });
    for (const m of ms) {
      try { m.ws.send(msg); } catch (e) {}
    }
  }

  async reportHub(exclude) {
    const roomId = await this.ctx.storage.get("room");
    if (!roomId) return;
    const ms = this.members(exclude);
    const humans = ms.length;
    const blue = ms.filter((m) => m.team === "blue").length;
    try {
      await this.env.HUB.get(this.env.HUB.idFromName("hub")).fetch("https://hub/room_update", {
        method: "POST",
        body: JSON.stringify({ id: roomId, humans, blue, red: humans - blue }),
      });
    } catch (e) {}
  }

  webSocketMessage(ws, raw) {
    // 中身は見ずに「だれから」を付けて、ほかの全員に配る（速くて安い）
    if (typeof raw !== "string" || raw.length > MAX_MSG || raw[0] !== "{") return;
    const a = ws.deserializeAttachment();
    if (!a || !a.id || a.gone) return;
    const out = '{"f":"' + a.id + '",' + raw.slice(1);
    for (const other of this.ctx.getWebSockets()) {
      if (other === ws) continue;
      const b = other.deserializeAttachment();
      if (!b || !b.id || b.gone) continue;
      try { other.send(out); } catch (e) {}
    }
  }

  async webSocketClose(ws) {
    const a = ws.deserializeAttachment();
    if (a) {
      a.gone = true;
      ws.serializeAttachment(a);
    }
    this.broadcastRoom(ws);
    await this.reportHub(ws);
  }

  async webSocketError(ws) {
    await this.webSocketClose(ws);
  }
}
