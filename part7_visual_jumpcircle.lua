-- Dar3x Client | part7_visual_jumpcircle.lua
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

local JC_STORE = "jumpcircle"
local MIN_END, MAX_END = 3.0, 14.0

local JcState = {
	Enabled = false,
	EndSize = 6.7,
	Color = { 255, 255, 255 },
}

local saved = D.Store and D.Store.Read and D.Store.Read(JC_STORE)
if type(saved) == "table" then
	if type(saved.Enabled) == "boolean" then
		JcState.Enabled = saved.Enabled
	end
	if type(saved.EndSize) == "number" then
		JcState.EndSize = math.clamp(saved.EndSize, MIN_END, MAX_END)
	end
	if type(saved.Color) == "table" and #saved.Color >= 3 then
		JcState.Color = {
			math.clamp(tonumber(saved.Color[1]) or 255, 0, 255),
			math.clamp(tonumber(saved.Color[2]) or 255, 0, 255),
			math.clamp(tonumber(saved.Color[3]) or 255, 0, 255),
		}
	end
end

local function GetJcColor()
	return Color3.fromRGB(JcState.Color[1], JcState.Color[2], JcState.Color[3])
end

local function SaveJc()
	if D.Store and D.Store.Write then
		D.Store.Write(JC_STORE, JcState)
	end
end

local config = {
	StartSize = 1.2,
	Duration = 0.42,
	Cooldown = 0.14,
	RingThickness = 4,
	YOffset = 0.08,
}

local HomeTab = (D.Tabs and D.Tabs[1]) or D.AddTab("Home")

local sessionToken = 0
local lastSpawnTime = 0
local isAirborne = false
local effectsFolder = nil
local activeConnections = {}
local charAddedConn = nil
local activeTweens = {}

local function trackTween(tw)
	table.insert(activeTweens, tw)
	tw.Completed:Connect(function()
		local idx = table.find(activeTweens, tw)
		if idx then
			table.remove(activeTweens, idx)
		end
	end)
	return tw
end

local function clearCharacterConnections()
	for _, conn in ipairs(activeConnections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(activeConnections)
end

local function cleanupJumpCircles()
	sessionToken += 1
	isAirborne = false
	clearCharacterConnections()

	if charAddedConn then
		pcall(function()
			charAddedConn:Disconnect()
		end)
		charAddedConn = nil
	end

	for _, tw in ipairs(activeTweens) do
		pcall(function()
			tw:Cancel()
		end)
	end
	table.clear(activeTweens)

	local oldFolder = workspace:FindFirstChild("Dar3xJumpCircleFolder")
	if oldFolder then
		oldFolder:Destroy()
	end
	effectsFolder = nil
end

local function ensureEffectsFolder()
	if effectsFolder and effectsFolder.Parent then
		return effectsFolder
	end
	local folder = New("Folder", {
		Name = "Dar3xJumpCircleFolder",
		Parent = workspace,
	})
	effectsFolder = folder
	return folder
end

local function getGroundPosition(character)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then
		return nil
	end

	local folder = ensureEffectsFolder()
	local rayOrigin = root.Position
	local rayDirection = Vector3.new(0, -10, 0)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, folder }

	local result = workspace:Raycast(rayOrigin, rayDirection, params)
	if result then
		return result.Position
	end

	return Vector3.new(root.Position.X, root.Position.Y - 3, root.Position.Z)
end

local function spawnJumpCircle(originPos, token)
	if not JcState.Enabled or token ~= sessionToken or not originPos then
		return
	end

	local now = os.clock()
	if (now - lastSpawnTime) < config.Cooldown then
		return
	end
	lastSpawnTime = now

	local folder = ensureEffectsFolder()

	local anchor = New("Part", {
		Name = "JumpCircleRing",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Transparency = 1,
		Size = Vector3.new(config.StartSize, 0.05, config.StartSize),
		CFrame = CFrame.new(originPos.X, originPos.Y + config.YOffset, originPos.Z),
		Parent = folder,
	})

	local surfaceGui = New("SurfaceGui", {
		Face = Enum.NormalId.Top,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 50,
		AlwaysOnTop = false,
		LightInfluence = 0,
		Parent = anchor,
	})

	local ringFrame = New("Frame", {
		Name = "RingOutline",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = surfaceGui,
	}, { Round() })

	local ringStroke = New("UIStroke", {
		Color = GetJcColor(),
		Thickness = config.RingThickness,
		Transparency = 0.05,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = ringFrame,
	})

	local tInfo = TweenInfo.new(config.Duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	local sizeTween = trackTween(TweenService:Create(anchor, tInfo, {
		Size = Vector3.new(JcState.EndSize, 0.05, JcState.EndSize),
	}))
	local strokeTween = trackTween(TweenService:Create(ringStroke, tInfo, {
		Transparency = 1,
	}))

	sizeTween:Play()
	strokeTween:Play()

	sizeTween.Completed:Connect(function()
		if anchor and anchor.Parent then
			anchor:Destroy()
		end
	end)
end

local function hookCharacter(character, token)
	clearCharacterConnections()
	isAirborne = false
	if not JcState.Enabled or token ~= sessionToken or not character then
		return
	end

	local humanoid = character:WaitForChild("Humanoid", 10)
	if not humanoid or not JcState.Enabled or token ~= sessionToken then
		return
	end

	local jumpConn = humanoid.Jumping:Connect(function(isJumping)
		if isJumping and JcState.Enabled and token == sessionToken then
			isAirborne = true
			spawnJumpCircle(getGroundPosition(character), token)
		end
	end)

	local stateConn = humanoid.StateChanged:Connect(function(_, newState)
		if not JcState.Enabled or token ~= sessionToken then
			return
		end
		if newState == Enum.HumanoidStateType.Jumping then
			isAirborne = true
			spawnJumpCircle(getGroundPosition(character), token)
		elseif newState == Enum.HumanoidStateType.Freefall then
			isAirborne = true
		elseif newState == Enum.HumanoidStateType.Landed then
			if isAirborne then
				spawnJumpCircle(getGroundPosition(character), token)
			end
			isAirborne = false
		elseif newState == Enum.HumanoidStateType.Running or newState == Enum.HumanoidStateType.Seated then
			isAirborne = false
		end
	end)

	table.insert(activeConnections, jumpConn)
	table.insert(activeConnections, stateConn)
end

-- Общий Color Picker (с кнопками Confirm и ×)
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
	end)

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

-- Мини-окно размера и цвета JumpCircls
local MINI_W, MINI_H, MINI_RADIUS = 188, 168, 22
local miniOpen, miniToken = false, 0

local MiniAnchor = New("Frame", {
	Name = "JumpCircleMiniAnchor",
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
	Name = "JumpCircleMiniCard",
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
	Text = "JumpCircls",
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

local SizeLabel = New("TextLabel", {
	Position = UDim2.fromOffset(14, 42),
	Size = UDim2.new(0.5, -14, 0, 18),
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
	Size = UDim2.new(0.5, -14, 0, 18),
	BackgroundTransparency = 1,
	Text = string.format("%.1f", JcState.EndSize),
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

local initRatio = math.clamp((JcState.EndSize - MIN_END) / (MAX_END - MIN_END), 0, 1)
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

local JcColorBtn = New("TextButton", {
	Name = "JcColorPickerBtn",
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
Paint(JcColorBtn, function(T)
	return { BackgroundColor3 = T.Row }
end)

local JcColorSwatch = New("Frame", {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = UDim2.new(0, 10, 0.5, 0),
	Size = UDim2.fromOffset(14, 14),
	BackgroundColor3 = GetJcColor(),
	BorderSizePixel = 0,
	Parent = JcColorBtn,
}, { Round() })

local JcColorLbl = New("TextLabel", {
	Position = UDim2.fromOffset(30, 0),
	Size = UDim2.new(1, -38, 1, 0),
	BackgroundTransparency = 1,
	Text = "Color Picker",
	Font = Theme.FontBold,
	TextSize = 11,
	TextXAlignment = Enum.TextXAlignment.Left,
	Parent = JcColorBtn,
})
Paint(JcColorLbl, function(T)
	return { TextColor3 = T.Text }
end)
Press(JcColorBtn, JcColorBtn)

Connect(JcColorBtn.MouseButton1Click, function()
	PickerAPI.Open(GetJcColor(), function(newCol)
		JcState.Color = {
			math.round(newCol.R * 255),
			math.round(newCol.G * 255),
			math.round(newCol.B * 255),
		}
		JcColorSwatch.BackgroundColor3 = GetJcColor()
		SaveJc()
	end)
end)

local function ApplyEndSizeFromRatio(ratio)
	ratio = math.clamp(ratio, 0, 1)
	local val = math.floor((MIN_END + ratio * (MAX_END - MIN_END)) * 10 + 0.5) / 10
	JcState.EndSize = val
	SizeValue.Text = string.format("%.1f", val)
	Tween(ActiveFill, 0.14, { Size = UDim2.fromScale(ratio, 1) }, Quint)
	Tween(Thumb, 0.14, { Position = UDim2.fromScale(ratio, 0.5) }, Quint)
end

local slidingInput = nil
local function UpdateSliderByX(px)
	ApplyEndSizeFromRatio((px - TrackBar.AbsolutePosition.X) / math.max(TrackBar.AbsoluteSize.X, 1))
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
		SaveJc()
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
	local desiredX = mainCenterX - mainW * 0.5 - 12 - actualW * 0.5
	MiniAnchor.Position = UDim2.fromOffset(math.clamp(desiredX, minX, math.max(minX, maxX)), vp.Y * 0.5)
	return scale
end

if D.Keystrokes and type(D.Keystrokes.RegisterCustomizeMiniWindow) == "function" then
	D.Keystrokes.RegisterCustomizeMiniWindow("JumpCircls", MiniAnchor)
end

local function SetMiniOpen(open, instant)
	if open and not D.IsOpen then
		return
	end
	if not open and not miniOpen and not MiniAnchor.Visible then
		return
	end
	if open and miniOpen and MiniAnchor.Visible and not instant then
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
		slidingInput = nil
		if D.ColorPicker and D.ColorPicker.Close then
			pcall(D.ColorPicker.Close, instant)
		end
		if instant then
			MiniCard.GroupTransparency = 1
			MiniScale.Scale = 0.12
			MiniAnchor.Visible = false
			return
		end
		local curScale = MiniScale.Scale
		Tween(MiniCard, 0.11, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		Tween(MiniScale, 0.11, { Scale = math.max(curScale * 0.25, 0.05) }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		task.delay(0.11, function()
			if miniToken == tok and not miniOpen then
				MiniAnchor.Visible = false
			end
		end)
	end
end

local lastMainOpen = D.IsOpen
local closedAt = 0
Connect(RunService.Heartbeat, function()
	if not D.IsOpen then
		if lastMainOpen then
			lastMainOpen = false
			closedAt = os.clock()
			SetMiniOpen(false, false)
		elseif (miniOpen or MiniAnchor.Visible) and (os.clock() - closedAt) >= 0.12 then
			SetMiniOpen(false, true)
		end
	else
		if not lastMainOpen then
			lastMainOpen = true
			if miniOpen then
				PositionMiniAnchor()
			end
		end
	end
end)

Connect(CloseX.MouseButton1Click, function()
	SetMiniOpen(false, false)
end)

-- Строка JumpCircls в разделе Home
HomeTab.Count = (HomeTab.Count or 0) + 1
local isMonoGlass = (D.ThemeName == "Mono")
local JcRow = New("Frame", {
	Name = "JumpCirclsRow",
	Size = UDim2.new(1, 0, 0, 46),
	BackgroundTransparency = JcState.Enabled and 0.3 or (isMonoGlass and 0.62 or 0.55),
	BorderSizePixel = 0,
	LayoutOrder = HomeTab.Count,
	Parent = HomeTab.Page,
}, { Corner(18) })
Paint(JcRow, function(T)
	return {
		BackgroundColor3 = T.Row,
		BackgroundTransparency = JcState.Enabled and 0.3 or ((D.ThemeName == "Mono") and 0.62 or 0.55),
	}
end)

local JcStroke = New("UIStroke", {
	Color = Color3.fromRGB(255, 255, 255),
	Thickness = 1,
	Transparency = isMonoGlass and 0.52 or 1,
	ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	Parent = JcRow,
})
Paint(JcStroke, function()
	return { Transparency = (D.ThemeName == "Mono") and 0.52 or 1 }
end)

local JcTitle = New("TextLabel", {
	Position = UDim2.fromOffset(16, 6),
	Size = UDim2.new(1, -84, 0, 20),
	BackgroundTransparency = 1,
	Text = "JumpCircls",
	Font = Theme.Font,
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = JcRow,
})
Paint(JcTitle, function(T)
	return { TextColor3 = JcState.Enabled and T.Text or T.Muted }
end)

local JcDesc = New("TextLabel", {
	Position = UDim2.fromOffset(16, 25),
	Size = UDim2.new(1, -84, 0, 14),
	BackgroundTransparency = 1,
	Text = "Обруч при прыжке и приземлении",
	Font = Theme.Font,
	TextSize = 10,
	TextTransparency = 0.2,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Parent = JcRow,
})
Paint(JcDesc, function(T)
	return { TextColor3 = T.Muted }
end)

local JcRowHit = New("TextButton", {
	Name = "JcRowHit",
	Size = UDim2.new(1, -60, 1, 0),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 2,
	Parent = JcRow,
})
Press(JcRowHit, JcRow)

local JcTrack = New("Frame", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -12, 0.5, 0),
	Size = UDim2.fromOffset(36, 20),
	BorderSizePixel = 0,
	ZIndex = 3,
	Parent = JcRow,
}, { Corner(10) })
Paint(JcTrack, function(T)
	return { BackgroundColor3 = JcState.Enabled and T.Accent or T.Off }
end)

local JcKnob = New("Frame", {
	AnchorPoint = Vector2.new(0, 0.5),
	Position = JcState.Enabled and UDim2.new(1, -18, 0.5, 0) or UDim2.new(0, 2, 0.5, 0),
	Size = UDim2.fromOffset(16, 16),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BorderSizePixel = 0,
	ZIndex = 4,
	Parent = JcTrack,
}, { Corner(8) })

local JcToggleHit = New("TextButton", {
	Name = "JcToggleHit",
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -4, 0.5, 0),
	Size = UDim2.fromOffset(52, 42),
	BackgroundTransparency = 1,
	Text = "",
	ZIndex = 5,
	Parent = JcRow,
})
Press(JcToggleHit, JcTrack)

local function SetJumpCircleState(enable)
	local on = enable and true or false
	JcState.Enabled = on
	D.Flags["Home.JumpCircls"] = on
	SaveJc()

	Tween(JcTrack, 0.25, { BackgroundColor3 = on and Theme.Accent or Theme.Off })
	Tween(JcKnob, 0.35, {
		Position = on and UDim2.new(1, -18, 0.5, 0) or UDim2.new(0, 2, 0.5, 0),
	}, Back)
	Tween(JcTitle, 0.25, { TextColor3 = on and Theme.Text or T.Muted })
	Tween(JcRow, 0.25, { BackgroundTransparency = on and 0.3 or ((D.ThemeName == "Mono") and 0.62 or 0.55) })

	if on then
		cleanupJumpCircles()
		JcState.Enabled = true
		local token = sessionToken
		ensureEffectsFolder()

		charAddedConn = localPlayer.CharacterAdded:Connect(function(newChar)
			if JcState.Enabled and token == sessionToken then
				task.spawn(hookCharacter, newChar, token)
			end
		end)

		if localPlayer.Character then
			task.spawn(hookCharacter, localPlayer.Character, token)
		end
	else
		cleanupJumpCircles()
	end
end

Connect(JcToggleHit.MouseButton1Click, function()
	SetJumpCircleState(not JcState.Enabled)
end)

Connect(JcRowHit.MouseButton1Click, function()
	if not D.IsOpen and D.Open then
		D.Open()
	end
	SetMiniOpen(not miniOpen, false)
end)

if JcState.Enabled then
	SetJumpCircleState(true)
end

Connect(D.Gui.Destroying, function()
	cleanupJumpCircles()
	if MiniAnchor then
		MiniAnchor:Destroy()
	end
end)

print("[Dar3x] jumpcircle loaded")
