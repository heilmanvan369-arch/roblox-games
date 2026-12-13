local doorOpen = false
local changingState = false
local sound = script.Parent.CenterHinge.Sound

for i, v in pairs(script.Parent:GetChildren()) do
	if v:FindFirstChild("ClickDetector") then
		v.ClickDetector.MouseClick:Connect(function()
			if doorOpen == true and changingState == false then
				changingState = true
				sound:Play()
				for i = 1, 18 do
					script.Parent.Parent:SetPrimaryPartCFrame(script.Parent.Parent.PrimaryPart.CFrame * CFrame.Angles(0, math.rad(-5), 0))
					script.Parent:SetPrimaryPartCFrame(script.Parent.PrimaryPart.CFrame * CFrame.Angles(0, math.rad(10), 0))
					wait()
				end
				changingState = false
				doorOpen = false
			elseif changingState == false then
				changingState = true
				sound:Play()
				for i = 1, 18 do
					script.Parent.Parent:SetPrimaryPartCFrame(script.Parent.Parent.PrimaryPart.CFrame * CFrame.Angles(0, math.rad(5), 0))
					script.Parent:SetPrimaryPartCFrame(script.Parent.PrimaryPart.CFrame * CFrame.Angles(0, math.rad(-10), 0))
					wait()
				end
				changingState = false
				doorOpen = true
			end
		end)
	end
end