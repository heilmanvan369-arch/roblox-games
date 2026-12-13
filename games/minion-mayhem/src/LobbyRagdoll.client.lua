-- RagdollClient for the lobby: goes limp but keeps its speed, then takes knocks from the server
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local character = script.Parent
local humanoid = character:WaitForChild("Humanoid")
local root = character:WaitForChild("HumanoidRootPart")
local function setVelocity(v, spin)
	for _, p in character:GetDescendants() do
		if p:IsA("BasePart") then
			p.AssemblyLinearVelocity = v
			p.AssemblyAngularVelocity = spin
		end
	end
end
character:GetAttributeChangedSignal("Ragdolled"):Connect(function()
	if character:GetAttribute("Ragdolled") then
		if humanoid.Health > 0 then
			humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		end
		-- a random tumble so every fall looks different
		local s = math.random
		root.AssemblyAngularVelocity += Vector3.new(s(-6, 6), s(-3, 3), s(-6, 6))
	elseif humanoid.Health > 0 then
		humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end)
ReplicatedStorage:WaitForChild("TowerFx").OnClientEvent:Connect(function(kind, velocity)
	if kind == "Knock" and character.Parent then
		if character:GetAttribute("Ragdolled") then
			setVelocity(velocity, Vector3.new(math.random(-9, 9), math.random(-5, 5), math.random(-9, 9)))
		else
			root.AssemblyLinearVelocity = velocity
		end
	end
end)
