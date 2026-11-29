// Neon Strike サーバー（Cloudflare Workers + Durable Objects・無料プランで動く）
//  /hub          … プレイヤー登録・フレンド・オンライン表示・招待・クイックマッチ（1つだけのHub）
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
  }

  async fetch(req) {
    const url = new URL(req.url);
    if (url.pathname === "/room_update" && req.method === "POST") {
      const b = await req.json();
      const now = Date.now();
      if (b.humans <= 0) {
        this.sql.exec(`DELETE FROM rooms WHERE id = ?`, b.id);
      } else {
        this.sql.exec(`INSERT INTO rooms(id, humans, created, updated) VALUES(?, ?, ?, ?)
          ON CONFLICT(id) DO UPDATE SET humans = excluded.humans, updated = excluded.updated`, b.id, b.humans, now, now);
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
      const item = { id: r.id, name: r.name, code: r.code, online, room: online ? this.roomOf(r.id) : null };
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
        // 同じモードで、まだ空きがあって、始まったばかりの部屋をさがす
        let row = this.sql.exec(
          `SELECT id, humans FROM rooms WHERE substr(id, 1, 1) = ? AND humans < ? AND updated > ? AND created > ? ORDER BY humans DESC LIMIT 1`,
          code, cap, now - 90_000, now - 6 * 60_000).toArray()[0];
        let id;
        if (row) {
          id = row.id;
          this.sql.exec(`UPDATE rooms SET humans = humans + 1, updated = ? WHERE id = ?`, now, id);
        } else {
          // 2文字目 = マップ（p: ネオンシティ / q: ハーバー / r: スノーベース / s: サンセット遺跡）
          const mapCode = "pqrs"[Math.floor(Math.random() * 4)];
          id = code + mapCode + randomString(CODE_CHARS, 8);
          this.sql.exec(`INSERT INTO rooms(id, humans, created, updated) VALUES(?, 1, ?, ?)`, id, now, now);
        }
        this.send(ws, { t: "match", room: id });
        break;
      }
      case "status": {
        att.room = m.room ? String(m.room).slice(0, 16) : null;
        ws.serializeAttachment(att);
        this.pushFriendsOfFriends(me);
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
  }

  webSocketClose(ws) {
    const att = ws.deserializeAttachment() || {};
    if (att.id) {
      att.closed = true;
      ws.serializeAttachment(att);
      this.pushFriendsOfFriends(att.id);
    }
  }

  webSocketError(ws) {
    this.webSocketClose(ws);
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
    const team = blue <= red ? "blue" : "red";
    server.serializeAttachment({ id, name, team, skins, joined: Date.now(), seq: (await this.nextSeq()) });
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
      members: ms.map((m) => ({ id: m.id, name: m.name, team: m.team, skins: m.skins })),
    });
    for (const m of ms) {
      try { m.ws.send(msg); } catch (e) {}
    }
  }

  async reportHub(exclude) {
    const roomId = await this.ctx.storage.get("room");
    if (!roomId) return;
    const humans = this.members(exclude).length;
    try {
      await this.env.HUB.get(this.env.HUB.idFromName("hub")).fetch("https://hub/room_update", {
        method: "POST",
        body: JSON.stringify({ id: roomId, humans }),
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
