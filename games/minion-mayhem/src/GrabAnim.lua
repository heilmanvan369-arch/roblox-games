--[[ GrabAnim (ModuleScript, ReplicatedStorage)
     Minion grab fights: where everyone stands and every pose, as plain math.
     The server anchors both bodies at the spots from GrabAnim.place, and every screen
     (yours and everyone watching) plays the same poses on the joints, so the fight looks
     identical for all players and never fights the physics. ]]
local A = {}

-- quick-time keys: none of these are used by the game (WASD move, E use, F kick, R reload,
-- C/Z stance, L light, B menu, 1-3 items, Shift sprint, Ctrl walk, Space jump)
A.KEYS = { "G", "H", "J", "K", "N", "M", "T", "Y", "U", "V", "X", "P" }

local UP = Vector3.yAxis
local CF, ANG = CFrame.new, CFrame.Angles
local sin, cos, abs, clamp = math.sin, math.cos, math.abs, math.clamp

local function smooth(t)
	t = clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end
A.smooth = smooth

local function lerp(a, b, t)
	return a + (b - a) * t
end

-- smooth random wobble
local function wob(t, s)
	return sin(t * 1.9 + s) * 0.5 + sin(t * 3.7 + s * 2.3) * 0.3 + sin(t * 8.9 + s * 3.1) * 0.2
end

local function face(pos, dir)
	return CFrame.lookAt(pos, pos + dir)
end

-- Where both bodies go. f = flat direction from the player to the minion.
-- Returns player root CFrame, minion root CFrame, extra info.
function A.place(kind, rootCF, f, groundY, hipHeight)
	local stand = (hipHeight or 2) + 1 -- root height above the floor
	local here = Vector3.new(rootCF.Position.X, groundY, rootCF.Position.Z)
	if kind == "Pounce" then
		-- knocked flat on your back, feet toward the minion; it lands on top of you
		local pPos = here + UP * 0.55 - f * 1.2
		local pCF = CFrame.fromMatrix(pPos, f:Cross(UP), -f)
		local mCF = face(pPos + UP * 2.75 + f * 0.75, -f) * ANG(-0.95, 0, 0)
		local standPos = here + UP * stand + f * 0.4
		return pCF, mCF, {
			sit = face(pPos + UP * 0.95 + f * 0.25, f),
			crouch = face(pPos + UP * 1.55 + f * 0.6, f),
			stand = face(standPos, f),
		}
	elseif kind == "ArmGrab" then
		-- you stay on your feet; it latches onto both your arms and heaves
		local pPos = here + UP * stand
		local pCF = face(pPos, f)
		local mCF = face(here + UP * 2.5 + f * 2.7, -f)
		return pCF, mCF, { stand = pCF }
	end
	return rootCF, nil, {}
end

-- helpers that turn "move it in the world" into a joint offset
local function rel(base, target) -- Root joint offset that puts the body at target
	return base:ToObjectSpace(target)
end

------------------------------------------------------------------ player poses (R15)
-- Each returns { [jointName] = CFrame } for the player's Motor6Ds.
-- ctx: { pCF, info, start, phase times..., progress (0-1, your own screen only) }

local function idleArms(t, s, amt)
	return ANG(wob(t * 2, s) * 0.05 * amt, 0, 0)
end

function A.player(kind, stage, t, ctx)
	local p = {}
	local s = ctx.seed or 1
	local prog = ctx.progress or 0.5
	if kind == "Pounce" then
		if stage == "intro" or stage == "struggle" then
			-- flat on your back, knees up, feet planted in its belly, shoving it away
			local intro = stage == "intro" and smooth(t / 0.35) or 1
			local shake = (stage == "struggle" and 1 or intro) * (0.09 + 0.06 * (1 - prog))
			local push = stage == "struggle" and (0.5 + 0.5 * sin(t * 4.2 + s)) or 0
			local hip = lerp(0.2, 1.75 - 0.25 * prog, intro) + sin(t * 27 + s) * shake
			local knee = lerp(-0.3, -1.55 + 0.6 * prog + push * 0.25, intro) + sin(t * 31 + s * 2) * shake * 1.3
			p.LeftHip = ANG(hip + sin(t * 23) * shake * 0.6, 0, -0.18)
			p.RightHip = ANG(hip - sin(t * 25 + 1) * shake * 0.6, 0, 0.18)
			p.LeftKnee = ANG(knee, 0, 0)
			p.RightKnee = ANG(knee + sin(t * 29 + 2) * shake, 0, 0)
			p.LeftAnkle = ANG(0.5 * intro, 0, 0)
			p.RightAnkle = ANG(0.5 * intro, 0, 0)
			-- arms up, palms shoving at its chest, trembling
			local arm = lerp(0.3, 2.3, intro)
			p.LeftShoulder = ANG(arm + sin(t * 21 + s) * 0.12, 0, 0.35 + sin(t * 17) * 0.1)
			p.RightShoulder = ANG(arm + sin(t * 19 + s + 1) * 0.12, 0, -0.35 - sin(t * 15) * 0.1)
			p.LeftElbow = ANG(lerp(0.2, 0.9, intro) + push * 0.3, 0, 0)
			p.RightElbow = ANG(lerp(0.2, 0.9, intro) + push * 0.3, 0, 0)
			p.Waist = ANG(-0.25 * intro + sin(t * 5) * 0.05, wob(t, s) * 0.12, 0)
			p.Neck = ANG(-0.45 * intro, wob(t * 1.5, s) * 0.5 * intro, 0)
			p.Root = CF()
		elseif stage == "kick" then
			-- shaking eases off, then both legs fire out and launch it
			local k = smooth((t - 0.25) / 0.18)
			local shake = 0.05 * (1 - k)
			local hip = lerp(1.5, 1.95, k) + sin(t * 18) * shake
			p.LeftHip = ANG(hip, 0, -0.15)
			p.RightHip = ANG(hip, 0, 0.15)
			p.LeftKnee = ANG(lerp(-1.25, -0.05, k), 0, 0)
			p.RightKnee = ANG(lerp(-1.25, -0.05, k), 0, 0)
			p.LeftAnkle = ANG(lerp(0.5, -0.3, k), 0, 0)
			p.RightAnkle = ANG(lerp(0.5, -0.3, k), 0, 0)
			p.LeftShoulder = ANG(lerp(2.3, 0.9, k), 0, 0.5)
			p.RightShoulder = ANG(lerp(2.3, 0.9, k), 0, -0.5)
			p.LeftElbow = ANG(0.6, 0, 0)
			p.RightElbow = ANG(0.6, 0, 0)
			p.Waist = ANG(-0.25 + 0.15 * k, 0, 0)
			p.Neck = ANG(-0.45, 0, 0)
			p.Root = CF()
		elseif stage == "crush" then
			-- legs give out, violent shaking, then it drops its whole weight on you
			local give = smooth((t - 0.55) / 0.3)
			local shake = 0.22 * (1 - give)
			local hip = lerp(1.6, 0.35, give) + sin(t * 34) * shake
			p.LeftHip = ANG(hip + sin(t * 29) * shake, 0, -0.35 * give)
			p.RightHip = ANG(hip - sin(t * 31) * shake, 0, 0.35 * give)
			p.LeftKnee = ANG(lerp(-1.4, -2.3, give) + sin(t * 37) * shake, 0, 0)
			p.RightKnee = ANG(lerp(-1.4, -2.1, give) - sin(t * 33) * shake, 0, 0)
			p.LeftAnkle = ANG(0.4, 0, 0)
			p.RightAnkle = ANG(0.4, 0, 0)
			p.LeftShoulder = ANG(lerp(2.3, 1.2, give) + sin(t * 25) * shake, 0, lerp(0.35, 1.2, give))
			p.RightShoulder = ANG(lerp(2.3, 1.2, give) - sin(t * 23) * shake, 0, -lerp(0.35, 1.2, give))
			p.LeftElbow = ANG(lerp(0.9, 1.8, give), 0, 0)
			p.RightElbow = ANG(lerp(0.9, 1.8, give), 0, 0)
			p.Waist = ANG(-0.25 + 0.2 * give, 0, 0)
			p.Neck = ANG(lerp(-0.45, 0.2, give), sin(t * 9) * 0.3 * (1 - give), 0)
			p.Root = CF(0, 0, 0.12 * give) -- pressed into the floor
		elseif stage == "getup" then
			-- roll to sitting, plant a hand, push up to a crouch, stand
			local info = ctx.info
			local base = ctx.pCF
			local a = smooth(t / 0.45)
			local b = smooth((t - 0.4) / 0.4)
			local c = smooth((t - 0.75) / 0.45)
			local body = base:Lerp(info.sit, a)
			body = body:Lerp(info.crouch, b)
			body = body:Lerp(info.stand, c)
			p.Root = rel(base, body)
			local hip = lerp(0.3, 1.57, a)
			hip = lerp(hip, 1.7, b)
			hip = lerp(hip, 0, c)
			local knee = lerp(-0.2, -0.3, a)
			knee = lerp(knee, -2.2, b)
			knee = lerp(knee, 0, c)
			p.LeftHip = ANG(hip, 0, -0.1)
			p.RightHip = ANG(hip + 0.15 * b * (1 - c), 0, 0.1)
			p.LeftKnee = ANG(knee, 0, 0)
			p.RightKnee = ANG(knee * 0.9, 0, 0)
			p.LeftAnkle = ANG(lerp(0, 0.6, b) * (1 - c), 0, 0)
			p.RightAnkle = ANG(lerp(0, 0.6, b) * (1 - c), 0, 0)
			-- left hand pushes off the floor
			local hand = sin(clamp((t - 0.25) / 0.7, 0, 1) * math.pi)
			p.LeftShoulder = ANG(-0.3 * hand, 0, 0.35 * hand)
			p.RightShoulder = ANG(0.5 * hand, 0, -0.2 * hand)
			p.LeftElbow = ANG(0.2 * hand, 0, 0)
			p.RightElbow = ANG(0.7 * hand, 0, 0)
			p.Waist = ANG(lerp(0, 0.35, b) * (1 - c), 0, 0)
			p.Neck = ANG(-0.2 * (1 - c), 0, 0)
		end
	elseif kind == "ArmGrab" then
		local heave = ctx.heave or 0
		if stage == "intro" or stage == "struggle" then
			-- both arms yanked out in front, leaning back, heels dug in
			local intro = stage == "intro" and smooth(t / 0.3) or 1
			local tug = stage == "struggle" and math.max(0, sin(t * 3.4 + s)) ^ 3 or 0
			local shake = 0.06 + 0.05 * (1 - prog)
			local arm = lerp(0.1, 1.35 - 0.15 * tug, intro)
			p.LeftShoulder = ANG(arm + sin(t * 22) * shake, 0, -0.12)
			p.RightShoulder = ANG(arm + sin(t * 24 + 1) * shake, 0, 0.12)
			p.LeftElbow = ANG(lerp(0.2, 0.15, intro), 0, 0)
			p.RightElbow = ANG(lerp(0.2, 0.15, intro), 0, 0)
			p.Root = CF(0, -0.25 * intro, -0.35 * tug) * ANG(lerp(0, 0.35, intro) - 0.45 * tug + sin(t * 13) * 0.03, wob(t, s) * 0.1, 0)
			p.Waist = ANG(0.1 * intro - 0.25 * tug, wob(t * 1.3, s) * 0.15, 0)
			p.LeftHip = ANG(lerp(0, 0.55, intro) + 0.3 * tug, 0, -0.1)
			p.RightHip = ANG(lerp(0, -0.35, intro) + 0.2 * tug, 0, 0.1)
			p.LeftKnee = ANG(-0.55 * intro, 0, 0)
			p.RightKnee = ANG(-0.25 * intro - 0.3 * tug, 0, 0)
			p.Neck = ANG(-0.2 * intro + sin(t * 9) * 0.06, wob(t * 2, s) * 0.3, 0)
		elseif stage == "free" then
			-- rip both arms back and stumble a step
			local k = smooth(t / 0.25)
			local settle = smooth((t - 0.35) / 0.5)
			p.LeftShoulder = ANG(lerp(1.3, -0.5, k) * (1 - settle), 0, -0.3 * k * (1 - settle))
			p.RightShoulder = ANG(lerp(1.3, -0.5, k) * (1 - settle), 0, 0.3 * k * (1 - settle))
			p.LeftElbow = ANG(0.9 * k * (1 - settle), 0, 0)
			p.RightElbow = ANG(0.9 * k * (1 - settle), 0, 0)
			p.Root = CF(0, -0.25 * (1 - settle), 0.4 * k * (1 - settle)) * ANG(0.35 * (1 - settle), 0, 0)
			p.LeftHip = ANG(0.55 * (1 - settle), 0, 0)
			p.RightHip = ANG(-0.35 * (1 - settle), 0, 0)
			p.LeftKnee = ANG(-0.55 * (1 - settle), 0, 0)
			p.RightKnee = ANG(-0.25 * (1 - settle), 0, 0)
		elseif stage == "yank" then
			-- one last brutal heave pulls you off your feet toward it
			local k = smooth(t / 0.35)
			p.LeftShoulder = ANG(1.5 + 0.4 * k, 0, 0)
			p.RightShoulder = ANG(1.5 + 0.4 * k, 0, 0)
			p.Root = CF(0, -0.1, -1.4 * k) * ANG(-0.7 * k, 0, 0)
			p.Waist = ANG(-0.3 * k, 0, 0)
			p.LeftHip = ANG(-0.5 * k, 0, 0)
			p.RightHip = ANG(0.4 * k, 0, 0)
			p.LeftKnee = ANG(-0.2, 0, 0)
			p.RightKnee = ANG(-0.6 * k, 0, 0)
			p.Neck = ANG(0.3 * k, 0, 0)
		end
	elseif kind == "Duck" then
		local k = sin(clamp(t / 0.7, 0, 1) * math.pi)
		p.Root = CF(0, -1.3 * k, 0) * ANG(-0.25 * k, 0, 0)
		p.Waist = ANG(-0.55 * k, 0, 0)
		p.LeftHip = ANG(1.2 * k, 0, 0)
		p.RightHip = ANG(1.0 * k, 0, 0)
		p.LeftKnee = ANG(-1.9 * k, 0, 0)
		p.RightKnee = ANG(-1.7 * k, 0, 0)
		p.LeftAnkle = ANG(0.6 * k, 0, 0)
		p.RightAnkle = ANG(0.6 * k, 0, 0)
		p.LeftShoulder = ANG(1.2 * k, 0, 0.4 * k)
		p.RightShoulder = ANG(1.2 * k, 0, -0.4 * k)
		p.LeftElbow = ANG(1.4 * k, 0, 0)
		p.RightElbow = ANG(1.4 * k, 0, 0)
	elseif kind == "Grapple" then
		-- catch it, pivot on the hips and throw it past using its own speed
		local k = clamp(t / 0.75, 0, 1)
		local twist = sin(k * math.pi) * (k < 0.5 and 1 or 1)
		local turn = smooth(k) * 1.1 * (ctx.side or 1)
		local w = sin(k * math.pi)
		p.Root = CF(0, -0.35 * w, 0) * ANG(-0.15 * w, turn * w, 0)
		p.Waist = ANG(-0.2 * w, turn * 0.8 * w, 0)
		p.LeftShoulder = ANG(1.6 * w, 0, -0.3 * w)
		p.RightShoulder = ANG(1.6 * w, 0, 0.3 * w)
		p.LeftElbow = ANG(0.5 * w, 0, 0)
		p.RightElbow = ANG(0.5 * w, 0, 0)
		p.LeftHip = ANG(0.5 * w, 0, 0)
		p.RightHip = ANG(-0.3 * w, 0, 0)
		p.LeftKnee = ANG(-0.7 * w, 0, 0)
		p.RightKnee = ANG(-0.3 * w, 0, 0)
		p.Neck = ANG(0, -turn * 0.4 * w * twist, 0)
	end
	return p
end

------------------------------------------------------------------ minion poses
-- Minion joints: Root, Spine1, Spine2, Neck, Left/RightShoulder, Left/RightElbow, Left/RightHip
function A.minion(kind, stage, t, ctx)
	local p = {}
	local s = ctx.seed or 1
	local rage = ctx.rage or 1
	if kind == "Pounce" then
		if stage == "intro" or stage == "struggle" then
			-- snapping at your face, little arms going crazy, legs kicking
			local lunge = math.max(0, sin(t * 6.5 + s)) ^ 2
			local push = 1 - (ctx.progress or 0.5)
			p.Root = CF(0, -0.15 * lunge * push, -0.35 * lunge * push) * ANG(-0.25 * lunge, wob(t * 2, s) * 0.12, wob(t * 1.7, s + 4) * 0.15)
			p.Spine1 = ANG(-0.15 * lunge, wob(t * 3, s) * 0.2, 0)
			p.Spine2 = ANG(-0.2 * lunge, -wob(t * 3, s) * 0.2, 0)
			p.Neck = ANG(-0.35 + sin(t * 15 * rage) * 0.3, sin(t * 9 + s) * 0.45, sin(t * 11) * 0.25)
			for i, side in { -1, 1 } do
				local name = side < 0 and "Left" or "Right"
				local o = i * 2.1
				p[name .. "Shoulder"] = ANG(2.1 + sin(t * 19 * rage + o) * 0.9, 0, side * (0.5 + sin(t * 23 + o) * 0.5))
				p[name .. "Elbow"] = ANG(0.5 + abs(sin(t * 17 + o)) * 1.3, 0, 0)
				p[name .. "Hip"] = ANG(sin(t * 13 + o) * 0.7 + 0.4, 0, side * 0.2)
			end
			ctx.mouth = 0.5 + 0.5 * sin(t * 15 * rage)
		elseif stage == "kick" then
			local k = smooth((t - 0.25) / 0.18)
			p.Root = CF(0, 0.3 * k, 0.6 * k) * ANG(0.5 * k, 0, 0)
			p.Neck = ANG(0.5 * k, 0, 0)
			p.LeftShoulder = ANG(2.4, 0, -1.2 * k)
			p.RightShoulder = ANG(2.4, 0, 1.2 * k)
			p.LeftHip = ANG(0.9 * k, 0, 0)
			p.RightHip = ANG(0.9 * k, 0, 0)
			ctx.mouth = 1
		elseif stage == "crush" then
			-- rears up then drops all its weight and chomps
			local rear = smooth(t / 0.5) * (1 - smooth((t - 0.55) / 0.15))
			local drop = smooth((t - 0.55) / 0.15)
			p.Root = CF(0, 0.5 * rear - 0.9 * drop, 0.3 * rear - 0.5 * drop) * ANG(0.35 * rear - 0.3 * drop, 0, 0)
			p.Neck = ANG(-0.8 * drop + sin(t * 20) * 0.25, sin(t * 12) * 0.3, 0)
			p.LeftShoulder = ANG(2.8 * rear + 1.6 * drop, 0, -0.4)
			p.RightShoulder = ANG(2.8 * rear + 1.6 * drop, 0, 0.4)
			p.LeftElbow = ANG(0.4, 0, 0)
			p.RightElbow = ANG(0.4, 0, 0)
			ctx.mouth = 0.5 + 0.5 * sin(t * 22)
		end
	elseif kind == "ArmGrab" then
		local tug = math.max(0, sin(t * 3.4 + s)) ^ 3
		if stage == "intro" or stage == "struggle" then
			-- hanging off your arms like a monkey, leaning back and heaving
			local intro = stage == "intro" and smooth(t / 0.3) or 1
			p.Root = CF(0, 0.1 * tug, 0.2 * tug) * ANG(lerp(0, 0.45, intro) + 0.35 * tug, wob(t, s) * 0.12, wob(t * 1.4, s) * 0.12)
			p.Spine1 = ANG(0.1 * tug, 0, 0)
			p.Spine2 = ANG(0.15 * tug, 0, 0)
			p.Neck = ANG(-0.25 + sin(t * 14 * rage) * 0.2, sin(t * 8) * 0.3, 0)
			p.LeftShoulder = ANG(lerp(0.5, 2.05, intro) - 0.25 * tug, 0, 0.15)
			p.RightShoulder = ANG(lerp(0.5, 2.05, intro) - 0.25 * tug, 0, -0.15)
			p.LeftElbow = ANG(0.15 + 0.6 * tug, 0, 0)
			p.RightElbow = ANG(0.15 + 0.6 * tug, 0, 0)
			p.LeftHip = ANG(-0.5 - 0.2 * tug, 0, -0.15)
			p.RightHip = ANG(0.35 - 0.3 * tug, 0, 0.15)
			ctx.mouth = 0.4 + 0.6 * abs(sin(t * 12))
		elseif stage == "yank" then
			local k = smooth(t / 0.35)
			p.Root = CF(0, 0, 0.5 * k) * ANG(0.8 * k, 0, 0)
			p.LeftShoulder = ANG(2.3 - 1.4 * k, 0, 0.2)
			p.RightShoulder = ANG(2.3 - 1.4 * k, 0, -0.2)
			p.LeftElbow = ANG(1.5 * k, 0, 0)
			p.RightElbow = ANG(1.5 * k, 0, 0)
			p.Neck = ANG(-0.6 * k, 0, 0)
			ctx.mouth = 1
		elseif stage == "free" then
			p.Root = ANG(0.6, 0, 0)
			ctx.mouth = 1
		end
	elseif kind == "Lunge" then
		-- the wind-up: drops low, arms back, then springs
		local k = smooth(t / 0.4)
		p.Root = CF(0, -0.7 * k, 0) * ANG(-0.5 * k, 0, 0)
		p.Spine1 = ANG(-0.2 * k, 0, 0)
		p.Neck = ANG(0.5 * k + sin(t * 30) * 0.1, 0, 0)
		p.LeftShoulder = ANG(-1.1 * k, 0, -0.6 * k)
		p.RightShoulder = ANG(-1.1 * k, 0, 0.6 * k)
		p.LeftHip = ANG(1.1 * k, 0, 0)
		p.RightHip = ANG(1.1 * k, 0, 0)
		ctx.mouth = k
	end
	return p
end

-- which stage a fight is in at time t (seconds since it started)
function A.stage(fight, t)
	if not fight.outcome then
		if t < 0.35 then
			return "intro", t
		end
		return "struggle", t
	end
	local o = t - fight.outcomeAt
	if fight.kind == "Pounce" then
		if fight.outcome == "pass" then
			if o < 0.6 then
				return "kick", o
			end
			return "getup", o - 0.6
		elseif fight.outcome == "crush" then
			if o < 1.1 then
				return "crush", o
			end
			return "getup", o - 1.1
		end
	elseif fight.kind == "ArmGrab" then
		if fight.outcome == "pass" then
			return "free", o
		end
		return "yank", o
	end
	return "struggle", t
end

return A
