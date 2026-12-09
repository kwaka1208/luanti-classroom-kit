// エディタの画面（ペアリングと状態の表示）。ブロックのエディタは次の段階で足す
const TOKEN_KEY = "lck.token";
const PLAYER_KEY = "lck.player";
const STATUS_INTERVAL_MS = 2000;

const STATE_TEXT = {
  waiting: "ロボットに送っています…",
  sent: "ロボットが受け取りました",
  running: "実行中",
  done: "おわりました",
  error: "止まりました",
  stopped: "止めました",
};

const $ = (id) => document.getElementById(id);
let statusTimer = null;

async function api(method, path, body) {
  const headers = {};
  const token = sessionStorage.getItem(TOKEN_KEY);
  if (token) headers.Authorization = `Bearer ${token}`;
  if (body !== undefined) headers["Content-Type"] = "application/json";
  let res;
  try {
    res = await fetch(path, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
  } catch {
    return { ok: false, status: 0, data: { message: "サーバーにつながりません。先生に知らせてください" } };
  }
  const data = await res.json().catch(() => ({}));
  if (res.status === 401 && path !== "/api/pair") forget();
  return { ok: res.ok, status: res.status, data };
}

function forget() {
  sessionStorage.removeItem(TOKEN_KEY);
  sessionStorage.removeItem(PLAYER_KEY);
  show();
}

function show() {
  const player = sessionStorage.getItem(PLAYER_KEY);
  const paired = Boolean(sessionStorage.getItem(TOKEN_KEY) && player);
  $("pair-view").hidden = paired;
  $("editor-view").hidden = !paired;
  $("who").hidden = !paired;
  $("who").textContent = paired ? `${player} のロボット` : "";
  clearInterval(statusTimer);
  statusTimer = null;
  if (paired) {
    refreshStatus();
    statusTimer = setInterval(refreshStatus, STATUS_INTERVAL_MS);
  } else {
    $("code").focus();
  }
}

async function refreshStatus() {
  const r = await api("GET", "/api/status");
  if (!r.ok) return;
  const p = r.data.program;
  if (!p) {
    $("status").textContent = "";
    return;
  }
  const text = STATE_TEXT[p.state] ?? p.state;
  $("status").textContent = p.message ? `${text}：${p.message}` : text;
}

$("pair-form").addEventListener("submit", async (ev) => {
  ev.preventDefault();
  $("pair-error").textContent = "";
  const code = $("code").value.trim();
  const r = await api("POST", "/api/pair", { code });
  if (!r.ok) {
    $("pair-error").textContent = r.data.message ?? "つなげませんでした";
    return;
  }
  sessionStorage.setItem(TOKEN_KEY, r.data.token);
  sessionStorage.setItem(PLAYER_KEY, r.data.player);
  $("code").value = "";
  show();
});

show();
