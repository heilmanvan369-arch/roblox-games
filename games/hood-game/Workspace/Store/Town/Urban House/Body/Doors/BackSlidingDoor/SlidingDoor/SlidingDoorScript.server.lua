local handle = script.Parent.Interactive
local doorOpen = false
local changingState = false
local sound = script.Parent.Glass.Sound

handle.ClickDetector.MouseClick:Connect(function()
	if doorOpen == true and changingState == false then
		changingState = true
		sound.TimePosition = 0.5
		sound:Play()
		for i = 1, 30 do
			script.Parent:SetPrimaryPartCFrame(script.Parent.PrimaryPart.CFrame * CFrame.new(0.15, 0, 0))
			wait()
		end
		sound:Stop()
		changingState = false
		doorOpen = false
	elseif changingState == false then
		changingState = true
		sound.TimePosition = 0.5
		sound:Play()
		for i = 1, 30 do
			script.Parent:SetPrimaryPartCFrame(script.Parent.PrimaryPart.CFrame * CFrame.new(-0.15, 0, 0))
			wait()
		end
		sound:Stop()
		changingState = false
		doorOpen = true
	end
end)