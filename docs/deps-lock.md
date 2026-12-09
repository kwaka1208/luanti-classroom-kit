# deps.lock.json と tools/fetch-deps

外部の MOD・土台のゲーム・Luanti 本体の版を `deps.lock.json` で固定し、`tools/fetch-deps` でその版だけを取り込みます。授業中に予期しない更新で壊れないようにするためです（`docs/decisions.md`）。

## 使い方

```bash
python3 tools/fetch-deps
```

- `deps.lock.json` に書かれた版を ContentDB から落とし、SHA-256 を確かめて `game/lck/mods/_vendor/` に展開します
- 落とした zip は `.deps-cache/` に残ります。2 回目からはネットにつながなくても組み立て直せます（`--offline`）
- 取り込み済みで版が同じものは飛ばします
- 最後に `patches/locale/<MOD 名>/*.tr` を、その MOD の `locale/` に重ねます

| オプション | 内容 |
|---|---|
| `--offline` | `.deps-cache/` にある zip だけを使う。ないとエラー |
| `--check` | 取り込み済みの内容が lock と合っているかだけを確かめる。ダウンロードしない |
| `pin AUTHOR/NAME RELEASE_ID` | lock に書く 1 件分の JSON を表示する（メンテナー用。下の「版を上げる手順」） |

Python 3.9 以上の標準ライブラリだけで動きます（Windows・Mac・Linux）。`_vendor/` と `.deps-cache/` は git に入れません。

## 形式（schema 1）

```json
{
  "schema": 1,
  "engine": {
    "name": "luanti",
    "version": "5.18.1",
    "git": "https://github.com/luanti-org/luanti.git",
    "commit": "<タグのコミット>",
    "docker_image": "ghcr.io/luanti-org/luanti:5.18.1@sha256:<digest>",
    "docker_platforms": ["linux/amd64", "linux/arm64"]
  },
  "vendor_dir": "game/lck/mods/_vendor",
  "packages": [
    {
      "name": "classroom",
      "kind": "mod",
      "version": "0.3.4",
      "license": "MIT",
      "media_license": "MIT",
      "source": {
        "type": "contentdb",
        "package": "rubenwardy/classroom",
        "release": 35452,
        "commit": "<上流のコミット>",
        "url": "https://cdn.content.luanti.org/uploads/<file>.zip",
        "sha256": "<zip の SHA-256>"
      },
      "dest": "game/lck/mods/_vendor/classroom"
    }
  ]
}
```

| キー | 内容 |
|---|---|
| `engine` | Luanti 本体。`fetch-deps` は取り込まない。`dist/docker` はここの `docker_image`（digest 付き）を使う |
| `vendor_dir` | 外部の MOD を置くフォルダ。`fetch-deps` がここに `modpack.conf` を書くので、Luanti はモッドパックとして読む |
| `packages[].kind` | `mod`、`modpack`、`game` のどれか |
| `packages[].source` | 今は `contentdb` だけ。`url` と `sha256` は ContentDB のリリースの API が返す値 |
| `packages[].dest` | 展開先。`vendor_dir` の中でなければエラー |
| `packages[].path` | （任意）zip の中の本体のフォルダ。省略すると自動で探す |

### `kind: game`（土台のゲーム）の扱い

- ゲームの `mods/` の中身だけを `dest` に展開し、`modpack.conf` を書きます。Mineclonia や VoxeLibre の `mods/CORE` のような入れ子のモッドパックも、そのまま読まれます
- `game.conf`・`minetest.conf`・`settingtypes.txt` は `.deps-cache/game-files/<name>/` に参照用として置きます。`first_mod` / `last_mod` は `game/lck/game.conf` に、`minetest.conf` の項目は `game/lck/minetest.conf` に手で写します。**土台のゲームの版を上げたら、この 2 つを見比べてください**

### `patches/locale/`

- `patches/locale/<MOD 名>/<textdomain>.ja.tr` のように置きます。`<MOD 名>` は `mod.conf` の `name` です（ゲームの中の MOD も探せます）
- MOD にもともと同じ名前の訳があるときは、`*.lck-orig` に退避して上書きし、パッチを消すと元に戻します
- 存在しない MOD 名のフォルダがあるとエラーにします（名前の書き間違いに気づくため）

## 版を上げる手順（メンテナー用）

「最新を取ってくる」処理は、わざと持たせていません。版は人が選びます。

1. ContentDB でリリースの一覧を見て、上げたいリリースの ID を選ぶ（例：`https://content.luanti.org/api/packages/ShadowNinja/areas/releases/`）
2. `python3 tools/fetch-deps pin ShadowNinja/areas <ID>` の出力で、`deps.lock.json` の該当部分を書き換える
3. `python3 tools/fetch-deps` で取り込み、サーバーを起動して確かめる
4. 変更点（リリースノート）をコミットメッセージに書いてコミットする
