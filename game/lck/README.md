# 授業用ゲーム（lck）

luanti-classroom-kit の授業用ゲームです。土台の [Mineclonia](https://content.luanti.org/packages/ryvnf/mineclonia/) の MOD に、授業で使う MOD（`lck_*`、classroom、areas）と設定を加えています。

- 外部の MOD（`mods/_vendor/`）は git に入れません。`python3 tools/fetch-deps` で `deps.lock.json` の版を取り込みます
- このファイルはゲームのルートに必要です（Mineclonia が版の表示のために、ゲームのルートの README.md を読むため。ないと起動時にエラーになります）
