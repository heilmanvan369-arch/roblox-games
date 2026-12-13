local rings = {}
local curtains = {}
local curtainsOpen = false
local curtainsChanging = false
local length = 0

for i, v in pairs(script.Parent.Rings:GetChildren()) do
	table.insert(rings, v)
end

for i, v in pairs(script.Parent.Curtain:GetChildren()) do
	table.insert(curtains, v)
end

for i, v in pairs(curtains) do
	v.ClickDetector.MouseClick:Connect(function()
		if curtainsOpen == false and curtainsChanging == false then
			curtainsChanging = true
			for i = 1, 30 do
				for i = 1, #curtains do
					curtains[i].CFrame = script.Parent.CurtainStart.CFrame * CFrame.new(((i - 1) * (0.02 * length)), 0, 0)
					local angle = math.asin((0.01 * length)/0.3)
					if i % 2 ~= 0  then
						curtains[i].CFrame = curtains[i].CFrame * CFrame.Angles(0,angle,0)
					else
						curtains[i].CFrame = curtains[i].CFrame * CFrame.Angles(0,-angle,0)
					end
				end
				for i = 1, #rings do
					rings[i].CFrame = script.Parent.RingStart.CFrame * CFrame.new(0,-(i * (0.04 * length)), 0)
				end
				wait()
				length = length + 1
			end
			curtainsOpen = true
			curtainsChanging = false
		elseif curtainsChanging == false then
			curtainsChanging = true
			for i = 30, 1, -1 do
				for i = 1, #curtains do
					curtains[i].CFrame = script.Parent.CurtainStart.CFrame * CFrame.new(((i - 1) * (0.02 * length)), 0, 0)
					local angle = math.asin((0.01 * length)/0.3)
					if i % 2 ~= 0  then
						curtains[i].CFrame = curtains[i].CFrame * CFrame.Angles(0,angle,0)
					else
						curtains[i].CFrame = curtains[i].CFrame * CFrame.Angles(0,-angle,0)
					end
				end
				for i = 1, #rings do
					rings[i].CFrame = script.Parent.RingStart.CFrame * CFrame.new(0,-(i * (0.04 * length)), 0)
				end
				wait()
				length = length - 1
			end
			curtainsOpen = false
			curtainsChanging = false
		end
	end)
end