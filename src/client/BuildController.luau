--[[
	BuildController
	Build mode on the client: finds the player's vehicle, shows the palette, previews placements
	with ghosts, and sends clicks to the server. The server re-validates everything, so this is
	only about feedback.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Vehicles")
local Catalog = require(Shared.Catalog)
local Config = require(Shared.Config)
local Links = require(Shared.Links)
local Materials = require(Shared.Materials)
local Mirror = require(Shared.Mirror)
local Placement = require(Shared.Placement)
local Remotes = require(Shared.Remotes)
local Zones = require(Shared.Zones)

local BuildUI = require(script.Parent.BuildUI)
local EditTool = require(script.Parent.EditTool)
local Ghost = require(script.Parent.Ghost)
local GridOverlay = require(script.Parent.GridOverlay)
local GridState = require(script.Parent.GridState)
local Garage = require(script.Parent.Garage)
local SettingsMenu = require(script.Parent.SettingsMenu)
local Hints = require(script.Parent.Hints)
local Inspector = require(script.Parent.Inspector)
local LinkLines = require(script.Parent.LinkLines)
local LinkTool = require(script.Parent.LinkTool)
local LoaderPreview = require(script.Parent.LoaderPreview)
local Markers = require(script.Parent.Markers)
local PartInfo = require(script.Parent.PartInfo)
local PropertiesPanel = require(script.Parent.PropertiesPanel)
local RemoveTool = require(script.Parent.RemoveTool)
local BoxSelect = require(script.Parent.BoxSelect)
local VehicleDrag = require(script.Parent.VehicleDrag)
local ZoneOutline = require(script.Parent.ZoneOutline)

local BuildController = {}

local NOTICE_SECONDS = 3

local player = Players.LocalPlayer
local ui
local panelOpen = true
local mirrorOn = true
local mirrorPlane = Config.Mirror.DefaultPlane -- one of Mirror.PLANES
local material = "standard" -- what the next blocks and shapes are made of (see Materials)
local paint: string? = nil -- their colour as hex, nil = the material's own
local colourOnly = false -- the Paint tool leaves materials as they are
local turns = 0 -- how many times the turn key has been pressed for the part being placed
local tool = { kind = "item", id = "block" }
local state = "build"
local toolKeys = { -- the tool each state remembers
	build = "item:block",
	edit = "edit",
	wheels = "flag:Driven",
	move = "move",
	groups = "channel:1",
	props = "props",
}
local noticeUntil = 0
local paintSelect -- the Paint tool's click / box picker (see BoxSelect), made in init
local editSelect -- the Edit tool's Shift picker, made in init
local lastItem = "item:block" -- what the Remove key goes back to
-- the active vehicle is out of the zone and the player pressed Build: they are starting another
local startingFresh = false
local insideZone = true -- was the character in their own build zone on the last frame
local menuHidden = false -- the builder was closed by walking out of the zone

-- What the Paint tool may pick: blocks and shapes, and a core that is a block
local function paintable(vehicle: Model, part: BasePart): BasePart?
	local def = if part:GetAttribute("Kind") == "body"
		then Catalog.bodyDef(vehicle:GetAttribute("BodyId"))
		else Catalog.Items[part:GetAttribute("ItemId")]
	return if def and (def.Module == "block" or def.Module == "shape") then part else nil
end

local function parseTool(key: string)
	local kind, value = string.match(key, "^(%w+):?(.*)$")
	if kind == "item" then
		return { kind = "item", id = value }
	elseif kind == "flag" then
		return { kind = "flag", flag = value }
	elseif kind == "channel" then
		return { kind = "channel", channel = tonumber(value) or 1 }
	elseif kind == "paint" then
		return { kind = "paint" }
	elseif kind == "move" then
		return { kind = "move" }
	elseif kind == "edit" then
		return { kind = "edit" }
	elseif kind == "props" then
		return { kind = "props" }
	end
	return { kind = "remove" }
end

local function setState(name: string)
	if not toolKeys[name] then
		return
	end
	state = name
	tool = parseTool(toolKeys[name])
	ui:setState(name)
	ui:setSelected(toolKeys[name])
end

local function setTool(key: string)
	tool = parseTool(key)
	toolKeys[state] = key
	ui:setSelected(key)
	if tool.kind == "item" then
		lastItem = key
	end
end

-- What the server is told: false, or the plane to mirror across
local function mirrorArg(): any
	return if mirrorOn then mirrorPlane else false
end

local function setMirror(enabled: boolean)
	mirrorOn = enabled
	ui:setMirror(mirrorOn, mirrorPlane)
end

-- Steps to the next plane. It also turns mirroring on, so the key always does something you can see.
local function nextMirrorPlane()
	local index = table.find(Mirror.PLANES, mirrorPlane) or 0
	mirrorPlane = Mirror.PLANES[index % #Mirror.PLANES + 1]
	setMirror(true)
end

local function myVehicle(): Model?
	for _, model in CollectionService:GetTagged(Config.Tags.Vehicle) do
		if model:GetAttribute("OwnerId") == player.UserId and model:GetAttribute("Active") == true and model.PrimaryPart then
			return model
		end
	end
	return nil
end

local function aim(vehicle: Model): RaycastResult?
	local camera = workspace.CurrentCamera
	local location = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(location.X, location.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { vehicle }
	return workspace:Raycast(ray.Origin, ray.Direction * 500, params)
end

local function setStatus(text: string)
	if os.clock() >= noticeUntil then
		ui:setStatus(text)
	end
end

-- May the player start a new vehicle by clicking the floor without being in build mode?
local function freeToStart(vehicle: Model?): boolean
	return panelOpen and (vehicle == nil or startingFresh)
end

-- What is under the cursor apart from the active vehicle: one of the player's other vehicles (second
-- result), or the floor (first result)
local function aimOutside(): (RaycastResult?, Model?)
	local location = UserInputService:GetMouseLocation()
	local ray = workspace.CurrentCamera:ViewportPointToRay(location.X, location.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 500, params)
	if not hit then
		return nil, nil
	end
	for _, model in CollectionService:GetTagged(Config.Tags.Vehicle) do
		if hit.Instance:IsDescendantOf(model) then
			return nil, if model:GetAttribute("OwnerId") == player.UserId then model else nil
		end
	end
	return if hit.Normal.Y > 0.9 then hit else nil, nil
end

local function resolveStart(floor: Vector3)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end
	return Placement.resolveStart(player.UserId, tool.id, floor, root.CFrame.LookVector, turns, GridState.snap())
end

-- Ghost for the first block of a new vehicle
local function updateStartGhost()
	GridOverlay.hide()
	Ghost.hideFrom(2)
	local floor, other = aimOutside()
	if other then
		Ghost.hideFrom(1)
		setStatus("Click to switch to this build")
		return
	end
	if tool.kind == "item" and Links.spec(tool.id) then
		Ghost.hideFrom(1)
		setStatus("This needs two points on a build: start one with a block first")
		return
	end
	local result = if floor and tool.kind == "item" then resolveStart(floor.Position) else nil
	if not result then
		Ghost.hideFrom(1)
		setStatus("Pick any part and click the floor to start a build")
		return
	end
	if result.cframe then
		Ghost.show(1, tool.id, result.cframe, result.valid, material, paint)
	else
		Ghost.hideFrom(1)
	end
	setStatus(if result.valid then "Click to start a new build   [G] turn" else result.reason)
end

-- A click that missed the active vehicle: switch to another build, or start one
local function onClickOutside()
	local floor, other = aimOutside()
	if other then
		Remotes.SelectVehicle:FireServer(other:GetAttribute("VehicleId"))
		startingFresh = false
	elseif floor and tool.kind == "item" and not Links.spec(tool.id) then
		local result = resolveStart(floor.Position)
		if result and result.valid then
			Remotes.StartBuild:FireServer(tool.id, floor.Position, turns, GridState.snap(), material, paint)
			startingFresh = false
		elseif result then
			setStatus(result.reason)
		end
	end
end

-- Ghost preview for the item under the cursor (and its mirror copies)
local function updateGhosts(vehicle: Model, deltaTime: number)
	if tool.kind ~= "item" then
		GridOverlay.hide() -- the grid is only drawn while placing
	end
	if tool.kind == "move" then
		Ghost.hideFrom(1)
		VehicleDrag.update(vehicle, aim, deltaTime)
		setStatus(
			if VehicleDrag.isDragging()
				then "Drag to move   [scroll or R/T] raise / lower   [Q/E] rotate"
				else "Drag the vehicle to move it   [Q/E] rotate   [R/T] raise / lower"
		)
		return
	end

	if tool.kind == "remove" then
		Ghost.hideFrom(1)
		RemoveTool.update(vehicle, aim)
		local count = RemoveTool.count()
		setStatus(
			if count
				then `Release to remove {count} part{if count == 1 then "" else "s"}{if mirrorOn then " (and mirrored)" else ""}   [right-click] cancel`
				else "Click a part to remove it, or drag a box over several"
		)
		return
	end

	if tool.kind == "edit" then
		Ghost.hideFrom(1)
		local shift = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
		if shift or editSelect.vehicle then
			editSelect:update(vehicle, aim, false)
		else
			editSelect:cancel()
		end
		if EditTool.count() > 1 then
			setStatus(`Selected {EditTool.count()} parts: drag one of them to move them all`)
			return
		end
		local size = EditTool.describe()
		local how = if EditTool.mode() == "resize" then "a cube to resize" else "a ring to rotate"
		setStatus(if size then `Selected {size}: drag the part to move, {how}` else "Click a part to edit it")
		return
	end

	if tool.kind == "paint" then
		Ghost.hideFrom(1)
		paintSelect:update(vehicle, aim, mirrorArg())
		local count = paintSelect:count()
		local colour = if paint then `#{paint}` else "its default colour"
		local look = if colourOnly then colour else Materials.Items[material].Name .. (if paint then `, {colour}` else "")
		setStatus(
			if count
				then `Release to paint {count} block{if count == 1 then "" else "s"}: {look}   [right-click] cancel`
				else `Click a block, or drag a box, to paint it: {look}`
		)
		return
	end

	if tool.kind == "channel" then
		Ghost.hideFrom(1)
		setStatus(`Click a hinge, motor or piston to put it in group {tool.channel}`)
		return
	end

	if tool.kind == "props" then
		Ghost.hideFrom(1)
		Inspector.update(vehicle, aim)
		setStatus(
			if #Inspector.selected() > 0
				then "Change settings on the right   [Shift] add to the selection"
				else "Click a part, or drag a box over several"
		)
		return
	end

	local hit = aim(vehicle)
	if tool.kind == "item" and Links.spec(tool.id) then
		local snap = GridState.snap()
		if hit then
			GridOverlay.show(vehicle, hit.Instance, hit.Position, hit.Normal, snap)
		else
			GridOverlay.hide()
		end
		setStatus(LinkTool.update(vehicle, hit, tool.id, snap))
		return
	end
	if tool.kind == "item" and not hit then
		updateStartGhost()
		return
	end
	if tool.kind ~= "item" or not hit then
		Ghost.hideFrom(1)
		GridOverlay.hide()
		setStatus(if tool.kind == "item" then "Aim at your vehicle" else "Click a part")
		return
	end

	local snap = GridState.snap()
	GridOverlay.show(vehicle, hit.Instance, hit.Position, hit.Normal, snap)
	local result = Placement.resolve(vehicle, tool.id, hit.Instance, hit.Position, hit.Normal, turns, snap)
	if not result.valid then
		if result.cframe then
			-- legal spot, but occupied: show where it would have gone, in red
			Ghost.show(1, tool.id, result.cframe, false, material, paint)
		else
			Ghost.hideFrom(1)
		end
		Ghost.hideFrom(2)
		setStatus(result.reason)
		return
	end
	Ghost.show(1, tool.id, result.cframe, true, material, paint)

	-- the copies land on whichever parts mirror the one under the cursor
	local plane = if mirrorOn then mirrorPlane else nil
	local copies, missing = Mirror.targets(vehicle, tool.id, hit.Instance, hit.Position, hit.Normal, turns, plane, snap)
	local shown = 1
	for _, copy in copies do
		if copy.result.valid then
			shown += 1
			Ghost.show(shown, tool.id, copy.result.cframe, true, material, paint)
		end
	end
	Ghost.hideFrom(shown + 1)
	local gridText = `grid {GridState.label()}`
	setStatus(
		if missing
			then `Click to place   [G] turn   {gridText}   (mirror: {missing})`
			else `Click to place   [G] turn   {gridText}`
	)
end

-- Steps the part in hand to its next way round (spin, tip over, stand on end...)
local function turnPart()
	if tool.kind == "item" then
		turns = (turns + 1) % Placement.turnCount(tool.id)
	end
end

local function currentHints()
	local keys = Config.Keys
	local list = {}
	-- Build mode's palette has the left side, so hints go in the column at the bottom right unless
	-- `side` says "middle" (see Hints)
	local function add(key: any, text: string, side: string?)
		table.insert(list, { key = key, text = text, side = side or "right" })
	end
	-- mirroring applies to placing, removing, editing and the wheel flags
	local function addMirror()
		add(keys.Mirror, if mirrorOn then `Mirror: {Mirror.LABELS[mirrorPlane]}` else "Mirror: off")
		add({ Enum.KeyCode.LeftShift, keys.Mirror }, "Switch plane")
	end

	-- the grid applies to placing and to editing parts
	local function addGrid()
		add(keys.GridSize, `Grid: {GridState.label()}`)
		add({ Enum.KeyCode.LeftShift, keys.GridSize }, `Anchor: {if GridState.anchor() == "part" then "part" else "core"}`)
		add(keys.FreePlace, "Hold: no grid")
	end

	if state == "build" then
		if tool.kind == "paint" then
			add("LMB", "Paint (drag for a box)", "middle")
			add(keys.Remove, "Remove", "middle")
		elseif tool.kind == "remove" then
			add("LMB", "Remove (drag for a box)")
			add(keys.Remove, "Back to placing")
		else
			add("LMB", "Place", "middle")
			add(keys.TurnPart, "Turn part", "middle")
			add(keys.Remove, "Remove", "middle")
		end
		add(keys.Pick, "Pick part")
		addMirror()
		addGrid()
	elseif state == "edit" then
		local grab = if EditTool.mode() == "resize" then "Drag to move / resize" else "Drag to move / rotate"
		add("LMB", if EditTool.selected() then grab else "Select part")
		add(Enum.KeyCode.LeftShift, "Hold: click or box-select several")
		addMirror()
		addGrid()
	elseif state == "wheels" then
		add("LMB", if tool.kind == "flag" then `Toggle {tool.flag}` else "Toggle")
		addMirror()
	elseif state == "groups" then
		add("LMB", if tool.kind == "channel" then `Put in group {tool.channel}` else "Set group")
		addMirror()
	elseif state == "props" then
		add("LMB", "Select (drag for a box)")
		add(Enum.KeyCode.LeftShift, "Hold: add to selection")
		addMirror()
	elseif state == "move" then
		add("LMB", "Drag vehicle")
		add("Scroll", "Raise / lower (dragging)")
		add({ keys.RotateLeft, keys.RotateRight }, "Rotate")
		add({ keys.Raise, keys.Lower }, "Raise / lower")
	end

	-- what you are doing stays in the middle. The six mode keys are shown as one keycap, "1-6", so the
	-- column stays narrow.
	local function keyLabel(key: Enum.KeyCode): string
		local name = UserInputService:GetStringForKeyCode(key)
		return if name ~= "" then name else key.Name
	end
	add(`{keyLabel(keys.States.build)}-{keyLabel(keys.States.props)}`, "Mode", "right")
	add(keys.Reset, "Flip upright", "right")
	add(keys.Enter, "Drive", "right")
	add(keys.Build, "Exit build", "right")
	return list
end

-- Closes the builder when the character walks out of their build zone, and brings it back when they
-- walk in. Only crossing the edge does anything, so the build key still opens it from outside.
local function watchZone()
	local inside = true -- with no zone of your own (a place without any) you never leave it
	local zone = Zones.owned(player.UserId)
	if zone then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root then
			return -- between lives
		end
		-- height doesn't count, so jumping or flying over your own zone keeps the menu open
		local offset = zone.CFrame:PointToObjectSpace(root.Position)
		local margin = if insideZone then Config.Zones.MenuMargin else 0
		inside = math.abs(offset.X) <= zone.Size.X / 2 + margin and math.abs(offset.Z) <= zone.Size.Z / 2 + margin
	end
	if inside ~= insideZone then
		insideZone = inside
		menuHidden = not inside
	end
end

local function onFrame(deltaTime: number)
	watchZone()
	local vehicle = myVehicle()
	local building = vehicle ~= nil and vehicle:GetAttribute("Building") == true

	if building or vehicle == nil then
		startingFresh = false
	end
	local starting = not building and freeToStart(vehicle)
	ZoneOutline.show(building or starting) -- stays up while the menu is closed, to find your way back
	if menuHidden then
		building, starting = false, false -- no menu, previews or build tools
	end
	ui:setVisible(building or starting)
	ui:setDrivetrain(vehicle and vehicle:GetAttribute("Drivetrain"))
	if building or starting then
		Hints.set("build", currentHints())
	else
		Hints.clear("build")
	end
	Markers.sync(vehicle, building)

	if not building or tool.kind ~= "edit" then
		EditTool.clear()
		editSelect:cancel()
	end
	if not building or tool.kind ~= "remove" then
		RemoveTool.clear()
	end
	if not building or tool.kind ~= "move" then
		VehicleDrag.clear()
	end
	if not building or tool.kind ~= "paint" then
		paintSelect:cancel()
	end
	if not building or tool.kind ~= "props" then
		Inspector.clear()
		PropertiesPanel.hide()
	end

	if building and tool.kind == "edit" then
		EditTool.update()
	end
	if building and tool.kind == "props" then
		PropertiesPanel.update(Inspector.selected())
	end
	LoaderPreview.update(if building then vehicle else nil)
	LinkLines.update(if building then vehicle else nil)
	if not building or tool.kind ~= "item" or not Links.spec(tool.id) then
		LinkTool.clear()
	end

	if not (building or starting) then
		PartInfo.close()
	end
	PartInfo.update()
	if not (building or starting) or state ~= "build" then
		PartInfo.hideTooltip() -- a hidden button never reports the mouse leaving
	end

	if building then
		updateGhosts(vehicle, deltaTime)
	elseif starting and tool.kind == "item" then
		updateStartGhost()
	else
		Ghost.hideFrom(1)
		GridOverlay.hide()
	end
end

-- set while the right button is down, to tell a click from a camera drag
local rightPress: { time: number, look: Vector3 }? = nil

-- A right click on a placed part opens (or closes) its info box
local function onRightClick()
	local press = rightPress
	rightPress = nil
	if not press or menuHidden or os.clock() - press.time > 0.3 then
		return
	end
	if workspace.CurrentCamera.CFrame.LookVector:Dot(press.look) < 0.9999 then
		return -- the camera was turned
	end
	if LinkTool.cancel() then
		return -- it called off a two-click placement
	end
	local vehicle = myVehicle()
	if not vehicle or vehicle:GetAttribute("Building") ~= true then
		return
	end
	local hit = aim(vehicle)
	local itemId = hit and hit.Instance:GetAttribute("ItemId")
	if hit and itemId then
		PartInfo.toggle(itemId, hit.Instance)
	else
		PartInfo.close()
	end
end

local function onClick()
	if menuHidden then
		return
	end
	local vehicle = myVehicle()
	if not vehicle or vehicle:GetAttribute("Building") ~= true then
		if freeToStart(vehicle) then
			onClickOutside()
		end
		return
	end

	if tool.kind == "move" then
		local grabbed = aim(vehicle)
		if grabbed then
			VehicleDrag.begin(vehicle, grabbed.Position) -- the cursor is on the vehicle: pick it up
		end
		return
	end

	if tool.kind == "edit" then
		if EditTool.isHovering() then
			return -- the click belongs to a handle
		end
		local picked = aim(vehicle)
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift) then
			editSelect:begin(vehicle, if picked then picked.Instance :: BasePart else nil)
			return -- added to the selection when the button is let go
		end
		if picked and (picked.Instance:GetAttribute("Uid") or 0) > 1 then -- any placed part, not the core or seat
			if not EditTool.grab(picked.Instance) then
				EditTool.select(picked.Instance)
			end
			EditTool.beginDrag(picked) -- hold and drag to move it
		else
			EditTool.clear()
		end
		return
	end

	if tool.kind == "props" or tool.kind == "paint" then
		local picked = aim(vehicle)
		local part = if picked then picked.Instance :: BasePart else nil
		if tool.kind == "props" then
			Inspector.begin(vehicle, part)
		else
			paintSelect:begin(vehicle, part)
		end
		return -- what was picked is decided when the button is let go
	end

	if tool.kind == "remove" then
		RemoveTool.begin(vehicle) -- what it removes is decided when the button is let go
		return
	end

	local hit = aim(vehicle)
	if tool.kind == "item" and Links.spec(tool.id) then
		if hit then
			LinkTool.click(vehicle, hit, tool.id, GridState.snap())
		else
			local _, other = aimOutside()
			if other then
				onClickOutside() -- clicked another build: switch to it
			end
		end
		return
	end
	if not hit then
		if tool.kind == "item" then
			onClickOutside()
		end
		return
	end

	if tool.kind == "item" then
		Remotes.Place:FireServer(tool.id, hit.Instance, hit.Position, hit.Normal, mirrorArg(), turns, GridState.snap(), material, paint)
	elseif tool.kind == "channel" then
		local kind = hit.Instance:GetAttribute("Kind")
		if kind == "hinge" or kind == "motor" or kind == "piston" or kind == "ram" or kind == "hingehead" then
			Remotes.SetChannel:FireServer(hit.Instance, tool.channel, mirrorArg())
		end
	elseif tool.kind == "flag" and hit.Instance:GetAttribute("Kind") == "wheel" then
		Remotes.ToggleFlag:FireServer(hit.Instance, tool.flag, mirrorArg())
	end
end

local function onRelease()
	VehicleDrag.endDrag()
	EditTool.endDrag()
	local added, boxed = editSelect:finish()
	if added then
		EditTool.add(added, not boxed)
	end
	Inspector.finish(
		UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
	)
	local painted = paintSelect:finish()
	if painted and #painted > 0 then
		Remotes.SetMaterial:FireServer(painted, if colourOnly then "keep" else material, mirrorArg(), paint)
	end
	if RemoveTool.finish() ~= "click" then
		return
	end
	local vehicle = myVehicle()
	if not vehicle or vehicle:GetAttribute("Building") ~= true then
		return
	end
	local hit = aim(vehicle)
	if hit then
		Remotes.Remove:FireServer(hit.Instance, mirrorArg())
	else
		onClickOutside() -- clicked another build: switch to it
	end
end

-- The Remove key: to the Remove tool from any tab, and back to the last part from there
local function toggleRemove()
	local removing = tool.kind == "remove"
	setState("build")
	setTool(if removing then lastItem else "remove")
end

-- Takes the part under the cursor as the one to place, material and all
local function pickPart(vehicle: Model)
	local hit = aim(vehicle)
	local part = hit and hit.Instance
	if part and part:GetAttribute("Kind") == "hingehead" then
		local link = part:FindFirstChild("Base")
		part = link and link:IsA("ObjectValue") and link.Value
	end
	local picked = part and part:GetAttribute("MaterialId")
	if picked then -- a block or shape: take its colour too
		paint = part:GetAttribute("Paint")
		ui:setPaint(paint)
	end
	if tool.kind == "paint" then
		if picked and Materials.Items[picked] then
			material = picked
			ui:setMaterial(picked)
		end
		return
	end
	local id = part and part:GetAttribute("ItemId")
	if not part or not id or not Catalog.Items[id] then
		return
	end
	setState("build")
	setTool("item:" .. id)
	turns = 0
	if picked and Materials.Items[picked] then
		material = picked
		ui:setMaterial(picked)
	end
end

-- sign is +1 / -1; the step size comes from Config.Move
local function sendTransform(kind: string, sign: number)
	local step = if kind == "rotate" then Config.Move.RotateStep else Config.Move.LiftStep
	if not VehicleDrag.isDragging() then
		Remotes.TransformVehicle:FireServer(kind, sign * step)
	elseif kind == "rotate" then
		VehicleDrag.rotate(sign * step)
	else
		VehicleDrag.lift(sign * step)
	end
end

-- The driver's client owns the vehicle's physics, so the server alone can't stop it
local function killMomentum(vehicle: Model)
	for _, part in vehicle:GetDescendants() do
		if part:IsA("BasePart") then
			part.AssemblyLinearVelocity = Vector3.zero
			part.AssemblyAngularVelocity = Vector3.zero
		end
	end
end

local function setEditMode(newMode: string)
	EditTool.setMode(newMode)
	ui:setEditMode(EditTool.mode())
end

local function onKey(keyCode: Enum.KeyCode)
	local vehicle = myVehicle()
	local keys = Config.Keys
	-- these leave build mode or move the vehicle: put down what is held first
	if keyCode == keys.Build or keyCode == keys.Enter or keyCode == keys.Reset then
		VehicleDrag.endDrag()
	end
	if keyCode == keys.Build then
		if menuHidden then
			-- open it again from outside the zone
			menuHidden = false
			local building = vehicle ~= nil and vehicle:GetAttribute("Building") == true
			if building or not vehicle or not Zones.holds(vehicle) then
				panelOpen = true
				startingFresh = vehicle ~= nil and not building
				return
			end
		end
		if vehicle then
			local entering = vehicle:GetAttribute("Building") ~= true
			if entering and not Zones.holds(vehicle) then
				-- can't build on this one out here: open the palette to start another instead
				startingFresh = not (startingFresh and panelOpen)
				panelOpen = true
				return
			end
			if entering then
				killMomentum(vehicle)
			end
			Remotes.SetBuilding:FireServer(entering)
		else
			panelOpen = not panelOpen
		end
	elseif keyCode == keys.Enter and vehicle then
		Remotes.EnterVehicle:FireServer()
	elseif keyCode == keys.Reset and vehicle then
		killMomentum(vehicle)
		Remotes.ResetVehicle:FireServer()
	elseif menuHidden then
		return -- the other build keys do nothing while the builder is closed
	elseif (vehicle and vehicle:GetAttribute("Building") == true) or freeToStart(vehicle) then
		if keyCode == keys.Mirror then
			if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift) then
				nextMirrorPlane()
			else
				setMirror(not mirrorOn)
			end
			return
		end

		if keyCode == keys.GridSize then
			if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift) then
				GridState.toggleAnchor()
			else
				GridState.cycleSize(1)
			end
			return
		end

		local building = vehicle ~= nil and vehicle:GetAttribute("Building") == true
		-- Removing the last part takes the build with it, with the Remove tool still in hand: the key
		-- must still get you back to placing, though there is nothing left to remove
		if keyCode == keys.Remove and (building or tool.kind == "remove") then
			toggleRemove()
			return
		elseif keyCode == keys.Pick and vehicle and building then
			pickPart(vehicle)
			return
		end

		if keyCode == keys.Parts then
			setState("build")
			ui:togglePicker()
			return
		end

		for name, key in keys.States do
			if keyCode == key then
				setState(name)
				return
			end
		end

		if state == "build" then
			if keyCode == keys.TurnPart then
				turnPart()
			end
		elseif state == "edit" then
			if keyCode == keys.EditMode then -- not shown in the hints: the panel buttons do the same
				setEditMode(if EditTool.mode() == "resize" then "rotate" else "resize")
			elseif keyCode == keys.ScaleUp then
				EditTool.scale(2)
			elseif keyCode == keys.ScaleDown then
				EditTool.scale(0.5)
			elseif keyCode == keys.NudgeLeft then
				EditTool.nudge("left")
			elseif keyCode == keys.NudgeRight then
				EditTool.nudge("right")
			elseif keyCode == keys.NudgeAway then
				EditTool.nudge("away")
			elseif keyCode == keys.NudgeToward then
				EditTool.nudge("toward")
			elseif keyCode == keys.Raise then
				EditTool.nudge("up")
			elseif keyCode == keys.Lower then
				EditTool.nudge("down")
			end
		elseif state == "move" then
			if keyCode == keys.RotateLeft then
				sendTransform("rotate", 1)
			elseif keyCode == keys.RotateRight then
				sendTransform("rotate", -1)
			elseif keyCode == keys.Raise then
				sendTransform("lift", 1)
			elseif keyCode == keys.Lower then
				sendTransform("lift", -1)
			end
		end
	end
end

function BuildController.init()
	Hints.init()
	ui = BuildUI.new({
		onTool = setTool,
		onPart = function(id: string)
			setState("build")
			setTool("item:" .. id)
		end,
		onState = setState,
		onMirror = setMirror,
		onMirrorPlane = nextMirrorPlane,
		onGridSize = function()
			GridState.cycleSize(1)
		end,
		onGridAnchor = GridState.toggleAnchor,
		onDrivetrain = function(mode)
			Remotes.SetDrivetrain:FireServer(mode)
		end,
		onTransform = sendTransform,
		onEdit = function(kind, value)
			if kind == "rotate" then
				EditTool.rotate(value)
			elseif kind == "scale" then
				EditTool.scale(value)
			elseif kind == "nudge" then
				EditTool.nudge(value)
			end
		end,
		onEditMode = setEditMode,
		onMaterial = function(id)
			material = id
			ui:setMaterial(id)
		end,
		onPaint = function(hex)
			paint = hex
			ui:setPaint(hex)
		end,
		onColourOnly = function()
			colourOnly = not colourOnly
			ui:setColourOnly(colourOnly)
		end,
		onAngleStep = function()
			ui:setAngleStep(EditTool.cycleAngleStep())
		end,
		onTurn = turnPart,
		onDrive = function()
			Remotes.EnterVehicle:FireServer()
		end,
		onDestroy = function()
			Remotes.DestroyVehicle:FireServer()
		end,
	})
	Garage.init()
	VehicleDrag.init()
	SettingsMenu.init()
	EditTool.init(ui.gui, mirrorArg)
	RemoveTool.init(ui.gui, mirrorArg)
	Inspector.init(ui.gui, mirrorArg)
	LoaderPreview.init()
	paintSelect = BoxSelect.new(ui.gui, Color3.fromRGB(80, 200, 230), paintable)
	editSelect = BoxSelect.new(ui.gui, Color3.fromRGB(70, 130, 220), function(_vehicle: Model, part: BasePart): BasePart?
		if (part:GetAttribute("Uid") or 0) <= 1 then
			return nil -- the core and seat stay put
		end
		local link = part:GetAttribute("Kind") == "hingehead" and part:FindFirstChild("Base")
		return if link and link:IsA("ObjectValue") then link.Value :: BasePart? else part
	end)
	PropertiesPanel.init({
		onSet = Inspector.set,
		onNudge = Inspector.nudge,
		onToggle = Inspector.toggle,
		onReset = Inspector.reset,
	})
	setState("build")
	setEditMode("resize")
	ui:setMirror(mirrorOn, mirrorPlane)
	GridState.onChanged(function()
		ui:setGrid(GridState.size(), GridState.anchor())
	end)
	ui:setGrid(GridState.size(), GridState.anchor())

	Remotes.Notify.OnClientEvent:Connect(function(text)
		noticeUntil = os.clock() + NOTICE_SECONDS
		ui:setStatus(tostring(text), true)
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			onClick()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			RemoveTool.cancel()
			Inspector.cancel()
			paintSelect:cancel()
			if tool.kind ~= "remove" then
				rightPress = { time = os.clock(), look = workspace.CurrentCamera.CFrame.LookVector }
			end
		elseif input.UserInputType == Enum.UserInputType.Keyboard then
			onKey(input.KeyCode)
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			onRelease()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			onRightClick()
		end
	end)

	RunService.RenderStepped:Connect(onFrame)
end

return BuildController