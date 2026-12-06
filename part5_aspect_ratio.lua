-- Dar3x Client | part5_aspect_ratio.lua
-- Модуль Aspect ratio во вкладке Home: тугл ВКЛ/ВЫКЛ справа, тап по самой строке
-- открывает/закрывает мини-меню слева (<) с iPhone-анимацией и плавной подсветкой пресета.
-- Без ползунков: только выбор "Обычное", "16:10", "3:2", "4:3", "5:4", "1:1".

local D = _G.Dar3xClient
if not D or not D.AddTab or not D.Paint or not D.Util then
	warn("[Dar3x] part5_aspect_ratio: нужно ядро part1_core.lua")
	return
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer
local U = D.Util
local New, Corner, Round, Tween, Press, Connect, Quint, Back =
	U.New, U.Corner, U.Round, U.Tween, U.Press, U.Connect, U.Quint, U.Back
local Paint = D.Paint
local Theme = D.Theme

----------------------------------------------------------------
-- Состояние и сохранение (Dar3x/aspect_ratio.json)
----------------------------------------------------------------
local MIN_Y, MAX_Y = 0.30, 1.50
local BIND_NAME = "Dar3xAspectRatioModule"
local STORE_KEY = "aspect_ratio"

local PRESETS = {
	{ id = "Default", label = "Обычное", ratio = nil },
	{ id = "16:10", label = "16:10", ratio = 16 / 10 },
	{ id = "3:2", label = "3:2", ratio = 3 / 2 },
	{ id = "4:3", label = "4:3", ratio = 4 / 3 },
	{ id = "5:4", label = "5:4", ratio = 5 / 4 },
	{ id = "1:1", label = "1:1", ratio = 1 },
}

local State = {
	Enabled = false,
	Preset = "Default",
	X = 1.0,
	Y = 1.0,
}

local saved = D.Store and D.Store.Read(STORE_KEY)
if type(saved) == "table" then
	if type(saved.Enabled) == "boolean" then
		State.Enabled = saved.Enabled
	end
	if type(saved.Preset) == "string" then
		State.Preset = saved.Preset
	end
	if type(saved.X) == "number" then
		State.X = math.clamp(saved.X, 0.30, 1.50)
	end
	if type(saved.Y) == "number" then
		State.Y = math.clamp(saved.Y, MIN_Y, MAX_Y)
	end
end

local function SaveState()
	if D.Store and D.Store.Write then
		D.Store.Write(STORE_KEY, {
			Enabled = State.Enabled,
			Preset = State.Preset,
			X = State.X,
			Y = State.Y,
		})
	end
end

local function GetNativeRatio()
	local cam = workspace.CurrentCamera
	local vp = cam and cam.ViewportSize or Vector2.new(16, 9)
	if vp.Y <= 0 then
		return 16 / 9
	end
	return vp.X / vp.Y
end

local function ApplyPreset(presetId)
	State.Preset = presetId
	State.X = 1.0
	local found
	for _, p in ipairs(PRESETS) do
		if p.id == presetId then
			found = p
			break
		end
	end
	if not found or not found.ratio then
		State.Preset = "Default"
		State.Y = 1.0
	else
		State.Y = math.clamp(found.ratio / GetNativeRatio(), MIN_Y, MAX_Y)
	end
	SaveState()
end

----------------------------------------------------------------
-- Эффект камеры
----------------------------------------------------------------
local function ApplyCameraRatio()
	if not State.Enabled then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	if math.abs(State.X - 1) < 0.0001 and math.abs(State.Y - 1) < 0.0001 then
		return
	end
	cam.CFrame = cam.CFrame * CFrame.new(0, 0, 0, State.X, 0, 0, 0, State.Y, 0, 0, 0, 1)
end

pcall(function()
	RunService:UnbindFromRenderStep(BIND_NAME)
end)
RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Camera.Value + 1, ApplyCameraRatio)

----------------------------------------------------------------
-- Вкладка Home и строка Aspect ratio
----------------------------------------------------------------
local HomeTab = D.Tabs and D.Tabs[1]
if not HomeTab then
	HomeTab = D.AddTab("Home")
end

-- Создаём строку вручную, чтобы тугл справа и нажатие по остальной части строки работали раздельно
HomeTab.Count = (HomeTab.Count or 0) + 1
local Row = New("Frame", {
	Name = "AspectRatioRow",
	Size = UDim2.new(1, 0, 0, 46),
	BackgroundTransparency = State.Enabled and 0.3 or 0.55,
	BorderSizePixel = 0,
	LayoutOrder = HomeTab.Count,
	Parent = HomeTab.Page,
}, { Corner(18) })
Paint(Row, function(T)
	return { BackgroundColor3 = T.Row }
end)

local TitleLbl = New("TextLabel", {
	Position = UDim2.fromOffset(16, 6),
	Size = UDim2.new(1, -84, 0, 20),
	BackgroundTransparency = 1,
	Text = "Aspect ratio",
	Font = Theme.Font,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = Row,
})
Paint(TitleLbl, function(T)
	return { TextColor3 = State.Enabled and T.Text or T.Muted }
end)

local DescLbl = New("TextLabel", {
	Position = UDim2.fromOffset(16, 25),
	Size = UDim2.new(1, -84, 0, 14),
	BackgroundTransparency = 1,
	Text = "Нажмите для выбора • тогл вкл/выкл",
	Font = Theme.Font,
	TextSize = 10,
	TextTransparency = 0.2,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = Row,
})
Paint(DescLbl, function(T)
	return { TextColor3 = T.Muted }
end)

-- Зона нажатия по всей строке, кроме области тугла справа
local RowHit = New("TextButton", {
	Name = "RowHit",
	Size = UDim2.new(1, -60, 1, 0),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 2,
	Parent = Row,
})
Press(RowHit, Row)

-- Тугл ВКЛ/ВЫКЛ справа
local Track = New("Frame", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -12, 0.5, 0),
	Size = UDim2.fromOffset(36, 20),
	BorderSizePixel = 0,
	ZIndex = 3,
	Parent = Row,
}, { Corner(10) })
Paint(Track, function(T)
	return { BackgroundColor3 = State.Enabled and T.Accent or T.Off }
end)

local Knob = New("Frame", {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = State.Enabled and UDim2.new(1, -18, 0.5, 0) or UDim2.new(0, 2, 0.5, 0),
	Size = UDim2.fromOffset(16, 16),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
	ZIndex = 4,
	Parent = Track,
}, { Corner(8) })

local ToggleHit = New("TextButton", {
	Name = "ToggleHit",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -4, 0.5, 0),
	Size = UDim2.fromOffset(52, 42),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 5,
	Parent = Row,
})
Press(ToggleHit, Track)

local function SetAspectEnabled(on, silent)
	State.Enabled = on and true or false
	D.Flags["Home.Aspect ratio"] = State.Enabled
	SaveState()
	Tween(Track, 0.25, { BackgroundColor3 = State.Enabled and Theme.Accent or Theme.Off })
	Tween(Knob, 0.35, {
		Position = State.Enabled and UDim2.new(1, -18, 0.5, 0) or UDim2.new(0, 2, 0.5, 0),
	}, Back)
	Tween(TitleLbl, 0.25, { TextColor3 = State.Enabled and Theme.Text or Theme.Muted })
	Tween(Row, 0.25, { BackgroundTransparency = State.Enabled and 0.3 or 0.55 })
	if not silent then
		ApplyCameraRatio()
	end
end

Connect(ToggleHit.MouseButton1Click, function()
	SetAspectEnabled(not State.Enabled)
end)

----------------------------------------------------------------
-- Мини-меню слева (<) с iPhone-анимацией и подсветкой пресетов
----------------------------------------------------------------
local MINI_W, MINI_H = 196, 268
local MINI_RADIUS = 24
local miniOpen = false
local miniToken = 0

local MiniAnchor = New("Frame", {
	Name = "AspectMiniAnchor",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(MINI_W, MINI_H),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 20,
	Parent = D.Gui,
})
local MiniScale = New("UIScale", { Scale = 0.12, Parent = MiniAnchor })

local MiniCorner = Corner(MINI_RADIUS)
local MiniCard = New("CanvasGroup", {
	Name = "AspectMiniCard",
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

-- Шапка мини-меню и кнопка крестика ×
local MiniHeader = New("Frame", {
	Size = UDim2.new(1, 0, 0, 38),
	BackgroundTransparency = 1,
	Parent = MiniCard,
})

local MiniTitle = New("TextLabel", {
	Position = UDim2.fromOffset(14, 0),
	Size = UDim2.new(1, -48, 1, 0),
	BackgroundTransparency = 1,
	Text = "Aspect ratio",
	Font = Theme.FontBold,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = MiniHeader,
})
Paint(MiniTitle, function(T)
	return { TextColor3 = T.Text }
end)

local CloseBtn = New("TextButton", {
	Name = "CloseX",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -8, 0.5, 0),
	Size = UDim2.fromOffset(26, 26),
	BorderSizePixel = 0,
	Text = "×",
	Font = Theme.FontBold,
	TextSize = 16,
	AutoButtonColor = false,
	Parent = MiniHeader,
}, { Round() })
Paint(CloseBtn, function(T)
	return { BackgroundColor3 = T.Row, TextColor3 = T.Text }
end)
Press(CloseBtn, CloseBtn)

local PresetButtons = {}

local function RefreshPresetHighlight()
	for id, item in pairs(PresetButtons) do
		local selected = (State.Preset == id)
		local targetBg = selected and Theme.Accent or Theme.Row
		local targetBgT = selected and 0.08 or 0.45
		local targetTxt = selected and Theme.IconOn or Theme.Text
		local targetScale = selected and 1.04 or 1.0

		Tween(item.btn, 0.26, {
			BackgroundColor3 = targetBg,
			BackgroundTransparency = targetBgT,
		}, Quint)
		Tween(item.lbl, 0.24, { TextColor3 = targetTxt }, Quint)
		Tween(item.stroke, 0.26, {
			Color = selected and Theme.AccentSoft or Theme.DockStroke,
			Transparency = selected and 0.15 or 0.65,
		}, Quint)
		Tween(item.scale, 0.38, { Scale = targetScale }, Back)
	end
end

-- Сетка выбора соотношения сторон (без ползунков)
local Grid = New("Frame", {
	Position = UDim2.fromOffset(12, 42),
	Size = UDim2.new(1, -24, 1, -54),
	BackgroundTransparency = 1,
	Parent = MiniCard,
}, {
	New("UIGridLayout", {
		CellSize = UDim2.new(0.5, -4, 0, 66),
		CellPadding = UDim2.fromOffset(8, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})

for i, p in ipairs(PRESETS) do
	local btn = New("TextButton", {
		Name = "Preset_" .. p.id,
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = i,
		Parent = Grid,
	}, { Corner(16) })

	local sc = New("UIScale", { Scale = 1, Parent = btn })
	local st = New("UIStroke", {
		Thickness = 1.2,
		Transparency = 0.65,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = btn,
	})
	local lbl = New("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = p.label,
		Font = Theme.FontBold,
		TextSize = 14,
		Parent = btn,
	})

	PresetButtons[p.id] = { btn = btn, lbl = lbl, scale = sc, stroke = st }
	Press(btn, btn)

	Connect(btn.MouseButton1Click, function()
		ApplyPreset(p.id)
		if not State.Enabled then
			SetAspectEnabled(true)
		else
			ApplyCameraRatio()
		end
		RefreshPresetHighlight()
	end)
end

RefreshPresetHighlight()

-- Позиционируем мини-меню слева (<) от основного окна, чтобы помещалось в экран
local function PositionLeftOfMain()
	local vp = D.Gui.AbsoluteSize
	local mainRoot = D.Gui:FindFirstChild("Root")
	local mainW = (mainRoot and mainRoot.AbsoluteSize.X > 0) and mainRoot.AbsoluteSize.X or 520
	local mainCenterX = (mainRoot and mainRoot.AbsolutePosition.X > 0)
		and (mainRoot.AbsolutePosition.X + mainW * 0.5)
		or (vp.X * 0.5)

	local scale = math.clamp(math.min(vp.X * 0.24 / MINI_W, vp.Y * 0.65 / MINI_H), 0.58, 1.0)
	local actualW = MINI_W * scale
	local desiredX = mainCenterX - mainW * 0.5 - 12 - actualW * 0.5
	local minX = actualW * 0.5 + 8
	local maxX = vp.X - actualW * 0.5 - 8
	local finalX = math.clamp(desiredX, minX, math.max(minX, maxX))

	MiniAnchor.Position = UDim2.fromOffset(finalX, vp.Y * 0.5)
	return scale
end

local function SetMiniOpen(open)
	if open and not D.IsOpen then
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
		MiniCorner.CornerRadius = UDim.new(0, 120)

		Tween(MiniCard, 0.26, { GroupTransparency = 0 }, Quint)
		Tween(MiniCorner, 0.42, { CornerRadius = UDim.new(0, MINI_RADIUS) }, Quint)
		Tween(MiniScale, 0.48, { Scale = targetScale }, Back)
	else
		local curScale = MiniScale.Scale
		Tween(MiniCard, 0.22, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Tween(MiniCorner, 0.25, { CornerRadius = UDim.new(0, 110) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		Tween(MiniScale, 0.26, { Scale = math.max(curScale * 0.2, 0.05) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(0.28, function()
			if miniToken == tok and not miniOpen then
				MiniAnchor.Visible = false
			end
		end)
	end
end

-- Тап по любой части строки Aspect ratio (кроме тугла) открывает/закрывает мини-меню
Connect(RowHit.MouseButton1Click, function()
	if not D.IsOpen and D.Open then
		D.Open()
	end
	if D.ShowPage then
		D.ShowPage("Modules")
	end
	SetMiniOpen(not miniOpen)
end)

-- Крестик × в правом верхнем углу мини-меню плавно закрывает его
Connect(CloseBtn.MouseButton1Click, function()
	SetMiniOpen(false)
end)

-- При закрытии основного меню прячем мини-меню
local lastMainOpen = D.IsOpen
Connect(RunService.Heartbeat, function()
	if D.IsOpen ~= lastMainOpen then
		lastMainOpen = D.IsOpen
		if not D.IsOpen and miniOpen then
			SetMiniOpen(false)
		elseif D.IsOpen and miniOpen then
			PositionLeftOfMain()
		end
	end
end)

if workspace.CurrentCamera then
	Connect(workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"), function()
		if miniOpen then
			PositionLeftOfMain()
		end
	end)
end

-- Обновляем подсветку пресетов при волне смены темы
Connect(D.Gui.DescendantAdded, function()
	RefreshPresetHighlight()
end)

if State.Enabled then
	SetAspectEnabled(true, true)
end

-- Выгрузка вместе с ядром
Connect(D.Gui.Destroying, function()
	pcall(function()
		RunService:UnbindFromRenderStep(BIND_NAME)
	end)
	if MiniAnchor then
		MiniAnchor:Destroy()
	end
end)

print("[Dar3x] aspect ratio module loaded")
