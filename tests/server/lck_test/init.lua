-- サーバー起動テスト。tools/test-server から起動され、結果を
--   LCK_TEST PASS <名前> / LCK_TEST FAIL <名前>: <理由> / LCK_TEST DONE <失敗数>
-- の形でログに出して、サーバーを止める。

if not core.settings:get_bool("lck_test_run", false) then
	return
end

local results = {}
local failures = 0

local function log(msg)
	-- ログの段階によらず必ず出るように、標準出力にも出す
	print("LCK_TEST " .. msg)
end

local function check(cond, msg)
	if not cond then
		error(msg, 2)
	end
end

-- テスト用の液体（溶岩とその比較用の水）。土台のゲームがなくても試せるようにする。
local function register_liquid(name, groups)
	local src, flow = "lck_test:" .. name .. "_source", "lck_test:" .. name .. "_flowing"
	local common = {
		drawtype = "liquid",
		tiles = { "blank.png" },
		walkable = false,
		pointable = false,
		buildable_to = true,
		liquid_alternative_source = src,
		liquid_alternative_flowing = flow,
		liquid_viscosity = 1,
		liquid_renewable = false,
		groups = groups,
	}
	local s = table.copy(common)
	s.liquidtype = "source"
	core.register_node(src, s)
	local f = table.copy(common)
	f.liquidtype = "flowing"
	f.drawtype = "flowingliquid"
	f.paramtype2 = "flowingliquid"
	core.register_node(flow, f)
end
register_liquid("lava", { lava = 3, liquid = 2 })
register_liquid("water", { water = 3, liquid = 3 })

local tests = {}
-- 実行の順番。状態を変えるテスト（読み直し、パスワードの作り直し）は後ろに置く
local order = {
	"settings_from_game_conf", "base_game", "lava_override", "roles", "help",
	"roster_parse", "roster_loaded", "prejoin", "generate_password",
	"roster_reload_is_idempotent", "passwd_command",
}
local async_tests = {}

function tests.settings_from_game_conf()
	-- game/lck/minetest.conf の既定値が効いているか
	check(core.settings:get_bool("enable_pvp") == false, "enable_pvp が false ではない")
	check(core.settings:get_bool("lck_lava_flow") == false, "lck_lava_flow が false ではない")
end

-- テスト用のアカウントを作る（どのテストからも呼べる）
local function ensure_players()
	local auth = core.get_auth_handler()
	for _, name in ipairs({ "t-test", "s-test" }) do
		if not auth.get_auth(name) then
			auth.create_auth(name, core.get_password_hash(name, "x"))
		end
	end
end

function tests.base_game()
	-- 土台の Mineclonia が読み込まれ、建築に使うブロックと、マップ生成用の別名がそろっている
	for _, node in ipairs({ "mcl_core:stone", "mcl_core:dirt_with_grass", "mcl_core:wood", "mcl_core:glass" }) do
		check(core.registered_nodes[node], node .. " がない")
	end
	for _, alias in ipairs({ "mapgen_stone", "mapgen_water_source", "mapgen_river_water_source" }) do
		local target = core.registered_aliases[alias]
		check(target and core.registered_nodes[target], "マップ生成用の別名 " .. alias .. " がない")
	end
	-- 土台のゲームの溶岩にも lck_core の設定が効いている
	check(core.registered_nodes["mcl_core:lava_source"].liquid_range == 0, "Mineclonia の溶岩が流れる")
	check(core.settings:get_bool("mcl_singlenode_mapgen") == false, "mcl_singlenode_mapgen が false ではない")
end

function tests.roles()
	ensure_players()
	check(lck_core.set_role("t-test", "teacher"), "教員にできない")
	check(lck_core.set_role("s-test", "student"), "生徒にできない")
	local tp = core.get_player_privs("t-test")
	local sp = core.get_player_privs("s-test")
	for _, p in ipairs({ "interact", "shout", "teacher", "areas", "kick", "teleport", "settime" }) do
		check(tp[p], "教員に " .. p .. " がない")
	end
	check(sp.interact and sp.shout, "生徒に interact・shout がない")
	for _, p in ipairs({ "teacher", "areas", "kick", "fly", "teleport", "basic_privs" }) do
		check(not sp[p], "生徒に " .. p .. " がある")
	end
	check(lck_core.get_role("t-test") == "teacher", "get_role が teacher を返さない")
	check(lck_core.is_teacher("t-test") and not lck_core.is_teacher("s-test"), "is_teacher が違う")
	-- 権限は置き換えになる（教員→生徒で教員の権限が残らない）
	check(lck_core.set_role("t-test", "student"), "生徒に戻せない")
	check(not core.get_player_privs("t-test").teacher, "生徒に戻しても teacher が残る")
	check(not lck_core.set_role("t-test", "admin"), "存在しない役割を受け付けた")
	check(not lck_core.set_role("nobody", "student"), "存在しないプレイヤーを受け付けた")
	-- 登録されていない権限は付けない
	check(core.registered_privileges.worldedit or not core.get_player_privs("t-test").worldedit,
		"登録されていない権限が付いた")
end

function tests.help()
	ensure_players()
	check(lck_core.set_role("t-test", "teacher"), "教員にできない")
	check(lck_core.set_role("s-test", "student"), "生徒にできない")
	local t = lck_core.help_text("t-test")
	local s = lck_core.help_text("s-test")
	check(t:find("/classroom", 1, true), "教員の一覧に /classroom がない")
	check(t:find("/set_owner", 1, true), "教員の一覧に /set_owner がない")
	check(s:find("/lck_help", 1, true), "生徒の一覧に /lck_help がない")
	check(not s:find("/kick", 1, true), "生徒の一覧に /kick がある")
	check(core.registered_chatcommands.lck_help, "/lck_help が登録されていない")
end

function tests.lava_override()
	check(core.registered_nodes["lck_test:lava_source"].liquid_range == 0, "溶岩の源の liquid_range が 0 ではない")
	check(core.registered_nodes["lck_test:lava_flowing"].liquid_range == 0, "流れる溶岩の liquid_range が 0 ではない")
	check(core.registered_nodes["lck_test:water_source"].liquid_range ~= 0, "水まで流れなくなっている")
end

function tests.roster_parse()
	local r = lck_accounts.parse_roster("name,password,role,group\nok-1,,student,A\n")
	check(#r.entries == 1 and #r.errors == 0, "正しい名簿が読めない")
	r = lck_accounts.parse_roster("\130\160name,password\n") -- Shift_JIS 風
	check(#r.errors == 1 and r.errors[1]:find("UTF-8", 1, true), "UTF-8 でない名簿を検出できない")
	r = lck_accounts.parse_roster("name,role\n")
	check(#r.errors == 1 and r.errors[1]:find("見出し", 1, true), "見出しの不足を検出できない")
	r = lck_accounts.parse_roster("group,role,password,name\n\"a\"\"b\",teacher,,t-1\n")
	check(#r.entries == 1 and r.entries[1].group == 'a"b' and r.entries[1].role == "teacher",
		"列の順番が違う名簿、または引用符が読めない")
end

function tests.roster_loaded()
	-- tests/server/roster.test.csv：正しい行 4、読めない行 3
	local auth = core.get_auth_handler()
	for _, name in ipairs({ "t-sato", "s3a-01", "s3a-02", "s3b-01" }) do
		check(auth.get_auth(name), name .. " のアカウントがない")
		check(lck_accounts.in_roster(name), name .. " が名簿にない")
	end
	check(not auth.get_auth("x-bad"), "読めない行のアカウントができた")
	check(lck_core.get_role("t-sato") == "teacher", "t-sato が教員ではない")
	check(lck_core.get_role("s3a-02") == "student", "role が空の人が生徒にならない")
	check(core.get_player_privs("t-sato").teacher, "t-sato に teacher の権限がない")
	check(not core.get_player_privs("s3a-01").teacher, "s3a-01 に teacher の権限がある")
	-- 名簿に書いたパスワード
	check(core.check_password_entry("t-sato", auth.get_auth("t-sato").password, "teach-pass"),
		"名簿のパスワードで入れない")
	check(core.check_password_entry("s3b-01", auth.get_auth("s3b-01").password, "fixed,pw"),
		"引用符の中のカンマを含むパスワードが違う")
	-- 自動で作ったパスワードが roster.out.csv にあり、それで入れる
	local f = io.open(core.get_worldpath() .. "/roster.out.csv")
	check(f, "roster.out.csv がない")
	local out = f:read("*a")
	f:close()
	for _, name in ipairs({ "s3a-01", "s3a-02" }) do
		local pw = out:match("\n" .. name:gsub("%-", "%%-") .. ",([^,]+),")
		check(pw and pw:match("^[a-z2-9]+%-[a-z2-9]+$"), name .. " のパスワードが roster.out.csv にない")
		check(core.check_password_entry(name, auth.get_auth(name).password, pw), name .. " のパスワードが違う")
	end
	check(not out:find("t-sato", 1, true), "名簿にパスワードがある人まで roster.out.csv に書かれた")
	-- classroom のグループ
	local g = classroom.get_group("3-A")
	check(g and #g.students == 2, "classroom のグループ 3-A に 2 人いない")
	check(classroom.get_group("3-B"), "classroom のグループ 3-B がない")
end

function tests.roster_reload_is_idempotent()
	local before = io.open(core.get_worldpath() .. "/roster.out.csv"):read("*a")
	local report = lck_accounts.load()
	check(report.created == 0 and #report.generated == 0 and report.roles == 0 and report.passwords == 0,
		"2 回目の読み込みで何かが変わった")
	check(#report.errors == 3, "読めない行の数が 3 ではない: " .. #report.errors)
	local after = io.open(core.get_worldpath() .. "/roster.out.csv"):read("*a")
	check(before == after, "2 回目の読み込みで roster.out.csv が変わった")
	-- 授業中に変えた権限は、読み直しても消えない
	local privs = core.get_player_privs("s3a-01")
	privs.fly = true
	core.set_player_privs("s3a-01", privs)
	lck_accounts.load()
	check(core.get_player_privs("s3a-01").fly, "読み直しで、授業中に与えた権限が消えた")
end

function tests.prejoin()
	local function join(name)
		for _, fn in ipairs(core.registered_on_prejoinplayers) do
			local reason = fn(name, "127.0.0.1")
			if reason then
				return reason
			end
		end
	end
	check(join("s3a-01") == nil, "名簿の人が断られた")
	check(join("lck_test_admin") == nil, "管理者が断られた")
	local r = join("nobody")
	check(r and r:find("名簿にない", 1, true), "名簿にない人が入れる")
	r = join("S3A-02")
	check(r and r:find("s3a-02", 1, true), "大文字・小文字の違いを教えない")
end

function tests.passwd_command()
	local cmd = core.registered_chatcommands.lck_passwd
	local ok, msg = cmd.func("t-sato", "s3a-01")
	check(ok, "生徒のパスワードを作り直せない: " .. tostring(msg))
	local pw = msg:match("([a-z2-9]+%-[a-z2-9]+)")
	local auth = core.get_auth_handler()
	check(pw and core.check_password_entry("s3a-01", auth.get_auth("s3a-01").password, pw),
		"作り直したパスワードで入れない")
	ok = cmd.func("t-sato", "t-sato")
	check(not ok, "教員のパスワードを作り直せた")
	ok = cmd.func("t-sato", "nobody")
	check(not ok, "存在しない人のパスワードを作り直せた")
	check(cmd.privs.teacher, "/lck_passwd が teacher の権限を求めていない")
end

function tests.generate_password()
	local seen = {}
	for _ = 1, 200 do
		local pw = lck_accounts.generate_password()
		check(#pw == 9 and pw:match("^[a-hjkmnp-z2-9]+%-[a-hjkmnp-z2-9]+$"), "パスワードの形が違う: " .. pw)
		check(not seen[pw], "同じパスワードができた")
		seen[pw] = true
	end
end

-- 実際に置いて、溶岩は流れず、水は流れることを確かめる
async_tests.liquid_flow = function(done)
	local base = { x = 0, y = 100, z = 0 }
	core.emerge_area(vector.subtract(base, 20), vector.add(base, 20), function(_, _, remaining)
		if remaining > 0 then
			return
		end
		local lava = vector.add(base, { x = -8, y = 0, z = 0 })
		local water = vector.add(base, { x = 8, y = 0, z = 0 })
		core.set_node(lava, { name = "lck_test:lava_source" })
		core.set_node(water, { name = "lck_test:water_source" })
		core.after(4, function()
			local ok, err = pcall(function()
				local below_lava = core.get_node(vector.offset(lava, 0, -1, 0)).name
				local side_lava = core.get_node(vector.offset(lava, 1, 0, 0)).name
				local below_water = core.get_node(vector.offset(water, 0, -1, 0)).name
				check(below_water == "lck_test:water_flowing",
					"比較用の水が流れていない（液体の処理が動いていない）: " .. below_water)
				check(below_lava ~= "lck_test:lava_flowing" and side_lava ~= "lck_test:lava_flowing",
					"溶岩が流れた")
			end)
			done(ok, err)
		end)
	end)
end

local function finish()
	for _, r in ipairs(results) do
		log(r)
	end
	log("DONE " .. failures)
	core.request_shutdown("test finished", false, 0)
end

core.register_on_mods_loaded(function()
	core.after(0.5, function()
		local listed = {}
		for _, name in ipairs(order) do
			listed[name] = true
		end
		for name in pairs(tests) do
			if not listed[name] then
				error("lck_test: order に " .. name .. " がありません")
			end
		end
		for _, name in ipairs(order) do
			local ok, err = pcall(tests[name])
			if ok then
				results[#results + 1] = "PASS " .. name
			else
				failures = failures + 1
				results[#results + 1] = "FAIL " .. name .. ": " .. tostring(err)
			end
		end

		local pending = 0
		for _ in pairs(async_tests) do
			pending = pending + 1
		end
		if pending == 0 then
			finish()
			return
		end
		for name, fn in pairs(async_tests) do
			fn(function(ok, err)
				if ok then
					results[#results + 1] = "PASS " .. name
				else
					failures = failures + 1
					results[#results + 1] = "FAIL " .. name .. ": " .. tostring(err)
				end
				pending = pending - 1
				if pending == 0 then
					finish()
				end
			end)
		end
	end)
end)

-- 何かで止まったときのための保険
core.after(60, function()
	failures = failures + 1
	results[#results + 1] = "FAIL timeout"
	finish()
end)
