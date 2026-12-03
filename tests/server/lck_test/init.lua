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
		local names = {}
		for name in pairs(tests) do
			names[#names + 1] = name
		end
		table.sort(names)
		for _, name in ipairs(names) do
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
