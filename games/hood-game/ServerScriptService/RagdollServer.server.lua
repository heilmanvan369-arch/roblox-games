--[[
	RagdollServer  (Script)
	WHERE: ServerScriptService

	What it does for you:
	  * Everyone goes floppy when they die (dial: RagdollOnDeath)
	  * Press G while play-testing to ragdoll yourself (great for tuning dials)
	  * TRAPS: any part with the tag "RagdollTrap" ragdolls whoever touches it.
	    Banana peels, bouncy mushrooms, wrecking balls... make a part, add the tag.
	    Optional: give the trap its own attributes (FlingPower, FlingUp, SpinPower,
	    Bounciness, Floppiness, Heaviness, GetUpAfter) to override the global dials.

	To ragdoll someone from your own scripts:
	  local RagdollKit = require(game.ReplicatedStorage.RagdollKit)
	  RagdollKit.Ragdoll(character)                         -- use the dials
	  RagdollKit.Ragdoll(character, { FlingPower = 200 })   -- one-off override
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local RagdollKit = require(ReplicatedStorage:WaitForChild("RagdollKit"))
local _, remote = RagdollKit.SetupServer()

local TRAP_TAG = "RagdollTrap"
local TRAP_COOLDOWN = 1.5 -- seconds before the same trap can get you again
local OVERRIDE_NAMES = { "FlingPower", "FlingUp", "SpinPower", "Bounciness", "Floppiness", "Heaviness", "GetUpAfter" }

local function setupCharacter(character)
	local humanoid = character:WaitForChild("Humanoid")
	humanoid.BreakJointsOnDeath = false
	humanoid.Died:Connect(function()
		if RagdollKit.GetDials().RagdollOnDeath then
			RagdollKit.Ragdoll(character, { GetUpAfter = 0 })
		end
	end)
end

Players.PlayerAdded:Connect(function(player)
	player.CharacterAdded:Connect(setupCharacter)
	if player.Character then
		setupCharacter(player.Character)
	end
end)
for _, player in Players:GetPlayers() do
	player.CharacterAdded:Connect(setupCharacter)
	if player.Character then
		task.spawn(setupCharacter, player.Character)
	end
end

-- G key test button (sent from RagdollClient)
remote.OnServerEvent:Connect(function(player)
	local character = player.Character
	if not character or character:GetAttribute("Downed") then
		return -- downed players wait for CPR
	end
	if RagdollKit.IsRagdolled(character) then
		RagdollKit.Unragdoll(character)
	else
		RagdollKit.Ragdoll(character)
	end
end)

-- Traps
local lastHit = {} -- [trap][character] = time

local function setupTrap(trap)
	if not trap:IsA("BasePart") then
		return
	end
	lastHit[trap] = setmetatable({}, { __mode = "k" })
	trap.Touched:Connect(function(hit)
		local character = hit:FindFirstAncestorOfClass("Model")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 or RagdollKit.IsRagdolled(character) then
			return
		end
		local now = os.clock()
		if lastHit[trap][character] and now - lastHit[trap][character] < TRAP_COOLDOWN then
			return
		end
		lastHit[trap][character] = now

		local overrides = {}
		for _, name in OVERRIDE_NAMES do
			local value = trap:GetAttribute(name)
			if value ~= nil then
				overrides[name] = value
			end
		end
		-- fling away from the trap
		local root = character:FindFirstChild("HumanoidRootPart")
		local direction = root and (root.Position - trap.Position) or nil
		RagdollKit.Ragdoll(character, overrides, direction)
	end)
end

CollectionService:GetInstanceAddedSignal(TRAP_TAG):Connect(setupTrap)
CollectionService:GetInstanceRemovedSignal(TRAP_TAG):Connect(function(trap)
	lastHit[trap] = nil
end)
for _, trap in CollectionService:GetTagged(TRAP_TAG) do
	setupTrap(trap)
end
