--[[
	MONEY (ModuleScript, ServerScriptService) - every money change in the game goes through here.

	Two balances, that's it:
	CASH  = money on you (the player's "Cash" attribute, on the HUD). It's at risk: robbers
	        take it, and dying drops part of it on the ground (MoneyDials > DeathDropPct).
	STORE = the shop's shared money (PizzeriaShared > Values > Funds): supplies, power, water.
	        Cash goes in at an ATM, the phone's STORE tab, a register or the office safe.
	        Only the manager can take money back out of the store.
	Amounts are always whole dollars, never negative, never more than the source holds.

	Money.Cash(p) / Money.Store()
	Money.Give(p, n)          -> pay into their cash (wages, tips, customers)
	Money.Take(p, n)          -> exactly n out of their cash, or false
	Money.TakeAll(p)          -> all their cash (a robbery); returns the amount
	Money.Spend(p, n)         -> their cash first, then the store; false if not enough
	Money.Deposit(p, n)       -> cash -> store
	Money.Withdraw(p, n)      -> store -> cash (manager only)
	Money.Exact(x)            -> a clean whole amount or nil
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Money = {}

local DEFAULTS = {
	DeathDropPct = 50, -- % of your cash dropped where you die
}
local dials = ReplicatedStorage:FindFirstChild("MoneyDials") or Instance.new("Configuration")
dials.Name = "MoneyDials"
for k, v in DEFAULTS do
	if dials:GetAttribute(k) == nil then
		dials:SetAttribute(k, v)
	end
end
dials.Parent = ReplicatedStorage
function Money.Dial(name)
	local v = dials:GetAttribute(name)
	return v == nil and DEFAULTS[name] or v
end

function Money.Exact(x)
	x = tonumber(x)
	if not x or x ~= x or x == math.huge or x == -math.huge then
		return nil
	end
	x = math.floor(x)
	return x > 0 and x or nil
end

local function funds()
	local shared = ReplicatedStorage:FindFirstChild("PizzeriaShared")
	return shared and shared.Values:FindFirstChild("Funds")
end
function Money.Cash(p)
	return math.max(0, math.floor(p:GetAttribute("Cash") or 0))
end
function Money.Store()
	local f = funds()
	return f and f.Value or 0
end

function Money.Give(p, n)
	n = Money.Exact(n)
	if not n or not p.Parent then
		return 0
	end
	p:SetAttribute("Cash", Money.Cash(p) + n)
	return n
end
function Money.Take(p, n)
	n = Money.Exact(n)
	if not n or n > Money.Cash(p) then
		return false
	end
	p:SetAttribute("Cash", Money.Cash(p) - n)
	return true
end
function Money.TakeAll(p)
	local n = Money.Cash(p)
	p:SetAttribute("Cash", 0)
	return n
end
function Money.Spend(p, n)
	n = Money.Exact(n)
	local f = funds()
	if not n or n > Money.Cash(p) + Money.Store() then
		return false
	end
	local fromCash = math.min(n, Money.Cash(p))
	p:SetAttribute("Cash", Money.Cash(p) - fromCash)
	if f then
		f.Value -= n - fromCash
	end
	return true
end
function Money.Deposit(p, n)
	n = Money.Exact(n)
	local f = funds()
	if not n then
		return false, "Enter an amount (whole dollars)."
	elseif not f then
		return false, "The store's books are closed."
	elseif n > Money.Cash(p) then
		return false, ("You only have $%d on you."):format(Money.Cash(p))
	end
	p:SetAttribute("Cash", Money.Cash(p) - n)
	f.Value += n
	return true
end
function Money.Withdraw(p, n)
	n = Money.Exact(n)
	local f = funds()
	if not n then
		return false, "Enter an amount (whole dollars)."
	elseif not p:GetAttribute("IsManager") then
		return false, "Only the manager can take money out of the store."
	elseif not f or n > f.Value then
		return false, ("The store only has $%d."):format(Money.Store())
	end
	f.Value -= n
	p:SetAttribute("Cash", Money.Cash(p) + n)
	return true
end

return Money
