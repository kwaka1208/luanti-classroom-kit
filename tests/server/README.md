# サーバー起動テスト

`tools/test-server` が、`deps.lock.json` の Docker イメージで Luanti サーバーを起動し、
`lck_test` の MOD でチェックを走らせて結果を返します。

```bash
python3 tools/fetch-deps
tools/test-server
```

- 土台のゲームがなくても動くよう、溶岩のテストでは `lck_test` が自分で溶岩のノードを登録します
- チェックを足すときは `lck_test/init.lua` の `tests` に関数を足します
