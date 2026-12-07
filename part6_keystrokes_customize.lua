-- Dar3x Client | part6_keystrokes_customize.lua
-- Во вкладке Home:
-- 1) Keystrokes: тугл справа + тап по строке открывает мини-меню слева (<) с iPhone-анимацией и крестиком ×.
--    Внутри мини-меню только слайдер размера (меньше/больше) с iPhone-анимацией ползунка.
-- 2) Customize features ->: скрывает и блокирует меню, плавно затемняет экран, блокирует поворот камеры
--    и лишние кнопки, даёт двигать элементы на экране (тап по Keystrokes открывает его меню размера),
--    а кнопка Exit в правом нижнем углу (>) возвращает всё в норму.

local D = _G.Dar3xClient
if not D or not D.AddTab or not D.Paint or not D.Util then
	warn("[Dar3x] part6_keystrokes_customize: нужно ядро part1_core.lua")
	return
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local LocalPlayer = Players.LocalPlayer
local U = D.Util
local New, Corner, Round, Tween, Press, Connect, Quint, Back =
	U.New, U.Corner, U.Round, U.Tween, U.Press, U.Connect, U.Quint, U.Back
local Paint = D.Paint
local Theme = D.Theme

----------------------------------------------------------------
-- Сохранение настроек Keystrokes и позиций элементов
----------------------------------------------------------------
local KS_STORE = "keystrokes"
local MIN_SCALE, MAX_SCALE = 0.55, 1.45

local KsState = {
	Enabled = false,
	Scale = 1.0,
	PosXScale = 0.84,
	PosYScale = 0.52,
	Positions = {},
}

local saved = D.Store and D.Store.Read(KS_STORE)
if type(saved) == "table" then
	if type(saved.Enabled) == "boolean" then
		KsState.Enabled = saved.Enabled
	end
	if type(saved.Scale) == "number" then
		KsState.Scale = math.clamp(saved.Scale, MIN_SCALE, MAX_SCALE)
	end
	if type(saved.PosXScale) == "number" then
		KsState.PosXScale = math.clamp(saved.PosXScale, 0.05, 0.95)
	end
	if type(saved.PosYScale) == "number" then
		KsState.PosYScale = math.clamp(saved.PosYScale, 0.08, 0.92)
	end
	if type(saved.Positions) == "table" then
		KsState.Positions = saved.Positions
	end
end

local function SaveKs()
	if D.Store and D.Store.Write then
		D.Store.Write(KS_STORE, KsState)
	end
end

----------------------------------------------------------------
-- Вкладка Home
----------------------------------------------------------------
local HomeTab = D.Tabs and D.Tabs[1]
if not HomeTab then
	HomeTab = D.AddTab("Home")
end

----------------------------------------------------------------
-- Режим кастомизации и блокировка камеры/кнопок/меню
----------------------------------------------------------------
local Customizing = false
local DimToken = 0
local CustomFeatures = {} -- { [id] = { frame = ..., onTap = ... } }

local DimOverlay = New("Frame", {
	Name = "CustomizeDimOverlay",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Visible = false,
	Active = true,
	ZIndex = 12,
	Parent = D.Gui,
})

-- Кнопка Exit в правом нижнем углу (>) в стиле Dar3x
local ExitWrap = New("Frame", {
	Name = "CustomizeExitWrap",
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -20, 1, -20),
	Size = UDim2.fromOffset(104, 42),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 30,
	Parent = D.Gui,
})
local ExitScale = New("UIScale", { Scale = 0.2, Parent = ExitWrap })

local ExitCard = New("CanvasGroup", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	GroupTransparency = 1,
	Parent = ExitWrap,
}, { Corner(16) })

local ExitBg = New("Frame", {
	Size = UDim2.fromScale(1, 1),
	BorderSizePixel = 0,
	Parent = ExitCard,
})
Paint(ExitBg, function(T)
	return { BackgroundColor3 = T.Bg, BackgroundTransparency = math.clamp(T.BgT + 0.04, 0, 0.4) }
end, false, true)

local ExitStroke = New("UIStroke", {
	Thickness = 1.2,
	Transparency = 0.25,
	ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	Parent = ExitCard,
})
Paint(ExitStroke, function(T)
	return { Color = T.DockStroke }
end)

local ExitBtn = New("TextButton", {
	Name = "ExitButton",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Text = "Exit",
	Font = Theme.FontBold,
	TextSize = 14,
	AutoButtonColor = false,
	Parent = ExitCard,
})
Paint(ExitBtn, function(T)
	return { TextColor3 = T.Text }
end)
Press(ExitBtn, ExitCard)

local LOCK_ACTION = "Dar3xBlockCameraAndInputs"
local savedCameraType = nil

local function SetCameraAndInputLocked(locked)
	local cam = workspace.CurrentCamera
	if locked then
		if cam and not savedCameraType then
			savedCameraType = cam.CameraType
			if cam.CameraType == Enum.CameraType.Custom then
				cam.CameraType = Enum.CameraType.Scriptable
			end
		end
		pcall(function()
			ContextActionService:BindActionAtPriority(
				LOCK_ACTION,
				function()
					return Enum.ContextActionResult.Sink
				end,
				false,
				Enum.ContextActionPriority.High.Value + 500,
				Enum.UserInputType.Touch,
				Enum.UserInputType.MouseMovement,
				Enum.UserInputType.MouseButton1,
				Enum.UserInputType.MouseButton2
			)
		end)
	else
		pcall(function()
			ContextActionService:UnbindAction(LOCK_ACTION)
		end)
		if cam and savedCameraType then
			if cam.CameraType == Enum.CameraType.Scriptable then
				cam.CameraType = savedCameraType
			end
			savedCameraType = nil
		end
	end
end

-- Перехват попыток открыть меню пока активен режим Customize features
local origOpen, origToggle, origOpenPage = D.Open, D.Toggle, D.OpenPage
D.Open = function(...)
	if Customizing then
		return
	end
	return origOpen(...)
end
D.Toggle = function(...)
	if Customizing then
		return
	end
	return origToggle(...)
end
D.OpenPage = function(...)
	if Customizing then
		return
	end
	return origOpenPage(...)
end

local SetKsMiniOpen -- объявляем заранее

local function SetCustomizeMode(active)
	if Customizing == active then
		return
	end
	Customizing = active
	DimToken += 1
	local tok = DimToken

	if active then
		if D.IsOpen and origToggle then
			origToggle()
		end
		SetCameraAndInputLocked(true)

		DimOverlay.Visible = true
		Tween(DimOverlay, 0.35, { BackgroundTransparency = 0.42 }, Quint)

		ExitWrap.Visible = true
		ExitScale.Scale = 0.2
		ExitCard.GroupTransparency = 1
		Tween(ExitCard, 0.24, { GroupTransparency = 0 }, Quint)
		Tween(ExitScale, 0.45, { Scale = 1 }, Back)
	else
		SetCameraAndInputLocked(false)
		if SetKsMiniOpen then
			SetKsMiniOpen(false)
		end

		Tween(DimOverlay, 0.35, { BackgroundTransparency = 1 }, Quint)
		Tween(ExitCard, 0.2, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Tween(ExitScale, 0.22, { Scale = 0.25 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

		task.delay(0.36, function()
			if DimToken == tok and not Customizing then
				DimOverlay.Visible = false
				ExitWrap.Visible = false
			end
		end)
	end
end

Connect(ExitBtn.MouseButton1Click, function()
	SetCustomizeMode(false)
end)

----------------------------------------------------------------
-- Контейнер Keystrokes на экране + перетаскивание
----------------------------------------------------------------
local KsHud = New("Frame", {
	Name = "Dar3xKeystrokesHud",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(KsState.PosXScale, KsState.PosYScale),
	Size = UDim2.fromOffset(132, 118),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 15,
	Parent = D.Gui,
})
local KsHudScale = New("UIScale", { Scale = KsState.Scale, Parent = KsHud })

-- Прозрачная интерактивная зона поверх HUD для перетаскивания и тапа
local KsInteract = New("TextButton", {
	Name = "KsInteract",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Text = "",
	AutoButtonColor = false,
	ZIndex = 25,
	Parent = KsHud,
})

-- Базовый каркас кейстроукса (заменится на твой код через D.SetKeystrokesContent)
local KsPreview = New("Frame", {
	Name = "KsPreview",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Parent = KsHud,
})

local function MakeKeyBox(labelText, x, y, w, h)
	local box = New("Frame", {
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(w, h),
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
		Parent = KsPreview,
	}, { Corner(10) })
	Paint(box, function(T)
		return { BackgroundColor3 = T.Bg }
	end)
	local st = New("UIStroke", {
		Thickness = 1,
		Transparency = 0.4,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = box,
	})
	Paint(st, function(T)
		return { Color = T.DockStroke }
	end)
	local lbl = New("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = labelText,
		Font = Theme.FontBold,
		TextSize = 13,
		Parent = box,
	})
	Paint(lbl, function(T)
		return { TextColor3 = T.Text }
	})
end

MakeKeyBox("W", 48, 4, 36, 32)
MakeKeyBox("A", 8, 40, 36, 32)
MakeKeyBox("S", 48, 40, 36, 32)
MakeKeyBox("D", 88, 40, 36, 32)
MakeKeyBox("——", 8, 76, 116, 22)

local function RefreshKsVisibility()
	KsHud.Visible = KsState.Enabled and true or false
	KsHudScale.Scale = KsState.Scale
end

-- Универсальный хелпер для перетаскивания и тапа любого экранного элемента в режиме Customize
local function AttachCustomizable(id, frame, onTap)
	CustomFeatures[id] = { frame = frame, onTap = onTap }
	local savedPos = KsState.Positions[id]
	if type(savedPos) == "table" and type(savedPos.x) == "number" and type(savedPos.y) == "number" then
		frame.Position = UDim2.fromScale(math.clamp(savedPos.x, 0.05, 0.95), math.clamp(savedPos.y, 0.08, 0.92))
	end

	local activeInput, dragStart, origPos, moved
	Connect(frame.InputBegan, function(input)
		if not Customizing then
			return
		end
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			activeInput = input
			dragStart = input.Position
			origPos = frame.Position
			moved = false
		end
	end)

	Connect(UserInputService.InputChanged, function(input)
		if activeInput and Customizing and (input == activeInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
			local delta = input.Position - dragStart
			if delta.Magnitude > 6 then
				moved = true
			end
			if moved then
				local vp = D.Gui.AbsoluteSize
				local curX = origPos.X.Scale * vp.X + origPos.X.Offset + delta.X
				local curY = origPos.Y.Scale * vp.Y + origPos.Y.Offset + delta.Y
				local sx = math.clamp(curX / math.max(vp.X, 1), 0.05, 0.95)
				local sy = math.clamp(curY / math.max(vp.Y, 1), 0.08, 0.92)
				frame.Position = UDim2.fromScale(sx, sy)
			end
		end
	end)

	Connect(UserInputService.InputEnded, function(input)
		if activeInput and (input == activeInput or input.UserInputType == Enum.UserInputType.MouseButton1) then
			local wasMoved = moved
			activeInput = nil
			moved = false
			if not Customizing then
				return
			end
			if wasMoved then
				KsState.Positions[id] = { x = frame.Position.X.Scale, y = frame.Position.Y.Scale }
				if id == "Keystrokes" then
					KsState.PosXScale = frame.Position.X.Scale
					KsState.PosYScale = frame.Position.Y.Scale
				end
				SaveKs()
			elseif onTap then
				onTap()
			end
		end
	end)
end

AttachCustomizable("Keystrokes", KsHud, function()
	if SetKsMiniOpen then
		SetKsMiniOpen(not (D.IsKsMiniOpen and D.IsKsMiniOpen()))
	end
end)

----------------------------------------------------------------
-- Мини-меню настроек Keystrokes слева (<) — только слайдер размера
-- с iPhone-анимацией открытия/закрытия и ползунка
----------------------------------------------------------------
local MINI_W, MINI_H = 188, 134
local MINI_RADIUS = 22
local miniOpen = false
local miniToken = 0

D.IsKsMiniOpen = function()
	return miniOpen
end

local MiniAnchor = New("Frame", {
	Name = "KeystrokesMiniAnchor",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(MINI_W, MINI_H),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 28,
	Parent = D.Gui,
})
local MiniScale = New("UIScale", { Scale = 0.12, Parent = MiniAnchor })

local MiniCorner = Corner(MINI_RADIUS)
local MiniCard = New("CanvasGroup", {
	Name = "KeystrokesMiniCard",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	GroupTransparency = 1,
	Parent = MiniAnchor,
}, { MiniCorner })

local MiniBg = New("Frame", {
	Size = UDim2.fromScale(1, 1),
	BorderSizePixel = 0,
	Parent = MiniCard,
})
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

local MiniHeader = New("Frame", {
	Size = UDim2.new(1, 0, 0, 36),
	BackgroundTransparency = 1,
	Parent = MiniCard,
})

local MiniTitle = New("TextLabel", {
	Position = UDim2.fromOffset(14, 0),
	Size = UDim2.new(1, -44, 1, 0),
	BackgroundTransparency = 1,
	Text = "Keystrokes",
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

-- Слайдер размера с iPhone-анимацией ползунка
local SizeLabel = New("TextLabel", {
	Position = UDim2.fromOffset(14, 42),
	Size = UDim2.new(0.55, -14, 0, 18),
	BackgroundTransparency = 1,
	Text = "Размер",
	Font = Theme.Font,
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = MiniCard,
})
Paint(SizeLabel, function(T)
	return { TextColor3 = T.Muted }
end)

local SizeValue = New("TextLabel", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -14, 0, 42),
	Size = UDim2.new(0.45, -14, 0, 18),
	BackgroundTransparency = 1,
	Text = string.format("%d%%", math.round(KsState.Scale * 100)),
	Font = Theme.FontBold,
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Right,
	Parent = MiniCard,
})
Paint(SizeValue, function(T)
	return { TextColor3 = T.Text }
end)

local TrackBar = New("Frame", {
	Name = "SizeTrack",
	Position = UDim2.fromOffset(14, 74),
	Size = UDim2.new(1, -28, 0, 8),
	BorderSizePixel = 0,
	Parent = MiniCard,
}, { Round() })
Paint(TrackBar, function(T)
	return { BackgroundColor3 = T.Off }
end)

local initRatio = math.clamp((KsState.Scale - MIN_SCALE) / (MAX_SCALE - MIN_SCALE), 0, 1)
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

local function ApplyScaleFromRatio(ratio, smoothThumb)
	ratio = math.clamp(ratio, 0, 1)
	local sc = MIN_SCALE + ratio * (MAX_SCALE - MIN_SCALE)
	sc = math.floor(sc * 100 + 0.5) / 100
	KsState.Scale = sc
	KsHudScale.Scale = sc
	SizeValue.Text = string.format("%d%%", math.round(sc * 100))

	if smoothThumb then
		Tween(ActiveFill, 0.14, { Size = UDim2.fromScale(ratio, 1) }, Quint)
		Tween(Thumb, 0.14, { Position = UDim2.fromScale(ratio, 0.5) }, Quint)
	else
		ActiveFill.Size = UDim2.fromScale(ratio, 1)
		Thumb.Position = UDim2.fromScale(ratio, 0.5)
	end
end

local slidingInput = nil
local function UpdateSliderByX(px)
	local absX = TrackBar.AbsolutePosition.X
	local absW = math.max(TrackBar.AbsoluteSize.X, 1)
	ApplyScaleFromRatio((px - absX) / absW, true)
end

Connect(SliderHit.InputBegan, function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		slidingInput = input
		-- iPhone-эффект увеличения ползунка при захвате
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
		SaveKs()
	end
end)

local function PositionLeftOfMain()
	local vp = D.Gui.AbsoluteSize
	local mainRoot = D.Gui:FindFirstChild("Root")
	local mainW = (mainRoot and mainRoot.AbsoluteSize.X > 0) and mainRoot.AbsoluteSize.X or 520
	local mainCenterX = (mainRoot and mainRoot.AbsolutePosition.X > 0)
		and (mainRoot.AbsolutePosition.X + mainW * 0.5)
		or (vp.X * 0.5)

	local scale = math.clamp(math.min(vp.X * 0.22 / MINI_W, vp.Y * 0.42 / MINI_H), 0.6, 1.0)
	local actualW = MINI_W * scale
	local desiredX = mainCenterX - mainW * 0.5 - 12 - actualW * 0.5
	local minX = actualW * 0.5 + 8
	local maxX = vp.X - actualW * 0.5 - 8
	local finalX = Customizing
		and math.clamp(vp.X * 0.25, minX, math.max(minX, maxX))
		or math.clamp(desiredX, minX, math.max(minX, maxX))

	MiniAnchor.Position = UDim2.fromOffset(finalX, vp.Y * 0.5)
	return scale
end

SetKsMiniOpen = function(open)
	if open and not (D.IsOpen or Customizing) then
		return
	end
	if miniOpen == open and MiniAnchor.Visible == open then
		return
	end
	miniOpen = open
	miniToken += 1
	local tok = miniToken

	if open then
		local targetScale = PositionLeftOfMain()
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

Connect(CloseX.MouseButton1Click, function()
	SetKsMiniOpen(false)
end)

----------------------------------------------------------------
-- Строка Keystrokes и кнопка Customize features -> в Home
----------------------------------------------------------------
HomeTab.Count = (HomeTab.Count or 0) + 1
local KsRow = New("Frame", {
	Name = "KeystrokesRow",
	Size = UDim2.new(1, 0, 0, 46),
	BackgroundTransparency = KsState.Enabled and 0.3 or 0.55,
	BorderSizePixel = 0,
	LayoutOrder = HomeTab.Count,
	Parent = HomeTab.Page,
}, { Corner(18) })
Paint(KsRow, function(T)
	return { BackgroundColor3 = T.Row }
end)

local KsTitle = New("TextLabel", {
	Position = UDim2.fromOffset(16, 6),
	Size = UDim2.new(1, -84, 0, 20),
	BackgroundTransparency = 1,
	Text = "Keystrokes",
	Font = Theme.Font,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = KsRow,
})
Paint(KsTitle, function(T)
	return { TextColor3 = KsState.Enabled and T.Text or T.Muted }
end)

local KsDesc = New("TextLabel", {
	Position = UDim2.fromOffset(16, 25),
	Size = UDim2.new(1, -84, 0, 14),
	BackgroundTransparency = 1,
	Text = "Тап для размера • тугл вкл/выкл",
	Font = Theme.Font,
	TextSize = 10,
	TextTransparency = 0.2,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = KsRow,
})
Paint(KsDesc, function(T)
	return { TextColor3 = T.Muted }
end)

local KsRowHit = New("TextButton", {
	Name = "KsRowHit",
	Size = UDim2.new(1, -60, 1, 0),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 2,
	Parent = KsRow,
})
Press(KsRowHit, KsRow)

local KsTrack = New("Frame", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -12, 0.5, 0),
	Size = UDim2.fromOffset(36, 20),
	BorderSizePixel = 0,
	ZIndex = 3,
	Parent = KsRow,
}, { Corner(10) })
Paint(KsTrack, function(T)
	return { BackgroundColor3 = KsState.Enabled and T.Accent or T.Off }
end)

local KsKnob = New("Frame", {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = KsState.Enabled and UDim2.new(1, -18, 0.5, 0) or UDim2.new(0, 2, 0.5, 0),
	Size = UDim2.fromOffset(16, 16),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
	ZIndex = 4,
	Parent = KsTrack,
}, { Corner(8) })

local KsToggleHit = New("TextButton", {
	Name = "KsToggleHit",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -4, 0.5, 0),
	Size = UDim2.fromOffset(52, 42),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 5,
	Parent = KsRow,
})
Press(KsToggleHit, KsTrack)

local function SetKsEnabled(on)
	KsState.Enabled = on and true or false
	D.Flags["Home.Keystrokes"] = KsState.Enabled
	SaveKs()
	RefreshKsVisibility()
	Tween(KsTrack, 0.25, { BackgroundColor3 = KsState.Enabled and Theme.Accent or Theme.Off })
	Tween(KsKnob, 0.35, {
		Position = KsState.Enabled and UDim2.new(1, -18, 0.5, 0) or UDim2.new(0, 2, 0.5, 0),
	}, Back)
	Tween(KsTitle, 0.25, { TextColor3 = KsState.Enabled and Theme.Text or Theme.Muted })
	Tween(KsRow, 0.25, { BackgroundTransparency = KsState.Enabled and 0.3 or 0.55 })
end

Connect(KsToggleHit.MouseButton1Click, function()
	SetKsEnabled(not KsState.Enabled)
end)

Connect(KsRowHit.MouseButton1Click, function()
	if not D.IsOpen and D.Open then
		D.Open()
	end
	if D.ShowPage then
		D.ShowPage("Modules")
	end
	SetKsMiniOpen(not miniOpen)
end)

-- Кнопка Customize features ->
HomeTab.Count = (HomeTab.Count or 0) + 1
local CustRow = New("Frame", {
	Name = "CustomizeFeaturesRow",
	Size = UDim2.new(1, 0, 0, 46),
	BackgroundTransparency = 0.55,
	BorderSizePixel = 0,
	LayoutOrder = HomeTab.Count,
	Parent = HomeTab.Page,
}, { Corner(18) })
Paint(CustRow, function(T)
	return { BackgroundColor3 = T.Row }
end)

local CustTitle = New("TextLabel", {
	Position = UDim2.fromOffset(16, 6),
	Size = UDim2.new(1, -48, 0, 20),
	BackgroundTransparency = 1,
	Text = "Customize features",
	Font = Theme.Font,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = CustRow,
})
Paint(CustTitle, function(T)
	return { TextColor3 = T.Text }
end)

local CustDesc = New("TextLabel", {
	Position = UDim2.fromOffset(16, 25),
	Size = UDim2.new(1, -48, 0, 14),
	BackgroundTransparency = 1,
	Text = "Расположение элементов на экране",
	Font = Theme.Font,
	TextSize = 10,
	TextTransparency = 0.2,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = CustRow,
})
Paint(CustDesc, function(T)
	return { TextColor3 = T.Muted }
end)

local CustArrow = New("TextLabel", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -14, 0.5, 0),
	Size = UDim2.fromOffset(22, 18),
	BackgroundTransparency = 1,
	Text = "->",
	Font = Theme.FontBold,
	TextSize = 13,
	Parent = CustRow,
})
Paint(CustArrow, function(T)
	return { TextColor3 = T.Accent }
end)

local CustHit = New("TextButton", {
	Name = "CustHit",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 2,
	Parent = CustRow,
})
Press(CustHit, CustRow)

Connect(CustHit.MouseButton1Click, function()
	SetCustomizeMode(true)
end)

----------------------------------------------------------------
-- Публичный API для подключения твоего кода Keystrokes и HUD-фич
----------------------------------------------------------------
D.Keystrokes = {
	GetScale = function()
		return KsState.Scale
	end,
	IsEnabled = function()
		return KsState.Enabled
	end,
	SetEnabled = function(on)
		SetKsEnabled(on)
	end,
	SetContent = function(guiObj)
		if typeof(guiObj) ~= "Instance" then
			return
		end
		KsPreview:ClearAllChildren()
		guiObj.Parent = KsPreview
	end,
	RegisterFeature = function(id, frame, onTap)
		AttachCustomizable(id, frame, onTap)
	end,
}

local lastMainOpen = D.IsOpen
Connect(RunService.Heartbeat, function()
	if D.IsOpen ~= lastMainOpen then
		lastMainOpen = D.IsOpen
		if not D.IsOpen and miniOpen and not Customizing then
			SetKsMiniOpen(false)
		elseif D.IsOpen and miniOpen then
			PositionLeftOfMain()
		end
	end
end)

if KsState.Enabled then
	RefreshKsVisibility()
end

Connect(D.Gui.Destroying, function()
	SetCameraAndInputLocked(false)
	if MiniAnchor then
		MiniAnchor:Destroy()
	end
	if DimOverlay then
		DimOverlay:Destroy()
	end
	if ExitWrap then
		ExitWrap:Destroy()
	end
	if KsHud then
		KsHud:Destroy()
	end
end)

print("[Dar3x] keystrokes & customize module loaded")
