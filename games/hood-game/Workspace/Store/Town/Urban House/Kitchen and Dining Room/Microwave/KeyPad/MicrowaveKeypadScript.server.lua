local doorOpen = script.Parent.Parent.DoorOpen
local running = script.Parent.Parent.Running
local buttonSound = script.Parent.Parent.KeypadSound.Sound
local light = script.Parent.Parent.Light
local turnTable = script.Parent.Parent.TurnTable
local display = script.Parent.Display.SurfaceGui.TextBox
local input = {0,0,0,0}

function updateScreen(convert)
	local currentDisplay = table.concat(input)
	display.Text = ""
	for i = 1, 4 do
		display.Text = display.Text .. input[i]
		if i == 2 and i ~= #input then
			display.Text = display.Text .. ":"
		end
		if input[3] >= 6 and input[4] > 0 and convert == true then
			repeat
				input[3] = input[3] - 1
			until input[3] < 6
			input[2] = input[2] + 1
			if input[2] >= 10 then
				input[2] = 9
				input[1] = input[1] + 1
				if input[1] >= 10 then
					input[1] = 9
				end
			end
		end
	end
end

running.Changed:connect(function()
	if running.Value == true then
		spawn(function()
			local minutes = (input[1] * 10) + input[2]
			local seconds = (input[3] * 10) + input[4]
			if minutes + seconds > 0 then
				light.Material = Enum.Material.Neon
				repeat
					for i = 1, 10 do
						turnTable.CFrame = turnTable.CFrame * CFrame.Angles(0,math.rad(3),0)
						if running.Value == false then
							return
						end
						wait(.1)
					end
					input[4] = input[4] - 1
					if input[4] < 0 then
						input [4] = 9
						input[3] = input[3] - 1
						if input[3] < 0 then
							input [3] = 9
							input[2] = input[2] - 1
							if input[2] < 0 then
								input [2] = 9
								input[1] = input[1] - 1
								if input[1] < 0 then
									running.Value = false
									input = {0,0,0,0}
								end
							end
						end
					end
					updateScreen()
				until running.Value == false
				light.Material = Enum.Material.SmoothPlastic
			else
				running.Value = false
			end
		end)
	end
end)

for i, v in pairs(script.Parent:GetChildren()) do
	if v:FindFirstChild("ClickDetector") then
		v.ClickDetector.MouseClick:Connect(function()
			if v.Name == "Start" then
				buttonSound:Play()
				if doorOpen.Value == false then
					running.Value = true
					updateScreen(true)
				end
			elseif v.Name == "Stop" then
				buttonSound:Play()
				if running.Value == true then
					running.Value = false
				else
					input = {0,0,0,0}
					updateScreen(false)
				end
			elseif tonumber(v.Name) and running.Value == false then
				buttonSound:Play()
				table.remove(input, 1)
				table.insert(input, tonumber(v.Name))
				updateScreen(false)
			end
		end)
	end
end
