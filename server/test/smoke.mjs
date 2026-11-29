const URL_ = "ws://127.0.0.1:8787";
function client(name) {
  const ws = new WebSocket(URL_ + "/hub");
  const q = [];
  const waiters = [];
  ws.onmessage = (e) => { const m = JSON.parse(e.data); q.push(m); waiters.splice(0).forEach((w) => w()); };
  const next = async (t, ms = 3000) => {
    const end = Date.now() + ms;
    while (Date.now() < end) {
      const i = q.findIndex((m) => m.t === t);
      if (i >= 0) return q.splice(i, 1)[0];
      await new Promise((r) => { waiters.push(r); setTimeout(r, 50); });
    }
    throw new Error(name + " timeout waiting " + t);
  };
  return new Promise((res) => { ws.onopen = () => res({ ws, next, send: (o) => ws.send(JSON.stringify(o)), q }); });
}
const a = await client("A"), b = await client("B");
a.send({ t: "hello", name: "あおい" }); const wa = await a.next("welcome");
b.send({ t: "hello", name: "けんた" }); const wb = await b.next("welcome");
console.log("A", wa.name, wa.code, "B", wb.name, wb.code);
a.send({ t: "friend_add", code: wb.code }); console.log("A info", (await a.next("info")).msg);
let fb; do { fb = await b.next("friends"); } while (fb.incoming.length === 0);
console.log("B incoming:", fb.incoming.map((x) => x.name));
b.send({ t: "friend_accept", id: wa.id });
let fa; do { fa = await a.next("friends"); } while (fa.friends.length === 0);
console.log("A friends:", fa.friends.map((x) => `${x.name} online=${x.online}`));
a.send({ t: "quick_match" }); const ma = await a.next("match");
b.send({ t: "quick_match" }); const mb = await b.next("match");
console.log("rooms", ma.room, mb.room, ma.room === mb.room ? "SAME ROOM OK" : "DIFFERENT");
// 部屋へ
function room(id, pid, name) {
  const ws = new WebSocket(`${URL_}/room/${id}?id=${pid}&name=${encodeURIComponent(name)}&skins=AR:Gold`);
  const q = []; ws.onmessage = (e) => q.push(JSON.parse(e.data));
  return new Promise((r) => (ws.onopen = () => r({ ws, q })));
}
const ra = await room(ma.room, wa.id, "あおい"); await new Promise((r) => setTimeout(r, 300));
const rb = await room(mb.room, wb.id, "けんた"); await new Promise((r) => setTimeout(r, 500));
const lastRoom = ra.q.filter((m) => m.t === "room").pop();
console.log("room host", lastRoom.host === wa.id ? "A" : "?", "members", lastRoom.members.map((m) => m.name + ":" + m.team));
ra.ws.send(JSON.stringify({ t: "st", p: [1, 2, 3] }));
await new Promise((r) => setTimeout(r, 300));
console.log("B got relay:", JSON.stringify(rb.q.find((m) => m.t === "st")));
a.send({ t: "status", room: ma.room });
b.send({ t: "invite", to: wa.id }); // B は status 未送信なので招待されない
a.send({ t: "invite", to: wb.id });
const inv = await b.next("invite"); console.log("B invite from", inv.from.name, "room", inv.room);
ra.ws.close(); await new Promise((r) => setTimeout(r, 500));
const lr = rb.q.filter((m) => m.t === "room").pop();
console.log("after A left, host:", lr.host === wb.id ? "B (migrated)" : lr.host, "members", lr.members.length);
// もう一度同じIDでhello（再ログイン）
const a2 = await client("A2"); a2.send({ t: "hello", id: wa.id, secret: wa.secret, name: "あおい" });
const wa2 = await a2.next("welcome"); console.log("relogin same id:", wa2.id === wa.id, "code", wa2.code);
// モードごとのマッチ（2v2 は4人まで）
const cs = [];
for (let i = 0; i < 5; i++) { const c = await client("M" + i); c.send({ t: "hello", name: "m" + i }); c.w = await c.next("welcome"); cs.push(c); }
const rooms2 = [];
for (const c of cs) { c.send({ t: "quick_match", mode: "2v2" }); rooms2.push((await c.next("match")).room); }
console.log("2v2 rooms:", rooms2.join(" "), "prefix a:", rooms2.every((r) => r[0] === "a"),
  "first4 same:", new Set(rooms2.slice(0, 4)).size === 1, "5th new:", rooms2[4] !== rooms2[0]);
cs[0].send({ t: "quick_match", mode: "rank5" }); const r5 = (await cs[0].next("match")).room;
console.log("rank5 room prefix d:", r5[0] === "d", "map code ok:", "pqrs".includes(r5[1]), "len:", r5.length);
const joined = [];
for (let i = 0; i < 4; i++) joined.push(await room(rooms2[0], cs[i].w.id, "m" + i));
await new Promise((r) => setTimeout(r, 400));
const extra = await room(rooms2[0], cs[4].w.id, "m4"); await new Promise((r) => setTimeout(r, 400));
const lr2 = joined[0].q.filter((m) => m.t === "room").pop();
console.log("2v2 room teams:", lr2.members.map((m) => m.team).join(","), "5th got full:", extra.q.some((m) => m.t === "full"));
process.exit(0);
