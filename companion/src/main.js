// companion を起動する。設定は環境変数（docs/lck_blocks-spec.md の「companion の設定」）
import { createCompanion } from "./server.js";

const secret = process.env.LCK_COMPANION_SECRET ?? "";
const port = Number(process.env.LCK_COMPANION_PORT ?? 30080);
const host = process.env.LCK_COMPANION_HOST ?? "0.0.0.0";

let server;
try {
  server = createCompanion({ secret });
} catch (e) {
  console.error(`起動できません：${e.message}（環境変数 LCK_COMPANION_SECRET）`);
  process.exit(1);
}

if (!Number.isInteger(port) || port < 1 || port > 65535) {
  console.error("起動できません：LCK_COMPANION_PORT が正しくありません");
  process.exit(1);
}

server.listen(port, host, () => {
  console.log(`companion: ${host}:${port} で待ち受けています`);
});

function shutdown() {
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(0), 5000).unref();
}
process.on("SIGTERM", shutdown);
process.on("SIGINT", shutdown);
