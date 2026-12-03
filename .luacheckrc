-- luacheck の設定（https://luacheck.readthedocs.io/）
-- Luanti の MOD は LuaJIT（Lua 5.1 互換）で動く。API は core.* を使い、
-- 古い minetest.* は使わない（下の read_globals に入れないので、使うと警告になる）。

std = "luajit"
max_line_length = 120

-- 取り込んだ外部の MOD と、組み立て用の一時フォルダは対象外
exclude_files = {
	"game/lck/mods/_vendor/",
	".deps-cache/",
	"node_modules/",
}

read_globals = {
	-- Luanti のエンジン
	"core",
	"vector",
	"ItemStack",
	"VoxelArea",
	"VoxelManip",
	"AreaStore",
	"Settings",
	"PseudoRandom",
	"PcgRandom",
	"SecureRandom",
	"PerlinNoise",
	"PerlinNoiseMap",
	"Raycast",
	"dump",
	"dump2",

	-- Luanti が標準ライブラリに足している関数
	table = { fields = { "copy", "copy_with_metatables", "indexof", "keyof", "insert_all", "key_value_swap", "shuffle" } },
	string = { fields = { "split", "trim" } },
	math = { fields = { "hypot", "sign", "factorial", "round" } },

	-- 同梱する既存 MOD（optional_depends で使うもの）
	"areas",
	"classroom",
	"worldedit",
}

-- 自作 MOD は、自分の名前のグローバル 1 つだけを定義してよい
files["game/lck/mods/lck_core/"] = { globals = { "lck_core" } }
files["game/lck/mods/lck_accounts/"] = { globals = { "lck_accounts" }, read_globals = { "lck_core" } }
files["game/lck/mods/lck_blocks/"] = { globals = { "lck_blocks" }, read_globals = { "lck_core" } }
files["game/lck/mods/lck_submit/"] = { globals = { "lck_submit" }, read_globals = { "lck_core" } }

-- サーバー起動テスト（tests/server）
files["tests/server/"] = { read_globals = { "lck_core", "lck_accounts", "lck_blocks", "lck_submit" } }

-- テスト（busted）
files["**/spec/"] = { std = "+busted" }
