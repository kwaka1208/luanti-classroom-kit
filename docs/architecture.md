# アーキテクチャ

## 全体像

```
 生徒の端末（Windows / Mac / Chromebook）
 ┌───────────────────────┐   ┌────────────────────────┐
 │ 公式 Luanti クライアント │   │ ブラウザ（Blockly エディタ） │
 └──────────┬────────────┘   └───────────┬────────────┘
            │ Luanti プロトコル（UDP 30000）         │ HTTP（LAN 内）
            ▼                                      ▼
 ┌──────────────────────────────────┐   ┌──────────────────────┐
 │ Luanti サーバー                    │   │ companion（中継サーバー） │
 │  game: lck                        │◀──│  ・Blockly エディタを配信   │
 │   ├ 土台のゲームの MOD 群            │HTTP│  ・プログラム（JSON）を保管 │
 │   ├ 既存 MOD（classroom, areas …） │取得│                        │
 │   └ 自作 MOD（lck_*）               │   └──────────────────────┘
 └──────────────────────────────────┘
```

- クライアントは公式のまま。MOD・テクスチャ・翻訳は接続時にサーバーから配られる
- Luanti の MOD は HTTP サーバーになれないが、許可された MOD は外へ HTTP リクエストを出せる（`core.request_http_api()`、`secure.http_mods`）。そこで `lck_blocks` が companion に新しいプログラムがないかを取りに行く

## ディレクトリ構成（予定）

```
luanti-classroom-kit/
├─ game/lck/                 授業用ゲーム（Luanti の「ゲーム」1 つ）
│   ├─ game.conf
│   ├─ mods/
│   │   ├─ lck_accounts/     名簿によるアカウント作成と入場制限
│   │   ├─ lck_blocks/       ブロックプログラミングのロボット
│   │   ├─ lck_submit/       成果物の提出
│   │   └─ lck_core/         権限プリセット、日本語のヘルプ、共通処理
│   └─ (土台のゲームと既存 MOD は tools/fetch-deps で取り込む。git には入れない)
├─ deps.lock.json            土台のゲーム・既存 MOD・Luanti 本体のバージョンとハッシュ
├─ patches/locale/<mod>/     既存 MOD に足す日本語訳（*.ja.tr）
├─ companion/                Blockly エディタと中継 API
├─ admin/                    名簿 CSV のひな形、アカウント関連のスクリプト
├─ worlds/                   配布用ワールド（授業ごと）
├─ config/                   サーバー設定のひな形（*.example）
├─ tools/                    fetch-deps、更新チェックなどのスクリプト
├─ dist/                     Docker / Windows 版を組み立てる設定
└─ docs/                     設計・授業案・教員向けの手引き
```

## コンポーネント

### game/lck（授業用ゲーム）

- 土台のゲームの MOD 群を取り込み、そこに既存 MOD と自作 MOD を足して、1 つの Luanti ゲームにする
- 土台のゲームは **Mineclonia**（`docs/decisions.md`）。土台に依存する処理は `lck_core` の中に閉じ込め、差し替えやすくする
- 土台のゲームの `game.conf`（`first_mod` / `last_mod`）と `minetest.conf` は、別のゲームとして動かすと読まれないので、`game/lck/` の同じ名前のファイルに写す。Mineclonia はゲームのルートの `README.md` を読むので、`game/lck/README.md` を置く
- 同梱する既存 MOD は `classroom`（rubenwardy）と `areas` の 2 つ（`docs/decisions.md`）。`worldedit` と `teacher` は v0.1 では入れない

### lck_core

- 権限のプリセット：`student`（建てる・壊す・チャットのみ）と `teacher`（classroom、areas、kick など。worldedit を足したときはその権限も）
- `/lck_help`：日本語のコマンド一覧を表示する
- 授業向けの既定値：PvP なし、溶岩・火の広がりなし、などを設定で切り替えられるようにする

### lck_accounts

- サーバーの起動時に、ワールドのフォルダにある `roster.csv` を読み込み、アカウントを作る・権限を設定する
- `core.register_on_prejoinplayer` で、名簿にない名前の接続を断る
  - 5.18.1 のソースで、prejoin はアカウントを作る処理（`createAuth`）より前に呼ばれることを確かめた（[guide/roster.md](guide/roster.md) の「仕組み」）
- 名簿の形式（ヘッダーあり、UTF-8。詳しくは [guide/roster.md](guide/roster.md)）：

  ```csv
  name,password,role,group
  t-sato,,teacher,
  s3a-01,,student,3-A
  ```

  - `password` が空なら自動で作る。作ったパスワードは `roster.out.csv` に書き出し、教員が配る。このファイルはコミットしない
  - `group` は Classroom のグループにする（Classroom があるとき）
  - 教員のコマンド：`/lck_passwd <名前>`（パスワードを作り直す）、`/lck_roster_reload`（名簿を読み直す）
  - `name` には本名を使わない（ログイン ID にする）
- パスワードのハッシュは `core.get_password_hash(name, raw)` で作り、`core.get_auth_handler()` で登録する

### lck_blocks + companion

仕様は [lck_blocks-spec.md](lck_blocks-spec.md) にまとめています。要点は次のとおりです。

- Blockly → **命令の JSON** → companion で保管 → `lck_blocks` が取りに行く → ゲーム内のロボットが 1 命令ずつ実行する
- 生徒とロボットの対応づけは、ゲーム内の `/code` で表示される短いペアリングコードで行う
- companion は Node.js で作る（依存を少なくする）。Blockly は npm から入れて、エディタと一緒に配信する

### lck_submit

- 生徒が `/submit` を実行すると、自分が持っている区画（areas）の中、または教員が決めた範囲の中を、`core.create_schematic` で .mts として保存する
- 保存先：`<world>/lck_submit/<group>/<name>_<日時>.mts` と、同じ名前の `.json`（提出者、日時、範囲、コメント）
- 教員は `/submissions` で一覧を見て、確認用の場所に呼び出せる

### tools/ と更新管理

- `tools/fetch-deps`：`deps.lock.json` に従って、ContentDB から決められた版を取り込み、ハッシュを確かめ、`patches/locale` を重ねる（形式と使い方は [deps-lock.md](deps-lock.md)。Git からの取り込みは必要になったら足す）
- GitHub Actions（週 1 回）：Luanti のリリース（GitHub）と、ContentDB で固定している各パッケージの最新リリースを確認する。lock より新しいものやセキュリティ修正があれば Issue を立てる
- CI：`luacheck`、companion のテスト、サーバーを起動して自作 MOD の読み込みエラーがないかの確認

### dist/（配布形態）

- **Docker 版**：`docker compose up` で Luanti サーバーと companion が起動する。amd64 と arm64（Raspberry Pi）向け
- **Windows 版 zip**：公式の Windows 版 Luanti をサーバーとして動かし、companion と一緒にサービスとして登録するスクリプトを付ける
