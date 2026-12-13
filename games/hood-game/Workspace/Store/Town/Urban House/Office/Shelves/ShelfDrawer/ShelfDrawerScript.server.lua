local handle = script.Parent.Interactive
local open = false
local changingState = false
local sound = script.Parent.Interactive.DrawerSound

handle.ClickDetector.MouseClick:Connect(function()
	if open == true and changingState == false then
		changingState = true
		sound.TimePosition = 1
		sound:Play()
		for i = 1, 16 do
			script.Parent:SetPrimaryPartCFrame(script.Parent.PrimaryPart.CFrame * CFrame.new(0.1, 0, 0))
			wait()
		end
		changingState = false
		open = false
	elseif changingState == false then
		changingState = true
		sound.TimePosition = 1
		sound:Play()
		for i = 1, 16 do
			script.Parent:SetPrimaryPartCFrame(script.Parent.PrimaryPart.CFrame * CFrame.new(-0.1, 0, 0))
			wait()
		end
		changingState = false
		open = true
	end
end)