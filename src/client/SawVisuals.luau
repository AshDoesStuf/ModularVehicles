-- Cosmetic: spins the blade of every running saw (the "blade" details, see shared/Details)

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage:WaitForChild("Vehicles").Config)

local SawVisuals = {}

local SPEED = 25 -- rad/s

local bases = setmetatable({}, { __mode = "k" }) -- each weld's resting C0

function SawVisuals.init()
	local angle = 0
	RunService.RenderStepped:Connect(function(dt)
		angle = (angle + SPEED * dt) % (2 * math.pi)
		-- turns about the blade's centre, on the saw's local X axis
		local centre = CFrame.new(0, Config.Melee.Saw.Reach, 0)
		local spin = centre * CFrame.Angles(angle, 0, 0) * centre:Inverse()
		for _, vehicle in CollectionService:GetTagged(Config.Tags.Vehicle) do
			for _, saw in vehicle:GetChildren() do
				if saw:GetAttribute("Kind") ~= "saw" or not saw:GetAttribute("Active") then
					continue
				end
				for _, detail in saw:GetChildren() do
					local weld = detail:GetAttribute("Role") == "blade" and detail:FindFirstChildOfClass("Weld")
					if weld then
						bases[weld] = bases[weld] or weld.C0
						weld.C0 = spin * bases[weld]
					end
				end
			end
		end
	end)
end

return SawVisuals
