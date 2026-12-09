# luanti-classroom-kit

オープンソースのボクセルゲームエンジン [Luanti](https://www.luanti.org/)（旧 Minetest）を、学校の授業で使えるようにするためのサーバー側パッケージです。教育版マインクラフトの代わりとして使えることを目指しています。

> **状態：v0.1 の開発中**です。Docker でサーバーが起動し、名簿の人だけが入って建築できるところまでできています（土台のゲームは Mineclonia）。実際の端末からの接続は、これから確かめます。

## これは何か

Luanti は無料で軽く、自分のサーバーで動かせるので、授業でも使えます。ただし、教育版マインクラフトにある「授業のための機能」がそろっていません。このキットは、足りない部分を **サーバー側だけで** 補います。

- 生徒の端末には **公式の Luanti を入れるだけ** です。MOD やテクスチャは接続したときにサーバーから自動で配られます
- 対象の端末は Windows・Mac・Chromebook（Android 版）です。iPad は対象外です（公式の iOS 版がないため）

## 入れるもの（予定）

| 機能 | 内容 |
|---|---|
| 授業用ゲーム | 土台のゲーム（Mineclonia）に、授業で使う MOD と設定を同梱する |
| ブロックプログラミング | ブラウザの Blockly で組んだプログラムで、ゲーム内のロボットを動かす |
| 教員による管理 | 生徒の一括操作、範囲の保護、権限のプリセット |
| アカウント | 名簿 CSV からアカウントをまとめて作る。名簿にない人は入れない |
| 成果物の提出 | 生徒の建物を設計図ファイルとして保存し、教員が見られる |
| 教材 | 授業用のワールドと、日本語の授業案・手引き |
| 日本語化 | 同梱する MOD の日本語訳 |
| 更新管理 | エンジンと MOD のバージョンを固定し、更新やセキュリティ情報を自動でチェックする |
| 配布形態 | Docker 版（Linux・Raspberry Pi）、Windows 版 zip |

## ドキュメント

- [サーバーの用意（教員・管理する人向け）](docs/guide/setup.md)、[名簿の作り方](docs/guide/roster.md)
- [要件](docs/requirements.md)：なぜ作るのか、何を補うのか、対象と対象外
- [アーキテクチャ](docs/architecture.md)：全体の構成とコンポーネント
- [lck_blocks 仕様](docs/lck_blocks-spec.md)：ブロックプログラミングの命令と通信の仕様
- [ロードマップ](docs/roadmap.md)：v0.1〜v0.3 のタスクと完了条件
- [決定事項・未決事項](docs/decisions.md)
- [土台のゲームの比較](docs/base-game-comparison.md)
- [deps.lock.json と tools/fetch-deps](docs/deps-lock.md)

## ライセンス

- コード：[GPL-3.0-or-later](LICENSE)
- 文書・授業案（`docs/` など）：[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/deed.ja)
- `tools/fetch-deps` で取り込む土台のゲームと MOD は、それぞれのライセンスに従います（`deps.lock.json` に記録）

---

<a href="https://crssrds.jp/" target="_blank" rel="noopener noreferrer">© crossroads inc.</a>
