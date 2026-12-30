--[[
	Keybinds
	The player's own keys: thruster slots, and every driving and build action.

	Thruster keys They start as the numpad keys in Config.Thruster.Keys and can be
	changed in the Settings menu (see KeybindsSection). The server keeps them between sessions (see
	server/KeybindStore).

	A change is written straight into this client's copy of Config.Thruster.Keys and KeyNames, so the
	driving code, the control hints and the Properties panel all follow without knowing about this
	module. The server and other players keep their own copies.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local Keybinds = {}

local keys = Config.Thruster.Keys
local names = Config.Thruster.KeyNames
local defaultKeys = table.clone(keys)
local defaultNames = table.clone(names)

-- How many slots a thruster can actually be set to (the same limit as in Properties)
Keybinds.Count = math.min(#keys, Config.Channels.Count)

Keybinds.revision = 0 -- goes up on every change, so a menu knows when to redraw
Keybinds.capturing = nil :: any -- the thruster slot or action id waiting for a key press, if any

-- Keys that can't be bound: the seat uses them to drive and to get out
local RESERVED = {
	[Enum.KeyCode.W] = true,
	[Enum.KeyCode.A] = true,
	[Enum.KeyCode.S] = true,
	[Enum.KeyCode.D] = true,
	[Enum.KeyCode.Up] = true,
	[Enum.KeyCode.Down] = true,
	[Enum.KeyCode.Left] = true,
	[Enum.KeyCode.Right] = true,
	[Enum.KeyCode.Space] = true,
	-- Roblox's own: camera zoom, the menu and chat
	[Enum.KeyCode.I] = true,
	[Enum.KeyCode.O] = true,
	[Enum.KeyCode.Escape] = true,
	[Enum.KeyCode.Slash] = true,
}

-- Every rebindable action. `path` leads to the key inside Config (which each reader looks up when it
-- needs it, so writing there is enough). `drive` / `build` say when the key is live, for clash warnings.
local Actions = {}
local byId = {}

local function action(section: string, label: string, path: { any }, drive: boolean, build: boolean)
	local owner: any = Config
	for index = 1, #path - 1 do
		owner = owner[path[index]]
	end
	local field = path[#path]
	local entry = {
		id = table.concat(path, "."),
		section = section,
		label = label,
		owner = owner,
		field = field,
		default = owner[field],
		drive = drive,
		build = build,
	}
	table.insert(Actions, entry)
	byId[entry.id] = entry
end

local function general(name: string, label: string)
	action("general", label, { "Keys", name }, true, true)
end
local function driving(name: string, label: string)
	action("driving", label, { "Keys", name }, true, false)
end
local function building(name: string, label: string)
	action("build", label, { "Keys", name }, false, true)
end

general("Build", "Build mode")
general("Enter", "Enter vehicle")
general("Reset", "Flip upright")
general("Garage", "Garage")
general("Settings", "Settings")
driving("Remote", "Remote control")
driving("Camera", "Camera view")
driving("Computer", "Computer on / off")
driving("Boost", "Boost")
driving("Handbrake", "Handbrake")
driving("Hitch", "Tow hitch")
driving("Loader", "Load / release")
driving("KeepRunning", "Keep running")
driving("ThrottleLock", "Throttle lock")
driving("NoseUp", "Nose up")
driving("NoseDown", "Nose down")
driving("YawLeft", "Yaw left")
driving("YawRight", "Yaw right")
driving("GroupMode", "Group mode")
driving("GroupPrev", "Previous group")
driving("GroupNext", "Next group")
for group = 1, #Config.Keys.Hinge do
	action("driving", `Joint group {group} +`, { "Keys", "Hinge", group, 1 }, true, false)
	action("driving", `Joint group {group} -`, { "Keys", "Hinge", group, 2 }, true, false)
end
for slot = 1, #Config.Keys.Fire do
	action("driving", `Cannon key {slot}`, { "Keys", "Fire", slot }, true, false)
end
for slot = 1, #Config.Keys.Release do
	action("driving", `Release bolt {slot}`, { "Keys", "Release", slot }, true, false)
end
action("general", "Sprint (on foot)", { "Sprint", "Key" }, false, false)

building("Parts", "Part picker")
building("GridSize", "Grid size")
building("FreePlace", "Free place (hold)")
building("TurnPart", "Turn part")
building("Remove", "Remove tool")
building("Pick", "Pick part")
building("Mirror", "Mirror")
building("EditMode", "Resize / rotate")
building("RotateLeft", "Rotate left")
building("RotateRight", "Rotate right")
building("Raise", "Raise")
building("Lower", "Lower")
building("ScaleUp", "Scale up")
building("ScaleDown", "Scale down")
building("NudgeLeft", "Nudge left")
building("NudgeRight", "Nudge right")
building("NudgeAway", "Nudge away")
building("NudgeToward", "Nudge toward")
for _, state in { "build", "edit", "wheels", "move", "groups", "props" } do
	action("build", `{state:gsub("^%l", string.upper)} tab`, { "Keys", "States", state }, false, true)
end

Keybinds.Actions = Actions

local listeners: { () -> () } = {}
-- Runs `callback` now and after every change (for text that is only written once)
function Keybinds.onChanged(callback: () -> ())
	table.insert(listeners, callback)
	callback()
end

local function nameList()
	-- the Properties panel names Cannon and Release Bolt keys from these lists
	for _, pair in { { Config.Keys.Fire, Config.Weapons.FireKeyNames }, { Config.Keys.Release, Config.Weapons.KeyNames } } do
		for slot, key in pair[1] do
			local text = UserInputService:GetStringForKeyCode(key)
			pair[2][slot] = if text:match("%S") then text:upper() else key.Name
		end
	end
end

local function changed()
	Keybinds.revision += 1
	nameList()
	for _, callback in listeners do
		callback()
	end
end

local touched = false -- the player changed a key this session, so a late answer must not undo it

local function save()
	touched = true
	local list = {}
	for slot, key in keys do
		list[slot] = key.Name
	end
	-- only what differs from the default, so a later change of a default still reaches the player
	local custom = {}
	for _, entry in Actions do
		local key = entry.owner[entry.field]
		if key ~= entry.default then
			custom[entry.id] = key.Name
		end
	end
	Remotes.SaveKeybinds:FireServer(list, custom)
end

local function nameOf(key: Enum.KeyCode): string
	local pad = key.Name:match("^Keypad(.+)$")
	if pad then
		local slot = table.find(defaultKeys, key)
		return if slot then defaultNames[slot] else `Num {pad}`
	end
	local text = UserInputService:GetStringForKeyCode(key)
	return if text:match("%S") then text:upper() else key.Name
end

function Keybinds.name(slot: number): string
	return names[slot]
end

local function addUnique(list: { string }, text: string)
	if not table.find(list, text) then
		table.insert(list, text)
	end
end

-- What else this key does while driving, or nil
function Keybinds.conflict(key: Enum.KeyCode): string?
	local found = {}
	for _, entry in Actions do
		if entry.drive and entry.owner[entry.field] == key then
			addUnique(found, entry.label)
		end
	end
	return if #found > 0 then table.concat(found, ", ") else nil
end

function Keybinds.conflictOf(slot: number): string?
	return Keybinds.conflict(keys[slot])
end

function Keybinds.actionName(id: string): string
	local entry = byId[id]
	return nameOf(entry.owner[entry.field])
end

-- Other actions (and thruster slots) on the same key that are live at the same time
function Keybinds.actionConflict(id: string): string?
	local mine = byId[id]
	local key = mine.owner[mine.field]
	local found = {}
	for _, entry in Actions do
		if entry ~= mine and entry.owner[entry.field] == key and ((entry.drive and mine.drive) or (entry.build and mine.build)) then
			addUnique(found, entry.label)
		end
	end
	if mine.drive and table.find(keys, key) then
		addUnique(found, "a thruster")
	end
	return if #found > 0 then table.concat(found, ", ") else nil
end

function Keybinds.setAction(id: string, key: Enum.KeyCode): boolean
	if key == Enum.KeyCode.Unknown or RESERVED[key] then
		return false
	end
	local entry = byId[id]
	entry.owner[entry.field] = key
	changed()
	save()
	return true
end

function Keybinds.resetActions()
	for _, entry in Actions do
		entry.owner[entry.field] = entry.default
	end
	changed()
	save()
end

-- Binds `key` to `slot`. A slot that already had that key gets this slot's old one, so two slots
-- never share a key. False if the key can't be used.
function Keybinds.set(slot: number, key: Enum.KeyCode): boolean
	if key == Enum.KeyCode.Unknown or RESERVED[key] then
		return false
	end
	local other = table.find(keys, key)
	if other and other ~= slot then
		keys[other], names[other] = keys[slot], names[slot]
	end
	keys[slot], names[slot] = key, nameOf(key)
	changed()
	save()
	return true
end

function Keybinds.reset()
	for slot, key in defaultKeys do
		keys[slot], names[slot] = key, defaultNames[slot]
	end
	changed()
	save()
end

-- Puts saved keys in place. All or nothing: a list with an unknown, reserved or repeated key is
-- ignored, so the defaults stay.
local function applyActions(saved: { [string]: string }?)
	for id, name in saved or {} do
		local entry = byId[id]
		local found, key = pcall(function()
			return (Enum.KeyCode :: any)[name]
		end)
		if entry and found and key and key ~= Enum.KeyCode.Unknown and not RESERVED[key] then
			entry.owner[entry.field] = key
		end
	end
	changed()
end

local function apply(saved: { string })
	local loaded = {}
	for slot = 1, #keys do
		-- looking up a name that isn't a KeyCode throws
		local found, key = pcall(function()
			return (Enum.KeyCode :: any)[saved[slot]]
		end)
		if not found or not key or key == Enum.KeyCode.Unknown or RESERVED[key] or table.find(loaded, key) then
			return
		end
		loaded[slot] = key
	end
	for slot, key in loaded do
		keys[slot], names[slot] = key, nameOf(key)
	end
	changed()
end

-- Asks the server for the saved keys
function Keybinds.init()
	Remotes.KeybindsLoaded.OnClientEvent:Connect(function(saved, custom)
		if not touched then
			applyActions(custom)
			apply(saved)
		end
	end)
	Remotes.RequestKeybinds:FireServer()
end

function Keybinds.setCapturing(slot: any)
	if Keybinds.capturing ~= slot then
		Keybinds.capturing = slot
		changed()
	end
end

return Keybinds
