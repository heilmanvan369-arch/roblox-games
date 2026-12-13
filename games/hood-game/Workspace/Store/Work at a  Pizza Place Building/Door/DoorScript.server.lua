--SirNoobly
local players = game:GetService("Players")

local doorparts = script.Parent:WaitForChild("DoorParts")
doorparts.PrimaryPart = doorparts.MainPart
local oldcframe = doorparts:GetPrimaryPartCFrame()

doorparts.PrimaryPart.Touched:connect(function(hit)
	if hit.Name ~= "Handle" and players:GetPlayerFromCharacter(hit.Parent) and not open then
		open = true
		doorparts:SetPrimaryPartCFrame(oldcframe * CFrame.new(3,0,3) * CFrame.Angles(0, math.pi/2,0))
		doorparts.PrimaryPart.DoorSound:Play()
		wait(1)
		doorparts:SetPrimaryPartCFrame(oldcframe)
		doorparts.PrimaryPart.DoorCloseSound:Play()
		open = false
	end
end)
