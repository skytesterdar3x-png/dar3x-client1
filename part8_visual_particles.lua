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

local PtState = {
	Enabled = false,
	Count = 120,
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

-- Светлячки вокруг игрока (лёгкий рендер без нагрузки на слабый телефон)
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
	local old = workspace:FindFirstChild("Dar3xParticlesFolder")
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
	-- Масштабируем rate так, чтобы даже при 2115 светлячках сохранялся плавный FPS
	local effectiveRate = math.clamp(PtState.Count * 0.45, 6, 420)
	ptEmitter.Rate = effectiveRate
	ptEmitter.Color = ColorSequence.new(GetPtColor())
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
			Name = "Dar3xParticlesFolder",
			Parent = workspace,
		})
	end

	ptAnchorPart = New("Part", {
		Name = "Dar3xFireflyEmitterPart",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Transparency = 1,
		Size = Vector3.new(1, 1, 1),
		CFrame = root.CFrame,
		Parent = ptFolder,
	})

	ptEmitter = New("ParticleEmitter", {
		Name = "Dar3xFireflies",
		LightEmission = 0.85,
		LightInfluence = 0,
		Texture = "rbxassetid://241594319",
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.08),
			NumberSequenceKeypoint.new(0.5, 0.22),
			NumberSequenceKeypoint.new(1, 0.05),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.15),
			NumberSequenceKeypoint.new(0.8, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(1.4, 2.8),
		Rate = 60,
		Speed = NumberRange.new(0.6, 2.2),
		SpreadAngle = Vector2.new(180, 180),
		RotSpeed = NumberRange.new(-60, 60),
		Rotation = NumberRange.new(0, 360),
		VelocityInheritance = 0,
		EmissionDirection = Enum.NormalId.Top,
		Parent = ptAnchorPart,
	})

	SyncEmitterVisuals()
	ptEmitter:Emit(math.clamp(math.floor(PtState.Count / 15), 8, 90))

	if ptHeartbeatConn then
		ptHeartbeatConn:Disconnect()
	end
	ptHeartbeatConn = RunService.Heartbeat:Connect(function()
		if not PtState.Enabled or token ~= ptSession then
			return
		end
		local char = localPlayer.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp and ptAnchorPart and ptAnchorPart.Parent then
			ptAnchorPart.CFrame = CFrame.new(hrp.Position)
		end
	end)
end

-- Мини-окно Particles (слайдер 10..2115 + кнопка Color Picker)
local MINI_W, MINI_H, MINI_RADIUS = 188, 168, 22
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

local MiniHeader = New("Frame", { Size = UDim2.new(1, 0, 0, 36), BackgroundTransparency = 1, Parent = MiniCard })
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

local CountLabel = New("TextLabel", {
	Position = UDim2.fromOffset(14, 42),
	Size = UDim2.new(0.55, -14, 0, 18),
	BackgroundTransparency = 1,
	Text = "Светлячки",
	Font = Theme.Font,
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = MiniCard,
})
Paint(CountLabel, function(T)
	return { TextColor3 = T.Muted }
end)

local CountValue = New("TextLabel", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -14, 0, 42),
	Size = UDim2.new(0.45, -14, 0, 18),
	BackgroundTransparency = 1,
	Text = tostring(PtState.Count),
	Font = Theme.FontBold,
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Right,
	Parent = MiniCard,
})
Paint(CountValue, function(T)
	return { TextColor3 = T.Text }
end)

local TrackBar = New("Frame", {
	Name = "CountTrack",
	Position = UDim2.fromOffset(14, 74),
	Size = UDim2.new(1, -28, 0, 8),
	BorderSizePixel = 0,
	Parent = MiniCard,
}, { Round() })
Paint(TrackBar, function(T)
	return { BackgroundColor3 = T.Off }
end)

local initRatio = math.clamp((PtState.Count - MIN_COUNT) / (MAX_COUNT - MIN_COUNT), 0, 1)
local ActiveFill = New("Frame", {
	Name = "ActiveFill",
	Size = UDim2.fromScale(initRatio, 1),
	BorderSizePixel = 0,
	Parent = TrackBar,
}, { Round() })
Paint(ActiveFill, function(T)
	return { BackgroundColor3 = T.Accent }
end)

local Thumb = New("Frame", {
	Name = "Thumb",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(initRatio, 0.5),
	Size = UDim2.fromOffset(22, 22),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
	ZIndex = 3,
	Parent = TrackBar,
}, {
	Round(),
	New("UIStroke", {
		Color = Color3.new(0, 0, 0),
		Thickness = 1,
		Transparency = 0.85,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}),
})
local ThumbScale = New("UIScale", { Scale = 1, Parent = Thumb })

local SliderHit = New("TextButton", {
	Name = "SliderHit",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.new(1, 16, 0, 36),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 4,
	Parent = TrackBar,
})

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
	Tween(ActiveFill, 0.14, { Size = UDim2.fromScale(ratio, 1) }, Quint)
	Tween(Thumb, 0.14, { Position = UDim2.fromScale(ratio, 0.5) }, Quint)
	SyncEmitterVisuals()
end

local slidingInput = nil
local function UpdateSliderByX(px)
	ApplyCountFromRatio((px - TrackBar.AbsolutePosition.X) / math.max(TrackBar.AbsoluteSize.X, 1))
end

Connect(SliderHit.InputBegan, function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		slidingInput = input
		Tween(ThumbScale, 0.18, { Scale = 1.28 }, Back)
		UpdateSliderByX(input.Position.X)
	end
end)
Connect(UserInputService.InputChanged, function(input)
	if slidingInput and (input == slidingInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
		UpdateSliderByX(input.Position.X)
	end
end)
Connect(UserInputService.InputEnded, function(input)
	if slidingInput and (input == slidingInput or input.UserInputType == Enum.UserInputType.MouseButton1) then
		slidingInput = nil
		Tween(ThumbScale, 0.35, { Scale = 1.0 }, Back)
		SavePt()
	end
end)

local function PositionMiniAnchor()
	local vp = D.Gui.AbsoluteSize
	local mainRoot = D.Gui:FindFirstChild("Root")
	local mainW = (mainRoot and mainRoot.AbsoluteSize.X > 0) and mainRoot.AbsoluteSize.X or 520
	local mainCenterX = (mainRoot and mainRoot.AbsolutePosition.X > 0) and (mainRoot.AbsolutePosition.X + mainW * 0.5) or (vp.X * 0.5)
	local scale = math.clamp(math.min(vp.X * 0.22 / MINI_W, vp.Y * 0.45 / MINI_H), 0.6, 1.0)
	local actualW = MINI_W * scale
	local minX, maxX = actualW * 0.5 + 8, vp.X - actualW * 0.5 - 8
	local desiredX = mainCenterX + mainW * 0.5 + 12 + actualW * 0.5
	MiniAnchor.Position = UDim2.fromOffset(math.clamp(desiredX, minX, math.max(minX, maxX)), vp.Y * 0.5)
	return scale
end

if D.Keystrokes and type(D.Keystrokes.RegisterCustomizeMiniWindow) == "function" then
	D.Keystrokes.RegisterCustomizeMiniWindow("Particles", MiniAnchor)
end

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
		local curScale = MiniScale.Scale
		Tween(MiniCard, 0.2, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Tween(MiniCorner, 0.24, { CornerRadius = UDim.new(0, 100) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Tween(MiniScale, 0.25, { Scale = math.max(curScale * 0.2, 0.05) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.26, function()
			if miniToken == tok and not miniOpen then
				MiniAnchor.Visible = false
			end
		end)
	end
end

if D.Gui then
	local mainRoot = D.Gui:FindFirstChild("Root")
	if mainRoot then
		Connect(mainRoot:GetPropertyChangedSignal("Visible"), function()
			if not mainRoot.Visible then
				SetMiniOpen(false)
			end
		end)
	end
end

Connect(RunService.Heartbeat, function()
	if (miniOpen or MiniAnchor.Visible) and not D.IsOpen then
		SetMiniOpen(false)
	end
end)

Connect(CloseX.MouseButton1Click, function()
	SetMiniOpen(false)
end)

-- Строка Particles в разделе Home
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
	Text = "Светлячки вокруг персонажа",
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
	Tween(PtTitle, 0.25, { TextColor3 = on and Theme.Text or Theme.Muted })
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
