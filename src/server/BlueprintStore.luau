--[[
	BlueprintStore
	Each player's saved blueprints (see Blueprint), kept in a DataStore so they are still there next
	session. Everything is kept in memory while the player is in the game; the DataStore is read once
	when they join and written whenever something changes.

	If the DataStore can't be reached (in Studio, "Enable Studio Access to API Services" is off by
	default) blueprints still work, but only until the player leaves: `persistent` tells the Garage.
	When the read failed nothing is ever written back, so a hiccup can't wipe what a player had saved.
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Docking = require(Shared.Docking)
local Pack = require(script.Parent.BlueprintPack)

local BlueprintStore = {}

local STORE_NAME = "ModularVehicles_Blueprints_v1"
local MAX_BYTES = 3500000 -- a DataStore value can be 4 MB

type Entry = {
	items: { [string]: any },
	persistent: boolean, -- the DataStore was read, so it is safe to write it back
	loading: boolean,
	saving: boolean,
	dirty: boolean,
}

local store: DataStore? = nil
local ok = pcall(function()
	store = DataStoreService:GetDataStore(STORE_NAME)
end)
if not ok then
	warn("[ModularVehicles] DataStore unavailable: blueprints will only last for the session")
end

local entries: { [Player]: Entry } = {}
local pendingSaves = 0

local function keyOf(player: Player): string
	return `player_{player.UserId}`
end

-- The player's entry, reading the DataStore the first time (this yields)
local function load(player: Player): Entry
	local entry = entries[player]
	if entry then
		while entry.loading do
			task.wait()
		end
		return entry
	end

	entry = { items = {}, persistent = false, loading = true, saving = false, dirty = false }
	entries[player] = entry
	if store then
		local success, result = pcall(function()
			return (store :: DataStore):GetAsync(keyOf(player))
		end)
		if success then
			entry.persistent = true
			if type(result) == "table" and type(result.items) == "table" then
				entry.items = result.items
			end
		else
			warn(`[ModularVehicles] could not read {player.Name}'s blueprints: {result}`)
		end
	end
	entry.loading = false
	return entry
end

BlueprintStore.load = load

-- Writes the entry back (in the background; changes made meanwhile are written right after)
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
				(store :: DataStore):SetAsync(keyOf(player), { v = 1, items = entry.items })
			end)
			if not success then
				warn(`[ModularVehicles] could not save {player.Name}'s blueprints: {err}`)
			end
		until not entry.dirty
		entry.saving = false
		pendingSaves -= 1
	end)
end

local function count(items: { [string]: any }): number
	local total = 0
	for _ in items do
		total += 1
	end
	return total
end

-- Saves a blueprint under a name (replacing one with the same name). Returns true, or false and why not.
function BlueprintStore.put(player: Player, name: string, data: any): (boolean, string?)
	local entry = load(player)
	if entry.items[name] == nil and count(entry.items) >= Config.Vehicles.MaxBlueprints then
		return false, `You can only keep {Config.Vehicles.MaxBlueprints} blueprints: delete one first`
	end

	local previous = entry.items[name]
	local packed = Pack.pack(data)
	packed.dock = Docking.measure(data) -- nil unless a Loader can take it
	entry.items[name] = packed
	local size = #HttpService:JSONEncode(entry.items)
	if size > MAX_BYTES then
		entry.items[name] = previous
		return false, "Your blueprints are too big to save"
	end
	flush(player, entry)
	return true
end

function BlueprintStore.get(player: Player, name: string): any?
	local stored = load(player).items[name]
	return stored and Pack.unpack(stored)
end

function BlueprintStore.delete(player: Player, name: string): boolean
	local entry = load(player)
	if entry.items[name] == nil then
		return false
	end
	entry.items[name] = nil
	flush(player, entry)
	return true
end

-- A list for the Garage: { { name, body, seat, parts, dock? } }, by name, and whether they are being kept for good
function BlueprintStore.list(player: Player): ({ any }, boolean)
	local entry = load(player)
	local list = {}
	for name, data in entry.items do
		if type(data) == "table" then
			table.insert(list, {
				name = name,
				body = data.body,
				seat = data.seat ~= false,
				parts = data.n or (if type(data.parts) == "table" then #data.parts else 0),
				dock = data.dock,
			})
		end
	end
	table.sort(list, function(a, b)
		return a.name < b.name
	end)
	return list, entry.persistent
end

-- every change is written as it happens (a write that is still running carries on without the entry here)
Players.PlayerRemoving:Connect(function(player)
	entries[player] = nil
end)

game:BindToClose(function()
	local deadline = os.clock() + 25
	while pendingSaves > 0 and os.clock() < deadline do
		task.wait(0.2)
	end
end)

return BlueprintStore
