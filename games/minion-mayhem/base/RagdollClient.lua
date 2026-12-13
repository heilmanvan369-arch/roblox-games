--[[
	RagdollClient  (LocalScript)
	WHERE: StarterPlayer > StarterCharacterScripts

	Your own character's physics runs on your computer, so this little
	script does the actual "go limp and fly" part when the server says so.
	It also adds the R key for testing. You don't need to edit it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local RagdollKit = require(ReplicatedStorage:WaitForChild("RagdollKit"))
local remote = ReplicatedStorage:WaitForChild("RagdollRequest")

local TEST_KEY = Enum.KeyCode.G -- set to nil to turn the test key off

local character = script.Parent
local humanoid = character:WaitForChild("Humanoid")

character:GetAttributeChangedSignal("Ragdolled"):Connect(function()
	if character:GetAttribute("Ragdolled") then
		if humanoid.Health > 0 then
			humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		end
		local fling = character:GetAttribute("RagdollFling") or Vector3.zero
		local dials = { FlingPower = fling.X, FlingUp = fling.Y, SpinPower = fling.Z }
		RagdollKit.Fling(character, dials, character:GetAttribute("RagdollDirection"))
	elseif humanoid.Health > 0 then
		humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end)

UserInputService.InputBegan:Connect(function(input, typing)
	if typing or not TEST_KEY then
		return
	end
	if input.KeyCode == TEST_KEY then
		remote:FireServer()
	end
end)
