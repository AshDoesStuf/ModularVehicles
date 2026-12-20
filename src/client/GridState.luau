--[[
	GridState
	The grid the player is building with: its size (cycled with Config.Keys.GridSize), where it is
	anchored ("core" or "part", toggled with Shift + that key), and whether Config.Keys.FreePlace is
	held right now, which means no grid at all.

	Everything that snaps (the ghost preview, placing, the edit tool) asks for snap(), and sends the
	same table to the server, which checks it (Grid.sanitize) and uses it to work out the same answer.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Config = require(Shared.Config)

local GridState = {}

local sizes: { number } = Config.Build.GridSizes
local index = table.find(sizes, Config.Build.Grid) or 1
local anchor: string = Config.Build.Anchor
local listener: (() -> ())? = nil

local function changed()
	if listener then
		listener()
	end
end

-- Called whenever the size or the anchor changes (so the panel can show it)
function GridState.onChanged(callback: () -> ())
	listener = callback
end

-- The grid size in studs, ignoring the free key
function GridState.size(): number
	return sizes[index]
end

function GridState.anchor(): string
	return anchor
end

function GridState.cycleSize(direction: number?)
	index = (index - 1 + (direction or 1)) % #sizes + 1
	changed()
end

function GridState.toggleAnchor()
	anchor = if anchor == "part" then "core" else "part"
	changed()
end

-- Is the free-placement key held (and the player not typing)?
function GridState.isFree(): boolean
	return not UserInputService:GetFocusedTextBox() and UserInputService:IsKeyDown(Config.Keys.FreePlace)
end

-- What to snap to right now: cell 0 while the free key is held. A new table each time, so it can be
-- sent as it is.
function GridState.snap()
	return { cell = if GridState.isFree() then 0 else sizes[index], anchor = anchor }
end

-- Short text for the status line and the hints: "0.5" or "free"
function GridState.label(): string
	if GridState.isFree() then
		return "free"
	end
	return tostring(sizes[index])
end

return GridState
