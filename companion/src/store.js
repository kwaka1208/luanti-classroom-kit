// companion のデータ（メモリ上。再起動で消えてよい）
// 仕様：docs/lck_blocks-spec.md の「companion の API」
import { randomBytes, randomInt } from "node:crypto";

export const PAIR_CODE_TTL_MS = 10 * 60 * 1000;
export const SESSION_TTL_MS = 12 * 60 * 60 * 1000;
export const PAIR_FAIL_LIMIT = 10;
export const PAIR_FAIL_WINDOW_MS = 60 * 1000;

const PLAYER_RE = /^[A-Za-z0-9_-]{1,20}$/;
const REPORTABLE_STATES = new Set(["running", "done", "error", "stopped"]);
const MESSAGE_MAX = 200;

export function isValidPlayer(name) {
  return typeof name === "string" && PLAYER_RE.test(name);
}

export function createStore({ now = () => Date.now() } = {}) {
  const codes = new Map();        // code -> { player, expires }
  const codeByPlayer = new Map(); // player -> code
  const sessions = new Map();     // token -> { player, expires }
  const tokenByPlayer = new Map(); // player -> token
  const programs = new Map();     // id -> { id, player, program, state, message, updated }
  const latestByPlayer = new Map(); // player -> id
  const pairFailures = new Map(); // 接続元 -> [失敗した時刻]

  function sweep() {
    const t = now();
    for (const [code, c] of codes) {
      if (c.expires <= t) {
        codes.delete(code);
        if (codeByPlayer.get(c.player) === code) codeByPlayer.delete(c.player);
      }
    }
    for (const [token, s] of sessions) {
      if (s.expires <= t) {
        sessions.delete(token);
        if (tokenByPlayer.get(s.player) === token) tokenByPlayer.delete(s.player);
      }
    }
    for (const [key, list] of pairFailures) {
      const recent = list.filter((x) => x > t - PAIR_FAIL_WINDOW_MS);
      if (recent.length) pairFailures.set(key, recent);
      else pairFailures.delete(key);
    }
  }

  function issueCode(player) {
    sweep();
    if (codes.size >= 9000) throw new Error("ペアリングコードが足りません");
    const old = codeByPlayer.get(player);
    if (old) codes.delete(old);
    let code;
    do {
      code = String(randomInt(0, 10000)).padStart(4, "0");
    } while (codes.has(code));
    codes.set(code, { player, expires: now() + PAIR_CODE_TTL_MS });
    codeByPlayer.set(player, code);
    return { code, expires_in: PAIR_CODE_TTL_MS / 1000 };
  }

  function isPairBlocked(source) {
    sweep();
    return (pairFailures.get(source)?.length ?? 0) >= PAIR_FAIL_LIMIT;
  }

  // 成功したら { token, player }、失敗したら null
  function pair(code, source) {
    sweep();
    const c = typeof code === "string" ? codes.get(code) : undefined;
    if (!c) {
      const list = pairFailures.get(source) ?? [];
      list.push(now());
      pairFailures.set(source, list);
      return null;
    }
    codes.delete(code);
    codeByPlayer.delete(c.player);
    const oldToken = tokenByPlayer.get(c.player);
    if (oldToken) sessions.delete(oldToken);
    const token = randomBytes(32).toString("base64url");
    sessions.set(token, { player: c.player, expires: now() + SESSION_TTL_MS });
    tokenByPlayer.set(c.player, token);
    return { token, player: c.player };
  }

  function playerForToken(token) {
    sweep();
    return sessions.get(token)?.player ?? null;
  }

  function submitProgram(player, program) {
    const prevId = latestByPlayer.get(player);
    if (prevId) {
      const prev = programs.get(prevId);
      // まだ lck_blocks に渡していないものは置き換える。渡したものは lck_blocks が止める
      if (prev && prev.state === "waiting") programs.delete(prevId);
    }
    const id = randomBytes(12).toString("base64url");
    programs.set(id, { id, player, program, state: "waiting", message: "", updated: now() });
    latestByPlayer.set(player, id);
    // 生徒 1 人につき、最新のもの以外は覚えておかなくてよい
    for (const [pid, p] of programs) {
      if (p.player === player && pid !== id) programs.delete(pid);
    }
    return id;
  }

  function status(player) {
    const p = programs.get(latestByPlayer.get(player));
    if (!p) return null;
    return { id: p.id, state: p.state, message: p.message, updated_at: new Date(p.updated).toISOString() };
  }

  function takePending() {
    const out = [];
    for (const p of programs.values()) {
      if (p.state === "waiting") {
        p.state = "sent";
        p.updated = now();
        out.push({ id: p.id, player: p.player, program: p.program });
      }
    }
    return out;
  }

  // 戻り値："ok" / "not_found" / "invalid"
  function report(id, state, message = "") {
    if (!REPORTABLE_STATES.has(state) || typeof message !== "string" || message.length > MESSAGE_MAX) {
      return "invalid";
    }
    const p = typeof id === "string" ? programs.get(id) : undefined;
    if (!p) return "not_found";
    p.state = state;
    p.message = message;
    p.updated = now();
    return "ok";
  }

  return { issueCode, isPairBlocked, pair, playerForToken, submitProgram, status, takePending, report };
}
