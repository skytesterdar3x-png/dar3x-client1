-- Dar3x Client | part2_watermark.lua
--[[
	Ватермарк сверху по центру: круглый логотип, лицо игрока (с причёской и аксессуарами),
	ник, пинг и FPS. Не двигается. Включается в Settings -> Water mark (по умолчанию выключен).
	Это вторая система открытия меню: нажатие на ватермарк открывает и закрывает меню.
	Если меню закрывает ватермарк, нажатие по этому месту меню тоже закрывает меню.
	Вместе с iOS Strip включить нельзя: появится мини-окно "404 Отключите iOS Strip".
	Если ник длинный, шрифт уменьшается, а ватермарк не растягивается.
	Цвета берутся из выбранной темы клиента и меняются вместе с волной.
]]

local D = _G.Dar3xClient
if not D or not D.Settings or not D.Paint or not D.ShowError then
	warn("[Dar3x] part2_watermark: нужно ядро part1_core.lua v0.9.0 или новее")
	return
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local TextService = game:GetService("TextService")
local Stats = game:GetService("Stats")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local Paint = D.Paint

----------------------------------------------------------------
-- Настройки
----------------------------------------------------------------
local LOGO_ID = "rbxassetid://77813700068224"
local USE_DISPLAY_NAME = false -- false: ник аккаунта, true: отображаемое имя
local MAX_NAME_W = 96          -- максимальная ширина ника, дальше шрифт уменьшается
local NAME_MAX_SIZE = 14
local NAME_MIN_SIZE = 9
local FONT = Enum.Font.GothamMedium

----------------------------------------------------------------
-- Интерфейс
----------------------------------------------------------------
local old = PlayerGui:FindFirstChild("Dar3xWatermark")
if old then
	old:Destroy()
end

local Gui = Instance.new("ScreenGui")
Gui.Name = "Dar3xWatermark"
Gui.ResetOnSpawn = false
Gui.IgnoreGuiInset = false -- начинается под верхней панелью Roblox
Gui.DisplayOrder = 998
Gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
Gui.Parent = PlayerGui

-- группа нужна, чтобы плавно показывать и скрывать весь ватермарк сразу
local Fade = Instance.new("CanvasGroup")
Fade.Name = "Fade"
Fade.AnchorPoint = Vector2.new(0.5, 0)
Fade.Position = UDim2.new(0.5, 0, 0, -4)
Fade.Size = UDim2.fromOffset(420, 52)
Fade.BackgroundTransparency = 1
Fade.GroupTransparency = 1
Fade.Visible = false
Fade.Parent = Gui

local Pill = Instance.new("Frame")
Pill.Name = "Pill"
Pill.AnchorPoint = Vector2.new(0.5, 0)
Pill.Position = UDim2.new(0.5, 0, 0, 6)
Pill.Size = UDim2.fromOffset(0, 40)
Pill.AutomaticSize = Enum.AutomaticSize.X
Pill.BackgroundTransparency = 0.12
Pill.BorderSizePixel = 0
Pill.Parent = Fade

do
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = Pill

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 12)
	pad.Parent = Pill

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = Pill
end

local PillStroke = Instance.new("UIStroke")
PillStroke.Thickness = 1
PillStroke.Transparency = 0.35
PillStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
PillStroke.Parent = Pill

Paint(Pill, function(T)
	return { BackgroundColor3 = T.Bg }
end)
Paint(PillStroke, function(T)
	return { Color = T.DockStroke }
end)

local function Round(inst)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = inst
end

-- 1. круглый логотип
local Logo = Instance.new("ImageLabel")
Logo.Name = "Logo"
Logo.Size = UDim2.fromOffset(28, 28)
Logo.BorderSizePixel = 0
Logo.Image = LOGO_ID
Logo.ScaleType = Enum.ScaleType.Crop
Logo.LayoutOrder = 1
Logo.Parent = Pill
Round(Logo)
Paint(Logo, function(T)
	return { BackgroundColor3 = T.Accent }
end)

-- 2. лицо игрока (аватар по плечи: волосы, очки, маски и т.д. тоже видны)
local Face = Instance.new("ImageLabel")
Face.Name = "Face"
Face.Size = UDim2.fromOffset(28, 28)
Face.BorderSizePixel = 0
Face.ScaleType = Enum.ScaleType.Crop
Face.LayoutOrder = 2
Face.Parent = Pill
Round(Face)
Paint(Face, function(T)
	return { BackgroundColor3 = T.Row }
end)

task.spawn(function()
	for _ = 1, 6 do
		local ok, content, ready = pcall(function()
			return Players:GetUserThumbnailAsync(
				LocalPlayer.UserId,
				Enum.ThumbnailType.HeadShot,
				Enum.ThumbnailSize.Size100x100
			)
		end)
		if ok and content then
			Face.Image = content
			if ready then
				break
			end
		end
		task.wait(1)
	end
end)

-- 3. ник: если длинный, шрифт уменьшается, а ширина остаётся в пределах
local NameLabel = Instance.new("TextLabel")
NameLabel.Name = "Name"
NameLabel.BackgroundTransparency = 1
NameLabel.Font = FONT
NameLabel.TextXAlignment = Enum.TextXAlignment.Left
NameLabel.TextTruncate = Enum.TextTruncate.AtEnd
NameLabel.LayoutOrder = 3
NameLabel.Parent = Pill
Paint(NameLabel, function(T)
	return { TextColor3 = T.Text }
end)

local function FitName(text)
	local size = NAME_MAX_SIZE
	local width
	while true do
		width = TextService:GetTextSize(text, size, FONT, Vector2.new(1000, 40)).X
		if width <= MAX_NAME_W or size <= NAME_MIN_SIZE then
			break
		end
		size -= 1
	end
	NameLabel.Text = text
	NameLabel.TextSize = size
	NameLabel.Size = UDim2.fromOffset(math.min(width, MAX_NAME_W) + 2, 20)
end
FitName(USE_DISPLAY_NAME and LocalPlayer.DisplayName or LocalPlayer.Name)

-- 4 и 5. пинг и FPS (ширина фиксированная, чтобы ватермарк не дёргался)
local function StatLabel(name, width, order, text)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromOffset(width, 20)
	l.Font = FONT
	l.TextSize = 13
	l.Text = text
	l.TextXAlignment = Enum.TextXAlignment.Center
	l.LayoutOrder = order
	l.Parent = Pill
	Paint(l, function(T)
		return { TextColor3 = T.Text }
	end)
	return l
end
local PingLabel = StatLabel("Ping", 48, 4, "0 ms")
local FpsLabel = StatLabel("Fps", 58, 5, "0 FPS")

----------------------------------------------------------------
-- Обновление пинга и FPS (два раза в секунду)
----------------------------------------------------------------
local function GetPing()
	local ok, v = pcall(function()
		return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
	end)
	if ok and type(v) == "number" then
		return math.floor(v + 0.5)
	end
	local ok2, p = pcall(function()
		return LocalPlayer:GetNetworkPing()
	end)
	if ok2 and type(p) == "number" then
		return math.floor(p * 1000 + 0.5)
	end
	return 0
end

local frames, elapsed = 0, 0
local conn = RunService.RenderStepped:Connect(function(dt)
	if not Fade.Visible then
		frames, elapsed = 0, 0
		return
	end
	frames += 1
	elapsed += dt
	if elapsed >= 0.5 then
		FpsLabel.Text = math.floor(frames / elapsed + 0.5) .. " FPS"
		PingLabel.Text = GetPing() .. " ms"
		frames, elapsed = 0, 0
	end
end)

----------------------------------------------------------------
-- Показ, скрытие и открытие меню нажатием (переключатель Water mark в Settings)
----------------------------------------------------------------
local enabled = false

-- прозрачная зона нажатия поверх меню: ватермарк нажимается, даже если меню его закрывает
local oldHit = PlayerGui:FindFirstChild("Dar3xWatermarkHit")
if oldHit then
	oldHit:Destroy()
end

local HitGui = Instance.new("ScreenGui")
HitGui.Name = "Dar3xWatermarkHit"
HitGui.ResetOnSpawn = false
HitGui.IgnoreGuiInset = false
HitGui.DisplayOrder = 1000 -- выше меню (999)
HitGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
HitGui.Parent = PlayerGui

local Catch = Instance.new("TextButton")
Catch.Name = "Catch"
Catch.AnchorPoint = Vector2.new(0.5, 0)
Catch.Position = UDim2.new(0.5, 0, 0, 14) -- 8 (Fade) + 6 (Pill)
Catch.Size = UDim2.fromOffset(120, 40)
Catch.BackgroundTransparency = 1
Catch.Text = ""
Catch.AutoButtonColor = false
Catch.Visible = false
Catch.Parent = HitGui

local function SyncCatch()
	Catch.Size = UDim2.fromOffset(Pill.AbsoluteSize.X, Pill.AbsoluteSize.Y)
end
Pill:GetPropertyChangedSignal("AbsoluteSize"):Connect(SyncCatch)
SyncCatch()

-- анимация нажатия на ватермарк
local PillScale = Instance.new("UIScale")
PillScale.Parent = Pill
Catch.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch then
		TweenService:Create(PillScale, TweenInfo.new(0.12), { Scale = 0.94 }):Play()
	end
end)
Catch.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.Touch then
		TweenService:Create(PillScale, TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	end
end)

-- нажатие открывает меню, а если оно открыто, закрывает
Catch.MouseButton1Click:Connect(function()
	D.Toggle()
end)

local function SetEnabled(on)
	enabled = on and true or false
	Catch.Visible = enabled
	if enabled then
		Fade.Visible = true
		TweenService:Create(Fade, TweenInfo.new(0.45, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			GroupTransparency = 0,
			Position = UDim2.new(0.5, 0, 0, 8),
		}):Play()
	else
		local tw = TweenService:Create(Fade, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			GroupTransparency = 1,
			Position = UDim2.new(0.5, 0, 0, -4),
		})
		tw:Play()
		tw.Completed:Connect(function()
			if not enabled then
				Fade.Visible = false
			end
		end)
	end
end

-- по умолчанию выключен; включить можно только когда iOS Strip отключён
D.Settings:AddToggle("Water mark", false, SetEnabled, "Ватермарк сверху: нажатие открывает и закрывает меню", function(want)
	if want and D.Flags["Settings.iOS Strip"] then
		return false, "404 Отключите iOS Strip"
	end
	return true
end)

-- выгрузка вместе с клиентом
if D.Gui then
	D.Gui.Destroying:Connect(function()
		conn:Disconnect()
		Gui:Destroy()
		HitGui:Destroy()
	end)
end

print("[Dar3x] watermark loaded")
