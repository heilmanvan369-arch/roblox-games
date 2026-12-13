local handle = script.Parent.Interactive
local doorOpen = false
local changingState = false
local sound = script.Parent.Interactive.Sound

handle.ClickDetector.MouseClick:Connect(function()
	if doorOpen == true and changingState == false then
		changingState = true
		for i = 1, 16 do
			script.Parent:SetPrimaryPartCFrame(script.Parent.PrimaryPart.CFrame * CFrame.new(-0.1, 0, 0))
			wait()
		end
		changingState = false
		doorOpen = false
	elseif changingState == false then
		changingState = true
		sound:Play()
		for i = 1, 16 do
			script.Parent:SetPrimaryPartCFrame(script.Parent.PrimaryPart.CFrame * CFrame.new(0.1, 0, 0))
			wait()
		end
		changingState = false
		doorOpen = true
	end
end)