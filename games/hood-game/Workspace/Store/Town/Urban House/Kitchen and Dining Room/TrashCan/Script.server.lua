local plate = script.Parent.PressurePlate
local hinge = script.Parent.Lid.HingePoint
local originalCFrame = hinge.CFrame

hinge.BodyPosition.Position = hinge.Position
hinge.BodyGyro.cframe = originalCFrame

for i,  v in pairs(script.Parent.Lid:GetChildren()) do
	v.Anchored = false
end

plate.Touched:connect(function(obj)
	if obj.Parent:FindFirstChild("Humanoid") then
		hinge.BodyGyro.cframe = originalCFrame * CFrame.Angles(math.rad(90), 0, 0)
	end
end)

plate.TouchEnded:connect(function(obj)
	if obj.Parent:FindFirstChild("Humanoid") then
		hinge.BodyGyro.cframe = originalCFrame
	end
end)