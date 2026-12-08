// パーティ機能のテスト（npx wrangler dev を動かしてから node test/party.mjs）
const URL_ = process.env.SERVER || "ws://127.0.0.1:8787";
let fails = 0;
const ok = (c, msg) => { console.log((c ? "OK   " : "FAIL ") + msg); if (!c) fails++; };
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function client(name) {
  const ws = new WebSocket(URL_ + "/hub");
  const q = [];
  const waiters = [];
  ws.onmessage = (e) => { q.push(JSON.parse(e.data)); waiters.splice(0).forEach((w) => w()); };
  const next = async (t, pred = () => true, ms = 3000) => {
    const end = Date.now() + ms;
    while (Date.now() < end) {
      const i = q.findIndex((m) => m.t === t && pred(m));
      if (i >= 0) return q.splice(i, 1)[0];
      await new Promise((r) => { waiters.push(r); setTimeout(r, 50); });
    }
    throw new Error(name + " timeout waiting " + t);
  };
  return new Promise((res) => {
    ws.onopen = async () => {
      const c = { ws, next, q, send: (o) => ws.send(JSON.stringify(o)) };
      c.send({ t: "hello", name });
      c.w = await next("welcome");
      res(c);
    };
  });
}

async function befriend(a, b) {
  a.send({ t: "friend_add", code: b.w.code });
  await a.next("info");
  await b.next("friends", (m) => m.incoming.some((x) => x.id === a.w.id));
  b.send({ t: "friend_accept", id: a.w.id });
  await a.next("friends", (m) => m.friends.some((x) => x.id === b.w.id));
}

const A = await client("リーダー"), B = await client("なかま1"), C = await client("なかま2"), D = await client("知らない人");
await befriend(A, B);
await befriend(A, C);

// 知らない人は招待できない
A.send({ t: "party_invite", to: D.w.id });
ok((await A.next("error")).msg === "not_friend", "フレンドでない人は招待できない");

// 招待 → 参加
A.send({ t: "party_invite", to: B.w.id });
const inv = await B.next("party_invite");
ok(inv.from.id === A.w.id && inv.party, "B に招待がとどく");
ok((await A.next("info")).msg === "party_invited", "A に「招待しました」");
// 招待されていない D は参加できない
D.send({ t: "party_join", party: inv.party });
ok((await D.next("error")).msg === "invite_expired", "招待されていない人は入れない");
B.send({ t: "party_join", party: inv.party });
let pa = await A.next("party", (m) => m.members && m.members.length === 2);
ok(pa.leader === A.w.id && pa.members.map((x) => x.name).join(",") === "リーダー,なかま1", "A と B が同じパーティ（Aがリーダー）");
await B.next("party", (m) => m.members && m.members.length === 2);

// フレンド一覧にパーティIDが出る
A.send({ t: "status", room: null });

// 見た目
B.send({ t: "look", look: "cyber" });
pa = await A.next("party", (m) => m.members && m.members.some((x) => x.look === "cyber"));
ok(true, "見た目（キャラ）がパーティに伝わる");

// C も入る
A.send({ t: "party_invite", to: C.w.id });
const invC = await C.next("party_invite");
C.send({ t: "party_join", party: invC.party });
await A.next("party", (m) => m.members && m.members.length === 3);
ok(true, "3人パーティ");

// リーダー以外はマッチを始められない
B.send({ t: "quick_match", mode: "5v5" });
ok((await B.next("error")).msg === "not_leader", "リーダー以外はスタートできない");
// 2v2 は 3人では入れない
A.send({ t: "quick_match", mode: "2v2" });
const big = await A.next("error");
ok(big.msg === "party_too_big" && big.n === 2, "2v2 は 3人パーティでは不可");

// モードをえらぶ
A.send({ t: "party_mode", mode: "rank5" });
const pm = await B.next("party", (m) => m.mode === "rank5");
ok(pm.mode === "rank5", "リーダーのモードがなかまに伝わる");

// 5v5 でいっしょにマッチ
A.send({ t: "quick_match", mode: "5v5" });
const ma = await A.next("match"), mb = await B.next("match"), mc = await C.next("match");
ok(ma.room === mb.room && mb.room === mc.room && ma.room[0] === "b", "3人とも同じ部屋 " + ma.room);
ok(ma.team === "blue" && ma.party, "チームの指定とパーティID");

// 部屋に入る
function room(id, pid, name, team, party) {
  const ws = new WebSocket(`${URL_}/room/${id}?id=${pid}&name=${encodeURIComponent(name)}&skins=&team=${team || ""}&party=${party || ""}`);
  const q = []; ws.onmessage = (e) => q.push(JSON.parse(e.data));
  return new Promise((r) => (ws.onopen = () => r({ ws, q })));
}
// 先にソロの人が1人いる部屋だったとしても、パーティはそろう
const rs = [];
for (const [c, m] of [[A, ma], [B, mb], [C, mc]]) {
  rs.push(await room(m.room, c.w.id, c.w.name, m.team, m.party));
  await sleep(150);
}
await sleep(400);
const last = rs[0].q.filter((m) => m.t === "room").pop();
const teams = last.members.map((m) => m.team);
ok(last.members.length === 3 && new Set(teams).size === 1, "パーティ全員が同じチーム: " + teams.join(","));

// ソロの人が後から来ると、空いているほう（赤）へ
D.send({ t: "quick_match", mode: "5v5" });
const md = await D.next("match");
ok(md.room === ma.room, "ソロの人も同じ部屋に入れる");
const rd = await room(md.room, D.w.id, D.w.name, md.team, md.party);
await sleep(400);
const last2 = rd.q.filter((m) => m.t === "room").pop();
ok(last2.members.find((m) => m.id === D.w.id).team === "red", "ソロの人は赤チーム");

// 試合中の人がいるとスタートできない
A.send({ t: "status", room: ma.room });
B.send({ t: "status", room: ma.room });
await sleep(200);
A.send({ t: "quick_match", mode: "5v5" });
ok((await A.next("error")).msg === "member_busy", "なかまが試合中ならスタートできない");
B.send({ t: "status", room: null });
A.send({ t: "status", room: null });
for (const r of rs) r.ws.close();
rd.ws.close();
await sleep(300);

// 外す
A.send({ t: "party_kick", id: C.w.id });
const kc = await C.next("party", (m) => m.id === null);
ok(kc.kicked === true, "リーダーが C を外せる");
await A.next("party", (m) => m.members && m.members.length === 2);

// リーダーが抜けると、ひとりになるのでパーティ解散
A.send({ t: "party_leave" });
await B.next("party", (m) => m.id === null);
ok(true, "A が抜けて、B だけになったらパーティ解散");

// 招待をことわる
A.send({ t: "party_invite", to: B.w.id });
const inv2 = await B.next("party_invite");
B.send({ t: "party_decline", party: inv2.party });
const dec = await A.next("info", (m) => m.msg === "party_declined");
ok(dec.name === "なかま1", "ことわると A に伝わる");

// 再ログインすると、まだ返事していない招待がもう一度とどく
A.send({ t: "party_invite", to: C.w.id });
await C.next("party_invite");
C.ws.close();
await sleep(300);
const C2 = await new Promise((res) => {
  const ws = new WebSocket(URL_ + "/hub");
  const q = []; ws.onmessage = (e) => q.push(JSON.parse(e.data));
  ws.onopen = () => { ws.send(JSON.stringify({ t: "hello", id: C.w.id, secret: C.w.secret, name: "なかま2" })); res({ ws, q }); };
});
await sleep(500);
ok(C2.q.some((m) => m.t === "party_invite"), "つなぎなおすと招待がもう一度とどく");

for (const c of [A, B, D]) c.ws.close();
C2.ws.close();
console.log(fails === 0 ? "\nALL PASS" : `\n${fails} FAILED`);
process.exit(fails ? 1 : 0);
