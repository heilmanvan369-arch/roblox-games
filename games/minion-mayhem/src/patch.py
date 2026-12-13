import re,sys,itertools
B='base/'; S='src/'
rd=lambda p: open(p,encoding='utf8').read()
g=rd(B+'MinionGame.server.lua'); c=rd(B+'MinionClient.client.lua')
def rep(t,a,b,n=1):
    if t.count(a)!=n: sys.exit(f'PATCH MISS {t.count(a)}x: {a[:90]!r}')
    return t.replace(a,b)
# ---- server
g=rep(g,'local BreakKit = require(ReplicatedStorage:WaitForChild("BreakKit"))\n','''local BreakKit = require(ReplicatedStorage:WaitForChild("BreakKit"))
local Core = require(script.Parent:WaitForChild("MinionCore"))
local Chaos = require(ReplicatedStorage:WaitForChild("ChaosConfig"))
local Destruct = require(script.Parent:WaitForChild("Destruct"))
''')
g=rep(g,'local function makeGun()\n\tlocal tool = Instance.new("Tool")\n\ttool.Name = "Couch Blaster"','''local function makeGun(kind)
	local info = Chaos.Weapons[kind or "Pistol"]
	local GUN_ORANGE = info.Color
	local tool = Instance.new("Tool")
	tool.Name = info.Name
	tool:SetAttribute("Weapon", kind or "Pistol")''')
g=rep(g,'''	tool:SetAttribute("Ammo", D("MagSize"))
	tool:SetAttribute("MagSize", D("MagSize"))''','''	local mag0 = (kind and kind ~= "Pistol") and info.Mag or D("MagSize")
	tool:SetAttribute("Ammo", mag0)
	tool:SetAttribute("MagSize", mag0)''')
g=rep(g,'''	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = Vector3.new(0, 0.36, -1.15)''','''	-- bigger guns get a chunky candy-coloured barrel with a white stripe
	if info.Size > 1 then
		local fat = info.Explosive and 0.9 or 0.45
		local tube = gunPart(tool, "Long Barrel", Vector3.new(fat, fat, info.Size * 1.2), info.Color)
		weldTo(handle, tube, CFrame.new(0, 0.36, -0.6 - info.Size * 0.4))
		for i = 0, 1 do
			local band = gunPart(tool, "Band", Vector3.new(fat + 0.06, fat + 0.06, 0.16), Color3.new(1, 1, 1))
			weldTo(handle, band, CFrame.new(0, 0.36, -0.7 - info.Size * (0.35 + i * 0.35)))
		end
	end
	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = Vector3.new(0, 0.36, -0.15 - info.Size)''')
g=rep(g,'local function giveGun(player)\n\tlocal gun = makeGun()','local function giveGun(player, kind)\n\tlocal gun = makeGun(kind)')
# minions
g=rep(g,'local function spawnMinion()\n','local function spawnMinion(opts)\n\topts = opts or {}\n')
g=rep(g,'''	local minion = buildMinion(position)
	minion.Parent = minionsFolder''','''	if opts.position then
		position = opts.position
	end
	local minion = buildMinion(position)
	if opts.elite then
		Core.makeElite(minion)
	end
	Core.scaryFace(minion)
	minion.Parent = minionsFolder''')
g=rep(g,'''		lastSeen = {}, -- [player] = time it last saw you
	}''','''		lastSeen = {}, -- [player] = time it last saw you
	}
	if opts.elite then
		brains[minion].speedMul *= 1.15
	end
	if opts.horde then
		brains[minion].horde = true -- hunts the nearest player from anywhere
		brains[minion].flank = 0
	end''')
g=rep(g,'''		aware = math.clamp(aware, 0, 1)
		brain.awareness''','''		if brain.horde and info == nearest then
			seen, aware = true, 1
		end
		aware = math.clamp(aware, 0, 1)
		brain.awareness''')
g=rep(g,'	local best, bestAwareness = nil, 0\n','''	local best, bestAwareness = nil, 0
	local nearest, nearestDist = nil, math.huge
	if brain.horde then
		for _, info in players do
			local d = (info.root.Position - root.Position).Magnitude
			if d < nearestDist then
				nearest, nearestDist = info, d
			end
		end
		if brain.chasing and nearest and brain.chasing.player ~= nearest.player then
			brain.chasing = nil
		end
	end
''')
g=rep(g,'''	brains[minion] = nil
	Debris:AddItem(minion, 8)''','''	brains[minion] = nil
	if Core.onMinionDown then
		task.spawn(Core.onMinionDown, minion, minion:GetAttribute("LastAttacker"))
	end
	Debris:AddItem(minion, 8)''')
# player damage taken
g=rep(g,'local function splatThrough(minion, character)\n\tlocal humanoid = character:FindFirstChildOfClass("Humanoid")','''local function splatThrough(minion, character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local victim = Players:GetPlayerFromCharacter(character)
	local hurt = D("HitDamage") * (1 - (victim and victim:GetAttribute("Armor") or 0)) * (minion:GetAttribute("Elite") and 1.4 or 1)
	if victim and humanoid.Health - hurt <= 0 and (victim:GetAttribute("SecondWind") or 0) > 0 then
		victim:SetAttribute("SecondWind", victim:GetAttribute("SecondWind") - 1)
		hurt = math.max(0, humanoid.Health - 1)
		notify(victim, "SECOND HELPING! You're still in it!")
	end''')
g=rep(g,'humanoid.Health - D("HitDamage") <= 0','humanoid.Health - hurt <= 0')
g=rep(g,'humanoid:TakeDamage(D("HitDamage"))','humanoid:TakeDamage(hurt)')
g=rep(g,'''	if math.random() < D("EatChance") then
		eat''','''	local p = Players:GetPlayerFromCharacter(character)
	if math.random() < D("EatChance") and not (p and (p:GetAttribute("SecondWind") or 0) > 0) then
		eat''')
# shooting
g=rep(g,'local function damageMinion(player, minion, hit, direction)\n\tlocal humanoid = minion:FindFirstChildOfClass("Humanoid")','''local function damageMinion(player, minion, hit, direction, base)
	local humanoid = minion:FindFirstChildOfClass("Humanoid")
	minion:SetAttribute("LastAttacker", player.UserId)
	base = (base or D("BodyDamage")) * (1 + (player:GetAttribute("GunMul") or 0)) * (gameState:GetAttribute("PlayerDamage") or 1)
	local hardcore = gameState:GetAttribute("Hardcore") == true
	if hardcore then
		base = math.max(base, math.ceil(humanoid.MaxHealth / 3)) -- 3 body shots
	end
	gunFxRemote:FireAllClients("Gore", hit, hit.Position, direction)''')
g=rep(g,'if math.random() < D("HeadshotKillChance") then','if hardcore or (not minion:GetAttribute("Elite") and base >= 15 and math.random() < D("HeadshotKillChance")) then')
g=rep(g,'humanoid:TakeDamage(D("HeadshotDamage"))','humanoid:TakeDamage(math.max(base * 2.2, 8))')
g=rep(g,'humanoid:TakeDamage(D("BodyDamage"))','humanoid:TakeDamage(base)')
# settings menu hooks: screen shake can be turned off, field of view follows the player's pick
c=rep(c,'\tif cameraShake > 0.01 then\n\t\toffset *=','\tif cameraShake > 0.01 and player:GetAttribute("NoShake") then\n\t\tcameraShake = 0\n\tend\n\tif cameraShake > 0.01 then\n\t\toffset *=')
c=rep(c,'\tcamera.FieldOfView = baseFov - 7 * s\n','\tcamera.FieldOfView = (player:GetAttribute("Fov") or baseFov) - 7 * s\n')
# touch: guns shoot at the crosshair (screen centre), not where the thumb tapped
c=rep(c,'''	local mouse = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)''','''	local mouse = UserInputService:GetMouseLocation()
	if UserInputService.PreferredInput == Enum.PreferredInput.Touch then
		mouse = camera.ViewportSize / 2
	end
	local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)''')
c=rep(c,'TweenService:Create(camera, back, { FieldOfView = baseFov }):Play()','TweenService:Create(camera, back, { FieldOfView = player:GetAttribute("Fov") or baseFov }):Play()')
# hitmarker: tell the shooter they connected (headshot / kill flags)
g=rep(g,'''			RagdollKit.Ragdoll(minion, { FlingPower = D("BodyFling") * 0.5, FlingUp = 0.2, SpinPower = 6, GetUpAfter = 1.2 }, direction)
		end
	end
end
''','''			RagdollKit.Ragdoll(minion, { FlingPower = D("BodyFling") * 0.5, FlingUp = 0.2, SpinPower = 6, GetUpAfter = 1.2 }, direction)
		end
	end
	if headshot then
		player:SetAttribute("Headshots", (player:GetAttribute("Headshots") or 0) + 1)
	end
	gunFxRemote:FireClient(player, "Hit", nil, headshot, humanoid.Health <= 0)
end
''')
g=rep(g,'	gunFxRemote:FireAllClients("Reload", tool, D("ReloadTime"))\n	task.delay(D("ReloadTime"), function()','''	local reloadTime = D("ReloadTime") * (1 - (player:GetAttribute("ReloadMul") or 0))
	gunFxRemote:FireAllClients("Reload", tool, reloadTime)
	task.delay(reloadTime, function()''')
g=rep(g,'(lastShot[player] or 0) + 0.15 > now','(lastShot[player] or 0) + (Chaos.Weapons[tool:GetAttribute("Weapon") or "Pistol"] or Chaos.Weapons.Pistol).Gap * 0.9 > now')
a=g.index('	rayParams.FilterDescendantsInstances = { character, workspace.Debris }\n	local result = workspace:Raycast(head.Position, direction * 300')
b=g.index('-- Which minions does a kick or swing actually connect with?')
g=g[:a]+'''	local info = Chaos.Weapons[tool:GetAttribute("Weapon") or "Pistol"] or Chaos.Weapons.Pistol
	makeNoise(head.Position, D("ShotNoise"), player)
	local cal = Chaos.Calibers[info.Caliber or "9mm"] or Chaos.Calibers["9mm"]
	for pellet = 1, info.Pellets do
		local s = info.Spread
		local dir = (direction + Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2 * s).Unit
		-- one round: it can punch through thin walls and keep going, losing punch each time
		local from, travelled, pen, power, firstHit = head.Position, 0, cal.Pen, 1, nil
		local skip = { character, workspace.Debris }
		for leg = 1, 4 do
			rayParams.FilterDescendantsInstances = skip
			local result = workspace:Raycast(from, dir * (300 - travelled), rayParams)
			if leg == 1 then
				gunFxRemote:FireAllClients("Fire", tool, result and result.Position or head.Position + dir * 300, dir, result and result.Instance, result and result.Normal)
			end
			if not result then
				break
			end
			travelled += (result.Position - from).Magnitude
			local hit = result.Instance
			local target = getCharacter(hit)
			-- rounds lose damage past their effective range
			local falloff = math.clamp(1 - (travelled - cal.Range) / cal.Range, 0.45, 1)
			if info.Explosive then
				Core.explode(player, result.Position, info.Explosive, info.Damage)
				break
			elseif target and target.Parent == minionsFolder then
				damageMinion(player, target, hit, dir, info.Damage * power * falloff)
				break
			elseif Destruct.isWall(hit) then
				local left, thick = Destruct.bullet(hit, result.Position, dir, cal, pen)
				if left <= 0 then
					break
				end
				pen, power = left, power * 0.7
				from = result.Position + dir * (thick + 0.15)
				table.insert(skip, hit)
			elseif BreakKit.IsBreakable(hit) then
				BreakKit.Impact(hit, result.Position, dir * D("BulletPower") * cal.Knock, D("BulletPower") * cal.Knock)
				break
			else
				if not hit.Anchored and not target then
					pcall(hit.ApplyImpulse, hit, dir * hit.AssemblyMass * 15 * cal.Knock)
				end
				break
			end
		end
	end
end

-- Party Rocket and bomb blasts: hurt minions, never players
function Core.explode(player, position, radius, damage)
	gunFxRemote:FireAllClients("Boom", position, radius)
	makeNoise(position, 120, player)
	local seen = {}
	for _, part in workspace:GetPartBoundsInRadius(position, radius) do
		local minion = getCharacter(part)
		if minion and minion.Parent == minionsFolder then
			if not seen[minion] then
				seen[minion] = true
				local away = part.Position - position
				away = away.Magnitude > 0.1 and away.Unit or Vector3.yAxis
				minion:SetAttribute("LastHitDir", away)
				minion:SetAttribute("LastHitPower", 70)
				minion:SetAttribute("LastHitHeadshot", false)
				minion:SetAttribute("LastAttacker", player and player.UserId)
				local h = minion:FindFirstChildOfClass("Humanoid")
				if h.Health > 0 then
					h:TakeDamage(gameState:GetAttribute("Hardcore") and 1e5 or damage)
					if h.Health > 0 then
						RagdollKit.Ragdoll(minion, { FlingPower = 60, FlingUp = 0.4, SpinPower = 10, GetUpAfter = 2 }, away)
					end
				end
			end
		end
	end
	Destruct.blast(position, radius * 0.6, damage)
	local broken = 0
	for _, part in workspace:GetPartBoundsInRadius(position, radius * 0.6) do
		if broken < 25 and BreakKit.IsBreakable(part) then
			broken += 1
			BreakKit.Impact(part, position, (part.Position - position).Unit * 90, 90)
		end
	end
	if Core.onExplosion then
		Core.onExplosion(position, radius, player)
	end
end

'''+g[b:]
# melee
g=rep(g,'local function hitMinion(minion, limb, look, power, damage, lift, attacker, melee)\n','''local function hitMinion(minion, limb, look, power, damage, lift, attacker, melee)
	local hitter = Players:GetPlayerFromCharacter(attacker)
	if hitter then
		power *= 1 + (hitter:GetAttribute("MeleeMul") or 0)
		damage *= gameState:GetAttribute("PlayerDamage") or 1
		minion:SetAttribute("LastAttacker", hitter.UserId)
	end
	if minion:GetAttribute("Elite") then
		power *= 0.7
	end
	gunFxRemote:FireAllClients("Gore", limb, limb.Position, look)
	if Core.onHeavyHit and hitter and power >= D("DramaPower") * 0.8 then
		task.spawn(Core.onHeavyHit, hitter, minion, limb.Position)
	end
''')
g=rep(g,'if melee and math.random() < D("KnockoutChance") then','if melee and math.random() < D("KnockoutChance") + (hitter and hitter:GetAttribute("Knockout") or 0) then')
# spawning / boot
g=rep(g,'		player:SetAttribute("Reserve", 0) -- fresh life, no spare ammo','		player:SetAttribute("Reserve", player:GetAttribute("BonusAmmo") or 0) -- fresh life')
g=rep(g,'for _, name in { "Store", "Mansion" } do\n\tlocal loose','for _, name in { "Store", "Mansion" } do\n\tlocal loose') 
a=g.index('-- Lobby settings: anyone in the lobby'); b=g.index('local function loadEveryone()')
g=g[:a]+'''-- Lobby settings: pick a Chaos level and press START (used in Studio and as a backup lobby)
local startRequested = false
lobbyRemote.OnServerEvent:Connect(function(player, action, value)
	if gameState:GetAttribute("Phase") ~= "Lobby" then
		return
	end
	if action == "Chaos" and typeof(value) == "number" and Chaos.Levels[value] then
		gameState:SetAttribute("ChaosLevel", value)
	elseif action == "Start" then
		startRequested = true
		gameState:SetAttribute("StartedBy", player.DisplayName)
	end
end)

'''+g[b:]
a=g.index('while #Players:GetPlayers() == 0 do')
g=g[:a]+'''while #Players:GetPlayers() == 0 do
	task.wait(0.5)
end

Core.D, Core.dials, Core.state = D, dialsFolder, gameState
Core.notify, Core.notifyAll, Core.setStatus = notify, function(t) notifyRemote:FireAllClients(t) end, setStatus
Core.fx, Core.makeRemote, Core.popup = gunFxRemote, makeRemote, popup
Core.minions, Core.brains, Core.buildMinion, Core.spawnMinion = minionsFolder, brains, buildMinion, spawnMinion
Core.aliveMinions, Core.clearMinions = aliveMinionCount, clearMinions
Core.isAlive, Core.alivePlayers, Core.getCharacter = isAlive, alivePlayers, getCharacter
Core.makeGun, Core.giveGun, Core.makeBat, Core.addReserve = makeGun, giveGun, makeBat, addReserve
Core.BreakKit, Core.RagdollKit = BreakKit, RagdollKit
Destruct.Init(BreakKit, Core, Chaos)
Core.clock, Core.damageMinion, Core.shoot, Core.swing, Core.kick = clock, damageMinion, shoot, swing, kick
function Core.prepareMap()
	if not resetMap("Store") then
		return false
	end
	setupDoors()
	setupChairs()
	hideGuns()
	placeBats()
	return true
end
function Core.load(player)
	player:LoadCharacter()
end
Core.loadEveryone = loadEveryone
function Core.startWasPressed()
	local was = startRequested or gameState:GetAttribute("TowerLaunch") == true -- the lab tower lobby starts matches too
	startRequested = false
	gameState:SetAttribute("TowerLaunch", nil)
	return was
end
require(script.Parent:WaitForChild("ChaosMatch")).Run(Core)
'''
g=rep(g,"""		if root and isAlive(character) then
			table.insert(list""","""		if root and isAlive(character) and not player:GetAttribute("Escaped") then
			table.insert(list""")
g=rep(g,'function Core.load(player)','''function Core.restock() -- refill the hiding spots between rounds
	for _, d in workspace.Store:GetDescendants() do
		if d.Name == "SearchPrompt" then
			d:Destroy()
		end
	end
	hideGuns()
	placeBats()
end
function Core.load(player)''')
# ---- client
c=rep(c,'(STANCE_SPEED[stance] or (16 + momentum)) * math.max(limp, 0.35)','(STANCE_SPEED[stance] or (16 + momentum)) * math.max(limp, 0.35) * (1 + (player:GetAttribute("SpeedMul") or 0))\n\t\thumanoid.UseJumpPower = true\n\t\thumanoid.JumpPower = 50 * (1 + (player:GetAttribute("JumpMul") or 0))')
c=rep(c,'''	tool.Activated:Connect(function()
		actionRemote:FireServer("Shoot", aimPoint())
	end)''','''	local info = Chaos.Weapons[tool:GetAttribute("Weapon") or "Pistol"] or Chaos.Weapons.Pistol
	local holding, lastFired = false, 0
	local function fire()
		if os.clock() - lastFired < info.Gap then
			return
		end
		lastFired = os.clock()
		actionRemote:FireServer("Shoot", aimPoint())
		if (tool:GetAttribute("Ammo") or 0) > 0 and not tool:GetAttribute("Reloading") then
			recoilKick += math.rad(info.Recoil)
			if Feel.shot then Feel.shot(info) end
		end
	end
	tool.Activated:Connect(function()
		holding = true
		fire()
		while info.Auto and holding and tool.Parent == player.Character do
			task.wait(info.Gap)
			fire()
		end
	end)
	tool.Deactivated:Connect(function()
		holding = false
	end)''')
c=rep(c,'local splatFx, startKickAnim, kickHitFx -- defined further down\n','''local splatFx, startKickAnim, kickHitFx -- defined further down
local Chaos = require(ReplicatedStorage:WaitForChild("ChaosConfig"))
local Feel = require(ReplicatedStorage:WaitForChild("ChaosFeel"))
local recoilKick, recoilNow = 0, 0
''')
c=rep(c,'	local offset = CFrame.new()\n	if not character','''	recoilNow += (recoilKick - recoilNow) * math.min(1, dt * 40)
	recoilKick *= math.exp(-dt * 9)
	local offset = CFrame.Angles(recoilNow, (math.random() - 0.5) * recoilNow * 0.3, 0)
	if not character''')
c=rep(c,'		cameraShake = math.max(cameraShake, math.clamp((tonumber(power) or 20) / 120, 0.15, 0.8))\n','''		cameraShake = math.max(cameraShake, math.clamp((tonumber(power) or 20) / 120, 0.15, 0.8))
		-- hit-stop: the swing hangs for a moment on contact
		local play = playing[character]
		if play and not play.stopped then
			play.stopped = true
			play.freeze = os.clock() + math.clamp((tonumber(power) or 20) / 700, 0.05, 0.12)
			play.freezeAt = os.clock()
		end
		Feel.hit(power)
''')
c=rep(c,'		local t = now - play.start\n','''		if play.freeze then
			if now < play.freeze then
				continue -- frozen on impact
			end
			play.start += now - play.freezeAt
			play.freeze = nil
		end
		local t = now - play.start
''')
c=rep(c,'''			actionRemote:FireServer("Swing")''','''			actionRemote:FireServer("Swing")
			Feel.lunge(character, 26)''')
c=rep(c,'''		lastKickPress = os.clock()
		startKickAnim''','''		lastKickPress = os.clock()
		Feel.lunge(player.Character, 18)
		startKickAnim''')
c=rep(c,'''	elseif kind == "Drama" then
		dramaFx(tool, a)
		return''','''	elseif kind == "Drama" then
		dramaFx(tool, a)
		return
	elseif kind == "Gore" then
		Feel.gore(a, b)
		return
	elseif kind == "Boom" then
		Feel.boom(tool, a)
		local d = (workspace.CurrentCamera.CFrame.Position - tool).Magnitude
		cameraShake = math.max(cameraShake, math.clamp(2.5 - d / 40, 0, 2))
		return''')
a=c.index('lobbyText("LOBBY", 10, 34)'); b=c.index('------------------------------------------------------------------\n-- FLASHLIGHT (L to toggle)')
c=c[:a]+'''lobbyText("CHAOS LEVEL", 10, 34)
local levelButtons = {}
for i, level in Chaos.Levels do
	levelButtons[i] = lobbyButton(("%d  %s"):format(i, level.Name), 20, 48 + (i - 1) * 45, 300, 40, level.Color, function()
		lobbyRemote:FireServer("Chaos", i)
	end)
end
lobbyButton("START", 20, 280, 300, 40, Color3.fromRGB(70, 180, 100), function()
	lobbyRemote:FireServer("Start")
end)

'''+c[b:]
a=c.index('	local map = gameState:GetAttribute("Map")\n	storeButton'); b=c.index('for _, name in { "Phase", "Map"')
c=c[:a]+'''	for i, b in levelButtons do
		local on = (gameState:GetAttribute("ChaosLevel") or 1) == i
		b.TextColor3 = on and Color3.new(1, 1, 1) or Color3.fromRGB(60, 30, 60)
		b.BackgroundTransparency = on and 0 or 0.45
		b.Text = on and ("> %d  %s <"):format(i, Chaos.Levels[i].Name) or ("%d  %s"):format(i, Chaos.Levels[i].Name)
	end
end
'''+c[b:]
c=rep(c,'{ "Phase", "Map", "MinionsPerRound", "RoundTime" }','{ "Phase", "ChaosLevel" }')
c=rep(c,'''	Lighting.Ambient = Color3.fromRGB(40, 36, 52):Lerp(Color3.new(), 1 - keep)
	Lighting.OutdoorAmbient = Color3.fromRGB(50, 46, 66):Lerp(Color3.fromRGB(4, 4, 8), 1 - keep)
	Lighting.Brightness = 1.2 * keep''','''	-- candy dusk: pink and lavender light that gets darker as Chaos goes up
	Lighting.Ambient = Color3.fromRGB(200, 172, 215):Lerp(Color3.fromRGB(8, 4, 14), 1 - keep)
	Lighting.OutdoorAmbient = Color3.fromRGB(200, 175, 220):Lerp(Color3.fromRGB(10, 6, 18), 1 - keep)
	Lighting.Brightness = 2.3 * keep''')
c=rep(c,"""	Lighting.ExposureCompensation = -0.4 * dark
end""","""	Lighting.ExposureCompensation = 0.15 - 0.45 * dark
end
gameState:GetAttributeChangedSignal("Phase"):Connect(function()
	task.delay(0.5, applyDarkness)
end)""")
c=rep(c,'lobbyFrame.BackgroundColor3 = Color3.fromRGB(22, 18, 32)','lobbyFrame.BackgroundColor3 = Color3.fromRGB(255, 205, 230)')
c=rep(c,'lobbyText("CHAOS LEVEL", 10, 34)','lobbyText("CHAOS LEVEL", 10, 34).TextColor3 = Color3.fromRGB(150, 60, 170)')
c=rep(c,'string.rep("♥ ", count)','string.rep("♥ ", math.min(count, 20))')
c=rep(c,'local gameState = ReplicatedStorage:WaitForChild("GameState")\n','''local gameState = ReplicatedStorage:WaitForChild("GameState")
local function inTower() -- waiting in the lab tower lobby: third person, tower controls
	local lobby = workspace:FindFirstChild("Lobby")
	return gameState:GetAttribute("Phase") == "Lobby" and lobby ~= nil and lobby:GetAttribute("Tower") == true
end
''')
c=rep(c,'''	if not humanoid or humanoid.Health <= 0 then
		return
	end
	local top = D("SprintSpeed", 30)''','''	if not humanoid or humanoid.Health <= 0 or inTower() then
		return
	end
	local top = D("SprintSpeed", 30)''')
c=rep(c,'''	if not root then
		return
	end
	-- first person: look down''','''	if not root then
		return
	end
	if inTower() then
		if player.CameraMode ~= Enum.CameraMode.Classic then
			player.CameraMode = Enum.CameraMode.Classic
			player.CameraMinZoomDistance, player.CameraMaxZoomDistance = 8, 40
			for _, part in character:GetDescendants() do
				if part:IsA("BasePart") then
					part.LocalTransparencyModifier = 0
				end
			end
		end
		return
	elseif player.CameraMode ~= Enum.CameraMode.LockFirstPerson then
		player.CameraMinZoomDistance, player.CameraMaxZoomDistance = 0.5, 0.5
		player.CameraMode = Enum.CameraMode.LockFirstPerson
	end
	-- first person: look down''')
c=rep(c,'local function doKick(_, state)\n','local function doKick(_, state)\n\tif inTower() then\n\t\treturn Enum.ContextActionResult.Pass\n\tend\n')
c=rep(c,'\tlobbyFrame.Visible = inLobby\n','\tlobbyFrame.Visible = inLobby and not inTower()\n')
c=rep(c,'local statusLabel = label({ Size = UDim2.new(0.6, 0, 0, 36), Position = UDim2.new(0.2, 0, 0, 8) })','local statusLabel = label({ Size = UDim2.new(0.44, 0, 0, 32), Position = UDim2.new(0.28, 0, 0, 10) }) -- clear of the chat box')
c=rep(c,'Position = UDim2.new(0.25, 0, 0.3, 0), TextTransparency = 1','Position = UDim2.new(0.25, 0, 0.74, 0), TextTransparency = 1') # notifications sit low, clear of the mode banner
c=rep(c,'label({ Size = UDim2.new(0, 220, 0, 18), Position = UDim2.new(0, 12, 1, -38), Text = "MOMENTUM  (F = kick)"','local momentumLabel = label({ Size = UDim2.new(0, 220, 0, 18), Position = UDim2.new(0, 12, 1, -38), Text = "MOMENTUM  (F = kick)"')
c=rep(c,'\teyeFrame.Visible = alive == true\n','\tlocal tower = inTower()\n\teyeFrame.Visible = alive == true and not tower\n\tbarBack.Visible, momentumLabel.Visible = not tower, not tower\n')
# stage 3: everyone hears every gun, and the goo is stylized red now
c=rep(c,'local GUMMY = { Color3.fromRGB(40, 110, 40), Color3.fromRGB(28, 74, 30), Color3.fromRGB(90, 170, 60) }','local GUMMY_RED = { Color3.fromRGB(215, 24, 48), Color3.fromRGB(160, 8, 32), Color3.fromRGB(240, 60, 70) }\nlocal GUMMY_CANDY = { Color3.fromRGB(255, 120, 200), Color3.fromRGB(120, 220, 255), Color3.fromRGB(255, 230, 110) }\nlocal GUMMY = setmetatable({}, { __index = function(_, i) return (player:GetAttribute("CandyGore") and GUMMY_CANDY or GUMMY_RED)[i] end })')
c=rep(c,"""		if muzzle then
			muzzleFlash(muzzle)""","""		if muzzle then
			local winfo = Chaos.Weapons[tool:GetAttribute("Weapon") or "Pistol"] or Chaos.Weapons.Pistol
			if tool.Parent ~= player.Character then
				Feel.gunshot(winfo, muzzle.WorldPosition)
			end
			muzzleFlash(muzzle)""")
exec(open(S+'patch_grab.py',encoding='utf8').read())
exec(open(S+'patch_stage1.py',encoding='utf8').read())  # Dec 12 upgrade round, stage 1
exec(open(S+'patch_stage2.py',encoding='utf8').read())  # Dec 12 upgrade round, stage 2
exec(open(S+'patch_stage3.py',encoding='utf8').read())  # stage 3: kicks, zones, folds
exec(open(S+'patch_stage4.py',encoding='utf8').read())  # stage 4: humans, the glove, first aid
exec(open(S+'patch_stage5.py',encoding='utf8').read())  # stage 5: drawers, stashes, cushions, nail bat
exec(open(S+'patch_stage6.py',encoding='utf8').read())  # stage 6: sit/flop buttons, ejector seats
exec(open(S+'patch_stage7.py',encoding='utf8').read())  # stage 7: anything can be a weapon
exec(open(S+'patch_stage8.py',encoding='utf8').read())  # stage 8: fire
exec(open(S+'patch_stage9.py',encoding='utf8').read())  # stage 9: ledges and vaulting
exec(open(S+'patch_stage10.py',encoding='utf8').read())  # stage 10: sounds
exec(open(S+'patch_stage11.py',encoding='utf8').read())  # stage 11: real fights
open('build/MinionGame.server.lua','w',encoding='utf8',newline='\n').write(g)
open('build/MinionClient.client.lua','w',encoding='utf8',newline='\n').write(c)

ref=itertools.count(1)
def script(cls,name,code):
    code=code.replace(']]>',']]]]><![CDATA[>')
    return f'<Item class="{cls}" referent="RBX{next(ref):08X}"><Properties><string name="Name">{name}</string><ProtectedString name="Source"><![CDATA[{code}]]></ProtectedString></Properties></Item>'
def box(cls,kids,props=''):
    return f'<Item class="{cls}" referent="RBX{next(ref):08X}"><Properties><string name="Name">{cls}</string>{props}</Properties>{"".join(kids)}</Item>'
def place(path,rs,sss,sps,scs):
    x='<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" version="4">'+''.join([box('Workspace',[]),box('Lighting',[],'<token name="Technology">4</token>'),box('ReplicatedStorage',rs),box('ServerScriptService',sss),box('StarterPlayer',[box('StarterPlayerScripts',sps),box('StarterCharacterScripts',scs)])])+'</roblox>'
    open(path,'w',encoding='utf8',newline='\n').write(x); print('built',path,len(x))
M='ModuleScript'

import subprocess
srcs={n:rd(B+n+'.lua') for n in ['RagdollKit','BreakKit','StoreBuilder','CleanLook','RagdollServer','RagdollClient']}
srcs|={n:rd(S+n+'.lua') for n in ['ChaosConfig','ChaosFeel','MinionCore','ChaosMatch','ChaosEscapes','ChaosMap','Destruct']}
# shattered players can't just press the ragdoll test key to stand back up
srcs['RagdollServer']=rep(srcs['RagdollServer'],'''	if RagdollKit.IsRagdolled(character) then
		RagdollKit.Unragdoll(character)''','''	if character:GetAttribute("Shattered") then
		return
	end
	if RagdollKit.IsRagdolled(character) then
		RagdollKit.Unragdoll(character)''')
# walls come apart cell by cell (Destruct) instead of popping whole
srcs['BreakKit']=rep(srcs['BreakKit'],"""function BreakKit.Break(part, point, velocity)
	if not part.Parent or part:GetAttribute("Breaking") then
		return
	end""","""function BreakKit.Break(part, point, velocity, force)
	if not part.Parent or part:GetAttribute("Breaking") then
		return
	end
	if BreakKit.WallHook and not force and BreakKit.KindOf(part) == "Wall" then
		BreakKit.WallHook(part, point or part.Position, velocity or Vector3.zero, math.max((velocity or Vector3.zero).Magnitude, 60), true)
		return
	end""")
srcs['BreakKit']=rep(srcs['BreakKit'],"""	local speed = speedOverride or velocity.Magnitude
	local toughness = BreakKit.ToughnessOf(part)
	if speed < toughness then""","""	local speed = speedOverride or velocity.Magnitude
	if BreakKit.WallHook and BreakKit.KindOf(part) == "Wall" then
		return BreakKit.WallHook(part, point, velocity, speed, false)
	end
	local toughness = BreakKit.ToughnessOf(part)
	if speed < toughness then""")
# a door with bullet holes hides itself behind its holed shell: its debris must still show
srcs['BreakKit']=rep(srcs['BreakKit'],"""					chunk.Transparency = part.Transparency""","""					chunk.Transparency = part:GetAttribute("ShellHide") or part.Transparency""")
srcs|={'GrabAnim':rd(S+'GrabAnim.lua'),'MinionGrab':rd(S+'MinionGrab.lua'),'GrabClient':rd(S+'GrabClient.client.lua'),'TowerServer':rd(S+'LobbyServer.server.lua'),'TowerClient':rd(S+'LobbyClient.client.lua'),'RewardsConfig':rd(S+'RewardsConfig.lua'),'PlayRewards':rd(S+'PlayRewards.server.lua'),'RewardsClient':rd(S+'RewardsClient.client.lua'),'LobbyTower':rd(S+'LobbyTower.lua'),'MinionGame':g,'MinionClient':c,'ChaosClient':rd(S+'ChaosClient.client.lua'),'LobbyServer':rd(S+'LobbyServer.server.lua'),'LobbyClient':rd(S+'LobbyClient.client.lua'),'LobbyProps':rd(S+'LobbyProps.lua'),'LobbyPropsClient':rd(S+'LobbyProps.client.lua'),'LoadingScreen':rd(S+'LoadingScreen.client.lua')}
def inject(path):
    import xml.etree.ElementTree as ET
    t=ET.parse(path); n=0
    for it in t.iter('Item'):
        pr=it.find('Properties')
        if pr is None or 'Script' not in it.get('class',''): continue
        nm=next((x.text for x in pr.findall('string') if x.get('name')=='Name'),None)
        for x in pr.findall('ProtectedString'):
            if x.get('name')=='Source' and nm in srcs: x.text=srcs[nm]; n+=1
    t.write(path,encoding='utf-8'); print('injected',n,path)
if not (len(sys.argv) > 1 and sys.argv[1] == 'update'):
    inject('MinionMayhem-Chaos.rbxlx')
# lobby place: rebuild, then copy the candy textures over
if not (len(sys.argv) > 1 and sys.argv[1] == 'update'): place('MinionMayhem-Lobby.rbxlx',[script(M,'ChaosConfig',srcs['ChaosConfig']),script(M,'RagdollKit',srcs['RagdollKit'])],[script('Script','LobbyServer',srcs['LobbyServer']),script('Script','RagdollServer',srcs['RagdollServer']),script(M,'LobbyTower',rd(S+'LobbyTower.lua')),script(M,'LobbyProps',srcs['LobbyProps'])],[script('LocalScript','LobbyClient',srcs['LobbyClient']),script('LocalScript','LobbyPropsClient',srcs['LobbyPropsClient'])],[script('LocalScript','RagdollClient',rd(S+'LobbyRagdoll.client.lua'))])

# ---- playtest place: the match place with the lab tower as its lobby (one place, no teleports)
import shutil
KNOCK = '''-- TowerKnock: punches and shoves in the tower lobby push you around
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local character = script.Parent
local root = character:WaitForChild("HumanoidRootPart")
ReplicatedStorage:WaitForChild("TowerFx").OnClientEvent:Connect(function(kind, velocity)
	if kind ~= "Knock" or not character.Parent then
		return
	end
	if character:GetAttribute("Ragdolled") then
		for _, p in character:GetDescendants() do
			if p:IsA("BasePart") then
				p.AssemblyLinearVelocity = velocity
				p.AssemblyAngularVelocity = Vector3.new(math.random(-9, 9), math.random(-5, 5), math.random(-9, 9))
			end
		end
	else
		root.AssemblyLinearVelocity = velocity
	end
end)
'''
def add_items(path, where):
    x = open(path, encoding='utf8').read()
    for cls, items in where.items():
        m = re.search(r'<Item class="%s" referent="[^"]+">\s*<Properties>.*?</Properties>' % cls, x, re.S)
        if not m: sys.exit('no ' + cls)
        x = x[:m.end()] + ''.join(items) + x[m.end():]
    open(path, 'w', encoding='utf8', newline='\n').write(x)
if len(sys.argv) > 1 and sys.argv[1] == 'playtest':
    out = 'MinionMayhem-Playtest.rbxlx'
    shutil.copy('MinionMayhem-Chaos.rbxlx', out)
    add_items(out, {
        'ReplicatedStorage': [script(M, 'RewardsConfig', rd(S + 'RewardsConfig.lua'))],
        'ServerScriptService': [script('Script', 'TowerServer', srcs['LobbyServer']), script(M, 'LobbyTower', rd(S + 'LobbyTower.lua')), script('Script', 'PlayRewards', rd(S + 'PlayRewards.server.lua'))],
        'StarterPlayerScripts': [script('LocalScript', 'TowerClient', srcs['LobbyClient']), script('LocalScript', 'RewardsClient', rd(S + 'RewardsClient.client.lua'))],
        'StarterCharacterScripts': [script('LocalScript', 'TowerKnock', KNOCK)],
    })
    print('built', out)

# ---- update: refresh every script inside an existing playtest place, keeping all baked parts
GRAB_NEW = {
    'ReplicatedStorage': [('ModuleScript', 'GrabAnim')],
    'ServerScriptService': [('ModuleScript', 'MinionGrab'), ('ModuleScript', 'LobbyProps'), ('ModuleScript', 'Destruct')],
    'StarterPlayerScripts': [('LocalScript', 'GrabClient'), ('LocalScript', 'LobbyPropsClient')],
    'ReplicatedFirst': [('LocalScript', 'LoadingScreen')],
}
if len(sys.argv) > 1 and sys.argv[1] in ('update', 'playtest'):
    out = sys.argv[2] if sys.argv[1] == 'update' else 'MinionMayhem-Playtest.rbxlx'
    x = open(out, encoding='utf8').read()
    missing = {}
    for where, items in GRAB_NEW.items():
        for cls, name in items:
            if '<string name="Name">%s</string>' % name not in x:
                missing.setdefault(where, []).append(script(cls, name, srcs[name]))
    if missing:
        add_items(out, missing)
    inject(out)
    print('updated', out)
