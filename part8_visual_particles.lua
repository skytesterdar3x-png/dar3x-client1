-- Dar3x Client | part8_visual_particles.lua
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local D = _G.Dar3xClient
if not D or not D.AddTab or not D.Paint or not D.Util then
	return
end

local localPlayer = Players.LocalPlayer
local U = D.Util
local New, Corner, Round, Tween, Press, Connect, Quint, Back =
	U.New, U.Corner, U.Round, U.Tween, U.Press, U.Connect, U.Quint, U.Back
local Paint, Theme = D.Paint, D.Theme

local PT_STORE = "particles"
local MIN_COUNT, MAX_COUNT = 10, 2115
local MIN_GLOW, MAX_GLOW = 0.1, 1.0

local PtState = {
	Enabled = false,
	Count = 180,
	Glow = 0.45,
	Color = { 255, 255, 255 },
}

local saved = D.Store and D.Store.Read and D.Store.Read(PT_STORE)
if type(saved) == "table" then
	if type(saved.Enabled) == "boolean" then
		PtState.Enabled = saved.Enabled
	end
	if type(saved.Count) == "number" then
		PtState.Count = math.clamp(math.floor(saved.Count + 0.5), MIN_COUNT, MAX_COUNT)
	end
	if type(saved.Glow) == "number" then
		PtState.Glow = math.clamp(math.floor(saved.Glow * 100 + 0.5) / 100, MIN_GLOW, MAX_GLOW)
	end
	if type(saved.Color) == "table" and #saved.Color >= 3 then
		PtState.Color = {
			math.clamp(tonumber(saved.Color[1]) or 255, 0, 255),
			math.clamp(tonumber(saved.Color[2]) or 255, 0, 255),
			math.clamp(tonumber(saved.Color[3]) or 255, 0, 255),
		}
	end
end

local function GetPtColor()
	return Color3.fromRGB(PtState.Color[1], PtState.Color[2], PtState.Color[3])
end

local function SavePt()
	if D.Store and D.Store.Write then
		D.Store.Write(PT_STORE, PtState)
	end
end

local HomeTab = (D.Tabs and D.Tabs[1]) or D.AddTab("Home")

----------------------------------------------------------------
-- Светлячки (круглые светящиеся звёздочки, плавно летящие по миру)
----------------------------------------------------------------
local ptFolder = nil
local ptEmitter = nil
local ptAnchorPart = nil
local ptHeartbeatConn = nil
local ptCharConn = nil
local ptSession = 0

local function CleanupParticles()
	ptSession += 1
	if ptHeartbeatConn then
		pcall(function()
			ptHeartbeatConn:Disconnect()
		end)
		ptHeartbeatConn = nil
	end
	if ptCharConn then
		pcall(function()
			ptCharConn:Disconnect()
		end)
		ptCharConn = nil
	end
	if ptEmitter then
		pcall(function()
			ptEmitter.Enabled = false
			ptEmitter:Destroy()
		end)
		ptEmitter = nil
	end
	if ptAnchorPart then
		pcall(function()
			ptAnchorPart:Destroy()
		end)
		ptAnchorPart = nil
	end
	local old = workspace:FindFirstChild("Dar3xWorldParticlesFolder")
	if old then
		pcall(function()
			old:Destroy()
		end)
	end
	ptFolder = nil
end

local function SyncEmitterVisuals()
	if not ptEmitter then
		return
	end
	local glow = math.clamp(PtState.Glow, MIN_GLOW, MAX_GLOW)
	-- Умеренное свечение (не слишком резкое), регулируется слайдером "Свечение"
	ptEmitter.LightEmission = glow * 0.65
	ptEmitter.Color = ColorSequence.new(GetPtColor())

	-- Плавный дрейф по миру вокруг персонажа
	local effectiveRate = math.clamp(PtState.Count * 0.35, 6, 360)
	ptEmitter.Rate = effectiveRate

	local baseAlpha = math.clamp(0.68 - glow * 0.42, 0.22, 0.62)
	ptEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.18, baseAlpha),
		NumberSequenceKeypoint.new(0.82, baseAlpha),
		NumberSequenceKeypoint.new(1, 1),
	})
end

local function AttachToCharacter(character, token)
	if not PtState.Enabled or token ~= ptSession or not character then
		return
	end
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not root or not PtState.Enabled or token ~= ptSession then
		return
	end

	if ptEmitter then
		pcall(function()
			ptEmitter:Destroy()
		end)
		ptEmitter = nil
	end
	if ptAnchorPart then
		pcall(function()
			ptAnchorPart:Destroy()
		end)
		ptAnchorPart = nil
	end

	if not ptFolder or not ptFolder.Parent then
		ptFolder = New("Folder", {
			Name = "Dar3xWorldParticlesFolder",
			Parent = workspace,
		})
	end

	-- Большой объёмный источник вокруг позиции игрока, чтобы светлячки плавно летали по миру
	ptAnchorPart = New("Part", {
		Name = "Dar3xWorldFirefliesAnchor",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Transparency = 1,
		Size = Vector3.new(34, 16, 34),
		CFrame = CFrame.new(root.Position + Vector3.new(0, 2, 0)),
		Parent = ptFolder,
	})

	ptEmitter = New("ParticleEmitter", {
		Name = "Dar3xWorldFireflies",
		LightInfluence = 0,
		Texture = "rbxassetid://1084960679", -- мягкий круглый светлячок/звёздочка
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.06),
			NumberSequenceKeypoint.new(0.5, 0.16),
			NumberSequenceKeypoint.new(1, 0.05),
		}),
		Lifetime = NumberRange.new(3.5, 6.5),
		Rate = 80,
		Speed = NumberRange.new(0.35, 1.15),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0.15, 0.08, -0.15),
		RotSpeed = NumberRange.new(-25, 25),
		Rotation = NumberRange.new(0, 360),
		VelocityInheritance = 0,
		EmissionDirection = Enum.NormalId.Top,
		Parent = ptAnchorPart,
	})

	SyncEmitterVisuals()
	ptEmitter:Emit(math.clamp(math.floor(PtState.Count / 18), 10, 75))

	if ptHeartbeatConn then
		ptHeartbeatConn:Disconnect()
	end
	local tPhase = 0
	ptHeartbeatConn = RunService.Heartbeat:Connect(function(dt)
		if not PtState.Enabled or token ~= ptSession then
			return
		end
		tPhase += dt * 0.6
		local char = localPlayer.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp and ptAnchorPart and ptAnchorPart.Parent then
			local swayX = math.sin(tPhase) * 2.5
			local swayZ = math.cos(tPhase * 0.8) * 2.5
			ptAnchorPart.CFrame = CFrame.new(hrp.Position + Vector3.new(swayX, 2.5, swayZ))
		end
	end)
end

----------------------------------------------------------------
-- Мини-окно Particles (2 слайдера: Количество 10..2115 и Свечение + Color Picker)
----------------------------------------------------------------
local MINI_W, MINI_H, MINI_RADIUS = 192, 214, 22
local miniOpen, miniToken = false, 0

local MiniAnchor = New("Frame", {
	Name = "ParticlesMiniAnchor",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(MINI_W, MINI_H),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 29,
	Parent = D.Gui,
})
local MiniScale = New("UIScale", { Scale = 0.12, Parent = MiniAnchor })
local MiniCorner = Corner(MINI_RADIUS)
local MiniCard = New("CanvasGroup", {
	Name = "ParticlesMiniCard",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	GroupTransparency = 1,
	Parent = MiniAnchor,
}, { MiniCorner })

local MiniBg = New("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, Parent = MiniCard })
Paint(MiniBg, function(T)
	return { BackgroundColor3 = T.Bg, BackgroundTransparency = math.clamp(T.BgT + 0.02, 0, 0.35) }
end, false, true)

local MiniStroke = New("UIStroke", {
	Thickness = 1.2,
	Transparency = 0.25,
	ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	Parent = MiniCard,
})
Paint(MiniStroke, function(T)
	return { Color = T.DockStroke }
end)

local MiniHeader = New("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, Parent = MiniCard })
local MiniTitle = New("TextLabel", {
	Position = UDim2.fromOffset(14, 0),
	Size = UDim2.new(1, -44, 1, 0),
	BackgroundTransparency = 1,
	Text = "Particles",
	Font = Theme.FontBold,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = MiniHeader,
})
Paint(MiniTitle, function(T)
	return { TextColor3 = T.Text }
end)

local CloseX = New("TextButton", {
	Name = "CloseX",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -8, 0.5, 0),
	Size = UDim2.fromOffset(24, 24),
	BorderSizePixel = 0,
	Text = "×",
	Font = Theme.FontBold,
	TextSize = 15,
	AutoButtonColor = false,
	Parent = MiniHeader,
}, { Round() })
Paint(CloseX, function(T)
	return { BackgroundColor3 = T.Row, TextColor3 = T.Text }
end)
Press(CloseX, CloseX)

-- Слайдер 1: Количество (10..2115)
local CountLabel = New("TextLabel", {
	Position = UDim2.fromOffset(14, 38),
	Size = UDim2.new(0.55, -14, 0, 16),
	BackgroundTransparency = 1,
	Text = "Количество",
	Font = Theme.Font,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = MiniCard,
})
Paint(CountLabel, function(T)
	return { TextColor3 = T.Muted }
end)

local CountValue = New("TextLabel", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -14, 0, 38),
	Size = UDim2.new(0.45, -14, 0, 16),
	BackgroundTransparency = 1,
	Text = tostring(PtState.Count),
	Font = Theme.FontBold,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Right,
	Parent = MiniCard,
})
Paint(CountValue, function(T)
	return { TextColor3 = T.Text }
end)

local CountTrack = New("Frame", {
	Name = "CountTrack",
	Position = UDim2.fromOffset(14, 62),
	Size = UDim2.new(1, -28, 0, 7),
	BorderSizePixel = 0,
	Parent = MiniCard,
}, { Round() })
Paint(CountTrack, function(T)
	return { BackgroundColor3 = T.Off }
end)

local initCountRatio = math.clamp((PtState.Count - MIN_COUNT) / (MAX_COUNT - MIN_COUNT), 0, 1)
local CountFill = New("Frame", {
	Size = UDim2.fromScale(initCountRatio, 1),
	BorderSizePixel = 0,
	Parent = CountTrack,
}, { Round() })
Paint(CountFill, function(T)
	return { BackgroundColor3 = T.Accent }
end)

local CountThumb = New("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(initCountRatio, 0.5),
	Size = UDim2.fromOffset(18, 18),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
	ZIndex = 3,
	Parent = CountTrack,
}, { Round() })
local CountThumbScale = New("UIScale", { Scale = 1, Parent = CountThumb })

local CountHit = New("TextButton", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.new(1, 16, 0, 30),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 4,
	Parent = CountTrack,
})

-- Слайдер 2: Свечение (0.1..1.0)
local GlowLabel = New("TextLabel", {
	Position = UDim2.fromOffset(14, 88),
	Size = UDim2.new(0.55, -14, 0, 16),
	BackgroundTransparency = 1,
	Text = "Свечение",
	Font = Theme.Font,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = MiniCard,
})
Paint(GlowLabel, function(T)
	return { TextColor3 = T.Muted }
end)

local GlowValue = New("TextLabel", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -14, 0, 88),
	Size = UDim2.new(0.45, -14, 0, 16),
	BackgroundTransparency = 1,
	Text = string.format("%d%%", math.round(PtState.Glow * 100)),
	Font = Theme.FontBold,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Right,
	Parent = MiniCard,
})
Paint(GlowValue, function(T)
	return { TextColor3 = T.Text }
end)

local GlowTrack = New("Frame", {
	Name = "GlowTrack",
	Position = UDim2.fromOffset(14, 112),
	Size = UDim2.new(1, -28, 0, 7),
	BorderSizePixel = 0,
	Parent = MiniCard,
}, { Round() })
Paint(GlowTrack, function(T)
	return { BackgroundColor3 = T.Off }
end)

local initGlowRatio = math.clamp((PtState.Glow - MIN_GLOW) / (MAX_GLOW - MIN_GLOW), 0, 1)
local GlowFill = New("Frame", {
	Size = UDim2.fromScale(initGlowRatio, 1),
	BorderSizePixel = 0,
	Parent = GlowTrack,
}, { Round() })
Paint(GlowFill, function(T)
	return { BackgroundColor3 = T.Accent }
end)

local GlowThumb = New("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(initGlowRatio, 0.5),
	Size = UDim2.fromOffset(18, 18),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
	ZIndex = 3,
	Parent = GlowTrack,
}, { Round() })
local GlowThumbScale = New("UIScale", { Scale = 1, Parent = GlowThumb })

local GlowHit = New("TextButton", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.new(1, 16, 0, 30),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 4,
	Parent = GlowTrack,
})

-- Кнопка Color Picker
local ColorPickerBtn = New("TextButton", {
	Name = "ParticlesColorPickerBtn",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -12),
	Size = UDim2.new(1, -28, 0, 32),
	BorderSizePixel = 0,
	Text = "",
	AutoButtonColor = false,
	Parent = MiniCard,
}, {
	Corner(12),
	New("UIStroke", {
		Color = Color3.fromRGB(255, 255, 255),
		Thickness = 1,
		Transparency = 0.55,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}),
})
Paint(ColorPickerBtn, function(T)
	return { BackgroundColor3 = T.Row }
end)

local ColorSwatch = New("Frame", {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 10, 0.5, 0),
	Size = UDim2.fromOffset(14, 14),
	BackgroundColor3 = GetPtColor(),
	BorderSizePixel = 0,
	Parent = ColorPickerBtn,
}, { Round() })

local ColorBtnLabel = New("TextLabel", {
	Position = UDim2.fromOffset(30, 0),
	Size = UDim2.new(1, -38, 1, 0),
	BackgroundTransparency = 1,
	Text = "Color Picker",
	Font = Theme.FontBold,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = ColorPickerBtn,
})
Paint(ColorBtnLabel, function(T)
	return { TextColor3 = T.Text }
end)
Press(ColorPickerBtn, ColorPickerBtn)

Connect(ColorPickerBtn.MouseButton1Click, function()
	if D.ColorPicker and D.ColorPicker.Open then
		D.ColorPicker.Open(GetPtColor(), function(newCol)
			PtState.Color = {
				math.round(newCol.R * 255),
				math.round(newCol.G * 255),
				math.round(newCol.B * 255),
			}
			ColorSwatch.BackgroundColor3 = GetPtColor()
			SyncEmitterVisuals()
			SavePt()
		end)
	end
end)

local function ApplyCountFromRatio(ratio)
	ratio = math.clamp(ratio, 0, 1)
	local val = math.clamp(math.floor(MIN_COUNT + ratio * (MAX_COUNT - MIN_COUNT) + 0.5), MIN_COUNT, MAX_COUNT)
	PtState.Count = val
	CountValue.Text = tostring(val)
	Tween(CountFill, 0.1, { Size = UDim2.fromScale(ratio, 1) }, Quint)
	Tween(CountThumb, 0.1, { Position = UDim2.fromScale(ratio, 0.5) }, Quint)
	SyncEmitterVisuals()
end

local function ApplyGlowFromRatio(ratio)
	ratio = math.clamp(ratio, 0, 1)
	local val = math.floor((MIN_GLOW + ratio * (MAX_GLOW - MIN_GLOW)) * 100 + 0.5) / 100
	PtState.Glow = val
	GlowValue.Text = string.format("%d%%", math.round(val * 100))
	Tween(GlowFill, 0.1, { Size = UDim2.fromScale(ratio, 1) }, Quint)
	Tween(GlowThumb, 0.1, { Position = UDim2.fromScale(ratio, 0.5) }, Quint)
	SyncEmitterVisuals()
end

local activeSlider = nil
local activeInput = nil

local function UpdateSliderAt(px)
	if activeSlider == "count" then
		UpdateSliderCountByX(px)
	elseif activeSlider == "glow" then
		UpdateSliderGlowByX(px)
	end
end

function UpdateSliderCountByX(px)
	ApplyCountFromRatio((px - CountTrack.AbsolutePosition.X) / math.max(CountTrack.AbsoluteSize.X, 1))
end

function UpdateSliderGlowByX(px)
	ApplyGlowFromRatio((px - GlowTrack.AbsolutePosition.X) / math.max(GlowTrack.AbsoluteSize.X, 1))
end

Connect(CountHit.InputBegan, function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		activeSlider = "count"
		activeInput = input
		Tween(CountThumbScale, 0.15, { Scale = 1.25 }, Back)
		UpdateSliderAt(input.Position.X)
	end
end)

Connect(GlowHit.InputBegan, function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		activeSlider = "glow"
		activeInput = input
		Tween(GlowThumbScale, 0.15, { Scale = 1.25 }, Back)
		UpdateSliderAt(input.Position.X)
	end
end)

Connect(UserInputService.InputChanged, function(input)
	if activeSlider and (input == activeInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
		UpdateSliderAt(input.Position.X)
	end
end)

Connect(UserInputService.InputEnded, function(input)
	if activeSlider and (input == activeInput or input.UserInputType == Enum.UserInputType.MouseButton1) then
		activeSlider = nil
		activeInput = nil
		Tween(CountThumbScale, 0.25, { Scale = 1.0 }, Back)
		Tween(GlowThumbScale, 0.25, { Scale = 1.0 }, Back)
		SavePt()
	end
end)

local function PositionMiniAnchor()
	local vp = D.Gui.AbsoluteSize
	local mainRoot = D.Gui:FindFirstChild("Root")
	local mainW = (mainRoot and mainRoot.AbsoluteSize.X > 0) and mainRoot.AbsoluteSize.X or 520
	local mainCenterX = (mainRoot and mainRoot.AbsolutePosition.X > 0)
		and (mainRoot.AbsolutePosition.X + mainW * 0.5)
		or (vp.X * 0.5)
	local scale = math.clamp(math.min(vp.X * 0.22 / MINI_W, vp.Y * 0.52 / MINI_H), 0.6, 1.0)
	local actualW = MINI_W * scale
	local minX, maxX = actualW * 0.5 + 8, vp.X - actualW * 0.5 - 8
	local desiredX = mainCenterX + mainW * 0.5 + 12 + actualW * 0.5
	MiniAnchor.Position = UDim2.fromOffset(math.clamp(desiredX, minX, math.max(minX, maxX)), vp.Y * 0.5)
	return scale
end

if D.Keystrokes and type(D.Keystrokes.RegisterCustomizeMiniWindow) == "function" then
	D.Keystrokes.RegisterCustomizeMiniWindow("Particles", MiniAnchor)
end

-- Быстрое и синхронное с основным меню скрытие (как в Aspect ratio)
local function SetMiniOpen(open)
	if open and not D.IsOpen then
		return
	end
	if not open and not miniOpen and not MiniAnchor.Visible then
		return
	end
	if open and miniOpen and MiniAnchor.Visible then
		return
	end

	miniOpen = open and true or false
	miniToken += 1
	local tok = miniToken

	if miniOpen then
		local targetScale = PositionMiniAnchor()
		MiniAnchor.Visible = true
		MiniScale.Scale = math.max(targetScale * 0.15, 0.05)
		MiniCard.GroupTransparency = 1
		MiniCorner.CornerRadius = UDim.new(0, 110)
		Tween(MiniCard, 0.24, { GroupTransparency = 0 }, Quint)
		Tween(MiniCorner, 0.4, { CornerRadius = UDim.new(0, MINI_RADIUS) }, Quint)
		Tween(MiniScale, 0.46, { Scale = targetScale }, Back)
	else
		activeSlider = nil
		activeInput = nil
		if not open and D.ColorPicker and D.ColorPicker.Close then
			pcall(D.ColorPicker.Close)
		end
		local curScale = MiniScale.Scale
		Tween(MiniCard, 0.18, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Tween(MiniCorner, 0.2, { CornerRadius = UDim.new(0, 90) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Tween(MiniScale, 0.2, { Scale = math.max(curScale * 0.2, 0.05) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.2, function()
			if miniToken == tok and not miniOpen then
				MiniAnchor.Visible = false
			end
		end)
	end
end

local lastMainOpen = D.IsOpen
Connect(RunService.Heartbeat, function()
	if D.IsOpen ~= lastMainOpen then
		lastMainOpen = D.IsOpen
		if not D.IsOpen and miniOpen then
			SetMiniOpen(false)
		elseif D.IsOpen and miniOpen then
			PositionMiniAnchor()
		end
	elseif (miniOpen or MiniAnchor.Visible) and not D.IsOpen then
		SetMiniOpen(false)
	end
end)

Connect(CloseX.MouseButton1Click, function()
	SetMiniOpen(false)
end)

----------------------------------------------------------------
-- Строка Particles в разделе Home
----------------------------------------------------------------
HomeTab.Count = (HomeTab.Count or 0) + 1
local isMonoGlass = (D.ThemeName == "Mono")
local PtRow = New("Frame", {
	Name = "ParticlesRow",
	Size = UDim2.new(1, 0, 0, 46),
	BackgroundTransparency = PtState.Enabled and 0.3 or (isMonoGlass and 0.62 or 0.55),
	BorderSizePixel = 0,
	LayoutOrder = HomeTab.Count,
	Parent = HomeTab.Page,
}, { Corner(18) })
Paint(PtRow, function(T)
	return {
		BackgroundColor3 = T.Row,
		BackgroundTransparency = PtState.Enabled and 0.3 or ((D.ThemeName == "Mono") and 0.62 or 0.55),
	}
end)

local PtStroke = New("UIStroke", {
	Color = Color3.fromRGB(255, 255, 255),
	Thickness = 1,
	Transparency = isMonoGlass and 0.52 or 1,
	ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	Parent = PtRow,
})
Paint(PtStroke, function()
	return { Transparency = (D.ThemeName == "Mono") and 0.52 or 1 }
end)

local PtTitle = New("TextLabel", {
	Position = UDim2.fromOffset(16, 6),
	Size = UDim2.new(1, -84, 0, 20),
	BackgroundTransparency = 1,
	Text = "Particles",
	Font = Theme.Font,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = PtRow,
})
Paint(PtTitle, function(T)
	return { TextColor3 = PtState.Enabled and T.Text or T.Muted }
end)

local PtDesc = New("TextLabel", {
	Position = UDim2.fromOffset(16, 25),
	Size = UDim2.new(1, -84, 0, 14),
	BackgroundTransparency = 1,
	Text = "Светлячки по миру • количество и свечение",
	Font = Theme.Font,
	TextSize = 10,
	TextTransparency = 0.2,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = PtRow,
})
Paint(PtDesc, function(T)
	return { TextColor3 = T.Muted }
end)

local PtRowHit = New("TextButton", {
	Name = "PtRowHit",
	Size = UDim2.new(1, -60, 1, 0),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 2,
	Parent = PtRow,
})
Press(PtRowHit, PtRow)

local PtTrack = New("Frame", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -12, 0.5, 0),
	Size = UDim2.fromOffset(36, 20),
	BorderSizePixel = 0,
	ZIndex = 3,
	Parent = PtRow,
}, { Corner(10) })
Paint(PtTrack, function(T)
	return { BackgroundColor3 = PtState.Enabled and T.Accent or T.Off }
end)

local PtKnob = New("Frame", {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = PtState.Enabled and UDim2.new(1, -18, 0.5, 0) or UDim2.new(0, 2, 0.5, 0),
	Size = UDim2.fromOffset(16, 16),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
	ZIndex = 4,
	Parent = PtTrack,
}, { Corner(8) })

local PtToggleHit = New("TextButton", {
	Name = "PtToggleHit",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -4, 0.5, 0),
	Size = UDim2.fromOffset(52, 42),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 5,
	Parent = PtRow,
})
Press(PtToggleHit, PtTrack)

local function SetParticlesState(enable)
	local on = enable and true or false
	PtState.Enabled = on
	D.Flags["Home.Particles"] = on
	SavePt()

	Tween(PtTrack, 0.25, { BackgroundColor3 = on and Theme.Accent or Theme.Off })
	Tween(PtKnob, 0.35, {
		Position = on and UDim2.new(1, -18, 0.5, 0) or UDim2.new(0, 2, 0.5, 0),
	}, Back)
	Tween(PtTitle, 0.25, { TextColor3 = on and Theme.Text or T.Muted })
	Tween(PtRow, 0.25, { BackgroundTransparency = on and 0.3 or ((D.ThemeName == "Mono") and 0.62 or 0.55) })

	if on then
		CleanupParticles()
		PtState.Enabled = true
		local token = ptSession
		ptCharConn = localPlayer.CharacterAdded:Connect(function(newChar)
			if PtState.Enabled and token == ptSession then
				task.spawn(AttachToCharacter, newChar, token)
			end
		end)
		if localPlayer.Character then
			task.spawn(AttachToCharacter, localPlayer.Character, token)
		end
	else
		CleanupParticles()
	end
end

Connect(PtToggleHit.MouseButton1Click, function()
	SetParticlesState(not PtState.Enabled)
end)

Connect(PtRowHit.MouseButton1Click, function()
	if not D.IsOpen and D.Open then
		D.Open()
	end
	SetMiniOpen(not miniOpen)
end)

if PtState.Enabled then
	SetParticlesState(true)
end

Connect(D.Gui.Destroying, function()
	CleanupParticles()
	if MiniAnchor then
		MiniAnchor:Destroy()
	end
end)

print("[Dar3x] particles loaded")
