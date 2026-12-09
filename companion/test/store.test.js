import { test } from "node:test";
import assert from "node:assert/strict";
import { createStore, PAIR_CODE_TTL_MS, SESSION_TTL_MS, PAIR_FAIL_LIMIT, PAIR_FAIL_WINDOW_MS } from "../src/store.js";

function clock() {
  let t = 1_000_000;
  return { now: () => t, advance: (ms) => { t += ms; } };
}

test("コードは 4 桁で、1 回使うと無効になる", () => {
  const s = createStore();
  const { code, expires_in } = s.issueCode("s3a-01");
  assert.match(code, /^\d{4}$/);
  assert.equal(expires_in, 600);
  const r = s.pair(code, "ip");
  assert.equal(r.player, "s3a-01");
  assert.equal(s.playerForToken(r.token), "s3a-01");
  assert.equal(s.pair(code, "ip"), null);
});

test("コードは 10 分で無効になる", () => {
  const c = clock();
  const s = createStore({ now: c.now });
  const { code } = s.issueCode("a");
  c.advance(PAIR_CODE_TTL_MS);
  assert.equal(s.pair(code, "ip"), null);
});

test("新しいコードを出すと、前のコードは無効になる", () => {
  const s = createStore();
  const first = s.issueCode("a").code;
  let second;
  do second = s.issueCode("a").code; while (second === first);
  assert.equal(s.pair(first, "ip"), null);
  assert.ok(s.pair(second, "ip"));
});

test("ペアリングし直すと、前のトークンは無効になる", () => {
  const s = createStore();
  const t1 = s.pair(s.issueCode("a").code, "ip").token;
  const t2 = s.pair(s.issueCode("a").code, "ip").token;
  assert.equal(s.playerForToken(t1), null);
  assert.equal(s.playerForToken(t2), "a");
});

test("トークンは 12 時間で無効になる", () => {
  const c = clock();
  const s = createStore({ now: c.now });
  const { token } = s.pair(s.issueCode("a").code, "ip");
  c.advance(SESSION_TTL_MS - 1);
  assert.equal(s.playerForToken(token), "a");
  c.advance(1);
  assert.equal(s.playerForToken(token), null);
});

test("失敗が続くと断り、1 分たつと戻る", () => {
  const c = clock();
  const s = createStore({ now: c.now });
  for (let i = 0; i < PAIR_FAIL_LIMIT; i++) s.pair("0000", "ip1");
  assert.equal(s.isPairBlocked("ip1"), true);
  assert.equal(s.isPairBlocked("ip2"), false);
  c.advance(PAIR_FAIL_WINDOW_MS);
  assert.equal(s.isPairBlocked("ip1"), false);
});

test("プログラムの流れ：waiting → sent → running → done", () => {
  const s = createStore();
  const id = s.submitProgram("a", { version: 1, program: [] });
  assert.equal(s.status("a").state, "waiting");
  const pending = s.takePending();
  assert.deepEqual(pending, [{ id, player: "a", program: { version: 1, program: [] } }]);
  assert.equal(s.status("a").state, "sent");
  assert.deepEqual(s.takePending(), []);
  assert.equal(s.report(id, "running"), "ok");
  assert.equal(s.report(id, "done"), "ok");
  assert.equal(s.status("a").state, "done");
});

test("渡す前のプログラムは新しいもので置き換える", () => {
  const s = createStore();
  s.submitProgram("a", { version: 1, program: [1] });
  const id2 = s.submitProgram("a", { version: 1, program: [2] });
  const pending = s.takePending();
  assert.equal(pending.length, 1);
  assert.equal(pending[0].id, id2);
});

test("状態の報告を確かめる", () => {
  const s = createStore();
  const id = s.submitProgram("a", { version: 1, program: [] });
  assert.equal(s.report(id, "waiting"), "invalid");
  assert.equal(s.report(id, "error", "x".repeat(201)), "invalid");
  assert.equal(s.report("nope", "done"), "not_found");
  assert.equal(s.report(id, "error", "ここには置けません"), "ok");
  assert.equal(s.status("a").message, "ここには置けません");
});
