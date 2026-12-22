--[[
	Modal
	Puts a menu's panel in a window in the middle of the screen, with a title, a close button and the
	game dimmed behind it. The menu keeps showing and hiding its own panel; the window follows.
]]

local Players = game:GetService("Players")

local Modal = {}

local BACKGROUND = Color3.fromRGB(28, 31, 40)

-- Returns the frame the menu should put its rows in: inset from both sides, clear of the scroll bar
function Modal.wrap(panel: ScrollingFrame, title: string, close: () -> ()): Frame
	-- under the Garage and Settings buttons (DisplayOrder 11), so they stay clickable
	local gui = Instance.new("ScreenGui")
	gui.Name = `Vehicle{title}Modal`
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 10

	local backdrop = Instance.new("TextButton") -- clicking outside the window closes it
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
	backdrop.BackgroundTransparency = 0.5
	backdrop.BorderSizePixel = 0
	backdrop.AutoButtonColor = false
	backdrop.Text = ""
	backdrop.Modal = true -- frees the mouse in first person
	backdrop.Visible = panel.Visible
	backdrop.Activated:Connect(close)
	backdrop.Parent = gui

	local window = Instance.new("TextButton") -- a button so that clicks don't fall through to the backdrop
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromScale(0.9, 0.8)
	window.BackgroundColor3 = BACKGROUND
	window.BorderSizePixel = 0
	window.AutoButtonColor = false
	window.Text = ""
	window.Parent = backdrop
	Instance.new("UICorner", window).CornerRadius = UDim.new(0, 12)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(640, 640)
	limit.Parent = window

	local heading = Instance.new("TextLabel")
	heading.Position = UDim2.fromOffset(16, 0)
	heading.Size = UDim2.new(1, -64, 0, 44)
	heading.BackgroundTransparency = 1
	heading.Font = Enum.Font.GothamBold
	heading.TextSize = 18
	heading.TextColor3 = Color3.new(1, 1, 1)
	heading.TextXAlignment = Enum.TextXAlignment.Left
	heading.Text = title
	heading.Parent = window

	local exit = Instance.new("TextButton")
	exit.Position = UDim2.new(1, -40, 0, 8)
	exit.Size = UDim2.fromOffset(28, 28)
	exit.BackgroundColor3 = Color3.fromRGB(48, 52, 64)
	exit.BorderSizePixel = 0
	exit.Font = Enum.Font.GothamBold
	exit.TextSize = 14
	exit.TextColor3 = Color3.new(1, 1, 1)
	exit.Text = "X"
	exit.Activated:Connect(close)
	exit.Parent = window
	Instance.new("UICorner", exit).CornerRadius = UDim.new(0, 6)

	panel.AnchorPoint = Vector2.zero
	panel.Position = UDim2.fromOffset(8, 44)
	panel.Size = UDim2.new(1, -16, 1, -52)
	panel.BackgroundTransparency = 1
	-- keep rows clear of the scroll bar: reserve its space, plus a gap
	panel.ScrollingDirection = Enum.ScrollingDirection.Y
	panel.ScrollBarThickness = 6
	panel.VerticalScrollBarInset = Enum.ScrollBarInset.Always
	panel.Parent = window

	-- a fixed inner width instead of UIPadding, which didn't keep rows off the scroll bar
	local padding = panel:FindFirstChildOfClass("UIPadding")
	if padding then
		padding:Destroy()
	end
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.fromOffset(12, 8)
	body.Size = UDim2.new(1, -32, 0, 0) -- 12 on the left, 20 before the scroll bar
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.BackgroundTransparency = 1
	body.Parent = panel
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		backdrop.Visible = panel.Visible
	end)

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return body
end

return Modal
