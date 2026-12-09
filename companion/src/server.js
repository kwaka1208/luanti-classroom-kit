// companion の HTTP サーバー
// 仕様：docs/lck_blocks-spec.md の「companion の API」
import { createServer } from "node:http";
import { readFile } from "node:fs/promises";
import { timingSafeEqual, createHash } from "node:crypto";
import { extname, join, normalize, sep } from "node:path";
import { fileURLToPath } from "node:url";
import { createStore, isValidPlayer } from "./store.js";

export const EDITOR_BODY_LIMIT = 64 * 1024;
export const SERVER_BODY_LIMIT = 16 * 1024;
export const SECRET_MIN_LENGTH = 16;

const DEFAULT_PUBLIC_DIR = fileURLToPath(new URL("../public/", import.meta.url));

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".ico": "image/x-icon",
};

const SECURITY_HEADERS = {
  "X-Content-Type-Options": "nosniff",
  "Referrer-Policy": "no-referrer",
  "X-Frame-Options": "DENY",
  "Content-Security-Policy":
    "default-src 'self'; img-src 'self' data:; style-src 'self' 'unsafe-inline'; frame-ancestors 'none'; base-uri 'none'; form-action 'self'",
};

class HttpError extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

function sendJson(res, status, body) {
  const data = JSON.stringify(body);
  res.writeHead(status, {
    ...SECURITY_HEADERS,
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store",
  });
  res.end(data);
}

function digest(s) {
  return createHash("sha256").update(s, "utf8").digest();
}

function bearer(req) {
  const h = req.headers.authorization;
  if (typeof h !== "string" || !h.startsWith("Bearer ")) return null;
  return h.slice(7).trim() || null;
}

async function readJson(req, limit) {
  const type = (req.headers["content-type"] ?? "").split(";")[0].trim().toLowerCase();
  if (type !== "application/json") {
    throw new HttpError(415, "unsupported_media_type", "JSON で送ってください");
  }
  const declared = Number(req.headers["content-length"]);
  if (Number.isFinite(declared) && declared > limit) {
    throw new HttpError(413, "too_large", "プログラムが大きすぎます");
  }
  const chunks = [];
  let size = 0;
  for await (const chunk of req) {
    size += chunk.length;
    if (size > limit) throw new HttpError(413, "too_large", "プログラムが大きすぎます");
    chunks.push(chunk);
  }
  try {
    return JSON.parse(Buffer.concat(chunks).toString("utf8"));
  } catch {
    throw new HttpError(400, "invalid_json", "送られたデータを読めませんでした");
  }
}

function isPlainObject(v) {
  return typeof v === "object" && v !== null && !Array.isArray(v);
}

export function createCompanion({ secret, publicDir = DEFAULT_PUBLIC_DIR, store = createStore() } = {}) {
  if (typeof secret !== "string" || secret.length < SECRET_MIN_LENGTH) {
    throw new Error(`共有シークレットは ${SECRET_MIN_LENGTH} 文字以上にしてください`);
  }
  const secretDigest = digest(secret);
  const root = normalize(publicDir.endsWith(sep) ? publicDir : publicDir + sep);

  function requireServer(req) {
    const token = bearer(req);
    if (!token || !timingSafeEqual(digest(token), secretDigest)) {
      throw new HttpError(401, "unauthorized", "認証に失敗しました");
    }
  }

  function requirePlayer(req) {
    const token = bearer(req);
    const player = token ? store.playerForToken(token) : null;
    if (!player) {
      throw new HttpError(401, "not_paired", "ロボットとつながっていません。ゲームで /code を実行して、ペアリングコードを入れ直してください");
    }
    return player;
  }

  const routes = {
    "GET /healthz": async () => [200, { ok: true }],

    "POST /api/pair": async (req) => {
      const source = req.socket.remoteAddress ?? "";
      if (store.isPairBlocked(source)) {
        throw new HttpError(429, "too_many_attempts", "まちがいが続いたので、1 分待ってからもう一度入れてください");
      }
      const body = await readJson(req, EDITOR_BODY_LIMIT);
      const code = isPlainObject(body) ? body.code : undefined;
      const result = typeof code === "string" && /^\d{4}$/.test(code) ? store.pair(code, source) : store.pair(null, source);
      if (!result) {
        throw new HttpError(400, "invalid_code", "ペアリングコードがちがうか、時間切れです。ゲームで /code を実行して、新しいコードを入れてください");
      }
      return [200, result];
    },

    "POST /api/programs": async (req) => {
      const player = requirePlayer(req);
      const body = await readJson(req, EDITOR_BODY_LIMIT);
      if (!isPlainObject(body) || body.version !== 1 || !Array.isArray(body.program)) {
        throw new HttpError(400, "invalid_program", "プログラムの形がちがいます");
      }
      return [200, { id: store.submitProgram(player, body) }];
    },

    "GET /api/status": async (req) => {
      const player = requirePlayer(req);
      return [200, { player, program: store.status(player) }];
    },

    "POST /api/server/pairing": async (req) => {
      requireServer(req);
      const body = await readJson(req, SERVER_BODY_LIMIT);
      const player = isPlainObject(body) ? body.player : undefined;
      if (!isValidPlayer(player)) {
        throw new HttpError(400, "invalid_player", "player が正しくありません");
      }
      return [200, store.issueCode(player)];
    },

    "GET /api/server/pending": async (req) => {
      requireServer(req);
      return [200, { programs: store.takePending() }];
    },

    "POST /api/server/status": async (req) => {
      requireServer(req);
      const body = await readJson(req, SERVER_BODY_LIMIT);
      if (!isPlainObject(body)) throw new HttpError(400, "invalid_status", "状態の形がちがいます");
      const r = store.report(body.id, body.state, body.message ?? "");
      if (r === "invalid") throw new HttpError(400, "invalid_status", "状態の形がちがいます");
      if (r === "not_found") throw new HttpError(404, "not_found", "そのプログラムはありません");
      return [200, { ok: true }];
    },
  };

  async function serveStatic(req, res, pathname) {
    if (req.method !== "GET" && req.method !== "HEAD") {
      throw new HttpError(405, "method_not_allowed", "使えない方法です");
    }
    let rel;
    try {
      rel = decodeURIComponent(pathname);
    } catch {
      throw new HttpError(400, "bad_path", "場所が正しくありません");
    }
    if (rel.endsWith("/")) rel += "index.html";
    if (rel.includes("\0")) throw new HttpError(400, "bad_path", "場所が正しくありません");
    const file = normalize(join(root, rel));
    const type = MIME[extname(file).toLowerCase()];
    if (!file.startsWith(root) || !type) throw new HttpError(404, "not_found", "見つかりません");
    let data;
    try {
      data = await readFile(file);
    } catch {
      throw new HttpError(404, "not_found", "見つかりません");
    }
    res.writeHead(200, { ...SECURITY_HEADERS, "Content-Type": type, "Cache-Control": "no-cache" });
    res.end(req.method === "HEAD" ? undefined : data);
  }

  async function handle(req, res) {
    let pathname;
    try {
      pathname = new URL(req.url ?? "/", "http://localhost").pathname;
    } catch {
      pathname = "/";
    }
    const route = routes[`${req.method} ${pathname}`];
    try {
      if (route) {
        const [status, body] = await route(req);
        sendJson(res, status, body);
      } else if (pathname.startsWith("/api/")) {
        throw new HttpError(404, "not_found", "見つかりません");
      } else {
        await serveStatic(req, res, pathname);
      }
    } catch (e) {
      if (e instanceof HttpError) {
        sendJson(res, e.status, { error: e.code, message: e.message });
      } else {
        console.error(e);
        sendJson(res, 500, { error: "internal", message: "サーバーで問題が起きました" });
      }
      // 読み残した本文があれば捨てる
      req.resume();
    }
  }

  const server = createServer((req, res) => {
    handle(req, res);
  });
  server.headersTimeout = 10_000;
  server.requestTimeout = 15_000;
  return server;
}
