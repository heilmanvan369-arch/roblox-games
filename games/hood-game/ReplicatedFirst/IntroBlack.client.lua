-- Pure black for 3s on join while the game loads, then a quick fade into the main menu (WarClient).
-- (No waiting for a body: you only get one after you pick from the menu.)
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
local gui = Instance.new("ScreenGui")
gui.Name = "IntroBlack"
gui.IgnoreGuiInset = true
gui.DisplayOrder = 1000
gui.ResetOnSpawn = false
local black = Instance.new("Frame")
black.Size = UDim2.fromScale(1, 1)
black.BackgroundColor3 = Color3.new(0, 0, 0)
black.BorderSizePixel = 0
black.Parent = gui
gui.Parent = player:WaitForChild("PlayerGui")
ReplicatedFirst:RemoveDefaultLoadingScreen()

local started = os.clock()
if not game:IsLoaded() then
	game.Loaded:Wait()
end
task.wait(math.max(0, 3 - (os.clock() - started)))
TweenService:Create(black, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
task.wait(0.6)
gui:Destroy()
