# サーバーを用意して、生徒が入れるようにする（教員・管理する人向け）

この手引きでは、Docker 版でサーバーを起動し、名簿を入れて、生徒に接続先を伝えるところまでを説明します。目安は 30 分です。

> **開発中のお知らせ**：土台のゲーム（ブロックや道具をそろえる部分）はまだ決まっていません（[比較表](../base-game-comparison.md)）。今の版で起動すると、ブロックのない空の世界になります。名簿で入れること、教員の権限で Classroom と区画（areas）が使えることは、今の版でも確かめられます。

## 全体の流れ

1. サーバーにする PC を用意する（15 分）
2. 設定と名簿を作る（10 分）
3. 起動して、生徒に接続先を伝える（5 分）

## 1. サーバーにする PC を用意する

### 必要なもの

| もの | 内容 |
|---|---|
| サーバーにする PC | Linux の PC、または Raspberry Pi 5（64 ビットの OS）。生徒の端末と同じ校内 LAN につなぐ |
| Docker | Docker Engine と Docker Compose。入れ方は [Docker の公式の手順](https://docs.docker.com/engine/install/) を見てください |
| インターネット | 最初の組み立て（`docker compose up` の 1 回目）のときだけ使います。そのあとは、校内 LAN だけで動きます |

### キットを置く

サーバーにする PC で、このリポジトリを置きます（`git clone` か、GitHub の「Download ZIP」を展開）。以下、置いた場所を `luanti-classroom-kit/` とします。

## 2. 設定と名簿を作る

### 初回の準備

```bash
cd luanti-classroom-kit/dist/docker
```

```bash
./setup.sh
```

次のものが作られます。すでにあるものは上書きしません。

| 作られるもの | 内容 |
|---|---|
| `data/world/` | ワールド（建てたもの、アカウント）が入るフォルダ |
| `config/minetest.conf` | サーバーの設定 |
| `.env` | サーバーをいまのユーザーの権限で動かすための設定 |

### 設定を確かめる

`config/minetest.conf` を開いて、「★」の付いた項目を確かめます。

- **`name`**：管理者のログイン名。この名前は、名簿になくても入れて、すべての権限を持ちます。生徒に教えない名前にしてください
- 授業に合わせて、`creative_mode`（ブロックを好きなだけ使える）や `enable_damage`（体力が減る）を選びます。既定では、クリエイティブで、体力は減りません

### 名簿を作る

`data/world/roster.csv` を作ります。書き方は [名簿の作り方](roster.md) を見てください。ひな形が `data/world/roster.csv.example` にあります。

```csv
name,password,role,group
t-sato,,teacher,
s3a-01,,student,3-A
s3a-02,,student,3-A
```

- `name` には本名を使わず、ログイン用の ID にします
- `password` を空にすると、起動したときに自動で作られます

## 3. 起動して、生徒に接続先を伝える

### 起動する

```bash
docker compose up -d
```

1 回目は組み立てに数分かかります。様子は次のコマンドで見られます（`Ctrl+C` で見るのをやめます。サーバーは止まりません）。

```bash
docker compose logs -f
```

`Server for gameid="lck" listening on 0.0.0.0:30000` と出れば起動しています。名簿を読み込むと、`[lck_accounts] roster.csv: 〇 人` と出ます。読めない行があれば、ここに「〇行目：…」と出ます。

### パスワードを配る

自動で作ったパスワードは `data/world/roster.out.csv` に書き出されます。印刷して生徒に配ります。配り終えたら、印刷物とファイルの扱いに気をつけてください。

### 接続先を調べる

サーバーの PC の IP アドレスを調べます。

```bash
hostname -I
```

最初に出てくる `192.168.…` や `10.…` のようなものが、校内 LAN での IP アドレスです。サーバーの PC にファイアウォールがある場合は、**UDP の 30000 番**を開けてください（例：`sudo ufw allow 30000/udp`）。

### 生徒に伝えること

| 項目 | 内容 |
|---|---|
| アプリ | 公式の **Luanti**（5.18 系をおすすめします） |
| アドレス | 上で調べた IP アドレス |
| ポート | `30000` |
| 名前とパスワード | 名簿の `name` と、配ったパスワード |

生徒の端末では、Luanti を開いて「**ゲームに参加**」のタブで、「アドレス」「ポート」「名前」「パスワード」を入れて「**ログイン**」を押します。アカウントは名簿から作られているので、「登録」は押しません。

| 端末 | Luanti の入れ方 |
|---|---|
| Windows・Mac | [Luanti の公式サイト](https://www.luanti.org/downloads/) から |
| Chromebook | Google Play から（Android 版）。学校の管理コンソールでの許可が必要な場合があります（要実機確認） |

### 教員が最初にすること

1. 名簿で `teacher` にした名前で入る
2. `/lck_help` で、使えるコマンドの一覧を見る
3. `/classroom` で、生徒の管理画面を開く（全員を集める、チャットを止める、など）

## 毎日の操作

`luanti-classroom-kit/dist/docker` で実行します。

| したいこと | コマンド |
|---|---|
| 止める | `docker compose stop` |
| もう一度起動する | `docker compose start` |
| 様子を見る | `docker compose logs -f` |
| 名簿を変えたのを反映する | 教員がゲーム内で `/lck_roster_reload`（止めなくてよい） |
| ワールドを保存しておく | 止めてから `data/` フォルダをまるごとコピーする |

サーバーの PC を再起動したときは、Docker が自動でサーバーを起動し直します（`restart: unless-stopped`）。

## うまくいかないとき

| 症状 | 確かめること |
|---|---|
| 生徒が「名簿にない名前です」と出て入れない | 名前の打ち間違い。名簿に足したなら `/lck_roster_reload` |
| 生徒が「名簿が読み込まれていない」と出て入れない | `data/world/roster.csv` があるか。`docker compose logs` に読み込みのエラーがないか |
| 生徒の端末からつながらない | サーバーの PC と同じ LAN か。IP アドレスとポートが合っているか。ファイアウォールで UDP 30000 を開けたか |
| 1 回目の `docker compose up` で、ダウンロードに失敗する | 下の「プロキシがある場合」 |
| 名簿の文字が読めないと出る | Excel で「CSV UTF-8（コンマ区切り）」で保存し直す |

### プロキシがある場合

校内のネットワークに、通信を検査するプロキシがあって独自の証明書を使っている場合は、1 回目の組み立てで「証明書を確かめられません」と出ます。プロキシの CA 証明書（PEM 形式）を用意して、次のように組み立てます。

```bash
docker build -f Dockerfile -t luanti-classroom-kit:local \
  --build-arg HTTPS_PROXY=http://プロキシのアドレス:ポート \
  --secret id=extra_ca,src=/path/to/proxy-ca.pem ../..
```

組み立てたら、いつもどおり `docker compose up -d` で起動します。
