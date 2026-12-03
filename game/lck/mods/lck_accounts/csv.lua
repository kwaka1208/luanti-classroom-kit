-- 名簿 CSV の読み込み（純粋な Lua。エンジンの API は使わない）

local csv = {}

-- UTF-8 として正しいか（Excel の「CSV」で保存すると Shift_JIS になることがあるため確かめる）
function csv.is_utf8(s)
	local i, n = 1, #s
	while i <= n do
		local c = s:byte(i)
		local len
		if c < 0x80 then
			len = 1
		elseif c >= 0xC2 and c <= 0xDF then
			len = 2
		elseif c >= 0xE0 and c <= 0xEF then
			len = 3
		elseif c >= 0xF0 and c <= 0xF4 then
			len = 4
		else
			return false
		end
		for j = i + 1, i + len - 1 do
			local cc = s:byte(j)
			if not cc or cc < 0x80 or cc > 0xBF then
				return false
			end
		end
		i = i + len
	end
	return true
end

-- CSV の文字列を行の配列にする。各行は { line = 行番号, fields = { ... } }。
-- ダブルクォート（"" でエスケープ）、CRLF、先頭の BOM に対応する。
function csv.parse(text)
	if text:sub(1, 3) == "\239\187\191" then
		text = text:sub(4)
	end
	local rows = {}
	local fields, field = {}, {}
	local line, row_line = 1, 1
	local i, n = 1, #text
	local in_quotes = false
	local function end_field()
		fields[#fields + 1] = table.concat(field)
		field = {}
	end
	local function end_row()
		end_field()
		-- 空行は飛ばす
		if not (#fields == 1 and fields[1] == "") then
			rows[#rows + 1] = { line = row_line, fields = fields }
		end
		fields = {}
		row_line = line
	end
	while i <= n do
		local c = text:sub(i, i)
		if in_quotes then
			if c == '"' then
				if text:sub(i + 1, i + 1) == '"' then
					field[#field + 1] = '"'
					i = i + 1
				else
					in_quotes = false
				end
			else
				if c == "\n" then
					line = line + 1
				end
				field[#field + 1] = c
			end
		elseif c == '"' then
			in_quotes = true
		elseif c == "," then
			end_field()
		elseif c == "\r" then -- luacheck: ignore 542
			-- CRLF の CR は無視する
		elseif c == "\n" then
			line = line + 1
			end_row()
		else
			field[#field + 1] = c
		end
		i = i + 1
	end
	if in_quotes then
		return nil, "閉じていないダブルクォートがあります"
	end
	if #field > 0 or #fields > 0 then
		end_row()
	end
	return rows
end

-- 1 つの値を CSV 用にする
function csv.escape(value)
	value = tostring(value or "")
	if value:find('[",\r\n]') then
		return '"' .. value:gsub('"', '""') .. '"'
	end
	return value
end

return csv
