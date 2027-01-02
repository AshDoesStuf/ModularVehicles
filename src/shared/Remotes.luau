--[[
	Remotes
	One place that owns every RemoteEvent. The server creates them on first require;
	the client waits for them. Usage:  Remotes.Place:FireServer(...)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

-- `mirror`, wherever it appears, is false or a plane name from Mirror.PLANES ("X" | "Z" | "Y" | "XZ").
local NAMES = {
	"SpawnBody", -- client -> server (bodyId, seat = true, replace = true): a new vehicle; `replace` swaps out the active one instead of adding one
	"Place", -- client -> server (itemId, hitPart, position, normal, mirror, turns)
	"PlaceLink", -- client -> server (itemId, first, second, snap) a two-click item; each click is { part, position, normal }
	"StartBuild", -- client -> server (itemId, floorPosition, turns, snap, material, paint) free building: a new vehicle from one block
	"Remove", -- client -> server (part, mirror)
	"RemoveMany", -- client -> server ({ parts }, mirror) removes everything in a dragged box
	"EditBlock", -- client -> server ("resize"|"rotate"|"scale"|"move"|"dragto", part, mirror, a, b, c)
	"SetDrivetrain", -- client -> server (mode)
	"ToggleFlag", -- client -> server (wheel, "Driven" | "Steers", mirror)
	"SetMaterial", -- client -> server (blocks and shapes, materialId or "keep", mirror, paint) repaints it
	"SetChannel", -- client -> server (joint, channel, mirror) puts a hinge / motor / piston on a group
	"SetProperty", -- client -> server (parts, name, value or one per part, mirror) changes a setting (see Properties)
	"ResetProperties", -- client -> server (parts, mirror) puts every setting of a module back to its Catalog value
	"SetProgram", -- client -> server (computer, source) stores a Computer module's program (build mode only)
	"SetBuilding", -- client -> server (bool) anchors the vehicle while building
	"TransformVehicle", -- client -> server ("place", { vehicle, ground, forward, lift }) | ("rotate", degrees) | ("lift", studs)
	"TransformResult", -- server -> client (vehicle, pivot) where a "place" really left it
	"EnterVehicle", -- client -> server
	"ResetVehicle", -- client -> server
	"FlipVehicle", -- server -> client: the client simulating the vehicle stands it up itself
	"Release", -- client -> server (vehicle, slot) fires the Release Bolts set to that key (see server/Weapons)
	"Fire", -- client -> server (vehicle, key) fires the Cannons set to that key (see server/Weapons)
	"ToggleHitch", -- client -> server (vehicle) couples the vehicle you are driving to a Tow Hitch of yours in range, or lets go if it is coupled
	"ToggleLoader", -- client -> server (vehicle, towed) loads the vehicle picked on a Loader, or releases it; `towed` means a Control Hitch's trailer (see server/Loader)
	"SetKeepRunning", -- client -> server (vehicle, bool) keep the vehicle running after you leave its seat (see server/KeepRunning)
	"SetVehicleSetting", -- client -> server (vehicle, key, bool) flips one of the vehicle's Settings.Vehicle switches (see server/VehicleSettings)
	"DestroyVehicle", -- client -> server (vehicleId?) the active vehicle when no id is given
	"SelectVehicle", -- client -> server (vehicleId) makes it the active vehicle
	"SaveBlueprint", -- client -> server (name) saves the active vehicle (build mode only)
	"SpawnBlueprint", -- client -> server (name)
	"DeleteBlueprint", -- client -> server (name)
	"StartRemote", -- client -> server (vehicleId?) drive a vehicle without sitting in it
	"StopRemote", -- client -> server
	"ToWorkshop", -- client -> server () teleports the player to their build zone
	"CrewInput", -- client -> server ({ thrusters, hinge, hitch }) what a co-op seat's sitter is pressing
	"CrewRelay", -- server -> client (seat, input) the same, passed on to the vehicle's owner (see server/CrewRelay)
	"RequestKeybinds", -- client -> server, once, to get the saved thruster keys (see server/KeybindStore)
	"KeybindsLoaded", -- server -> client (names: { string }) the saved thruster keys, one KeyCode name per slot
	"SaveKeybinds", -- client -> server (names: { string }) the thruster keys after a change
	"RequestVehicleList", -- client -> server
	"VehicleList", -- server -> client (state: { vehicles, blueprints, max, maxBlueprints, persistent })
	"Notify", -- server -> client (text)
	"Impact", -- server -> all clients (vehicle, damage) a vehicle was just hurt (see server/Damage)
	"HitMarker", -- server -> client () your weapons damaged somebody else's vehicle
	"SetLight", -- client -> server (vehicle, "LightsOn" | "BeaconOn", bool) a Computer program switching lights
	"SetRadio", -- client -> server (vehicle, audioId: string, "playing" | "paused" | "stopped")
	"ToggleLights", -- client -> server () switches the active vehicle's accessory lights on / off
	"SetPvP", -- client -> server (bool) opt in or out of PvP (see server/PvP)
}

local folder
if RunService:IsServer() then
	folder = ReplicatedStorage:FindFirstChild("VehicleRemotes")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "VehicleRemotes"
		for _, name in NAMES do
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
		folder.Parent = ReplicatedStorage
	end
else
	folder = ReplicatedStorage:WaitForChild("VehicleRemotes")
end

return setmetatable({}, {
	__index = function(_, name)
		return folder:WaitForChild(name)
	end,
})