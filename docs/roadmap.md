# ロードマップ

上から順に進めます。終わったタスクはチェックを付けます。「要実機確認」は、オーナー（わか）が実際の端末で確かめる項目です。

## v0.1：サーバーが立ち、名簿の生徒だけが入れる

完了条件：`docker compose up` でサーバーが起動し、名簿 CSV の生徒が Windows・Mac・Chromebook から接続して、建築できる。教員の権限で Classroom と areas が使える。

- [x] 最新の Luanti 安定版を確認し、`docs/decisions.md` に対象バージョンを記録する
- [x] 土台のゲームの比較表を作る（Mineclonia と VoxeLibre。下の観点で）→ オーナーに判断を求める（[比較表](base-game-comparison.md)。2026-12-09 に Mineclonia に決定）
  - Android（Chromebook）での軽さ、ライセンス、更新の頻度、子ども向けにしたときに外す要素の多さ、同梱する MOD との相性
- [x] リポジトリの土台：`.luacheckrc`、`.editorconfig`、CI（luacheck）
- [x] `deps.lock.json` の形式を決め、`tools/fetch-deps` を作る（[deps-lock.md](deps-lock.md)）
- [x] `game/lck` の `game.conf` と `lck_core`（権限プリセット、`/lck_help`、授業向けの既定値）。土台の Mineclonia を組み込み済み
- [x] `lck_accounts`（名簿の読み込み、パスワードの自動作成、名簿にない人を断る）
- [x] `config/` にサーバー設定のひな形（`config/minetest.conf.example`）
- [x] `dist/docker`：Luanti サーバーの Docker 構成（amd64 / arm64）。amd64 はビルドと起動を確認済み
- [x] 教員向けの手引き `docs/guide/setup.md`（起動 → 名簿 → 接続先を伝える）。名簿の書き方は `docs/guide/roster.md`
- [ ] 要実機確認：Windows・Mac・Chromebook から接続できる
- [ ] 要実機確認：Mac で公式版を開くとき、Gatekeeper の警告で止まらないか。止まる場合の手順
- [ ] 要実機確認：各端末で、日本語入力（IME）でチャットできるか
- [ ] 要実機確認：Chromebook の管理コンソールで Luanti のアプリを許可する手順
- [ ] 要実機確認：Raspberry Pi 5（arm64）で `dist/docker` の `./setup.sh` → `docker compose up -d` で起動する
- [ ] 要実機確認：40 人が同時に入ったときの負荷（Raspberry Pi 5 と PC サーバー）

## v0.2：ブロックプログラミング

完了条件：生徒が `/code` でロボットを出し、ブラウザの Blockly でプログラムを組んで動かせる。

- [x] companion の土台（Node.js、エディタの配信、API）。API の細部は [lck_blocks-spec.md](lck_blocks-spec.md) に書き足した
- [ ] Blockly のブロック定義と、JSON への変換
- [ ] `lck_blocks`：ロボット、ペアリング、JSON の検査、命令の実行、状態の報告
- [ ] 制限（命令数、範囲、許可ブロック、保護区画）
- [ ] `dist/docker` に companion を追加する
- [ ] 要実機確認：Chromebook で Luanti とブラウザを並べて使えるか

## v0.3：提出・教材・Windows 版

- [ ] `lck_submit`（`/submit`、`/submissions`）
- [ ] 同梱 MOD の日本語訳（`patches/locale/`）
- [ ] 配布用ワールド 2 本と授業案（`worlds/`、`docs/lessons/`）
- [ ] 更新チェックの GitHub Actions（Luanti 本体と ContentDB）
- [ ] `dist/windows`：Windows Server 向けの zip とサービス登録スクリプト
