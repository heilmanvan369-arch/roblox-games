local handle = script.Parent.Interactive
local rackOpen = script.Parent.Parent.BottomRackOpen
local changingState = false
local doorOpen = script.Parent.Parent.DoorOpen

handle.ClickDetector.MouseClick:Connect(function()
	if rackOpen.Value == true and changingState == false and doorOpen.Value == true then
		changingState = true
		for i = 1, 26 do
			script.Parent:SetPrimaryPartCFrame(script.Parent.PrimaryPart.CFrame * CFrame.new(0, 0, 0.1))
			wait()
		end
		changingState = false
		rackOpen.Value = false
	elseif changingState == false and doorOpen.Value == true then
		rackOpen.Value = true
		changingState = true
		for i = 1, 26 do
			script.Parent:SetPrimaryPartCFrame(script.Parent.PrimaryPart.CFrame * CFrame.new(0, 0, -0.1))
			wait()
		end
		changingState = false
	end
end)