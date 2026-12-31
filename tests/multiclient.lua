--[[
Runs lazbis for several characters at once, outside the game, with a simulated actors bus and a real database.
  <Lua 5.5 with lsqlite3> tests/multiclient.lua <script folder> <empty folder for the database>
Checks what a smoke test cannot: characters finding each other, their data, the database, zoning and leaving.
--]]
local root, data = arg[1], arg[2]
local sqlite = require('lsqlite3')
local clock, clients, bus, checks = 1000, {}, {}, 0
local EXIT = {}
local function check(what, ok)
	checks = checks + 1
	if not ok then error('FAILED: ' .. what, 2) end
end

local function newClient(name, class, args, options)
	options = options or {}
	local c = { name = name, class = class, items = {}, bank = {}, spells = {}, lockouts = {}, sent = {}, printed = {}, texts = {},
		binds = {}, events = {}, queue = {}, inspected = {}, plugins = options.plugins or {}, hailstone = not options.macroquest }
	local function find(where, search)
		search = tostring(search):gsub('^=', '')
		if c.zoning then return nil end
		return where[search] and { name = search, id = where[search], n = 1 } or nil
	end
	local function value(path, search)
		if path == 'hailstone.nativenameplatemanager' then if c.hailstone then return true end return nil end
		if path == 'everquest.server' then return c.hailstone and '[] Test' or 'Test' elseif path == 'macroquest.path' then return data end
		if path == 'plugin' then return c.plugins[search] and search or nil end
		if c.zoning then return nil end
		if path == 'me' or path == 'me.cleanname' then return name elseif path == 'me.class' or path == 'me.class.name' then return class
		elseif path == 'zone.shortname' then return c.zone or 'poknowledge' elseif path == 'group.leader' then return c.leader
		elseif path == 'group.member' then return nil elseif path == 'raid.members' then return nil
		elseif path == 'finditemcount' then return find(c.items, search) and 1 or 0
		elseif path == 'finditembankcount' then return find(c.bank, search) and 1 or 0
		elseif path == 'finditem' or path == 'finditembank' then local i = find(path == 'finditem' and c.items or c.bank, search) return i and i.name
		elseif path == 'finditem.id' or path == 'finditembank.id' then local i = find(path == 'finditem.id' and c.items or c.bank, search) return i and i.id
		elseif path == 'finditem.itemslot' then return find(c.items, search) and 23 or nil
		elseif path == 'me.book' then return c.spells[search] elseif path == 'me.skill' then return 200 end
	end
	local function tlo(path, search, column)
		return setmetatable({}, {
			__index = function(_, k) return tlo((path == '' and '' or path .. '.') .. k:lower(), search) end,
			__call = function(self, s, col)
				if s == nil then
					if path == 'window.list' then
						if type(search) == 'number' then return c.lockouts[search] and '1h 0m' or nil end
						for i, l in ipairs(c.lockouts) do if l:find((search:gsub('^=', '')), 1, true) then return i end end
						return nil
					end
					if path == 'window.doopen' then c.opened = true return end
					return value(path, search)
				end
				return tlo(path, s, col)
			end,
		})
	end
	local mq = { TLO = tlo(''), configDir = data, luaDir = root, imgui = {}, LinkTypes = { Item = 0 } }
	for i, k in ipairs({ 'Player', 'Spam', 'Achievement', 'Dialog', 'Command', 'Spell', 'Faction' }) do mq.LinkTypes[k] = i end
	mq.ExtractLinks = function(line) local n = line:match('<(.-)>') return n and { { type = 0, link = '<' .. n .. '>' } } or {} end
	mq.ParseItemLink = function(link) return { itemName = link:sub(2, -2) } end
	mq.cmd = function(line) c.sent[#c.sent + 1] = line end
	mq.cmdf = function(f, ...) mq.cmd(f:format(...)) end
	mq.gettime = function() return clock end
	mq.delay = function(ms, cond)
		if not coroutine.isyieldable() then error('mq.delay: cannot wait here', 2) end
		local stop = clock + ms
		repeat coroutine.yield() until clock >= stop or (cond and cond())
	end
	mq.exit = function() error(EXIT, 0) end
	mq.bind = function(n, fn) c.binds[n] = fn end
	mq.event = function(n, _, fn) c.events[n] = fn end
	mq.unevent = function(n) c.events[n] = nil end
	mq.doevents = function()
		while c.queue[1] do local e = table.remove(c.queue, 1) if c.events[e[1]] then c.events[e[1]](e[2]) end end
	end
	mq.CreateTexture = function() return { GetTextureID = function() return 1 end } end
	mq.imgui.init = function(_, fn) c.window = fn end
	mq.imgui.destroy = function() c.window = nil end

	local ui = setmetatable({}, { __index = function(_, k)
		if k:find('^Begin') and not k:find('Popup') then return function() return true end end
		if k:find('^Get') then return function() return 100, 100, 100, 100 end end
		if k:find('^TreeNode') then return function() return true end end
		return function() return false end
	end })
	local function text(f, ...) c.last = select('#', ...) > 0 and tostring(f):format(...) or tostring(f) c.texts[#c.texts + 1] = c.last end
	ui.Text = text
	ui.TextColored = function(_, _, _, _, ...) text(...) end
	ui.Begin = function(_, open) return open and c.press ~= 'close', true end
	ui.BeginTabItem = function(label) return label == (c.tab or 'Gear') end
	ui.BeginCombo = function(label) return label == '##Characters' end -- an open item list writes its setting in every frame
	ui.TableSetupColumn = function(label) c.texts[#c.texts + 1] = 'column ' .. label end
	ui.Button = function(label) return c.press ~= nil and label == c.press end
	ui.Checkbox = function(label, v) if c.press == label then return not v, true end return v, false end
	ui.Selectable = function(_, v) return v, false end
	ui.InputText = function(_, t) return t, false end
	ui.InputTextWithHint = function(_, _, t) return t, false end
	ui.SliderInt = function(_, v) return v, false end
	ui.TableGetSortSpecs = function() return nil end
	ui.IsItemHovered = function() return c.press ~= nil and c.last == c.press end
	ui.IsMouseClicked = ui.IsItemHovered

	local flags = setmetatable({}, { __index = function() return 0 end })
	local loaded = { mq = mq, ImGui = ui, lsqlite3 = sqlite, ['mq/icons'] = setmetatable({}, { __index = function() return '*' end }),
		['mq/PackageMan'] = { Require = function() return sqlite end },
		hailstone = c.hailstone and { inspect_item = function(id) c.inspected[#c.inspected + 1] = id end } or nil }
	loaded.actors = { register = function(handler)
		c.handler = handler
		return { send = function(_, header, message)
			if message == nil then header, message = {}, header end
			bus[#bus + 1] = { to = header.character, from = name, message = message }
		end }
	end }
	local env = {}
	for _, k in ipairs({ 'string', 'table', 'math', 'coroutine', 'pairs', 'ipairs', 'next', 'type', 'tostring', 'tonumber', 'setmetatable',
		'getmetatable', 'select', 'pcall', 'error', 'assert' }) do env[k] = _G[k] end
	env._G = env
	env.os = { execute = function(line) c.sent[#c.sent + 1] = line end }
	env.debug = { getinfo = function() return { short_src = 'C:\\lua\\lazbis\\init.lua' } end }
	env.print = function(s) c.printed[#c.printed + 1] = tostring(s) end
	env.printf = function(f, ...) env.print(f:format(...)) end
	env.bit32 = { bor = function() return 0 end, band = function(a, b) return a & b end }
	env.ImVec2 = function(x, y) return { x = x, y = y } end
	for _, k in ipairs({ 'WindowFlags', 'Cond', 'Col', 'TableFlags', 'TableColumnFlags', 'StyleVar', 'TreeNodeFlags', 'ComboFlags', 'MouseButton', 'SortDirection' }) do env['ImGui' .. k] = flags end
	env.require = function(module)
		if loaded[module] == nil then loaded[module] = assert(loadfile(root .. '/' .. module .. '.lua', 't', env))(module) or true end
		return loaded[module]
	end
	local main = assert(loadfile(root .. '/init.lua', 't', env))
	c.thread = coroutine.create(function() main(table.unpack(args or {})) end)
	clients[#clients + 1] = c
	return c
end

local function copy(v)
	if type(v) ~= 'table' then return v end
	local t = {}
	for k, x in pairs(v) do t[k] = copy(x) end
	return t
end
local function alive(c) return not c.gone and coroutine.status(c.thread) ~= 'dead' end
local function advance(ms)
	for _ = 1, ms // 100 do
		clock = clock + 100
		local messages = bus
		bus = {}
		for _, m in ipairs(messages) do
			for _, c in ipairs(clients) do
				if c.handler and alive(c) and (not m.to or m.to == c.name) then
					c.handler(setmetatable({ send = function(_, reply) bus[#bus + 1] = { to = m.from, from = c.name, message = reply } end },
						{ __call = function() return copy(m.message) end }))
				end
			end
		end
		for _, c in ipairs(clients) do
			if alive(c) then
				local ok, why = coroutine.resume(c.thread)
				if not ok and why ~= EXIT then error(c.name .. ': ' .. debug.traceback(c.thread, tostring(why))) end
			end
		end
	end
end
local function draw(c, press, tab)
	c.texts, c.press, c.tab = {}, press, tab
	local ok, why = xpcall(c.window, function(e) return e == EXIT and e or debug.traceback(tostring(e), 2) end)
	c.press = nil
	if not ok and why ~= EXIT then error(c.name .. ' window: ' .. why) end
	return table.concat(c.texts, '\n'), why == EXIT
end
local function has(list, wanted)
	for _, s in ipairs(list) do if tostring(s):find(wanted, 1, true) then return true end end
	return false
end
local function rows(sql)
	local db = sqlite.open(data .. '/lazbis.db')
	local t = {}
	for r in db:nrows(sql) do t[#t + 1] = r end
	db:close()
	return t
end
local function clean(c, what)
	for _, line in ipairs(c.printed) do
		if line:find('lazbis: ', 1, true) and not line:find('item id', 1, true) or line:find('failed for', 1, true) then error(what .. ': ' .. c.name .. ' printed: ' .. line) end
	end
end

-- What the checks use from the lists
local bis = dofile(root .. '/bis.lua')
local ids = dofile(root .. '/itemids.lua')
local list = bis[bis.ItemLists['Raid Best In Slot'][4].id] -- the list which opens first
local function plain(class)
	for slot, item in pairs(list[class] or {}) do
		if not item:find('[/|]') and slot ~= 'Wrists' and ids[item] then
			for _, category in ipairs(list.Main.Slots) do for _, s in ipairs(category.Slots) do if s == slot then return item, slot end end end
		end
	end
end
local item = assert(plain('Cleric'), 'no plain cleric item in the list')

------------------------------------ A database with the server's name of 3.8.0, '[] Test', and MacroQuest's, 'Test'
do
	local db = sqlite.open(data .. '/lazbis.db')
	db:exec([[CREATE TABLE Inventory (Character TEXT NOT NULL, Class TEXT NOT NULL, Server TEXT NOT NULL, Slot TEXT NOT NULL, ItemName TEXT NOT NULL, Location TEXT NOT NULL, Count INTEGER NOT NULL, ComponentCount INTEGER NOT NULL, Category TEXT NOT NULL)]])
	for _, r in ipairs({ { 'Olda', '[] Test' }, { 'Bothi', '[] Test' }, { 'Bothi', 'Test' }, { 'Macro', 'Test' }, { 'Elsewhere', 'Other' } }) do
		db:exec(("INSERT INTO Inventory VALUES ('%s','Cleric','%s','Head','Cap','(worn)',1,0,'Test')"):format(r[1], r[2]))
	end
	db:close()
end

------------------------------------ Hailstone, without a way to send commands
local cleric = newClient('Cleria', 'Cleric', { '0' })
cleric.items[item] = 4711
advance(5000)
check('a background character has no window', not cleric.window)
local warrior = newClient('Warra', 'Warrior', {})
advance(6000)
check('no commands are sent without E3 or DanNet', #warrior.sent == 0)
local shown = draw(warrior)
check('the window finds a character which already ran', shown:find('column Cleria', 1, true))
check('its item is shown with its place', shown:find(item .. ' (in bag1)', 1, true))
check('its item is stored', #rows(("SELECT * FROM Inventory WHERE Character='Cleria' AND Count=1 AND ItemName='%s'"):format(item:gsub("'", "''"))) == 1)
local function servers(name)
	local t = {}
	for _, r in ipairs(rows(("SELECT DISTINCT Server FROM Inventory WHERE Character='%s' ORDER BY Server"):format(name))) do t[#t + 1] = r.Server end
	return table.concat(t, ',')
end
check('new data has the name MacroQuest uses', servers('Cleria') == 'Test')
check('data of 3.8.0 is moved to it', servers('Olda') == 'Test')
check('data which is there already is kept apart', servers('Bothi') == 'Test,[] Test' and #rows("SELECT * FROM Inventory WHERE Character='Bothi' AND Server='Test'") == 1)
check('data from MacroQuest and other servers stays', servers('Macro') == 'Test' and servers('Elsewhere') == 'Other')
check('tradeskills are stored', #rows("SELECT * FROM Tradeskills WHERE Character='Cleria'") == 7)
check('missing spells are stored', #rows("SELECT * FROM Spells WHERE Character='Cleria'") > 5)

draw(warrior, item .. ' (in bag1)')
check('a click shows the item by its id', warrior.inspected[1] == ids[item])
draw(warrior, '##AnnounceNeeds')
advance(1500)
check('a setting changed in the window is stored', #rows("SELECT * FROM Settings WHERE Key='AnnounceNeeds' AND Value='true'") == 1)

-- An item link in chat, once needed and once not
local needed
for slot, i in pairs(list.Cleric) do if not i:find('[/|]') and slot ~= 'Wrists' and i ~= item then needed = i end end
warrior.queue = { { 'sayItems', "Bob says, '<" .. needed .. ">'" }, { 'sayItems', "Bob says, '<" .. item .. ">'" } }
advance(1500)
check('who needs a linked item is announced', has(warrior.sent, '/g <' .. needed .. '> - ') and has(warrior.sent, 'Cleria'))
check('who has it is not', not has(warrior.sent, '/g <' .. item .. '> - Cleria'))

-- Somebody logs in later, and the lists which are not open come too
local late = newClient('Laterre', 'Druid', { '0' })
late.lockouts = { 'Dreadspire_HC' }
advance(8000)
check('a character which comes later is found', draw(warrior):find('column Laterre', 1, true))
check('its lockouts too', draw(warrior, nil, 'Lockouts'):find('Laterre', 1, true))
check('the lockout window stays closed', not late.opened)
for _, tab in ipairs({ 'Empties', 'Stat Food', 'Spells', 'Links' }) do draw(warrior, nil, tab) end

-- A character scribes a spell while its script goes on
local before = #rows("SELECT * FROM Spells WHERE Character='Cleria'")
local spell = rows("SELECT * FROM Spells WHERE Character='Cleria'")[1].SpellName
cleric.spells[spell] = 5
draw(warrior, 'Refresh', 'Spells')
advance(3000)
check('a scribed spell is no longer missing', #rows("SELECT * FROM Spells WHERE Character='Cleria'") == before - 1)

-- Zoning: nothing may be read as not carried
cleric.zoning = true
draw(warrior, 'Refresh', 'Gear')
advance(10000)
check('no answer while zoning', draw(warrior):find(item .. ' (in bag1)', 1, true))
cleric.zoning = false
advance(3000)
check('the item is still there afterwards', draw(warrior):find(item .. ' (in bag1)', 1, true))
warrior.zoning = true
draw(warrior, nil, 'Spells')
advance(5000)
warrior.zoning = false
advance(2000)
check('the window survives zoning', alive(warrior))

-- Another connection holds the database
local other = sqlite.open(data .. '/lazbis.db')
other:exec('BEGIN IMMEDIATE')
draw(warrior, 'Refresh', 'Gear')
advance(3000)
check('the test makes the database busy', has(warrior.printed, 'Database was Busy'))
draw(warrior, 'Slots')
advance(500)
other:exec('COMMIT')
other:close()
advance(20000)
check('data is written once the database is free', #rows("SELECT * FROM Inventory WHERE Character='Cleria' AND Count=1") >= 1)
check('the setting too', #rows("SELECT * FROM Settings WHERE Key='ShowSlots' AND Value='false'") == 1)
draw(warrior, 'Slots')
advance(1500)

-- Leaving
draw(warrior, 'close')
advance(3000)
check('closing the window ends the script', not alive(warrior))
check('the background characters go on', alive(cleric) and alive(late))
late.gone = true

-- /bis on a background character, closed and opened again
for round = 1, 2 do
	cleric.binds['/bis']()
	advance(6000)
	check('/bis opens the window, round ' .. round, cleric.window)
	local seen = draw(cleric)
	check('with the own item, round ' .. round, seen:find(item .. ' (in bag1)', 1, true))
	check('and characters which are gone from the database', draw(cleric, 'All Offline') and draw(cleric):find('column Laterre', 1, true))
	draw(cleric, 'close')
	advance(3000)
	check('closing it goes back to the background, round ' .. round, alive(cleric) and not cleric.window and not next(cleric.events))
end
for _, c in ipairs(clients) do clean(c, 'Hailstone') end
cleric.gone = true

------------------------------------ Hailstone with E3
local driver = newClient('Edrin', 'Monk', {}, { plugins = { mq2mono = true } })
local started = newClient('Estar', 'Bard', { '0', 'auto' })
advance(6000)
check('E3 starts the others', has(driver.sent, '/e3bca /lua run lazbis 0 auto'))
check('nothing is stopped by command', not has(driver.sent, '/lua stop'))
draw(driver, 'close')
advance(3000)
check('those started that way end with the window', not alive(started) and not alive(driver))

------------------------------------ dumpinv
local dump = newClient('Dumpa', 'Cleric', { 'dumpinv' })
dump.items[item] = 4711
local both = newClient('Dumpb', 'Cleric', { '0', 'dumpinv' })
both.items[item] = 4711
advance(3000)
check('dumpinv writes and ends', not alive(dump) and #rows("SELECT * FROM Inventory WHERE Character='Dumpa' AND Count=1") >= 1)
check('0 dumpinv writes and goes on', alive(both) and #rows("SELECT * FROM Inventory WHERE Character='Dumpb' AND Count=1") >= 1)
for _, c in ipairs(clients) do clean(c, 'dumpinv') end
both.gone = true

------------------------------------ MacroQuest
local mqDriver = newClient('Macra', 'Warrior', {}, { macroquest = true })
local mqAgent = newClient('Quess', 'Cleric', { '0' }, { macroquest = true })
mqAgent.items[item] = 4711
advance(6000)
check('MacroQuest: the others are stopped and started', has(mqDriver.sent, '/dge /lua stop lazbis') and has(mqDriver.sent, '/dge /lua run lazbis 0'))
check('MacroQuest: without what only Hailstone needs', not has(mqDriver.sent, 'auto') and not mqAgent.binds['/bis'])
check('MacroQuest: the lockout window is opened', mqDriver.opened)
check('MacroQuest: the item is shown', draw(mqDriver):find(item .. ' (in bag1)', 1, true))
draw(mqDriver, item .. ' (in bag1)')
check('MacroQuest: a click uses /link', mqDriver.sent[#mqDriver.sent] == '/link ' .. item)
draw(mqDriver, 'Group')
check('MacroQuest: the group is started again', mqDriver.sent[#mqDriver.sent] == '/dge /lua stop lazbis')
advance(3000)
check('MacroQuest: with the group command', mqDriver.sent[#mqDriver.sent] == '/dgge /lua run lazbis 0')
local _, ended = draw(mqDriver, 'close')
check('MacroQuest: closing stops everyone', ended and mqDriver.sent[#mqDriver.sent] == '/dgge /lua stop lazbis')
print(checks .. ' checks passed')
