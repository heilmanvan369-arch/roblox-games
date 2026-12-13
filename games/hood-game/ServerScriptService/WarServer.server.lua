--[[
	WAR - the front end and the two teams (Script, ServerScriptService)

	- The menu (WarClient) asks here: CREATE LOBBY, JOIN RANDOM, join a friend. In Studio
	  (or when you're already inside a lobby server) CREATE / JOIN just start you right here.
	- Nobody gets a body until they've picked from the menu (MinionGame only loads players
	  with InMatch set).
	- The viewing room: a sealed glass box far outside the map. While you wait there you
	  can't be hurt, you run fast and kicks hit 10x harder. After a random 20-110 s
	  (WarDials) the shift starts and everyone drops in at their team's spawn.
	- Teams: DOMINO'S (attack, spawn inside the Domino's) and PIZZERIA (defend, keep their
	  jobs, spawn in the pizzeria lot). Split evenly; a lone player is always pizzeria.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Teams = game:GetService("Teams")

local warDials = ReplicatedStorage:WaitForChild("WarDials")
local function W(name, default)
	local v = warDials:GetAttribute(name)
	if v == nil then
		return default
	end
	return v
end
local gameState = ReplicatedStorage:WaitForChild("GameState")
local notifyRemote = ReplicatedStorage:WaitForChild("MinionNotify")

local DOMINOS = Teams:WaitForChild("Domino's")
local PIZZERIA = Teams:WaitForChild("Pizzeria")

local remote = ReplicatedStorage:FindFirstChild("WarAction") or Instance.new("RemoteFunction")
remote.Name = "WarAction"
remote.Parent = ReplicatedStorage

local function hook(class, name)
	local h = ServerStorage:FindFirstChild(name) or Instance.new(class)
	h.Name = name
	h.Parent = ServerStorage
	return h
end
local spawnHook = hook("BindableFunction", "WarSpawnFor") -- MinionGame asks where a body goes
local startHook = hook("BindableEvent", "WarStart") -- we tell MinionGame when the wait is over

local function notify(player, text)
	notifyRemote:FireClient(player, text)
end

-- a real lobby server (made by CREATE / JOIN RANDOM) or just here (Studio, or a plain public server)
local IN_STUDIO = RunService:IsStudio()
local IS_LOBBY_SERVER = game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
local lobbySize = 16

------------------------------------------------------------------
-- The viewing room
------------------------------------------------------------------

local ROOM = Vector3.new(135, 110, -480) -- floor centre; the glass wall faces the town (+Z)
local ROOM_W, ROOM_H, ROOM_D = 70, 24, 40
local room = workspace:FindFirstChild("ViewingRoom")
if room then
	room:Destroy()
end
room = Instance.new("Model")
room.Name = "ViewingRoom"
local function slab(name, size, pos, color, material, transparency)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = CFrame.new(pos)
	p.Anchored = true
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Transparency = transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CastShadow = false
	p:SetAttribute("Unbreakable", true)
	p.Parent = room
	return p
end
local WALL = Color3.fromRGB(32, 30, 38)
slab("Floor", Vector3.new(ROOM_W + 4, 2, ROOM_D + 4), ROOM - Vector3.new(0, 1, 0), Color3.fromRGB(58, 52, 64), Enum.Material.Concrete)
slab("Roof", Vector3.new(ROOM_W + 4, 2, ROOM_D + 4), ROOM + Vector3.new(0, ROOM_H + 1, 0), WALL)
slab("Back", Vector3.new(ROOM_W + 4, ROOM_H, 2), ROOM + Vector3.new(0, ROOM_H / 2, -ROOM_D / 2 - 1), WALL)
slab("Left", Vector3.new(2, ROOM_H, ROOM_D + 4), ROOM + Vector3.new(-ROOM_W / 2 - 1, ROOM_H / 2, 0), WALL)
slab("Right", Vector3.new(2, ROOM_H, ROOM_D + 4), ROOM + Vector3.new(ROOM_W / 2 + 1, ROOM_H / 2, 0), WALL)
slab("Sill", Vector3.new(ROOM_W + 4, 3, 2), ROOM + Vector3.new(0, 1.5, ROOM_D / 2 + 1), WALL)
-- the big window: plain see-through plastic so no kick or bullet can ever crack it
local glass = slab("Glass", Vector3.new(ROOM_W, ROOM_H - 3, 1), ROOM + Vector3.new(0, 3 + (ROOM_H - 3) / 2, ROOM_D / 2 + 1), Color3.fromRGB(170, 210, 235), Enum.Material.SmoothPlastic, 0.82)
glass.Reflectance = 0.05
for i = -1, 1 do
	local lamp = slab("Lamp", Vector3.new(6, 0.3, 6), ROOM + Vector3.new(i * 22, ROOM_H - 0.2, -4), Color3.fromRGB(255, 240, 210), Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Range = 40
	light.Brightness = 1.4
	light.Shadows = false
	light.Parent = lamp
end
local sign = slab("Sign", Vector3.new(30, 5, 0.4), ROOM + Vector3.new(0, ROOM_H - 6, -ROOM_D / 2 + 0.3), Color3.fromRGB(20, 18, 24))
local sg = Instance.new("SurfaceGui")
sg.Face = Enum.NormalId.Front
sg.PixelsPerStud = 20
sg.Parent = sign
local label = Instance.new("TextLabel")
label.Size = UDim2.fromScale(1, 1)
label.BackgroundTransparency = 1
label.Font = Enum.Font.GothamBlack
label.TextScaled = true
label.TextColor3 = Color3.fromRGB(255, 200, 80)
label.Text = "THE VIEWING ROOM  -  the shift starts soon"
label.Parent = sg
-- a few loose crates and balls to kick around while you wait
for i = 1, 10 do
	local ball = i > 7
	local p = Instance.new("Part")
	p.Name = ball and "Ball" or "Crate"
	p.Shape = ball and Enum.PartType.Ball or Enum.PartType.Block
	p.Size = ball and Vector3.new(5, 5, 5) or Vector3.new(4.5, 4.5, 4.5) -- chest high, so a kick connects
	p.Color = ball and Color3.fromRGB(230, 90, 60) or Color3.fromRGB(150, 110, 70)
	p.Material = ball and Enum.Material.SmoothPlastic or Enum.Material.WoodPlanks
	p.CFrame = CFrame.new(ROOM + Vector3.new(math.random(-28, 28), 3, math.random(-6, 14)))
	p.CustomPhysicalProperties = PhysicalProperties.new(0.4, 0.5, 0.4)
	p.Parent = room
end
room.Parent = workspace
for _, p in room:GetChildren() do
	if not p.Anchored then
		p:SetNetworkOwner(nil) -- the server moves them, so a 10x kick from anyone lands the same
	end
end
local ROOM_SPAWN = CFrame.lookAt(ROOM + Vector3.new(0, 3.5, -10), ROOM + Vector3.new(0, 3.5, 10))

local function inRoom(position)
	local rel = position - ROOM
	return math.abs(rel.X) < ROOM_W / 2 + 2 and math.abs(rel.Z) < ROOM_D / 2 + 3 and rel.Y > -6 and rel.Y < ROOM_H + 2
end

------------------------------------------------------------------
-- Team spawns (worked out once the map is built, every round)
------------------------------------------------------------------

local spots = { ["Domino's"] = {}, Pizzeria = {} }
local spotsDirty = true -- worked out again each time a new map goes up
local used = {}
gameState:GetAttributeChangedSignal("Phase"):Connect(function()
	spotsDirty = true
end)

local function clearSpots(minX, maxX, minZ, maxZ, floorY, step)
	local list = {}
	local ignore = { room }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	local overlap = OverlapParams.new()
	overlap.FilterType = Enum.RaycastFilterType.Exclude
	overlap.FilterDescendantsInstances = ignore
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Exclude
	ray.FilterDescendantsInstances = ignore
	for x = minX, maxX, step do
		for z = minZ, maxZ, step do
			local centre = Vector3.new(x, floorY + 3.2, z)
			if #workspace:GetPartBoundsInBox(CFrame.new(centre), Vector3.new(2.6, 5, 2.6), overlap) == 0 then
				local hit = workspace:Raycast(centre, Vector3.new(0, -6, 0), ray)
				if hit and hit.Instance.CanCollide then
					table.insert(list, hit.Position)
				end
			end
		end
	end
	return list
end

local function refreshSpots()
	if not spotsDirty and #spots["Domino's"] > 0 and #spots.Pizzeria > 0 then
		return
	end
	spotsDirty = false
	table.clear(used)
	-- inside the Domino's: the eating area and the kitchen behind the counter
	spots["Domino's"] = clearSpots(-412, -370, 57, 102, 3.4, 3.5)
	-- the pizzeria parking lot (the aisle by the parked carts)
	spots.Pizzeria = clearSpots(506, 540, -58, -12, 3.1, 3.5)
end

local function teamSpawn(player)
	refreshSpots()
	local list = spots[player.Team and player.Team.Name or "Pizzeria"] or spots.Pizzeria
	if #list == 0 then
		list = spots.Pizzeria
	end
	if #list == 0 then
		return nil
	end
	-- spread people out: the least-used spot, picked at random among ties
	local best, bestUse = nil, math.huge
	for _, p in list do
		local u = (used[p] or 0) + math.random() * 0.5
		if u < bestUse then
			best, bestUse = p, u
		end
	end
	used[best] = (used[best] or 0) + 1
	local face = player.Team == DOMINOS and Vector3.new(1, 0, 0) or Vector3.new(-1, 0, 0)
	return CFrame.lookAt(best + Vector3.new(0, 0.5, 0), best + Vector3.new(0, 0.5, 0) + face) * CFrame.new(0, -3.5, 0) -- MinionGame lifts it 3.5
end

spawnHook.OnInvoke = function(player)
	if gameState:GetAttribute("Phase") == "Playing" then
		return teamSpawn(player)
	end
	return ROOM_SPAWN * CFrame.new(math.random(-20, 20), -3.5, math.random(-4, 4))
end

------------------------------------------------------------------
-- Teams
------------------------------------------------------------------

local joinOrder = {}
local joinCounter = 0

local function inMatch()
	local list = {}
	for _, p in Players:GetPlayers() do
		if p:GetAttribute("InMatch") then
			table.insert(list, p)
		end
	end
	return list
end

local function setTeam(player, team)
	player.Team = team
	player:SetAttribute("WarTeam", team == DOMINOS and "Dominos" or "Pizzeria")
	if team == DOMINOS then
		player:SetAttribute("PizzaRole", nil) -- attackers don't work the shop
	end
end

local function teamCounts()
	local d, p = 0, 0
	for _, pl in inMatch() do
		if pl.Team == DOMINOS then
			d += 1
		elseif pl.Team == PIZZERIA then
			p += 1
		end
	end
	return d, p
end

local function pickTeam(player)
	local d, p = teamCounts()
	setTeam(player, d < p and DOMINOS or PIZZERIA) -- ties (and a lone player) go pizzeria
end

-- right before the drop: even the teams out (the newest arrivals move first, and people
-- who already picked a pizzeria job stay put if anyone else can go)
local function balanceTeams()
	local list = inMatch()
	for _, p in list do
		if p.Team ~= DOMINOS and p.Team ~= PIZZERIA then
			pickTeam(p)
		end
	end
	for _ = 1, #list do
		local d, p = teamCounts()
		-- even enough (1 apart is fine - a lone player who picked Domino's stays Domino's;
		-- one who didn't pick was already put on the pizzeria by pickTeam)
		if math.abs(d - p) <= 1 then
			break
		end
		local from = d > p and DOMINOS or PIZZERIA
		local to = from == DOMINOS and PIZZERIA or DOMINOS
		local pick, score = nil, -math.huge
		for _, pl in list do
			if pl.Team == from then
				-- who moves: people who didn't pick a side first, then the newest arrivals
				local s = (joinOrder[pl] or 0) - (pl:GetAttribute("PizzaRole") and 1000 or 0) - (pl:GetAttribute("TeamPicked") and 5000 or 0)
				if s > score then
					pick, score = pl, s
				end
			end
		end
		if not pick then
			break
		end
		setTeam(pick, to)
		notify(pick, "Teams evened out: you're on " .. to.Name:upper() .. ".")
	end
end

------------------------------------------------------------------
-- Getting into the match
------------------------------------------------------------------

local function enterMatch(player)
	if player:GetAttribute("InMatch") then
		return
	end
	joinCounter += 1
	joinOrder[player] = joinCounter
	pickTeam(player)
	player:SetAttribute("InMatch", true)
	player:LoadCharacter() -- the viewing room, or straight to your team if the shift is on
end

-- open lobby servers, so JOIN RANDOM can find one (only in a published game)
local lobbyMap = nil
pcall(function()
	lobbyMap = MemoryStoreService:GetSortedMap("OpenLobbies")
end)
local myCode = nil -- this server's access code, when it's a lobby someone created

local function publishLobby()
	if not lobbyMap or not myCode then
		return
	end
	local count = #Players:GetPlayers()
	pcall(function()
		if count >= lobbySize then
			lobbyMap:RemoveAsync(myCode)
		else
			lobbyMap:SetAsync(myCode, { code = myCode, size = lobbySize, count = count, at = os.time() }, 300)
		end
	end)
end

local function reserveAndGo(players, size)
	local ok, code = pcall(TeleportService.ReserveServer, TeleportService, game.PlaceId)
	if not ok then
		return false, "Couldn't make a lobby right now."
	end
	local options = Instance.new("TeleportOptions")
	options.ReservedServerAccessCode = code
	options:SetTeleportData({ war = true, code = code, size = size })
	local sent = pcall(TeleportService.TeleportAsync, TeleportService, game.PlaceId, players, options)
	if not sent then
		return false, "Couldn't send you to the lobby."
	end
	if lobbyMap then
		pcall(lobbyMap.SetAsync, lobbyMap, code, { code = code, size = size, count = #players, at = os.time() }, 300)
	end
	return true, "Making your lobby..."
end

local busy = {}
remote.OnServerInvoke = function(player, action, value, extra)
	if busy[player] then
		return false, "One sec..."
	end
	busy[player] = true
	local ok, a, b = pcall(function()
		if action == "Create" then
			local size = math.clamp(math.floor(tonumber(value) or 8), 1, W("LobbyMaxSize", 16))
			if IN_STUDIO or IS_LOBBY_SERVER or game.PlaceId == 0 then
				lobbySize = IS_LOBBY_SERVER and lobbySize or size
				enterMatch(player)
				return true, IN_STUDIO and "Studio: starting right here." or "Starting here."
			end
			return reserveAndGo({ player }, size)
		elseif action == "JoinRandom" then
			if IN_STUDIO or IS_LOBBY_SERVER or game.PlaceId == 0 or not lobbyMap then
				enterMatch(player)
				return true, IN_STUDIO and "Studio: starting right here." or "Starting here."
			end
			local okList, entries = pcall(lobbyMap.GetRangeAsync, lobbyMap, Enum.SortDirection.Ascending, 50)
			if okList and entries then
				for _, e in entries do
					local v = e.value
					if typeof(v) == "table" and v.code and (v.count or 0) < (v.size or 16) then
						local options = Instance.new("TeleportOptions")
						options.ReservedServerAccessCode = v.code
						options:SetTeleportData({ war = true, code = v.code, size = v.size })
						if pcall(TeleportService.TeleportAsync, TeleportService, game.PlaceId, { player }, options) then
							return true, "Joining a lobby..."
						end
					end
				end
			end
			return reserveAndGo({ player }, W("LobbyMaxSize", 16)) -- nothing open: make one
		elseif action == "Team" then
			-- the viewing room's DOMINO'S / PIZZERIA buttons: a side can't get more than 1 ahead
			if not player:GetAttribute("InMatch") or gameState:GetAttribute("Phase") ~= "Lobby" then
				return false, "Teams are locked once the shift starts."
			end
			local want = value == "Dominos" and DOMINOS or value == "Pizzeria" and PIZZERIA or nil
			if not want then
				return false, "?"
			end
			if player.Team == want then
				player:SetAttribute("TeamPicked", true)
				return true, "You're on " .. want.Name:upper() .. "."
			end
			local d, p = teamCounts()
			if player.Team == DOMINOS then
				d -= 1
			elseif player.Team == PIZZERIA then
				p -= 1
			end
			local mine, other = want == DOMINOS and d or p, want == DOMINOS and p or d
			if mine + 1 > other + 1 then
				return false, want.Name:upper() .. " is full - the teams have to stay even."
			end
			setTeam(player, want)
			player:SetAttribute("TeamPicked", true)
			return true, "You're on " .. want.Name:upper() .. "."
		elseif action == "JoinFriend" then
			if IN_STUDIO then
				return false, "Joining friends only works in the published game."
			end
			local placeId, jobId = tonumber(value), tostring(extra or "")
			if placeId ~= game.PlaceId or jobId == "" then
				return false, "They're not in this game right now."
			end
			if jobId == game.JobId then
				enterMatch(player)
				return true, "They're right here!"
			end
			local sent = pcall(TeleportService.TeleportToPlaceInstance, TeleportService, placeId, jobId, player)
			return sent, sent and "Joining your friend..." or "Couldn't join them (their lobby may be private)."
		end
		return false, "?"
	end)
	busy[player] = nil
	if not ok then
		warn("[War] " .. tostring(a))
		return false, "Something went wrong."
	end
	return a, b
end

Players.PlayerAdded:Connect(function(player)
	-- arrived through a lobby teleport: skip the menu, you already picked
	local data = player:GetJoinData().TeleportData
	if typeof(data) == "table" and data.war then
		if data.code then
			myCode = myCode or data.code
		end
		if data.size then
			lobbySize = math.clamp(tonumber(data.size) or 16, 1, 16)
		end
		player:SetAttribute("SkipMenu", true)
		task.defer(enterMatch, player)
	end
	publishLobby()
end)
Players.PlayerRemoving:Connect(function(player)
	joinOrder[player] = nil
	busy[player] = nil
	task.defer(publishLobby)
end)

------------------------------------------------------------------
-- Bodies: the room rules, and the team colour
------------------------------------------------------------------

local function onCharacter(player, character)
	if gameState:GetAttribute("Phase") ~= "Playing" then
		character:SetAttribute("ViewRoom", true)
		local shield = Instance.new("ForceField")
		shield.Name = "RoomShield"
		shield.Visible = false
		shield.Parent = character
	end
end
local function watch(player)
	player.CharacterAdded:Connect(function(c)
		onCharacter(player, c)
	end)
	if player.Character then
		onCharacter(player, player.Character)
	end
end
Players.PlayerAdded:Connect(watch)
for _, p in Players:GetPlayers() do
	watch(p)
end

-- cheap: twice a second
task.spawn(function()
	while true do
		task.wait(0.5)
		for _, p in Players:GetPlayers() do
			local c = p.Character
			local hum = c and c:FindFirstChildOfClass("Humanoid")
			local root = c and c:FindFirstChild("HumanoidRootPart")
			if hum and root and c:GetAttribute("ViewRoom") then
				if hum.Health > 0 and hum.Health < hum.MaxHealth then
					hum.Health = hum.MaxHealth
				end
				hum.WalkSpeed = W("ViewRoomWalkSpeed", 60)
				if not inRoom(root.Position) then
					c:PivotTo(ROOM_SPAWN) -- flung out somehow: back in you go
				end
			end
		end
		-- the loose props never leave the room either
		for _, prop in room:GetChildren() do
			if not prop.Anchored and not inRoom(prop.Position) then
				prop.AssemblyLinearVelocity = Vector3.zero
				prop.CFrame = CFrame.new(ROOM + Vector3.new(math.random(-20, 20), 4, math.random(-6, 10)))
			end
		end
	end
end)

------------------------------------------------------------------
-- The wait: a random 20-110 s once someone's in the room, then the drop
------------------------------------------------------------------

task.spawn(function()
	while true do
		task.wait(0.5)
		if gameState:GetAttribute("Phase") ~= "Lobby" or #inMatch() == 0 then
			gameState:SetAttribute("WarCountdown", nil)
			continue
		end
		local wait = math.random(W("ViewWaitMin", 20), W("ViewWaitMax", 110))
		local endAt = os.clock() + wait
		while gameState:GetAttribute("Phase") == "Lobby" and #inMatch() > 0 do
			local left = math.ceil(endAt - os.clock())
			gameState:SetAttribute("WarCountdown", math.max(0, left))
			if left <= 0 then
				break
			end
			task.wait(0.25)
		end
		if gameState:GetAttribute("Phase") == "Lobby" and #inMatch() > 0 then
			balanceTeams()
			gameState:SetAttribute("WarCountdown", 0)
			startHook:Fire()
			-- wait for the round to actually begin before counting again
			local t = os.clock()
			while gameState:GetAttribute("Phase") == "Lobby" and os.clock() - t < 15 do
				task.wait(0.25)
			end
		end
		publishLobby()
	end
end)

print("[War] Front end and teams are ready" .. (IN_STUDIO and " (Studio: CREATE / JOIN start right here)" or ""))
