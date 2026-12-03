-- lck_core：授業用ゲームの共通処理
-- ・権限のプリセット（生徒・教員）
-- ・/lck_help（日本語のコマンド一覧）
-- ・授業向けの既定値（溶岩が流れない など）
-- 土台のゲームに依存する処理は、このファイルの下の方（「土台のゲームとの接続」）にまとめる。

lck_core = {}

local S = core.get_translator("lck_core")
local storage = core.get_mod_storage()
lck_core.S = S

---------------------------------------------------------------------------
-- 権限のプリセット
---------------------------------------------------------------------------

-- 役割ごとの権限。登録されていない権限（その MOD を同梱していないとき）は付けない。
lck_core.roles = {
	-- 建てる・壊す・チャットのみ
	student = { "interact", "shout" },
	-- 生徒の管理（classroom）、区画の管理（areas）、移動、時刻、キック
	teacher = {
		"interact", "shout",
		"teacher",        -- classroom
		"areas",          -- areas
		"worldedit",      -- worldedit（同梱したとき）
		"fly", "fast", "noclip",
		"teleport", "bring",
		"settime",
		"kick",
		"basic_privs",    -- 生徒の interact・shout を /grant・/revoke できる
	},
}

lck_core.role_names = {
	student = S("生徒"),
	teacher = S("教員"),
}

function lck_core.is_role(role)
	return lck_core.roles[role] ~= nil
end

-- 役割の権限の表を返す（登録済みの権限だけ）
function lck_core.get_role_privs(role)
	local list = lck_core.roles[role]
	if not list then
		return nil
	end
	local privs = {}
	for _, priv in ipairs(list) do
		if core.registered_privileges[priv] then
			privs[priv] = true
		end
	end
	return privs
end

-- 役割を設定する。権限は役割のものに置き換える（足すのではない）。
-- 戻り値：成功したら true。失敗したら nil とエラーの文言。
function lck_core.set_role(name, role)
	local privs = lck_core.get_role_privs(role)
	if not privs then
		return nil, "unknown role: " .. tostring(role)
	end
	if not core.player_exists(name) then
		return nil, "player does not exist: " .. name
	end
	core.set_player_privs(name, privs)
	storage:set_string("role:" .. name, role)
	return true
end

-- 役割を返す。lck_core で設定していなければ nil。
function lck_core.get_role(name)
	local role = storage:get_string("role:" .. name)
	if role == "" then
		return nil
	end
	return role
end

function lck_core.is_teacher(name)
	return core.check_player_privs(name, { teacher = true })
		or lck_core.get_role(name) == "teacher"
end

---------------------------------------------------------------------------
-- /lck_help
---------------------------------------------------------------------------

-- 一覧に出すコマンド。登録されていないコマンドは出さない（同梱する MOD に合わせて変わる）。
-- for = "all"（全員）または "teacher"（教員だけ）
lck_core.help_entries = {
	{ "all", "lck_help", "", S("このコマンドの一覧を出す") },
	{ "all", "msg", S("<名前> <文>"), S("1 人だけにメッセージを送る") },
	{ "all", "me", S("<文>"), S("自分の動きをチャットに出す") },

	{ "teacher", "classroom", "", S("生徒の管理画面を開く（全員を集める、チャットを止める など）") },
	{ "teacher", "area_pos1", "", S("区画の 1 つ目の角を、いまいる場所にする") },
	{ "teacher", "area_pos2", "", S("区画の 2 つ目の角を、いまいる場所にする") },
	{ "teacher", "set_owner", S("<名前> <区画名>"), S("選んだ範囲を、その生徒の区画にする") },
	{ "teacher", "list_areas", "", S("区画の一覧を出す") },
	{ "teacher", "remove_area", S("<番号>"), S("区画を消す") },
	{ "teacher", "teleport", S("<名前>"), S("その人のところへ移動する") },
	{ "teacher", "time", S("<時刻>"), S("ゲーム内の時刻を変える（例：/time 12:00）") },
	{ "teacher", "grant", S("<名前> <権限>"), S("権限を与える（例：/grant s3a-01 shout）") },
	{ "teacher", "revoke", S("<名前> <権限>"), S("権限を取り上げる") },
	{ "teacher", "kick", S("<名前>"), S("サーバーから外す（もう一度入ることはできる）") },
}

-- formspec に出す文字列のエスケープは core.formspec_escape で行う
local function help_text(name)
	local teacher = lck_core.is_teacher(name)
	local lines = {}
	local function section(title, kind)
		local first = true
		for _, e in ipairs(lck_core.help_entries) do
			if e[1] == kind and core.registered_chatcommands[e[2]] then
				if first then
					lines[#lines + 1] = title
					first = false
				end
				local usage = e[3] ~= "" and (" " .. e[3]) or ""
				lines[#lines + 1] = "  /" .. e[2] .. usage
				lines[#lines + 1] = "      " .. e[4]
			end
		end
		if not first then
			lines[#lines + 1] = ""
		end
	end
	section(S("■ みんなが使えるコマンド"), "all")
	if teacher then
		section(S("■ 教員のコマンド"), "teacher")
	end
	return table.concat(lines, "\n")
end
lck_core.help_text = help_text

function lck_core.show_help(name)
	local formspec = table.concat({
		"formspec_version[6]",
		"size[12,10]",
		"label[0.5,0.6;", core.formspec_escape(S("コマンドの一覧")), "]",
		-- 名前を空にすると読み取り専用のテキスト欄になる
		"textarea[0.5,1.1;11,7.9;;;", core.formspec_escape(help_text(name)), "]",
		"button_exit[4.5,9.1;3,0.7;close;", core.formspec_escape(S("閉じる")), "]",
	})
	core.show_formspec(name, "lck_core:help", formspec)
end

core.register_chatcommand("lck_help", {
	description = S("コマンドの一覧を出す"),
	func = function(name)
		if core.get_player_by_name(name) then
			lck_core.show_help(name)
			return true
		end
		-- サーバーのコンソールから実行したときは文字で返す
		return true, help_text(name)
	end,
})

core.register_on_joinplayer(function(player)
	core.chat_send_player(player:get_player_name(),
		S("コマンドの一覧は /lck_help で見られます。"))
end)

---------------------------------------------------------------------------
-- 授業向けの既定値
---------------------------------------------------------------------------

-- 溶岩を流れないようにする（lck_lava_flow = false のとき）。
-- 溶岩のノードは group:lava で探すので、土台のゲームの名前に依存しない。
if not core.settings:get_bool("lck_lava_flow", false) then
	core.register_on_mods_loaded(function()
		local count = 0
		for nodename, def in pairs(core.registered_nodes) do
			if (def.groups and (def.groups.lava or 0) > 0)
					and (def.liquidtype == "source" or def.liquidtype == "flowing") then
				core.override_item(nodename, { liquid_range = 0 })
				count = count + 1
			end
		end
		core.log("action", "[lck_core] lava flow disabled for " .. count .. " nodes")
	end)
end

---------------------------------------------------------------------------
-- 土台のゲームとの接続
---------------------------------------------------------------------------
-- 土台のゲーム（Mineclonia / VoxeLibre）が決まったら、ここに依存する処理を置く。
-- 今は土台に依存する処理はない。
