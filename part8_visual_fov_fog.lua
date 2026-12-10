-- Dar3x Client | part8_visual_fov_fog.lua
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")

local D = _G.Dar3xClient
if not D or not D.AddTab or not D.Paint or not D.Util then
	return
end

local localPlayer = Players.LocalPlayer
local U = D.Util
local New, Corner, Round, Tween, Press, Connect, Quint, Back =
	U.New, U.Corner, U.Round, U.Tween, U.Press, U.Connect, U.Quint, U.Back
local Paint, Theme = D.Paint, D.Theme

local HomeTab = (D.Tabs and D.Tabs[1]) or D.AddTab("Home")

----------------------------------------------------------------
-- 1. FOV MODULE (Автодетект дефолта плейса -> 290, плавная анимация)
----------------------------------------------------------------
local FOV_STORE = "visual_fov"
local FOV_MIN = 35 -- 35 = режим "По умолчанию" (автодетект FOV плейса)
local FOV_MAX = 290
local FOV_BIND = "Dar3xSmoothFovBind"

local FovState = {
	Enabled = false,
	Value = FOV_MIN, -- FOV_MIN означает автодетект дефолта плейса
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
local lastSawDefaultFov = 70

local function DetectPlaceFov()
	local cam = workspace.CurrentCamera
	if cam then
		local current = tonumber(cam.FieldOfView)
		if current and current >= 20 and current <= 120 then
			if not FovState.Enabled or not FovState.IsCustom then
				detectedPlaceFov = math.floor(current + 0.5)
				lastSawDefaultFov = current
			end
		end
	end
	return detectedPlaceFov
end

DetectPlaceFov()

local function IsDefaultMode()
	return (not FovState.IsCustom) or (FovState.Value <= FOV_MIN)
end

local function GetTargetFov()
	local placeFov = DetectPlaceFov()
	if IsDefaultMode() then
		return placeFov, true
	end
	return math.clamp(FovState.Value, FOV_MIN + 1, FOV_MAX), false
end

local fovSliderSyncExternal = nil

local function SyncFovUiFromState()
	if type(fovSliderSyncExternal) == "function" then
		fovSliderSyncExternal()
	end
end

-- Следим за сменой плейса / камеры / стартовым FOV
task.spawn(function()
	task.wait(0.3)
	DetectPlaceFov()
	SyncFovUiFromState()
end)

Connect(workspace:GetPropertyChangedSignal("CurrentCamera"), function()
	local cam = workspace.CurrentCamera
	if cam then
		task.defer(function()
			DetectPlaceFov()
			SyncFovUiFromState()
		end)
	end
end)

pcall(function()
	RunService:UnbindFromRenderStep(FOV_BIND)
end)

RunService:BindToRenderStep(FOV_BIND, Enum.RenderPriority.Camera.Value + 2, function(dt)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end

	if not FovState.Enabled then
		-- Если FOV выключен, но ползунок стоит на минимуме, продолжаем автодетект плейса
		if IsDefaultMode() then
			local prev = detectedPlaceFov
			local cur = DetectPlaceFov()
			if prev ~= cur then
				SyncFovUiFromState()
			end
		end
		return
	end

	local targetFov, isDefault = GetTargetFov()
	if isDefault then
		-- В режиме минимума (по умолчанию) не перебиваем FOV плейса и обновляем значение
		local prev = detectedPlaceFov
		local cur = DetectPlaceFov()
		if prev ~= cur then
			SyncFovUiFromState()
		end
		return
	end

	-- Плавная анимация приближения (меньше FOV) или отдаления (больше FOV)
	local alpha = 1 - math.exp(-math.clamp(dt or 0.016, 0.001, 0.1) * 14)
	cam.FieldOfView = cam.FieldOfView + (targetFov - cam.FieldOfView) * alpha
end)

----------------------------------------------------------------
-- 2. FOG MODULE (Туман в стиле визуалов: слайдер + Color Picker)
----------------------------------------------------------------
local FOG_STORE = "visual_fog"
local FOG_MIN, FOG_MAX = 0.0, 1.0 -- 0.0 = мягкий/дальний туман, 1.0 = более плотный/ближний туман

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
local origAtmosphereProps = {}

local function CaptureOriginalLighting()
	if origLighting then
		return
	end
	origLighting = {
		FogColor = Lighting.FogColor,
		FogStart = Lighting.FogStart,
		FogEnd = Lighting.FogEnd,
	}
	table.clear(origAtmosphereProps)
	for _, child in ipairs(Lighting:GetChildren()) do
		if child:IsA("Atmosphere") then
			origAtmosphereProps[child] = {
				Density = child.Density,
				Color = child.Color,
				Haze = child.Haze,
			}
		end
	end
end

local function RestoreOriginalLighting()
	if not origLighting then
		return
	end
	pcall(function()
		Lighting.FogColor = origLighting.FogColor
		Lighting.FogStart = origLighting.FogStart
		Lighting.FogEnd = origLighting.FogEnd
	end)
	for atmo, props in pairs(origAtmosphereProps) do
		if atmo and atmo.Parent then
			pcall(function()
				atmo.Density = props.Density
				atmo.Color = props.Color
				atmo.Haze = props.Haze
			end)
		end
	end
	table.clear(origAtmosphereProps)
	origLighting = nil
end

local function ApplyVisualFog()
	if not FogState.Enabled then
		RestoreOriginalLighting()
		return
	end

	CaptureOriginalLighting()
	local col = GetFogColor()
	local d = math.clamp(FogState.Density, FOG_MIN, FOG_MAX)

	-- Меньше d -> туман дальше/легче; больше d -> туман ближе/гуще (стиль визуальных клиентов)
	local fogStart = 420 - d * 395 -- от 420 до 25 studs
	local fogEnd = 1200 - d * 1090 -- от 1200 до 110 studs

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
-- Общий Color Picker (если ещё не создан в part7)
----------------------------------------------------------------
local function EnsureColorPicker()
	if D.ColorPicker and D.ColorPicker.Open then
		return D.ColorPicker
	end

	local CP_W, CP_H, CP_R = 232, 232, 20
	local cpOpen, cpToken = false, 0
	local onConfirmFn = nil
	local hue, sat, val = 0, 0, 1
	local dragMode = nil
	local activeInput = nil

	local PickerAnchor = New("Frame", {
		Name = "Dar3xColorPicker",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(CP_W, CP_H),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 45,
		Parent = D.Gui,
	})
	local PickerScale = New("UIScale", { Scale = 0.15, Parent = PickerAnchor })
	local PickerCorner = Corner(CP_R)
	local PickerCard = New("CanvasGroup", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Parent = PickerAnchor,
	}, { PickerCorner })

	local PickerBg = New("Frame", {
		Size = UDim2.fromScale(1, 1),
		BorderSizePixel = 0,
		Parent = PickerCard,
	})
	Paint(PickerBg, function(T)
		return { BackgroundColor3 = T.Bg, BackgroundTransparency = 0.06 }
	end, false, true)

	New("UIStroke", {
		Color = Color3.fromRGB(255, 255, 255),
		Thickness = 1.2,
		Transparency = 0.35,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = PickerCard,
	})

	local TopBar = New("Frame", {
		Size = UDim2.new(1, 0, 0, 36),
		BackgroundTransparency = 1,
		Parent = PickerCard,
	})

	local TitleLbl = New("TextLabel", {
		Position = UDim2.fromOffset(12, 0),
		Size = UDim2.new(0.5, -12, 1, 0),
		BackgroundTransparency = 1,
		Text = "Color Picker",
		Font = Theme.FontBold,
		TextSize = 12,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = TopBar,
	})
	Paint(TitleLbl, function(T)
		return { TextColor3 = T.Text }
	})

	local ConfirmBtn = New("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -36, 0.5, 0),
		Size = UDim2.fromOffset(64, 22),
		BorderSizePixel = 0,
		Text = "Confirm",
		Font = Theme.FontBold,
		TextSize = 11,
		AutoButtonColor = false,
		Parent = TopBar,
	}, { Corner(8) })
	Paint(ConfirmBtn, function(T)
		return { BackgroundColor3 = T.Accent, TextColor3 = Color3.new(1, 1, 1) }
	end)
	Press(ConfirmBtn, ConfirmBtn)

	local CancelBtn = New("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(22, 22),
		BorderSizePixel = 0,
		Text = "×",
		Font = Theme.FontBold,
		TextSize = 14,
		AutoButtonColor = false,
		Parent = TopBar,
	}, { Round() })
	Paint(CancelBtn, function(T)
		return { BackgroundColor3 = T.Row, TextColor3 = T.Text }
	end)
	Press(CancelBtn, CancelBtn)

	local SVBox = New("Frame", {
		Position = UDim2.fromOffset(12, 42),
		Size = UDim2.new(1, -24, 0, 128),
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
		Position = UDim2.fromOffset(12, 178),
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
	}, {
		Round(),
		New("UIStroke", {
			Color = Color3.new(0, 0, 0),
			Thickness = 1.5,
			Transparency = 0.4,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
	})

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
		Position = UDim2.new(1, -12, 0, 176),
		Size = UDim2.fromOffset(26, 18),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Parent = PickerCard,
	}, {
		Corner(6),
		New("UIStroke", {
			Color = Color3.new(1, 1, 1),
			Thickness = 1,
			Transparency = 0.4,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
	})

	local function RefreshPickerVisuals()
		SatLayer.BackgroundColor3 = Color3.fromHSV(hue, 1, 1)
		SVCursor.Position = UDim2.fromScale(math.clamp(sat, 0, 1), math.clamp(1 - val, 0, 1))
		HueThumb.Position = UDim2.fromScale(math.clamp(hue, 0, 1), 0.5)
		PreviewBox.BackgroundColor3 = Color3.fromHSV(hue, sat, val)
	end

	local function UpdateFromInput(pos)
		if dragMode == "sv" then
			local rx = math.clamp((pos.X - SVBox.AbsolutePosition.X) / math.max(SVBox.AbsoluteSize.X, 1), 0, 1)
			local ry = math.clamp((pos.Y - SVBox.AbsolutePosition.Y) / math.max(SVBox.AbsoluteSize.Y, 1), 0, 1)
			sat = rx
			val = 1 - ry
			RefreshPickerVisuals()
		elseif dragMode == "hue" then
			local hx = math.clamp((pos.X - HueBar.AbsolutePosition.X) / math.max(HueBar.AbsoluteSize.X, 1), 0, 1)
			hue = hx
			RefreshPickerVisuals()
		end
	end

	Connect(SVHit.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragMode = "sv"
			activeInput = input
			UpdateFromInput(input.Position)
		end
	end)

	Connect(HueHit.InputBegan, function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragMode = "hue"
			activeInput = input
			UpdateFromInput(input.Position)
		end
	end)

	Connect(UserInputService.InputChanged, function(input)
		if dragMode and (input == activeInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
			UpdateFromInput(input.Position)
		end
	end)

	Connect(UserInputService.InputEnded, function(input)
		if dragMode and (input == activeInput or input.UserInputType == Enum.UserInputType.MouseButton1) then
			dragMode = nil
			activeInput = nil
		end
	end)

	local function SetOpen(open, instant)
		if cpOpen == open and PickerAnchor.Visible == open and not instant then
			return
		end
		cpOpen = open
		cpToken += 1
		local tok = cpToken
		if open then
			PickerAnchor.Visible = true
			PickerScale.Scale = 0.15
			PickerCard.GroupTransparency = 1
			PickerCorner.CornerRadius = UDim.new(0, 100)
			Tween(PickerCard, 0.22, { GroupTransparency = 0 }, Quint)
			Tween(PickerCorner, 0.35, { CornerRadius = UDim.new(0, CP_R) }, Quint)
			Tween(PickerScale, 0.4, { Scale = 1 }, Back)
		else
			dragMode = nil
			activeInput = nil
			if instant then
				PickerCard.GroupTransparency = 1
				PickerScale.Scale = 0.15
				PickerAnchor.Visible = false
				return
			end
			Tween(PickerCard, 0.12, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			Tween(PickerScale, 0.12, { Scale = 0.2 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			task.delay(0.12, function()
				if cpToken == tok and not cpOpen then
					PickerAnchor.Visible = false
				end
			end)
		end
	end

	Connect(ConfirmBtn.MouseButton1Click, function()
		local chosen = Color3.fromHSV(hue, sat, val)
		local fn = onConfirmFn
		SetOpen(false)
		if type(fn) == "function" then
			pcall(fn, chosen)
		end
	end)

	Connect(CancelBtn.MouseButton1Click, function()
		SetOpen(false)
	end)

	Connect(RunService.Heartbeat, function()
		if (cpOpen or PickerAnchor.Visible) and not D.IsOpen then
			SetOpen(false, true)
		end
	end)

	D.ColorPicker = {
		Open = function(initialColor, callback)
			if not D.IsOpen then
				return
			end
			local c = initialColor or Color3.new(1, 1, 1)
			hue, sat, val = Color3.toHSV(c)
			if val <= 0.001 then
				sat = 0
			end
			onConfirmFn = callback
			RefreshPickerVisuals()
			SetOpen(true)
		end,
		Close = function(instant)
			SetOpen(false, instant)
		end,
	}
	return D.ColorPicker
end

local PickerAPI = EnsureColorPicker()

----------------------------------------------------------------
-- Мини-окно FOV (слайдер от дефолта плейса до 290)
----------------------------------------------------------------
local FOV_W, FOV_H, FOV_R = 194, 128, 22
local fovMiniOpen, fovMiniToken = false, 0

local FovMiniAnchor = New("Frame", {
	Name = "FovMiniAnchor",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(FOV_W, FOV_H),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 28,
	Parent = D.Gui,
})
local FovMiniScale = New("UIScale", { Scale = 0.12, Parent = FovMiniAnchor })
local FovMiniCorner = Corner(FOV_R)
local FovMiniCard = New("CanvasGroup", {
	Name = "FovMiniCard",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	GroupTransparency = 1,
	Parent = FovMiniAnchor,
}, { FovMiniCorner })

local FovMiniBg = New("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, Parent = FovMiniCard })
Paint(FovMiniBg, function(T)
	return { BackgroundColor3 = T.Bg, BackgroundTransparency = math.clamp(T.BgT + 0.02, 0, 0.35) }
end, false, true)

local FovMiniStroke = New("UIStroke", {
	Thickness = 1.2,
	Transparency = 0.25,
	ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	Parent = FovMiniCard,
})
Paint(FovMiniStroke, function(T)
	return { Color = T.DockStroke }
end)

local FovHeader = New("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, Parent = FovMiniCard })
local FovMiniTitle = New("TextLabel", {
	Position = UDim2.fromOffset(14, 0),
	Size = UDim2.new(1, -44, 1, 0),
	BackgroundTransparency = 1,
	Text = "FOV",
	Font = Theme.FontBold,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = FovHeader,
})
Paint(FovMiniTitle, function(T)
	return { TextColor3 = T.Text }
end)

local FovCloseX = New("TextButton", {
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
Paint(FovCloseX, function(T)
	return { BackgroundColor3 = T.Row, TextColor3 = T.Text }
end)
Press(FovCloseX, FovCloseX)

local FovSubLbl = New("TextLabel", {
	Position = UDim2.fromOffset(14, 38),
	Size = UDim2.new(0.42, -14, 0, 18),
	BackgroundTransparency = 1,
	Text = "Угол",
	Font = Theme.Font,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = FovMiniCard,
})
Paint(FovSubLbl, function(T)
	return { TextColor3 = T.Muted }
end)

local FovValLbl = New("TextLabel", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -14, 0, 38),
	Size = UDim2.new(0.58, -14, 0, 18),
	BackgroundTransparency = 1,
	Text = "",
	Font = Theme.FontBold,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Right,
	Parent = FovMiniCard,
})
Paint(FovValLbl, function(T)
	return { TextColor3 = T.Text }
end)

local FovTrack = New("Frame", {
	Position = UDim2.fromOffset(14, 72),
	Size = UDim2.new(1, -28, 0, 8),
	BorderSizePixel = 0,
	Parent = FovMiniCard,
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

local function RefreshFovSliderVisuals()
	if IsDefaultMode() then
		local placeFov = DetectPlaceFov()
		FovValLbl.Text = string.format("Авто (%d)", placeFov)
		Tween(FovFill, 0.12, { Size = UDim2.fromScale(0, 1) }, Quint)
		Tween(FovThumb, 0.12, { Position = UDim2.fromScale(0, 0.5) }, Quint)
	else
		local v = math.clamp(FovState.Value, FOV_MIN + 1, FOV_MAX)
		local ratio = math.clamp((v - FOV_MIN) / (FOV_MAX - FOV_MIN), 0, 1)
		FovValLbl.Text = tostring(v)
		Tween(FovFill, 0.12, { Size = UDim2.fromScale(ratio, 1) }, Quint)
		Tween(FovThumb, 0.12, { Position = UDim2.fromScale(ratio, 0.5) }, Quint)
	end
end

fovSliderSyncExternal = RefreshFovSliderVisuals
RefreshFovSliderVisuals()

local function ApplyFovFromRatio(ratio)
	ratio = math.clamp(ratio, 0, 1)
	local raw = math.floor(FOV_MIN + ratio * (FOV_MAX - FOV_MIN) + 0.5)
	if raw <= FOV_MIN then
		FovState.Value = FOV_MIN
		FovState.IsCustom = false
		local placeFov = DetectPlaceFov()
		FovValLbl.Text = string.format("Авто (%d)", placeFov)
		Tween(FovFill, 0.1, { Size = UDim2.fromScale(0, 1) }, Quint)
		Tween(FovThumb, 0.1, { Position = UDim2.fromScale(0, 0.5) }, Quint)
	else
		local clamped = math.clamp(raw, FOV_MIN + 1, FOV_MAX)
		FovState.Value = clamped
		FovState.IsCustom = true
		local norm = math.clamp((clamped - FOV_MIN) / (FOV_MAX - FOV_MIN), 0, 1)
		FovValLbl.Text = tostring(clamped)
		Tween(FovFill, 0.1, { Size = UDim2.fromScale(norm, 1) }, Quint)
		Tween(FovThumb, 0.1, { Position = UDim2.fromScale(norm, 0.5) }, Quint)
	end
end

local fovSlidingInput = nil
Connect(FovHit.InputBegan, function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		fovSlidingInput = input
		Tween(FovThumbScale, 0.16, { Scale = 1.25 }, Back)
		ApplyFovFromRatio((input.Position.X - FovTrack.AbsolutePosition.X) / math.max(FovTrack.AbsoluteSize.X, 1))
	end
end)
Connect(UserInputService.InputChanged, function(input)
	if fovSlidingInput and (input == fovSlidingInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
		ApplyFovFromRatio((input.Position.X - FovTrack.AbsolutePosition.X) / math.max(FovTrack.AbsoluteSize.X, 1))
	end
end)
Connect(UserInputService.InputEnded, function(input)
	if fovSlidingInput and (input == fovSlidingInput or input.UserInputType == Enum.UserInputType.MouseButton1) then
		fovSlidingInput = nil
		Tween(FovThumbScale, 0.28, { Scale = 1.0 }, Back)
		SaveFov()
	end
end)

----------------------------------------------------------------
-- Мини-окно FOG (слайдер тумана + Color Picker)
----------------------------------------------------------------
local FOG_W, FOG_H, FOG_R = 194, 166, 22
local fogMiniOpen, fogMiniToken = false, 0

local FogMiniAnchor = New("Frame", {
	Name = "FogMiniAnchor",
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(FOG_W, FOG_H),
	BackgroundTransparency = 1,
	Visible = false,
	ZIndex = 29,
	Parent = D.Gui,
})
local FogMiniScale = New("UIScale", { Scale = 0.12, Parent = FogMiniAnchor })
local FogMiniCorner = Corner(FOG_R)
local FogMiniCard = New("CanvasGroup", {
	Name = "FogMiniCard",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	GroupTransparency = 1,
	Parent = FogMiniAnchor,
}, { FogMiniCorner })

local FogMiniBg = New("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, Parent = FogMiniCard })
Paint(FogMiniBg, function(T)
	return { BackgroundColor3 = T.Bg, BackgroundTransparency = math.clamp(T.BgT + 0.02, 0, 0.35) }
end, false, true)

local FogMiniStroke = New("UIStroke", {
	Thickness = 1.2,
	Transparency = 0.25,
	ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	Parent = FogMiniCard,
})
Paint(FogMiniStroke, function(T)
	return { Color = T.DockStroke }
end)

local FogHeader = New("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, Parent = FogMiniCard })
local FogMiniTitle = New("TextLabel", {
	Position = UDim2.fromOffset(14, 0),
	Size = UDim2.new(1, -44, 1, 0),
	BackgroundTransparency = 1,
	Text = "Fog",
	Font = Theme.FontBold,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = FogHeader,
})
Paint(FogMiniTitle, function(T)
	return { TextColor3 = T.Text }
end)

local FogCloseX = New("TextButton", {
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
Paint(FogCloseX, function(T)
	return { BackgroundColor3 = T.Row, TextColor3 = T.Text }
end)
Press(FogCloseX, FogCloseX)

local FogSubLbl = New("TextLabel", {
	Position = UDim2.fromOffset(14, 38),
	Size = UDim2.new(0.55, -14, 0, 18),
	BackgroundTransparency = 1,
	Text = "Плотность",
	Font = Theme.Font,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = FogMiniCard,
})
Paint(FogSubLbl, function(T)
	return { TextColor3 = T.Muted }
end)

local FogValLbl = New("TextLabel", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -14, 0, 38),
	Size = UDim2.new(0.45, -14, 0, 18),
	BackgroundTransparency = 1,
	Text = string.format("%d%%", math.round(FogState.Density * 100)),
	Font = Theme.FontBold,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Right,
	Parent = FogMiniCard,
})
Paint(FogValLbl, function(T)
	return { TextColor3 = T.Text }
end)

local FogTrack = New("Frame", {
	Position = UDim2.fromOffset(14, 70),
	Size = UDim2.new(1, -28, 0, 8),
	BorderSizePixel = 0,
	Parent = FogMiniCard,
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
	Name = "FogColorPickerBtn",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -12),
	Size = UDim2.new(1, -28, 0, 32),
	BorderSizePixel = 0,
	Text = "",
	AutoButtonColor = false,
	Parent = FogMiniCard,
}, {
	Corner(12),
	New("UIStroke", {
		Color = Color3.fromRGB(255, 255, 255),
		Thickness = 1,
		Transparency = 0.55,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}),
})
Paint(FogColorBtn, function(T)
	return { BackgroundColor3 = T.Row }
end)

local FogColorSwatch = New("Frame", {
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
	PickerAPI.Open(GetFogColor(), function(newCol)
		FogState.Color = {
			math.round(newCol.R * 255),
			math.round(newCol.G * 255),
			math.round(newCol.B * 255),
		}
		FogColorSwatch.BackgroundColor3 = GetFogColor()
		ApplyVisualFog()
		SaveFog()
	end)
end)

local function ApplyFogFromRatio(ratio)
	ratio = math.clamp(ratio, 0, 1)
	local val = math.floor((FOG_MIN + ratio * (FOG_MAX - FOG_MIN)) * 100 + 0.5) / 100
	FogState.Density = val
	FogValLbl.Text = string.format("%d%%", math.round(val * 100))
	Tween(FogFill, 0.1, { Size = UDim2.fromScale(ratio, 1) }, Quint)
	Tween(FogThumb, 0.1, { Position = UDim2.fromScale(ratio, 0.5) }, Quint)
	ApplyVisualFog()
end

local fogSlidingInput = nil
Connect(FogHit.InputBegan, function(input)
	if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
		fogSlidingInput = input
		Tween(FogThumbScale, 0.16, { Scale = 1.25 }, Back)
		ApplyFogFromRatio((input.Position.X - FogTrack.AbsolutePosition.X) / math.max(FogTrack.AbsoluteSize.X, 1))
	end
end)
Connect(UserInputService.InputChanged, function(input)
	if fogSlidingInput and (input == fogSlidingInput or input.UserInputType == Enum.UserInputType.MouseMovement) then
		ApplyFogFromRatio((input.Position.X - FogTrack.AbsolutePosition.X) / math.max(FogTrack.AbsoluteSize.X, 1))
	end
end)
Connect(UserInputService.InputEnded, function(input)
	if fogSlidingInput and (input == fogSlidingInput or input.UserInputType == Enum.UserInputType.MouseButton1) then
		fogSlidingInput = nil
		Tween(FogThumbScale, 0.28, { Scale = 1.0 }, Back)
		SaveFog()
	end
end)

----------------------------------------------------------------
-- Позиционирование и быстрое синхронное закрытие мини-окон
----------------------------------------------------------------
local function PositionSideMini(anchor, w, h, sideSign)
	local vp = D.Gui.AbsoluteSize
	local mainRoot = D.Gui:FindFirstChild("Root")
	local mainW = (mainRoot and mainRoot.AbsoluteSize.X > 0) and mainRoot.AbsoluteSize.X or 520
	local mainCenterX = (mainRoot and mainRoot.AbsolutePosition.X > 0) and (mainRoot.AbsolutePosition.X + mainW * 0.5) or (vp.X * 0.5)
	local scale = math.clamp(math.min(vp.X * 0.22 / w, vp.Y * 0.45 / h), 0.6, 1.0)
	local actualW = w * scale
	local minX, maxX = actualW * 0.5 + 8, vp.X - actualW * 0.5 - 8
	local desiredX = mainCenterX + sideSign * (mainW * 0.5 + 12 + actualW * 0.5)
	anchor.Position = UDim2.fromOffset(math.clamp(desiredX, minX, math.max(minX, maxX)), vp.Y * 0.5)
	return scale
end

local function SetFovMiniOpen(open, instant)
	if open and not D.IsOpen then
		return
	end
	if not open and not fovMiniOpen and not FovMiniAnchor.Visible then
		return
	end
	if open and fovMiniOpen and FovMiniAnchor.Visible and not instant then
		return
	end

	fovMiniOpen = open and true or false
	fovMiniToken += 1
	local tok = fovMiniToken

	if fovMiniOpen then
		local targetScale = PositionSideMini(FovMiniAnchor, FOV_W, FOV_H, -1)
		FovMiniAnchor.Visible = true
		FovMiniScale.Scale = math.max(targetScale * 0.15, 0.05)
		FovMiniCard.GroupTransparency = 1
		FovMiniCorner.CornerRadius = UDim.new(0, 110)
		Tween(FovMiniCard, 0.22, { GroupTransparency = 0 }, Quint)
		Tween(FovMiniCorner, 0.36, { CornerRadius = UDim.new(0, FOV_R) }, Quint)
		Tween(FovMiniScale, 0.42, { Scale = targetScale }, Back)
	else
		fovSlidingInput = nil
		if instant then
			FovMiniCard.GroupTransparency = 1
			FovMiniScale.Scale = 0.12
			FovMiniAnchor.Visible = false
			return
		end
		local curScale = FovMiniScale.Scale
		Tween(FovMiniCard, 0.11, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		Tween(FovMiniScale, 0.11, { Scale = math.max(curScale * 0.25, 0.05) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		task.delay(0.11, function()
			if fovMiniToken == tok and not fovMiniOpen then
				FovMiniAnchor.Visible = false
			end
		end)
	end
end

local function SetFogMiniOpen(open, instant)
	if open and not D.IsOpen then
		return
	end
	if not open and not fogMiniOpen and not FogMiniAnchor.Visible then
		return
	end
	if open and fogMiniOpen and FogMiniAnchor.Visible and not instant then
		return
	end

	fogMiniOpen = open and true or false
	fogMiniToken += 1
	local tok = fogMiniToken

	if fogMiniOpen then
		local targetScale = PositionSideMini(FogMiniAnchor, FOG_W, FOG_H, 1)
		FogMiniAnchor.Visible = true
		FogMiniScale.Scale = math.max(targetScale * 0.15, 0.05)
		FogMiniCard.GroupTransparency = 1
		FogMiniCorner.CornerRadius = UDim.new(0, 110)
		Tween(FogMiniCard, 0.22, { GroupTransparency = 0 }, Quint)
		Tween(FogMiniCorner, 0.36, { CornerRadius = UDim.new(0, FOG_R) }, Quint)
		Tween(FogMiniScale, 0.42, { Scale = targetScale }, Back)
	else
		fogSlidingInput = nil
		if D.ColorPicker and D.ColorPicker.Close then
			pcall(D.ColorPicker.Close, instant)
		end
		if instant then
			FogMiniCard.GroupTransparency = 1
			FogMiniScale.Scale = 0.12
			FogMiniAnchor.Visible = false
			return
		end
		local curScale = FogMiniScale.Scale
		Tween(FogMiniCard, 0.11, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		Tween(FogMiniScale, 0.11, { Scale = math.max(curScale * 0.25, 0.05) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		task.delay(0.11, function()
			if fogMiniToken == tok and not fogMiniOpen then
				FogMiniAnchor.Visible = false
			end
		end)
	end
end

Connect(FovCloseX.MouseButton1Click, function()
	SetFovMiniOpen(false, false)
end)

Connect(FogCloseX.MouseButton1Click, function()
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
		else
			if (fovMiniOpen or FovMiniAnchor.Visible) and (os.clock() - closedAt) >= 0.12 then
				SetFovMiniOpen(false, true)
			end
			if (fogMiniOpen or FogMiniAnchor.Visible) and (os.clock() - closedAt) >= 0.12 then
				SetFogMiniOpen(false, true)
			end
		end
	else
		if not lastMainOpen then
			lastMainOpen = true
			if fovMiniOpen then
				PositionSideMini(FovMiniAnchor, FOV_W, FOV_H, -1)
			end
			if fogMiniOpen then
				PositionSideMini(FogMiniAnchor, FOG_W, FOG_H, 1)
			end
		end
	end
end)

----------------------------------------------------------------
-- Строки FOV и Fog в разделе Home
----------------------------------------------------------------
local isMonoGlass = (D.ThemeName == "Mono")

local function CreateHomeModuleRow(name, titleText, descText, initialEnabled, onToggle, onOpenMini)
	HomeTab.Count = (HomeTab.Count or 0) + 1
	local row = New("Frame", {
		Name = name .. "Row",
		Size = UDim2.new(1, 0, 0, 46),
		BackgroundTransparency = initialEnabled and 0.3 or (isMonoGlass and 0.62 or 0.55),
		BorderSizePixel = 0,
		LayoutOrder = HomeTab.Count,
		Parent = HomeTab.Page,
	}, { Corner(18) })
	Paint(row, function(T)
		return {
			BackgroundColor3 = T.Row,
			BackgroundTransparency = initialEnabled and 0.3 or ((D.ThemeName == "Mono") and 0.62 or 0.55),
		}
	end)

	local stroke = New("UIStroke", {
		Color = Color3.fromRGB(255, 255, 255),
		Thickness = 1,
		Transparency = isMonoGlass and 0.52 or 1,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = row,
	})
	Paint(stroke, function()
		return { Transparency = (D.ThemeName == "Mono") and 0.52 or 1 }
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
		return { TextColor3 = initialEnabled and T.Text or T.Muted }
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
		return { BackgroundColor3 = initialEnabled and T.Accent or T.Off }
	})

	local knob = New("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = initialEnabled and UDim2.new(1, -18, 0.5, 0) or UDim2.new(0, 2, 0.5, 0),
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

	local function applyToggleVisual(on)
		Tween(track, 0.25, { BackgroundColor3 = on and Theme.Accent or Theme.Off })
		Tween(knob, 0.35, {
			Position = on and UDim2.new(1, -18, 0.5, 0) or UDim2.new(0, 2, 0.5, 0),
		}, Back)
		Tween(title, 0.25, { TextColor3 = on and Theme.Text or T.Muted })
		Tween(row, 0.25, { BackgroundTransparency = on and 0.3 or ((D.ThemeName == "Mono") and 0.62 or 0.55) })
	end

	Connect(toggleHit.MouseButton1Click, function()
		onToggle(applyToggleVisual)
	end)

	Connect(rowHit.MouseButton1Click, function()
		if not D.IsOpen and D.Open then
			D.Open()
		end
		onOpenMini()
	end)

	return applyToggleVisual
end

local applyFovVisual
applyFovVisual = CreateHomeModuleRow(
	"Fov",
	"FOV",
	"Поле зрения • автодетект и плавность до 290",
	FovState.Enabled,
	function(setVis)
		FovState.Enabled = not FovState.Enabled
		D.Flags["Home.FOV"] = FovState.Enabled
		SaveFov()
		setVis(FovState.Enabled)
		DetectPlaceFov()
		SyncFovUiFromState()
	end,
	function()
		SetFovMiniOpen(not fovMiniOpen, false)
	end
)

local applyFogVisual
applyFogVisual = CreateHomeModuleRow(
	"Fog",
	"Fog",
	"Туман • плотность и цвет в стиле визуалов",
	FogState.Enabled,
	function(setVis)
		FogState.Enabled = not FogState.Enabled
		D.Flags["Home.Fog"] = FovState.Enabled
		SaveFog()
		setVis(FogState.Enabled)
		ApplyVisualFog()
	end,
	function()
		SetFogMiniOpen(not fogMiniOpen, false)
	end
)

if FovState.Enabled then
	D.Flags["Home.FOV"] = true
	applyFovVisual(true)
end

if FogState.Enabled then
	D.Flags["Home.Fog"] = true
	applyFogVisual(true)
end

Connect(D.Gui.Destroying, function()
	pcall(function()
		RunService:UnbindFromRenderStep(FOV_BIND)
	end)
	RestoreOriginalLighting()
	if FovMiniAnchor then
		FovMiniAnchor:Destroy()
	end
	if FogMiniAnchor then
		FogMiniAnchor:Destroy()
	end
end)

print("[Dar3x] fov & fog loaded")
