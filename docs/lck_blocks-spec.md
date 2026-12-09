# lck_blocks 仕様（ブロックプログラミング）

教育版マインクラフトの Code Builder（MakeCode のエージェント）に相当する機能です。v0.2 で作ります。

## 方針

- 生徒のプログラムは **命令の JSON** として扱う。Lua のコードを生成して実行することはしない
- サーバー側では、決められた命令だけを、1 ティックに決まった数ずつ実行する。無限ループや大きすぎる処理でサーバーが止まらないようにするため
- 命令は最初は少なく絞り、授業で必要になったものを足す

## 流れ

1. 生徒がゲーム内で `/code` を実行する。目の前にその生徒のロボットが出て、4 桁のペアリングコードが表示される（10 分で無効になる）。コードは `lck_blocks` の頼みで companion が作る
2. 生徒はブラウザで companion のエディタを開き、ペアリングコードを入力する。以後、そのブラウザはその生徒のロボットとつながる
3. 生徒がエディタで「実行」を押すと、エディタはプログラムを JSON にして companion へ送る
4. `lck_blocks` は数秒おきに companion へ新しいプログラムを問い合わせ、受け取ったらロボットに実行させる
5. 実行の状態（実行中・完了・エラー）を `lck_blocks` が companion へ返し、エディタに表示する

- プログラムは生徒 1 人につき 1 つだけ持つ。実行中に新しいプログラムを送ると、前のプログラムは止まり、新しいほうが動く

## プログラムの JSON

```json
{
  "version": 1,
  "program": [
    { "op": "repeat", "times": 4, "body": [
      { "op": "place", "item": "wool_red", "dir": "down" },
      { "op": "forward", "n": 3 },
      { "op": "turn", "dir": "right" }
    ]}
  ]
}
```

### v0.2 で用意する命令（案）

| op | 引数 | 動き |
|---|---|---|
| `forward` / `back` | `n` (1〜64) | 前・後ろへ n マス進む |
| `up` / `down` | `n` (1〜64) | 上・下へ n マス動く |
| `turn` | `dir`: `left` / `right` | 向きを変える |
| `place` | `item`, `dir`: `forward` / `down` / `up` | ブロックを置く |
| `dig` | `dir` | ブロックを壊す（保護された区画では失敗する） |
| `repeat` | `times` (1〜100), `body` | 繰り返す |
| `if_block` | `dir`, `item`, `then`, `else` | 前などにあるブロックで分岐する |
| `set_var` / `change_var` | `name`, `value` | 変数（数値のみ） |
| `say` | `text` (40 文字まで) | ロボットの頭上に文字を出す |
| `wait` | `sec` (0.1〜5) | 待つ |

- `item` には、授業で使ってよいブロックの **短い名前** を指定する。短い名前と実際のノード名の対応表は `lck_blocks` に持たせる。土台のゲームが変わっても、表を直すだけで済むようにするため
- 数値の範囲は JSON を受け取ったときに検査する。範囲外のものは実行せず、エラーとして返す

## 制限

- 1 回のプログラムで実行する命令は 5,000 個まで
- 1 ティックで実行する命令はロボット 1 台につき 1 個まで（動きが目で追える速さにする）
- ロボットが動ける範囲は、スタート地点から半径 64 マスまで。教員が設定で変えられる
- 保護された区画（areas）では、持ち主として許可された生徒のロボットしか置いたり壊したりできない
- 置けるブロックは許可リスト方式にする。TNT・溶岩・火などは最初から許可しない

## companion の API

companion は校内 LAN 内で動かす前提です。外から入れる形では公開しません。

| メソッドとパス | 呼ぶ側 | 内容 |
|---|---|---|
| `POST /api/pair` | エディタ | ペアリングコードを送り、セッショントークンを受け取る |
| `POST /api/programs` | エディタ | プログラムを送る |
| `GET /api/status` | エディタ | 最後に送ったプログラムの状態を取得する |
| `POST /api/server/pairing` | `lck_blocks` | 生徒のペアリングコードを発行してもらう |
| `GET /api/server/pending` | `lck_blocks` | 実行待ちのプログラムを受け取る |
| `POST /api/server/status` | `lck_blocks` | 実行の状態を返す |
| `GET /healthz` | 監視・Docker | 動いているかの確認（`{"ok":true}`） |

### 共通

- 送る本文は JSON（`Content-Type: application/json`）。それ以外は 415 で断る。本文の大きさは、エディタから 64 KiB、`lck_blocks` から 16 KiB まで（超えたら 413）
- エラーは `{"error": "<コード>", "message": "<日本語の説明>"}` の形で返す。`message` はエディタにそのまま表示してよい文にする
- 認証は `Authorization: Bearer <トークン>` ヘッダーで行う
  - エディタ：`/api/pair` で受け取ったセッショントークン
  - `lck_blocks`：共有シークレット。サーバーの設定 `lck_blocks.secret` と、companion の環境変数 `LCK_COMPANION_SECRET` に同じ値を書く。companion はシークレットが未設定か 16 文字より短いと起動しない
- companion のデータはメモリ上に置く（再起動で消えてよい。生徒はもう一度 `/code` からやり直す）。保存が必要になったら SQLite を検討する
- エディタの画面と API は同じ場所から配る。CORS は許可しない

### ペアリング

`POST /api/server/pairing`（`lck_blocks` → companion）

```json
{ "player": "s3a-01" }
```

→ `200 {"code": "4821", "expires_in": 600}`

- コードは 4 桁の数字。使われていないものを companion が作る。10 分で無効になり、1 回使うと無効になる
- 同じ生徒に新しいコードを出すと、その生徒の前のコードは無効になる
- `player` はログイン ID（名簿の `name`）。1〜20 文字の英数字・`-`・`_`（Luanti の名前の規則）

`POST /api/pair`（エディタ → companion）

```json
{ "code": "4821" }
```

→ `200 {"token": "<ランダムな文字列>", "player": "s3a-01"}`

- 正しくないコードは 400（`invalid_code`）。4 桁は総当たりしやすいので、同じ接続元からの失敗は 1 分に 10 回までにし、超えたら 429（`too_many_attempts`）で断る
- 同じ生徒がペアリングし直すと、その生徒の前のトークンは無効になる（つながるブラウザは 1 つだけ）
- トークンは 12 時間で無効になる。エディタはトークンを `sessionStorage` に置く（共用の端末で次の人に残らないようにするため）

### プログラムの送信と状態

`POST /api/programs`（エディタ → companion）

本文は上の「プログラムの JSON」。→ `200 {"id": "<プログラムの ID>"}`

- companion が確かめるのは形だけ（`version` が 1、`program` が配列）。命令や数値の範囲は `lck_blocks` が受け取ったときに確かめる（実行する側で確かめるのを正とする）
- まだ `lck_blocks` に渡していない前のプログラムは、新しいもので置き換える

`GET /api/status`（エディタ → companion）

→ `200 {"player": "s3a-01", "program": {"id": "…", "state": "running", "message": "", "updated_at": "…"}}`（まだ送っていなければ `"program": null`）

| state | 意味 |
|---|---|
| `waiting` | companion が受け取り、`lck_blocks` が取りに来るのを待っている |
| `sent` | `lck_blocks` に渡した |
| `running` | ロボットが実行している |
| `done` | 最後まで実行した |
| `error` | 実行できなかった、または途中で止まった（理由は `message`） |
| `stopped` | 新しいプログラムが来た、または教員が止めた |

`GET /api/server/pending`（`lck_blocks` → companion）

→ `200 {"programs": [{"id": "…", "player": "s3a-01", "program": {…}}]}`

- 渡したプログラムは `sent` になり、次からは返さない。`lck_blocks` は 2 秒おきに問い合わせる

`POST /api/server/status`（`lck_blocks` → companion）

```json
{ "id": "…", "state": "error", "message": "ここには置けません" }
```

→ `200 {"ok": true}`

- `state` は `running`・`done`・`error`・`stopped` のどれか。`message` は 200 文字まで
- 知らない `id` は 404

### companion の設定（環境変数）

| 名前 | 既定値 | 内容 |
|---|---|---|
| `LCK_COMPANION_SECRET` | （なし・必須） | `lck_blocks` との共有シークレット。16 文字以上 |
| `LCK_COMPANION_PORT` | `30080` | 待ち受けるポート（TCP） |
| `LCK_COMPANION_HOST` | `0.0.0.0` | 待ち受けるアドレス |

## 将来の発展

- 同じ JSON から「Lua で書くとこうなる」という表示を出し、ブロックからテキストのプログラミングへ移る教材にする
- 教員がお題（スタート地点、ゴール、使える命令）を配る「課題モード」
