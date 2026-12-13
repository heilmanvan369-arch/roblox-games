local changingState = false

for i, v in pairs(script.Parent:GetChildren()) do
	if v:FindFirstChild("ClickDetector") then
		v.ClickDetector.MouseClick:Connect(function()
			if changingState == false then
				changingState = true
				for i = 1, 18 do
					script.Parent:SetPrimaryPartCFrame(script.Parent.PrimaryPart.CFrame * CFrame.Angles(0, math.rad(10), 0))
					wait()
				end
				changingState = false
			end
		end)
	end
end
