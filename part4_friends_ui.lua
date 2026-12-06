-- Dar3x Client | part4_friends_ui.lua (v1.1.0)
--[[
	Интерфейс друзей, заявок и личного чата (логика в part3_social.lua).
	Сохраняет дизайн и темы Dar3x Client, без читерных/игровых преимуществ.
]]

local D = _G.Dar3xClient
local S = _G.Dar3xSocial
if not D or not D.AddPage or not D.ContentLayer or not S then
	warn("[Dar3x] part4_friends_ui: требуются part1_core.lua и part3_social.lua")
	return
end

local Players = game:GetService("Players")
local TextService = game:GetService("TextService")

local U = D.Util
local New, Corner, Round, Tween, Press, Connect = U.New, U.Corner, U.Round, U.Tween, U.Press, U.Connect
local Quint, Back = U.Quint, U.Back
local Theme = D.Theme
local Paint = D.Paint

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local ICON_FRIENDS = 115391641942163
local ICON_ADD = 97866425000645
local GREEN = Color3.fromRGB(46, 204, 113)
local RED = Color3.fromRGB(231, 76, 60)
local WHITE = Color3.new(1, 1, 1)

local alive = true

----------------------------------------------------------------
-- Вспомогательные функции UI
----------------------------------------------------------------
local function Label(parent, props, key)
	local base = {
		BackgroundTransparency = 1,
		Font = Theme.Font,
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = parent,
	}
	for k, v in pairs(props) do
		base[k] = v
	end
	local l = New("TextLabel", base)
	if key then
		Paint(l, function(T)
			return { TextColor3 = T[key] }
		end)
	end
	return l
end

local function SoftPress(hit, visual)
	local sc = New("UIScale", { Parent = visual })
	hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			Tween(sc, 0.12, { Scale = 0.96 })
		end
	end)
	hit.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			Tween(sc, 0.4, { Scale = 1 }, Back)
		end
	end)
end

local avatarCache = {}
local function Avatar(parent, uid, size)
	local img = New("ImageLabel", {
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Theme.Off,
		BorderSizePixel = 0,
		ScaleType = Enum.ScaleType.Crop,
		Parent = parent,
	}, { Round() })
	if avatarCache[uid] then
		img.Image = avatarCache[uid]
	else
		task.spawn(function()
			local id = tonumber(uid)
			if not id then
				return
			end
			for _ = 1, 3 do
				local ok, content, ready = pcall(function()
					return Players:GetUserThumbnailAsync(id, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
				end)
				if ok and content then
					avatarCache[uid] = content
					if img.Parent then
						img.Image = content
					end
					if ready then
						return
					end
				end
				task.wait(1)
			end
		end)
	end
	return img
end

local function ClearGui(container)
	for _, c in ipairs(container:GetChildren()) do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
end

local function TimeText(t)
	local ok, lt = pcall(function()
		return DateTime.fromUnixTimestamp(t):ToLocalTime()
	end)
	if ok and type(lt) == "table" then
		return string.format("%02d:%02d", lt.Hour, lt.Minute)
	end
	return "--:--"
end

local function MakePanel(page)
	local panel = New("Frame", {
		Position = UDim2.fromOffset(16, 12),
		Size = UDim2.new(1, -32, 0, 236),
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Parent = page,
	}, { Corner(20) })
	Paint(panel, function(T)
		return { BackgroundColor3 = T.Row }
	end)
	return panel
end

local function MakeInput(parent, props, placeholder)
	local wrap = New("Frame", {
		Position = props.Position,
		Size = props.Size,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		Parent = parent,
	}, { Round() })
	Paint(wrap, function(T)
		return { BackgroundColor3 = T.Bg }
	end)
	local box = New("TextBox", {
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(1, -28, 1, 0),
		BackgroundTransparency = 1,
		Font = Theme.Font,
		TextSize = 13,
		Text = "",
		PlaceholderText = placeholder,
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = wrap,
	})
	Paint(box, function(T)
		return { TextColor3 = T.Text, PlaceholderColor3 = T.Muted }
	end)
	return box, wrap
end

local RefreshFriends, SelectChat, RenderChat, UpdateBadge, UpdateHeadStatus, ResetChatView

----------------------------------------------------------------
-- ВКЛАДКА "ДРУЗЬЯ" (список друзей + личный чат)
----------------------------------------------------------------
local FriendsPage = D.AddPage("Friends", ICON_FRIENDS, { Full = true })
local FPanel = MakePanel(FriendsPage)

local Left = New("Frame", { Size = UDim2.new(0, 196, 1, 0), BackgroundTransparency = 1, Parent = FPanel })
local Divider = New("Frame", {
	Position = UDim2.fromOffset(196, 14),
	Size = UDim2.new(0, 1, 1, -28),
	BorderSizePixel = 0,
	BackgroundTransparency = 0.7,
	Parent = FPanel,
})
Paint(Divider, function(T)
	return { BackgroundColor3 = T.Muted }
end)

Label(Left, {
	Text = "Друзья",
	Font = Theme.FontBold,
	TextSize = 18,
	Position = UDim2.fromOffset(16, 12),
	Size = UDim2.fromOffset(90, 24),
}, "Text")
local OnlineLabel = Label(Left, {
	RichText = true,
	Text = "",
	TextSize = 13,
	TextXAlignment = Enum.TextXAlignment.Right,
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -12, 0, 16),
	Size = UDim2.fromOffset(86, 18),
}, "Muted")

local SearchBox = MakeInput(Left, {
	Position = UDim2.fromOffset(12, 44),
	Size = UDim2.fromOffset(172, 28),
}, "Поиск друзей...")

local FList = New("ScrollingFrame", {
	Position = UDim2.fromOffset(8, 80),
	Size = UDim2.fromOffset(184, 148),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 2,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	Parent = Left,
}, {
	New("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
})
Paint(FList, function(T)
	return { ScrollBarImageColor3 = T.Accent }
end)

local Right = New("Frame", {
	Position = UDim2.fromOffset(197, 0),
	Size = UDim2.new(1, -197, 1, 0),
	BackgroundTransparency = 1,
	Parent = FPanel,
})
local EmptyLabel = Label(Right, {
	Text = "Выберите друга",
	TextXAlignment = Enum.TextXAlignment.Center,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(220, 24),
}, "Muted")

local Chat = New("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	Visible = false,
	Parent = Right,
})

local HeadAvatar = New("Frame", {
	Position = UDim2.fromOffset(14, 8),
	Size = UDim2.fromOffset(30, 30),
	BackgroundTransparency = 1,
	Parent = Chat,
})
local HeadName = Label(Chat, {
	Text = "",
	Font = Theme.FontBold,
	TextSize = 14,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Position = UDim2.fromOffset(52, 4),
	Size = UDim2.new(1, -124, 0, 17),
}, "Text")
local HeadStatus = Label(Chat, {
	Text = "",
	TextSize = 11,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Position = UDim2.fromOffset(52, 22),
	Size = UDim2.new(1, -124, 0, 15),
})

local RemoveFriendBtn = New("TextButton", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -12, 0, 23),
	Size = UDim2.fromOffset(56, 22),
	BackgroundColor3 = Theme.Off,
	BorderSizePixel = 0,
	AutoButtonColor = false,
	Text = "Удалить",
	Font = Theme.Font,
	TextSize = 11,
	TextColor3 = RED,
	Parent = Chat,
}, { Round() })
SoftPress(RemoveFriendBtn, RemoveFriendBtn)

local HeadLine = New("Frame", {
	Position = UDim2.fromOffset(0, 46),
	Size = UDim2.new(1, -12, 0, 1),
	BorderSizePixel = 0,
	BackgroundTransparency = 0.75,
	Parent = Chat,
})
Paint(HeadLine, function(T)
	return { BackgroundColor3 = T.Muted }
end)

local Msgs = New("ScrollingFrame", {
	Position = UDim2.fromOffset(0, 50),
	Size = UDim2.new(1, -8, 0, 140),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 2,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	Parent = Chat,
}, {
	New("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder }),
})
Paint(Msgs, function(T)
	return { ScrollBarImageColor3 = T.Accent }
end)

local Input = MakeInput(Chat, {
	Position = UDim2.fromOffset(12, 196),
	Size = UDim2.new(1, -62, 0, 32),
}, "Написать сообщение...")

local SendBtn = New("TextButton", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -12, 0, 196),
	Size = UDim2.fromOffset(32, 32),
	BorderSizePixel = 0,
	AutoButtonColor = false,
	Text = "↑",
	Font = Theme.FontBold,
	TextSize = 18,
	TextColor3 = WHITE,
	Parent = Chat,
}, { Round() })
Paint(SendBtn, function(T)
	return { BackgroundColor3 = T.Accent }
end)
Press(SendBtn, SendBtn)

local currentUid = nil
local msgOrder = 0
local MAXW = 230

ResetChatView = function()
	currentUid = nil
	S.ActiveChat = nil
	Chat.Visible = false
	EmptyLabel.Visible = true
end

local function ClearMsgs()
	ClearGui(Msgs)
	msgOrder = 0
end

local function ScrollDown()
	task.delay(0.06, function()
		if Msgs.Parent then
			Msgs.CanvasPosition = Vector2.new(0, Msgs.AbsoluteCanvasSize.Y)
		end
	end)
end

local function AddBubble(m)
	msgOrder += 1
	local mine = m.o == "me"
	local text = tostring(m.x or "")
	local size = TextService:GetTextSize(text, 14, Theme.Font, Vector2.new(MAXW, 4000))
	local bw = math.max(size.X, 44) + 24
	local bh = size.Y + 30

	local row = New("Frame", {
		Size = UDim2.new(1, 0, 0, bh + 6),
		BackgroundTransparency = 1,
		LayoutOrder = msgOrder,
		Parent = Msgs,
	})
	local bubble = New("Frame", {
		AnchorPoint = Vector2.new(mine and 1 or 0, 0),
		Position = UDim2.new(mine and 1 or 0, mine and -6 or 6, 0, 3),
		Size = UDim2.fromOffset(bw, bh),
		BackgroundColor3 = mine and Theme.Accent or Theme.Off,
		BorderSizePixel = 0,
		Parent = row,
	}, { Corner(14) })
	Label(bubble, {
		Text = text,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextColor3 = mine and WHITE or Theme.Text,
		Position = UDim2.fromOffset(12, 7),
		Size = UDim2.fromOffset(size.X + 4, size.Y),
	})
	Label(bubble, {
		Text = TimeText(m.t or os.time()),
		TextSize = 11,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = mine and Color3.fromRGB(225, 225, 235) or Theme.Muted,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -10, 1, -5),
		Size = UDim2.fromOffset(50, 12),
	})
end

function RenderChat()
	ClearMsgs()
	if not currentUid or not S.IsFriend(currentUid) then
		ResetChatView()
		return
	end
	for _, m in ipairs(S.GetChat(currentUid)) do
		AddBubble(m)
	end
	ScrollDown()
end

local function FriendInfo(uid)
	for _, f in ipairs(S.Friends()) do
		if f.uid == uid then
			return f
		end
	end
	return nil
end

function UpdateHeadStatus()
	if not currentUid then
		return
	end
	local f = FriendInfo(currentUid)
	local online = S.IsOnline(currentUid)
	local stateText = online and "Онлайн" or "Оффлайн"
	HeadStatus.Text = stateText .. " • ID: " .. tostring(currentUid) .. (f and (" • @" .. f.name) or "")
	HeadStatus.TextColor3 = online and GREEN or RED
end

function RefreshFriends()
	ClearGui(FList)
	local filter = SearchBox.Text:lower()
	local order = 0
	for _, f in ipairs(S.Friends()) do
		local matchName = f.name:lower():find(filter, 1, true) ~= nil
		local matchDisp = f.displayName:lower():find(filter, 1, true) ~= nil
		local matchUid = tostring(f.uid):find(filter, 1, true) ~= nil
		if filter == "" or matchName or matchDisp or matchUid then
			order += 1
			local selected = f.uid == currentUid
			local btn = New("TextButton", {
				Size = UDim2.new(1, -4, 0, 46),
				BackgroundColor3 = selected and Theme.Accent or Theme.Row,
				BackgroundTransparency = selected and 0 or 1,
				BorderSizePixel = 0,
				AutoButtonColor = false,
				Text = "",
				LayoutOrder = order,
				Parent = FList,
			}, { Corner(14) })
			SoftPress(btn, btn)

			local av = Avatar(btn, f.uid, 34)
			av.Position = UDim2.fromOffset(8, 6)
			if f.online then
				New("Frame", {
					Position = UDim2.fromOffset(34, 32),
					Size = UDim2.fromOffset(10, 10),
					BackgroundColor3 = GREEN,
					BorderSizePixel = 0,
					ZIndex = 3,
					Parent = btn,
				}, { Round() })
			end
			Label(btn, {
				Text = f.displayName,
				TextColor3 = selected and WHITE or Theme.Text,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.fromOffset(50, 5),
				Size = UDim2.new(1, -92, 0, 18),
			})
			Label(btn, {
				Text = (f.online and "Онлайн" or "Оффлайн") .. " • @" .. f.name,
				TextColor3 = f.online and GREEN or RED,
				TextSize = 11,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Position = UDim2.fromOffset(50, 24),
				Size = UDim2.new(1, -92, 0, 16),
			})
			if f.unread > 0 then
				local badge = New("Frame", {
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -8, 0.5, 0),
					Size = UDim2.fromOffset(30, 18),
					BackgroundColor3 = GREEN,
					BorderSizePixel = 0,
					Parent = btn,
				}, { Round() })
				Label(badge, {
					Text = "+" .. f.unread,
					Font = Theme.FontBold,
					TextSize = 11,
					TextColor3 = WHITE,
					TextXAlignment = Enum.TextXAlignment.Center,
					Size = UDim2.fromScale(1, 1),
				})
			end
			btn.MouseButton1Click:Connect(function()
				SelectChat(f.uid)
			end)
		end
	end
	OnlineLabel.Text = '<font color="#2ecc71">●</font> ' .. S.OnlineCount() .. " онлайн"
end

function SelectChat(uid)
	if not S.IsFriend(uid) then
		return
	end
	currentUid = uid
	S.ActiveChat = uid
	S.MarkRead(uid)
	local f = FriendInfo(uid)
	EmptyLabel.Visible = false
	Chat.Visible = true
	ClearGui(HeadAvatar)
	Avatar(HeadAvatar, uid, 30)
	HeadName.Text = f and f.displayName or ("User_" .. tostring(uid))
	UpdateHeadStatus()
	RenderChat()
	RefreshFriends()
end

Connect(RemoveFriendBtn.MouseButton1Click, function()
	if not currentUid then
		return
	end
	local target = currentUid
	ResetChatView()
	S.RemoveFriend(target)
end)

function UpdateBadge()
	local total = S.TotalUnread()
	local onPage = D.IsOpen and D.GetPage() == "Friends"
	if total > 0 and not onPage then
		D.SetBadge("Friends", "+" .. total)
	else
		D.SetBadge("Friends", nil)
	end
end

local function SendCurrent()
	if not currentUid then
		return
	end
	if S.SendMessage(currentUid, Input.Text) then
		Input.Text = ""
	end
end
Connect(SendBtn.MouseButton1Click, SendCurrent)
Connect(Input.FocusLost, function(enter)
	if enter then
		SendCurrent()
	end
end)
Connect(SearchBox:GetPropertyChangedSignal("Text"), function()
	RefreshFriends()
end)

----------------------------------------------------------------
-- ВКЛАДКА "ДОБАВИТЬ ДРУГА"
----------------------------------------------------------------
local AddHolder = D.AddPage("AddFriend", ICON_ADD, { Full = true })
local APanel = MakePanel(AddHolder)

Label(APanel, {
	Text = "Добавить друга",
	Font = Theme.FontBold,
	TextSize = 18,
	Position = UDim2.fromOffset(20, 12),
	Size = UDim2.fromOffset(240, 24),
}, "Text")

local ASearch = MakeInput(APanel, {
	Position = UDim2.fromOffset(16, 46),
	Size = UDim2.new(1, -32, 0, 32),
}, "Username или UserId...")

local AList = New("ScrollingFrame", {
	Position = UDim2.fromOffset(12, 88),
	Size = UDim2.new(1, -24, 0, 140),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 2,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	Parent = APanel,
}, {
	New("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
})
Paint(AList, function(T)
	return { ScrollBarImageColor3 = T.Accent }
end)

local AHint = Label(APanel, {
	Text = "Введите Username или UserId",
	TextXAlignment = Enum.TextXAlignment.Center,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0, 156),
	Size = UDim2.fromOffset(300, 24),
}, "Muted")

local resultsState = { kind = "idle" }

local function ResultRow(u, i)
	local row = New("Frame", {
		Size = UDim2.new(1, -6, 0, 46),
		BackgroundColor3 = Theme.Bg,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		LayoutOrder = i,
		Parent = AList,
	}, { Corner(14) })
	local av = Avatar(row, u.uid, 32)
	av.Position = UDim2.fromOffset(8, 7)

	Label(row, {
		Text = u.displayName,
		TextColor3 = Theme.Text,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(50, 5),
		Size = UDim2.new(1, -155, 0, 18),
	})
	Label(row, {
		Text = "@" .. u.name .. " • ID: " .. tostring(u.uid),
		TextColor3 = Theme.Muted,
		TextSize = 11,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(50, 24),
		Size = UDim2.new(1, -155, 0, 15),
	})

	if u.friend then
		Label(row, {
			Text = "Друг",
			TextColor3 = Theme.Muted,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -14, 0.5, 0),
			Size = UDim2.fromOffset(60, 20),
		})
		return
	end

	if S.IsSent(u.uid) then
		local cancelBtn = New("TextButton", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Size = UDim2.fromOffset(74, 28),
			BackgroundColor3 = Theme.Off,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "Отменить",
			Font = Theme.Font,
			TextSize = 12,
			TextColor3 = Theme.Text,
			Parent = row,
		}, { Round() })
		SoftPress(cancelBtn, cancelBtn)
		cancelBtn.MouseButton1Click:Connect(function()
			S.CancelRequest(u.uid)
		end)
		return
	end

	local btn = New("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "+",
		Font = Theme.FontBold,
		TextSize = 20,
		TextColor3 = WHITE,
		Parent = row,
	}, { Round() })
	SoftPress(btn, btn)

	local function Dim(on)
		Tween(btn, 0.25, { BackgroundTransparency = on and 0.7 or 0, TextTransparency = on and 0.6 or 0 })
	end
	local left = S.CooldownLeft(u.uid)
	if left > 0 then
		Dim(true)
		task.delay(left, function()
			if btn.Parent then
				Dim(false)
			end
		end)
	end

	btn.MouseButton1Click:Connect(function()
		if S.CooldownLeft(u.uid) > 0 then
			return
		end
		if S.SendRequest(u.uid, u.name, u.displayName) then
			Dim(true)
			task.delay(S.Config.REQUEST_COOLDOWN, function()
				if btn.Parent then
					Dim(false)
				end
			end)
		end
	end)
end

local function RenderResults()
	ClearGui(AList)
	local st = resultsState
	if st.kind ~= "list" then
		AHint.Visible = true
		AHint.Text = ({
			idle = "Введите Username или UserId",
			loading = "Поиск...",
			empty = "Никого не нашли",
			error = S.HasServer() and "Нет связи с сервером" or "Укажите DB_URL в part3_social.lua",
		})[st.kind] or ""
		return
	end
	AHint.Visible = false
	for i, u in ipairs(st.list) do
		u.friend = S.IsFriend(u.uid)
		u.sent = S.IsSent(u.uid)
		ResultRow(u, i)
	end
end

local searchToken = 0
Connect(ASearch:GetPropertyChangedSignal("Text"), function()
	searchToken += 1
	local token = searchToken
	local q = ASearch.Text
	if #q == 0 then
		resultsState = { kind = "idle" }
		RenderResults()
		return
	end
	resultsState = { kind = "loading" }
	RenderResults()
	task.delay(0.5, function()
		if token ~= searchToken then
			return
		end
		S.Search(q, function(list)
			if token ~= searchToken then
				return
			end
			if not list then
				resultsState = { kind = "error" }
			elseif #list == 0 then
				resultsState = { kind = "empty" }
			else
				resultsState = { kind = "list", list = list }
			end
			RenderResults()
		end)
	end)
end)

----------------------------------------------------------------
-- Кнопка "Запросы" и окно входящих/отправленных заявок
----------------------------------------------------------------
local ReqBtn = New("TextButton", {
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -20, 1, -16),
	Size = UDim2.fromOffset(112, 34),
	BorderSizePixel = 0,
	AutoButtonColor = false,
	Text = "Запросы",
	Font = Theme.FontBold,
	TextSize = 14,
	TextColor3 = WHITE,
	Parent = AddHolder,
}, { Round() })
Paint(ReqBtn, function(T)
	return { BackgroundColor3 = T.Accent }
end)
Press(ReqBtn, ReqBtn)

local ReqBadge = New("Frame", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, 4, 0, -6),
	Size = UDim2.fromOffset(22, 18),
	BackgroundColor3 = GREEN,
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 3,
	Parent = ReqBtn,
}, { Round() })
local ReqBadgeText = Label(ReqBadge, {
	Text = "0",
	Font = Theme.FontBold,
	TextSize = 11,
	TextColor3 = WHITE,
	TextXAlignment = Enum.TextXAlignment.Center,
	Size = UDim2.fromScale(1, 1),
})

local function UpdateReqBadge()
	local n = S.RequestCount()
	ReqBadge.Visible = n > 0
	ReqBadgeText.Text = tostring(n)
end

local Overlay = New("CanvasGroup", {
	Name = "RequestsOverlay",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	GroupTransparency = 1,
	Visible = false,
	ZIndex = 20,
	Parent = D.ContentLayer,
})
local Backdrop = New("TextButton", {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 0.5,
	BorderSizePixel = 0,
	AutoButtonColor = false,
	Text = "",
	Parent = Overlay,
})
local CardStroke = New("UIStroke", {
	Thickness = 1,
	Transparency = 0.3,
	ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
})
local Card = New("Frame", {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(420, 244),
	BackgroundTransparency = 0.04,
	BorderSizePixel = 0,
	Active = true,
	Parent = Overlay,
}, { Corner(22), CardStroke })
Paint(Card, function(T)
	return { BackgroundColor3 = T.Bg }
end)
Paint(CardStroke, function(T)
	return { Color = T.DockStroke }
end)
local CardScale = New("UIScale", { Parent = Card })

Label(Card, {
	Text = "Запросы в друзья",
	Font = Theme.FontBold,
	TextSize = 17,
	Position = UDim2.fromOffset(20, 14),
	Size = UDim2.fromOffset(240, 24),
}, "Text")

local CloseBtn = New("TextButton", {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -12, 0, 12),
	Size = UDim2.fromOffset(28, 28),
	BorderSizePixel = 0,
	AutoButtonColor = false,
	Text = "×",
	Font = Theme.FontBold,
	TextSize = 20,
	Parent = Card,
}, { Round() })
Paint(CloseBtn, function(T)
	return { BackgroundColor3 = T.Off, TextColor3 = T.Text }
end)
Press(CloseBtn, CloseBtn)

local RList = New("ScrollingFrame", {
	Position = UDim2.fromOffset(12, 50),
	Size = UDim2.new(1, -24, 0, 142),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 2,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	Parent = Card,
}, {
	New("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
})
Paint(RList, function(T)
	return { ScrollBarImageColor3 = T.Accent }
end)

local REmpty = Label(Card, {
	Text = "Запросов нет",
	TextXAlignment = Enum.TextXAlignment.Center,
	AnchorPoint = Vector2.new(0.5, 0.5),
	Position = UDim2.new(0.5, 0, 0, 120),
	Size = UDim2.fromOffset(240, 24),
}, "Muted")

local ClearBtn = New("TextButton", {
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -12),
	Size = UDim2.fromOffset(170, 32),
	BorderSizePixel = 0,
	AutoButtonColor = false,
	Text = "Очистить входящие",
	Font = Theme.FontBold,
	TextSize = 13,
	Parent = Card,
}, { Round() })
Paint(ClearBtn, function(T)
	return { BackgroundColor3 = T.Off, TextColor3 = T.Text }
end)
Press(ClearBtn, ClearBtn)

local function RemoveRow(row, after)
	if row:GetAttribute("busy") then
		return
	end
	row:SetAttribute("busy", true)
	Tween(row, 0.25, { GroupTransparency = 1 }, Quint)
	task.delay(0.15, function()
		Tween(row, 0.3, { Size = UDim2.new(1, -6, 0, 0) }, Quint)
	end)
	task.delay(0.46, after)
end

local function IncomingRow(r, i)
	local row = New("CanvasGroup", {
		Size = UDim2.new(1, -6, 0, 50),
		BackgroundColor3 = Theme.Row,
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
		LayoutOrder = i,
		Parent = RList,
	}, { Corner(14) })
	local av = Avatar(row, r.uid, 32)
	av.Position = UDim2.fromOffset(8, 9)
	Label(row, {
		Text = r.displayName,
		TextColor3 = Theme.Text,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(50, 6),
		Size = UDim2.new(1, -145, 0, 18),
	})
	Label(row, {
		Text = "Входящий • @" .. r.name .. " • ID: " .. tostring(r.uid),
		TextSize = 11,
		TextColor3 = Theme.Muted,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(50, 25),
		Size = UDim2.new(1, -145, 0, 16),
	})

	local minus = New("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -48, 0.5, 0),
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = Theme.Off,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "-",
		Font = Theme.FontBold,
		TextSize = 22,
		TextColor3 = Theme.Text,
		Parent = row,
	}, { Round() })
	local plus = New("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = Theme.Accent,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "+",
		Font = Theme.FontBold,
		TextSize = 20,
		TextColor3 = WHITE,
		Parent = row,
	}, { Round() })
	SoftPress(minus, minus)
	SoftPress(plus, plus)

	minus.MouseButton1Click:Connect(function()
		RemoveRow(row, function()
			S.Decline(r.uid)
		end)
	end)
	plus.MouseButton1Click:Connect(function()
		RemoveRow(row, function()
			S.Accept(r.uid)
		end)
	end)
end

local function SentRow(s, i)
	local row = New("CanvasGroup", {
		Size = UDim2.new(1, -6, 0, 48),
		BackgroundColor3 = Theme.Row,
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		LayoutOrder = i,
		Parent = RList,
	}, { Corner(14) })
	local av = Avatar(row, s.uid, 32)
	av.Position = UDim2.fromOffset(8, 8)
	Label(row, {
		Text = s.displayName,
		TextColor3 = Theme.Text,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(50, 6),
		Size = UDim2.new(1, -145, 0, 18),
	})
	Label(row, {
		Text = "Отправлено • @" .. s.name .. " • ID: " .. tostring(s.uid),
		TextSize = 11,
		TextColor3 = Theme.Muted,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(50, 25),
		Size = UDim2.new(1, -145, 0, 15),
	})

	local cancelBtn = New("TextButton", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromOffset(74, 28),
		BackgroundColor3 = Theme.Off,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = "Отменить",
		Font = Theme.Font,
		TextSize = 12,
		TextColor3 = Theme.Text,
		Parent = row,
	}, { Round() })
	SoftPress(cancelBtn, cancelBtn)
	cancelBtn.MouseButton1Click:Connect(function()
		RemoveRow(row, function()
			S.CancelRequest(s.uid)
		end)
	end)
end

local function RenderRequests()
	ClearGui(RList)
	local incoming = S.Requests()
	local sent = S.SentRequests()
	REmpty.Visible = (#incoming == 0 and #sent == 0)
	ClearBtn.Visible = (#incoming > 0)

	local order = 0
	for _, r in ipairs(incoming) do
		order += 1
		IncomingRow(r, order)
	end
	for _, s in ipairs(sent) do
		order += 1
		SentRow(s, order)
	end
end

local overlayOpen = false

local function OpenRequests()
	RenderRequests()
	overlayOpen = true
	Overlay.Visible = true
	Overlay.GroupTransparency = 1
	CardScale.Scale = 0.9
	Tween(Overlay, 0.25, { GroupTransparency = 0 }, Quint)
	Tween(CardScale, 0.45, { Scale = 1 }, Back)
end

local function CloseRequests(instant)
	if not overlayOpen then
		return
	end
	overlayOpen = false
	if instant then
		Overlay.Visible = false
		Overlay.GroupTransparency = 1
		return
	end
	Tween(Overlay, 0.2, { GroupTransparency = 1 })
	Tween(CardScale, 0.2, { Scale = 0.94 })
	task.delay(0.22, function()
		if not overlayOpen then
			Overlay.Visible = false
		end
	end)
end

Connect(ReqBtn.MouseButton1Click, OpenRequests)
Connect(Backdrop.MouseButton1Click, function()
	CloseRequests(false)
end)
Connect(CloseBtn.MouseButton1Click, function()
	CloseRequests(false)
end)
Connect(ClearBtn.MouseButton1Click, function()
	S.ClearRequests()
	RenderRequests()
end)

----------------------------------------------------------------
-- Уведомление о входящей заявке (правый нижний угол)
----------------------------------------------------------------
local oldToast = PlayerGui:FindFirstChild("Dar3xToast")
if oldToast then
	oldToast:Destroy()
end

local ToastGui = New("ScreenGui", {
	Name = "Dar3xToast",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 997,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	Parent = PlayerGui,
})
local ToastFade = New("CanvasGroup", {
	AnchorPoint = Vector2.new(1, 1),
	Position = UDim2.new(1, -14, 1, -112),
	Size = UDim2.fromOffset(400, 52),
	BackgroundTransparency = 1,
	GroupTransparency = 1,
	Visible = false,
	Parent = ToastGui,
})
local ToastStroke = New("UIStroke", {
	Thickness = 1,
	Transparency = 0.3,
	ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
})
local ToastPill = New("TextButton", {
	AnchorPoint = Vector2.new(1, 0.5),
	Position = UDim2.new(1, -2, 0.5, 0),
	Size = UDim2.fromOffset(0, 44),
	AutomaticSize = Enum.AutomaticSize.X,
	BackgroundTransparency = 0.06,
	BorderSizePixel = 0,
	AutoButtonColor = false,
	Text = "",
	Parent = ToastFade,
}, {
	Round(),
	ToastStroke,
	New("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }),
	New("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}),
})
Paint(ToastPill, function(T)
	return { BackgroundColor3 = T.Bg }
end)
Paint(ToastStroke, function(T)
	return { Color = T.DockStroke }
end)

local ToastAvatar = New("Frame", {
	Size = UDim2.fromOffset(32, 32),
	BackgroundTransparency = 1,
	LayoutOrder = 1,
	Parent = ToastPill,
})
local ToastText = Label(ToastPill, {
	Text = "",
	Font = Theme.FontBold,
	TextSize = 14,
	AutomaticSize = Enum.AutomaticSize.X,
	Size = UDim2.fromOffset(0, 20),
	LayoutOrder = 2,
}, "Text")
New("ImageLabel", {
	Size = UDim2.fromOffset(28, 28),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BorderSizePixel = 0,
	Image = "rbxassetid://" .. ICON_ADD,
	ScaleType = Enum.ScaleType.Fit,
	LayoutOrder = 3,
	Parent = ToastPill,
}, { Round() })

local toastToken = 0

local function HideToast()
	toastToken += 1
	local token = toastToken
	Tween(ToastFade, 0.3, {
		GroupTransparency = 1,
		Position = UDim2.new(1, 40, 1, -112),
	}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.delay(0.32, function()
		if token == toastToken then
			ToastFade.Visible = false
		end
	end)
end

local function ShowToast(uid, name, displayName)
	toastToken += 1
	local token = toastToken
	ClearGui(ToastAvatar)
	Avatar(ToastAvatar, uid, 32)
	ToastText.Text = (displayName or name) .. " хочет подружиться."
	ToastFade.Visible = true
	ToastFade.GroupTransparency = 1
	ToastFade.Position = UDim2.new(1, 60, 1, -112)
	Tween(ToastFade, 0.5, { GroupTransparency = 0, Position = UDim2.new(1, -14, 1, -112) }, Quint)
	task.delay(6, function()
		if token == toastToken then
			HideToast()
		end
	end)
end

Connect(ToastPill.MouseButton1Click, function()
	HideToast()
	D.OpenPage("AddFriend")
	task.delay(0.4, OpenRequests)
end)

----------------------------------------------------------------
-- Подписки на события движка
----------------------------------------------------------------
S.On("friends", function()
	RefreshFriends()
	UpdateBadge()
	if currentUid and not S.IsFriend(currentUid) then
		ResetChatView()
	end
	if resultsState.kind == "list" then
		RenderResults()
	end
end)

S.On("sent", function()
	if resultsState.kind == "list" then
		RenderResults()
	end
	if overlayOpen then
		RenderRequests()
	end
end)

S.On("online", function()
	RefreshFriends()
	UpdateHeadStatus()
end)

S.On("message", function(uid, m)
	if uid == currentUid then
		AddBubble(m)
		ScrollDown()
	end
	RefreshFriends()
	UpdateBadge()
end)

S.On("unread", function()
	RefreshFriends()
	UpdateBadge()
end)

S.On("requests", function()
	UpdateReqBadge()
	if overlayOpen then
		RenderRequests()
	end
end)

S.On("request_in", function(uid, name, displayName)
	ShowToast(uid, name, displayName)
	UpdateReqBadge()
end)

D.OnPage(function(name, old)
	if name == "Friends" then
		if S.FriendCount() == 0 then
			D.ShowError("404 Пользователей нету")
		elseif currentUid then
			S.MarkRead(currentUid)
		end
		RefreshFriends()
	end
	if old == "AddFriend" then
		CloseRequests(true)
	end
	UpdateBadge()
end)

task.spawn(function()
	while alive do
		if D.IsOpen and D.GetPage() == "Friends" and currentUid then
			S.MarkRead(currentUid)
		end
		if not D.IsOpen and overlayOpen then
			CloseRequests(true)
		end
		UpdateBadge()
		task.wait(1)
	end
end)

Paint(FriendsPage, function()
	RefreshFriends()
	RenderChat()
end, true)
Paint(AddHolder, function()
	RenderResults()
end, true)
Paint(Overlay, function()
	if overlayOpen then
		RenderRequests()
	end
end, true)

UpdateReqBadge()
UpdateBadge()

if D.Gui then
	D.Gui.Destroying:Connect(function()
		alive = false
		ToastGui:Destroy()
	end)
end

print("[Dar3x] friends UI loaded v1.1.0")
