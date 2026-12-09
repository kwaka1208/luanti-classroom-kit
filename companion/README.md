# companion（中継サーバー）

ブロックのエディタをブラウザへ配り、エディタと `lck_blocks` のあいだでプログラムを受け渡します。API と設定は [docs/lck_blocks-spec.md](../docs/lck_blocks-spec.md) の「companion の API」にあります。

校内 LAN の中で使います。外から入れる形で公開しないでください。

## 開発

Node.js 22 以上（CI と配布は 26 系）。いまは外部のパッケージを使っていません。

```bash
npm test
LCK_COMPANION_SECRET=16文字以上の文字列 npm start
```

`http://<サーバーのアドレス>:30080/` を開くとエディタが出ます。
