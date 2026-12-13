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

local TEST_KEY = nil -- (was G; G drops what you're holding now) set a KeyCode to turn the test key back on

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

-- already on the ground and hit again (a cart, a kick): the server sends the shove here
character:GetAttributeChangedSignal("RagdollHit"):Connect(function()
	local push = character:GetAttribute("RagdollHit")
	if typeof(push) ~= "Vector3" or not character:GetAttribute("Ragdolled") then
		return
	end
	local spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 6
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.AssemblyLinearVelocity = push
			part.AssemblyAngularVelocity = spin
		end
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
