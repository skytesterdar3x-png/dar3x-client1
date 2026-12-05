--[[
	Dar3x client — интро (Brookhaven, mobile)
	1) весь экран плавно темнеет (включая края и верхнюю панель)
	2) 2 белые части логотипа влетают с РАЗНЫХ случайных сторон и собираются в ровный логотип
	3) снизу плавно появляется надпись
	4) через 2 секунды части разлетаются в случайные стороны, потом гаснет надпись,
	   потом экран плавно светлеет обратно

	Логотип нарисован как векторная форма (скруглённые углы, ровные линии, сглаженные края),
	а не пикселями. Серая заливка внутри убрана — остались только 2 белые части.
]]

if _G.__Dar3xIntroBusy then return end

------------------------------------------------------------------
-- НАСТРОЙКИ
------------------------------------------------------------------
local CFG = {
	Text        = "Dar3x client — Делай правильный выбор",
	DarkenTime  = 1.2,   -- экран темнеет
	FlyInTime   = 1.1,   -- куски влетают
	TextInTime  = 0.7,   -- надпись появляется
	HoldTime    = 2.0,   -- пауза с собранным логотипом
	FlyOutTime  = 0.9,   -- куски разлетаются
	TextOutTime = 0.5,   -- надпись гаснет
	LightenTime = 1.2,   -- экран светлеет
	LogoHeight  = 0.50,  -- высота логотипа в долях высоты экрана
	LogoColor   = Color3.fromRGB(255, 255, 255),
	Spin        = true,  -- куски вращаются при влёте/вылете (false = без вращения)
}

------------------------------------------------------------------
-- ФОРМА ЛОГОТИПА (2 белые части: основа "D" и ромб)
------------------------------------------------------------------
local LOGO_W, LOGO_H = 414.07, 374.17

local OUTER = {
		147.4,284.8,147.3,284.6,147.1,284.3,147.0,284.1,147.0,283.9,146.9,283.6,
		146.9,283.4,146.9,283.1,146.9,282.8,146.9,282.6,146.9,282.3,147.0,282.1,
		147.1,281.8,147.2,281.6,147.4,281.4,147.5,281.2,147.7,281.0,147.9,280.8,
		148.1,280.7,148.3,280.5,148.5,280.4,148.7,280.3,149.0,280.2,149.2,280.1,
		149.5,280.1,149.7,280.1,150.0,280.1,150.2,280.1,150.5,280.1,220.7,295.5,
		223.1,295.9,225.5,296.1,227.8,296.1,230.2,295.9,232.6,295.6,234.9,295.0,
		237.1,294.2,239.3,293.3,241.4,292.1,243.4,290.8,245.3,289.4,247.0,287.7,
		248.7,286.0,250.1,284.1,251.4,282.1,252.5,280.0,336.3,105.5,337.1,103.5,
		337.8,101.4,338.3,99.3,338.7,97.1,338.8,94.9,338.8,92.8,338.6,90.6,
		338.1,88.4,337.6,86.3,336.8,84.2,335.9,82.2,334.8,80.3,333.5,78.5,
		332.1,76.9,330.6,75.3,328.9,73.9,327.1,72.6,325.2,71.4,323.2,70.5,
		321.2,69.7,319.1,69.1,316.9,68.6,314.8,68.4,312.6,68.3,100.7,70.4,
		98.5,70.5,96.3,70.8,94.1,71.3,92.0,72.0,89.9,72.8,88.0,73.9,
		86.1,75.1,84.3,76.4,82.7,77.9,81.1,79.6,79.8,81.3,78.6,83.2,
		77.5,85.2,76.6,87.2,75.9,89.3,75.4,91.5,63.1,155.8,63.1,156.1,
		63.0,156.3,62.9,156.5,62.8,156.8,62.6,157.0,62.5,157.2,62.3,157.4,
		62.1,157.6,61.9,157.7,61.7,157.9,61.4,158.0,61.2,158.1,60.9,158.1,
		60.7,158.2,60.4,158.2,60.2,158.2,59.9,158.2,59.6,158.2,59.4,158.1,
		59.1,158.0,58.9,157.9,58.7,157.8,58.4,157.7,58.2,157.5,58.1,157.3,
		57.9,157.2,57.7,156.9,9.9,87.9,7.4,83.9,5.3,79.7,3.4,75.4,
		2.0,70.9,0.9,66.3,0.3,61.6,0.0,57.0,0.1,52.3,0.6,47.6,
		1.5,43.0,2.8,38.4,4.5,34.0,6.5,29.8,8.9,25.7,11.6,21.9,
		14.6,18.3,17.9,14.9,21.5,11.9,25.3,9.2,29.3,6.7,33.6,4.7,
		38.0,3.0,42.5,1.7,47.1,0.7,51.7,0.2,56.4,0.0,357.0,2.4,
		362.0,2.7,366.9,3.4,371.7,4.5,376.4,6.0,381.0,7.9,385.4,10.2,
		389.6,12.8,393.5,15.9,397.1,19.2,400.5,22.8,403.5,26.7,406.2,30.9,
		408.5,35.3,410.5,39.8,412.0,44.6,413.1,49.4,413.8,54.3,414.1,59.2,
		413.9,64.2,413.3,69.1,412.3,73.9,410.9,78.7,409.1,83.3,295.6,338.9,
		293.4,343.4,290.8,347.6,287.8,351.7,284.5,355.5,280.9,359.0,277.0,362.2,
		272.9,365.1,268.6,367.5,264.0,369.7,259.3,371.4,254.4,372.7,249.5,373.6,
		244.5,374.1,239.5,374.2,234.5,373.8,229.5,373.0,224.6,371.8,219.9,370.2,
		215.3,368.2,210.8,365.9,206.6,363.1,202.7,360.0,199.0,356.6,195.6,352.9,
		192.6,348.9,
	}

local PARA = {
		120.8,143.7,122.3,142.0,123.9,140.4,125.7,139.0,127.5,137.7,129.5,136.6,
		131.5,135.7,133.7,134.9,135.8,134.3,138.0,134.0,140.3,133.8,232.3,129.5,
		233.2,129.5,234.1,129.6,235.0,129.7,235.8,129.9,236.7,130.2,237.5,130.6,
		238.2,131.0,239.0,131.5,239.7,132.0,240.3,132.6,240.9,133.3,241.4,134.0,
		241.9,134.7,242.3,135.5,242.7,136.3,242.9,137.2,243.1,138.0,243.3,138.9,
		243.3,139.8,243.3,140.7,243.2,141.6,243.0,142.4,242.8,143.3,242.5,144.1,
		242.1,144.9,199.2,225.6,198.1,227.5,196.9,229.2,195.5,230.8,194.0,232.3,
		192.4,233.7,190.7,235.0,188.9,236.1,187.0,237.1,185.1,237.9,183.1,238.5,
		181.0,239.0,47.1,264.0,46.3,264.2,45.4,264.2,44.5,264.2,43.7,264.1,
		42.8,263.9,42.0,263.7,41.2,263.3,40.4,262.9,39.7,262.5,39.0,262.0,
		38.3,261.4,37.7,260.8,37.2,260.1,36.7,259.4,36.3,258.6,35.9,257.8,
		35.7,257.0,35.5,256.1,35.3,255.3,35.3,254.4,35.3,253.5,35.4,252.7,
		35.6,251.8,35.8,251.0,36.1,250.2,36.5,249.4,36.9,248.7,37.5,248.0,
	}

------------------------------------------------------------------
-- РИСОВАНИЕ ФОРМЫ (сглаженная растеризация в полоски)
------------------------------------------------------------------
local twait  = (task and task.wait)  or wait
local tspawn = (task and task.spawn) or spawn

local Q  = 8   -- уровней прозрачности для сглаживания краёв
local SS = 4   -- подстрок на 1 пиксель по вертикали

local function rasterize(poly, sc, offx, offy)
	local n = math.floor(#poly / 2)
	local px, py = {}, {}
	local minY, maxY = math.huge, -math.huge
	for i = 1, n do
		px[i] = poly[2 * i - 1] * sc + offx
		py[i] = poly[2 * i] * sc + offy
		if py[i] < minY then minY = py[i] end
		if py[i] > maxY then maxY = py[i] end
	end

	local recs, open = {}, {}
	for y = math.floor(minY), math.ceil(maxY) - 1 do
		local cov, cmin, cmax = {}, math.huge, -math.huge
		for s = 0, SS - 1 do
			local sy = y + (s + 0.5) / SS
			local xs = {}
			for i = 1, n do
				local j = (i % n) + 1
				local ya, yb = py[i], py[j]
				if (ya <= sy and yb > sy) or (yb <= sy and ya > sy) then
					xs[#xs + 1] = px[i] + (sy - ya) / (yb - ya) * (px[j] - px[i])
				end
			end
			table.sort(xs)
			for k = 1, #xs - 1, 2 do
				local xa, xb = xs[k], xs[k + 1]
				if xb > xa then
					local ia, ib = math.floor(xa), math.floor(xb)
					if ia < cmin then cmin = ia end
					if ib > cmax then cmax = ib end
					if ia == ib then
						cov[ia] = (cov[ia] or 0) + (xb - xa) / SS
					else
						cov[ia] = (cov[ia] or 0) + (ia + 1 - xa) / SS
						for x = ia + 1, ib - 1 do
							cov[x] = (cov[x] or 0) + 1 / SS
						end
						cov[ib] = (cov[ib] or 0) + (xb - ib) / SS
					end
				end
			end
		end

		local x = cmin
		while x <= cmax do
			local lvl = math.floor((cov[x] or 0) * Q + 0.5)
			if lvl > Q then lvl = Q end
			if lvl > 0 then
				local x2 = x
				while x2 < cmax do
					local l2 = math.floor((cov[x2 + 1] or 0) * Q + 0.5)
					if l2 > Q then l2 = Q end
					if l2 ~= lvl then break end
					x2 = x2 + 1
				end
				local w = x2 - x + 1
				local key = x .. ":" .. w .. ":" .. lvl
				local o = open[key]
				if o and o.last == y - 1 then
					o.h = o.h + 1
					o.last = y
				else
					o = { x = x, y = y, w = w, h = 1, lvl = lvl, last = y }
					recs[#recs + 1] = o
					open[key] = o
				end
				x = x2 + 1
			else
				x = x + 1
			end
		end

		if y % 24 == 0 then twait() end
	end
	return recs
end

local function fill(container, recs)
	local n = 0
	for _, r in ipairs(recs) do
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = CFG.LogoColor
		f.BackgroundTransparency = 1 - r.lvl / Q
		f.Position = UDim2.fromOffset(r.x, r.y)
		f.Size = UDim2.fromOffset(r.w, r.h)
		f.Parent = container
		n = n + 1
		if n % 250 == 0 then twait() end
	end
end

local HAS_CG = true
local function newCanvas()
	local ok, c = pcall(Instance.new, "CanvasGroup")
	if not ok or not c then
		HAS_CG = false
		c = Instance.new("Frame")
	end
	c.BackgroundTransparency = 1
	c.BorderSizePixel = 0
	if HAS_CG then c.GroupTransparency = 1 end
	return c
end

------------------------------------------------------------------
-- АНИМАЦИЯ
------------------------------------------------------------------
local function run()
	local TweenService = game:GetService("TweenService")
	local Players = game:GetService("Players")

	local function tween(obj, time, style, dir, props)
		local t = TweenService:Create(obj, TweenInfo.new(time, style, dir), props)
		t:Play()
		return t
	end

	-- ScreenGui поверх всего, на весь экран (без отступов под вырез/верхнюю панель)
	local gui = Instance.new("ScreenGui")
	gui.Name = "Dar3xIntro"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 2147483647
	pcall(function() gui.ScreenInsets = Enum.ScreenInsets.None end)
	pcall(function() gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling end)
	pcall(function() if syn and syn.protect_gui then syn.protect_gui(gui) end end)

	local function tryParent(p)
		local ok = pcall(function() gui.Parent = p end)
		return ok and gui.Parent == p
	end
	local parented = false
	if gethui then
		local ok, h = pcall(gethui)
		if ok and h then parented = tryParent(h) end
	end
	if not parented then parented = tryParent(game:GetService("CoreGui")) end
	if not parented then
		local lp = Players.LocalPlayer
		parented = tryParent(lp:WaitForChild("PlayerGui"))
	end
	if not parented then error("не удалось создать интерфейс") end

	-- аварийное удаление, если что-то зависнет (чтобы экран не остался чёрным)
	local total = CFG.DarkenTime + CFG.FlyInTime + CFG.TextInTime + CFG.HoldTime
		+ CFG.FlyOutTime + CFG.TextOutTime + CFG.LightenTime
	local delayFn = (task and task.delay) or delay
	delayFn(total + 25, function() pcall(function() gui:Destroy() end) end)

	local root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Size = UDim2.new(1, 0, 1, 0)
	root.Parent = gui

	-- затемнение с запасом по краям, чтобы тёмным был ВЕСЬ экран
	local cover = Instance.new("Frame")
	cover.Name = "Cover"
	cover.BackgroundColor3 = Color3.new(0, 0, 0)
	cover.BackgroundTransparency = 1
	cover.BorderSizePixel = 0
	cover.AnchorPoint = Vector2.new(0.5, 0.5)
	cover.Position = UDim2.new(0.5, 0, 0.5, 0)
	cover.Size = UDim2.new(1.3, 0, 1.3, 0)
	cover.ZIndex = 1
	cover.Parent = root

	-- размер экрана
	local vw, vh = 0, 0
	for _ = 1, 60 do
		vw, vh = root.AbsoluteSize.X, root.AbsoluteSize.Y
		if vw > 50 and vh > 50 then break end
		twait()
	end
	if vw <= 50 or vh <= 50 then
		local cam = workspace.CurrentCamera
		if cam then vw, vh = cam.ViewportSize.X, cam.ViewportSize.Y end
	end

	local t0 = os.clock()
	tween(cover, CFG.DarkenTime, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, { BackgroundTransparency = 0 })

	-- размеры логотипа
	local logoH = math.max(110, math.min(340, vh * CFG.LogoHeight))
	logoH = math.min(logoH, vw * 0.7 * LOGO_H / LOGO_W)
	local sc = logoH / LOGO_H
	local PAD = 3
	local Wc = math.ceil(LOGO_W * sc) + PAD * 2
	local Hc = math.ceil(LOGO_H * sc) + PAD * 2
	local cx = vw / 2
	local cy = vh * 0.43
	local Ox = math.floor(cx - Wc / 2 + 0.5)
	local Oy = math.floor(cy - Hc / 2 + 0.5)

	local rng = Random.new()

	-- строим 2 части (пока экран темнеет)
	local function makePiece(poly)
		local c = newCanvas()
		c.Name = "Piece"
		c.Size = UDim2.fromOffset(Wc, Hc)
		c.ZIndex = 2
		local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
		for i = 1, #poly, 2 do
			local x, y = poly[i] * sc + PAD, poly[i + 1] * sc + PAD
			if x < minX then minX = x end
			if x > maxX then maxX = x end
			if y < minY then minY = y end
			if y > maxY then maxY = y end
		end
		local gx = math.floor((minX + maxX) / 2 + 0.5)
		local gy = math.floor((minY + maxY) / 2 + 0.5)
		c.AnchorPoint = Vector2.new(gx / Wc, gy / Hc)
		fill(c, rasterize(poly, sc, PAD, PAD))
		return { obj = c, gx = gx, gy = gy }
	end

	local pieces = { makePiece(OUTER), makePiece(PARA) }

	-- подпись
	local textSize = math.floor(math.max(14, math.min(28, vh * 0.05)))
	local textY = math.floor(Oy + Hc + vh * 0.025)
	local label = Instance.new("TextLabel")
	label.Name = "Msg"
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Size = UDim2.new(0.9, 0, 0, textSize + 8)
	label.Position = UDim2.fromOffset(cx, textY + 14)
	label.Text = CFG.Text
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextTransparency = 1
	label.TextSize = textSize
	label.TextScaled = true
	label.ZIndex = 3
	pcall(function() label.Font = Enum.Font.GothamMedium end)
	pcall(function()
		local lim = Instance.new("UITextSizeConstraint")
		lim.MaxTextSize = textSize
		lim.MinTextSize = 8
		lim.Parent = label
	end)
	label.Parent = root

	-- случайные стороны: у двух кусков направления всегда разные
	local function edgeDist(a)
		local c, s = math.abs(math.cos(a)), math.abs(math.sin(a))
		local tx = (c > 0.0001) and ((vw / 2 + Wc * 0.7 + 20) / c) or 1e9
		local ty = (s > 0.0001) and ((vh / 2 + Hc * 0.7 + 20) / s) or 1e9
		return math.min(tx, ty)
	end
	local function pairOfAngles()
		local a1 = rng:NextNumber(0, math.pi * 2)
		local a2 = a1 + math.rad(rng:NextNumber(110, 250))
		return { a1, a2 }
	end
	local function randRot(minA, maxA)
		if not CFG.Spin then return 0 end
		local sign = (rng:NextNumber(0, 1) < 0.5) and -1 or 1
		return sign * rng:NextNumber(minA, maxA)
	end
	local function homeOf(p)
		return UDim2.fromOffset(Ox + p.gx, Oy + p.gy)
	end
	local function awayOf(p, a)
		local d = edgeDist(a)
		return UDim2.fromOffset(Ox + p.gx + math.cos(a) * d, Oy + p.gy + math.sin(a) * d)
	end

	-- ставим куски за экраном и прячем
	local inAngles = pairOfAngles()
	for i, p in ipairs(pieces) do
		p.obj.Position = awayOf(p, inAngles[i])
		p.obj.Rotation = randRot(35, 110)
		p.obj.Parent = root
	end

	-- ждём, пока экран полностью потемнеет
	local left = CFG.DarkenTime - (os.clock() - t0)
	twait(math.max(0, left) + 0.1)

	-- 1) влёт и сборка
	for i, p in ipairs(pieces) do
		tween(p.obj, CFG.FlyInTime, Enum.EasingStyle.Quart, Enum.EasingDirection.Out,
			{ Position = homeOf(p), Rotation = 0 })
		if HAS_CG then
			tween(p.obj, CFG.FlyInTime * 0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.Out,
				{ GroupTransparency = 0 })
		end
		twait(0.12)
	end
	twait(CFG.FlyInTime)

	-- 2) надпись
	tween(label, CFG.TextInTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out,
		{ TextTransparency = 0, Position = UDim2.fromOffset(cx, textY) })
	twait(CFG.TextInTime)

	-- 3) пауза
	twait(CFG.HoldTime)

	-- 4) куски разлетаются в случайные стороны
	local outAngles = pairOfAngles()
	for i, p in ipairs(pieces) do
		tween(p.obj, CFG.FlyOutTime, Enum.EasingStyle.Quart, Enum.EasingDirection.In,
			{ Position = awayOf(p, outAngles[i]), Rotation = randRot(60, 200) })
		if HAS_CG then
			tween(p.obj, CFG.FlyOutTime * 0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.In,
				{ GroupTransparency = 1 })
		end
	end
	twait(CFG.FlyOutTime + 0.05)

	-- 5) гаснет надпись
	tween(label, CFG.TextOutTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In,
		{ TextTransparency = 1, Position = UDim2.fromOffset(cx, textY + 10) })
	twait(CFG.TextOutTime + 0.05)

	-- 6) экран плавно светлеет
	tween(cover, CFG.LightenTime, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut,
		{ BackgroundTransparency = 1 })
	twait(CFG.LightenTime + 0.05)

	gui:Destroy()
end

local function start()
	if _G.__Dar3xIntroBusy then return end
	_G.__Dar3xIntroBusy = true
	tspawn(function()
		local ok, err = pcall(run)
		if not ok then warn("[Dar3x intro] " .. tostring(err)) end
		_G.__Dar3xIntroBusy = nil
	end)
end

_G.Dar3xIntro = start   -- можно вызвать повторно: _G.Dar3xIntro()
start()
