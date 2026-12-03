-- lck_accounts：名簿 CSV によるアカウントの作成と入場制限
-- ・起動時にワールドのフォルダの roster.csv を読み、アカウントを作る・役割（権限）を設定する
-- ・パスワードが空の人は自動で作り、roster.out.csv に書き出す（教員が配る）
-- ・名簿にない名前の接続を断る（prejoin。アカウントが作られる前に呼ばれる）
-- 名簿の形式は docs/guide/roster.md を参照。

lck_accounts = {}

local S = lck_core.S
local modpath = core.get_modpath("lck_accounts")
local csv = dofile(modpath .. "/csv.lua")
local storage = core.get_mod_storage()

local worldpath = core.get_worldpath()
lck_accounts.roster_path = worldpath .. "/roster.csv"
lck_accounts.out_path = worldpath .. "/roster.out.csv"

local NAME_MAX = 20
local NAME_PATTERN = "^[A-Za-z0-9_%-]+$"
local HEADER = { "name", "password", "role", "group" }

-- 名簿の中身。name → { name, password, role, group }
local roster = nil
-- 小文字の name → name（大文字・小文字の打ち間違いを教えるため）
local roster_lower = {}

---------------------------------------------------------------------------
-- パスワードの自動作成
---------------------------------------------------------------------------

-- 見間違えやすい文字（i l o 0 1）を除く
local ALPHABET = "abcdefghjkmnpqrstuvwxyz23456789"
local rng

local function random_index(n)
	rng = rng or SecureRandom()
	local limit = 256 - (256 % n)
	while true do
		local b = rng:next_bytes(1):byte()
		if b < limit then
			return (b % n) + 1
		end
	end
end

-- 例：kq7m-3xra（8 文字。読み上げやすいよう 4 文字ずつに分ける）
function lck_accounts.generate_password()
	local chars = {}
	for i = 1, 8 do
		local k = random_index(#ALPHABET)
		chars[#chars + 1] = ALPHABET:sub(k, k)
		if i == 4 then
			chars[#chars + 1] = "-"
		end
	end
	return table.concat(chars)
end

---------------------------------------------------------------------------
-- 名簿の読み込み
---------------------------------------------------------------------------

local function read_file(path)
	local f = io.open(path, "rb")
	if not f then
		return nil
	end
	local data = f:read("*a")
	f:close()
	return data
end

-- 名簿の文字列を検査して、{ entries = {...}, errors = {...} } を返す
function lck_accounts.parse_roster(text)
	local result = { entries = {}, errors = {} }
	local function err(line, msg)
		result.errors[#result.errors + 1] = line .. " 行目: " .. msg
	end
	if not csv.is_utf8(text) then
		err(1, "文字コードが UTF-8 ではありません。「CSV UTF-8」形式で保存してください")
		return result
	end
	local rows, perr = csv.parse(text)
	if not rows then
		err(1, perr)
		return result
	end
	if #rows == 0 then
		err(1, "名簿が空です")
		return result
	end
	-- 1 行目は見出し。列の順番は自由
	local col = {}
	for i, h in ipairs(rows[1].fields) do
		col[h:lower():match("^%s*(.-)%s*$")] = i
	end
	for _, h in ipairs(HEADER) do
		if not col[h] then
			err(rows[1].line, "見出しに「" .. h .. "」がありません（必要な見出し：name,password,role,group）")
			return result
		end
	end
	local seen = {}
	for r = 2, #rows do
		local row = rows[r]
		local function get(h)
			return (row.fields[col[h]] or ""):match("^%s*(.-)%s*$")
		end
		local e = { name = get("name"), password = get("password"), role = get("role"):lower(), group = get("group") }
		if e.role == "" then
			e.role = "student"
		end
		if e.name == "" then
			err(row.line, "name が空です")
		elseif #e.name > NAME_MAX or not e.name:match(NAME_PATTERN) then
			err(row.line, "name「" .. e.name .. "」は使えません（半角の英数字と - _ で 20 文字まで）")
		elseif not lck_core.is_role(e.role) then
			err(row.line, "role「" .. e.role .. "」は使えません（student か teacher）")
		elseif seen[e.name:lower()] then
			err(row.line, "name「" .. e.name .. "」が " .. seen[e.name:lower()] .. " 行目と重なっています")
		else
			seen[e.name:lower()] = row.line
			result.entries[#result.entries + 1] = e
		end
	end
	return result
end

---------------------------------------------------------------------------
-- アカウントへの反映
---------------------------------------------------------------------------

local function set_password(name, raw)
	local auth = core.get_auth_handler()
	local hash = core.get_password_hash(name, raw)
	if auth.get_auth(name) then
		auth.set_password(name, hash)
	else
		auth.create_auth(name, hash)
	end
	core.notify_authentication_modified(name)
end

local function password_matches(name, raw)
	local entry = core.get_auth_handler().get_auth(name)
	return entry and core.check_password_entry(name, entry.password, raw)
end

-- 作ったパスワードを roster.out.csv に足す（前の分は残す）
local function append_out(generated)
	if #generated == 0 then
		return true
	end
	local text = read_file(lck_accounts.out_path)
	if not text or text == "" then
		text = "name,password,role,group,created_at\n"
	end
	local now = os.date("%Y-%m-%d %H:%M")
	local lines = { text }
	for _, g in ipairs(generated) do
		lines[#lines + 1] = table.concat({
			csv.escape(g.name), csv.escape(g.password), csv.escape(g.role), csv.escape(g.group), now,
		}, ",") .. "\n"
	end
	return core.safe_file_write(lck_accounts.out_path, table.concat(lines))
end

-- classroom のグループに入れる（classroom があるとき）
local function sync_group(e)
	if not core.global_exists("classroom") or e.role ~= "student" then
		return
	end
	local key = "group:" .. e.name
	local old = storage:get_string(key)
	if old ~= "" and old ~= e.group and classroom.get_group(old) then
		classroom.remove_student_from_group(old, e.name)
	end
	if e.group ~= "" then
		if not classroom.get_group(e.group) then
			classroom.create_group(e.group)
		end
		classroom.add_student_to_group(e.group, e.name)
	end
	storage:set_string(key, e.group)
end

-- 名簿の内容をアカウントに反映する。
-- ・新しい人：アカウントを作る。パスワードが空なら作って roster.out.csv に書く
-- ・パスワードが書いてある人：違っていれば名簿のパスワードに戻す
-- ・役割：名簿の役割と違うときだけ設定し直す（授業中に変えた権限を、再起動のたびに消さないため）
function lck_accounts.apply(entries)
	local report = { created = 0, roles = 0, passwords = 0, generated = {} }
	local auth = core.get_auth_handler()
	for _, e in ipairs(entries) do
		local exists = auth.get_auth(e.name) ~= nil
		if e.password ~= "" then
			if not exists or not password_matches(e.name, e.password) then
				set_password(e.name, e.password)
				if exists then
					report.passwords = report.passwords + 1
				end
			end
		elseif not exists then
			local pw = lck_accounts.generate_password()
			set_password(e.name, pw)
			report.generated[#report.generated + 1] = { name = e.name, password = pw, role = e.role, group = e.group }
		end
		if not exists then
			report.created = report.created + 1
		end
		if not exists or lck_core.get_role(e.name) ~= e.role then
			lck_core.set_role(e.name, e.role)
			report.roles = report.roles + 1
		end
		sync_group(e)
	end
	if not append_out(report.generated) then
		core.log("error", "[lck_accounts] roster.out.csv を書けませんでした")
	end
	return report
end

-- roster.csv を読み直して反映する。戻り値：report（errors を含む）。名簿がなければ nil とエラー。
function lck_accounts.load()
	local text = read_file(lck_accounts.roster_path)
	if not text then
		return nil, "名簿（" .. lck_accounts.roster_path .. "）がありません"
	end
	local parsed = lck_accounts.parse_roster(text)
	for _, msg in ipairs(parsed.errors) do
		core.log("error", "[lck_accounts] roster.csv " .. msg)
	end
	roster, roster_lower = {}, {}
	for _, e in ipairs(parsed.entries) do
		roster[e.name] = e
		roster_lower[e.name:lower()] = e.name
	end
	local report = lck_accounts.apply(parsed.entries)
	report.errors = parsed.errors
	report.total = #parsed.entries
	-- パスワードそのものはログに出さない
	core.log("action", ("[lck_accounts] roster.csv: %d 人（新規 %d、役割の設定 %d、パスワードの再設定 %d、自動作成 %d）、"
		.. "読めなかった行 %d"):format(report.total, report.created, report.roles, report.passwords,
		#report.generated, #report.errors))
	return report
end

function lck_accounts.in_roster(name)
	return roster ~= nil and roster[name] ~= nil
end

---------------------------------------------------------------------------
-- 入場制限
---------------------------------------------------------------------------

lck_accounts.roster_only = core.settings:get_bool("lck_accounts_roster_only", true)

-- 名簿にない名前を断る。断るときは理由の文言を返す。
-- 接続の前なので、翻訳（S）は使わず日本語をそのまま返す。
function lck_accounts.check_join(name)
	if not lck_accounts.roster_only then
		return nil
	end
	-- サーバーの管理者（設定の name）は、名簿がなくても入れる
	if name == core.settings:get("name") then
		return nil
	end
	if roster == nil then
		return "名簿が読み込まれていないため、入れません。先生に伝えてください。"
	end
	if roster[name] then
		return nil
	end
	local right = roster_lower[name:lower()]
	if right then
		return "名前の大文字・小文字が違います。「" .. right .. "」で入ってください。"
	end
	return "「" .. name .. "」は名簿にない名前です。名前を確かめて、わからなければ先生に聞いてください。"
end

core.register_on_prejoinplayer(function(name)
	return lck_accounts.check_join(name)
end)

core.register_on_mods_loaded(function()
	-- classroom がグループを読み込んだあとに反映するため、mods_loaded のあとにする
	core.after(0, function()
		local report, err = lck_accounts.load()
		if not report then
			core.log("warning", "[lck_accounts] " .. err
				.. (lck_accounts.roster_only and "。管理者のほかは入れません" or ""))
		end
	end)
end)

---------------------------------------------------------------------------
-- 教員のコマンド
---------------------------------------------------------------------------

local function format_generated(generated)
	local lines = {}
	for _, g in ipairs(generated) do
		lines[#lines + 1] = ("  %s  %s"):format(g.name, g.password)
	end
	return table.concat(lines, "\n")
end

core.register_chatcommand("lck_roster_reload", {
	description = S("名簿（roster.csv）を読み直す"),
	privs = { teacher = true },
	func = function()
		local report, err = lck_accounts.load()
		if not report then
			return false, err
		end
		local msg = S("名簿を読み直しました：@1 人（新しく作った人 @2）", report.total, report.created)
		if #report.errors > 0 then
			msg = msg .. "\n" .. S("読めなかった行があります：") .. "\n  " .. table.concat(report.errors, "\n  ")
		end
		if #report.generated > 0 then
			msg = msg .. "\n" .. S("作ったパスワード（roster.out.csv にも書きました）：") .. "\n"
				.. format_generated(report.generated)
		end
		return true, msg
	end,
})

core.register_chatcommand("lck_passwd", {
	params = S("<名前>"),
	description = S("生徒のパスワードを作り直す"),
	privs = { teacher = true },
	func = function(name, param)
		local target = param:match("^%s*(%S+)%s*$")
		if not target then
			return false, S("使い方：/lck_passwd <名前>")
		end
		if not core.player_exists(target) then
			return false, S("「@1」というアカウントはありません", target)
		end
		if lck_core.is_teacher(target) then
			return false, S("教員のパスワードは、ここでは作り直せません")
		end
		local pw = lck_accounts.generate_password()
		set_password(target, pw)
		core.log("action", "[lck_accounts] " .. name .. " reset the password of " .. target)
		local msg = S("@1 の新しいパスワード：@2", target, pw)
		if roster and roster[target] and roster[target].password ~= "" then
			msg = msg .. "\n" .. S("※ 名簿にパスワードが書いてあるので、サーバーを再起動すると名簿のパスワードに戻ります")
		end
		return true, msg
	end,
})

table.insert(lck_core.help_entries, { "teacher", "lck_passwd", S("<名前>"),
	S("生徒のパスワードを作り直す（忘れたとき）") })
table.insert(lck_core.help_entries, { "teacher", "lck_roster_reload", "",
	S("名簿を読み直す（サーバーを止めずに生徒を足すとき）") })
