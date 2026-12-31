--[[
What differs between MacroQuest and Hailstone. On MacroQuest nothing here changes what the script does.
Must stay valid for LuaJIT and Lua 5.5.
--]]
local mq = require('mq')

local client = {}

local isHailstone
function client.isHailstone()
	if isHailstone == nil then
		local ok, value = pcall(function() return mq.TLO.Hailstone.NativeNameplateManager() end)
		isHailstone = ok and type(value) == 'boolean'
	end
	return isHailstone
end

-- Me and Zone are nil on Hailstone while zoning, and what is carried would read as not carried.
function client.waitInGame()
	if not client.isHailstone() then return end
	while not (mq.TLO.Me.CleanName() and mq.TLO.Me.Class.Name() and mq.TLO.Zone.ShortName()) do mq.delay(100) end
end

-- The name MacroQuest has for the server. Hailstone gives it as the login server lists it, '[] Project Lazarus'.
function client.serverName()
	local server = mq.TLO.EverQuest.Server()
	if not server or not client.isHailstone() then return server end
	return (server:gsub('^%[[^%]]*%]%s*', ''))
end

-- Hailstone scripts write only in a folder of their own.
function client.dbPath(name)
	if client.isHailstone() then return mq.configDir .. '/' .. name end
	return string.format('%s\\%s', mq.TLO.MacroQuest.Path('resources')(), name)
end

-- Whether other characters can be sent a command (HSMono with E3 answers to mq2mono).
function client.canBroadcast()
	return (mq.TLO.Plugin('mq2mono')() or mq.TLO.Plugin('mq2dannet')()) ~= nil
end

------------------------------------ Work for the main loop
-- On Hailstone neither an actor handler nor a window can wait (mq.delay), which the database and long item searches
-- need. Messages and the window's database writes are kept for the main loop there.

local messages, later = {}, {}

function client.register(actors, handler)
	if not client.isHailstone() then return actors.register(handler) end
	return actors.register(function(msg) table.insert(messages, msg) end)
end

-- Runs fn(arg) in the main loop when this is called from where it cannot wait. Returns whether it did so.
function client.defer(fn, arg)
	if not client.isHailstone() or coroutine.isyieldable() then return false end
	table.insert(later, function() fn(arg) end)
	return true
end

function client.hasWork()
	return messages[1] ~= nil or later[1] ~= nil
end

function client.doWork(handler)
	local writes = later
	later = {}
	for _,write in ipairs(writes) do write() end
	while messages[1] do
		client.waitInGame()
		-- As in a real handler, an error does not end the script. mq.exit's is no text, and does
		local ok, why = pcall(handler, table.remove(messages, 1))
		if not ok and type(why) ~= 'string' then error(why, 0) end
		if not ok then printf('\arlazbis: %s', why) end
	end
end

------------------------------------ Item links
-- Hailstone has no MQ2LinkDB. It shows an item by its id: of the carried or banked item, else from itemids.lua.

function client.showItem(name)
	local search = '=' .. name
	local id = mq.TLO.FindItem(search).ID() or mq.TLO.FindItemBank(search).ID() or require('itemids')[name]
	if id and id > 0 then
		require('hailstone').inspect_item(id)
	else
		printf('\aylazbis: the item id of %s is not known, so it cannot be shown.', name)
	end
end

return client
