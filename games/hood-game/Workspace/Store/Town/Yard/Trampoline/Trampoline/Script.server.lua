script.Parent.Touched:connect(function(obj)
	if obj.Parent and obj.Parent:FindFirstChild("Humanoid") then
		obj.Parent.HumanoidRootPart.Velocity = Vector3.new(0,script.Parent.Parent.Configurations.JumpForce.Value,0)
	end
end)