# luanti-classroom-kit のサーバーのイメージ（linux/amd64、linux/arm64）
# ビルドの場所はリポジトリのルート（compose.yaml の build.context）。
# イメージは deps.lock.json の engine.docker_image・build_images.python と同じにする
# （python3 tools/fetch-deps --check で確かめる）。

ARG LUANTI_IMAGE=ghcr.io/luanti-org/luanti:5.18.1@sha256:266628af3ba1ddc0a5ed0fab9b3790ab1f80881f999531efd97166a7417de028
ARG PYTHON_IMAGE=python:3.13-alpine@sha256:9ef1a599f863231c3d91e941389bfdc4a2d6070557243d54df1a4e57015b960e

# 1. deps.lock.json の版の外部 MOD を取り込む
FROM ${PYTHON_IMAGE} AS deps
WORKDIR /src
COPY deps.lock.json ./
COPY tools/fetch-deps tools/
COPY patches patches
COPY game/lck game/lck
# 校内のプロキシが独自の証明書を使うときは、その CA 証明書を secret「extra_ca」で渡す
# （docs/guide/setup.md の「プロキシがある場合」）。渡さなければ何もしない
RUN --mount=type=secret,id=extra_ca,required=false \
	if [ -s /run/secrets/extra_ca ]; then \
		cat /etc/ssl/certs/ca-certificates.crt /run/secrets/extra_ca > /tmp/ca.pem; \
		export SSL_CERT_FILE=/tmp/ca.pem; \
	fi; \
	python3 tools/fetch-deps && python3 tools/fetch-deps --check

# 2. 公式の Luanti サーバーに、授業用ゲームを入れる
FROM ${LUANTI_IMAGE}
COPY --from=deps /src/game/lck /usr/local/share/luanti/games/lck
# データ（ワールド）は /data に置く。HOME も /data にして、実行するユーザーを
# compose.yaml の user で変えられるようにする（ホストのフォルダに書けるように）
ENV HOME=/data
WORKDIR /data
EXPOSE 30000/udp
ENTRYPOINT ["/usr/local/bin/luantiserver"]
CMD ["--config", "/etc/minetest/minetest.conf", "--world", "/data/world", "--gameid", "lck"]
