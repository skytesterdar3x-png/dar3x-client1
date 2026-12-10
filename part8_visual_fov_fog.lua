-- Dar3x Client | part8_visual_fov_fog.lua
local D = _G.Dar3xClient
if not D or not D.AddTab or not D.Paint or not D.Util then
	return
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")

local LocalPlayer = Players.LocalPlayer
local U = D.Util
local New, Corner, Round, Tween, Press, Connect, Quint, Back =
	U.New, U.Corner, U.Round, U.Tween, U.Press, U.Connect, U.Quint, U.Back
local Paint = D.Paint
local Theme = D.Theme

local HomeTab = (D.Tabs and D.Tabs[1]) or D.AddTab("Home")

----------------------------------------------------------------
-- 1. FOV MODULE (Автодетект дефолта плейса -> 290, защита от сброса)
----------------------------------------------------------------
local FOV_STORE = "visual_fov"
local FOV_MIN = 35 -- Минимум = режим "Авто" (дефолтный FOV плейса)
local FOV_MAX = 290
local FOV_BIND = "Dar3xFovProtectBind"

local FovState = {
	Enabled = false,
	Value = FOV_MIN,
	IsCustom = false,
}

local savedFov = D.Store and D.Store.Read and D.Store.Read(FOV_STORE)
if type(savedFov) == "table" then
	if type(savedFov.Enabled) == "boolean" then
		FovState.Enabled = savedFov.Enabled
	end
	if type(savedFov.Value) == "number" then
		FovState.Value = math.clamp(math.floor(savedFov.Value + 0.5), FOV_MIN, FOV_MAX)
	end
	if type(savedFov.IsCustom) == "boolean" then
		FovState.IsCustom = savedFov.IsCustom
	end
end

local function SaveFov()
	if D.Store and D.Store.Write then
		D.Store.Write(FOV_STORE, FovState)
	end
end

local detectedPlaceFov = 70

local function DetectPlaceFov()
	local cam = workspace.CurrentCamera
	if cam then
		local cur = tonumber(cam.FieldOfView)
		if cur and cur >= 20 and cur <= 120 then
			if not FovState.Enabled or not FovState.IsCustom then
				detectedPlaceFov = math.floor(cur + 0.5)
			end
		end
	end
	return detectedPlaceFov
end

DetectPlaceFov()

local function IsDefaultFovMode()
	return (not FovState.IsCustom) or (FovState.Value <= FOV_MIN)
end

local fovSyncUi = nil

task.spawn(function()
	task.wait(0.3)
	DetectPlaceFov()
	if type(fovSyncUi) == "function" then
		fovSyncUi()
	end
end)

Connect(workspace:GetPropertyChangedSignal("CurrentCamera"), function()
	task.defer(function()
		DetectPlaceFov()
		if type(fovSyncUi) == "function" then
			fovSyncUi()
		end
	end)
end)

pcall(function()
	RunService:UnbindFromRenderStep(FOV_BIND)
end)

RunService:BindToRenderStep(FOV_BIND, Enum.RenderPriority.Camera.Value + 4, function(dt)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end

	-- Если FOV выключен или ползунок на минимуме ("Авто") — плейс управляет сам
	if not FovState.Enabled or IsDefaultFovMode() then
		local prev = detectedPlaceFov
		local cur = DetectPlaceFov()
		if prev ~= cur and type(fovSyncUi) == "function" then
			fovSyncUi()
		end
		return
	end

	-- Кастомный FOV активен: плавная интерполяция и защита от сброса анимациями/плейсом
	local targetFov = math.clamp(FovState.Value, FOV_MIN + 1, FOV_MAX)
	local stepDt = math.clamp(dt or 0.016, 0.001, 0.1)
	local alpha = 1 - math.exp(-stepDt * 16)
	cam.FieldOfView = cam.FieldOfView + (targetFov - cam.FieldOfView) * alpha
end)

----------------------------------------------------------------
-- 2. FOG MODULE (Туман: слайдер плотности/дистанции + Color Picker)
----------------------------------------------------------------
local FOG_STORE = "visual_fog"
local FOG_MIN, FOG_MAX = 0.0, 1.0

local FogState = {
	Enabled = false,
	Density = 0.42,
	Color = { 210, 222, 240 },
}

local savedFog = D.Store and D.Store.Read and D.Store.Read(FOG_STORE)
if type(savedFog) == "table" then
	if type(savedFog.Enabled) == "boolean" then
		FogState.Enabled = savedFog.Enabled
	end
	if type(savedFog.Density) == "number" then
		FogState.Density = math.clamp(math.floor(savedFog.Density * 100 + 0.5) / 100, FOG_MIN, FOG_MAX)
	end
	if type(savedFog.Color) == "table" and #savedFog.Color >= 3 then
		FogState.Color = {
			math.clamp(tonumber(savedFog.Color[1]) or 210, 0, 255),
			math.clamp(tonumber(savedFog.Color[2]) or 222, 0, 255),
			math.clamp(tonumber(savedFog.Color[3]) or 240, 0, 255),
		}
	end
end

local function GetFogColor()
	return Color3.fromRGB(FogState.Color[1], FogState.Color[2], FogState.Color[3])
end

local function SaveFog()
	if D.Store and D.Store.Write then
		D.Store.Write(FOG_STORE, FogState)
	end
end

local origLighting = nil
local origAtmo = {}

local function CaptureLighting()
	if origLighting then
		return
	end
	origLighting = {
		FogColor = Lighting.FogColor,
		FogStart = Lighting.FogStart,
		FogEnd = Lighting.FogEnd,
	}
	table.clear(origAtmo)
	for _, child in ipairs(Lighting:GetChildren()) do
		if child:IsA("Atmosphere") then
			origAtmo[child] = {
				Density = child.Density,
				Color = child.Color,
				Haze = child.Haze,
			}
		end
	end
end

local function RestoreLighting()
	if not origLighting then
		return
	end
	pcall(function()
		Lighting.FogColor = origLighting.FogColor
		Lighting.FogStart = origLighting.FogStart
		Lighting.FogEnd = origLighting.FogEnd
	end)
	for atmo, props in pairs(origAtmo) do
		if atmo and atmo.Parent then
			pcall(function()
				atmo.Density = props.Density
				atmo.Color = props.Color
				atmo.Haze = props.Haze
			end)
		end
	end
	table.clear(origAtmo)
	origLighting = nil
end

local function ApplyFog()
	if not FogState.Enabled then
		RestoreLighting()
		return
	end
	CaptureLighting()
	local col = GetFogColor()
	local d = math.clamp(FogState.Density, FOG_MIN, FOG_MAX)
	local fogStart = 420 - d * 395
	local fogEnd = 1200 - d * 1090

	pcall(function()
		Lighting.FogColor = col
		Lighting.FogStart = fogStart
		Lighting.FogEnd = math.max(fogEnd, fogStart + 45)
	end)

	for _, child in ipairs(Lighting:GetChildren()) do
		if child:IsA("Atmosphere") then
			pcall(function()
				child.Color = col
				child.Density = math.clamp(0.12 + d * 0.48, 0.05, 0.72)
				child.Haze = math.clamp(0.4 + d * 2.2, 0.2, 3.2)
			end)
		end
	end
end

----------------------------------------------------------------
-- Color Picker для Fog
----------------------------------------------------------------
local CP_W, CP_H, CP_R = 228, 226, 22
local cpOpen, cpToken = false, 0
local cpCallback = nil
local hue, sat, val = 0, 0, 1
local cpDrag = nil
local cpInput = nil

local PickerAnchor = New("Frame", {
	Name = "FogColorPickerAnchor",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(CP_W, CP_H),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 40,
	Parent = D.Gui,
})
local PickerScale = New("UIScale", { Scale = 0.12, Parent = PickerAnchor })
local PickerCorner = Corner(CP_R)
local PickerCard = New("CanvasGroup", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	GroupTransparency = 1,
	Parent = PickerAnchor,
}, { PickerCorner })

local PickerBg = New("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, Parent = PickerCard })
Paint(PickerBg, function(T)
	return { BackgroundColor3 = T.Bg, BackgroundTransparency = math.clamp(T.BgT + 0.02, 0, 0.35) }
end)

local PickerStroke = New("UIStroke", {
	Thickness = 1.2,
	Transparency = 0.25,
	ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	Parent = PickerCard,
})
Paint(PickerStroke, function(T)
	return { Color = T.DockStroke }
end)

local CpHeader = New("Frame", { Size = UDim2.new(1, 0, 0, 36), BackgroundTransparency = 1, Parent = PickerCard })
local CpTitle = New("TextLabel", {
	Position = UDim2.fromOffset(14, 0),
	Size = UDim2.new(0.55, -14, 1, 0),
	BackgroundTransparency = 1,
	Text = "Color Picker",
	Font = Theme.FontBold,
	TextSize = 12,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = CpHeader,
})
Paint(CpTitle, function(T)
	return { TextColor3 = T.Text }
end)

local CpConfirm = New("TextButton", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -38, 0.5, 0),
	Size = UDim2.fromOffset(62, 22),
	BorderSizePixel = 0,
	Text = "Confirm",
	Font = Theme.FontBold,
	TextSize = 11,
	AutoButtonColor = false,
	Parent = CpHeader,
}, { Corner(8) })
Paint(CpConfirm, function(T)
	return { BackgroundColor3 = T.Accent, TextColor3 = Color3.new(1, 1, 1) }
end)
Press(CpConfirm, CpConfirm)

local CpClose = New("TextButton", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -8, 0.5, 0),
	Size = UDim2.fromOffset(24, 24),
	BorderSizePixel = 0,
	Text = "×",
	Font = Theme.FontBold,
	TextSize = 15,
	AutoButtonColor = false,
	Parent = CpHeader,
}, { Round() })
Paint(CpClose, function(T)
	return { BackgroundColor3 = T.Row, TextColor3 = T.Text }
end)
Press(CpClose, CpClose)

local SVBox = New("Frame", {
	Position = UDim2.fromOffset(12, 42),
	Size = UDim2.new(1, -24, 0, 124),
	BorderSizePixel = 0,
	ClipsDescendants = true,
	Parent = PickerCard,
}, { Corner(12) })

local SatLayer = New("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.fromHSV(0, 1, 1),
	BorderSizePixel = 0,
	Parent = SVBox,
}, {
	New("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}),
})

New("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BorderSizePixel = 0,
	Parent = SVBox,
}, {
	New("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(1, 0),
		}),
	}),
})

local SVCursor = New("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0, 0),
	Size = UDim2.fromOffset(14, 14),
	BackgroundTransparency = 1,
	ZIndex = 3,
	Parent = SVBox,
}, {
	Round(),
	New("UIStroke", {
		Color = Color3.new(1, 1, 1),
		Thickness = 2,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}),
})

local SVHit = New("TextButton", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 4,
	Parent = SVBox,
})

local HueBar = New("Frame", {
	Position = UDim2.fromOffset(12, 176),
	Size = UDim2.new(1, -54, 0, 14),
	BorderSizePixel = 0,
	Parent = PickerCard,
}, {
	Round(),
	New("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0.00, Color3.fromRGB(255, 0, 0)),
			ColorSequenceKeypoint.new(0.17, Color3.fromRGB(255, 255, 0)),
			ColorSequenceKeypoint.new(0.33, Color3.fromRGB(0, 255, 0)),
			ColorSequenceKeypoint.new(0.50, Color3.fromRGB(0, 255, 255)),
			ColorSequenceKeypoint.new(0.67, Color3.fromRGB(0, 0, 255)),
			ColorSequenceKeypoint.new(0.83, Color3.fromRGB(255, 0, 255)),
			ColorSequenceKeypoint.new(1.00, Color3.fromRGB(255, 0, 0)),
		}),
	}),
})

local HueThumb = New("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0, 0.5),
	Size = UDim2.fromOffset(16, 16),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
	ZIndex = 3,
	Parent = HueBar,
}, { Round() })

local HueHit = New("TextButton", {
	Size = UDim2.new(1, 12, 1, 16),
	Position = UDim2.fromOffset(-6, -8),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 4,
	Parent = HueBar,
})

local PreviewBox = New("Frame", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -12, 0, 174),
	Size = UDim2.fromOffset(26, 18),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
	Parent = PickerCard,
}, { Corner(6) })

local function RefreshPicker()
	SatLayer.BackgroundColor3 = Color3.fromHSV(hue, 1, 1)
	SVCursor.Position = UDim2.fromScale(math.clamp(sat, 0, 1), math.clamp(1 - val, 0, 1))
	HueThumb.Position = UDim2.fromScale(math.clamp(hue, 0, 1), 0.5)
	PreviewBox.BackgroundColor3 = Color3.fromHSV(hue, sat, val)
end

local function UpdatePickerPos(pos)
	if cpDrag == "sv" then
		sat = math.clamp((pos.X - SVBox.AbsolutePosition.X) / math.max(SVBox.AbsoluteSize.X, 1), 0, 1)
		val = 1 - math.clamp((pos.Y - SVBox.AbsolutePosition.Y) / math.max(SVBox.AbsoluteSize.Y, 1), 0, 1)
		RefreshPicker()
	elseif cpDrag == "hue" then
		hue = math.clamp((pos.X - HueBar.AbsolutePosition.X) / math.max(HueBar.AbsoluteSize.X, 1), 0, 1)
		RefreshPicker()
	end
end

Connect(SVHit.InputBegan, function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		cpDrag = "sv"
		cpInput = input
		UpdatePickerPos(input.Position)
	end
end)

Connect(HueHit.InputBegan, function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		cpDrag = "hue"
		cpInput = input
		UpdatePickerPos(input.Position)
	end
end)

Connect(UserInputService.InputChanged, function(input)
	if cpDrag and (input == cpInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
		UpdatePickerPos(input.Position)
	end
end)

Connect(UserInputService.InputEnded, function(input)
	if cpDrag and (input == cpInput or input.UserInputType == Enum.UserInputType.MouseButton1) then
		cpDrag = nil
		cpInput = nil
	end
end)

local function SetPickerOpen(open, instant)
	if cpOpen == open and PickerAnchor.Visible == open and not instant then
		return
	end
	cpOpen = open
	cpToken += 1
	local tok = cpToken
	if open then
		PickerAnchor.Visible = true
		PickerScale.Scale = 0.12
		PickerCard.GroupTransparency = 1
		PickerCorner.CornerRadius = UDim.new(0, 100)
		Tween(PickerCard, 0.22, { GroupTransparency = 0 }, Quint)
		Tween(PickerCorner, 0.36, { CornerRadius = UDim.new(0, CP_R) }, Quint)
		Tween(PickerScale, 0.42, { Scale = 1 }, Back)
	else
		cpDrag = nil
		cpInput = nil
		if instant then
			PickerCard.GroupTransparency = 1
			PickerScale.Scale = 0.12
			PickerAnchor.Visible = false
			return
		end
		Tween(PickerCard, 0.11, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		Tween(PickerScale, 0.11, { Scale = 0.2 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		task.delay(0.11, function()
			if cpToken == tok and not cpOpen then
				PickerAnchor.Visible = false
			end
		end)
	end
end

local function OpenFogColorPicker(initialCol, cb)
	if not D.IsOpen then
		return
	end
	local c = initialCol or Color3.new(1, 1, 1)
	hue, sat, val = Color3.toHSV(c)
	if val <= 0.001 then
		sat = 0
	end
	cpCallback = cb
	RefreshPicker()
	SetPickerOpen(true, false)
end

Connect(CpConfirm.MouseButton1Click, function()
	local chosen = Color3.fromHSV(hue, sat, val)
	local fn = cpCallback
	SetPickerOpen(false, false)
	if type(fn) == "function" then
		pcall(fn, chosen)
	end
end)

Connect(CpClose.MouseButton1Click, function()
	SetPickerOpen(false, false)
end)

----------------------------------------------------------------
-- Мини-окно FOV
----------------------------------------------------------------
local FOV_W, FOV_H, FOV_R = 194, 128, 22
local fovOpen, fovToken = false, 0

local FovAnchor = New("Frame", {
	Name = "FovMiniAnchor",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(FOV_W, FOV_H),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 24,
	Parent = D.Gui,
})
local FovScale = New("UIScale", { Scale = 0.12, Parent = FovAnchor })
local FovCorner = Corner(FOV_R)
local FovCard = New("CanvasGroup", {
	Name = "FovMiniCard",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	GroupTransparency = 1,
	Parent = FovAnchor,
}, { FovCorner })

local FovBg = New("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, Parent = FovCard })
Paint(FovBg, function(T)
	return { BackgroundColor3 = T.Bg, BackgroundTransparency = math.clamp(T.BgT + 0.02, 0, 0.35) }
end)

local FovStroke = New("UIStroke", {
	Thickness = 1.2,
	Transparency = 0.25,
	ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	Parent = FovCard,
})
Paint(FovStroke, function(T)
	return { Color = T.DockStroke }
end)

local FovHeader = New("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, Parent = FovCard })
local FovTitle = New("TextLabel", {
	Position = UDim2.fromOffset(14, 0),
	Size = UDim2.new(1, -44, 1, 0),
	BackgroundTransparency = 1,
	Text = "FOV",
	Font = Theme.FontBold,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = FovHeader,
})
Paint(FovTitle, function(T)
	return { TextColor3 = T.Text }
end)

local FovClose = New("TextButton", {
	Name = "CloseX",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -8, 0.5, 0),
	Size = UDim2.fromOffset(24, 24),
	BorderSizePixel = 0,
	Text = "×",
	Font = Theme.FontBold,
	TextSize = 15,
	AutoButtonColor = false,
	Parent = FovHeader,
}, { Round() })
Paint(FovClose, function(T)
	return { BackgroundColor3 = T.Row, TextColor3 = T.Text }
end)
Press(FovClose, FovClose)

local FovSub = New("TextLabel", {
	Position = UDim2.fromOffset(14, 38),
	Size = UDim2.new(0.42, -14, 0, 18),
	BackgroundTransparency = 1,
	Text = "Поле зрения",
	Font = Theme.Font,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = FovCard,
})
Paint(FovSub, function(T)
	return { TextColor3 = T.Muted }
end)

local FovVal = New("TextLabel", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -14, 0, 38),
	Size = UDim2.new(0.58, -14, 0, 18),
	BackgroundTransparency = 1,
	Text = "",
	Font = Theme.FontBold,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Right,
	Parent = FovCard,
})
Paint(FovVal, function(T)
	return { TextColor3 = T.Text }
end)

local FovTrack = New("Frame", {
	Position = UDim2.fromOffset(14, 72),
	Size = UDim2.new(1, -28, 0, 8),
	BorderSizePixel = 0,
	Parent = FovCard,
}, { Round() })
Paint(FovTrack, function(T)
	return { BackgroundColor3 = T.Off }
end)

local FovFill = New("Frame", {
	Size = UDim2.fromScale(0, 1),
	BorderSizePixel = 0,
	Parent = FovTrack,
}, { Round() })
Paint(FovFill, function(T)
	return { BackgroundColor3 = T.Accent }
end)

local FovThumb = New("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0, 0.5),
	Size = UDim2.fromOffset(20, 20),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
	ZIndex = 3,
	Parent = FovTrack,
}, { Round() })
local FovThumbScale = New("UIScale", { Scale = 1, Parent = FovThumb })

local FovHit = New("TextButton", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.new(1, 16, 0, 34),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 4,
	Parent = FovTrack,
})

local function SyncFovSlider()
	if IsDefaultFovMode() then
		local placeFov = DetectPlaceFov()
		FovVal.Text = string.format("Авто (%d)", placeFov)
		Tween(FovFill, 0.12, { Size = UDim2.fromScale(0, 1) }, Quint)
		Tween(FovThumb, 0.12, { Position = UDim2.fromScale(0, 0.5) }, Quint)
	else
		local v = math.clamp(FovState.Value, FOV_MIN + 1, FOV_MAX)
		local ratio = math.clamp((v - FOV_MIN) / (FOV_MAX - FOV_MIN), 0, 1)
		FovVal.Text = tostring(v)
		Tween(FovFill, 0.12, { Size = UDim2.fromScale(ratio, 1) }, Quint)
		Tween(FovThumb, 0.12, { Position = UDim2.fromScale(ratio, 0.5) }, Quint)
	end
end

fovSyncUi = SyncFovSlider
SyncFovSlider()

local function ApplyFovSliderRatio(ratio)
	ratio = math.clamp(ratio, 0, 1)
	local raw = math.floor(FOV_MIN + ratio * (FOV_MAX - FOV_MIN) + 0.5)
	if raw <= FOV_MIN then
		FovState.Value = FOV_MIN
		FovState.IsCustom = false
		local placeFov = DetectPlaceFov()
		FovVal.Text = string.format("Авто (%d)", placeFov)
		Tween(FovFill, 0.1, { Size = UDim2.fromScale(0, 1) }, Quint)
		Tween(FovThumb, 0.1, { Position = UDim2.fromScale(0, 0.5) }, Quint)
	else
		local clamped = math.clamp(raw, FOV_MIN + 1, FOV_MAX)
		FovState.Value = clamped
		FovState.IsCustom = true
		local norm = math.clamp((clamped - FOV_MIN) / (FOV_MAX - FOV_MIN), 0, 1)
		FovVal.Text = tostring(clamped)
		Tween(FovFill, 0.1, { Size = UDim2.fromScale(norm, 1) }, Quint)
		Tween(FovThumb, 0.1, { Position = UDim2.fromScale(norm, 0.5) }, Quint)
	end
end

local fovDragInput = nil
Connect(FovHit.InputBegan, function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		fovDragInput = input
		Tween(FovThumbScale, 0.16, { Scale = 1.25 }, Back)
		ApplyFovSliderRatio((input.Position.X - FovTrack.AbsolutePosition.X) / math.max(FovTrack.AbsoluteSize.X, 1))
	end
end)
Connect(UserInputService.InputChanged, function(input)
	if fovDragInput and (input == fovDragInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
		ApplyFovSliderRatio((input.Position.X - FovTrack.AbsolutePosition.X) / math.max(FovTrack.AbsoluteSize.X, 1))
	end
end)
Connect(UserInputService.InputEnded, function(input)
	if fovDragInput and (input == fovDragInput or input.UserInputType == Enum.UserInputType.MouseButton1) then
		fovDragInput = nil
		Tween(FovThumbScale, 0.28, { Scale = 1.0 }, Back)
		SaveFov()
	end
end)

----------------------------------------------------------------
-- Мини-окно FOG
----------------------------------------------------------------
local FOG_W, FOG_H, FOG_R = 194, 166, 22
local fogOpen, fogToken = false, 0

local FogAnchor = New("Frame", {
	Name = "FogMiniAnchor",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(FOG_W, FOG_H),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 25,
	Parent = D.Gui,
})
local FogScale = New("UIScale", { Scale = 0.12, Parent = FogAnchor })
local FogCorner = Corner(FOG_R)
local FogCard = New("CanvasGroup", {
	Name = "FogMiniCard",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	GroupTransparency = 1,
	Parent = FogAnchor,
}, { FogCorner })

local FogBg = New("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, Parent = FogCard })
Paint(FogBg, function(T)
	return { BackgroundColor3 = T.Bg, BackgroundTransparency = math.clamp(T.BgT + 0.02, 0, 0.35) }
end)

local FogStroke = New("UIStroke", {
	Thickness = 1.2,
	Transparency = 0.25,
	ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	Parent = FogCard,
})
Paint(FogStroke, function(T)
	return { Color = T.DockStroke }
end)

local FogHeader = New("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, Parent = FogCard })
local FogTitle = New("TextLabel", {
	Position = UDim2.fromOffset(14, 0),
	Size = UDim2.new(1, -44, 1, 0),
	BackgroundTransparency = 1,
	Text = "Fog",
	Font = Theme.FontBold,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = FogHeader,
})
Paint(FogTitle, function(T)
	return { TextColor3 = T.Text }
end)

local FogClose = New("TextButton", {
	Name = "CloseX",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -8, 0.5, 0),
	Size = UDim2.fromOffset(24, 24),
	BorderSizePixel = 0,
	Text = "×",
	Font = Theme.FontBold,
	TextSize = 15,
	AutoButtonColor = false,
	Parent = FogHeader,
}, { Round() })
Paint(FogClose, function(T)
	return { BackgroundColor3 = T.Row, TextColor3 = T.Text }
end)
Press(FogClose, FogClose)

local FogSub = New("TextLabel", {
	Position = UDim2.fromOffset(14, 38),
	Size = UDim2.new(0.55, -14, 0, 18),
	BackgroundTransparency = 1,
	Text = "Туман",
	Font = Theme.Font,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = FogCard,
})
Paint(FogSub, function(T)
	return { TextColor3 = T.Muted }
end)

local FogVal = New("TextLabel", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -14, 0, 38),
	Size = UDim2.new(0.45, -14, 0, 18),
	BackgroundTransparency = 1,
	Text = string.format("%d%%", math.round(FogState.Density * 100)),
	Font = Theme.FontBold,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Right,
	Parent = FogCard,
})
Paint(FogVal, function(T)
	return { TextColor3 = T.Text }
end)

local FogTrack = New("Frame", {
	Position = UDim2.fromOffset(14, 70),
	Size = UDim2.new(1, -28, 0, 8),
	BorderSizePixel = 0,
	Parent = FogCard,
}, { Round() })
Paint(FogTrack, function(T)
	return { BackgroundColor3 = T.Off }
end)

local initFogRatio = math.clamp((FogState.Density - FOG_MIN) / (FOG_MAX - FOG_MIN), 0, 1)
local FogFill = New("Frame", {
	Size = UDim2.fromScale(initFogRatio, 1),
	BorderSizePixel = 0,
	Parent = FogTrack,
}, { Round() })
Paint(FogFill, function(T)
	return { BackgroundColor3 = T.Accent }
end)

local FogThumb = New("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(initFogRatio, 0.5),
	Size = UDim2.fromOffset(20, 20),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
	ZIndex = 3,
	Parent = FogTrack,
}, { Round() })
local FogThumbScale = New("UIScale", { Scale = 1, Parent = FogThumb })

local FogHit = New("TextButton", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.new(1, 16, 0, 34),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 4,
	Parent = FogTrack,
})

local FogColorBtn = New("TextButton", {
	Name = "FogColorBtn",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -12),
	Size = UDim2.new(1, -28, 0, 32),
	BorderSizePixel = 0,
	Text = "",
	AutoButtonColor = false,
	Parent = FogCard,
}, { Corner(12) })
Paint(FogColorBtn, function(T)
	return { BackgroundColor3 = T.Row }
end)

local FogSwatch = New("Frame", {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 10, 0.5, 0),
	Size = UDim2.fromOffset(14, 14),
	BackgroundColor3 = GetFogColor(),
	BorderSizePixel = 0,
	Parent = FogColorBtn,
}, { Round() })

local FogColorLbl = New("TextLabel", {
	Position = UDim2.fromOffset(30, 0),
	Size = UDim2.new(1, -38, 1, 0),
	BackgroundTransparency = 1,
	Text = "Color Picker",
	Font = Theme.FontBold,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = FogColorBtn,
})
Paint(FogColorLbl, function(T)
	return { TextColor3 = T.Text }
end)
Press(FogColorBtn, FogColorBtn)

Connect(FogColorBtn.MouseButton1Click, function()
	OpenFogColorPicker(GetFogColor(), function(newCol)
		FogState.Color = {
			math.round(newCol.R * 255),
			math.round(newCol.G * 255),
			math.round(newCol.B * 255),
		}
		FogSwatch.BackgroundColor3 = GetFogColor()
		ApplyFog()
		SaveFog()
	end)
end)

local function ApplyFogSliderRatio(ratio)
	ratio = math.clamp(ratio, 0, 1)
	local val = math.floor((FOG_MIN + ratio * (FOG_MAX - FOG_MIN)) * 100 + 0.5) / 100
	FogState.Density = val
	FogVal.Text = string.format("%d%%", math.round(val * 100))
	Tween(FogFill, 0.1, { Size = UDim2.fromScale(ratio, 1) }, Quint)
	Tween(FogThumb, 0.1, { Position = UDim2.fromScale(ratio, 0.5) }, Quint)
	ApplyFog()
end

local fogDragInput = nil
Connect(FogHit.InputBegan, function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		fogDragInput = input
		Tween(FogThumbScale, 0.16, { Scale = 1.25 }, Back)
		ApplyFogSliderRatio((input.Position.X - FogTrack.AbsolutePosition.X) / math.max(FogTrack.AbsoluteSize.X, 1))
	end
end)
Connect(UserInputService.InputChanged, function(input)
	if fogDragInput and (input == fogDragInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
		ApplyFogSliderRatio((input.Position.X - FogTrack.AbsolutePosition.X) / math.max(FogTrack.AbsoluteSize.X, 1))
	end
end)
Connect(UserInputService.InputEnded, function(input)
	if fogDragInput and (input == fogDragInput or input.UserInputType == Enum.UserInputType.MouseButton1) then
		fogDragInput = nil
		Tween(FogThumbScale, 0.28, { Scale = 1.0 }, Back)
		SaveFog()
	end
end)

----------------------------------------------------------------
-- Позиционирование и быстрое синхронное закрытие
----------------------------------------------------------------
local function PositionSideAnchor(anchor, w, h, side)
	local vp = D.Gui.AbsoluteSize
	local mainRoot = D.Gui:FindFirstChild("Root")
	local mainW = (mainRoot and mainRoot.AbsoluteSize.X > 0) and mainRoot.AbsoluteSize.X or 520
	local mainCenterX = (mainRoot and mainRoot.AbsolutePosition.X > 0) and (mainRoot.AbsolutePosition.X + mainW * 0.5) or (vp.X * 0.5)
	local scale = math.clamp(math.min(vp.X * 0.22 / w, vp.Y * 0.45 / h), 0.6, 1.0)
	local actualW = w * scale
	local minX, maxX = actualW * 0.5 + 8, vp.X - actualW * 0.5 - 8
	local desiredX = mainCenterX + side * (mainW * 0.5 + 12 + actualW * 0.5)
	anchor.Position = UDim2.fromOffset(math.clamp(desiredX, minX, math.max(minX, maxX)), vp.Y * 0.5)
	return scale
end

local function SetFovMiniOpen(open, instant)
	if open and not D.IsOpen then
		return
	end
	if not open and not fovOpen and not FovAnchor.Visible then
		return
	end
	if open and fovOpen and FovAnchor.Visible and not instant then
		return
	end
	fovOpen = open and true or false
	fovToken += 1
	local tok = fovToken
	if fovOpen then
		local targetScale = PositionSideAnchor(FovAnchor, FOV_W, FOV_H, -1)
		FovAnchor.Visible = true
		FovScale.Scale = math.max(targetScale * 0.15, 0.05)
		FovCard.GroupTransparency = 1
		FovCorner.CornerRadius = UDim.new(0, 110)
		Tween(FovCard, 0.22, { GroupTransparency = 0 }, Quint)
		Tween(FovCorner, 0.36, { CornerRadius = UDim.new(0, FOV_R) }, Quint)
		Tween(FovScale, 0.42, { Scale = targetScale }, Back)
	else
		fovDragInput = nil
		if instant then
			FovCard.GroupTransparency = 1
			FovScale.Scale = 0.12
			FovAnchor.Visible = false
			return
		end
		local curScale = FovScale.Scale
		Tween(FovCard, 0.11, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		Tween(FovScale, 0.11, { Scale = math.max(curScale * 0.25, 0.05) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		task.delay(0.11, function()
			if fovToken == tok and not fovOpen then
				FovAnchor.Visible = false
			end
		end)
	end
end

local function SetFogMiniOpen(open, instant)
	if open and not D.IsOpen then
		return
	end
	if not open and not fogOpen and not FogAnchor.Visible then
		return
	end
	if open and fogOpen and FogAnchor.Visible and not instant then
		return
	end
	fogOpen = open and true or false
	fogToken += 1
	local tok = fogToken
	if fogOpen then
		local targetScale = PositionSideAnchor(FogAnchor, FOG_W, FOG_H, 1)
		FogAnchor.Visible = true
		FogScale.Scale = math.max(targetScale * 0.15, 0.05)
		FogCard.GroupTransparency = 1
		FogCorner.CornerRadius = UDim.new(0, 110)
		Tween(FogCard, 0.22, { GroupTransparency = 0 }, Quint)
		Tween(FogCorner, 0.36, { CornerRadius = UDim.new(0, FOG_R) }, Quint)
		Tween(FogScale, 0.42, { Scale = targetScale }, Back)
	else
		fogDragInput = nil
		SetPickerOpen(false, instant)
		if instant then
			FogCard.GroupTransparency = 1
			FogScale.Scale = 0.12
			FogAnchor.Visible = false
			return
		end
		local curScale = FogScale.Scale
		Tween(FogCard, 0.11, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		Tween(FogScale, 0.11, { Scale = math.max(curScale * 0.25, 0.05) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		task.delay(0.11, function()
			if fogToken == tok and not fogOpen then
				FogAnchor.Visible = false
			end
		end)
	end
end

Connect(FovClose.MouseButton1Click, function()
	SetFovMiniOpen(false, false)
end)

Connect(FogClose.MouseButton1Click, function()
	SetFogMiniOpen(false, false)
end)

local lastMainOpen = D.IsOpen
local closedAt = 0
Connect(RunService.Heartbeat, function()
	if not D.IsOpen then
		if lastMainOpen then
			lastMainOpen = false
			closedAt = os.clock()
			SetFovMiniOpen(false, false)
			SetFogMiniOpen(false, false)
			SetPickerOpen(false, false)
		else
			if (os.clock() - closedAt) >= 0.12 then
				if fovOpen or FovAnchor.Visible then
					SetFovMiniOpen(false, true)
				end
				if fogOpen or FogAnchor.Visible then
					SetFogMiniOpen(false, true)
				end
				if cpOpen or PickerAnchor.Visible then
					SetPickerOpen(false, true)
				end
			end
		end
	else
		if not lastMainOpen then
			lastMainOpen = true
			if fovOpen then
				PositionSideAnchor(FovAnchor, FOV_W, FOV_H, -1)
			end
			if fogOpen then
				PositionSideAnchor(FogAnchor, FOG_W, FOG_H, 1)
			end
		end
	end
end)

----------------------------------------------------------------
-- Строки FOV и Fog в разделе Home
----------------------------------------------------------------
local function AddHomeRow(name, titleText, descText, enabled, onToggle, onTapRow)
	HomeTab.Count = (HomeTab.Count or 0) + 1
	local row = New("Frame", {
		Name = name .. "Row",
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundTransparency = enabled and 0.3 or 0.55,
		BorderSizePixel = 0,
		LayoutOrder = HomeTab.Count,
		Parent = HomeTab.Page,
	}, { Corner(18) })
	Paint(row, function(T)
		return { BackgroundColor3 = T.Row }
	end)

	local title = New("TextLabel", {
		Position = UDim2.fromOffset(16, 6),
		Size = UDim2.new(1, -84, 0, 20),
		BackgroundTransparency = 1,
		Text = titleText,
		Font = Theme.Font,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = row,
	})
	Paint(title, function(T)
		return { TextColor3 = enabled and T.Text or T.Muted }
	})

	local desc = New("TextLabel", {
		Position = UDim2.fromOffset(16, 25),
		Size = UDim2.new(1, -84, 0, 14),
		BackgroundTransparency = 1,
		Text = descText,
		Font = Theme.Font,
		TextSize = 10,
		TextTransparency = 0.2,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = row,
	})
	Paint(desc, function(T)
		return { TextColor3 = T.Muted }
	})

	local rowHit = New("TextButton", {
		Name = name .. "RowHit",
		Size = UDim2.new(1, -60, 1, 0),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 2,
		Parent = row,
	})
	Press(rowHit, row)

	local track = New("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(36, 20),
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = row,
	}, { Corner(10) })
	Paint(track, function(T)
		return { BackgroundColor3 = enabled and T.Accent or T.Off }
	})

	local knob = New("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = enabled and UDim2.new(1, -18, 0.5, 0) or UDim2.new(0, 2, 0.5, 0),
		Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = track,
	}, { Corner(8) })

	local toggleHit = New("TextButton", {
		Name = name .. "ToggleHit",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -4, 0.5, 0),
		Size = UDim2.fromOffset(52, 42),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 5,
		Parent = row,
	})
	Press(toggleHit, track)

	local function setVisual(on)
		Tween(track, 0.25, { BackgroundColor3 = on and Theme.Accent or Theme.Off })
		Tween(knob, 0.35, {
			Position = on and UDim2.new(1, -18, 0.5, 0) or UDim2.new(0, 2, 0.5, 0),
		}, Back)
		Tween(title, 0.25, { TextColor3 = on and Theme.Text or Theme.Muted })
		Tween(row, 0.25, { BackgroundTransparency = on and 0.3 or 0.55 })
	end

	Connect(toggleHit.MouseButton1Click, function()
		onToggle(setVisual)
	end)

	Connect(rowHit.MouseButton1Click, function()
		if not D.IsOpen and D.Open then
			D.Open()
		end
		onTapRow()
	end)

	return setVisual
end

local setFovVis
setFovVis = AddHomeRow(
	"FOV",
	"FOV",
	"Поле зрения • автодетект и защита до 290",
	FovState.Enabled,
	function(setVis)
		FovState.Enabled = not FovState.Enabled
		D.Flags["Home.FOV"] = FovState.Enabled
		SaveFov()
		setVis(FovState.Enabled)
		DetectPlaceFov()
		SyncFovSlider()
	end,
	function()
		SetFovMiniOpen(not fovOpen, false)
	end
)

local setFogVis
setFogVis = AddHomeRow(
	"Fog",
	"Fog",
	"Туман • плотность и цвет в стиле визуалов",
	FogState.Enabled,
	function(setVis)
		FogState.Enabled = not FogState.Enabled
		D.Flags["Home.Fog"] = FogState.Enabled
		SaveFog()
		setVis(FogState.Enabled)
		ApplyFog()
	end,
	function()
		SetFogMiniOpen(not fogOpen, false)
	end
)

if FovState.Enabled then
	D.Flags["Home.FOV"] = true
	setFovVis(true)
end

if FogState.Enabled then
	D.Flags["Home.Fog"] = true
	setFogVis(true)
end

Connect(D.Gui.Destroying, function()
	pcall(function()
		RunService:UnbindFromRenderStep(FOV_BIND)
	end)
	RestoreLighting()
	for _, obj in ipairs({ FovAnchor, FogAnchor, PickerAnchor }) do
		if obj then
			obj:Destroy()
		end
	end
end)

print("[Dar3x] fov & fog module loaded")
