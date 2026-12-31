-- Superhuman 1.0.0. Copyright (c) 2026 the author of Superhuman. No reuploads, resale or use in other mods without permission: LICENSE.txt




















local CFG = require("@/tune")
local Pad = (function()
return function(CFG)
local P = {}
local C = CFG.pause
local input = vise.input
-- edgepad.asi reads the DualSense itself, because VISE's pad reading gets nothing in LMB.
local BIT = { A = 0, B = 1, X = 2, Y = 3, LB = 4, RB = 5, LT = 6, RT = 7, LS = 10, RS = 11, DPAD_UP = 14, DPAD_RIGHT = 15, DPAD_DOWN = 16, DPAD_LEFT = 17 }
local AXIS = { LX = "lx", LY = "ly", RX = "rx", RY = "ry", LT = "lt", RT = "rt" }
local edge, edgeAt, told = nil, -9, false
pcall(vise.events.on, "edgepad:state", function(v)
	if type(v) == "string" then
		local t = {}
		for k, n in string.gmatch(v, '"(%a+)":(-?[%d%.]+)') do t[k] = tonumber(n) end
		v = t
	end
	if type(v) ~= "table" or not v.b then return end
	edge, edgeAt = v, vise.time.clock()
	if not told then told = true; pcall(vise.events.emit, "edgepad:ok") end
end)
local function live() return edge and vise.time.clock() - edgeAt < 0.5 and edge or nil end
local function padDown(n)
	local e = live()
	if e and BIT[n] and bit32.btest(e.b, bit32.lshift(1, BIT[n])) then return true end
	return input.pad_is_down(n) == true
end
P.fake = nil
local READ = {
	pad = padDown, key = function(n) return input.is_down(n) == true end, vk = function(n) return input.is_key_down(n) == true end,
	game = function(h) local ok, down = pcall(vise.native.call, "PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, h); return ok and down == true end,
}
local seen, deaf, keep = { pad = {}, key = {}, vk = {}, game = {} }, { pad = {}, key = {}, vk = {}, game = {} }, { pad = {}, key = {}, vk = {}, game = {} }
local ran, woke = 0, nil
local real = vise.time.clock
local function ask(kind, n)
	local down, till = READ[kind](n), keep[kind][n]
	if deaf[kind][n] then
		if not down then deaf[kind][n] = nil end
		down = false
	elseif till then
		if down or real() > till then keep[kind][n] = nil else down = true end
	end
	seen[kind][n] = down and ran or 0
	return down
end
local function wakes(t)
	woke = ran + 1
	for kind, names in pairs(seen) do
		for n, at in pairs(names) do
			local down, was = READ[kind](n), at >= ran - 1 and at > 0
			deaf[kind][n] = down and not was or nil
			keep[kind][n] = was and not down and t + C.keep or nil
		end
	end
end
P.is = function(n) if P.fake then return P.fake[n] == true end return ask("pad", n) end
P.key = function(n) if P.fake then return P.fake["key:" .. n] == true end return ask("key", n) end
P.vk = function(n) if P.fake then return P.fake["vk:" .. n] == true end return ask("vk", n) end
P.game = function(h) return ask("game", h) end
P.axis = function(n) if P.fake then return P.fake[n] or 0 end local e = live() if e and AXIS[n] then return e[AXIS[n]] or 0 end return input.pad_axis(n) end
local held = {}
P.tapped = function(n)
	if not P.fake then return input.just_pressed(n) and woke ~= ran end
	local was = held[n]
	held[n] = P.fake[n] == true
	return held[n] and not was
end
local base, from, slow = 0, 0, nil
local function timer() local ok, ms = pcall(vise.native.call, "MISC::GET_GAME_TIMER", "->i32"); return ok and ms and ms / 1000 or nil end
local at = 0
P.k, P.real = 1, real
local clock, clockT, lastT, stopT, moved
P.frame = function()
	local c, t = timer(), real()
	P.stood, P.still = nil, stopT and t - stopT or 0
	for kind, names in pairs(deaf) do for n in pairs(names) do if not READ[kind](n) then names[n] = nil end end end
	if not c then return false end
	if slow then at = c end
	if c == clock then
		lastT = t
		if moved and not stopT and t - clockT > C.after then stopT = t end
		if stopT then return true end
	else
		if clock then
			moved = true
			local lost = stopT and t - stopT or math.max(t - lastT - math.max(c - clock, 0), 0)
			if stopT or lost > C.after then
				if not slow then from = from + lost end
				P.stood = stopT and t - clockT or lost
				if P.stood > C.menu then wakes(t) end
			end
		end
		clock, clockT, lastT, stopT = c, t, t, nil
	end
	ran = ran + 1
	return false
end
P.now = function() return base + (slow and at or stopT or real()) - from end
P.pace = function(k)
	base = P.now()
	slow, P.k = k < 1, k
	if slow then at = timer() or at end
	if stopT then stopT = real() end
	from = slow and at or stopT or real()
end
return P
end
end)()(CFG)

local DATA = require("@/clips")
DATA.more = require("@/more")
local CARRIER_MODEL = "prop_am_orn_clown_01b"
local PI = math.pi

local E = {}
local HASHES = {}
local function J(s)
	local h = HASHES[s]
	if h == nil then h = vise.joaat(s); HASHES[s] = h end
	return h
end
local function log(s) vise.log("control: " .. s) end
local now = Pad.now

local calls = { n = 0, broken = {} }
calls.took = function(name, t0, fine, a, b, c)
	if t0 and Pad.real() - t0 > calls.slow.s then calls.slow.s, calls.slow.name = Pad.real() - t0, name end
	if fine then return a, b, c end
	if not calls.broken[name] then
		calls.broken[name] = true
		log(name .. " does not work: " .. tostring(a))
	end
	return nil
end
local KEEPS = { ["ENTITY::GET_ENTITY_MODEL"] = {}, ["ENTITY::IS_ENTITY_A_PED"] = {}, ["ENTITY::IS_ENTITY_A_VEHICLE"] = {}, ["PED::IS_PED_HUMAN"] = {}, ["PED::IS_PED_MALE"] = {} }
local SOON = { ["ENTITY::GET_ENTITY_POPULATION_TYPE"] = {} }
for n, k in pairs(SOON) do KEEPS[n] = k end
calls.fresh = function() for _, k in pairs(SOON) do table.clear(k) end end
local native = vise.native.call
calls.turn, calls.forget, calls.soon = 0, 0, 0
calls.next = function(t)
	calls.turn = calls.turn + 1
	if t > calls.soon then calls.soon = t + 1; calls.fresh() end
	if t > calls.forget then
		calls.forget = t + 5
		for _, k in pairs(KEEPS) do table.clear(k) end
	end
end
local function call(name, sig, ...)
	local k, e = KEEPS[name], nil
	if k then
		e = ...
		if e ~= nil and k[e] ~= nil then return k[e] end
	end
	calls.n = calls.n + 1
	if k and e ~= nil then
		local a = calls.took(name, calls.slow and Pad.real(), pcall(native, name, sig, ...))
		k[e] = a
		return a
	end
	if calls.slow then return calls.took(name, Pad.real(), pcall(native, name, sig, ...)) end
	local fine, a, b, c = pcall(native, name, sig, ...)
	if fine then return a, b, c end
	return calls.took(name, nil, fine, a)
end

E.PI, E.log = PI, log
;(function()
return function(E)
local PI, log = E.PI, E.log

local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function len(a) return math.sqrt(dot(a, a)) end
local function scale(a, k) return { a[1] * k, a[2] * k, a[3] * k } end
local function plus(a, b) return { a[1] + b[1], a[2] + b[2], a[3] + b[3] } end
local function minus(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
local function along(a, b, k) return { a[1] + b[1] * k, a[2] + b[2] * k, a[3] + b[3] * k } end
local function cross(a, b)
	return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] }
end
local function unit(a, other)
	local l = len(a)
	if l < 1e-5 then return other or { 0, 0, 1 } end
	return { a[1] / l, a[2] / l, a[3] / l }
end
local function flat(a) return { a[1], a[2], 0 } end
local function mix(a, b, k) return { a[1] + (b[1] - a[1]) * k, a[2] + (b[2] - a[2]) * k, a[3] + (b[3] - a[3]) * k } end
local function clamp(x, a, b) if x < a then return a elseif x > b then return b end return x end
local function smooth(x) x = clamp(x, 0, 1); return x * x * (3 - 2 * x) end
local function ease(rate, dt) return 1 - math.exp(-rate * dt) end

local function qrot(q, v)
	local t = scale(cross(q, v), 2)
	return plus(along(v, t, q[4]), cross(q, t))
end
local function angles(r, f, u)
	if f[1] * f[1] + f[2] * f[2] < 1e-8 then return f[3] > 0 and PI / 2 or -PI / 2, 0, math.atan2(r[2], r[1]) end
	return math.asin(clamp(f[3], -1, 1)), math.atan2(-r[3], u[3]), math.atan2(-f[1], f[2])
end
local function qvec(v)
	local a = len(v)
	if a < 1e-6 then return { 0, 0, 0, 1 } end
	local s = math.sin(a / 2) / a
	return { v[1] * s, v[2] * s, v[3] * s, math.cos(a / 2) }
end
local function wrap(a) return (a + PI) % (2 * PI) - PI end
local function yawOf(f) return math.atan2(-f[1], f[2]) end

local notes, seenNote = 0, {}
local function note(s)
	local kind = string.gsub(s, "[%d%.]+", "#")
	seenNote[kind] = (seenNote[kind] or 0) + 1
	if seenNote[kind] <= 6 and notes <= 600 then notes = notes + 1; log(s .. (seenNote[kind] == 6 and " (not told again)" or "")) end
end
local function drift(t, seed)
	return math.sin(t * 0.83 + seed) * 0.5 + math.sin(t * 1.37 + seed * 2.3) * 0.3 + math.sin(t * 2.11 + seed * 4.1) * 0.2
end
local function spring(x, v, want, stiff, damp, dt)
	local steps = math.max(1, math.ceil(dt * 120))
	local h = dt / steps
	local c = 2 * damp * math.sqrt(stiff)
	for _ = 1, steps do
		for i = 1, #x do
			v[i] = v[i] + ((want[i] - x[i]) * stiff - v[i] * c) * h
			x[i] = x[i] + v[i] * h
		end
	end
end

E.dot, E.len, E.scale, E.plus, E.minus, E.along, E.cross, E.unit, E.flat, E.mix = dot, len, scale, plus, minus, along, cross, unit, flat, mix
E.clamp, E.smooth, E.ease, E.qrot, E.angles, E.qvec, E.wrap, E.yawOf, E.note = clamp, smooth, ease, qrot, angles, qvec, wrap, yawOf, note
E.drift, E.spring = drift, spring
end
end)()(E)
local dot, len, scale, plus, minus, along, cross, unit, flat, mix = E.dot, E.len, E.scale, E.plus, E.minus, E.along, E.cross, E.unit, E.flat, E.mix
local clamp, smooth, ease, qrot, angles, qvec, wrap, yawOf, note = E.clamp, E.smooth, E.ease, E.qrot, E.angles, E.qvec, E.wrap, E.yawOf, E.note
local drift, spring = E.drift, E.spring
E.calls, E.call, E.now, E.CARRIER_MODEL, E.CFG, E.J = calls, call, now, CARRIER_MODEL, CFG, J
require("@/game")(E)
local NOBODY, me, meet, exists, coords, velocity, setVelocity = E.NOBODY, E.me, E.meet, E.exists, E.coords, E.velocity, E.setVelocity
local setCoords, Move, setRotation, push, knock, heal, isPed, delete = E.setCoords, E.Move, E.setRotation, E.push, E.knock, E.heal, E.isPed, E.delete
local Guard, invincible, SOLID, loads, ray, made, slotTick, carrier = E.Guard, E.invincible, E.SOLID, E.loads, E.ray, E.made, E.slotTick, E.carrier
local bits, slabs, Near, Cam, dust, shake, rumble = E.bits, E.slabs, E.Near, E.Cam, E.dust, E.shake, E.rumble
local Voice = DATA.more.voice({ turn = calls.next, now = Pad.real, log = log, call = call, CFG = CFG, len = len, minus = minus, clamp = clamp, coords = coords, exists = exists, takes = DATA.takes })
local sound, loopStart, loopStop, loopsOff, Ear = Voice.sound, Voice.loopStart, Voice.loopStop, Voice.loopsOff, Voice.Ear

E.Pad, E.Ear = Pad, Ear
DATA.more.keys(E)
local camera, BTN, pad, key, readButtons = E.camera, E.BTN, E.pad, E.key, E.readButtons

local L = {
	CHEST = 0.45,
	BELOW = 0.06,
	on = false, p = { 0, 0, 0 }, v = { 0, 0, 0 }, f = { 0, 1, 0 }, yaw = 0, a = { 0, 0, 0 }, av = { 0, 0, 0 }, ground = 99, ended = -9,
	hero = nil, brakeT = -9, seen = 0,
}
local CLIPS = DATA.clips
for id, w in pairs(DATA.whirl) do CLIPS[id].whirl = w end
for id, w in pairs(DATA.go) do
	local c = CLIPS[id]
	c.go = {}
	for x in string.gmatch(w, "%-?%d+") do c.go[#c.go + 1] = tonumber(x) / 1000 end
end
for id, w in pairs(DATA.hip) do
	local c = CLIPS[id]
	c.hip = {}
	for x in string.gmatch(w, "%-?%d+") do c.hip[#c.hip + 1] = tonumber(x) / 1000 end
	for i, z in ipairs(c.hip) do if z < (c.low or -0.18) then c.low, c.lowT = z, (i - 1) / 5 end end
end
for id, c in pairs(CLIPS) do
	c.name, c.dict, c.clip, c.woman = id, J("cpw_" .. id), J(id), string.sub(id, -2) == "_f"
	c.id = c.woman and string.sub(id, 1, -3) or id
	c.eyed = string.sub(c.id, -2) == "_e"
	if c.eyed then c.id = string.sub(c.id, 1, -3) end
	if string.sub(c.id, 1, 5) == "perch" then c.on = false end
	c.people = c.id == "thrown" or string.sub(c.id, 1, 4) == "held" or string.sub(c.id, 1, 4) == "neck" or string.sub(c.id, 1, 1) == "k" and string.sub(c.id, 1, 4) ~= "kick"
end
local Anim = { t = -9, t0 = nil, ready = 0, body = nil, cast = nil, woman = false, last = {} }
Anim.mix = (function()
return function(E)
	local CFG, CLIPS, AT, now, clamp = E.CFG, E.CLIPS, E.AT, E.now, E.clamp
	local X = {}
	local rows = {}
	for id, c in pairs(CLIPS) do
		local name, var = string.match(c.id, "^(%w+)_([blrv])$")
		if name then
			c.id, c.var = name, var
			local x = CLIPS[name .. (c.eyed and "_e" or "") .. (c.woman and "_f" or "")]
			if x then c.root = x; x.vars = x.vars or {}; table.insert(x.vars, c) end
		end
	end
	local function rowsOf(c)
		local r = rows[c.name]
		if r == nil then
			local text = AT[c.name] or c.eyed and AT[(string.gsub(c.name, "_e", "", 1))]
			r = false
			if text then
				local n = 0
				r = {}
				for x in string.gmatch(text, "%-?%d+") do
					if n % 13 == 0 then r[#r + 1] = {} end
					n = n + 1
					table.insert(r[#r], tonumber(x))
				end
			end
			rows[c.name] = r
		end
		return r
	end
	local where
	where = function(c, t)
		local r = rowsOf(c)
		if not r then return nil end
		local f = (c.loop and t % c.s or clamp(t, 0, c.s)) * 30
		if c.root and f > r[#r][1] then return where(c.root, t) end
		local a, b = r[1], r[1]
		for i = 2, #r do
			b = r[i]
			if b[1] >= f then break end
			a = b
		end
		local k = b[1] > a[1] and clamp((f - a[1]) / (b[1] - a[1]), 0, 1) or 0
		local o = {}
		for i = 2, 13 do o[i - 1] = a[i] + (b[i] - a[i]) * k end
		return o
	end
	X.shown = function(b)
		local p = where(b.c, now() - b.t)
		local k = p and b.from and b.mixed > 0 and (now() - b.t0) / b.mixed or 1
		if k >= 1 then return p end
		k = math.max(k, 0)
		k = k * k * (3 - 2 * k)
		for i = 1, 12 do p[i] = b.from[i] + (p[i] - b.from[i]) * k end
		return p
	end
	X.begun = function(old) if old then return X.shown(old) end return X.game and X.game() or nil end
	local function far(p, q)
		local most = 0
		for i = 1, 10, 3 do most = math.max(most, (p[i] - q[i]) ^ 2 + (p[i + 1] - q[i + 1]) ^ 2 + (p[i + 2] - q[i + 2]) ^ 2) end
		return math.sqrt(most) / 100
	end
	X.pick = function(old, c, blend, phase)
		local p = X.begun(old)
		if not p then return c, blend end
		if c.root and c.root.ready then c = c.root end
		local t = (phase or 0) * c.s
		local q = where(c, t)
		local way = q and far(p, q)
		if not way then return c, blend end
		local best = way
		for _, v in ipairs(c.vars or {}) do
			local o = v.ready and where(v, t)
			local d = o and far(p, o)
			if d and d + 0.1 < best then c, way, best = v, d, d + 0.1 end
		end
		if c.quick then return c, blend end
		return c, math.max(blend, math.min(way / (old and c.hard and CFG.blend_fast or CFG.blend_soft), CFG.blend_most, 0.6 * (c.s - t), X.most or 9))
	end
	X.meet = function(old, c, blend, due)
		if c.root and c.root.ready then c = c.root end
		local p, skip = X.begun(old), 0
		local q = where(c, 0)
		if not p or not q then return c, blend, 0 end
		local way = far(p, q)
		local best = way
		for _, v in ipairs(c.vars or {}) do
			local t = math.max(v.meet - due, 0)
			local o = v.ready and t <= CFG.meet_skip and where(v, t)
			local d = o and far(p, o)
			if d and d + 0.1 < best then c, way, best, skip = v, d, d + 0.1, t end
		end
		return c, math.max(blend, math.min(math.max(way / CFG.blend_fast, 0.4 * due), math.max(due, 2 * blend))), skip
	end
	X.same = function(old, c)
		for _, v in ipairs(old.c.var and c.vars or {}) do if v.var == old.c.var and v.ready then return v end end
		return c
	end
	return X
end
end)()({ CFG = CFG, CLIPS = CLIPS, now = now, clamp = clamp, AT = require("@/at") })
E.Anim, E.CLIPS, E.L = Anim, CLIPS, L
DATA.more.anim(E)
local loadClips, rawPlay, act, bodyAge, bodyIs, bodyBusy, bodyStop = E.loadClips, E.rawPlay, E.act, E.bodyAge, E.bodyIs, E.bodyBusy, E.bodyStop
L.frame = (function()
return function(E)
local now, log, calls = E.now, E.log, E.calls
local X = { of = {}, list = {}, ends = {}, hard = {}, said = {}, sub = 0, all = 0 }
local STEP, MOST = 1.2, 64
local function bucket(ms) return ms <= 0.01 and 1 or math.min(MOST, 1 + math.ceil(math.log(ms / 0.01) / math.log(STEP))) end
local function new(name)
	local s = { name = name, ms = 0, sum = 0, most = 0, h = {} }
	X.of[name], X.list[#X.list + 1] = s, s
	return s
end
X.fault = function(name, why)
	why = tostring(why)
	X.all = X.all + 1
	X.said[why] = (X.said[why] or 0) + 1
	if X.told then pcall(X.told, "fault " .. name .. ": " .. why) end
	if X.said[why] == 1 or X.said[why] % 200 == 0 then log("fault in " .. name .. ": " .. why .. " (" .. X.said[why] .. ")") end
end
X.try = function(name, f, ...)
	local fine, a = pcall(f, ...)
	if fine then return a end
	X.fault(name, a)
	return nil
end
X.run = function(name, f, ...)
	local s, t = X.of[name] or new(name), now()
	if s.rest then
		if t < s.rest then return nil end
		s.rest = nil
	end
	local before = X.sub
	X.sub = 0
	local fine, a = true, nil
	if X.hard[name] then a = f(...) else fine, a = pcall(f, ...) end
	local d = now() - t
	s.ms, X.sub = s.ms + 1000 * math.max(0, d - X.sub), before + d
	if fine then return a end
	X.fault(name, a)
	if t - (s.badT or -99) > 10 then s.badT, s.bad = t, 0 end
	s.bad = s.bad + 1
	if s.bad >= 3 then s.rest, s.badT = t + 10, nil; log(name .. " rests for 10 s: three faults") end
	if X.ends[name] then X.try(name .. ", tidying up", X.ends[name], "fault") end
	return nil
end
X.part = function(name, f, ...)
	local s, t, before = X.of[name] or new(name), now(), X.sub
	X.sub = 0
	local a, b = f(...)
	local d = now() - t
	s.ms, X.sub = s.ms + 1000 * math.max(0, d - X.sub), before + d
	return a, b
end

local function share(h, n)
	local left = 0.05 * n
	for i = MOST, 1, -1 do
		left = left - (h[i] or 0)
		if left < 0 then return 0.01 * STEP ^ (i - 1) end
	end
	return 0
end
local function dearer(u, v) return u.ms > v.ms end
local function worse(u, v) return u.most > v.most end
local function report(o)
	local all = {}
	for _, s in ipairs(X.list) do
		if s.most > 0 then all[#all + 1] = { name = s.name, average = s.sum / o.n, share = share(s.h, o.n), most = s.most } end
		s.sum, s.most, s.h = 0, 0, {}
	end
	table.sort(all, worse)
	X.last = { frames = o.n, seconds = o.t - o.t0, average = o.sum / o.n, share = share(o.h, o.n), most = o.most, peak = o.peak, systems = all, faults = X.all }
	if o.n < 30 then return end
	log(string.format("cost: %.0f s of flight, %d frames: %.2f ms on the average, 95 %% below %.1f, at most %.1f: %s", X.last.seconds, o.n, X.last.average, X.last.share, o.most, o.peak or "-"))
	local line = {}
	for i, s in ipairs(all) do
		if i > 12 then break end
		line[i] = string.format("%s %.2f %.1f %.1f", s.name, s.average, s.share, s.most)
	end
	log("cost: average, 95 %, most: " .. table.concat(line, "; "))
end
local gapT = nil
local function pace(o, t, where)
	local d = gapT and t - gapT
	gapT = t
	if not d or d > 0.6 then return end
	o.gaps, o.gap = (o.gaps or 0) + 1, (o.gap or 0) + d
	o.late, o.calls, o.worst, o.lates = o.late or 0, (o.calls or 0) + calls.n, math.max(o.worst or 0, d), o.lates or {}
	if d > 0.025 then
		o.late = o.late + 1
		local w = where()
		o.lates[w] = (o.lates[w] or 0) + 1
	end
end
local function told(o)
	if X.also then X.also() end
	if not o.gaps then return end
	local all = {}
	for w, n in pairs(o.lates) do all[#all + 1] = { w = w, n = n } end
	table.sort(all, function(a, b) return a.n > b.n end)
	for i, x in ipairs(all) do all[i] = i <= 8 and x.w .. " " .. x.n or nil end
	log(string.format("pace: %.1f ms a picture on the average, %d of %d took longer than 25, the longest %.0f; %.0f calls a picture; %s; late ones: %s", 1000 * o.gap / o.gaps, o.late, o.gaps, 1000 * o.worst,
		o.calls / o.gaps, X.puffs and X.puffs() or "-", #all > 0 and table.concat(all, ", ") or "none"))
end
X.close = function(flies, own, where)
	local o, t, total, rest = X.now, now(), 1000 * own, 1000 * own
	if flies and not o then
		o = { t0 = t, n = 0, sum = 0, most = 0, h = {} }
		X.now = o
	end
	for _, s in ipairs(X.list) do rest = rest - s.ms end
	if flies then pace(o, t, where) else gapT = nil end
	if o and flies then
		o.n, o.t, o.sum = o.n + 1, t, o.sum + total
		local b = bucket(total)
		o.h[b] = (o.h[b] or 0) + 1
		for _, s in ipairs(X.list) do
			if s.ms > 0 then
				b = bucket(s.ms)
				s.sum, s.most, s.h[b] = s.sum + s.ms, math.max(s.most, s.ms), (s.h[b] or 0) + 1
			end
		end
		if total > o.most then
			o.most = total
			local top = {}
			for _, s in ipairs(X.list) do if s.ms > 0.05 then top[#top + 1] = { name = s.name, ms = s.ms } end end
			top[#top + 1] = { name = "the rest", ms = rest }
			table.sort(top, dearer)
			local said = {}
			for i = 1, math.min(4, #top) do said[i] = string.format("%s %.1f", top[i].name, top[i].ms) end
			local slow = calls.slow
			o.peak = string.format("%.1f s after the start, %s, %d calls: %s%s", t - o.t0, where(), calls.n, table.concat(said, ", "), slow and slow.name and string.format("; the longest call %s %.1f", slow.name, 1000 * slow.s) or "")
		end
	end
	local line
	if calls.slow then
		line = {}
		for _, s in ipairs(X.list) do if s.ms >= 0.02 then line[#line + 1] = string.format("%s:%.2f", string.gsub(s.name, "[ ,:|]", "_"), s.ms) end end
		line = table.concat(line, ",")
	end
	for _, s in ipairs(X.list) do s.ms = 0 end
	X.sub, calls.n = 0, 0
	if calls.slow then calls.slow = { s = 0 } end
	if o and not flies then X.now = nil; report(o); if o.n >= 30 then told(o) end end
	return line
end
X.skip = function()
	for _, s in ipairs(X.list) do s.ms = 0 end
	X.sub, calls.n = 0, 0
end
X.deep = function(on)
	if on then calls.slow = calls.slow or { s = 0 } else calls.slow = nil end
end
return X
end
end)()({ now = Pad.real, log = log, calls = calls })
L.state = (function()
return function(E)
local L, now, log = E.L, E.now, E.log
local KEEPS = { fast = "hero", slam = "slam", wall = "wall", land = "down", leave = "leave", perch = "perch", run = "run", fight = "fight" }
local WAYS = {
	off = "hover", hover = "fast slam wall land leave off perch run fight", fast = "hover slam wall land leave off run", slam = "hover fast land leave off",
	wall = "hover fast leave off", land = "hover fast off", leave = "hover off", perch = "hover land leave off", run = "hover fast off", fight = "hover leave off",
}
local FLIES = { hover = true, fast = true, slam = true, wall = true, perch = true }
local X = { HANDS = { fast = true, slam = true, wall = true, run = true, fight = true }, at = "off", t0 = -9, odd = 0, path = {}, said = {} }
for from, list in pairs(WAYS) do
	local to = {}
	for name in string.gmatch(list, "%w+") do to[name] = true end
	WAYS[from] = to
end
local function strange(what)
	X.odd = X.odd + 1
	if X.said[what] then return end
	X.said[what] = true
	log("state: " .. what .. ", after " .. table.concat(X.path, " "))
end
X.go = function(to, data)
	local from = X.at
	if from ~= to then
		if not WAYS[from][to] then strange("there is no way from " .. from .. " to " .. to) end
		for _, n in pairs(KEEPS) do L[n] = nil end
		L.sink = nil
		L.flare = nil
		X.path[#X.path + 1] = to
		if #X.path > 8 then table.remove(X.path, 1) end
		X.t0 = now()
	end
	X.at, L.on = to, to ~= "off"
	if KEEPS[to] then L[KEEPS[to]] = data end
	if X.HANDS[to] and L.arms then L.arms.empty() end
end
X.flies = function() return FLIES[X.at] == true end
X.name = function()
	local h = L.hero
	if h then return h.plunge and "plunge" or h.tuck and "tuck" or "hero" .. h.gear end
	return X.at == "land" and "down" or X.at
end
X.check = function()
	for at, n in pairs(KEEPS) do
		if (L[n] ~= nil) ~= (X.at == at) then strange("in " .. X.at .. " L." .. n .. (L[n] and " is there" or " is missing")) end
	end
end
return X
end
end)()({ now = now, log = log, L = L })
L.move = (function()
return function(E)
local L, log = E.L, E.log
local X = { by = nil, pairs = {}, n = 0 }
X.lead = function(who, v)
	if X.by and X.by ~= who then
		local k = who .. " after " .. X.by
		if X.pairs[k] or X.n < 40 then
			if not X.pairs[k] then X.n = X.n + 1 end
			X.pairs[k] = (X.pairs[k] or 0) + 1
		end
	end
	X.by, L.v = who, v
end
X.turn = function(_, v) L.v = v end
X.push = X.turn
X.rise = function(_, z) L.v[3] = z end
X.next = function() X.by = nil end
X.tell = function()
	if X.n == 0 then return end
	local out = {}
	for k, n in pairs(X.pairs) do out[#out + 1] = { k, n } end
	table.sort(out, function(a, b) return a[2] > b[2] end)
	for i = 1, #out do out[i] = i <= 10 and out[i][1] .. " " .. out[i][2] or nil end
	log("check: two at the speed in one picture: " .. table.concat(out, ", "))
	X.pairs, X.n = {}, 0
end
return X
end
end)()({ log = log, L = L })
L.frame.also = L.move.tell

;(function()
return function(E)
local L, along, scale, cross, qvec, qrot, Anim, clamp, bodyAge, PI = E.L, E.along, E.scale, E.cross, E.qvec, E.qrot, E.Anim, E.clamp, E.bodyAge, E.PI
local ease, wrap, smooth, now, len, plus, Move, CFG, carrier, angles = E.ease, E.wrap, E.smooth, E.now, E.len, E.plus, E.Move, E.CFG, E.carrier, E.angles
local setRotation, setVelocity, me, call, exists, setCoords, coords = E.setRotation, E.setVelocity, E.me, E.call, E.exists, E.setCoords, E.coords
local minus, ray, SOLID = E.minus, E.ray, E.SOLID

local function bodyAxes(still)
	local r, up = { math.cos(L.yaw), math.sin(L.yaw), 0 }, { 0, 0, 1 }
	local more = L.jolt.shown
	local lean, bank = L.a[1] + (more and more[1] or 0), L.a[2] + (more and more[2] or 0)
	local u = along(scale(up, math.cos(lean)), L.f, math.sin(lean))
	local f = cross(u, r)
	local q = qvec(scale(along(scale(L.f, math.cos(L.a[3])), up, math.sin(L.a[3])), bank))
	r, f, u = qrot(q, r), qrot(q, f), qrot(q, u)
	if L.whirl and not still then
		q = qvec(scale(L.whirl.axis == 1 and r or L.whirl.axis == 2 and f or u, L.whirl.a))
		r, f, u = qrot(q, r), qrot(q, f), qrot(q, u)
	end
	return r, f, u
end
L.turnOver = function(dt)
	local b, o = Anim.body, L.whirl
	local w = b and b.c.whirl
	if w then
		if not o or o.axis ~= w[1] then o = { axis = w[1], a = 0 }; L.whirl = o end
		local k = clamp(bodyAge() * 30, 0, #w - 2.001)
		local i = math.floor(k)
		o.a = math.rad(w[i + 2] + (w[i + 3] - w[i + 2]) * (k - i))
	elseif o then
		local goal = math.abs(o.a) > 1.9 and (o.a > 0 and 2 or -2) * PI or 0
		o.a = o.a + clamp((goal - o.a) * ease(11, dt), -13 * dt, 13 * dt)
		if math.abs(goal - o.a) < 0.02 then L.whirl = nil end
	end
end
local function face(yaw)
	L.yaw = wrap(yaw)
	L.f = { -math.sin(L.yaw), math.cos(L.yaw), 0 }
end
L.behind = function(u)
	local k = L.CHEST * smooth(L.tail or 0)
	return { -u[1] * k, -u[2] * k, (1 - u[3]) * k }
end
local function place()
	if L.carried then
		L.seize.feel()
		L.haul.feel()
		local dt = clamp(now() - (L.tallT or 0), 0, 0.1)
		L.jolt.tick(dt)
		local _, _, u = bodyAxes(true)
		L.tallT = now()
		L.tallW = clamp((L.tallW or 0) + (Anim.body and dt / 0.15 or -dt / 0.28), 0, 1)
		local h = L.hero
		local tail = (L.down or L.wall or L.slam or L.perch or L.run or h and h.tuck) and 0 or h and 1 or clamp((len(L.v) - 3) / 9, 0, 1) * 0.6
		L.tail = (L.tail or 0) + clamp(tail - (L.tail or 0), -dt / 0.3, dt / 0.45)
		local p = along(L.p, u, (L.tall or 0) * smooth(L.tallW) - L.BELOW)
		L.shift = plus(L.behind(u), L.jolt.p)
		p = plus(p, L.shift)
		if Anim.plain then
			Anim.low = (Anim.low or 0) + (Anim.hip() - (Anim.low or 0)) * ease(16, dt)
			p[3] = p[3] + Anim.low
		end
		local on = L.down and not L.down.out and not L.down.run and now() - L.down.t0 > 0.25 or L.perch and now() - L.perch.t0 > 0.9
		L.fix = on and clamp((L.fix or 0) + (math.abs(L.off or 0) < 0.1 and L.off or 0) * ease(5, dt), -0.02, 0.09) or (L.fix or 0) * (1 - ease(8, dt))
		p[3] = p[3] - L.fix
		L.runW = clamp((L.runW or 0) + (L.run and L.run.mode == "ground" and not L.run.stop and dt / 0.15 or -dt / 0.2), 0, 1)
		L.runSet = (L.runSet or 0) + ((L.runLow or 0) - (L.runSet or 0)) * ease(10, dt)
		p[3] = p[3] - L.runSet * smooth(L.runW)
		Move.fast = len(L.v) > CFG.cloth_speed * (Move.fast and 0.7 or 1)
		Move.to(carrier.e, p, Move.fast)
		local r_, f_, u_ = bodyAxes()
		local x, y, z = angles(r_, f_, u_)
		setRotation(carrier.e, x, y, z)
		L.seize.glue(p, r_, f_, u_)
		L.clinch.glue(p, r_, f_, u_)
		L.haul.glue(p, r_, f_, u_)
		L.board.glue(p, r_, f_, u_)
	else
		setVelocity(me(), L.v)
		call("ENTITY::SET_ENTITY_HEADING", "h,f32->", me(), L.yaw)
	end
end
local function hang()
	L.hung = now()
	call("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", me(), carrier.e, -1, 0, 0, 0, 0, 0, 0, false, false, false, false, 2)
end
local function unhang()
	local whirl = L.whirl
	L.whirl = nil
	L.jolt.off()
	if L.carried then
		call("ENTITY::DETACH_ENTITY", "h,b,b->", me(), true, true)
		if exists(carrier.e) then
			call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", carrier.e, false, false, false)
			setCoords(carrier.e, { L.p[1], L.p[2], L.p[3] - 40 })
			Move.last = nil
		end
		local want, c = { L.p[1], L.p[2], L.p[3] - L.BELOW }, coords(me())
		local off = c and len(minus(c, want)) or 99
		if off > 0.3 then call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", me(), want[1], want[2], want[3], false, false, off > 12, -1.0) end
		if whirl or math.abs(L.a[1]) + math.abs(L.a[2]) + math.abs(L.a[3]) > 0.03 then setRotation(me(), 0, 0, L.yaw) end
		call("PED::SET_PED_DESIRED_HEADING", "h,f32->", me(), L.yaw)
		call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", me(), true, true, false)
	end
	L.carried = false
end
L.past = function()
	if L.through and now() > L.throughT then L.through = nil end
	return L.through
end
local function groundUnder(p, far)
	local best, but = 99, L.past()
	for i = 1, 5 do
		local a = { p[1] + (i == 2 and 0.25 or i == 3 and -0.25 or 0), p[2] + (i == 4 and 0.25 or i == 5 and -0.25 or 0), p[3] }
		local q = ray(a, { a[1], a[2], a[3] - far }, SOLID, but)
		if q then best = math.min(best, p[3] - 1 - q[3]) end
		if i == 1 and best > 3 then break end
	end
	return best
end
local wet = buffer.create(16)
local function waterUnder(p)
	buffer.fill(wet, 0, 0)
	if call("WATER::GET_WATER_HEIGHT_NO_WAVES", "v3,buf->b", p[1], p[2], p[3], wet) ~= true then return nil end
	return p[3] - 1 - buffer.readf32(wet, 0)
end

E.bodyAxes, E.face, E.place, E.hang, E.unhang, E.groundUnder, E.waterUnder = bodyAxes, face, place, hang, unhang, groundUnder, waterUnder
end
end)()(E)
local bodyAxes, groundUnder, waterUnder = E.bodyAxes, E.groundUnder, E.waterUnder
E.sound = sound
require("@/touch")(E)
local Tk, Hit = E.Tk, E.Hit
DATA.more.solid(E)

;(function()
return function(E)
local unit, cross, PI, dust, along, Near, clamp, now, ray, SOLID, J = E.unit, E.cross, E.PI, E.dust, E.along, E.Near, E.clamp, E.now, E.ray, E.SOLID, E.J
local call = E.call

local function ring(c, dir, radius, size, count, alpha)
	local side = unit(cross(dir, math.abs(dir[3]) > 0.95 and { 1, 0, 0 } or { 0, 0, 1 }))
	local up = cross(side, dir)
	for i = 1, count do
		local a = i * 2 * PI / count
		dust(along(along(c, side, math.cos(a) * radius), up, math.sin(a) * radius), size, 1, alpha or 0.45)
	end
end
local Fx = { later = {}, waves = {}, winds = {}, near = Near }
Fx.room = function(n) return clamp(40 - Near.clouds, 0, n) end
Fx.took = function() Near.clouds, Near.born = Near.clouds + 1, Near.born + 1 end
Fx.after = function(wait, f) Fx.later[#Fx.later + 1] = { t = now() + wait, f = f } end
Fx.air = function(c, r, time, k, count, z)
	for i = 0, (count or 2) - 1 do
		Fx.waves[#Fx.waves + 1] = { c = c, r = r * (1 - 0.2 * i), time = time * (1 + 0.12 * i), k = k * (1 - 0.28 * i), t0 = now() + 0.11 * i, at = 0, turn = math.random(), z = {}, flat = z }
	end
end
Fx.airTick = function(t)
	for i = #Fx.waves, 1, -1 do
		local w = Fx.waves[i]
		local u = clamp((t - w.t0) / w.time, 0, 1)
		local far = 0.45 + w.r * (1 - (1 - u) ^ 2.4)
		if t >= w.t0 and far >= w.at then
			w.at = far + 0.42 + 0.11 * far
			local n = math.floor(clamp(2 * PI * far / (0.85 + 0.2 * far), 9, 22))
			local size, alpha = (0.16 + 0.1 * far) * (0.6 + 0.6 * w.k), (0.5 * (1 - u) ^ 1.2 + 0.03) * (0.4 + 0.6 * w.k)
			w.turn = w.turn + 0.5
			for k = 1, n do
				local a = (k + w.turn) * 2 * PI / n
				local x, y, slot = w.c[1] + math.cos(a) * far, w.c[2] + math.sin(a) * far, math.floor((a % (2 * PI)) / (PI / 6))
				local z = w.flat
				if not Near.lets({ x, y, w.c[3] }, size) or not Near.spare() then z = nil
				elseif not z then
					z = Fx.floor(x, y, w.z[slot] or w.c[3])
					if z then w.z[slot] = z end
				end
				if z then dust({ x, y, z + 0.05 + 0.02 * far }, size, w.flat and 1 or 0.6, alpha) end
			end
		end
		if u >= 1 then table.remove(Fx.waves, i) end
	end
end
Fx.floor = function(x, y, z)
	local q = ray({ x, y, z + 1.3 }, { x, y, z - 1.6 }, SOLID)
	return q and q[3] or nil
end
Fx.ready = function()
	local pack = J("core")
	if call("STREAMING::HAS_NAMED_PTFX_ASSET_LOADED", "u32->b", pack) ~= true then call("STREAMING::REQUEST_NAMED_PTFX_ASSET", "u32->", pack); return false end
	call("GRAPHICS::USE_PARTICLE_FX_ASSET", "u32->", pack)
	return true
end
Fx.source = function(kind, p, size, seconds, turn)
	if not Fx.ready() then return nil end
	local h = call("GRAPHICS::_START_PTFX_LOOPED_AT_COORD", "u32,v3,v3,f32,b,b,b,b,i32->i32", J(kind), p[1], p[2], p[3], 0, 0, turn or 0, size, false, false, false, false, 0)
	if not h or h <= 0 then return nil end
	local o = { h = h, stop = now() + seconds }
	Fx.winds[#Fx.winds + 1] = o
	return o
end
Fx.puff = function(kind, p, size, alpha)
	if not Near.lets(p, size) or not Fx.ready() then return end
	Fx.took()
	call("GRAPHICS::SET_PARTICLE_FX_NON_LOOPED_COLOUR", "f32,f32,f32->", 0.42, 0.42, 0.42)
	call("GRAPHICS::SET_PARTICLE_FX_NON_LOOPED_ALPHA", "f32->", alpha)
	call("GRAPHICS::_TRIGGER_PARTICLE_FX_NON_LOOPED_AT_COORD", "u32,v3,v3,f32,b,b,b,b,i32->i32", J(kind), p[1], p[2], p[3], 0, 0, 0, size, false, false, false, false, 0)
end
Fx.blow = function(p, size, seconds)
	if not Fx.marks.ground(p, { 0, 0, 1 }, SOLID).litter then return nil end
	return Fx.source("veh_air_downwash_dirt", { p[1], p[2], p[3] + 0.3 }, size, seconds)
end
Fx.move = function(o, p, turn) call("GRAPHICS::SET_PARTICLE_FX_LOOPED_OFFSETS", "i32,v3,v3->", o.h, p[1], p[2], p[3], 0, 0, turn or 0) end
Fx.calm = function(o) call("GRAPHICS::STOP_PARTICLE_FX_LOOPED", "i32,b->", o.h, false) end

E.ring, E.Fx = ring, Fx
end
end)()(E)
local ring, Fx = E.ring, E.Fx
E.loopStop = loopStop
;(function()
return function(E)
local now, L, len, dot, unit, CFG, act, note, ray, along, SOLID = E.now, E.L, E.len, E.dot, E.unit, E.CFG, E.act, E.note, E.ray, E.along, E.SOLID
local Hit, plus, cross, Anim, rumble, sound, clamp, dust, flat, wrap = E.Hit, E.plus, E.cross, E.Anim, E.rumble, E.sound, E.clamp, E.dust, E.flat, E.wrap
local yawOf, log, loopStop, ring, Cam, scale = E.yawOf, E.log, E.loopStop, E.ring, E.Cam, E.scale

local BURST = 0.42
local function heroOn(cam, why)
	local t, h = now(), L.hero
	if h then
		L.gears.step(h, why or "press")
		return
	end
	if len(L.v) > 30 and L.v[3] > -0.2 * len(L.v) and dot(L.ip or { 0, 0, 0 }, L.v) > -0.3 * len(L.v) and not L.slam then
		L.state.go("fast", { t0 = t, burst = t, fresh = true, surge = true, dir = unit(L.v), speed = math.min(len(L.v), CFG.hero_gears[1]), gear = 1, turn = 0, moodT = t + 7 + 5 * math.random() })
		L.bursts = (L.bursts or 0) + 1
		act("kick5", 0.14)
		note("hero flight, out of a leap")
		return
	end
	L.state.go("fast", { t0 = t, burst = t + BURST, fresh = true, dir = L.level(cam.f), speed = math.min(len(L.v), CFG.hero_speed), gear = 1, turn = 0, moodT = t + 7 + 5 * math.random() })
	local to = L.hero.dir
	local q, n, _, e = ray(L.p, along(L.p, to, 8), SOLID)
	if q and math.abs(n[3]) < 0.3 and dot(to, n) < -0.6 and not (e and Hit.sort(Hit.whole(e))) then
		local high, beside = plus(L.p, { 0, 0, 7 }), along(L.p, unit(cross({ 0, 0, 1 }, n), L.f), 0.8)
		if not ray(L.p, high, SOLID) and ray(high, along(high, to, 13), SOLID) and ray(beside, along(beside, to, 13), SOLID) then
			L.hero.goal = unit(along({ 0, 0, 1 }, n, 0.2))
			L.hero.facade = { n = n, t0 = t + BURST, seen = t + BURST }
		end
	end
	L.bursts = (L.bursts or 0) + 1
	local lies = L.catch and (L.a[1] > 0.6 or L.catch.a > 0.6 and t - L.catch.t0 < (L.catch.mix or 0)) and Anim.of("catch3").ready
	if lies then L.hero.burst = t + 0.13 end
	act(lies and "catch3" or "burst2", 0.16)
	rumble(BURST, 0.25)
	sound("takeoff", 0.7, L.p)
	note("hero flight")
end
L.spring = function(cam, way)
	local t = now()
	L.state.go("fast", { t0 = t, burst = t + 0.3, fresh = true, ran = true, dir = unit({ way[1], way[2], clamp(cam.f[3] + 0.35, 0.34, 0.9) }), speed = math.max(len(L.v), 16), gear = 1, turn = 0, moodT = t + 7 + 5 * math.random() })
	L.bursts = (L.bursts or 0) + 1
	act("leaprun", 0.12)
	L.hums()
	sound("takeoff", 0.6, L.p)
	rumble(0.25, 0.35)
	dust({ L.p[1], L.p[2], L.p[3] - 0.95 }, 1.1, nil, 0.6)
	note("out of a run into the flight")
end
L.stopClip = function(s, bend)
	local b = Anim.body
	local id, age = b and b.c.id or "", b and now() - b.t or 9
	local two = (Anim.two() or id == "fly5" or id == "rush5") and not (id == "kick6" and age < 0.4 or id == "out6" and age < 0.75)
	local ip, way = L.ip or { 0, 0, 0 }, unit(flat(L.v), L.f)
	if s > 25 and len(ip) > 0.5 and dot(unit(ip), way) < -0.45 then
		local side = wrap(yawOf(unit(ip)) - L.yaw) > 0 and 1 or -1
		L.about, L.aboutS, L.spinT = now(), side, 0.5 * side
		return two and "brakeh" or side > 0 and "aboutl" or "aboutr"
	end
	if two then return "brakeh" end
	if s > 40 and math.abs(bend) > 0.8 then return bend > 0 and "brakel" or "braker" end
	return s < 45 and "brakes" or Anim.pick("brake1", "brake2", "brake3")
end
local function heroOff(how)
	if not L.hero then return end
	local o = L.hero.off
	if o and o.n > 60 then
		L.told = (L.told or 0) + 1
		if L.told <= 30 then log(string.format("check: hero flight of %.0f s, the body lay %.0f deg off the way (at most %.0f), and leaned over to the other side %d times", now() - o.t0, o.sum / o.n, o.top, o.rock)) end
	end
	local bend, reared = L.hero.turn or 0, L.hero.rear ~= nil
	L.state.go("hover")
	L.brakeT, L.about = now(), nil
	loopStop(L.roar)
	L.roar = nil
	if how == "brake" and len(L.v) > 9 then
		local s = len(L.v)
		if not reared then
			act(L.stopClip(s, bend), 0.2)
			sound("brake", clamp(0.6 + s / 200, 0.6, 1.2), L.p)
			rumble(0.25, 0.35)
			ring(along(L.p, unit(L.v), 1.1), unit(L.v), 0.9, 0.7, 7)
		end
		if s > 90 then ring(along(L.p, unit(L.v), 2.2), unit(L.v), 2.2, 1.1, 12); Cam.kick = 6 end
		L.move.turn("fast", scale(L.v, math.min(1, 95 * math.sqrt(math.max(s / 277, 1)) / s)))
	end
end

E.heroOn, E.heroOff = heroOn, heroOff
end
end)()(E)
local heroOff = E.heroOff
require("@/wreck")(E)
require("@/wall")(E)
DATA.more.halt(E)
;(function()
return function(E)
local L, coords, me, call, Anim, log, Cam, clamp, sound, rumble = E.L, E.coords, E.me, E.call, E.Anim, E.log, E.Cam, E.clamp, E.sound, E.rumble
local place, note, unit, minus, now, dot, groundUnder, len, flat, CFG = E.place, E.note, E.unit, E.minus, E.now, E.dot, E.groundUnder, E.len, E.flat, E.CFG
local BTN, act, waterUnder, carrier, bodyStop, unhang, setVelocity = E.BTN, E.act, E.waterUnder, E.carrier, E.bodyStop, E.unhang, E.setVelocity
local Guard, loopStop, invincible = E.Guard, E.loopStop, E.invincible

local function levitate()
	if L.on then return end
	local p, fall = coords(me()), nil
	if not p then return end
	local hip, neck = L.bone("SKEL_Pelvis"), L.bone("SKEL_Neck0")
	local leaps = call("ENTITY::IS_ENTITY_IN_AIR", "h->b", me()) == true or call("PED::IS_PED_JUMPING", "h->b", me()) == true
	local torn = L.bound()
	local lean = call("ENTITY::GET_ENTITY_ROTATION", "h,i32->v3", me(), 2)
	local b = Anim.body
	local shown = b and call("ENTITY::IS_ENTITY_PLAYING_ANIM", "h,u32,u32,i32->b", me(), b.c.dict, b.c.clip, 3) == true
	local goes, own, lay, still = L.faith.takes()
	if not shown then goes, own, lay, still = nil, nil, nil, nil end
	local fine, lies_ = true, nil
	if not goes then fine, lies_ = pcall(L.limbs.sees) end
	if not fine then log("fault: out of a limp body, " .. tostring(lies_)); lies_ = nil end
	L.begin(p)
	if lies_ then
		L.from = { L.p[1], L.p[2], L.p[3] }
		if L.limbs.takes(lies_) then
			L.arms.empty("caught out of a fall")
			Cam.dipv = (Cam.dipv or 0) - clamp(-L.v[3] / 16, 0.4, 2.2)
			sound("whoosh", 0.6, L.p)
			rumble(0.25, clamp(-L.v[3] / 60, 0.15, 0.7))
		end
		place()
		L.awake()
		sound("touch", 0.5, L.p)
		L.hums()
		note("flight starts out of a limp body")
		return
	end
	if L.v[3] < (goes and 0 or -4.5) then
		local u = hip and neck and unit(minus(neck, hip), { 0, 0, 1 }) or { 0, 0, 1 }
		fall = { t0 = now(), v = math.max(L.v[3], -75), a = clamp(math.atan2(dot(u, L.f), u[3]) - (own or 0), lay and -1.75 or -0.3, lay and 3 or 1.65) }
	end
	local below = groundUnder(L.p, 6)
	local floor = below < 0.35
	if fall and not floor then L.arms.empty("caught out of a fall") end
	local moves = leaps or not floor or L.v[3] > 0.4 or len(flat(L.v)) > 1
	local id = moves and Anim.pick("pop1", "pop2") or Anim.pick("takeoff", "takeoff2")
	local skip = moves and CFG.up_skip or 0.12
	L.move.rise("takeoff", math.max(L.v[3], moves and -math.min(4.5, 5 * below) or 0))
	L.kick, L.kicked, L.t0, L.ground, L.press = moves and now() or now() + 0.5 - skip, nil, now(), below, not moves
	L.from = { L.p[1], L.p[2], L.p[3] }
	if Anim.cast or BTN.gun or not Anim.of(id).ready then L.kick = moves and now() or now() + 0.1
	elseif not ((goes or L.limped) and fall and not floor) then act(id, L.limped and 0 or moves and not torn and CFG.up_mix or 0.16, skip / Anim.of(id).s) end
	if fall and not floor then
		local lies = fall.a > 0.85
		local move = goes or lies and "catch2" or "catch1"
		fall.s = clamp(lies and 1 or 0.75, 0.12, math.max(2 * (math.min(groundUnder(L.p, 90), waterUnder(L.p) or 99) - 1.5) / -fall.v, 0.12))
		L.move.rise("takeoff", fall.v); L.catch, L.kick, L.kicked = fall, now() - 1, true
		fall.mix = L.limped and 0 or goes and not still and 0.2 or 0.12
		fall.from = clamp(-(lean or 0), -1.6, 1.6)
		L.a[1], L.at = L.limped and fall.a or fall.from, { 0, 0, 0 }
		if Anim.of(move).ready then act(move, fall.mix) end
		if goes then L.mood, L.moodT = "hang1", now() + 5 end
		Cam.dipv = (Cam.dipv or 0) - clamp(-fall.v / 16, 0.4, 2.2)
		sound("whoosh", 0.6, L.p)
		rumble(0.25, clamp(-fall.v / 60, 0.15, 0.7))
		note(string.format("out of a fall at %.0f m/s, lying %.0f deg", -fall.v, math.deg(fall.a)))
		place()
	end
	if L.limped then L.awake() end
	sound("touch", 0.5, L.p)
	L.hums()
	note("flight starts, " .. (L.carried and "carried" or "by velocity, carrier " .. carrier.phase) .. ", " .. Anim.ready .. " clips")
end
local function land(why)
	if not L.on then return end
	Anim.cast = nil
	bodyStop(0.35)
	L.state.go("off")
	L.ended = now()
	unhang()
	setVelocity(me(), { L.v[1], L.v[2], math.min(L.v[3], 0) })
	L.safe = math.max(now() + 0.6, Guard.t)
	for _, n in ipairs({ "hum", "wind", "roar" }) do loopStop(L[n]); L[n] = nil end
	if why then log("flight ends: " .. why) end
end
local function safety()
	if not L.on and not L.safe then return end
	Guard.flies = L.on
	Guard.hold()
	if L.on then return end
	local t = now()
	if call("ENTITY::IS_ENTITY_IN_AIR", "h->b", me()) == true and t - L.ended < 12 then L.safe = math.max(L.safe, t + 0.6) end
	if t > L.safe then L.safe = nil; invincible(false) end
end

E.levitate, E.land, E.safety = levitate, land, safety
end
end)()(E)
local levitate, land, safety = E.levitate, E.land, E.safety
E.loopStart = loopStart
require("@/pose")(E)
local boneTag = E.boneTag
;(function()
return function(E)
local CFG, L, now, scale, minus, len, mix, ease, clamp, unit, cross = E.CFG, E.L, E.now, E.scale, E.minus, E.len, E.mix, E.ease, E.clamp, E.unit, E.cross
local dot, smooth, spring, drift = E.dot, E.smooth, E.spring, E.drift

local C = CFG.jolt
local X = { a = { 0, 0, 0 }, av = { 0, 0, 0 }, p = { 0, 0, 0 }, q = { 0, 0, 0 }, qv = { 0, 0, 0 }, k = 0, felt = { 0, 0, 0 }, mean = { 0, 0, 0 } }

local function free()
	if not L.on or L.down or L.wall or L.slam or L.perch or L.run or L.flare or L.sink or L.catch or L.pin.o or L.haul.o or L.board.o or L.clinch.o or L.fight or L.pass.o or L.views.first or L.seize.o and L.seize.o.at == "take" or L.hero and (L.hero.wall or L.hero.tuck or L.hero.edge) then return 0 end
	if L.arms.on or L.eyes.o then return 0.25 end
	return (L.seize.o or L.has) and 0.6 or L.hero and 1 or 0.6
end
X.tick = function(dt)
	local v, t = L.v, now()
	local was = X.was and t - X.t < 0.2 and X.was or v
	X.t = t
	X.was = { v[1], v[2], v[3] }
	if dt <= 0 then return end
	local gain = scale(minus(v, was), 1 / dt)
	if len(gain) > 4000 then gain = { 0, 0, 0 } end
	X.felt = mix(X.felt, gain, ease(13, dt))
	X.mean = mix(X.mean, X.felt, ease(len(X.felt) < len(X.mean) and 9 or 1.8, dt))
	local want = free()
	X.k = X.k + clamp(want - X.k, -dt / 0.2, dt / 0.4)
	local s = len(v)
	local dir = s > 2 and unit(v) or L.f
	local left = unit(cross({ 0, 0, 1 }, dir), { -L.f[2], L.f[1], 0 })
	local up = cross(dir, left)
	local d = minus(X.felt, X.mean)
	local size = 16 + 0.42 * s
	local a, b, c = clamp(dot(d, dir) / size, -1, 1), clamp(dot(d, up) / size, -1, 1), clamp(dot(d, left) / size, -1, 1)
	local air = C.air * smooth((s - 45) / 220) * (L.hero and 1 or 0)
	spring(X.a, X.av, { -(0.13 * math.abs(a) + 0.17 * b) * C.lean, -0.24 * c * C.side, 0 }, 62, 0.8, dt)
	spring(X.q, X.qv, { 0.7 * a * C.shift, -0.45 * c * C.side, -0.3 * b * C.shift }, 38, 0.85, dt)
	local n1, n2, n3 = drift(t * 5.2, 3) * air, drift(t * 4.4, 17) * air, drift(t * 6.1, 29) * air
	local near = smooth((math.min(L.ground or 99, L.water or 99) - 1.2) / 2)
	local k = X.k
	local e = { X.q[1], X.q[2] + 0.02 * n1, X.q[3] + 0.06 * n2 }
	for i = 1, 3 do X.p[i] = (dir[i] * e[1] + left[i] * e[2] * near + up[i] * e[3] * near) * k end
	if X.p[3] < 0 then X.p[3] = X.p[3] * near end
	X.shown = { (X.a[1] + 0.016 * n3) * k, (X.a[2] + 0.008 * n1) * k }
end
X.off = function()
	X.k, X.was, X.shown = 0, nil, nil
	for i = 1, 3 do X.a[i], X.av[i], X.q[i], X.qv[i], X.p[i], X.felt[i], X.mean[i] = 0, 0, 0, 0, 0, 0, 0 end
end
L.jolt = X
return X
end
end)()(E)
;(function()
return function(E)
local CFG, Anim, act, sound, L, rumble, log, Wall, along, bodyAge = E.CFG, E.Anim, E.act, E.sound, E.L, E.rumble, E.log, E.Wall, E.along, E.bodyAge
local clamp, bodyBusy, dot = E.clamp, E.bodyBusy, E.dot

local C = CFG.turns
local X = { said = 0, count = {}, past = {}, rollT = -9, flipT = -9, anyT = -9 }
local SIDE = { snap = { l = "snapl", r = "snapr" }, spiral = { l = "spirall", r = "spiralr" }, settle = { l = "settlel", r = "settler" } }
local LAST = { snapl = 0.16, snapr = 0.16, spirall = 0.12, spiralr = 0.12, flipover = 0.14, settlel = 0.25, settler = 0.25, foldover = 0.16, pullout = 0.16 }

local function play(t, h, id, blend, why, loud)
	if not Anim.of(id).ready then return false end
	act(id, blend, 0, true)
	X.anyT, h.clipT, h.nextT = t, t, t + 5
	X.count[id] = (X.count[id] or 0) + 1
	if loud then sound("whoosh", loud, L.p); rumble(0.1, 0.2 * loud) end
	X.said = X.said + 1
	if X.said <= 60 then log(string.format("check: turns, %s (no. %d) at %.0f m/s, %s", id, X.count[id], h.speed, why)) end
	return true
end
local function remembers(t, turn, z)
	local P = X.past
	if #P > 0 and t - P[#P].t > 0.15 then P = {}; X.past = P; X.hardT, X.hardS = nil, nil end
	P[#P + 1] = { t = t, turn = turn, z = z }
	while t - P[1].t > 0.7 do table.remove(P, 1) end
	return P
end
local function was(t, ago)
	for i = #X.past, 1, -1 do if t - X.past[i].t >= ago then return X.past[i] end end
	return nil
end
X.high = function() local b = Anim.body; return b ~= nil and (b.c.id == "fly6" or b.c.id == "skewl" or b.c.id == "skewr") end
local function free(h, t)
	return t > h.burst + 0.7 and h.speed > C.least and not (h.due or h.open or h.edge or h.facade or h.rear or h.strike or h.back or h.scrape and t - h.scrape < 0.6)
		and not L.eyes.o and (L.gears.homely() or X.high()) and Wall.free(false)
end
local function clear(h) return E.ray(L.p, along(L.p, h.dir, 0.9 * h.speed), E.SOLID) == nil end
X.spins = function()
	local b, w = Anim.body, L.whirl
	local id = b and b.c.id
	return (id == "spirall" or id == "spiralr" or id == "flipover") and w ~= nil and math.abs(w.a) > 0.3 and math.abs(w.a) < 5.9 and bodyAge() < b.c.s
end
X.pose = function(t, h)
	local z = math.asin(clamp(h.dir[3], -1, 1))
	local turn = h.turn * math.cos(z)
	remembers(t, turn, z)
	local side = turn > 0 and "l" or "r"
	local size = math.abs(turn)
	if size > C.hard then
		if X.hardS ~= side then
			if X.hardS then X.fromS, X.fromT = X.hardS, X.hardT end
			X.hardS, X.sinceT = side, t
		end
		X.hardT, X.lowT = t, nil
	end
	local b = Anim.body
	local id = b and b.c.id or ""
	if LAST[id] and bodyBusy(id, LAST[id]) then
		if not (string.sub(id, 1, 6) == "settle" and size > C.hard) then return true end
	end
	if C.least <= 0 or not free(h, t) then return false end
	local near = math.min(L.ground, L.water or 99)
	local high = near - 0.8 * math.max(-L.v[3], 0)
	local wish = h.look and dot(h.look, h.dir) or 1
	if C.tricks and wish < C.round and h.speed > C.flip and high > 8 and clear(h) and t - X.flipT > 2.5 then
		X.flipT, X.rollT = t, t
		return play(t, h, "flipover", 0.12, string.format("the view %.0f deg off the course", math.deg(math.acos(clamp(wish, -1, 1)))), 0.8)
	end
	local old = was(t, 0.45)
	if old and high > 8 and t - X.anyT > 1.2 then
		if z - old.z < -C.over and z < 0.1 and old.z > 0.25 then return play(t, h, "foldover", 0.16, "from up to down", 0.6) end
		if z - old.z > C.over and z > -0.1 and old.z < -0.25 then return play(t, h, "pullout", 0.16, "from down to up", 0.7) end
	end
	if not C.tricks or near < 3 or h.vert then X.hardS, X.fromS = nil, nil; return false end
	if size > C.hard and X.hardS == side then
		if X.fromS and X.fromS ~= side and t - X.sinceT < 0.12 and X.sinceT - (X.fromT or -9) < 0.7 then
			X.fromS = nil
			if t - X.rollT > C.rolls and high > 5 and clear(h) then X.rollT = t; return play(t, h, SIDE.spiral[side], 0.12, string.format("from bend to bend, %.1f rad/s", size), 0.7) end
		end
		local w = was(t, 0.28)
		if w and math.abs(w.turn) < 0.35 and size > C.snap and t - X.anyT > C.rest then return play(t, h, SIDE.snap[side], 0.12, string.format("%.1f rad/s out of nothing", size), 0.5) end
	elseif X.hardS and size >= 0.45 then X.lowT = nil
	elseif X.hardS then
		X.lowT = X.lowT or t
		if t - X.lowT < 0.18 then return false end
		local held, s = X.hardT - X.sinceT, X.hardS
		local fresh = t - X.hardT < 0.8
		X.hardS, X.fromS, X.fromT, X.lowT = nil, s, X.hardT, nil
		if held > C.held and fresh and t - X.anyT > 0.8 then return play(t, h, SIDE.settle[s], 0.22, string.format("after %.1f s in the bend", held)) end
	end
	return false
end
X.off = function() X.past, X.hardS, X.hardT, X.fromS, X.fromT = {}, nil, nil, nil, nil end
L.turns = X
end
end)()(E)
require("@/drive")(E)
require("@/dodge")(E)
;(function()
return function(E)
local along, ray, dot, minus, call, now, exists, clamp, len, log, L = E.along, E.ray, E.dot, E.minus, E.call, E.now, E.exists, E.clamp, E.len, E.log, E.L

local X = { said = 0 }
X.over = function(e, p, dir, back, far)
	local a = along(p, dir, -(back or 0.5))
	local q, _, _, x = ray(a, along(p, dir, far or 0.6), 2 + 4 + 16)
	return q and x == e and dot(minus(q, p), dir) or nil
end
X.bone = function(e, n) local x, y, z = call("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", e, E.boneTag(n), 0, 0, 0); return x and { x, y, z } or nil end
X.palms = function(o, thick, under)
	local s, t = o.skin, now()
	if not s then s = { n = 0, sum = 0, most = 0, none = 0, t = 0 }; o.skin = s end
	if t < s.t or not exists(o.e) then return end
	s.t = t + 0.1
	local least, all, many = nil, 0, 0
	for _, n in ipairs(o.way_.right and { "SKEL_R_Hand" } or { "SKEL_R_Hand", "SKEL_L_Hand" }) do
		local p = X.bone(E.me(), n)
		local d = p and under(p)
		if d then d = d - thick; all, many = all + math.abs(d), many + 1; if not least or d < least then least = d end end
	end
	if not least then s.none = s.none + 1; return end
	s.n, s.sum, s.most = s.n + 1, s.sum + all / many, math.max(s.most, all / many)
	if s.n == 1 then s.first = least end
	s.last = least
	if math.abs(least) > 0.01 then o.trim = clamp((o.trim or 0) + 0.35 * least, -0.3, 0.3) end
end
X.tells = function(o)
	local s = o.skin
	if o.blind then return ", the palms are not measured: no ray sees its floor, it was told by the wheels" end
	if not s or s.n + s.none == 0 then return "" end
	if s.n == 0 then return string.format(", BAD: its underside is not known over the palms, %d times", s.none) end
	return string.format(", from the drawn palms to its real surface %.1f cm on the average, %.1f at most (at first %.1f, in the end %.1f, put right by %.1f)%s", 100 * s.sum / s.n, 100 * s.most, 100 * s.first, 100 * s.last, 100 * (o.trim or 0), s.sum / s.n > 0.04 and ": BAD" or "")
end
X.blow = function(what, who, limb, to, most)
	local a, c = X.bone(E.me(), limb), exists(who) and X.bone(who, to)
	if not a or not c then return nil end
	local d = len(minus(a, c))
	X.said = X.said + 1
	if X.said <= 60 then log(string.format("check: touch, %s: %s is %.2f m from %s%s", what, limb, d, to, d > most and ": BAD" or "")) end
	return d
end
L.skin = X
end
end)()(E)
DATA.more.poise(E)
DATA.more.feet(E)
;(function()
return function(E)
local call, me, boneTag, len, minus, unit, along, dot, cross, Anim = E.call, E.me, E.boneTag, E.len, E.minus, E.unit, E.along, E.dot, E.cross, E.Anim
local scale, clamp, L, now, act, CFG, log = E.scale, E.clamp, E.L, E.now, E.act, E.CFG, E.log

local P = require("@/poses")
local LIMBS = { "SKEL_Head", "SKEL_R_Forearm", "SKEL_L_Forearm", "SKEL_R_Hand", "SKEL_L_Hand", "SKEL_R_Calf", "SKEL_L_Calf", "SKEL_R_Foot", "SKEL_L_Foot" }
local X = { said = 0 }

local function bone(n) local x, y, z = call("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", me(), boneTag(n), 0, 0, 0); return x and { x, y, z } or nil end
local function lies()
	local c, n, r, l = bone("SKEL_Pelvis"), bone("SKEL_Neck0"), bone("SKEL_R_UpperArm"), bone("SKEL_L_UpperArm")
	if not (c and n and r and l) or len(minus(n, c)) < 0.1 or len(minus(r, l)) < 0.05 then return nil end
	local u = unit(minus(n, c))
	r = minus(r, l)
	r = unit(along(r, u, -dot(r, u)))
	local o = { c = c, r = r, f = cross(u, r), u = u, at = {}, v = {} }
	for i, b in ipairs(LIMBS) do
		local p = bone(b)
		if not p then return nil end
		o.at[i] = p
		local d = minus(p, c)
		o.v[3 * i - 2], o.v[3 * i - 1], o.v[3 * i] = 1000 * dot(d, o.r), 1000 * dot(d, o.f), 1000 * dot(d, o.u)
	end
	return o
end
X.sees = function()
	if call("WEAPON::IS_PED_ARMED", "h,i32->b", me(), 7) == true or call("PED::IS_PED_RAGDOLL", "h->b", me()) ~= true and call("TASK::IS_PED_GETTING_UP", "h->b", me()) ~= true and call("PED::IS_PED_IN_PARACHUTE_FREE_FALL", "h->b", me()) ~= true and (call("PED::GET_PED_PARACHUTE_STATE", "h->i32", me()) or -1) <= 0 then return nil end
	local o = lies()
	if not o then return nil end
	local best, least = nil, math.huge
	for _, x in ipairs(Anim.woman and P.f or P.m) do
		local c = Anim.of(x[1])
		if c and c.ready then
			local s = 0
			for i = 1, 27 do local d = x[14 + i] - o.v[i]; s = s + d * d; if s >= least then break end end
			if s < least then best, least = x, s end
		end
	end
	if not best then return nil end
	local function to(i)
		return along(along(scale(o.r, best[2 + i] / 1000), o.f, best[5 + i] / 1000), o.u, best[8 + i] / 1000)
	end
	local r, f, u = unit(to(1)), unit(to(2)), unit(to(3))
	local bank = -math.asin(clamp(r[3], -1, 1))
	o.yaw = math.abs(r[3]) > 0.998 and L.yaw or math.atan2(r[2], r[1])
	o.a = { -math.atan2(f[3], u[3]), bank, 0 }
	if math.abs(r[3]) > 0.998 then o.yaw, o.a[1] = math.atan2(-f[1], f[2]), 0 end
	local h = { best[12] / 1000, best[13] / 1000, best[14] / 1000 }
	o.p = along(along(along(o.c, r, -h[1]), f, -h[2]), u, L.BELOW - h[3])
	o.dives = call("PED::IS_PED_RAGDOLL", "h->b", me()) ~= true
	o.id, o.s, o.off, o.u_ = best[1], best[2], math.sqrt(least / 9) / 1000, u
	return o
end
X.takes = function(o)
	local t = now()
	L.p = { o.p[1], o.p[2], o.p[3] }
	E.face(o.yaw)
	L.a, L.at, L.av = { o.a[1], o.a[2], 0 }, { o.a[1], o.a[2], 0 }, { 0, 0, 0 }
	local below = E.groundUnder(L.p, 6)
	local v = L.v[3]
	local falls = v < -4.5 and below > 0.35
	L.t0, L.ground, L.press, L.limpAt = t, below, false, t - 0.2
	local id
	if falls then
		id = o.u_[3] < 0.66 and "catch2" or "catch1"
		v = math.max(v, -75)
		L.move.rise("limbs", v); L.kick, L.kicked = t - 1, true
		L.catch = { t0 = t, v = v, a = 0, own = true, s = clamp(2 * (math.min(E.groundUnder(L.p, 90), E.waterUnder(L.p) or 99) - 1.5) / -v, 0.12, 1) }
	else
		id = Anim.pick("pop1", "pop2")
		L.move.rise("limbs", math.max(v, -math.min(4.5, 5 * math.max(below, 0))))
		L.kick, L.kicked = t, nil
	end
	act(o.id, 0, clamp(o.s / Anim.of(o.id).s, 0, 0.98), true)
	X.o = { t0 = t, id = id, phase = falls and 0 or CFG.up_skip / Anim.of(id).s, mix = CFG.limp_mix, from = o }
	X.said = X.said + 1
	if X.said <= 40 then log(string.format("check: out of a limp body%s, %s at %.2f s is the nearest, a limb is off by %.0f cm on the average; the back lies %.0f degrees off upright, %.1f m/s, %.1f m up, on with %s", o.dives and " (the game's skydive)" or "", o.id, o.s, 100 * o.off, math.deg(math.acos(clamp(o.u_[3], -1, 1))), len(L.v), below + 1, id)) end
	return falls
end
X.pose = function(t)
	local o = X.o
	if not o then return false end
	if t - o.t0 > 0.9 or not L.on or L.hero then X.o = nil; return false end
	if o.gone then return Anim.body ~= nil and Anim.body.c.id == o.id and t - o.t0 < o.mix + 0.1 end
	if not o.shown then o.shown = true; return true end
	if o.from then
		local now_, sum, most = lies(), 0, 0
		if now_ then
			for i = 4, 9 do if i ~= 6 and i ~= 7 then local d = len(minus(along(now_.at[i], L.v, o.t0 - t), o.from.at[i])); sum, most = sum + d / 4, math.max(most, d) end end
			if X.said <= 40 then log(string.format("check: out of a limp body, hands and feet went %.0f cm in the first picture, %.0f at most", 100 * sum, 100 * most)) end
		end
		o.from = nil
	end
	o.gone = true
	if Anim.of(o.id).ready then act(o.id, o.mix, o.phase, true) end
	return true
end
X.turn = function(turn) return X.o and clamp(turn, -3, 3) or turn end
X.rises = function(dt)
	local o = X.o
	if not o then return end
	local _, _, u = E.bodyAxes(true)
	local need = 0.12 + 0.9 * math.max(u[3], 0.1) - (L.ground + 1)
	local up = L.ground > -1.3 and math.min(need, 3.5 * dt) or 0
	if up > 0 and not E.ray(L.p, along(L.p, { 0, 0, 1 }, up + 0.9), E.SOLID) then L.p[3], L.ground = L.p[3] + up, L.ground + up end
end
L.limbs = X
end
end)()(E)
;(function()
return function(E)
local CFG, PI, ray, SOLID, L, unit, flat, len, Hit, waterUnder = E.CFG, E.PI, E.ray, E.SOLID, E.L, E.unit, E.flat, E.len, E.Hit, E.waterUnder
local exists, call, dimA, dimB, velocity, minus, clamp, yawOf = E.exists, E.call, E.dimA, E.dimB, E.velocity, E.minus, E.clamp, E.yawOf

local STEP = 0.9
local C = CFG.perch
local RING = {}
for i = 0, 7 do RING[i + 1] = { math.cos(i * PI / 4), math.sin(i * PI / 4) } end
local AT_EDGE = 1.3

local function under(x, y, z, far, mask)
	local q, n, _, e = ray({ x, y, z }, { x, y, z - far }, mask or SOLID, L.past())
	return q and q[3], n, e
end
local function ledge(cam)
	local p = L.p
	local top, deep = p[3] + 0.3, 0.3 + 1 + AT_EDGE + C.drop
	local z, n = under(p[1], p[2], top, 0.3 + 1 + AT_EDGE)
	local hits, open = {}, 0
	for i, d in ipairs(RING) do
		hits[i] = under(p[1] + d[1] * STEP, p[2] + d[2] * STEP, top, deep) or false
		if not hits[i] then open = open + 1 end
	end
	if open == 0 and z then
		for i = 1, 8 do if z - hits[i] >= C.drop then open = open + 1 end end
		if open == 0 then return nil end
	end
	local cx, cy = p[1], p[2]
	if not z then
		local best
		for i, d in ipairs(RING) do
			local h = hits[i]
			if h and h <= p[3] - 0.5 and p[3] - 1 - h <= AT_EDGE and (not best or h > hits[best] + 0.1) then best = i end
		end
		if not best then return nil end
		z, n, cx, cy = hits[best], { 0, 0, 1 }, p[1] + RING[best][1] * STEP, p[2] + RING[best][2] * STEP
		for i, d in ipairs(RING) do hits[i] = under(cx + d[1] * STEP, cy + d[2] * STEP, z + 1, 1 + C.drop) or false end
	end
	if n[3] < 0.8 then return nil end
	local ox, oy, count = 0, 0, 0
	for i, d in ipairs(RING) do
		local h = hits[i]
		if (not h or z - h >= C.drop) and not ray({ cx, cy, z + 0.5 }, { cx + d[1] * STEP, cy + d[2] * STEP, z + 0.5 }, SOLID) then ox, oy, count = ox + d[1], oy + d[2], count + 1 end
	end
	if count < 2 then return nil end
	local out = unit(flat(cam.f), L.f)
	local way = len({ ox, oy, 0 })
	if way > 0.9 then out = { ox / way, oy / way, 0 } end
	local function reach(x, y)
		local a, b = 0, STEP
		for _ = 1, 5 do
			local m = (a + b) / 2
			local h = under(cx + x * m, cy + y * m, z + 0.4, 0.4 + 0.3)
			if h and math.abs(h - z) < 0.25 then a = m else b = m end
		end
		return a
	end
	local fore, back = reach(out[1], out[2]), reach(-out[1], -out[2])
	local s = fore + back < 0.5 and (fore - back) / 2 or fore - C.edge
	cx, cy = cx + out[1] * s, cy + out[2] * s
	local left, right = reach(-out[2], out[1]), reach(out[2], -out[1])
	if left < 0.25 or right < 0.25 then
		s = left + right < 0.5 and (left - right) / 2 or left < 0.25 and left - 0.25 or 0.25 - right
		cx, cy = cx - out[2] * s, cy + out[1] * s
	end
	local h, m, e = under(cx, cy, z + 0.4, 0.8)
	if not h or m[3] < 0.8 then return nil end
	e = e and Hit.whole(e)
	local k = e and Hit.sort(e)
	if e and Hit.mine[e] or k and k.kind == "car" then return nil end
	if ray({ cx, cy, h + 0.25 }, { cx, cy, h + 1.5 }, SOLID) then return nil end
	local w = waterUnder({ cx, cy, h + 1 })
	if w and w < 0.4 then return nil end
	return { at = { cx, cy, h }, out = out, what = way <= 0.9 and "pole" or "edge", room = fore + back, e = e }
end
local function roof(cam)
	local p = L.p
	local h, n, e = under(p[1], p[2], p[3] + 0.3, 0.3 + 1 + AT_EDGE + 0.6, 2)
	if not h or n[3] < 0.75 then return nil end
	e = Hit.whole(e)
	local k = Hit.sort(e)
	if not k or k.kind ~= "car" or not exists(e) or call("ENTITY::IS_ENTITY_DEAD", "h->b", e) == true then return nil end
	call("MISC::GET_MODEL_DIMENSIONS", "u64,buf,buf->", call("ENTITY::GET_ENTITY_MODEL", "h->u64", e), dimA, dimB)
	local ax, ay, bx, by = buffer.readf32(dimA, 0), buffer.readf32(dimA, 4), buffer.readf32(dimB, 0), buffer.readf32(dimB, 4)
	local tall, long = buffer.readf32(dimB, 8) - buffer.readf32(dimA, 8), by - ay
	local v = velocity(e)
	if len(v) < 1 and tall < C.big and long < 7 then return nil end
	if len(minus(flat(L.v), flat(v))) > C.catch or p[3] - 1 - h < -0.4 then return nil end
	local x, y = call("ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS", "h,v3->v3", e, p[1], p[2], h)
	if not x then return nil end
	if bx - ax > 1 and long > 1 then x, y = clamp(x, ax + 0.35, bx - 0.35), clamp(y, ay + 0.35, by - 0.35) end
	local gx, gy = call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", e, x, y, 0)
	if not gx then return nil end
	local q, m = under(gx, gy, p[3] + 0.3, 0.3 + 1 + AT_EDGE + 0.6, 2)
	if not q or m[3] < 0.75 or ray({ gx, gy, q + 0.25 }, { gx, gy, q + 1.6 }, 1) then return nil end
	local lx, ly, lz = call("ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS", "h,v3->v3", e, gx, gy, q)
	if not lx then return nil end
	return { at = { gx, gy, q }, out = unit(flat(cam.f), L.f), what = "ride", e = e, on = { lx, ly, lz }, story = k.story, room = bx - ax, v = v }
end

local function compass(e, on)
	local x, y = call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", e, on[1], on[2], on[3])
	local a, b = call("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", e, on[1], on[2] + 1, on[3])
	return x and a and yawOf({ a - x, b - y, 0 }) or nil
end

E.ledge, E.roof, E.compass = ledge, roof, compass
end
end)()(E)
require("@/perch")(E)
require("@/flight")(E)
local fly = E.fly
;(function()
return function(E)
local call, L, log, len, minus, Pad, Cam, plus, dot, ease, along = E.call, E.L, E.log, E.len, E.minus, E.Pad, E.Cam, E.plus, E.dot, E.ease, E.along
local unit, flat, CFG, clamp, yawOf, wrap, smooth = E.unit, E.flat, E.CFG, E.clamp, E.yawOf, E.wrap, E.smooth

local X = { K = 0, G = 0, air = 0, low = 0, fw = 0, first = false, own = false }

local function told(what)
	local g, h = { call("CAMERA::GET_GAMEPLAY_CAM_COORD", "->v3") }, L.bone("SKEL_Head")
	log(string.format("check: first person %s: %s; the game says %s, its own camera is %s m from the head", X.own and "on" or "off", what, tostring(X.mode),
		g[1] and h and string.format("%.2f", len(minus(g, h))) or "?"))
end
X.watch = function(t)
	local mode = call("CAMERA::_IS_IN_FULL_FIRST_PERSON_MODE", "->b") == true
	local key = Pad.vk(0x76)
	local hit = key and not X.key
	X.key = key
	local was = X.own
	if mode ~= X.mode then X.modeT = t end
	if not L.on and not L.run and not Cam.id then
		if hit then X.keyT, X.wait = t, t elseif mode ~= X.mode then X.wait = nil end
		if mode then X.own, X.seenT = true, t elseif t - (X.seenT or -9) > 0.5 or t - (X.keyT or -9) < 1 then X.own = false end
		X.lent = nil
		if mode and t - (X.fovT or -9) > 0.5 and not Pad.vk(2) and not Pad.is("LT") then
			X.fovT = t
			local fov = call("CAMERA::GET_GAMEPLAY_CAM_FOV", "->f32")
			if fov and fov > 35 and fov < 100 then X.fov = fov end
		end
	elseif mode ~= X.mode and X.wait and t - X.wait < 1 and not hit then X.own, X.wait = mode, nil
	elseif hit then
		X.wait = nil
		X.askT, X.keyT, X.lent = t, t, nil
		if t - (X.modeT or -9) > 0.3 or mode ~= X.own then X.own = not X.own end
	elseif mode ~= X.mode and t - (X.keyT or -9) > 1 then
		if mode and not X.own then X.own, X.lent = true, true
		elseif not mode and X.lent then X.own, X.lent = false, nil end
	end
	if mode ~= X.mode and not hit and t - (X.keyT or -9) < 1 then X.modeT = -9 end
	X.mode = mode
	if X.own ~= was then told(hit and "F7" or "the game's word") end
	if X.askT and t - X.askT > 1 then X.askT = nil; told("a second after F7") end
end

local function headAt(dt)
	local head, hip = L.bone("SKEL_Head"), L.bone("SKEL_Pelvis")
	local a = { E.bodyAxes() }
	if not head or not hip or not a[3] then return X.head end
	local mid = plus(L.p, L.shift or { 0, 0, 0 })
	local was = X.was or a
	X.was = a
	local d = minus(head, hip)
	if len(d) < 1.2 then
		local q = { dot(d, was[1]), dot(d, was[2]), dot(d, was[3]) }
		X.q = X.q and { X.q[1] + (q[1] - X.q[1]) * ease(16, dt), X.q[2] + (q[2] - X.q[2]) * ease(16, dt), X.q[3] + (q[3] - X.q[3]) * ease(16, dt) } or q
	end
	if L.on and len(L.v) < 0.5 then
		local h = minus(hip, mid)
		if len(h) < 0.6 then X.hip = X.hip and E.mix(X.hip, h, 0.1) or h end
	end
	if not X.q then return nil end
	X.head = along(along(along(plus(mid, X.hip or { 0, 0, 0 }), a[1], X.q[1]), a[2], X.q[2]), a[3], X.q[3])
	return X.head
end
X.place = function(cam)
	local h = X.head
	return h and along(along(plus(h, { 0, 0, 0.05 }), unit(flat(cam.f), L.f), 0.13), cam.f, 0.09)
end
X.wide = function() return X.fov or CFG.view_eyes.fov end
X.foe = function(rot, dt)
	local o = L.fight or L.pin.o
	X.fw = clamp(X.fw + (o and dt / 0.25 or -dt / 0.4), 0, 1)
	if o and X.head then
		local d = minus(o.p, X.head)
		local p, y = clamp(math.atan2(d[3], math.max(len(flat(d)), 0.3)), -1.2, 1.2), yawOf(unit(flat(d), L.f))
		X.tp = X.tp and X.tp + (p - X.tp) * ease(10, dt) or p
		X.ty = X.ty and X.ty + wrap(y - X.ty) * ease(10, dt) or y
		X.handed = nil
	elseif X.fw <= 0 then X.tp, X.ty = nil, nil
	elseif X.ty and not X.handed then X.handed = true; L.fights.handOver(X.ty, X.tp) end
	if not X.ty then return rot[1], rot[3] end
	local w = smooth(X.fw)
	return rot[1] + (X.tp - rot[1]) * w, rot[3] + wrap(X.ty - rot[3]) * w
end

X.tick = function(dt)
	local s, felt = L.on and len(L.v) or 0, L.felt or { 0, 0, 0 }
	local fast = L.hero ~= nil
	X.K = X.K + ((fast and smooth((s - 14) / 136) or 0) - X.K) * ease(3, dt)
	X.G = X.G + ((fast and smooth((s - 150) / 300) or 0) - X.G) * ease(2, dt)
	local v_ = unit(L.v, L.f)
	local on = math.max(dot(felt, v_), 0)
	X.air = X.air + (clamp((len(felt) - on) / 45, 0, 1) * X.K - X.air) * ease(6, dt)
	X.low = X.low + ((fast and L.ground < 9 and 1 - L.ground / 9 or 0) * X.K - X.low) * ease(4, dt)
	headAt(dt)
	X.first = X.own and X.head ~= nil
	if not X.first then X.fw, X.tp, X.ty, X.handed = 0, nil, nil, nil end
	local v = X.first and CFG.view_eyes or CFG.view_calm
	return {
		back = -(Cam.rel and Cam.rel[1] or -3) + CFG.view_calm.back * Cam.fast, side = Cam.rel and Cam.rel[2] or 0, up = (Cam.rel and Cam.rel[3] or 0.5) + CFG.view_calm.up * Cam.fast,
		wide = v.wide * (X.first and X.K or math.min(Cam.fast, 1.35)) + v.wider * X.G, lag = CFG.view_calm.lag, shake = v.shake,
	}
end
X.off = function()
	X.K, X.G, X.air, X.low, X.fw, X.first = 0, 0, 0, 0, 0, false
	X.q, X.was, X.head, X.hip, X.tp, X.ty, X.handed = nil, nil, nil, nil, nil, nil, nil
end
L.views = X
end
end)()(E)
DATA.more.lens(E)
local camOff, flightCam = E.camOff, E.flightCam
DATA.more.load(E)
local H, flying, loose, Aim, gravity, sizeOf, sort, crumbsTick, airFx = E.H, E.flying, E.loose, E.Aim, E.gravity, E.sizeOf, E.sort, E.crumbsTick, E.airFx
require("@/throw")(E)
local takeEntity, drop, flight = E.takeEntity, E.drop, E.flight
;(function()
return function(E)
local setVelocity, call, note, now, Hit, len, coords, ray, SOLID = E.setVelocity, E.call, E.note, E.now, E.Hit, E.len, E.coords, E.ray, E.SOLID
local unit, along, dot, exists, clamp, scale, sound, Fx, setRotation = E.unit, E.along, E.dot, E.exists, E.clamp, E.scale, E.sound, E.Fx, E.setRotation
local setCoords = E.setCoords

local X = { list = {}, told = 0 }
local MOST, LONG = 24, 7

local function rest(o, on)
	setVelocity(o.e, { 0, 0, 0 })
	if on then call("VEHICLE::SET_VEHICLE_ON_GROUND_PROPERLY", "h,b,i32,b->b", o.e, false, 0, false) end
	if o.long > 1 and X.told < 30 then X.told = X.told + 1; note(string.format("check: far push, a %s %.0f m away flew %.0f m in %.1f s by hand, it would not take %.0f m/s", o.k.kind, o.d, o.long, now() - o.t0, o.s)) end
end
Hit.far = function(e, k, v, w, d)
	if k.kind ~= "car" or #X.list >= MOST then return end
	if call("ENTITY::GET_ENTITY_POPULATION_TYPE", "h->u32", e) == 7 then return end
	local model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", e)
	if model and call("VEHICLE::IS_THIS_MODEL_A_BOAT", "u64->b", model) == true then return end
	for _, m in ipairs(E.flying or {}) do if m.e == e then return end end
	for _, o in ipairs(X.list) do if o.e == e then o.v, o.w, o.t0, o.s, o.d, o.down = { v[1], v[2], v[3] }, w or o.w, now(), len(v), d, nil; return end end
	local p = coords(e)
	if not p then return end
	local g = ray(p, { p[1], p[2], p[3] - 3 }, SOLID, e)
	X.list[#X.list + 1] = { from = p, low = g and p[3] - g[3] or math.min(0.25 * k.r, 0.7), e = e, k = k, v = { v[1], v[2], v[3] }, w = w or { 0, 0, 0 }, t0 = now(), n = 0, long = 0, d = d, s = len(v) }
end
local function lies(yaw, n)
	local f = { -math.sin(yaw), math.cos(yaw), 0 }
	f = unit(along(f, n, -dot(f, n)))
	local x, y = E.angles(E.cross(f, n), f, n)
	return x, y
end
local function step(o, dt)
	local p = exists(o.e) and not Hit.mine[o.e] and coords(o.e)
	if not p or now() - o.t0 > LONG then
		if p then rest(o, false) end
		return false
	end
	local s = len(o.v)
	o.n, o.time = o.n + 1, (o.time or 0) + dt
	local went = dot({ p[1] - o.from[1], p[2] - o.from[2], p[3] - o.from[3] }, unit(o.v))
	if not o.own then
		if o.n < 5 or o.time < 0.07 then return true end
		if went > 0.25 * s * o.time then return false end
	elseif s > 1 and went > 0.25 * s * dt then
		o.awake = (o.awake or 0) + dt
		if o.awake > 0.04 then setVelocity(o.e, o.v); return false end
	else o.awake = nil end
	if not o.own then
		o.own = true
		local x, y, z = call("ENTITY::GET_ENTITY_ROTATION", "h,i32->v3", o.e, 2)
		o.r = { x or 0, y or 0, z or 0 }
		o.roll = clamp(0.05 * s, 0, 1.1) * (math.random() < 0.5 and -1 or 1)
		o.nose, o.up = o.r[1], o.r[2]
	end
	o.v[3] = o.v[3] - 9.8 * dt
	local low = o.low
	local to = along(p, o.v, dt)
	local l = len(o.v) * dt
	local q, n = ray(p, along(to, unit(o.v), math.min(0.7 * o.k.r, 3)), SOLID, o.e)
	if q and n[3] < 0.6 and l > 0.001 then
		local into = -dot(o.v, n)
		if into > 0 then
			o.v = scale(along(o.v, n, 1.2 * into), 0.6)
			if into > 6 then sound("crunch", clamp(0.2 + into / 40, 0.2, 0.9), q) end
		end
		to = p
	end
	local water = E.waterUnder(to)
	if water and water < o.low - 1 then rest(o, false); return false end
	local f, fn = ray({ to[1], to[2], to[3] + 1.2 }, { to[1], to[2], to[3] - low - 0.25 }, SOLID, o.e)
	local u = clamp((now() - o.t0) / 0.5, 0, 1)
	if f and fn[3] > 0.5 and o.v[3] < 1 then
		if not o.down then
			o.down = true
			if o.v[3] < -5 then sound("crunch", clamp(-o.v[3] / 30, 0.2, 0.8), f); Fx.marks.dust(f, 1.6, 0.35, Fx.marks.ground(f, fn, SOLID)) end
		end
		local z = f[3] + low
		to[3] = to[3] < z and z or to[3] + (z - to[3]) * clamp(12 * dt, 0, 1)
		o.v[3] = 0
		local flat = len(o.v)
		o.v = flat > 0.01 and scale(o.v, math.max(0, flat - 8 * dt) / flat) or o.v
		local nose, up = lies(o.r[3], fn)
		local q9 = 1 - math.exp(-9 * dt)
		o.nose, o.up = o.nose + (nose - o.nose) * q9, o.up + (up - o.up) * q9
		if flat < 0.8 and math.abs(up - o.up) < 0.03 then setRotation(o.e, nose, up, o.r[3]); setCoords(o.e, to); rest(o, false); return false end
	elseif o.down and not f then o.down = nil
	else
		o.up = o.up + (o.roll * math.sin(math.pi * u * 0.5) - o.up) * clamp(5 * dt, 0, 1)
		o.nose = o.nose * math.exp(-3 * dt)
	end
	o.r[3] = o.r[3] + (o.w[3] or 0) * dt * (o.down and 0.4 or 1)
	o.w[3] = (o.w[3] or 0) * math.exp(-0.5 * dt)
	setRotation(o.e, o.nose, o.up, o.r[3])
	setCoords(o.e, to)
	o.from = to
	setVelocity(o.e, o.v)
	o.long = o.long + len({ to[1] - p[1], to[2] - p[2], to[3] - p[3] })
	return true
end
Hit.farTick = function(t)
	local dt = clamp(t - (X.t or t), 0, 0.1)
	X.t = t
	for i = #X.list, 1, -1 do if not step(X.list[i], dt) then table.remove(X.list, i) end end
end
Hit.farOff = function()
	for _, o in ipairs(X.list) do
		local p = o.own and exists(o.e) and not Hit.mine[o.e] and coords(o.e)
		local q = p and ray(p, { p[1], p[2], p[3] - 60 }, SOLID, o.e)
		if q then setRotation(o.e, 0, 0, o.r[3]); setCoords(o.e, { q[1], q[2], q[3] + o.low }) end
		if p then rest(o, true) end
	end
	X.list = {}
end
end
end)()(E)
E.Voice = Voice
require("@/ground")(E)
DATA.more.crush(E)
DATA.more.journal(E)
local Watch, Box = E.Watch, E.Box
Watch.box = Box.say
local S = { on = false, last = nil, flip = -9 }
L.rights = DATA.more.rights({
	call = call, now = now, log = log, J = J, len = len, minus = minus, exists = exists, coords = coords, setCoords = setCoords, L = L, BTN = BTN, CFG = CFG, Move = Move, carrier = carrier,
	me = me,
})
E.S = S
DATA.more.gate(E)
local away, stopAll, toggle = E.away, E.stopAll, E.toggle
DATA.more.hand(E)
local telekinesis, castTick = E.telekinesis, E.castTick
require("@/force")(E)
Tk.grip = require("@/grip")({
	call = call, now = now, dot = dot, len = len, unit = unit, along = along, minus = minus, flat = flat, clamp = clamp, exists = exists, coords = coords,
	velocity = velocity, ray = ray, sort = sort, plus = plus, sizeOf = sizeOf, beast = Tk.beast, Near = Near, Hit = Hit, CFG = CFG, made = made, me = me, log = log, calls = calls,
})
Tk.bulk = require("@/bulk")({
	call = call, now = now, dot = dot, len = len, unit = unit, scale = scale, along = along, plus = plus, minus = minus, flat = flat, clamp = clamp, smooth = smooth, ease = ease, mix = mix, cross = cross,
	wrap = wrap, drift = drift, ray = ray, coords = coords, exists = exists, loads = loads, waterUnder = waterUnder, middle = Tk.middle, mine = function() return Hit.mine end, me = me, H = H, L = L, CFG = CFG,
	velocity = velocity, setVelocity = setVelocity, setCoords = setCoords, setRotation = setRotation, angles = angles, flying = Hit.flying, SOLID = SOLID, log = log,
})
Tk.carries = require("@/carry")({
	call = call, now = now, dot = dot, cross = cross, len = len, unit = unit, scale = scale, along = along, plus = plus, minus = minus, mix = mix, flat = flat, clamp = clamp, smooth = smooth,
	ease = ease, wrap = wrap, yawOf = yawOf, drift = drift, spring = spring, exists = exists, coords = coords, velocity = velocity, setCoords = setCoords, setRotation = setRotation,
	setVelocity = setVelocity, ray = ray, SOLID = SOLID, knock = knock, push = push, gravity = gravity, near = Near.list, mine = function() return Hit.mine end, rawPlay = rawPlay, CLIPS = CLIPS, Anim = Anim, L = L, Tk = Tk, Fx = Fx, CFG = CFG, sound = sound, shake = shake, rumble = rumble,
	shot = Aim.shot, spare = Hit.spare, putDown = Tk.putDown, me = me, H = H,
})
L.world = (function()
return function(E)
local call, now, act, bodyIs, bodyBusy, bodyAge, ray = E.call, E.now, E.act, E.bodyIs, E.bodyBusy, E.bodyAge, E.ray
local along, minus, dot, len, flat, clamp, ease = E.along, E.minus, E.dot, E.len, E.flat, E.clamp, E.ease
local L, Hit, Anim, BTN, SOLID = E.L, E.Hit, E.Anim, E.BTN, 1 + 16
local C = E.CFG.world
local W = { spin = 0, t = 0, bangT = -99, shotT = -99, ownT = -99, look = 0, seek = 0, turn = false }

local function left() return { -L.f[2], L.f[1], 0 } end
local function still() return len(L.ip or { 0, 0, 0 }) < 0.1 and not BTN.jump.down and not BTN.low.down end

W.way = function(id, s)
	if id ~= "ahead" then return id end
	local on = bodyIs("steerl") or bodyIs("steerr")
	if s > 4 and (on or bodyIs("ahead")) and math.abs(W.spin) > C.bend * (on and 0.5 or 1) then return W.spin > 0 and "steerl" or "steerr" end
	return id
end

W.ends = function(id, s)
	if id == "up" or id == "climb2" or id == "down" or id == "down2" then return still() and s < 4 and math.abs(L.v[3]) > 2.5 and math.min(L.ground or 99, L.water or 99) > 2 end
	return s > 5 and len(L.ip) < 0.1
end

W.mood = function()
	local t = now()
	if t - W.bangT < 20 or t - W.shotT < 20 then return math.random() < 0.5 and "hang4" or "hang8" end
	if math.max(L.ground or 0, 0) > 45 or (L.water or 99) < 12 and L.water < (L.ground or 99) then return math.random() < 0.6 and (math.random() < 0.5 and "hang3" or "hang7") or nil end
	return nil
end

local function boom(at, r) return call("FIRE::IS_EXPLOSION_IN_SPHERE", "i32,v3,f32->b", -1, at[1], at[2], at[3], r) == true end
local function shot(at, r)
	return call("MISC::IS_BULLET_IN_AREA", "v3,f32,b->b", at[1], at[2], at[3], r, false) == true
		or call("MISC::HAS_BULLET_IMPACTED_IN_AREA", "v3,f32,b,b->b", at[1], at[2], at[3], r, false, false) == true
end
W.bang = function(t, casting)
	local mine = casting or L.hero or L.eyes and L.eyes.o or #Hit.blasts > 0
	if mine then W.ownT = t end
	for _, x in ipairs({ "startl", "startr" }) do
		if not casting and bodyBusy(x, 0.35) and (still() or bodyAge() < 0.4) then return true end
	end
	if t < W.look or t - W.ownT < 3 or len(L.v) > 6 then return false end
	W.look = t + 0.05
	local gun
	local reach, far = C.bang, 0.55
	if t - W.bangT > 4 and boom(L.p, reach) then W.bangT = t
	elseif t - W.shotT > 9 and t - W.bangT > 4 and shot(L.p, 3) then W.shotT, gun = t, true
	else return false end
	local l = left()
	if gun then reach = 3 end
	local a, b = along(L.p, l, reach * far), along(L.p, l, -reach * far)
	local onL, onR = (gun and shot or boom)(a, reach * 0.6), (gun and shot or boom)(b, reach * 0.6)
	if onL == onR then W.turn = not W.turn; onL = W.turn end
	W.wall, L.moodT = nil, 0
	act(onL and "startl" or "startr", 0.13)
	return true
end

local function beside(d)
	local up, low = along(L.p, { 0, 0, 1 }, 0.35), along(L.p, { 0, 0, 1 }, -0.7)
	local q, n, far = ray(up, along(up, d, 1.15), SOLID)
	if not q or far < 0.3 or math.abs(n[3]) > 0.12 or dot(n, d) > -0.94 then return nil end
	local _, n2, far2 = ray(low, along(low, d, 1.3), SOLID)
	if not n2 or math.abs(far2 - far) > 0.12 then return nil end
	return q, n
end
W.lean = function(t, dt, rest)
	local o = W.wall
	if o then
		local q, n = o.q, o.n
		if t > o.look then
			o.look = t + 0.2
			q, n = beside(o.side > 0 and left() or { L.f[2], -L.f[1], 0 })
			if q then o.q, o.n = q, n end
		end
		if not q or not rest or not still() or len(flat(L.v)) > 1.2 or not bodyIs(o.id) then
			W.wall, W.seek, L.stillT = nil, t + 6, t
			return false
		end
		L.stillT = t
		local gap = clamp((Anim.woman and C.arm_f or C.arm) - dot(minus(L.p, q), n), -0.5, 0.5)
		L.p = along(L.p, n, gap * ease(2.5, dt))
		if L.ride then o.z = L.p[3] else L.p[3] = L.p[3] + (o.z - L.p[3]) * ease(3, dt) end
		return true
	end
	if not rest or t < W.seek or t - L.stillT < C.wait or not still() or len(L.v) > 0.8 or (L.ground or 0) < 0.6 then return false end
	W.seek = t + 0.6
	for _, side in ipairs({ 1, -1 }) do
		local q, n = beside(side > 0 and left() or { L.f[2], -L.f[1], 0 })
		if q then
			local id = side > 0 and "propl" or "propr"
			act(id, 0.7)
			W.wall = { q = q, n = n, side = side, id = id, z = L.p[3], look = t + 0.2 }
			return true
		end
	end
	return false
end

W.tick = function(t)
	local dt = clamp(t - W.t, 0, 0.1)
	W.t = t
	W.spin = W.spin + ((L.spinT or 0) - W.spin) * ease(7, dt)
	return dt
end
return W
end
end)()({
	call = call, now = now, act = act, bodyIs = bodyIs, bodyBusy = bodyBusy, bodyAge = bodyAge, ray = ray, along = along, minus = minus, dot = dot, len = len, flat = flat,
	clamp = clamp, ease = ease, L = L, Hit = Hit, Anim = Anim, BTN = BTN, SOLID = SOLID, CFG = CFG,
})
L.eyes = require("@/eyes")({
	call = call, J = J, now = now, note = note, log = log, dot = dot, cross = cross, len = len, unit = unit, scale = scale, along = along, plus = plus, minus = minus, mix = mix, flat = flat,
	clamp = clamp, smooth = smooth, ease = ease, qvec = qvec, qrot = qrot, exists = exists, coords = coords, velocity = velocity, ray = ray, dust = dust, sound = sound,
	loopStart = loopStart, loopStop = loopStop, shake = shake, rumble = rumble, L = L, Hit = Hit, Fx = Fx, Tk = Tk, Cam = Cam, BTN = BTN, Near = Near, S = S, CFG = CFG, made = made,
	me = me, H = H,
	nobody = NOBODY, wrap = wrap, axes = bodyAxes, angles = angles,
	bone = function(e, n) local x, y, z = call("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", e, boneTag(n), 0, 0, 0); return x and { x, y, z } end, tag = boneTag,
})
L.air = DATA.more.air({
	call = call, log = log, now = now, J = J, ready = Fx.ready, L = L, CFG = CFG, clamp = clamp, smooth = smooth, minus = minus, dot = dot, len = len, Fx = Fx,
	bone = function(n) return L.bone(n) end, me = me,
})
L.arms = DATA.more.armed({
	call = call, now = now, log = log, clamp = clamp, smooth = smooth, len = len, minus = minus, dot = dot, L = L, BTN = BTN, Anim = Anim, CFG = CFG, pad = pad, key = key, vk = Pad.vk,
	heroOff = heroOff, bodyStop = bodyStop, bone = function(_, n) return L.bone(n) end, me = me, Cam = Cam, exists = exists, axes = bodyAxes,
})
L.bend = (function()
return function(E)
local call, J, now, clamp, smooth, log, CFG = E.call, E.J, E.now, E.clamp, E.smooth, E.log, E.CFG
local LENS, BLUR = J("lens_dist_coeff"), J("postfx_motionblur_strength_scale")
local X = { smear = 0, wish = 0, pulses = {}, held = {}, at = 0, able = nil }
local function own(name)
	local v = call("VISE::_GET_TIMECYCLE_VAR", "u32->f32", name or LENS)
	return type(v) == "number" and v == v and v or nil
end
X.pulse = function(k, up, down) if CFG.lens > 0 then X.pulses[#X.pulses + 1] = { k = k, t0 = now(), up = up or 0.05, down = down or 0.3 } end end
X.hold = function(name, k) X.held[name] = k and k ~= 0 and k or nil end
local PAINT = { fringe = { { J("chrom_aberration_coeff"), -0.05 }, { J("chrom_aberration_coeff2"), -0.03 } }, pale = { { J("postfx_desaturation"), -0.35 } } }
X.paint = function(name, k) X.painted[name] = k end
X.painted, X.coat = {}, {}
local function paints(dt)
	for name, list in pairs(PAINT) do
		local k = (X.coat[name] or 0) + ((X.painted[name] or 0) - (X.coat[name] or 0)) * clamp(dt * 6, 0, 1)
		X.painted[name] = nil
		for _, o in ipairs(list) do
			if k < 0.02 then
				k = 0
				if o.own then o.own = nil; call("VISE::_CLEAR_TIMECYCLE_VAR_OVERRIDE", "u32->b", o[1]) end
			elseif not o.dry then
				if not o.own then
					o.own = own(o[1])
					if not o.own then o.dry = true end
					if not o.told then o.told = true; log(string.format("check: %s of the picture, the game has %s there", name, tostring(o.own))) end
				end
				if o.own then call("VISE::_SET_TIMECYCLE_VAR_OVERRIDE", "u32,f32->b", o[1], o.own + o[2] * k) end
			end
		end
		X.coat[name] = k
	end
end
X.blur = function(k) X.wish = k end
local function smears(dt)
	X.smear = X.smear + (X.wish - X.smear) * clamp(dt * 5, 0, 1)
	X.wish = 0
	if X.smear < 0.02 then
		if X.smears then X.smears = nil; call("VISE::_CLEAR_TIMECYCLE_VAR_OVERRIDE", "u32->b", BLUR) end
		return
	end
	if X.dry then return end
	if not X.smears then
		X.smears = own(BLUR)
		if not X.smears then X.dry = true; log("check: the smear of the picture, the game does not know it"); return end
	end
	call("VISE::_SET_TIMECYCLE_VAR_OVERRIDE", "u32,f32->b", BLUR, X.smears * (1 + X.smear))
end
X.tick = function(dt)
	smears(dt)
	paints(dt)
	local sum, t = 0, now()
	for i = #X.pulses, 1, -1 do
		local o = X.pulses[i]
		local a = t - o.t0
		if a > o.up + o.down then table.remove(X.pulses, i)
		else sum = sum + o.k * (a < o.up and smooth(a / o.up) or 1 - smooth((a - o.up) / o.down)) end
	end
	local held = 0
	for _, k in pairs(X.held) do held = held + k end
	X.soft = (X.soft or 0) + (held - (X.soft or 0)) * clamp(dt * 7, 0, 1)
	if held == 0 and math.abs(X.soft) < 0.004 then X.soft = 0 end
	sum = clamp((sum + X.soft) * CFG.lens, -0.24, 0.24)
	if sum == 0 and not X.on then return end
	if X.able == false then return end
	if sum == 0 then call("VISE::_CLEAR_TIMECYCLE_VAR_OVERRIDE", "u32->b", LENS); X.on = false; return end
	local base = own()
	if not base then X.able = false; log("check: lens, the game does not know it"); return end
	local fine = call("VISE::_SET_TIMECYCLE_VAR_OVERRIDE", "u32,f32->b", LENS, clamp(base + sum, -0.5, 0.5)) == true
	if X.able == nil then X.able = fine; log(string.format("check: lens, the game's own is %.3f, ours %s", base, fine and "is taken" or "is refused")) end
	X.on = true
end
X.off = function()
	X.coat, X.painted = {}, {}
	for _, list in pairs(PAINT) do for _, o in ipairs(list) do if o.own then o.own = nil; call("VISE::_CLEAR_TIMECYCLE_VAR_OVERRIDE", "u32->b", o[1]) end end end
	X.pulses, X.held, X.soft, X.smear, X.wish = {}, {}, 0, 0, 0
	if X.smears then X.smears = nil; call("VISE::_CLEAR_TIMECYCLE_VAR_OVERRIDE", "u32->b", BLUR) end
	if X.on then X.on = false; call("VISE::_CLEAR_TIMECYCLE_VAR_OVERRIDE", "u32->b", LENS) end
end
return X
end
end)()({ call = call, J = J, now = now, clamp = clamp, smooth = smooth, log = log, CFG = CFG })
L.probe = (function()
return function(E)
local call, now, J, log, coords, me, velocity, len, minus = E.call, E.now, E.J, E.log, E.coords, E.me, E.velocity, E.len, E.minus
local X = { said = {}, n = 0, t0 = now() }
local function once(key, s)
	if X.said[key] or X.n >= 90 then return end
	X.said[key] = true
	X.n = X.n + 1
	log("probe: " .. s)
end
local CONTROLS = {}
for w in string.gmatch("MELEE_ATTACK MELEE_ATTACK_LIGHT MELEE_ATTACK_HEAVY MELEE_ATTACK_ALTERNATE MELEE_BLOCK MELEE_GRAPPLE SPRINT JUMP ENTER RELOAD COVER DUCK ATTACK AIM", "[%w_]+") do CONTROLS[#CONTROLS + 1] = { w, J("INPUT_" .. w) } end
local PADS = { "A", "B", "X", "Y", "LB", "RB", "LT", "RT", "LS", "RS", "DPAD_UP", "DPAD_DOWN", "DPAD_LEFT", "DPAD_RIGHT" }
local function buttons()
	local down = {}
	for _, n in ipairs(PADS) do if E.pad(n) then down[#down + 1] = n end end
	if #down ~= 1 then X.last = nil; return end
	if X.last ~= down[1] then X.last, X.lastT = down[1], now(); return end
	if X.done and X.done[down[1]] or now() - X.lastT < 0.05 then return end
	local fights = call("PED::IS_PED_IN_MELEE_COMBAT", "h->b", me()) == true
	local is = {}
	for _, c in ipairs(CONTROLS) do if call("PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, c[2]) == true then is[#is + 1] = c[1] end end
	X.done = X.done or {}
	X.done[down[1]] = true
	if fights then once("f" .. down[1], "in a fist fight " .. down[1] .. " is " .. (#is > 0 and table.concat(is, " ") or "nothing we asked for"))
	else once("b" .. down[1], "on foot " .. down[1] .. " is " .. (#is > 0 and table.concat(is, " ") or "nothing we asked for")) end
end
local function shots(p)
	local SHOTS = E.L.shield.SHOTS
	local s = SHOTS[(X.shotI or 0) % #SHOTS + 1]
	X.shotI = (X.shotI or 0) + 1
	if call("MISC::IS_PROJECTILE_TYPE_WITHIN_DISTANCE", "v3,u32,f32,b->b", p[1], p[2], p[3], s[2], 60, false) ~= true then return end
	X.near = (X.near or 0) + 1
	once("n" .. s[1], "a " .. s[1] .. " is within 60 m")
	if X.near > 12 then return end
	local got, at, e = E.L.shield.find(s[2], 60)
	local real = e ~= nil
	at = at or { 0, 0, 0 }
	local v = real and velocity(e)
	log(string.format("probe: %s: the game says %s, at %.1f %.1f %.1f (we are at %.1f %.1f %.1f), a thing %s%s", s[1], tostring(got), at[1], at[2], at[3], p[1], p[2], p[3],
		tostring(real), v and string.format(", %.0f m/s, %.1f m off", len(v), len(minus(coords(e), p))) or ""))
end
local MODELS = "prop_am_ic_cr_sphere_1 prop_am_ld_ufo_crystal_ball_01a prop_am_ld_ufo_crystal_ball_02a prop_am_orn_crystal_ball_01a prop_am_cake_dome_01a prop_am_ld_firework_rocket_01a"
local HAZES = "ent_amb_foundry_heat_haze ent_amb_vent_haze_lg ent_amb_vent_haze_sm ent_ray_finale_vault_haze env_bar_haze env_stripclub_haze"
local VARS = "lens_dist_coeff lens_dist_cube_coeff lens_dist_use_auto_scaling chrom_aberration_coeff chrom_aberration_coeff2 postfx_motionblurlength postfx_motionblur_strength_scale postfx_vignette_intensity postfx_intensity_bloom"
local function there(p)
	local out = {}
	for w in string.gmatch(VARS, "[%w_]+") do
		local v = call("VISE::_GET_TIMECYCLE_VAR", "u32->f32", J(w))
		out[#out + 1] = w .. " " .. (type(v) == "number" and v == v and string.format("%.3f", v) or "unknown")
	end
	log("probe: the picture: " .. table.concat(out, ", "))
	out = {}
	for w in string.gmatch(MODELS, "[%w_]+") do out[#out + 1] = w .. (call("STREAMING::IS_MODEL_IN_CDIMAGE", "u64->b", J(w)) == true and " yes" or " no") end
	log("probe: models: " .. table.concat(out, ", "))
	out = {}
	if E.Fx.ready() then
		for w in string.gmatch(HAZES, "[%w_]+") do
			call("GRAPHICS::USE_PARTICLE_FX_ASSET", "u32->", J("core"))
			local h = call("GRAPHICS::_START_PTFX_LOOPED_AT_COORD", "u32,v3,v3,f32,b,b,b,b,i32->i32", J(w), p[1], p[2], p[3] - 90, 0, 0, 0, 0.1, false, false, false, false, 0)
			out[#out + 1] = w .. (h and h > 0 and " yes" or " no")
			if h and h > 0 then call("GRAPHICS::STOP_PARTICLE_FX_LOOPED", "i32,b->", h, false); call("GRAPHICS::REMOVE_PARTICLE_FX", "i32,b->", h, false) end
		end
		log("probe: hazes: " .. table.concat(out, ", "))
		return true
	end
	return false
end
local JOINTS = {}
for w in string.gmatch("Pelvis Spine0 Spine2 Spine3 Neck0 Head L_Clavicle L_UpperArm L_Forearm L_Hand R_Clavicle R_UpperArm R_Forearm R_Hand L_Thigh L_Calf L_Foot L_Toe0 R_Thigh R_Calf R_Foot R_Toe0", "[%w_]+") do JOINTS[#JOINTS + 1] = "SKEL_" .. w end
local ran = { done = {} }
local function theirs(walking, p, t)
	local o = ran.o
	if not walking or E.L.on or E.L.run then ran.o, ran.fast, ran.still = nil, nil, nil; return end
	local v = velocity(me())
	if not v then return end
	local s = math.sqrt(v[1] ^ 2 + v[2] ^ 2)
	if not o then
		if call("ENTITY::IS_ENTITY_IN_AIR", "h->b", me()) == true then ran.fast, ran.still = nil, nil; return end
		local who = call("PED::IS_PED_MALE", "h->b", me()) == true and "man" or "woman"
		if s < 0.3 then ran.still = t end
		if s > 5 then ran.fast = ran.fast or t else ran.fast = nil end
		local kind = ran.still and s > 2 and t - ran.still < 0.6 and "start" or ran.fast and t - ran.fast > 1.2 and "run" or nil
		local key = kind and who .. " " .. kind
		if not key or (ran.done[key] or 0) >= 2 then return end
		ran.done[key] = (ran.done[key] or 0) + 1
		o = { key = key, t = t, n = 0 }
		ran.o = o
	end
	local out = {}
	for i, n in ipairs(JOINTS) do
		local q = E.L.bone(n)
		out[i] = q and string.format("%.0f %.0f %.0f", (q[1] - p[1]) * 1000, (q[2] - p[2]) * 1000, (q[3] - p[3]) * 1000) or "-"
	end
	for i = 1, #out, 11 do
		log(string.format("probe: joints %d of the %s, %.3f s, %.2f %.2f %.2f m/s: %s", i, o.key, t - o.t, v[1], v[2], v[3], table.concat(out, ", ", i, math.min(i + 10, #out))))
	end
	o.n = o.n + 1
	if t - o.t > 1.5 or o.n > 100 then ran.o, ran.still, ran.fast = nil, nil, nil end
end
X.tick = function(walking, p)
	local t = now()
	theirs(walking, p, t)
	if E.L.on and p[3] > 200 and t > (X.highT or 0) and (X.high or 0) < 150 then
		X.highT, X.high = t + 1, (X.high or 0) + 1
		log(string.format("probe: height %.0f m, at %.0f %.0f", p[3], p[1], p[2]))
	end
	if not X.asked and t - X.t0 > 5 then X.asked = there(p) or t - X.t0 > 20 end
	if walking and not E.L.on and X.n < 90 then buttons() end
	if t > (X.shotT or 0) then X.shotT = t + 0.03; shots(p) end
end
return X
end
end)()({ call = call, now = now, J = J, log = log, coords = coords, me = me, velocity = velocity, len = len, exists = exists, minus = minus, pad = pad, Fx = Fx, L = L })
L.claps = DATA.more.clap({
	call = call, now = now, note = note, len = len, unit = unit, flat = flat, along = along, scale = scale, minus = minus, clamp = clamp, dot = dot, cross = cross, ray = ray,
	sound = sound, rumble = rumble, shake = shake, dust = dust, SOLID = SOLID, waterUnder = waterUnder, L = L, Fx = Fx, Hit = Hit, Tk = Tk, BTN = BTN, CFG = CFG,
})
L.panes = (function()
return function(E)
local call, now, log, J, ray = E.call, E.now, E.log, E.J, E.ray
local along, minus, len, unit, cross = E.along, E.minus, E.len, E.unit, E.cross
local CFG, Fx = E.CFG, E.Fx
local GLASS, PEOPLE = 1 + 16, 4 + 8
local X = { deaf = {}, kinds = {}, n = 0, told = 0 }

local function key(p) return string.format("%.0f %.0f %.0f", p[1] / 1.5, p[2] / 1.5, p[3] / 1.5) end
local function pane(a, b)
	local q, n, far, e = ray(a, b, GLASS, nil, 4)
	if not q or math.abs(n[3]) > 0.5 then return nil end
	local _, _, beyond = ray(a, b, GLASS, nil, 7)
	if beyond and beyond < far + 0.12 then return nil end
	return q, n, e and tostring(call("ENTITY::GET_ENTITY_MODEL", "h->u64", e)) or nil
end
X.pane = pane
local function shot(q, dir)
	local a, b = along(q, dir, -0.5), along(q, dir, 0.4)
	call("MISC::SHOOT_SINGLE_BULLET_BETWEEN_COORDS", "v3,v3,i32,b,u32,h,b,f32,b->", a[1], a[2], a[3], b[1], b[2], b[3], 4, true, J("WEAPON_PISTOL"), E.me(), false, 500, true)
end
local function one(o, way)
	if o.left <= 0 then return end
	local q, _, model = pane(o.at, along(o.at, way, o.reach))
	if not q then return end
	local k = key(q)
	if o.seen[k] or X.deaf[k] or model and (X.kinds[model] or 0) >= 2 then return end
	o.seen[k] = true
	local a = along(q, way, -0.3)
	if ray(a, along(q, way, 1.5), PEOPLE) then return end
	o.left = o.left - 1
	Fx.after(len(minus(q, o.at)) / (o.dir and CFG.clap_speed or 95), function()
		shot(q, way)
		Fx.after(0.15, function()
			if pane(along(q, way, -0.6), along(q, way, 0.6)) then
				if model then X.kinds[model] = (X.kinds[model] or 0) + 1 end
				X.n = X.n + 1
				if X.n > 300 then X.deaf, X.n = {}, 0 end
				X.deaf[k] = true
			else
				if model then X.kinds[model] = 0 end
				o.broke = o.broke + 1
			end
			if o.told then return end
			o.told = true
			Fx.after(0.3, function()
				X.told = X.told + 1
				if X.told <= 60 then log(string.format("panes: %d of %d broke, %.0f m around %s", o.broke, o.most - o.left, o.reach, o.name)) end
			end)
		end)
	end)
end
X.hit = function(at, dir, reach, count, clap)
	local most = math.min(count or CFG.panes, CFG.panes * (clap and 2 or 1))
	if most <= 0 or reach < 1 or now() - (X.t or -9) < 0.12 then return end
	X.t = now()
	local o = { at = { at[1], at[2], at[3] }, reach = math.min(reach, 40), left = most, most = most, broke = 0, dir = clap, seen = {}, name = dir and "one way" or "all round" }
	local turn, d = math.random() * 6.28, dir and unit(dir)
	local x = d and unit(cross(d, math.abs(d[3]) > 0.9 and { 1, 0, 0 } or { 0, 0, 1 }), { 1, 0, 0 })
	local y = d and cross(x, d)
	for i = 0, 5 do
		local way
		local a = turn + i * 1.0472
		if d then way = i == 0 and d or unit(along(along(d, x, 0.42 * math.cos(a)), y, 0.2 * math.sin(a)))
		else way = { math.cos(a), math.sin(a), 0 } end
		Fx.after(0.012 + 0.016 * math.floor(i / 2), function() one(o, way) end)
	end
end
return X
end
end)()({
	call = call, now = now, log = log, J = J, ray = ray, along = along, minus = minus, len = len, unit = unit, cross = cross, Fx = Fx, CFG = CFG, me = me,
})
L.combo = require("@/combo")({
	call = call, now = now, log = log, J = J, dot = dot, cross = cross, len = len, unit = unit, scale = scale, along = along, minus = minus, clamp = clamp, smooth = smooth,
	exists = exists, coords = coords, velocity = velocity, setCoords = setCoords, setRotation = setRotation, setVelocity = setVelocity, ray = ray, waterUnder = waterUnder, gravity = gravity, near = Near.list, take = takeEntity, act = act, BTN = BTN, SOLID = SOLID,
	dust = dust, sound = sound, rumble = rumble, shake = shake, rawPlay = rawPlay, CLIPS = CLIPS, L = L, Tk = Tk, Hit = Hit, Fx = Fx, Anim = Anim, CFG = CFG,
	me = me, H = H,
})
L.shield = require("@/shield")(E)
L.time = (function()
return function(E)
local call, now, log, L, Anim = E.call, E.now, E.log, E.L, E.Anim
local clamp, ease = E.clamp, E.ease
local X = { k = 1, wish = 1, on = false }
local BACK = 0.35

Anim.rate = 1
local function phase()
	local b = Anim.body
	local u = b and call("ENTITY::GET_ENTITY_ANIM_CURRENT_TIME", "h,u32,u32->f32", E.me(), b.c.dict, b.c.clip)
	return type(u) == "number" and u == u and u or nil
end
local function gauge(t)
	local b, g = Anim.body, X.look
	if not b or not b.c.loop or Anim.rate < 1.5 or t - b.t0 < 0.25 or (X.looks or 0) >= 6 then X.look = nil; return end
	if not g or g.b ~= b or g.rate ~= Anim.rate then X.look = { b = b, rate = Anim.rate, t = t, u = phase() }; return end
	if t - g.t < 0.12 then return end
	local u = phase()
	X.look = nil
	if not u or not g.u or u == g.u then return end
	local is = (u - g.u) % 1 * b.c.s / (t - g.t) / math.max(g.rate * X.k, 0.1)
	X.looks = (X.looks or 0) + 1
	if is < 0.6 then X.slack = (X.slack or 0) + 1 end
	log(string.format("check: the time, the world at %.2f, the clip %s goes at %.2f of the speed it was asked for%s", X.k, b.c.id, is, is < 0.6 and ": BAD" or ""))
	if X.slack == 2 then X.least = 0.55; log("check: the time, the game does not play the clips quicker: the world is not slowed down below 0.55") end
end
Anim.pace = function(k)
	local b, t = Anim.body, now()
	local gait = b and b.c.loop and Anim.gait or 1
	local want = gait / k
	local off = math.abs(want / Anim.rate - 1)
	if off < (want == 1 and 0.001 or 0.07) or t - (X.paceT or 0) < 0.1 and want ~= 1 then gauge(t); return end
	if b and t - b.t0 < math.min(b.mixed or 0.1, 0.15) and off < 0.5 and want ~= 1 then return end
	Anim.rate, X.paceT = want, t
	if not b or L.arms and L.arms.keeps() then return end
	local age = E.bodyAge() / b.c.s
	E.rawPlay(b.c, 0.06, b.c.loop and age % 1 or clamp(age, 0, 0.99))
	b.seen = t + 0.35
end

X.want = function(k) X.wish = math.min(X.wish, k) end
X.tick = function(dt)
	local to = math.max(X.wish, X.least or 0)
	X.wish = 1
	if to < X.k then X.k = X.k + (to - X.k) * ease(5, dt)
	else X.k = math.min(to, X.k + dt / BACK) end
	if X.k > 0.985 and to == 1 then X.k = 1 end
	if X.k < 1 or X.on then
		call("MISC::SET_TIME_SCALE", "f32->", clamp(X.k, 0.06, 1))
		X.on = X.k < 1
	end
	Anim.pace(X.k)
	Anim.gait = nil
	local b = Anim.body
	if b then b.t = b.t - (((X.slack or 0) < 2 and Anim.rate or 1) * X.k - 1) * dt end
end
X.off = function()
	X.k, X.wish = 1, 1
	if X.on then X.on = false; call("MISC::SET_TIME_SCALE", "f32->", 1) end
	Anim.pace(1)
end
return X
end
end)()(E)
L.trail = DATA.more.trail(E)
L.sprint = require("@/sprint")(E)
DATA.more.runway(E)
require("@/runview")(E)
L.impact = (function()
return function(E)
local L, CFG, Fx, Cam = E.L, E.CFG, E.Fx, E.Cam
local clamp, len, along, minus, dust, sound, shake, rumble = E.clamp, E.len, E.along, E.minus, E.dust, E.sound, E.shake, E.rumble
local C = CFG.fight
local X = {}
local WIND = { sand = "veh_air_downwash_sand", litter = "veh_air_downwash_dirt" }

X.ground = function(c, n, k, e)
	k = clamp(k * C.power, 0, 1.4)
	local g = Fx.marks.ground(c, n, E.SOLID)
	local floor, calm = n[3] > 0.6, L.combo.theirs(c, 14)
	Fx.crack(c, n, 1.1 + 0.9 * k, not floor)
	if floor then
		if g.hard then Fx.crater(c, 1.1 + 0.8 * k) end
		local reach = 11 + 13 * k
		local f = Fx.front({ c[1], c[2], c[3] + 1 }, reach, 0.4 + 0.6 * k, calm, nil, e, CFG.slam_lift)
		f.run = Fx.surge.go({ c = c, reach = reach, k = 0.5 + 0.5 * math.min(k, 1), g = g })
		L.combo.stamp(c, reach, f.run)
		Fx.blow(c, 2.2 + 1.4 * k, 0.9)
		for i = 0, 4 do
			local a = 1.257 * i + 0.4
			local name = g.litter and WIND.litter or g.soft and WIND.sand
			if name then Fx.source(name, { c[1] + math.cos(a) * 1.6, c[2] + math.sin(a) * 1.6, c[3] + 0.3 }, 2.2 + 1.6 * k, 0.5 + 0.4 * k)
			else
				for j = 1, 3 do Fx.after(0.04 * j, function() Fx.marks.dust({ c[1] + math.cos(a) * (0.8 + 0.9 * j), c[2] + math.sin(a) * (0.8 + 0.9 * j), c[3] + 0.35 * j }, (1.7 + 0.35 * j) * (0.8 + 0.5 * k), 0.75 - 0.12 * j, g) end) end
			end
		end
		for i = 1, 6 do Fx.after(0.03 * i, function() Fx.marks.dust({ c[1] + 0.35 * math.cos(i), c[2] + 0.35 * math.sin(i), c[3] + 0.5 * i }, (2.6 - 0.2 * i) * (0.7 + 0.5 * k), 0.8 - 0.07 * i, g) end) end
		Fx.bits(c, math.floor(8 + 9 * k), 3 + 1.5 * k, 3.6 + 1.6 * k, c[3])
		Fx.gust(18, 1.2 + k)
		if not calm then L.panes.hit({ c[1], c[2], c[3] + 1.6 }, nil, 8 + 9 * k, 4) end
	else
		Fx.bits(c, math.floor(6 + 6 * k), 2.8, 3, c[3] - 1)
		for i = 0, 2 do dust(along(c, n, 0.3 + 0.5 * i), 2.4 + 1.2 * k) end
		if not calm then L.panes.hit(along(c, n, 1.6), nil, 8 + 6 * k, 4) end
	end
	sound("body", 1, c)
	sound("landhard", 1, c)
	sound("hammer", 0.9 + 0.35 * k, c)
	Fx.after(0.05, function() sound("boom", 0.45 + 0.4 * k, c) end)
	Fx.after(0.1, function() sound("quake", 0.7 + 0.5 * k, c) end)
	Fx.after(0.4, function() sound("rubble", 0.9, c) end)
	local near = clamp(1.25 - len(minus(c, L.p)) / 80, 0.25, 1)
	shake((1.4 + 0.9 * k) * near)
	rumble(0.45, 1)
	Fx.after(0.45, function() rumble(0.5, 0.3 * near) end)
	Cam.dipv = (Cam.dipv or 0) - (4 + 3 * k) * near
	Cam.kick = math.max(Cam.kick or 0, (8 + 5 * k) * near)
	L.bend.pulse(-(0.14 + 0.08 * k) * near, 0.04, 0.5)
end
X.fist = function(c, dir, q)
	q = clamp(q * C.power, 0, 1.4)
	Fx.source("ent_amb_heathaze", along(c, dir, 0.6), 1.6 + 1.6 * q, 0.2 + 0.15 * q)
	for i = 0, 3 do
		Fx.after(0.018 * i, function() dust(along(c, dir, 0.5 + 0.9 * i * (1 + 0.5 * q)), (0.8 + 0.65 * i) * (1 + 0.5 * q), 1, 0.5 - 0.1 * i) end)
	end
	if q > 0.25 then Fx.surge.cone(Fx.surge.clock(9 + 16 * q, true), c, dir, 0.4 + 0.6 * math.min(q, 1)) end
	sound("clapair", 0.35 + 0.5 * q, c)
	if q > 0.3 then Fx.after(0.05, function() sound("boom", 0.3 + 0.5 * q, c) end) end
	L.bend.pulse(-0.06 - 0.08 * q, 0.02, 0.22 + 0.12 * q)
end
local function mist(p, size, alpha, r, g, b)
	E.call("GRAPHICS::USE_PARTICLE_FX_ASSET", "u32->", E.J("ent_core"))
	E.call("GRAPHICS::SET_PARTICLE_FX_NON_LOOPED_COLOUR", "f32,f32,f32->", r, g, b)
	E.call("GRAPHICS::SET_PARTICLE_FX_NON_LOOPED_ALPHA", "f32->", alpha)
	E.call("GRAPHICS::_TRIGGER_PARTICLE_FX_NON_LOOPED_AT_COORD", "u32,v3,v3,f32,b,b,b,b,i32->i32", E.J("ent_col_dust_gen"), p[1], p[2], p[3], 0, 0, 0, size * CFG.dust_size, false, false, false, true, 0)
end
X.sear = function(c, dir, k)
	mist({ c[1] + 0.05 * (math.random() - 0.5), c[2] + 0.05 * (math.random() - 0.5), c[3] + 0.08 + 0.1 * k }, 0.07 + 0.1 * k, 0.25 + 0.3 * k, 0.16, 0.13, 0.12)
	if k > 0.35 then mist(along(c, dir, 0.16 + 0.12 * k), 0.06 + 0.1 * k, 0.4 * k, 0.32, 0.02, 0.012) end
end
X.spit = function(c, dir) mist(along(c, dir, 0.1), 0.07, 0.6, 0.34, 0.02, 0.012); mist(along(c, dir, 0.26), 0.11, 0.3, 0.3, 0.02, 0.012) end
X.burst = function(c, dir)
	for i = 0, 5 do
		Fx.after(0.085 + 0.03 * i, function() local p = along(c, dir, 0.17 * i); mist({ p[1], p[2], p[3] + 0.03 * i }, 0.2 + 0.07 * i, 0.85 - 0.11 * i, 0.3, 0.015, 0.01) end)
	end
	for i, t in ipairs({ 0.24, 0.36, 0.5 }) do
		Fx.after(t, function() mist({ c[1], c[2], c[3] - 0.12 }, 0.12 - 0.02 * i, 0.6 - 0.12 * i, 0.3, 0.015, 0.01) end)
	end
	sound("burst", 1.1, c)
	sound("body", 1, c)
	shake(0.35)
	rumble(0.2, 0.7)
	Cam.kick = math.max(Cam.kick or 0, 3)
end
X.torn = function(c, dir, wet)
	if wet then
		for i = 0, 2 do Fx.after(0.05 * i, function() mist(along(c, dir, 0.05 * i), 0.12 + 0.05 * i, 0.7 - 0.2 * i, 0.3, 0.015, 0.01) end) end
		return
	end
	mist(along(c, dir, 0.05), 0.1, 0.6, 0.3, 0.015, 0.01)
	for i = 0, 5 do Fx.after(0.09 * i, function() mist({ c[1], c[2], c[3] + 0.05 + 0.07 * i }, 0.07 + 0.03 * i, 0.45 - 0.06 * i, 0.16, 0.13, 0.12) end) end
end
return X
end
end)()(E)
L.clinch = DATA.more.clinch(E)
L.fights = require("@/fight")(E)
;(function()
return function(E)
local CFG, L, call, J, me, wrap, now, clamp, yawOf, minus, len = E.CFG, E.L, E.call, E.J, E.me, E.wrap, E.now, E.clamp, E.yawOf, E.minus, E.len
local smooth, mix, ease, flat, scale, plus, along, dot = E.smooth, E.mix, E.ease, E.flat, E.scale, E.plus, E.along, E.dot

local C = CFG.fight
local X = L.fights
local function say(...) L.fights.say(...) end

local SIDE = math.rad(C.side)
local LOW = 0.29
local function looks(rx, rz) return { -math.sin(rz) * math.cos(rx), math.cos(rz) * math.cos(rx), math.sin(rx) } end
local function turned(name) return call("PAD::GET_CONTROL_NORMAL", "i32,u32->f32", 0, J(name)) or 0 end
local function handOver(yaw, pitch)
	local rel, a = call("CAMERA::GET_GAMEPLAY_CAM_RELATIVE_HEADING", "->f32"), call("ENTITY::GET_ENTITY_HEADING", "h->f32", me())
	local _, _, rz = call("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", 2)
	if not rel or not a or not rz then return end
	local fits_ = math.abs(wrap(rel - wrap(rz - a))) < 0.15
	if X.told ~= fits_ then X.told = fits_; say("the game's camera: relative %.2f, worked out %.2f, %s", rel, wrap(rz - a), fits_ and "turned with ours" or "left alone") end
	X.handT = now()
	if fits_ then call("CAMERA::_CUT_GAMEPLAY_CAM_TO_RELATIVE_HEADING_AND_PITCH", "f32,f32->", wrap(yaw - a), pitch) end
end
X.turned = function(n) return math.abs(turned(n)) end
X.handOver = handOver
X.unseen = function() X.w, X.cam, X.eye, X.open = 0, nil, nil, nil end
X.view = function(cam, p, rot, fov, dt)
	local o, t = L.fight or L.pin.o, now()
	X.w = clamp((X.w or 0) + (o and dt / 0.35 or -dt / 0.5), 0, 1)
	if X.w <= 0 or not L.on then X.w, X.cam, X.open = 0, nil, nil; return nil end
	local q = X.cam
	if o then
		local b = o.blow
		local line, d = yawOf(b and b.u > 0.3 and b.line or o.line), minus(o.p, L.p)
		local sep, waits, down = len(d), b and b.wait and o.n == 0, o.down ~= nil or o.dive ~= nil
		local far = smooth((sep - 5) / 16)
		if not q then
			local side = wrap(cam.rot[3] - line) >= 0 and 1 or -1
			q = { side = side, yaw = line + side * SIDE, pitch = 0.05, c = mix(L.p, o.p, 0.5), far = 3.8, rx = cam.rot[1], rz = cam.rot[3], freeT = 0 }
			X.cam = q
		end
		local dx, dz = wrap(cam.rot[1] - q.rx), wrap(cam.rot[3] - q.rz)
		if t > (X.handT or 0) + 0.12 and math.abs(turned("INPUT_LOOK_LR")) + math.abs(turned("INPUT_LOOK_UD")) > 0.08 then
			q.freeT = t + 1.2
			q.yaw, q.pitch = q.yaw + dz, clamp(q.pitch + dx, -1, 0.9)
		end
		if t > q.freeT then
			local off = SIDE * (1 - 0.66 * far)
			if math.abs(wrap(line + q.side * off - q.yaw)) > 1.9 then q.side = -q.side end
			q.yaw = q.yaw + wrap(line + q.side * off - q.yaw) * ease(2.6 + 3 * far, dt)
			local base = o.look or down and -0.2 or waits and 0.16 or o.n <= 1 and 0.05 or -0.1
			q.pitch = q.pitch + (clamp(base + 0.85 * math.atan2(d[3], len(flat(d)) + 3.5) * smooth((math.abs(d[3]) - 1.5) / 3), -1.1, 1.15) - q.pitch) * ease(9, dt)
		end
		local to = scale(d, 0.5 - 0.3 * smooth((sep - 3.5) / 5))
		local most = o.n == 1 and 1.3 or 2.2
		if len(to) > most then to = scale(to, most / len(to)) end
		local mid = plus(L.p, to)
		local lag = minus(mix(q.c, mid, ease(13, dt)), mid)
		if len(lag) > 1.3 then lag = scale(lag, 1.3 / len(lag)) end
		q.c = { mid[1] + lag[1], mid[2] + lag[2], mid[3] + lag[3] }
		q.far = q.far + ((waits and 2.9 or o.wide or clamp(3 + (o.n == 1 and 0.25 or 0.5) * sep, 3.3, o.n == 1 and 5.6 or 7) + (o.n == 1 and 1 or 0)) - q.far) * ease(o.n == 1 and 12 or 7, dt)
		q.handed = nil
	elseif not q then X.w = 0; return nil
	else
		q.c = mix(q.c, L.p, ease(8, dt))
		local lag = minus(q.c, L.p)
		if len(lag) > 2.2 then q.c = along(L.p, lag, math.max(2.2, math.min(len(lag), 1000) * math.exp(-10 * dt)) / len(lag)) end
		if not q.handed then q.handed = true; if not L.views.first then handOver(q.yaw, q.pitch) end end
	end
	q.rx, q.rz = cam.rot[1], cam.rot[3]
	local w = smooth(X.w)
	local rx, rz = rot[1] + wrap(q.pitch - rot[1]) * w, rot[3] + wrap(q.yaw - rot[3]) * w
	local d0 = len(minus(p, L.p))
	local rest = minus(p, along(L.p, looks(rot[1], rot[3]), -d0))
	local c = mix(L.p, { q.c[1], q.c[2], q.c[3] + 0.25 }, w)
	local f = looks(rx, rz)
	local s = along(along(c, f, -(d0 + (q.far - d0) * w)), rest, 1 - w)
	local d = minus(s, c)
	local far = len(d)
	local hit, _, l, thing = E.Hit.ray(c, along(s, d, 0.3 / far))
	if thing and o and thing == o.e then hit = nil end
	local open = hit and l and l < far + 0.3 and math.max(0.3, l - 0.3) / far or 1
	if thing and open < 1 then open = math.max(open, math.min(1.3 / far, 1)) end
	X.open = X.open or thing and 1 or open
	X.open = open < X.open and not thing and open or X.open + (open - X.open) * ease(open < X.open and 7 or 5, dt)
	s = along(c, d, X.open)
	local see, u = minus(L.p, s), { -math.sin(rx) * f[1] / math.max(math.cos(rx), 0.05), -math.sin(rx) * f[2] / math.max(math.cos(rx), 0.05), math.cos(rx) }
	rx = rx + math.min(math.atan2(dot(see, u), math.max(dot(see, f), 0.3)) + LOW, 0) * w
	return s, { rx, rot[2] * (1 - w), rz }, fov + 3 * w
end
end
end)()(E)
L.chase = require("@/chase")(E)
L.save = DATA.more.save(E)
L.singe = (function()
return function(E)
local L, Hit, CFG = E.L, E.Hit, E.CFG
local now, exists, coords = E.now, E.exists, E.coords
local along, minus, plus, len, dot, clamp, ease, cross, scale, wrap = E.along, E.minus, E.plus, E.len, E.dot, E.clamp, E.ease, E.cross, E.scale, E.wrap
local C = CFG.singe
local X = { a = 0, b = 0, stayT = -9 }

local function turned(v, n, w)
	local c, s = math.cos(w), math.sin(w)
	return along(along(scale(v, c), cross(n, v), s), n, dot(n, v) * (1 - c))
end
local function yaw(d) return math.atan2(-d[1], d[2]) end
local function pitch(d) return math.asin(clamp(d[3] / math.max(len(d), 1e-6), -1, 1)) end
local function calm(g) return C.on and not L.hero and not g.quick and not L.haul.o and not L.seize.o end

X.view = function(cam, me, g, dt)
	local t, y, p = now(), yaw(cam.f), pitch(cam.f)
	if X.g ~= g then X.g, X.a, X.b, X.y, X.p, X.stayT, X.gone = g, 0, 0, y, p, -9, nil end
	local dy, dp = wrap(y - X.y), p - X.p
	X.y, X.p = y, p
	if not calm(g) then
		local k = ease(5, dt)
		X.a, X.b = X.a - X.a * k, X.b - X.b * k
	elseif g.p then
		local d = minus(g.p, cam.p)
		local side, up = wrap(yaw(d) - y), pitch(d) - p
		local ho, vo = side + dy - X.a, up + dp - X.b
		local big = math.atan2(g.size or g.r or 1, math.max(len(d), 1))
		local busy = L.eyes.o ~= nil or g.windT ~= nil or g.go ~= nil
		local fast = math.abs(dy) / math.max(dt, 0.004)
		if fast > 0.05 then X.turnT = t end
		if fast >= C.quick and not busy then X.gone, X.stayT = true, -9 end
		if busy or math.abs(X.a) < 0.03 and t - (X.turnT or -9) > 0.3 then X.gone = nil end
		local wide = side * math.cos(p)
		if busy or not X.gone and math.sqrt(wide * wide + up * up) < math.min(0.7 * big, 0.6 * math.sqrt(ho * ho + vo * vo))
			or not X.gone and dy * side > 0 and fast > 0.05 and fast < C.quick and len(L.v) < C.slow then X.stayT = t end
		if t - X.stayT < C.still then X.a, X.b = X.a - dy, X.b - dp
		else
			local k = ease(3, dt)
			X.a, X.b = X.a - X.a * k, X.b - X.b * k
		end
		local past = busy and C.past + big or 0.7 * big
		if not busy and math.abs(X.a) > math.abs(ho) + past - 0.01 then X.gone, X.stayT = true, -9 end
		X.a = ho >= 0 and clamp(X.a, -ho - past, 0) or clamp(X.a, 0, -ho + past)
		local more = 0.14 * clamp(math.abs(X.a) / 0.17, 0, 1)
		X.b = clamp(X.b, math.min(0, -vo) - more, math.max(0, -vo) + more)
	end
	if math.abs(X.a) < 1e-4 and math.abs(X.b) < 1e-4 then return cam end
	local v = table.clone(cam)
	local r = turned(cam.r, { 0, 0, 1 }, X.a)
	local function to(q) return turned(turned(q, { 0, 0, 1 }, X.a), r, X.b) end
	v.f, v.u, v.r, v.p = to(cam.f), to(cam.u), r, plus(me, to(minus(cam.p, me)))
	return v
end
X.has = function(e)
	local g = E.H()
	if not e or not g or not calm(g) then return false end
	for _, m in ipairs(g.list) do if m.e == e then return not m.gone and m.phase == "hold" end end
	return false
end
X.meets = function(a, f)
	local g = E.H()
	if not g or not calm(g) then return nil end
	for _, m in ipairs(g.list) do
		local c = m.kind == "ped" and X.has(m.e) and coords(m.e)
		if c then
			local d = minus(c, a)
			local z = dot(d, f)
			if z > 0.5 and len(minus(d, scale(f, z))) < 0.4 then return m.e, along(a, f, z - 0.15), z end
		end
	end
	return nil
end
X.keeps = function()
	local g, t = E.H(), now()
	if not g then X.g = nil end
	if t < (X.keepT or 0) then return end
	X.keepT = t + 0.1
	for e, h in pairs(L.eyes.heat) do
		if h.held and not Hit.mine[e] then
			h.held = nil
			if exists(e) and h.s > 0.3 then L.eyes.ignite(e, 25) end
		end
	end
	if not g then return end
	for _, m in ipairs(g.list) do
		local h = L.eyes.heat[m.e]
		if h and h.held and m.kind == "car" and exists(m.e) then Hit.spare(m.e, 1.5) end
	end
end
return X
end
end)()(E)
L.piece = require("@/piece")(E)
L.sever = (function()
return function(E)
local log, Hit, now, mix, exists, sound, L = E.log, E.Hit, E.now, E.mix, E.exists, E.sound, E.L
local coords, plus, minus = E.coords, E.plus, E.minus
local C = E.CFG.sever
local X = { gone = {}, asks = {}, later = {}, told = {}, id = 0, tries = 0, n = 0, said = 0 }
local PART = { ["the left forearm"] = 4, ["the left arm"] = 5, ["the right forearm"] = 7, ["the right arm"] = 8, ["the left shin"] = 10, ["the left leg"] = 11, ["the right shin"] = 13, ["the right leg"] = 14 }
local function say(...) X.said = X.said + 1; if X.said <= 40 then log("check: a limb, " .. string.format(...)) end end

local WITH = { ["the left arm"] = "the left forearm", ["the right arm"] = "the right forearm", ["the left leg"] = "the left shin", ["the right leg"] = "the right shin" }
local function gone(e, name) return X.gone[e] ~= nil and X.gone[e][name] == true end
local function ask(o)
	if o.piece then
		local q, at = L.piece.points(o.e, o.name), coords(o.e)
		if q and at then o.points, o.was, o.rel = q, at, minus(mix(q[1], q[2], 0.2), at) end
	end
	X.id = X.id + 1
	o.id, o.t = X.id, now()
	X.asks[X.id] = o
	local ok, why = pcall(vise.events.emit, "control_powers.limb", { id = o.id, e = o.hex or "", part = o.part, x = o.push and o.push[1] or 0, y = o.push and o.push[2] or 0, z = o.push and o.push[3] or 0,
		sx = o.spin and o.spin[1] or 0, sy = o.spin and o.spin[2] or 0, sz = o.spin and o.spin[3] or 0,
		clean = o.how == "beam" and C.clean and 1 or 0 })
	if not ok then X.asks[o.id], X.ready = nil, false; if o.piece then L.piece.drop(o.piece); o.piece = nil end; if o.after then o.after(false) end; say("the module cannot be asked: %s", tostring(why)) end
end
local function done(p)
	local o = type(p) == "table" and X.asks[p.id]
	if not o then return end
	X.asks[p.id] = nil
	if o.part == 0 then
		X.ready = p.ok == true
		say(X.ready and "the module is there: arms and legs can come off" or "the module is there, but not for this game: %s", tostring(p.why))
		return
	end
	if p.ok ~= true and p.why == "refused" and o.tries < 8 and exists(o.e) then
		o.next = now() + 0.2
		X.later[#X.later + 1] = o
		return
	end
	if o.after then o.after(p.ok == true) end
	local piece = o.piece
	o.piece = nil
	if piece then
		local c = coords(o.e)
		if p.ok == true and c and o.points then
			local by, q = minus(c, o.was), {}
			for i, x in ipairs(o.points) do q[i] = plus(x, by) end
			L.piece.falls(piece, q, plus(E.velocity(o.e) or { 0, 0, 0 }, o.push), o.spin)
		else L.piece.drop(piece) end
	end
	if p.ok ~= true then
		say("%s stays on: %s", o.name, tostring(p.why))
		if string.find(tostring(p.why), "fault", 1, true) then X.ready = false end
		return
	end
	X.n = X.n + 1
	X.gone[o.e] = X.gone[o.e] or {}
	X.gone[o.e][o.name] = true
	if WITH[o.name] then X.gone[o.e][WITH[o.name]] = true end
	say("%s is off (%s, try %d), %d so far", o.name, o.how, o.tries, X.n)
	local c = coords(o.e)
	if c then o.at = plus(c, o.rel) end
	L.impact.torn(o.at, o.dir or { 0, 0, 1 }, o.how == "crush")
	sound("burst", 0.6, o.at)
	if o.how == "beam" then sound("cool", 0.9, o.at) else sound("crunch", 0.9, o.at) end
	E.rumble(0.12, 0.3)
end
pcall(function() vise.events.on("control_powers.limb.done", function(p) X.told[#X.told + 1] = p end) end)

X.off = function(e, a, b, name, dir, how, after)
	local part = PART[name]
	if not C.on or not X.ready or not part or type(e) ~= "string" or #e ~= 16 or not exists(e) or E.call("PED::IS_PED_HUMAN", "h->b", e) ~= true or not Hit.street(e) then return false end
	local hex = string.gsub(e, ".", function(c) return string.format("%02x", string.byte(c)) end)
	if #hex ~= 32 then return false end
	local at, c = mix(a, b, 0.2), coords(e)
	local out = c and minus(at, c) or { 0, 0, 0 }
	local w = E.unit({ out[1] + 0.3 * (dir and dir[1] or 0), out[2] + 0.3 * (dir and dir[2] or 0), 0 }, { 1, 0, 0 })
	local v = how == "crush" and C.throw_crush or C.throw_beam
	local turn = math.min(3, 0.3 + 0.6 * v)
	local o = { e = e, hex = hex, part = part, name = name, at = at, rel = c and minus(at, c) or { 0, 0, 0 }, dir = dir, how = how or "beam", after = after, tries = 1, push = { w[1] * v, w[2] * v, 0.2 + 0.25 * v }, spin = { -w[2] * turn, w[1] * turn, 0.25 * turn } }
	local function go(piece)
		if not exists(e) then if piece then L.piece.drop(piece) end if after then after(false) end return end
		if gone(e, name) then if piece then L.piece.drop(piece) end if after then after(true) end return end
		if piece and WITH[name] and gone(e, WITH[name]) then L.piece.drop(piece); piece = nil end
		o.piece = piece
		ask(o)
	end
	if WITH[name] and gone(e, WITH[name]) or not L.piece.takes(o, go) then go(nil) end
	return true
end
X.tick = function()
	local t = now()
	if X.ready == nil and X.tries < 8 and t > (X.askT or 0) then
		X.askT, X.tries = t + 4, X.tries + 1
		ask({ part = 0 })
		if X.tries == 8 then say("no module answers: arms and legs stay on") end
	end
	local told = X.told
	if #told > 0 then X.told = {}; for _, p in ipairs(told) do done(p) end end
	for i = #X.later, 1, -1 do
		local o = X.later[i]
		if t > o.next then table.remove(X.later, i); o.tries = o.tries + 1; ask(o) end
	end
	for id, o in pairs(X.asks) do if t - o.t > 3 then X.asks[id] = nil; if o.piece then L.piece.drop(o.piece) end; if o.after then o.after(false) end end end
end
X.stop = function()
	X.asks, X.later, X.told = {}, {}, {}
	for e in pairs(X.gone) do if not exists(e) then X.gone[e] = nil end end
	L.piece.stop()
end
return X
end
end)()(E)
L.glare = (function()
return function(E)
local L, Tk, Anim, Cam, CLIPS = E.L, E.Tk, E.Anim, E.Cam, E.CLIPS
local call, now, log, J, act, exists = E.call, E.now, E.log, E.J, E.act, E.exists
local clamp, smooth, along, minus, plus = E.clamp, E.smooth, E.along, E.minus, E.plus
local rumble = E.rumble
local C = E.CFG.seize
local OPEN, SLOW = 0.55, 0.24
local X = { said = 0 }
local HEAD = E.boneTag("SKEL_Head")
local function say(...) X.said = X.said + 1; if X.said <= 40 then log("check: the look into a face, " .. string.format(...)) end end
local function yes(name, e) return call(name, "h->b", e) == true end
local function ready() local c = Anim.of("gburn"); return c and c.ready and CLIPS.kburn and CLIPS.kburn.ready and CLIPS.kburn_f.ready end

X.begins = function(o)
	if o.glare or not ready() or not o.m.hung then return end
	o.glare = { t0 = now(), n = 0 }
	act("gburn", 0.12, nil, true)
	Tk.play(o.m.hung, "kburn", 0.12)
end
X.lost = function(o)
	local g = o and o.glare
	if not g or g.goneT then return end
	say("let go of after %.2f s%s", now() - g.t0, X.lit(o) and ", the beam was there" or "")
	o.glare, o.heat, X.eased = nil, nil, now()
	if o.m.hung and not o.save and exists(o.m.e) then Tk.play(o.m.hung, "neck1", 0.3) end
end
X.lit = function(o) return o and o.glare ~= nil and now() - o.glare.t0 >= C.charge end
X.face = function(o)
	local g = o.glare
	if g and g.goneT then return g.off and plus(L.p, g.off) or nil end
	local x, y, z = call("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", o.m.e, HEAD, 0.05, 0.1, 0)
	local p = x and { x, y, z } or nil
	if g and p then g.off = minus(p, L.p) end
	return p
end
X.k = function(o)
	local g = o and o.glare
	return g and clamp((now() - g.t0 - C.charge) / C.burst, 0, 1) or 0
end
X.burns = function(o, p, dir, guards)
	local g, t, k, e = o.glare, now(), X.k(o), o.m.e
	if not g.goneT and t > (g.nextT or 0) then
		g.nextT, g.n = t + 0.11, g.n + 1
		L.impact.sear(p, dir, k)
		rumble(0.13, 0.25 + 0.55 * k)
		if g.n == 2 or g.n == 5 then Tk.cry(e) end
		if g.n == 4 then call("PED::APPLY_PED_DAMAGE_PACK", "h,u32,f32,f32->", e, J("BigHitByVehicle"), 0, 1) end
	end
	if k >= 1 and not g.goneT then
		guards(o, false)
		g.goneT, X.burntT = t, t
		L.eyes.behead(e, p)
		L.impact.burst(p, dir)
		L.crowd.event("kill", o.m.p, nil, e)
		L.move.push("glare", along(L.v, dir, -2))
	end
	return g.goneT ~= nil and t > g.goneT + 0.1
end
X.keeps = function(o, t)
	local g, h = o.glare, o.m.hung
	if not h or not h.c or string.sub(h.c.id, 1, 5) ~= "kburn" or t < (h.seen or 0) then return end
	h.seen = t + 0.05
	if call("ENTITY::IS_ENTITY_PLAYING_ANIM", "h,u32,u32,i32->b", h.e, h.c.dict, h.c.clip, 3) == true then return end
	g.miss = (g.miss or 0) + 1
	if g.miss == 2 and not yes("ENTITY::IS_ENTITY_DEAD", h.e) then call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h,b,b->", h.e, false, false) end
	if g.miss < 5 then E.rawPlay(h.c, 0.06, clamp((t - g.t0) / h.c.s, 0, 0.95), h.e); h.seen = t + 0.12 end
end
X.holds = function(o, t)
	local g = o.glare
	if not g then return nil end
	if not g.goneT then
		if t - g.t0 > C.charge + C.burst + 0.5 then X.lost(o); return nil end
		return X.lit(o) and "burns" or nil
	end
	if t < g.goneT + SLOW and C.slow < 1 then L.time.want(C.slow) end
	if L.hero or t >= g.goneT + OPEN or (g.miss or 0) >= 4 then
		say("%.2f s from the press to the open hand, the head after %.2f; dead for the game: %s, their clip was pushed out %d times%s", t - g.t0, g.goneT - g.t0, tostring(yes("ENTITY::IS_ENTITY_DEAD", o.m.e)), g.miss or 0, (g.miss or 0) >= 4 and ": let go early" or "")
		return "open"
	end
	return "burns"
end
X.view = function(o, t)
	local g = o.glare
	if not g then return end
	local q = smooth(clamp((t - g.t0) / C.charge, 0, 1))
	Cam.want, Cam.scene = math.max(Cam.want or 0, g.goneT and 0.5 or 0.25 + 0.65 * q), g.goneT and 0.6 or q
end
return X
end
end)()(E)
L.seize = require("@/seize")(E)
L.haul = require("@/haul")(E)
L.deep = DATA.more.deep(E)
L.bubbles = (function()
return function(E)
local L, CFG = E.L, E.CFG
local call, now, log = E.call, E.now, E.log
local clamp, smooth, len, along, minus, dot = E.clamp, E.smooth, E.len, E.along, E.minus, E.dot
local C = CFG.deep
local X = { list = {}, owe = 0, tries = 0, waitT = 0 }
local N, SPRITE, SIG = 48, "0x9F47B86CD5A28148", "u64,u32,f32,f32,f32,f32,f32,i32,i32,i32,i32,f32,f32,f32,f32->"

local function pixel(x, y)
	local d = math.sqrt(x * x + y * y)
	if d >= 0.98 then return 0 end
	local rim = smooth(clamp((d - 0.62) / 0.24, 0, 1)) * (1 - smooth(clamp((d - 0.86) / 0.12, 0, 1)))
	local lit = 0.55 - 0.45 * y
	local gx, gy = x + 0.34, y + 0.38
	local glint = clamp(1 - math.sqrt(gx * gx + gy * gy) / 0.2, 0, 1)
	return clamp(0.05 + 0.75 * rim * lit + 0.9 * smooth(glint), 0, 1)
end
local function picture()
	if X.pic or X.tries >= 4 or now() < X.waitT then return end
	local o = X.job
	if not o then o = { i = 0, b = buffer.create(N * N * 4) }; X.job = o end
	local last = math.min(o.i + 192, N * N) - 1
	for i = o.i, last do
		local a = pixel((i % N + 0.5) / N * 2 - 1, (math.floor(i / N) + 0.5) / N * 2 - 1)
		buffer.writeu8(o.b, i * 4, 226); buffer.writeu8(o.b, i * 4 + 1, 240); buffer.writeu8(o.b, i * 4 + 2, 246)
		buffer.writeu8(o.b, i * 4 + 3, math.floor(a * 255 + 0.5))
	end
	o.i = last + 1
	if o.i < N * N then return end
	X.job = nil
	local ok, k, why = pcall(vise.gameui.picture_rgba, "cpw_bubble", N, N, o.b)
	if ok and type(k) == "string" then X.pic = { key = k, hash = vise.joaat("cpw_bubble") }; log("check: under water, the picture of a bubble is there")
	else X.tries, X.waitT = X.tries + 1, now() + 3; if X.tries == 4 then log("check: under water, no picture of a bubble: " .. tostring(ok and why or k)) end end
end
local function born(s)
	local side = math.random() < 0.5
	local from = L.bone(math.random() < 0.72 and (side and "SKEL_L_Foot" or "SKEL_R_Foot") or (side and "SKEL_L_Hand" or "SKEL_R_Hand")) or L.p
	local function r(k) return (math.random() - 0.5) * k end
	local hip = L.bone("SKEL_Pelvis")
	if hip then from = along(L.p, minus(from, hip), 1) end
	local back = math.random() * 0.016
	local p = along({ from[1] + r(0.14), from[2] + r(0.14), from[3] + r(0.14) }, L.v, -back)
	X.list[#X.list + 1] = { p = p, v = { L.v[1] * 0.88 + r(1.2 + 0.05 * s), L.v[2] * 0.88 + r(1.2 + 0.05 * s), L.v[3] * 0.88 + r(1.2 + 0.05 * s) }, t = now(), s = 0.7 + 0.9 * math.random(),
		r = 0.006 + 0.020 * math.random() ^ 2.2, up = 0.3 + 0.35 * math.random(), w = math.random() * 6.28 }
end
X.off = function() table.clear(X.list); X.owe = 0 end
X.draw = function(cam, dt)
	local on = L.deep.on and not L.fight
	if on then picture() else X.off() end
	local top = L.p[3] + (L.deep.d or 0)
	local deep = on and math.max(L.deep.d or 0, 0) or 0
	X.dark = (X.dark or 0) + ((1 - math.exp(-deep / 9)) - (X.dark or 0)) * E.ease(2, dt)
	local power = C.light * X.dark * clamp((deep - 1) / 3, 0, 1)
	if on and power > 0.05 then
		local at = along(along(L.p, cam.f, -2.2), cam.u, 0.9)
		at[3] = math.min(at[3], top - 0.3)
		call("GRAPHICS::DRAW_LIGHT_WITH_RANGE", "v3,i32,i32,i32,f32,f32->", at[1], at[2], at[3], 120, 190, 205, 7, power)
	end
	if not X.pic or not on then return end
	if L.eyes.lens then L.eyes.lens(cam, dt) end
	local t, s = now(), len(L.v)
	if C.bubbles > 0 then
		X.owe = math.min(X.owe + dt * C.bubbles * (5 + 3.2 * s), 14)
		while X.owe >= 1 and #X.list < 90 do X.owe = X.owe - 1; born(s) end
	end
	local eyes = L.eyes or {}
	local aspect = eyes.aspect or 16 / 9
	local ty = math.tan(math.rad(clamp(cam.fov, 5, 130)) / 2)
	local shine = 1 - 0.8 * (X.dark or 0)
	local tx, ky = ty * aspect * (eyes.kx or 1), ty * (eyes.ky or 1)
	local drag = math.exp(-3.2 * dt)
	for i = #X.list, 1, -1 do
		local o = X.list[i]
		local u = (t - o.t) / o.s
		if u >= 1 or o.gone or o.p[3] > top - 0.05 then X.list[i] = X.list[#X.list]; X.list[#X.list] = nil
		else
			o.v = { o.v[1] * drag, o.v[2] * drag, o.up + (o.v[3] - o.up) * drag }
			o.p = along(o.p, o.v, dt)
			local q = { o.p[1] + 0.02 * math.sin(9 * t + o.w), o.p[2] + 0.02 * math.cos(8 * t + o.w), o.p[3] }
			local d = minus(q, cam.p)
			local z = dot(d, cam.f)
			if z < 0.7 then o.gone = true end
			if z > 0.7 and z < 25 and cam.p[3] < top then
				local x, y = 0.5 * dot(d, cam.r) / (z * tx), -0.5 * dot(d, cam.u) / (z * ky)
				local h = o.r * (1 + 0.5 * u) / (z * ky)
				if math.abs(x) < 0.52 and math.abs(y) < 0.52 and h > 0.0012 then
					local a = 0.62 * clamp((t - o.t) / 0.02, 0, 1) * (1 - smooth(clamp((u - 0.6) / 0.4, 0, 1))) * clamp((z - 0.7) / 1.2, 0, 1) * math.exp(-z / 14)
					local wob = 1 + 0.12 * math.sin(14 * t + o.w)
					call(SPRITE, SIG, X.pic.key, X.pic.hash, 0.5 + x, 0.5 + y, h * wob / aspect, h / wob, 0, math.floor(255 * shine), math.floor(255 * shine), math.floor(255 * shine), math.floor(clamp(a, 0, 1) * 255 + 0.5), 0, 0, 1, 1)
				end
			end
		end
	end
end
return X
end
end)()(E)
L.faith = DATA.more.faith(E)
L.board = require("@/board")(E)
L.dip = (function()
return function(E)
local L, CFG, Fx, Cam = E.L, E.CFG, E.Fx, E.Cam
local now, log, clamp, len, flat, unit, along, dust, sound, loopStart, loopStop, rumble, shake = E.now, E.log, E.clamp, E.len, E.flat, E.unit, E.along, E.dust, E.sound, E.loopStart, E.loopStop, E.rumble, E.shake
local C = CFG.dip
local X = { on = false, k = 0, said = 0 }

local function over(why)
	if X.hiss then loopStop(X.hiss); X.hiss = nil end
	if X.t0 and X.said < 20 then X.said = X.said + 1; log(string.format("check: in the water by the hand, %.1f s, %d sprays, the hand %.2f m off the water on the average, %s", now() - X.t0, X.n, X.sum / math.max(X.many, 1), why)) end
	X.on, X.t0 = false, nil
end
X.asks = function(h, ahead, aside)
	local g = L.seize.o
	local able = g and g.at == "hold" and not g.save and not g.windT and not g.outT and C.from > 0 and L.water and L.water < L.ground - 0.8 and L.water < C.from * (X.on and 1.3 or 1)
		and h.speed > C.slow and not h.rear and h.dir[3] > -0.45 and not (h.wall or h.strike or h.facade or L.flare)
	local wants = able and (X.on and ahead < -0.3 and -ahead > 0.8 * aside or ahead < -0.45 and -ahead > aside)
	if not wants then
		if X.on then over(able and "the stick is somewhere else" or "out of reach") end
		return false
	end
	if not X.on then X.on, X.t0, X.n, X.sum, X.many, X.wetT = true, now(), 0, 0, 0, 0 end
	return true
end
X.steers = function(h, dt)
	if not X.on or L.seize.o == nil or not L.water then return end
	local hand = L.seize.o.d and L.seize.o.d[3] or -0.35
	local top = L.p[3] - 1 - L.water
	local want = math.max(top - hand - C.deep, top + 0.36)
	X.off_ = want - L.p[3]
	L.move.rise("dip", clamp(X.off_ * 9, -math.max(16, 0.25 * h.speed), 14))
	local f = unit(flat(h.dir), L.f)
	h.dir = unit({ f[1], f[2], clamp(L.v[3] / math.max(h.speed, 1), -0.2, 0.1) })
	h.plunge, L.floorZ = false, nil
end
X.tick = function(m, dt)
	if X.on and not L.hero then over("no fast flight any more") end
	local top = L.water and L.p[3] - 1 - L.water
	local wet = X.on and top and m.p[3] - top < 0.55
	X.k = clamp(X.k + (wet and dt / 0.12 or -dt / 0.2), 0, 1)
	if not wet then
		if X.hiss then X.hiss.level = 0.9 * X.k end
		return
	end
	local t, v = now(), len(flat(L.v))
	local way = unit(flat(L.v), L.f)
	local q = clamp(v / 150, 0.25, 1)
	local c = { m.p[1], m.p[2], top }
	X.sum, X.many = X.sum + math.abs(X.off_ or 0), X.many + 1
	if not X.hiss then
		X.hiss = loopStart("spray", 1)
		sound("splash", 1, c)
		sound("plunge", 0.4 + 0.4 * q, c)
		Fx.source("exp_grd_fire_hydrant_jet_mist", c, 1 + q, 0.4)
		shake(0.35)
		Cam.kick = math.max(Cam.kick or 0, 3)
	end
	X.hiss.level, X.hiss.at = 0.5 + 0.5 * q, c
	rumble(0.06, 0.25 + 0.35 * q)
	if t < X.wetT then return end
	X.wetT, X.n = t + 0.045, X.n + 1
	local s = X.n % 2 == 0 and 1 or -1
	local at = along(along(c, way, -0.4), { way[2], -way[1], 0 }, s * (0.25 + 0.25 * math.random()))
	local size = C.spray * (0.45 + 0.6 * q) * (0.75 + 0.5 * math.random())
	Fx.source("exp_grd_fire_hydrant_jet_mist", at, size, 0.22 + 0.12 * math.random())
	dust(along(at, { 0, 0, 1 }, 0.3), 0.9 + 1.1 * q, 1, 0.35)
	if X.n % 9 == 0 then sound("splash", 0.35 + 0.35 * q, c); shake(0.12 + 0.12 * q) end
end
X.off = function(why) if X.on then over(why or "let go") end X.k = 0; if X.hiss then loopStop(X.hiss); X.hiss = nil end end
return X
end
end)()(E)
L.pin = require("@/pin")(E)
L.pass = (function()
return function(E)
local L, CFG, Anim, Fx, Cam, Hit = E.L, E.CFG, E.Anim, E.Fx, E.Cam, E.Hit
local now, log, call, me, J, pad, key = E.now, E.log, E.call, E.me, E.J, E.pad, E.key
local clamp, smooth, ease, len, unit, scale, along, plus, minus, mix, dot, flat = E.clamp, E.smooth, E.ease, E.len, E.unit, E.scale, E.along, E.plus, E.minus, E.mix, E.dot, E.flat
local coords, exists, velocity = E.coords, E.exists, E.velocity
local BTN = E.BTN
local act, bodyBusy, sound, rumble, shake, dust = E.act, E.bodyBusy, E.sound, E.rumble, E.shake, E.dust
local C = CFG.fight
local X = { said = 0 }
local HIT = 0.2
local WOMAN, MAN = { 0.012, 0.179, 1.056 }, { 0.035, 0.232, 1.044 }
local SLOW = 75

local function say(...) X.said = X.said + 1; if X.said <= 40 then log("check: fight, in passing, " .. string.format(...)) end end
X.off = function() if X.o then Hit.mine[X.o.e] = nil end X.o = nil end
X.ask = function(casting)
	local h, t = L.hero, now()
	local x = pad("X") or key("F")
	if x and not X.x and L.has then BTN.no() end
	X.x = x
	local raw = x and not BTN.hands(not E.H())
	local hit = raw and not X.raw
	if hit and L.turns.spins() then return end
	X.raw = raw
	if hit and casting and L.fights.waits() then X.askT = t end
	if X.askT and t - X.askT > CFG.seize.early then X.askT = nil end
	if X.askT and not casting then hit, X.askT = true, nil end
	if not hit or X.o or not h or casting or C.pass <= 0 or t < h.burst + 0.15 or h.strike or h.wall or h.facade or L.flare or L.has or L.eyes.o or BTN.gun or L.arms.wheel
		or not L.rights.may("fight") or not Anim.of("hpunch").ready then return end
	L.fights.raw = true
	local far = clamp(0.9 * h.speed, 16, C.pass)
	local e = L.fights.find(L.p, h.dir, far, 0.978)
	local p = e and coords(e)
	if not p then return end
	local d, last = len(minus(p, L.p)), math.min(h.speed, SLOW)
	local s = clamp(2 * d / (h.speed + last), HIT + 0.02, 0.9)
	X.o = { e = e, p = p, t0 = t, hitT = t + s, s = s, v0 = h.speed, was = h.dir }
	h.runs, h.dipT = nil, nil
	Hit.mine[e] = true
	sound("whoosh", 0.7, L.p)
	rumble(0.06, 0.25)
end
local function lands(o, h, gap)
	local t = now()
	o.hit = t
	Hit.mine[o.e] = nil
	if gap > 0.6 or not exists(o.e) then say("missed by %.1f m", gap); X.o = nil; return end
	Hit.seen[o.e] = t + 0.8
	local dir = unit(flat(L.v), L.f)
	h.dir = unit({ dir[1], dir[2], math.max(unit(L.v)[3], 0.04) })
	h.w, L.floorZ = { 0, 0, 0 }, nil
	local fast = clamp(o.v0 + 28, 70, 150)
	local away = along(scale(dir, fast), { 0, 0, 1 }, 0.16 * fast)
	call("PED::APPLY_DAMAGE_TO_PED", "h,i32,i32,h,b,u32->", o.e, 3 * C.hurt, 0, me(), false, J("WEAPON_UNARMED"))
	L.stop = t + 0.06
	Fx.after(0.03, function() L.skin.blow("in passing", o.e, "SKEL_R_Hand", "SKEL_Spine3", 0.35) end)
	L.fights.throws(o.e, o.p, away, 0.06)
	local c = along(o.p, dir, -0.3)
	local k = clamp(o.v0 / 200, 0.3, 1)
	sound("body", 1, c)
	sound("hammer", 0.5 + 0.5 * k, c)
	Fx.after(0.12, function() sound("quake", 0.3 + 0.4 * k, c) end)
	for i = 0, 2 do dust(along(c, dir, 0.9 * i), 0.8 + 0.5 * i, 1, 0.42 - 0.08 * i) end
	shake(0.6 + 0.5 * k)
	rumble(0.22, 0.9)
	Cam.kick = math.max(Cam.kick or 0, 8)
	L.bend.pulse(-0.1, 0.03, 0.25)
	L.crowd.event("fight", o.p, nil, o.e)
	say("at %.0f m/s (was %.0f), %.2f m off, they go %.0f m/s, the course bent by %.0f degrees", len(L.v), o.v0, gap, fast, math.deg(math.acos(clamp(dot(o.was, unit(L.v)), -1, 1))))
end
X.tick = function(dt)
	local o, h, t = X.o, L.hero, now()
	if not o then return false end
	if not h or h.wall or h.strike or L.flare or not exists(o.e) then X.off(); return false end
	if o.hit then
		local u = (t - o.hit) / 0.5
		h.speed = math.max(h.speed, o.v1 + (o.v0 - o.v1) * smooth(u))
		if u >= 1 then X.o = nil end
		return false
	end
	o.p = coords(o.e) or o.p
	local left = o.hitT - t
	local dir = unit(flat(minus(o.p, L.p)), L.f)
	local a, AT = L.a[1], Anim.woman == false and MAN or WOMAN
	local ahead, up = AT[2] * math.cos(a) + AT[3] * math.sin(a), AT[3] * math.cos(a) - AT[2] * math.sin(a)
	local breast = L.skin.bone(o.e, "SKEL_Spine3")
	if not breast or len(minus(breast, o.p)) > 1 then breast = { o.p[1], o.p[2], o.p[3] + 0.28 } end
	local goal = plus(along(breast, velocity(o.e) or { 0, 0, 0 }, math.max(left, 0)), { -dir[1] * (ahead + 0.2) - dir[2] * AT[1], -dir[2] * (ahead + 0.2) + dir[1] * AT[1], -up })
	local gap = minus(goal, L.p)
	if left <= 0.001 or len(gap) < 0.05 then o.v1 = math.min(o.v0, SLOW); h.speed = o.v1; lands(o, h, len(gap)); if not X.o then h.speed = o.v0 end; return false end
	local want = scale(gap, 1 / math.max(left, dt))
	if len(want) > o.v0 * 1.5 + 30 then X.off(); say("they are gone from the way"); return false end
	L.move.lead("passing", left < 0.07 and want or mix(L.v, want, ease(7 + 26 * (1 - left / o.s), dt)))
	h.speed, h.dir, h.w, h.plunge = len(L.v), unit(L.v, h.dir), { 0, 0, 0 }, false
	h.wish = h.dir
	return true
end
X.pose = function(t)
	local o = X.o
	if o and not o.hit and t >= o.hitT - HIT and not o.on then
		o.on = true
		act("hpunch", 0.07, clamp((t - o.hitT + HIT) / Anim.of("hpunch").s, 0, 0.2), true)
	end
	return bodyBusy("hpunch", 0.18)
end
return X
end
end)()(E)
L.pins = (function()
return function(E)
local L, CFG, Hit, Near, Tk = E.L, E.CFG, E.Hit, E.Near, E.Tk
local now, log, call, me, J, coords, exists = E.now, E.log, E.call, E.me, E.J, E.coords, E.exists
local clamp, len, unit, scale, along, minus, dot, ray = E.clamp, E.len, E.unit, E.scale, E.along, E.minus, E.dot, E.ray
local setVelocity, push, sound, shake, dust, rumble = E.setVelocity, E.push, E.sound, E.shake, E.dust, E.rumble
local C = CFG.fight
local CARS = 2
local X = { said = 0 }
local function say(...) X.said = X.said + 1; if X.said <= 40 then log("check: thrown into, " .. string.format(...)) end end
local function gap(p, a, b)
	local d = minus(b, a)
	local u = clamp(dot(minus(p, a), d) / math.max(dot(d, d), 0.01), 0, 1)
	return len(minus(p, along(a, d, u)))
end
X.mows = function(o, v, dt)
	local s, t = len(v), now()
	if s < 12 or (o.mown or 0) >= C.pins or t < (o.mowT or 0) then return v end
	local from = o.mowP or o.p
	if len(minus(o.p, from)) > 12 then from = o.p end
	o.mowT, o.mowP = t + 0.03, o.p
	local dir, to = unit(v), along(o.p, v, math.max(dt, 0.03))
	for i, e in ipairs(Near.list(o.p, 2 + 0.05 * s, 1)) do
		if i > 24 or (o.mown or 0) >= C.pins then break end
		local p = e ~= me() and e ~= o.e and not Hit.mine[e] and (Hit.seen[e] or 0) < t and coords(e)
		if p and gap(p, from, to) < 1 and L.fights.fits(e) then
			o.mown = (o.mown or 0) + 1
			Hit.seen[e] = t + 1
			local side = minus(p, along(o.p, dir, dot(minus(p, o.p), dir)))
			Tk.fling(e, 0, 900, 2400)
			setVelocity(e, along(along(scale(dir, math.min(0.5 * s, 26)), { 0, 0, 1 }, 3 + 0.04 * s), unit(side, L.f), 3))
			call("PED::APPLY_DAMAGE_TO_PED", "h,i32,i32,h,b,u32->", e, math.floor(8 + 0.3 * s), 0, me(), false, J("WEAPON_UNARMED"))
			Tk.wake(e, nil, true)
			Tk.cry(e)
			sound("body", 0.9, p)
			dust(p, 1, 1, 0.35)
			shake(0.25 * clamp(1.2 - len(minus(p, L.p)) / 50, 0, 1))
			v = scale(v, 0.8)
			setVelocity(o.e, v)
			o.was = nil
			say("somebody at %.0f m/s, %d by now", s, o.mown)
		end
	end
	local q, _, _, car = ray(along(o.p, dir, -0.6), along(to, dir, 0.8), CARS, o.e)
	if q and car and car ~= o.car and exists(car) then
		car = Hit.whole(car)
		local k = Hit.sort(car)
		if k and k.kind == "car" and not Hit.saint(car) then
			o.car = car
			o.mown = (o.mown or 0) + 1
			Hit.wreck(car, q, 0.7 * s, true)
			push(car, scale(dir, clamp(s * 90 / math.max(k.mass, 90), 0, 5)))
			sound("wreck", clamp(0.4 + s / 90, 0.4, 1), q)
			sound("body", 1, q)
			shake(0.5 * clamp(1.2 - len(minus(q, L.p)) / 60, 0, 1))
			rumble(0.12, 0.4)
			call("PED::APPLY_DAMAGE_TO_PED", "h,i32,i32,h,b,u32->", o.e, math.floor(15 + 0.8 * s), 0, me(), false, J("WEAPON_UNARMED"))
			v = along(scale(v, 0.25), { 0, 0, 1 }, 3 + 0.03 * s)
			setVelocity(o.e, v)
			o.was, o.bangT = nil, t
			say("a car of %.0f kg at %.0f m/s", k.mass, s)
		end
	end
	return v
end
return X
end
end)()(E)
L.gears = require("@/gears")({
	now = now, log = log, cross = cross, len = len, unit = unit, scale = scale, along = along, plus = plus, flat = flat, clamp = clamp, smooth = smooth, ease = ease,
	wrap = wrap, yawOf = yawOf, ray = ray, groundUnder = groundUnder, sound = sound, loopStart = loopStart, loopStop = loopStop, dust = dust, ring = ring, shake = shake, rumble = rumble,
	act = act, Anim = Anim, L = L, BTN = BTN, CFG = CFG, Cam = Cam, Ear = Ear, Fx = Fx, Tk = Tk,
})
L.street = DATA.more.street({
	call = call, now = now, J = J, note = note, log = log, len = len, clamp = clamp, exists = exists, coords = coords, velocity = velocity, push = push, L = L, Hit = Hit, Fx = Fx, Tk = Tk, Near = Near, CFG = CFG,
	me = me,
})
L.crowd = DATA.more.crowd({
	call = call, now = now, J = J, note = note, log = log, len = len, clamp = clamp, exists = exists, coords = coords, minus = minus, ray = ray, isPed = isPed, NOBODY = NOBODY, Aim = Aim,
	L = L, Hit = Hit, Tk = Tk, Near = Near, CFG = CFG, me = me,
})
L.dread = require("@/dread")(E)
L.near = DATA.more.near({
	call = call, now = now, J = J, dot = dot, unit = unit, scale = scale, along = along, plus = plus, clamp = clamp, smooth = smooth, ease = ease, yawOf = yawOf, ray = ray, waterUnder = waterUnder,
	sound = sound, dust = dust, rumble = rumble, loopStart = loopStart, loopStop = loopStop, L = L, Hit = Hit, Fx = Fx, Cam = Cam, Ear = Ear, CFG = CFG, street = L.street,
})
L.frame.hard = { body = true, sprint = true }
L.own = (function()
return function(E)
local X = { list = {}, last = 0 }
X.add = function(name, o)
	o.name = name
	X.list[#X.list + 1] = o
	for _, system in ipairs(o.of or {}) do E.frame.ends[system] = function(why) o.stop(why, false) end end
end
X.count = function()
	local n, names = 0, {}
	for _, o in ipairs(X.list) do
		local fine, k = pcall(o.left or function() return 0 end)
		if fine and k and k > 0 then n = n + k; names[#names + 1] = k .. " " .. o.name end
	end
	return n, table.concat(names, ", ")
end
X.some = function(why, names)
	for _, o in ipairs(X.list) do if names[o.name] then E.frame.try(o.name, o.stop, why, true) end end
end
X.stop = function(why, soft)
	for _, o in ipairs(X.list) do E.frame.try(o.name, o.stop, why, soft) end
	if soft then return end
	local n, names = X.count()
	X.last = n
	if n > 0 then E.log("left behind after \"" .. tostring(why) .. "\": " .. names) end
end
return X
end
end)()({ frame = L.frame, log = log })
E.loopsOff = loopsOff
;(function()
return function(E)
local L, me, exists, stopAll, invincible, meet, Anim, Watch, S, H = E.L, E.me, E.exists, E.stopAll, E.invincible, E.meet, E.Anim, E.Watch, E.S, E.H
local drop, Tk, now, bodyStop, land, call, unhang, flying, CFG, Air = E.drop, E.Tk, E.now, E.bodyStop, E.land, E.call, E.unhang, E.flying, E.CFG, E.Air
local crumbs, parkSlot, Voice, loopsOff, Hit, Fx, loose, gravity, Cam = E.crumbs, E.parkSlot, E.Voice, E.loopsOff, E.Hit, E.Fx, E.loose, E.gravity, E.Cam
local camOff = E.camOff

local function newPlayer(ped)
	L.board.forget()
	L.frame.try("the crushing", L.crush.off)
	L.frame.try("the leap", L.faith.off, "somebody else is played now")
	if me() then
		local protected = L.on or L.safe
		if exists(me()) then L.rights.lock(true) end
		stopAll("another character")
		if protected and exists(me()) then invincible(false) end
		meet(ped)
		if protected then invincible(false) end
	end
	meet(ped)
	Anim.who()
	L.state.go("off")
	L.safe = nil
	Anim.body, Anim.cast, Watch.bones, L.tall, L.hip0, L.h0, L.runLow = nil, nil, nil, nil, nil, nil, nil
	L.looks, L.restT = nil, nil
	L.rights.fresh()
	L.arms.forget()
	L.arms.fresh()
	S.anew()
	if S.on then S.quit("somebody else is played now") end
end

do
	local own = L.own.add
	local function all(t) local n = 0; for e in pairs(t) do if exists(e) then n = n + 1 end end return n end
	own("the hands", { of = { "hand" }, left = function() return H() and math.max(#H().list, 1) or 0 end, stop = function(why)
		L.frame.try("the hands", L.haul.off, why)
		L.frame.try("the hands", drop)
		L.seize.off(why)
		if H() or why == "fault" then S.letGo() end
		L.loaded = false
	end })
	own("the crushing", { stop = function() L.crush.off() end })
	own("the leap", { of = { "the leap" }, stop = L.faith.off })
	own("the boarding", { of = { "boarding" }, left = function() return L.board.o and 1 or 0 end, stop = L.board.off })
	own("the deep", { of = { "deep" }, stop = function(why) L.deep.off(why); L.bubbles.off() end })
	own("the pin", { left = function() return L.pin.o and 1 or 0 end, stop = function(why) if L.pin.o then L.pin.o.over = true; L.pin.off(why) end end })
	own("what is over the head", { of = { "what is over the head" }, left = function() return L.haul.o and 1 or 0 end, stop = L.haul.off })
	own("the hand that holds", { of = { "the hand that holds" }, left = function() return L.seize.o and 1 or 0 end, stop = L.seize.off })
	own("the combos", { of = { "combos", "what is set down" }, stop = function(why) L.combo.off(why) end })
	own("the clap", { of = { "clap" }, stop = L.claps.stop })
	own("the strength", { of = { "strength" }, stop = L.force.stop })
	own("the haze", { of = { "haze" }, stop = L.air.off })
	own("the shield", { of = { "shield" }, left = L.shield.count, stop = L.shield.off })
	own("the run", { of = { "sprint" }, stop = L.sprint.off })
	own("the time", { of = { "time" }, left = function() return L.time.on and 1 or 0 end, stop = L.time.off })
	own("the blows in pairs", { left = function() return L.clinch.o and 1 or 0 end, stop = L.clinch.off })
	own("the fight", { of = { "fight" }, stop = L.fights.off })
	own("the lens", { of = { "lens" }, stop = L.bend.off })
	own("people", { of = { "people" }, stop = function(_, soft)
		for _, w in ipairs(Tk.woke) do pcall(Tk.still, w) end
		if not soft then Tk.woke = {} end
	end })
	own("the way out", { stop = L.out.off })
	own("the body", { left = function() return L.on and 1 or 0 end, stop = function(why, soft)
		if L.on and soft and L.carried and not L.down then
			L.state.go("leave", now())
			bodyStop(0.3)
		elseif L.on and not (soft and L.down) then
			L.frame.try("the body", land, why)
			if L.on or L.carried then
				call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", me(), true, true, false)
				L.frame.try("the body, off", unhang)
				if L.on then L.state.go("off") end
				L.carried, L.ended = false, now()
			end
		end
	end })
	own("what was thrown", { left = function() return #flying end, stop = function()
		for _, m in ipairs(flying) do pcall(S.lost, m) end
		table.clear(flying)
	end })
	own("the air", { of = { "air" }, stop = function(why, soft)
		if why ~= "fault" then S.fxT = soft and now() + CFG.crater_time + 3 or nil end
		Air.calm()
	end })
	own("stones", { of = { "stones" }, left = function() return #crumbs end, stop = function(_, soft)
		if soft then return end
		for _, c in ipairs(crumbs) do pcall(parkSlot, c.s) end
		table.clear(crumbs)
	end })
	own("sounds", { left = function() local n = 0; for _, o in ipairs(Voice.loops) do if o.live then n = n + 1 end end return n end, stop = loopsOff })
	own("cars", { of = { "blows" }, left = function() return all(Hit.saved) end, stop = function()
		for e in pairs(Hit.saved) do pcall(Hit.unspare, e) end
		Hit.off()
	end })
	own("the ground", { left = function() return #Fx.winds end, stop = function(_, soft) if not soft then Fx.off() end end })
	own("the gestures", { of = { "gestures" }, stop = function() Anim.cast, S.throw, S.miss = nil, nil, nil end })
	own("the grip", { stop = Tk.grip.off })
	own("what is cut off", { of = { "sever", "piece" }, stop = L.sever.stop })
	own("the eyes", { of = { "eyes" }, stop = function(why) L.eyes.off(why) end })
	own("the weapon", { of = { "arms" }, stop = function(why, soft) L.arms.off(why, soft) end })
	own("the gears", { of = { "gears" }, stop = L.gears.off })
	own("what is near", { of = { "near" }, stop = L.near.off })
	own("the street", { of = { "street" }, stop = L.street.off })
	own("the dread", { of = { "dread" }, stop = L.dread.off })
	own("the crowd", { of = { "crowd" }, stop = L.crowd.off })
	own("weight", { left = function() return all(loose) end, stop = function(_, soft) if not soft then for e in pairs(loose) do if exists(e) then gravity(e, true) end end end end })
	own("the camera", { of = { "camera" }, left = function() return Cam.id and 1 or 0 end, stop = function(_, soft) if not soft and Cam.id then camOff() end end })
	for name, f in pairs({ marks = Fx.marks.off, surge = Fx.surge.off, waves = function() Fx.fronts = {} end, rings = function() Fx.waves = {} end }) do L.frame.ends[name] = f end
end

E.newPlayer = newPlayer
end
end)()(E)
local newPlayer = E.newPlayer
S.thrown = function(dt)
	for i = #flying, 1, -1 do
		local m = flying[i]
		local fine, over = pcall(flight, m, dt)
		if not fine then L.frame.fault("what was thrown", over); pcall(S.lost, m); over = true end
		if over then Tk.rails(table.remove(flying, i)) end
	end
end
S.slots = function(at)
	slotTick(carrier, at)
	if carrier.phase ~= "ready" then return end
	if not S.stock then
		S.stock, S.stockI = {}, 0
		for _, set in ipairs({ Tk.seats, bits, slabs }) do for _, s in ipairs(set) do S.stock[#S.stock + 1] = s end end
	end
	for _, s in ipairs(S.stock) do if s.phase ~= "ready" then slotTick(s, at) end end
	for _ = 1, 4 do
		S.stockI = S.stockI % #S.stock + 1
		slotTick(S.stock[S.stockI], at)
	end
end
S.state = function()
	return not S.on and (L.on and "ending" or "off") or not L.on and "feet" or L.state.name()
end
L.bench = DATA.more.bench({
	call = call, now = now, Hit = Hit, J = J, L = L, Pad = Pad, tag = boneTag, me = me,
	state = S.state,
	clip = function() return Anim.body and Anim.body.c.id .. "@" .. string.format("%.2f", bodyAge()) or "-" end,
	more = function()
		return string.format("eyes%d hold%d clap%d throw%d gun%d loops%d faults%d ground%.1f away:%s", L.eyes.o and 1 or 0, H() and #H().list or 0, L.clap and 1 or 0, S.throw and 1 or 0, BTN.gun and 1 or 0, #Voice.loops, L.frame.all,
			L.on and L.ground or -1, tostring(S.went))
	end,
	cost = function() return L.frame.last end,
	loops = function() local out = {}; for _, o in ipairs(Voice.loops) do if o.live then out[#out + 1] = o.name end end return #out > 0 and table.concat(out, "+") or "-" end,
	held = function() local out = {}; for i, m in ipairs(H() and H().list or {}) do out[i] = m.e end return out end,
})
L.frame.told = L.bench.note
L.frame.puffs = function()
	local s = string.format("%d puffs drawn, %d spared", Near.drawn, Near.cut)
	s = s .. string.format(", the slowest sound %.1f ms, the slowest look at the places for files %.1f", 1000 * Voice.took, 1000 * Anim.took)
	Near.drawn, Near.cut, Voice.took, Anim.took = 0, 0, 0, 0
	return s
end
S.where = function() return S.state() .. " " .. (Anim.body and Anim.body.c.id or "-") end
local function tick()
	local run = L.frame.run
	if not vise.native.available() then return end
	if run("the first call", Pad.frame) then
		local why = Pad.still > 0.5 and (L.on or S.on) and L.rights.away()
		if why == "cutscene" or why == "faded out" then stopAll(why) end
		return true
	end
	if Pad.stood and Pad.stood > CFG.pause.menu then log(string.format("pause: the clock of the game stood for %.1f s, it goes on in %s", Pad.stood, S.where())) end
	local t = now()
	local dt = clamp(S.last and t - S.last or 1 / 60, 1 / 300, 0.08)
	S.last = t
	Near.pace(Pad.real())
	L.move.next()
	S.dt = S.dt and S.dt + (dt - S.dt) * 0.3 or dt
	local ped = run("the first call", call, "PLAYER::PLAYER_PED_ID", "->h")
	if not ped or ped == NOBODY then L.eyes.off(); L.shield.blind(); return end
	if me() ~= ped then newPlayer(ped) end
	run("clips", loadClips)
	run("bench", L.bench.before)

	local walking = call("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", me(), false, false, true) ~= true
	run("view", L.views.watch, t)
	local mark = walking and S.on and pad("RB") and pad("DPAD_DOWN")
	if mark and not S.marked then Box.last.mark, Box.left = nil, math.max(Box.left, 1); Box.say("mark", "marked by hand"); rumble(0.12, 0.4) end
	S.marked = mark
	local key_ = walking and Pad.tapped("K")
	if key_ and S.on then toggle(); key_ = false end
	if key_ and L.run then L.run.halt, key_ = true, false end
	if key_ and L.faith.o and L.faith.turns() then S.late, key_ = true, false
	elseif S.late and not L.faith.turns() then S.late = nil; key_ = L.faith.o ~= nil or S.falls(coords(me()) or L.p) end
	if S.on or L.on then S.handHeld = BTN.lb and t or nil
	elseif S.handHeld then
		if pad("LB") or key("G") then S.handHeld = t end
		L.rights.shut()
		if t - S.handHeld > 0.1 then S.handHeld = nil end
	end
	if S.on or L.on then S.backHeld = (pad("RS") or key("C")) and t or nil
	elseif S.backHeld then
		if pad("RS") or key("C") then S.backHeld = t end
		L.rights.ahead()
		if t - S.backHeld > 0.1 then S.backHeld = nil end
	end
	if S.lowHeld then
		if BTN.ctrl() then S.lowHeld = t end
		L.rights.rest()
		if t - S.lowHeld > 0.1 then S.lowHeld = nil end
	end
	if S.on and Pad.tapped("J") then Box.last.mark, Box.left = nil, math.max(Box.left, 1); Box.say("mark", "marked by hand") end
	run("safety", safety)
	if not L.on and L.ragdoll == nil then L.ragdoll = true; call("PED::SET_PED_CAN_RAGDOLL", "h,b->", me(), true) end
	local at = L.on and L.p or coords(me())
	if not at then L.eyes.off(); L.shield.blind(); return end
	if not L.on then L.p = at end
	local aboard = not S.on and not L.on and run("boarding", L.board.rest, t, walking)
	if not walking then S.anew()
	elseif aboard then
	elseif L.run then
	elseif not S.on and (key_ and S.may(at) or S.wakes(at, t)) then toggle(); if not L.on then levitate(); if L.on then L.crowd.event("rise", at) end end end
	run("slots", S.slots, at)
	run("time", L.time.tick, S.dt)
	run("lens", L.bend.tick, S.dt)
	if CFG.probe then run("probe", L.probe.tick, walking, at) end
	run("hand", Tk.bulk.tick, dt)
	run("sever", L.sever.tick)
	run("piece", L.piece.tick, dt)
	if not S.on and not L.on and run("sprint", L.sprint.wakes, t, walking) then run("sprint", L.sprint.start) end
	if L.run then L.sprint.frame(t, S.dt, run); return end
	if not S.on and not L.on then
		local e = run("fight", L.fights.wakes, t, walking)
		local cam = e and camera()
		if cam then toggle(); levitate(); if L.on then L.fights.begin(e, cam); if L.fight then L.fight.byB = true end end end
	end
	if not S.on then
		BTN.flies = false
		run("health", heal)
		if not L.on then run("the leap", L.faith.tick, at, t, walking) end
		run("crowd", L.crowd.rest, at, walking)
		run("dread", L.dread.tick, t)
		if walking and not L.on then run("legs", L.measure, at, t) end
		if not L.leave then run("arms", L.arms.rest, S.dt) end
		local taken = L.on and L.rights.taken(t)
		if taken then stopAll(taken) end
		if L.on and (away() or not (L.down or L.leave)) then land(nil) end
		if L.on or t - S.flip < 3 then
			local cam = camera()
			if cam then
				cam = run("look", L.eyes.weigh, cam, S.dt) or cam
				if L.on then
					readButtons(true)
					for _, n in ipairs({ "jump", "grab", "fire", "low", "slam", "fast", "eyes", "clap", "rs" }) do BTN[n].hit, BTN[n].down, BTN[n].up = false, false, false end
					if L.leave then run("body", L.leaveTick, S.dt) else run("body", fly, cam, S.dt, false); run("soles", L.sole, t) end
				end
				run("camera", flightCam, cam, S.dt)
			end
		elseif Cam.id then camOff() end
		if S.fxT then
			local why = away()
			if t > S.fxT or why and why ~= "knocked down" and why ~= "the game leads" then stopAll("the traces are gone") else run("blows", Hit.tick, dt); run("effects", Fx.tick); run("stones", crumbsTick, dt) end
		end
		return
	end

	local taken = L.frame.part("rights", L.rights.taken, t)
	local why = taken or L.board.over() or L.on and away()
	if why then
		stopAll(why)
		BTN.low.down = false
		S.quit(why)
		L.frame.part("boarding", L.board.sits, why == "aboard")
		return
	end
	if not L.on then
		BTN.flies = false
		readButtons(true)
		if BTN.low.raw then
			S.lowHeld = t
			L.rights.rest()
		end
		log("powers: the flight is over, the buttons are the game's")
		toggle()
		return
	end
	local cam = L.frame.part("the view", camera)
	if not cam then L.eyes.off(); L.shield.blind(); return end
	cam = run("look", L.eyes.weigh, cam, S.dt) or cam
	run("arms", L.arms.look)
	local flies = L.state.flies()
	if flies ~= (BTN.flies or false) then
		BTN.flies = flies
		L.rights.fresh()
	end
	L.frame.part("buttons", readButtons, true)
	run("gears", L.gears.watch)
	run("arms", L.arms.tick, S.dt)
	L.frame.part("rights", L.rights.buttons)
	L.frame.part("rights", L.rights.keep)

	local thrown = S.throw and t - S.throw.t < 0.6
	run("the hand that holds", L.seize.first, S.dt)
	run("what is over the head", L.haul.first, S.dt)
	L.has = L.seize.o ~= nil or L.haul.o ~= nil or H() ~= nil and H().windT == nil or S.miss ~= nil and L.hero ~= nil and not S.miss.over
	L.loaded = L.has or H() ~= nil or L.arms.view
	run("body", fly, cam, S.dt, L.seize.o ~= nil or L.haul.o ~= nil or H() ~= nil or thrown or L.eyes.o ~= nil or S.miss ~= nil or L.shield.busy() or L.clap ~= nil or L.arms.view or L.force.open ~= nil)
	if Hit.drop then Hit.drop = nil; L.haul.off("both hands are needed"); if H() then drop() end L.seize.off("both hands are needed") end
	if H() or S.throw and t - S.throw.t < 3 or L.clap or L.hero or L.down or L.eyes.o then L.world.ownT = now() end
	run("fight", L.fights.watch)
	run("gears", L.gears.tick, S.dt)
	run("street", L.street.tick, S.dt)
	run("crowd", L.crowd.tick, at)
	run("dread", L.dread.tick, t)
	run("deep", L.deep.tick, S.dt)
	run("near", L.near.tick, S.dt)
	run("haze", L.air.tick, S.dt)
	run("haze", L.air.held, L.on and H() and (not H().haul or L.haul.pulls()) and H().list or {})
	cam = run("camera", flightCam, cam, S.dt) or cam
	run("bubbles", L.bubbles.draw, cam, S.dt)
	at = L.on and L.p or at
	run("hand", telekinesis, cam, at, S.dt)
	run("shield", L.shield.tick, cam, S.dt)
	if CFG.clap then run("clap", L.claps.tick, cam, L.seize.o ~= nil or L.haul.o ~= nil or H() ~= nil or L.shield.busy() or thrown and S.throw ~= nil and not (L.clap or L.combo.ball()) or L.combo.busy()) end
	if not (L.seize.o or L.haul.o) then run("strength", L.force.tick, cam) end
	if L.on and not L.down and not L.street.on and t > (Tk.look or 0) then
		Tk.look = t + 1.5
		if L.ground < 11 then run("crowd", L.crowd.event, "hover", { at[1], at[2], at[3] - L.ground }) end
	end
	run("singe", L.singe.keeps)
	run("eyes", L.eyes.tick, cam, S.dt, L.combo.busy() or L.shield.busy() or (L.clap ~= nil or thrown or L.turns.spins()) and "soon")
	run("thrown", S.thrown, dt)
	run("what is set down", L.combo.rest, S.dt)
	run("combos", L.combo.tick, cam, S.dt)
	run("gestures", castTick, cam)
	run("health", heal)
	run("air", airFx)
	run("blows", Hit.tick, dt)
	run("effects", Fx.tick)
	run("stones", crumbsTick, dt)
	run("watch", Watch.tick, dt)
	run("soles", L.sole, t)
	run("watch", Box.tick, dt)
	L.state.check()
end

vise.on_tick(function()
	local begun = Pad.real()
	local fine, why = pcall(tick)
	if fine and why then L.frame.skip(); return end
	if not fine then
		L.frame.fault("the frame", why)
		pcall(stopAll, "fault")
		table.clear(loose)
	end
	Watch.own = Pad.real() - begun
	local fair, cost = pcall(L.frame.close, L.on, Watch.own, S.where)
	if me() then pcall(L.bench.after, S.dt or 0, Watch.own, fair and cost or nil) end
end)

vise.on_unload(function(reason)
	local try = L.frame.try
	try("the stand", L.bench.off)
	try("sounds", Voice.cut)
	if reason == "shutdown" then return end
	try("the eyes", L.eyes.off)
	try("what is cut off", L.piece.off)
	try("the haze", L.air.off)
	try("the shield", L.shield.off)
	try("the run", L.sprint.off)
	try("the leap", L.faith.off, "script unloaded")
	try("the hand that holds", L.seize.off)
	try("what is over the head", L.haul.off)
	try("the fight", L.fights.off)
	try("the time", L.time.off)
	try("the lens", L.bend.off)
	local ped = call("PLAYER::PLAYER_PED_ID", "->h")
	if ped and ped ~= NOBODY then
		meet(ped)
		local protected = L.on or L.safe
		stopAll("script unloaded")
		try("people", Tk.free)
		try("the lock", L.rights.lock, true)
		if protected then try("protection", invincible, false) end
		try("protection", Guard.free)
	end
	if Cam.id then try("the camera", camOff) end
	for e in pairs(loose) do if exists(e) then call("ENTITY::SET_ENTITY_HAS_GRAVITY", "h,b->", e, true) end end
	for e in pairs(made) do if exists(e) then try("our things", delete, e) end end
end)

log("ready: the jump button twice, the second time held; running: with L3; or K")
