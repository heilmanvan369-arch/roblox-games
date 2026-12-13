local handle = script.Parent.MainDrawer.Interactive
local doorOpen = false
local changingState = false

handle.ClickDetector.MouseClick:Connect(function()
	if doorOpen == true and changingState == false then
		changingState = true
		for i = 1, 15 do
			script.Parent.MainDrawer:SetPrimaryPartCFrame(script.Parent.MainDrawer.PrimaryPart.CFrame * CFrame.new(-0.2, 0, 0))
			script.Parent.SecondaryDrawer:SetPrimaryPartCFrame(script.Parent.SecondaryDrawer.PrimaryPart.CFrame * CFrame.new(-0.1, 0, 0))
			wait()
		end
		changingState = false
		doorOpen = false
	elseif changingState == false then
		changingState = true
		for i = 1, 15 do
			script.Parent.MainDrawer:SetPrimaryPartCFrame(script.Parent.MainDrawer.PrimaryPart.CFrame * CFrame.new(0.2, 0, 0))
			script.Parent.SecondaryDrawer:SetPrimaryPartCFrame(script.Parent.SecondaryDrawer.PrimaryPart.CFrame * CFrame.new(0.1, 0, 0))
			wait()
		end
		changingState = false
		doorOpen = true
	end
end)