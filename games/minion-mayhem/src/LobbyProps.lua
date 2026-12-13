--[[ LobbyProps (ModuleScript, ServerScriptService): the lobby's moving parts.
     * HOME paths: every HOME on levels 1-5 is a path of 10 numbered platforms. Every 10th
       platform has a slot machine with a chair: sit in it to spin a game-mode modifier that
       is added on top of that level's difficulty. Nothing picked = the plain level.
       Sitting down gives the same 3 safe seconds as the casino slots.
     * Slot machines: press the prompt, the screen zooms in and you pick a game and a
       level. You get 3 seconds where nobody can hit you, then you are fair game.
     * Level 1's fold-out ladder: punch or shove it and it topples (anyone on it falls).
       Anyone can set it back up: a 6.5 second full-body lift, and you can be hit while
       you do it. Get knocked down and you drop it. ]]
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local RagdollKit = require(ReplicatedStorage:WaitForChild("RagdollKit"))
local Config = require(ReplicatedStorage:WaitForChild("ChaosConfig"))
local CollectionService = game:GetService("CollectionService")

local P = {}
local SAFE_TIME = 3
local LIFT_TIME = 6.5

local function now()
	return workspace:GetServerTimeNow()
end

function P.isSafe(model)
	local player = Players:GetPlayerFromCharacter(model)
	return player ~= nil and (player:GetAttribute("SlotSafeUntil") or 0) > now()
end

------------------------------------------------------------------ HOME paths (built once, then saved in the place)
local rgb, V = Color3.fromRGB, Vector3.new
local function newPart(cls, name, size, cf, color, mat, parent, props)
	local p = Instance.new(cls)
	p.Name, p.Size, p.CFrame, p.Color, p.Material, p.Anchored = name, size, cf, color, mat or Enum.Material.SmoothPlastic, true
	p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
	for k, v in props or {} do
		p[k] = v
	end
	p.Parent = parent
	return p
end
local function face(part, normal, text, color)
	local g = Instance.new("SurfaceGui")
	g.Face, g.SizingMode, g.PixelsPerStud, g.LightInfluence = normal, Enum.SurfaceGuiSizingMode.PixelsPerStud, 30, 0
	g.Parent = part
	local l = Instance.new("TextLabel")
	l.Size, l.BackgroundTransparency, l.Font, l.TextScaled = UDim2.fromScale(1, 1), 1, Enum.Font.Bangers, true
	l.Text, l.TextColor3, l.TextStrokeTransparency = text, color or Color3.new(1, 1, 1), 0
	l.Parent = g
	return l
end

-- one slot machine with a chair, standing on a platform (top = the platform's top surface frame)
local function slotMachine(parent, top, pz, color, index)
	local cab = Instance.new("Model")
	cab.Name = "Mode Slot Machine"
	cab.Parent = parent
	local GOLD, RED = rgb(235, 185, 60), rgb(150, 22, 40)
	local back = top * CFrame.new(0, 0, -pz / 2 + 1.1) -- the cabinet sits at the back of the platform
	newPart("Part", "Slot Base", V(3.6, 1.6, 2), back * CFrame.new(0, 0.8, 0), rgb(110, 14, 28), nil, cab)
	newPart("Part", "Slot Body", V(3.4, 4.8, 1.8), back * CFrame.new(0, 4, 0), RED, nil, cab)
	newPart("Part", "Slot Trim", V(3.6, 0.3, 2), back * CFrame.new(0, 1.7, 0), GOLD, Enum.Material.Metal, cab, { CanCollide = false })
	newPart("Part", "Slot Trim", V(3.6, 0.3, 2), back * CFrame.new(0, 6.5, 0), GOLD, Enum.Material.Metal, cab, { CanCollide = false })
	local crown = newPart("Part", "Slot Crown", V(3.6, 1.2, 0.4), back * CFrame.new(0, 7.3, 0.6), color, Enum.Material.Neon, cab, { CanCollide = false })
	face(crown, Enum.NormalId.Back, "MODE SLOTS", Color3.new(1, 1, 1))
	-- the screen looks out at the chair (its front face points at the player)
	local spos = (back * CFrame.new(0, 4.6, 0.95)).Position
	local screen = newPart("Part", "Slot Screen", V(2.6, 1.8, 0.1), CFrame.lookAt(spos, spos + back.LookVector * -1), rgb(10, 10, 14), Enum.Material.Glass, cab, { CanCollide = false })
	CollectionService:AddTag(screen, "SlotScreen")
	local arm = newPart("Part", "Slot Lever", V(0.25, 2.2, 0.25), back * CFrame.new(1.95, 5, 0.2), rgb(200, 200, 205), Enum.Material.Metal, cab, { CanCollide = false })
	local knob = newPart("Part", "Slot Knob", V(0.7, 0.7, 0.7), arm.CFrame * CFrame.new(0, 1.2, 0), rgb(230, 30, 50), Enum.Material.SmoothPlastic, cab, { CanCollide = false, Shape = Enum.PartType.Ball })
	local light = Instance.new("PointLight")
	light.Color, light.Range, light.Brightness = color, 12, 1.5
	light.Parent = crown
	-- the chair, facing the machine
	local seatPos = (top * CFrame.new(0, 1.55, pz / 2 - 2.2)).Position
	local seatCF = CFrame.lookAt(seatPos, seatPos + back.LookVector * -1 * -1)
	local chair = Instance.new("Model")
	chair.Name = "Slot Chair"
	chair.Parent = cab
	local seat = newPart("Seat", "SlotSeat", V(2.4, 0.5, 2.4), seatCF, rgb(200, 30, 60), Enum.Material.Fabric, chair)
	seat:SetAttribute("PathIndex", index)
	newPart("Part", "Chair Back", V(2.4, 2.6, 0.4), seatCF * CFrame.new(0, 1.5, 1.1), rgb(170, 22, 48), Enum.Material.Fabric, chair)
	newPart("Part", "Chair Stem", V(0.5, 1.3, 0.5), seatCF * CFrame.new(0, -0.9, 0), rgb(200, 200, 205), Enum.Material.Metal, chair)
	newPart("Part", "Chair Foot", V(2, 0.2, 2), seatCF * CFrame.new(0, -1.5, 0), rgb(60, 60, 66), Enum.Material.Metal, chair)
	return seat, screen
end

-- turn every HOME rug (levels 1-5) into a path of numbered platforms
function P.BuildPaths(root)
	local count = Config.HomePlatforms or 10
	for _, pad in root:GetDescendants() do
		if not (pad:IsA("BasePart") and pad:GetAttribute("Home") and not pad:GetAttribute("Mode")) then
			continue
		end
		local name = "Path " .. pad:GetAttribute("Home")
		if pad.Parent:FindFirstChild(name) then
			continue -- already built (it is saved in the place)
		end
		local folder = Instance.new("Model")
		folder.Name = name
		local w, d = pad.Size.X, pad.Size.Z
		local cols = 2
		local rows = math.ceil(count / cols)
		local px, pz = math.min(6.5, w / cols - 1.5), math.min(6.5, d / rows - 1)
		local level = Config.Levels[pad:GetAttribute("Level") or 1]
		local color = level and level.Color or rgb(255, 255, 255)
		local base = pad.CFrame * CFrame.new(0, -pad.Size.Y / 2, 0)
		pad:SetAttribute("Cap", count)
		for i = 1, count do
			local col = (i - 1) // rows -- 1-5 up the left side, 6-10 up the right
			local row = (i - 1) % rows
			local x = (col - (cols - 1) / 2) * (w / cols)
			local z = d / 2 - (row + 0.5) * (d / rows)
			local slot = i % 10 == 0 -- every 10th space has a slot machine
			local plat = newPart("Part", "Platform " .. i, V(px, 0.7, pz), base * CFrame.new(x, 0.35, z), slot and color or color:Lerp(rgb(30, 28, 34), 0.55), slot and Enum.Material.Neon or Enum.Material.DiamondPlate, folder)
			plat:SetAttribute("PathIndex", i)
			local rim = newPart("Part", "Platform Rim", V(px + 0.4, 0.5, pz + 0.4), base * CFrame.new(x, 0.25, z), rgb(235, 185, 60), Enum.Material.Metal, folder, { CanCollide = false, CanQuery = false })
			rim.Transparency = 0
			face(plat, Enum.NormalId.Top, tostring(i), Color3.new(1, 1, 1))
			if slot then
				local top = plat.CFrame * CFrame.new(0, 0.35, 0)
				local seat = slotMachine(folder, top, pz, color, i)
				seat:SetAttribute("SlotHome", pad:GetAttribute("Home"))
			end
		end
		folder.Parent = pad.Parent
		-- a taller label so the modifier line fits
		local bill = pad:FindFirstChildOfClass("BillboardGui")
		if bill then
			bill.Size = UDim2.fromScale(18, 6)
		end
	end
end

function P.Init(ctx)
	local root, zones, msg, active = ctx.root, ctx.zones, ctx.msg, ctx.active
	local remote = ReplicatedStorage:FindFirstChild("LobbyProps") or Instance.new("RemoteEvent")
	remote.Name = "LobbyProps"
	remote.Parent = ReplicatedStorage
	P.BuildPaths(root)

	local function alive(character)
		local h = character and character:FindFirstChildOfClass("Humanoid")
		local r = character and character:FindFirstChild("HumanoidRootPart")
		if h and r and h.Health > 0 and not RagdollKit.IsRagdolled(character) then
			return h, r
		end
	end

	------------------------------------------------------------------ slot machines
	local options = {}
	for _, zone in zones do
		if zone.mode then
			table.insert(options, { key = zone.mode, title = zone.name, pass = zone.pad:GetAttribute("Pass") })
		end
	end
	local openAt = {}
	for _, d in root:GetDescendants() do
		if d:IsA("ProximityPrompt") and d.Name == "SlotPrompt" then
			d.Triggered:Connect(function(player)
				if not active() or not alive(player.Character) then
					return
				end
				openAt[player] = os.clock()
				player:SetAttribute("SlotSafeUntil", now() + SAFE_TIME)
				local screen = d.Parent.Parent:FindFirstChild("Slot Screen")
				remote:FireClient(player, "SlotOpen", screen or d.Parent, options, now() + SAFE_TIME)
			end)
		end
	end
	remote.OnServerEvent:Connect(function(player, kind, key, level)
		if kind == "SlotClose" then
			openAt[player] = nil
			player:SetAttribute("SlotSafeUntil", nil)
		elseif kind == "SlotPick" then
			if not openAt[player] or os.clock() - openAt[player] > 120 or not active() then
				return
			end
			openAt[player] = nil
			player:SetAttribute("SlotSafeUntil", nil)
			local _, r = alive(player.Character)
			if not r or typeof(key) ~= "string" then
				return
			end
			level = math.clamp(math.floor(tonumber(level) or 1), 1, 5)
			for _, zone in zones do
				if zone.mode == key then
					if #zone.seats == 0 and not zone.busy then
						zone.level = level -- first one on the tile picks how hard it is
						zone.pad:SetAttribute("Level", level)
					end
					local pad = zone.pad
					local spot = pad.Position + Vector3.new(math.random(-25, 25) / 10, 3.2, math.random(-25, 25) / 10)
					player.Character:PivotTo(CFrame.lookAt(spot, spot + Vector3.new(1, 0, 0)))
					msg:FireClient(player, ("%s, Chaos %d. Hold your tile!"):format(zone.name, zone.level))
					return
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		openAt[p] = nil
	end)

	------------------------------------------------------------------ the HOME path slot chairs
	local modOptions = {}
	for _, key in Config.ModifierOrder do
		local m = Config.Modifiers[key]
		table.insert(modOptions, { key = key, title = m.Title, text = m.Text })
	end
	local zoneByHome = {}
	for _, zone in zones do
		if not zone.mode then
			zoneByHome[zone.name] = zone
		end
	end
	local seated = {} -- [player] = { seat, zone }
	local function standUp(player, seat)
		local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local weld = seat:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
		if h then
			h.Sit = false
		end
		seat.Disabled = true -- so you don't drop straight back into it
		task.delay(1.5, function()
			seat.Disabled = false
		end)
	end
	for _, seat in root:GetDescendants() do
		if not (seat:IsA("Seat") and seat.Name == "SlotSeat") then
			continue
		end
		local zone = zoneByHome[seat:GetAttribute("SlotHome") or ""]
		local screen = seat.Parent.Parent:FindFirstChild("Slot Screen")
		local sitter
		seat:GetPropertyChangedSignal("Occupant"):Connect(function()
			local h = seat.Occupant
			local player = h and Players:GetPlayerFromCharacter(h.Parent)
			if sitter and sitter ~= player then
				local old = sitter
				sitter = nil
				seated[old] = nil
				if zone and zone.choosing == old then
					zone.choosing = nil
				end
				old:SetAttribute("SlotSafeUntil", nil)
				remote:FireClient(old, "SlotForceClose")
			end
			if not player or not zone then
				return
			end
			if not active() or zone.busy then
				task.defer(standUp, player, seat)
				return
			end
			sitter = player
			seated[player] = { seat = seat, zone = zone }
			zone.choosing = player -- the HOME countdown holds while someone is choosing
			player:SetAttribute("SlotSafeUntil", now() + SAFE_TIME) -- same protection as the casino slots
			-- give the chooser a few seconds if the countdown is nearly done
			if zone.timer and zone.timer - os.clock() < 8 then
				zone.timer = os.clock() + 8
			end
			remote:FireClient(player, "SlotOpen", screen or seat, modOptions, now() + SAFE_TIME, {
				fixedLevel = zone.level,
				home = zone.name,
				current = zone.modifier or "None",
			})
		end)
	end
	remote.OnServerEvent:Connect(function(player, kind, key)
		local s = seated[player]
		if s and (kind == "SlotClose" or kind == "ModPick") and s.zone.choosing == player then
			s.zone.choosing = nil
		end
		if kind == "SlotClose" and s then
			seated[player] = nil
			player:SetAttribute("SlotSafeUntil", nil)
			standUp(player, s.seat)
		elseif kind == "ModPick" and s then
			seated[player] = nil
			player:SetAttribute("SlotSafeUntil", nil)
			if typeof(key) == "string" and Config.Modifiers[key] and active() and not s.zone.busy then
				local zone = s.zone
				zone.modifier = key ~= "None" and key or nil
				zone.pad:SetAttribute("Modifier", zone.modifier)
				local text = key == "None" and ("HOME %s: no modifier, plain Chaos %d"):format(zone.name, zone.level)
					or ("%s added %s to HOME %s (Chaos %d)!"):format(player.DisplayName, Config.Modifiers[key].Title, zone.name, zone.level)
				for _, p in Players:GetPlayers() do
					if p == player or table.find(zone.seats, p) then
						msg:FireClient(p, text)
					end
				end
			end
			standUp(player, s.seat)
		end
	end)
	Players.PlayerRemoving:Connect(function(p)
		local s = seated[p]
		if s and s.zone.choosing == p then
			s.zone.choosing = nil
		end
		seated[p] = nil
	end)
	-- a chooser who gets knocked out of the chair, or whose HOME launches, stops choosing
	RunService.Heartbeat:Connect(function()
		for p, s in seated do
			local gone = s.seat.Occupant == nil or not p.Parent
			if gone or s.zone.busy or not active() then
				seated[p] = nil
				if s.zone.choosing == p then
					s.zone.choosing = nil
				end
				p:SetAttribute("SlotSafeUntil", nil)
				if p.Parent then
					remote:FireClient(p, "SlotForceClose")
					if not gone then
						standUp(p, s.seat)
					end
				end
			end
		end
	end)

	------------------------------------------------------------------ the fold-out ladder
	local ladder = root:FindFirstChild("FoldLadder", true)
	if not ladder or not ladder.PrimaryPart then
		return
	end
	local hinge = ladder.PrimaryPart
	local prompt = hinge:FindFirstChild("SetUpPrompt")
	local climb = ladder:FindFirstChild("LadderClimb")
	local standCF = ladder:GetAttribute("StandCF") or hinge.CFrame
	-- lying down: tipped outward over its front feet
	local function poseAt(down) -- 0 standing ... 1 flat on the floor
		return standCF * CFrame.new(0, 0, 2.6) * CFrame.Angles(down * math.rad(84), 0, 0) * CFrame.new(0, 0, -2.6)
	end
	local state = ladder:GetAttribute("Standing") == false and 1 or 0
	local lifting -- { player, character, start, saved }
	local anim = Instance.new("NumberValue")
	anim.Value = state
	anim.Changed:Connect(function(v)
		ladder:PivotTo(poseAt(v))
	end)
	local function setState(standing)
		ladder:SetAttribute("Standing", standing)
		if climb then
			climb.CanCollide = standing
			climb.CanQuery = standing
		end
		if prompt then
			prompt.Enabled = not standing and not lifting
		end
	end
	setState(state == 0)
	ladder:PivotTo(poseAt(state))

	local function topple(by)
		if ladder:GetAttribute("Standing") ~= true or lifting then
			return
		end
		setState(false)
		local tw = TweenService:Create(anim, TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Value = 1 })
		tw:Play()
		remote:FireAllClients("LadderFall", hinge.Position, 0.85)
		-- anyone up on it comes down with it
		local out = standCF.LookVector * -1
		for _, p in Players:GetPlayers() do
			local h, r = alive(p.Character)
			if h and p ~= by then
				local rel = standCF:PointToObjectSpace(r.Position)
				if math.abs(rel.X) < 3.5 and math.abs(rel.Z) < 4.5 and rel.Y > 3 then
					ctx.knockDown(p.Character, (Vector3.new(-out.X, 0, -out.Z) * -22) + Vector3.new(0, 18, 0), 2.4)
				end
			end
		end
		if by then
			msg:FireClient(by, "You knocked the ladder over!")
		end
	end

	local function restore(job)
		local h = job.character:FindFirstChildOfClass("Humanoid")
		if h then
			h.WalkSpeed, h.JumpHeight, h.AutoRotate = job.saved.speed, job.saved.jump, true
		end
		job.character:SetAttribute("LadderLift", nil)
	end
	local function drop(why)
		local job = lifting
		lifting = nil
		if job then
			restore(job)
			if why and job.player.Parent then
				msg:FireClient(job.player, why)
			end
		end
		setState(false)
		TweenService:Create(anim, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Value = 1 }):Play()
		remote:FireAllClients("LadderFall", hinge.Position, 0.4)
	end

	if prompt then
		prompt.Triggered:Connect(function(player)
			if lifting or ladder:GetAttribute("Standing") ~= false or not active() then
				return
			end
			local character = player.Character
			local h, r = alive(character)
			if not h then
				return
			end
			-- stand beside the feet, facing along the fallen ladder
			local out = (standCF.LookVector * -1)
			local flatOut = Vector3.new(out.X, 0, out.Z).Unit
			local spot = (standCF * CFrame.new(-2.9, 0, 3.6)).Position
			local stand = r.Size.Y / 2 + h.HipHeight
			character:PivotTo(CFrame.lookAt(spot + Vector3.new(0, stand, 0), spot + Vector3.new(0, stand, 0) + flatOut))
			lifting = { player = player, character = character, start = now(), saved = { speed = h.WalkSpeed, jump = h.JumpHeight } }
			h.WalkSpeed, h.JumpHeight, h.AutoRotate = 0, 0, false
			character:SetAttribute("LadderLift", lifting.start)
			prompt.Enabled = false
			remote:FireAllClients("LadderLift", character, lifting.start)
		end)
	end

	RunService.Heartbeat:Connect(function()
		local job = lifting
		if not job then
			return
		end
		local h = alive(job.character)
		if not job.player.Parent or not job.character.Parent or not h then
			drop(job.player.Parent and "You got hit and dropped the ladder!" or nil)
			return
		end
		if not active() then
			drop()
			return
		end
		local t = now() - job.start
		-- grab low, heave the top end up overhead, walk it upright, settle the feet
		local a = math.clamp((t - 1.3) / 3.6, 0, 1)
		a = a * a * (3 - 2 * a)
		local wobble = t > 1.3 and t < 5.2 and math.sin(t * 9) * 0.015 or 0
		anim.Value = math.clamp(1 - a + wobble, 0, 1)
		if t >= LIFT_TIME then
			lifting = nil
			restore(job)
			anim.Value = 0
			setState(true)
			msg:FireClient(job.player, "Ladder's up. Climb!")
		end
	end)

	-- punches and shoves that hit nobody can still hit the ladder
	function P.hit(player, rootPart, look)
		if ladder:GetAttribute("Standing") ~= true then
			return false
		end
		local reach = rootPart.Position + look * 3
		local rel = standCF:PointToObjectSpace(reach)
		if math.abs(rel.X) < 3.5 and math.abs(rel.Z) < 4.5 and rel.Y > -3 and rel.Y < 8 then
			topple(player)
			return true
		end
		return false
	end
end

function P.hit()
	return false
end

return P
