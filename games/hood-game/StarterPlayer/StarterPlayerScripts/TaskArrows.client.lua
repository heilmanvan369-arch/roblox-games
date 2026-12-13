--[[
	TASK ARROWS (LocalScript, StarterPlayerScripts)
	A trail of glowing chevrons on the floor from you to your next job step
	(PizzaShift sets the player's GuideTarget). Re-plotted about once a second; gone once you're there.
]]

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local MAX_ARROWS = 18
local SPACING = 3.2
local ARRIVED = 7
local COLOR = Color3.fromRGB(255, 200, 60)

local folder = Instance.new("Folder")
folder.Name = "TaskArrows"
folder.Parent = workspace.CurrentCamera

-- a flat chevron: two thin bars meeting at the tip
local pool = {}
for i = 1, MAX_ARROWS do
	local m = Instance.new("Model")
	for side = -1, 1, 2 do
		local bar = Instance.new("Part")
		bar.Anchored, bar.CanCollide, bar.CanQuery, bar.CanTouch, bar.CastShadow = true, false, false, false, false
		bar.Material = Enum.Material.Neon
		bar.Color = COLOR
		bar.Size = Vector3.new(0.28, 0.05, 1.3)
		bar:SetAttribute("Side", side)
		bar.Parent = m
	end
	m.Parent = nil
	pool[i] = m
end

local points = {}

local groundParams = RaycastParams.new()
local function floorAt(pos)
	groundParams.FilterDescendantsInstances = { folder, player.Character }
	local hit = workspace:Raycast(pos + Vector3.new(0, 3, 0), Vector3.new(0, -10, 0), groundParams)
	return hit and hit.Position.Y or pos.Y - 2.5
end

-- spread arrows evenly along the path
local function layout(path)
	points = {}
	local carry = 1.5
	for i = 1, #path - 1 do
		local a, b = path[i], path[i + 1]
		local seg = b - a
		local len = Vector3.new(seg.X, 0, seg.Z).Magnitude
		local d = carry
		while d < len and #points < MAX_ARROWS do
			local p = a + seg * (d / len)
			table.insert(points, { pos = Vector3.new(p.X, floorAt(p) + 0.08, p.Z), dir = Vector3.new(seg.X, 0, seg.Z).Unit })
			d += SPACING
		end
		carry = d - len
		if #points >= MAX_ARROWS then
			break
		end
	end
end

local busy = false
local function replot()
	local target = player:GetAttribute("GuideTarget")
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if typeof(target) ~= "Vector3" or not root or (humanoid and humanoid.SeatPart) then
		points = {}
		return
	end
	local flat = Vector3.new(target.X - root.Position.X, 0, target.Z - root.Position.Z)
	if flat.Magnitude < ARRIVED then
		points = {}
		return
	end
	local from = root.Position - Vector3.new(0, 2.5, 0)
	local path = { from, target }
	if flat.Magnitude < 260 then
		local p = PathfindingService:CreatePath({ AgentRadius = 1.5, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 4 })
		local ok = pcall(p.ComputeAsync, p, from, target)
		if ok and p.Status == Enum.PathStatus.Success then
			path = {}
			for _, w in p:GetWaypoints() do
				table.insert(path, w.Position)
			end
		end
	end
	layout(path)
end

local clock = 1
RunService.RenderStepped:Connect(function(dt)
	clock += dt
	if clock >= 1 and not busy then
		clock = 0
		busy = true
		task.spawn(function()
			replot()
			busy = false
		end)
	end
	-- the trail ripples toward the target
	local t = os.clock()
	for i, m in pool do
		local pt = points[i]
		if pt then
			local base = CFrame.lookAt(pt.pos, pt.pos + pt.dir)
			for _, bar in m:GetChildren() do
				local side = bar:GetAttribute("Side")
				bar.CFrame = base * CFrame.new(side * 0.42, 0, 0.2) * CFrame.Angles(0, side * math.rad(40), 0)
				bar.Transparency = 0.15 + 0.55 * (0.5 + 0.5 * math.sin(t * 6 - i * 0.7))
			end
			m.Parent = folder
		else
			m.Parent = nil
		end
	end
end)
