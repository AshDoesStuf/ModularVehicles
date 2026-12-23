--[[
	KeybindStore
	Each player's thruster keys (see client/Keybinds), kept in a DataStore so they are still there next
	session. They are a list of KeyCode names, one per slot. The server only stores them: what they mean
	is up to the client.

	The client asks for them once (Remotes.RequestKeybinds) and gets them back on KeybindsLoaded, and
	sends the whole list again after every change (SaveKeybinds).

	If the DataStore can't be reached (in Studio, "Enable Studio Access to API Services" is off by
	default) the keys only last until the player leaves.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local KeybindStore = {}

local STORE_NAME = "ModularVehicles_Keybinds_v1"
local WRITE_GAP = 6 -- seconds between two writes of one player's keys (the DataStore's own limit)
local MAX_NAME = 40 -- characters: longer than any KeyCode name

type Entry = {
	keys: { string }?, -- nil: nothing saved
	actions: { [string]: string }?, -- action id -> key name
	loading: boolean,
	nextRead: number, -- earliest time to try the DataStore again
	persistent: boolean, -- the DataStore was read, so it is safe to write it back
	saving: boolean,
	dirty: boolean,
}

local store: DataStore? = nil
local ok = pcall(function()
	store = DataStoreService:GetDataStore(STORE_NAME)
end)
if not ok then
	warn("[ModularVehicles] DataStore unavailable: key bindings will only last for the session")
end

local entries: { [Player]: Entry } = {}
local pendingSaves = 0

local function keyOf(player: Player): string
	return `player_{player.UserId}`
end

-- A clean copy of a list of key names, or nil if it isn't one
local function sanitize(list: any): { string }?
	if type(list) ~= "table" then
		return nil
	end
	local count = #Config.Thruster.Keys
	local copy = {}
	for slot = 1, count do
		local name = list[slot]
		if type(name) ~= "string" or #name > MAX_NAME then
			return nil
		end
		copy[slot] = name
	end
	return copy
end

-- Saved lists from before a thruster slot was added are short: fill the new slots with their defaults
local function withDefaults(saved: any): any
	if type(saved) ~= "table" then
		return nil
	end
	local list = table.clone(saved)
	for slot, key in Config.Thruster.Keys do
		if list[slot] == nil then
			list[slot] = key.Name
		end
	end
	return list
end

local function sanitizeActions(map: any): { [string]: string }
	local copy, count = {}, 0
	if type(map) ~= "table" then
		return copy
	end
	for id, name in map do
		if count >= 100 then
			break
		end
		if type(id) == "string" and #id <= MAX_NAME and type(name) == "string" and #name <= MAX_NAME then
			copy[id] = name
			count += 1
		end
	end
	return copy
end

local function entryOf(player: Player): Entry
	local entry = entries[player]
	if not entry then
		entry = { keys = nil, actions = nil, loading = false, nextRead = 0, persistent = false, saving = false, dirty = false }
		entries[player] = entry
	end
	return entry
end

-- Writes the entry (in the background; changes made meanwhile are written right after)
local function flush(player: Player, entry: Entry)
	if not store or not entry.persistent then
		return
	end
	if entry.saving then
		entry.dirty = true
		return
	end
	entry.saving = true
	pendingSaves += 1
	task.spawn(function()
		repeat
			entry.dirty = false
			local success, err = pcall(function()
				(store :: DataStore):SetAsync(keyOf(player), { v = 1, keys = entry.keys, actions = entry.actions })
			end)
			if not success then
				warn(`[ModularVehicles] could not save {player.Name}'s key bindings: {err}`)
			end
			if entry.dirty then
				task.wait(WRITE_GAP)
			end
		until not entry.dirty
		entry.saving = false
		pendingSaves -= 1
	end)
end

local function onRequest(player: Player)
	local entry = entryOf(player)
	if entry.loading then
		return -- the answer is already on its way
	end
	if not entry.persistent and store and os.clock() >= entry.nextRead then
		entry.nextRead = os.clock() + WRITE_GAP
		entry.loading = true
		local success, result = pcall(function()
			return (store :: DataStore):GetAsync(keyOf(player))
		end)
		entry.loading = false
		if not success then
			warn(`[ModularVehicles] could not read {player.Name}'s key bindings: {result}`)
		else
			entry.persistent = true
			if entry.keys then
				flush(player, entry) -- set while we were reading: newer than what was read
			elseif type(result) == "table" then
				entry.keys = sanitize(withDefaults(result.keys))
				entry.actions = sanitizeActions(result.actions)
			end
		end
	end
	if entry.keys and player.Parent then
		Remotes.KeybindsLoaded:FireClient(player, entry.keys, entry.actions)
	end
end

local function onSave(player: Player, list: any, actions: any)
	local keys = sanitize(list)
	if not keys then
		return
	end
	local entry = entryOf(player)
	entry.keys = keys
	entry.actions = sanitizeActions(actions)
	flush(player, entry)
end

function KeybindStore.init()
	Remotes.RequestKeybinds.OnServerEvent:Connect(onRequest)
	Remotes.SaveKeybinds.OnServerEvent:Connect(onSave)
	Players.PlayerRemoving:Connect(function(player)
		entries[player] = nil -- a write still running keeps its own hold on the entry
	end)
	game:BindToClose(function()
		local deadline = os.clock() + 25
		while pendingSaves > 0 and os.clock() < deadline do
			task.wait(0.2)
		end
	end)
end

return KeybindStore
