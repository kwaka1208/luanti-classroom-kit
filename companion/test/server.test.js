import { test, before, after } from "node:test";
import assert from "node:assert/strict";
import { createCompanion } from "../src/server.js";

const SECRET = "test-secret-0123456789";
let server;
let base;

before(async () => {
  server = createCompanion({ secret: SECRET });
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  base = `http://127.0.0.1:${server.address().port}`;
});
after(() => new Promise((r) => server.close(r)));

async function call(method, path, { body, token, raw, type } = {}) {
  const headers = {};
  if (token) headers.Authorization = `Bearer ${token}`;
  if (body !== undefined || raw !== undefined) headers["Content-Type"] = type ?? "application/json";
  const res = await fetch(base + path, {
    method,
    headers,
    body: raw ?? (body === undefined ? undefined : JSON.stringify(body)),
  });
  const text = await res.text();
  let data;
  try { data = JSON.parse(text); } catch { data = text; }
  return { status: res.status, data, headers: res.headers };
}

test("短いシークレットでは作れない", () => {
  assert.throws(() => createCompanion({ secret: "short" }));
  assert.throws(() => createCompanion({}));
});

test("healthz", async () => {
  const r = await call("GET", "/healthz");
  assert.equal(r.status, 200);
  assert.deepEqual(r.data, { ok: true });
});

test("サーバー用の API はシークレットがないと断る", async () => {
  assert.equal((await call("GET", "/api/server/pending")).status, 401);
  assert.equal((await call("GET", "/api/server/pending", { token: "wrong-secret-0123456789" })).status, 401);
  assert.equal((await call("POST", "/api/server/pairing", { token: "x", body: { player: "a" } })).status, 401);
});

test("ペアリングから実行の報告までの流れ", async () => {
  const issued = await call("POST", "/api/server/pairing", { token: SECRET, body: { player: "s3a-01" } });
  assert.equal(issued.status, 200);
  assert.match(issued.data.code, /^\d{4}$/);

  const paired = await call("POST", "/api/pair", { body: { code: issued.data.code } });
  assert.equal(paired.status, 200);
  assert.equal(paired.data.player, "s3a-01");
  const token = paired.data.token;

  let st = await call("GET", "/api/status", { token });
  assert.deepEqual(st.data, { player: "s3a-01", program: null });

  const program = { version: 1, program: [{ op: "forward", n: 3 }] };
  const sent = await call("POST", "/api/programs", { token, body: program });
  assert.equal(sent.status, 200);

  const pending = await call("GET", "/api/server/pending", { token: SECRET });
  assert.deepEqual(pending.data.programs, [{ id: sent.data.id, player: "s3a-01", program }]);

  const rep = await call("POST", "/api/server/status", {
    token: SECRET, body: { id: sent.data.id, state: "error", message: "ここには置けません" },
  });
  assert.equal(rep.status, 200);

  st = await call("GET", "/api/status", { token });
  assert.equal(st.data.program.state, "error");
  assert.equal(st.data.program.message, "ここには置けません");
});

test("エディタの API はトークンがないと断る", async () => {
  const r = await call("POST", "/api/programs", { body: { version: 1, program: [] } });
  assert.equal(r.status, 401);
  assert.equal(r.data.error, "not_paired");
  assert.equal(typeof r.data.message, "string");
});

test("形のちがうプログラムは断る", async () => {
  const code = (await call("POST", "/api/server/pairing", { token: SECRET, body: { player: "b" } })).data.code;
  const token = (await call("POST", "/api/pair", { body: { code } })).data.token;
  assert.equal((await call("POST", "/api/programs", { token, body: { version: 2, program: [] } })).status, 400);
  assert.equal((await call("POST", "/api/programs", { token, body: [] })).status, 400);
  assert.equal((await call("POST", "/api/programs", { token, raw: "{" })).status, 400);
  assert.equal((await call("POST", "/api/programs", { token, raw: "{}", type: "text/plain" })).status, 415);
  const big = JSON.stringify({ version: 1, program: ["x".repeat(70 * 1024)] });
  assert.equal((await call("POST", "/api/programs", { token, raw: big })).status, 413);
});

test("正しくない player は断る", async () => {
  for (const player of ["", "a b", "x".repeat(21), 1, "名前"]) {
    const r = await call("POST", "/api/server/pairing", { token: SECRET, body: { player } });
    assert.equal(r.status, 400, String(player));
  }
});

test("知らないプログラムの報告は 404", async () => {
  const r = await call("POST", "/api/server/status", { token: SECRET, body: { id: "nope", state: "done" } });
  assert.equal(r.status, 404);
});

test("画面を配り、フォルダの外は見せない", async () => {
  const r = await call("GET", "/");
  assert.equal(r.status, 200);
  assert.match(r.headers.get("content-type"), /text\/html/);
  assert.ok(r.headers.get("content-security-policy"));
  assert.equal((await call("GET", "/app.js")).status, 200);
  assert.equal((await call("GET", "/%2e%2e/package.json")).status, 404);
  assert.equal((await call("GET", "/..%2fsrc%2fserver.js")).status, 404);
  assert.equal((await call("GET", "/nothing.html")).status, 404);
  assert.equal((await call("GET", "/api/nothing")).status, 404);
  assert.equal((await call("POST", "/")).status, 405);
});

test("まちがったコードが続くと 429（最後に実行する）", async () => {
  let last;
  for (let i = 0; i < 11; i++) last = await call("POST", "/api/pair", { body: { code: "abcd" } });
  assert.equal(last.status, 429);
  assert.equal(last.data.error, "too_many_attempts");
});
