-- Icon lookup and filtering. No UI in here.
local _, ns = ...

local find, sub, lower, gmatch = string.find, string.sub, string.lower, string.gmatch
local LETTERS = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"

ns.MENUS = { "theme", "class" } -- filter fields that must match a main tag
ns.entries = {} -- [fileID] = { name, colours, classes, themes, races, animals, words, hay }

-- Data.lua holds plain text so login stays cheap; it is split up the first time a picker opens.
function ns.LoadData()
	if not ns.data then return end
	local entries = ns.entries
	for _, chunk in ipairs(ns.data) do
		for id, name, colors, classes, themes, races, animals, words in
			gmatch(chunk, "(%d+)|([^|\n]*)|(%a*)|(%a*)|(%a*)|(%a*)|(%a*)|([^\n]*)") do
			entries[tonumber(id)] = { name = name, colors = colors, classes = classes, themes = themes, races = races, animals = animals, words = words }
		end
	end
	ns.data = nil
end

-- The game gives file IDs for nearly all icons, and a name for loose files.
local idByName
function ns.ResolveID(icon)
	if type(icon) == "number" then return icon end
	local id = tonumber(icon)
	if id then return id end
	if not idByName then
		idByName = {}
		for fileID, entry in pairs(ns.entries) do idByName[lower(entry.name)] = fileID end
	end
	local name = lower(icon):match("([^\\/]+)$") or ""
	return idByName[(name:gsub("%.%a%a%a$", ""))]
end

local function Decode(codes, list, out)
	for i = 1, #codes do
		out[#out + 1] = list[find(LETTERS, sub(codes, i, i), 1, true)]
	end
	return out
end

function ns.GetList(entry, field)
	local lists = { colors = ns.COLORS, classes = ns.CLASSES, themes = ns.THEMES }
	return Decode(entry[field], lists[field], {})
end

-- Tags as generated, without the player's own changes. Second result: set of loose tags, which come
-- only from items or spells that happen to use the icon.
function ns.GetBaseTags(id)
	local entry, out, seen, loose = ns.entries[id], {}, {}, {}
	if not entry then return out, loose end
	local all = {}
	Decode(entry.colors, ns.COLORS, all)
	Decode(entry.classes, ns.CLASSES, all)
	Decode(entry.themes, ns.THEMES, all)
	Decode(entry.races, ns.RACES, all)
	Decode(entry.animals, ns.ANIMALS, all)
	local main, rest = entry.words:match("^([^;]*);?(.*)$")
	for word in gmatch(main, "%S+") do all[#all + 1] = word end
	local firstLoose = #all + 1
	for word in gmatch(rest, "%S+") do all[#all + 1] = word end
	for i, word in ipairs(all) do
		if not seen[word] then
			seen[word] = true
			if i >= firstLoose then loose[word] = true end
			out[#out + 1] = word
		end
	end
	return out, loose
end

-- Player edits: IconSeekerDB.tags[id] = { added = true, removed = false }
function ns.GetTags(id)
	local custom, out = IconSeekerDB.tags[id], {}
	for _, word in ipairs(ns.GetBaseTags(id)) do
		if not (custom and custom[word] == false) then out[#out + 1] = word end
	end
	if custom then
		local added = {}
		for word, on in pairs(custom) do
			if on then added[#added + 1] = word end
		end
		table.sort(added)
		for _, word in ipairs(added) do out[#out + 1] = word end
	end
	return out
end

-- Two-word names are stored as one tag.
local PHRASES = { { "death", "knight" }, { "demon", "hunter" }, { "night", "elf" }, { "blood", "elf" }, { "void", "elf" }, { "dark", "iron" } }

-- keep: optional set of tags the icon already has. A pair that is in there as two separate tags stays that way.
local function Words(text, keep)
	text = lower(text)
	for _, pair in ipairs(PHRASES) do
		local a, b = pair[1], pair[2]
		if not (keep and keep[a] and keep[b]) then
			text = text:gsub("%f[%w]" .. a .. "%s+" .. b .. "%f[%W]", a .. b)
		end
	end
	local out = {}
	for minus, word in gmatch(text, "(%-?)([%w\128-\255]+)") do
		out[#out + 1] = { word = word, exclude = minus ~= "" }
	end
	return out
end

function ns.SetTags(id, text)
	local base, wanted, custom = {}, {}, {}
	for _, word in ipairs(ns.GetBaseTags(id)) do base[word] = true end
	for _, token in ipairs(Words(text, base)) do wanted[token.word] = true end
	for word in pairs(wanted) do
		if not base[word] then custom[word] = true end
	end
	for word in pairs(base) do
		if not wanted[word] then custom[word] = false end
	end
	IconSeekerDB.tags[id] = next(custom) and custom or nil
	if ns.entries[id] then ns.entries[id].hay = nil end
end

function ns.ResetTags(id)
	IconSeekerDB.tags[id] = nil
	if ns.entries[id] then ns.entries[id].hay = nil end
end

-- Returns all tags and the main tags as " word word " strings.
local function Haystack(id)
	local entry = ns.entries[id]
	if entry and entry.hay then return entry.hay, entry.main end
	local tags, main = ns.GetTags(id), {}
	local _, loose = ns.GetBaseTags(id)
	for _, word in ipairs(tags) do
		if not loose[word] then main[#main + 1] = word end
	end
	local hay = " " .. table.concat(tags, " ") .. " "
	main = " " .. table.concat(main, " ") .. " "
	if entry then entry.hay, entry.main = hay, main end
	return hay, main
end

local ALIAS = {
	dk = "deathknight", dh = "demonhunter", gray = "grey", colour = "color", heals = "heal", lock = "warlock",
	nelf = "nightelf", belf = "bloodelf", crocolisk = "crocodile", scorpid = "scorpion",
	pally = "paladin", sham = "shaman", cyan = "teal", violet = "purple",
}

function ns.ParseQuery(text)
	local tokens = Words(text or "")
	for _, token in ipairs(tokens) do token.word = ALIAS[token.word] or token.word end
	return tokens
end

-- A typed word matches the start of a tag. Returns nil for no match, else a penalty (0 = best).
local function Score(id, tokens, filter)
	local hay, main = Haystack(id)
	local penalty = 0
	for _, token in ipairs(tokens) do
		local word = token.word
		if token.exclude then
			if find(hay, " " .. word .. " ", 1, true) then return nil end
		elseif not find(main, " " .. word .. " ", 1, true) then
			-- "bear" also finds "beard" and bear meat, but after the real bears.
			if find(hay, " " .. word .. " ", 1, true) then
				penalty = penalty + 1
			elseif find(hay, " " .. word, 1, true) or tostring(id) == word then
				penalty = penalty + 2
			else
				return nil
			end
		end
	end
	for _, field in ipairs(ns.MENUS) do
		local value = filter[field]
		if value and not find(main, " " .. value .. " ", 1, true) then return nil end
	end
	local entry = ns.entries[id]
	for color in pairs(filter.colors) do
		if not find(hay, " " .. color .. " ", 1, true) then return nil end
		local first = entry and entry.colors:sub(1, 1)
		if not first or first == "" or ns.COLORS[find(LETTERS, first, 1, true)] ~= color then penalty = penalty + 1 end
	end
	return penalty
end

-- icons: array of { id = fileID or nil, icon = value for SetTexture }. Keeps the game's order within equal matches.
function ns.Filter(icons, filter)
	local tokens = ns.ParseQuery(filter.text)
	local active = #tokens > 0 or next(filter.colors) ~= nil
	for _, field in ipairs(ns.MENUS) do active = active or filter[field] ~= nil end
	if not active then
		return icons, false
	end
	local buckets, worst = {}, -1
	for i = 1, #icons do
		local id = icons[i].id
		local penalty = id and Score(id, tokens, filter)
		if penalty then
			local bucket = buckets[penalty]
			if not bucket then
				bucket = {}
				buckets[penalty] = bucket
				if penalty > worst then worst = penalty end
			end
			bucket[#bucket + 1] = icons[i]
		end
	end
	local out = {}
	for penalty = 0, worst do
		for _, item in ipairs(buckets[penalty] or {}) do out[#out + 1] = item end
	end
	return out, true
end
