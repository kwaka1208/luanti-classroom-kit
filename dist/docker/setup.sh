#!/bin/sh
# 初回の準備：data/world（ワールド）、config/minetest.conf（設定）、.env（実行するユーザー）を作る。
# すでにあるファイルは上書きしない。
set -eu
cd "$(dirname "$0")"

mkdir -p data/world

if [ ! -f config/minetest.conf ]; then
	cp ../../config/minetest.conf.example config/minetest.conf
	echo "config/minetest.conf を作りました。「★」の項目（管理者の name など）を確かめてください。"
fi

if [ ! -f data/world/roster.csv ]; then
	cp ../../admin/roster.example.csv data/world/roster.csv.example
	echo "名簿のひな形を data/world/roster.csv.example に置きました。roster.csv という名前で作ってください。"
fi

if [ ! -f .env ]; then
	printf 'LCK_UID=%s\nLCK_GID=%s\n' "$(id -u)" "$(id -g)" > .env
	echo ".env を作りました（サーバーを $(id -un) の権限で動かします）。"
fi

echo "準備ができました。docker compose up -d で起動します。"
