local doorOpen = false
local changingState = false
local blindTemplate = script.Parent.BlindTemplate

local blinds = {}
local strings = {}

local upstep = 0.6/20
local step = 5.2/20

local blindBottom = script.Parent.BlindBottom

local stringDownSize = Vector3.new(0.2, 4.9, 0.2)
local stringDownOffset = Vector3.new(0, -2.2, 0)

for _, str in pairs(script.Parent.Strings:GetChildren()) do
	local stringNode = {str=str, stringUpSize=str.Size, stringUpPos=str.Position,
		stringDownSize=stringDownSize, stringDownPos=str.Position+stringDownOffset}
	table.insert(strings, stringNode)
end

for _, slat in pairs(script.Parent.Blinds:GetChildren()) do
	local index = tonumber(slat.Name)
	local blindUp = slat.CFrame
	local blindDownOpen = script.Parent.BlindsDownBottom.CFrame + Vector3.new(0,index * step,0)
	local blindDownClosed = blindDownOpen * CFrame.Angles(math.rad(65), 0, 0)
	local blindNode = {blind = slat, blindUp=blindUp, blindDownOpen=blindDownOpen, blindDownClosed=blindDownClosed}
	table.insert(blinds, blindNode)
end

local bottomNode = {blind = blindBottom, blindUp=script.Parent.BlindsUpBottom.CFrame,
	blindDownOpen=script.Parent.BlindsDownBottom.CFrame, blindDownClosed = script.Parent.BlindsDownBottom.CFrame}
table.insert(blinds, bottomNode)

local currentState = "blindUp"
local canChangeState = true

local function setState(state, duration)
	if not canChangeState then return end
	canChangeState = false
	for i = 0, 1, 1 / (30 * duration) do
		for _, blind in pairs(blinds) do
			blind.blind.CFrame = blind[currentState]:lerp(blind[state], i)
		end
		for _, str in pairs(strings) do
			if state == "blindUp" then
				str.str.Position = str.stringDownPos:Lerp(str.stringUpPos, i)
				str.str.Size = str.stringDownSize:Lerp(str.stringUpSize, i)
			elseif currentState == "blindUp" then
				str.str.Position = str.stringUpPos:Lerp(str.stringDownPos, i)
				str.str.Size = str.stringUpSize:Lerp(str.stringDownSize, i)
			end

		end
		wait(1 / 30)
	end
	currentState = state
	canChangeState = true
end

for i, v in pairs(script.Parent:GetChildren()) do
	if v:FindFirstChild("ClickDetector") then
		v.ClickDetector.MouseClick:Connect(function()
			if v == script.Parent.Open then
				if currentState == "blindDownOpen" then
					setState("blindDownClosed",.25)
				elseif currentState == "blindDownClosed" then
					setState("blindDownOpen",.25)
				end
			elseif v == script.Parent.Raise then
				if currentState == "blindUp" then
					setState("blindDownOpen",1)
				else
					setState("blindUp",1)
				end
			end
		end)
	end
end