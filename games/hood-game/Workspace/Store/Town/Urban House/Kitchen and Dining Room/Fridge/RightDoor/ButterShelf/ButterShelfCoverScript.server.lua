local interactive = script.Parent.Interactive
local doorOpen = false
local changingState = false

interactive.ClickDetector.MouseClick:Connect(function()
	if doorOpen == true and changingState == false then
		changingState = true
		for i = 1, 10 do
			script.Parent:SetPrimaryPartCFrame(script.Parent.PrimaryPart.CFrame * CFrame.Angles(0, math.rad(-8), 0))
			wait()
		end
		changingState = false
		doorOpen = false
	elseif changingState == false then
		changingState = true
		for i = 1, 10 do
			script.Parent:SetPrimaryPartCFrame(script.Parent.PrimaryPart.CFrame * CFrame.Angles(0, math.rad(8), 0))
			wait()
		end
		changingState = false
		doorOpen = true
	end
end)