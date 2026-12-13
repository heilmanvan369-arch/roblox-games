local handle = script.Parent.Interactive
local door = script.Parent.Door
local doorOpen = false
local changingState = false
local sound = script.Parent.Interactive.CupboardSound

function handleDoor()
	if doorOpen == true and changingState == false then
		changingState = true
		for i = 1, 18 do
			script.Parent:SetPrimaryPartCFrame(script.Parent.PrimaryPart.CFrame * CFrame.Angles(0, math.rad(-6), 0))
			wait()
		end
		sound.TimePosition = 2.05
		sound:Play()
		changingState = false
		doorOpen = false
	elseif changingState == false then
		changingState = true
		sound:Play()
		for i = 1, 18 do
			script.Parent:SetPrimaryPartCFrame(script.Parent.PrimaryPart.CFrame * CFrame.Angles(0, math.rad(6), 0))
			wait()
		end
		sound:Stop()
		changingState = false
		doorOpen = true
	end
end

handle.ClickDetector.MouseClick:Connect(handleDoor)
door.ClickDetector.MouseClick:Connect(handleDoor)