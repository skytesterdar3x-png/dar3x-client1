-- Dar3x Client | part3_social.lua (v1.1.0)
--[[
	Движок друзей, заявок и личного чата (без интерфейса; UI в part4_friends_ui.lua).
	Работает между серверами и плейсами через общую серверную инфраструктуру (Firebase REST).
	Без фейковых аккаунтов, демо-профилей и игровых преимуществ.
]]

local D = _G.Dar3xClient
if not D or not D.Store or not D.Util or not D.AddPage then
	warn("[Dar3x] part3_social: требуется ядро part1_core.lua")
	return
end

if _G.Dar3xSocial and _G.Dar3xSocial.Stop then
	pcall(_G.Dar3xSocial.Stop)
end

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local LocalPlayer = Players.LocalPlayer

----------------------------------------------------------------
-- Настройки
----------------------------------------------------------------
local CONFIG = {
	DB_URL = "", -- Укажи URL базы, например: "https://your-project-default-rtdb.firebaseio.com"
	POLL_OPEN = 2.5,
	POLL_IDLE = 7,
	HEARTBEAT = 20,
	ONLINE_REFRESH = 10,
	ONLINE_WINDOW = 45,
	REQUEST_COOLDOWN = 15,
	MAX_CHAT = 250,
	MAX_TEXT = 500,
}

local function IsValidUid(uid)
	local s = tostring(uid or "")
	return s:match("^[1-9]%d*$") ~= nil
end

local ME = {
	uid = tostring(LocalPlayer.UserId),
	name = tostring(LocalPlayer.Name or ""),
	displayName = tostring(LocalPlayer.DisplayName or LocalPlayer.Name or ""),
}
local ME_KEY = ME.name:lower():gsub("[^%w_]", "")

----------------------------------------------------------------
-- Локальное хранилище (Dar3x/social.json)
----------------------------------------------------------------
local Data = D.Store.Read("social")
if type(Data) ~= "table" then
	Data = {}
end
for _, k in ipairs({ "friends", "requests", "chats", "unread", "seen", "sent" }) do
	if type(Data[k]) ~= "table" then
		Data[k] = {}
	end
end

-- Очистка некорректных записей при загрузке
for uid, f in pairs(Data.friends) do
	if not IsValidUid(uid) or uid == ME.uid or type(f) ~= "table" then
		Data.friends[uid] = nil
	end
end
for uid, r in pairs(Data.requests) do
	if not IsValidUid(uid) or uid == ME.uid or Data.friends[uid] or type(r) ~= "table" then
		Data.requests[uid] = nil
	end
end
for uid, s in pairs(Data.sent) do
	if not IsValidUid(uid) or uid == ME.uid or Data.friends[uid] then
		Data.sent[uid] = nil
	end
end

local seenSet = {}
for _, k in ipairs(Data.seen) do
	if type(k) == "string" and k ~= "" then
		seenSet[k] = true
	end
end

local function Save()
	D.Store.Write("social", Data)
end

local Social = {
	Me = ME,
	Config = CONFIG,
	ActiveChat = nil,
	Online = {},
}
_G.Dar3xSocial = Social

local alive = true
local listeners = {}
local cooldown = {}
local profileCache = {}

function Social.On(evt, fn)
	if type(evt) ~= "string" or type(fn) ~= "function" then
		return
	end
	listeners[evt] = listeners[evt] or {}
	table.insert(listeners[evt], fn)
end

local function Emit(evt, ...)
	for _, fn in ipairs(listeners[evt] or {}) do
		task.spawn(fn, ...)
	end
end

local function CleanText(text, maxLen)
	if type(text) ~= "string" then
		return ""
	end
	if #text > maxLen then
		text = text:sub(1, maxLen)
	end
	return text
end

----------------------------------------------------------------
-- Получение данных игроков Roblox (Players / UserId / Username)
----------------------------------------------------------------
function Social.GetRobloxProfile(uid)
	uid = tostring(uid or "")
	if not IsValidUid(uid) then
		return nil
	end
	if profileCache[uid] then
		return profileCache[uid]
	end

	local numId = tonumber(uid)
	local name, displayName = nil, nil

	-- 1. Проверяем активных игроков в текущей сессии Players
	local plr = Players:GetPlayerByUserId(numId)
	if plr then
		name = plr.Name
		displayName = plr.DisplayName
	end

	-- 2. При необходимости запрашиваем Username через стандартный API Players
	if not name then
		local ok, resolvedName = pcall(function()
			return Players:GetNameFromUserIdAsync(numId)
		end)
		if ok and type(resolvedName) == "string" and resolvedName ~= "" then
			name = resolvedName
		end
	end

	-- При необходимости получаем Humanoid только для проверки существования персонажа в мире
	if plr and plr.Character then
		local _hum = plr.Character:FindFirstChildOfClass("Humanoid")
	end

	if not name then
		return nil
	end

	local profile = {
		uid = uid,
		name = name,
		displayName = displayName or name,
	}
	profileCache[uid] = profile
	return profile
end

local function ResolveUserByQuery(rawQuery)
	local q = tostring(rawQuery or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if q == "" then
		return nil
	end

	-- Поиск по точному UserId
	if q:match("^%d+$") then
		if not IsValidUid(q) then
			return nil
		end
		return Social.GetRobloxProfile(q)
	end

	-- Поиск среди игроков в текущем сервере по Username или DisplayName
	local qLower = q:lower()
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Name:lower() == qLower or plr.DisplayName:lower() == qLower then
			local prof = {
				uid = tostring(plr.UserId),
				name = plr.Name,
				displayName = plr.DisplayName,
			}
			profileCache[prof.uid] = prof
			return prof
		end
	end

	-- Поиск по точному Username через Roblox API
	local ok, uidNum = pcall(function()
		return Players:GetUserIdFromNameAsync(q)
	end)
	if ok and uidNum and IsValidUid(uidNum) then
		return Social.GetRobloxProfile(tostring(uidNum))
	end

	return nil
end

----------------------------------------------------------------
-- Сетевой транспорт: Firebase Realtime Database REST
----------------------------------------------------------------
local requestFn = (syn and syn.request) or http_request or request

local function HasServer()
	return type(CONFIG.DB_URL) == "string" and CONFIG.DB_URL:match("^https?://.+") ~= nil and type(requestFn) == "function"
end

local function Http(method, path, body, query)
	if not HasServer() then
		return false, "сервер не настроен"
	end
	local baseUrl = CONFIG.DB_URL:gsub("/+$", "")
	local cleanPath = path:gsub("^/+", "")
	local url = baseUrl .. "/" .. cleanPath .. ".json" .. (query or "")

	local ok, res = pcall(requestFn, {
		Url = url,
		Method = method,
		Headers = { ["Content-Type"] = "application/json" },
		Body = (body ~= nil) and HttpService:JSONEncode(body) or nil,
	})
	if not ok or type(res) ~= "table" then
		return false, "ошибка сетевого запроса"
	end
	local code = tonumber(res.StatusCode) or 0
	if code < 200 or code >= 300 then
		return false, "HTTP " .. tostring(code)
	end
	local text = res.Body
	if type(text) ~= "string" or text == "" or text == "null" then
		return true, nil
	end
	local okj, decoded = pcall(function()
		return HttpService:JSONDecode(text)
	end)
	if not okj then
		return false, "ошибка формата ответа"
	end
	return true, decoded
end

local function Q(key, jsonValue)
	return key .. "=" .. HttpService:UrlEncode(jsonValue)
end

local Firebase = {}

function Firebase.Register()
	if ME_KEY ~= "" then
		Http("PUT", "names/" .. ME_KEY, {
			uid = ME.uid,
			name = ME.name,
			displayName = ME.displayName,
		})
	end
	Http("PUT", "users/" .. ME.uid .. "/profile", {
		uid = ME.uid,
		name = ME.name,
		displayName = ME.displayName,
		updatedAt = os.time(),
	})
end

function Firebase.Heartbeat()
	Http("PUT", "users/" .. ME.uid .. "/presence", {
		name = ME.name,
		displayName = ME.displayName,
		lastSeen = os.time(),
	})
end

function Firebase.SearchRegistered(rawQuery)
	local q = tostring(rawQuery or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if q == "" then
		return {}
	end

	local results = {}
	local seenUids = {}

	local function PushEntry(uid, name, displayName)
		uid = tostring(uid or "")
		if not IsValidUid(uid) or uid == ME.uid or seenUids[uid] then
			return
		end
		seenUids[uid] = true
		local cleanName = CleanText(name, 30)
		local cleanDisp = CleanText(displayName, 30)
		if cleanName == "" then
			local prof = Social.GetRobloxProfile(uid)
			if prof then
				cleanName = prof.name
				cleanDisp = prof.displayName
			end
		end
		if cleanName ~= "" then
			table.insert(results, {
				uid = uid,
				name = cleanName,
				displayName = (cleanDisp ~= "" and cleanDisp) or cleanName,
			})
		end
	end

	-- 1. Прямой поиск по UserId в users/<uid>
	if q:match("^%d+$") then
		if IsValidUid(q) then
			local okU, uData = Http("GET", "users/" .. q)
			if okU and type(uData) == "table" then
				local p = type(uData.profile) == "table" and uData.profile or uData
				PushEntry(q, p.name, p.displayName)
			end
			if not seenUids[q] then
				local prof = Social.GetRobloxProfile(q)
				if prof then
					PushEntry(prof.uid, prof.name, prof.displayName)
				end
			end
		end
		return results
	end

	-- 2. Поиск по префиксу Username в names/
	local prefix = q:lower():gsub("[^%w_]", "")
	if prefix ~= "" then
		local query = "?" .. Q("orderBy", '"$key"')
			.. "&" .. Q("startAt", '"' .. prefix .. '"')
			.. "&" .. Q("endAt", '"' .. prefix .. "\u{f8ff}" .. '"')
			.. "&limitToFirst=20"
		local ok, data = Http("GET", "names", nil, query)
		if not ok then
			return nil, "сервер недоступен"
		end
		if type(data) == "table" then
			for _, v in pairs(data) do
				if type(v) == "table" and IsValidUid(v.uid) then
					PushEntry(v.uid, v.name, v.displayName)
				end
			end
		end
	end

	-- 3. Если по префиксу не найдено, проверяем точное совпадение Username / DisplayName через Roblox API
	if #results == 0 then
		local exact = ResolveUserByQuery(q)
		if exact then
			PushEntry(exact.uid, exact.name, exact.displayName)
		end
	end

	table.sort(results, function(a, b)
		return a.name:lower() < b.name:lower()
	end)
	return results
end

function Firebase.Send(toUid, payload)
	if not IsValidUid(toUid) or tostring(toUid) == ME.uid then
		return false, "некорректный получатель"
	end
	local packet = {
		type = tostring(payload.type or ""),
		from = ME.uid,
		name = ME.name,
		displayName = ME.displayName,
		text = payload.text,
		t = os.time(),
	}
	return Http("POST", "inbox/" .. tostring(toUid), packet)
end

function Firebase.Poll()
	local ok, data = Http("GET", "inbox/" .. ME.uid)
	if not ok then
		return nil
	end
	local list = {}
	if type(data) == "table" then
		for key, ev in pairs(data) do
			if type(ev) == "table" then
				ev.key = tostring(key)
				table.insert(list, ev)
			end
		end
	end
	table.sort(list, function(a, b)
		return a.key < b.key
	end)
	return list
end

function Firebase.Ack(key)
	if type(key) == "string" and key ~= "" then
		Http("DELETE", "inbox/" .. ME.uid .. "/" .. key)
	end
end

function Firebase.OnlineSet()
	local since = os.time() - CONFIG.ONLINE_WINDOW
	local ok, data = Http("GET", "users", nil, "?" .. Q("orderBy", '"presence/lastSeen"') .. "&startAt=" .. since)
	if not ok then
		ok, data = Http("GET", "users")
	end
	if not ok then
		return nil
	end
	local set = {}
	if type(data) == "table" then
		for uid, u in pairs(data) do
			if IsValidUid(uid) and type(u) == "table" then
				local pres = type(u.presence) == "table" and u.presence or u
				if type(pres.lastSeen) == "number" and pres.lastSeen >= since then
					set[tostring(uid)] = true
				end
			end
		end
	end
	return set
end

----------------------------------------------------------------
-- Обработка ошибок связи
----------------------------------------------------------------
local failCount, lastErrorAt = 0, -100
local function Fail()
	failCount += 1
	if failCount >= 3 and os.clock() - lastErrorAt > 60 then
		lastErrorAt = os.clock()
		D.ShowError("404 Нет связи с сервером")
	end
end

----------------------------------------------------------------
-- Обработка входящих событий и защита от подделки
----------------------------------------------------------------
local function ChatVisible(uid)
	return D.IsOpen and D.GetPage() == "Friends" and Social.ActiveChat == uid
end

local function AppendMessage(uid, mine, text, t)
	local chat = Data.chats[uid]
	if type(chat) ~= "table" then
		chat = {}
		Data.chats[uid] = chat
	end
	local m = {
		o = mine and "me" or "them",
		x = text,
		t = (type(t) == "number" and t > 0) and t or os.time(),
	}
	table.insert(chat, m)
	while #chat > CONFIG.MAX_CHAT do
		table.remove(chat, 1)
	end
	return m
end

local function ProcessEvent(ev)
	if type(ev) ~= "table" then
		return
	end

	local key = tostring(ev.key or "")
	if key ~= "" then
		if seenSet[key] then
			return
		end
		seenSet[key] = true
		table.insert(Data.seen, key)
		while #Data.seen > 400 do
			local oldKey = table.remove(Data.seen, 1)
			seenSet[oldKey] = nil
		end
	end

	local from = tostring(ev.from or "")
	if not IsValidUid(from) or from == ME.uid then
		return
	end

	local evType = tostring(ev.type or "")
	local prof = Social.GetRobloxProfile(from)
	local name = CleanText(ev.name, 30)
	local displayName = CleanText(ev.displayName, 30)
	if prof then
		name = prof.name
		displayName = prof.displayName
	elseif name == "" then
		name = "User_" .. from
	end
	if displayName == "" then
		displayName = name
	end

	if evType == "req" then
		if Data.friends[from] then
			return
		end
		Data.requests[from] = {
			name = name,
			displayName = displayName,
			t = tonumber(ev.t) or os.time(),
		}
		Save()
		Emit("requests")
		Emit("request_in", from, name, displayName)

	elseif evType == "acc" then
		if not Data.sent[from] then
			return -- Принимаем подтверждение только если отправляли заявку этому UserId
		end
		Data.sent[from] = nil
		Data.requests[from] = nil
		Data.friends[from] = {
			name = name,
			displayName = displayName,
		}
		Save()
		Emit("friends")
		Emit("sent")
		Emit("requests")

	elseif evType == "cancel" then
		if Data.requests[from] then
			Data.requests[from] = nil
			Save()
			Emit("requests")
		end

	elseif evType == "unfriend" then
		if Data.friends[from] then
			Data.friends[from] = nil
			Data.unread[from] = nil
			if Social.ActiveChat == from then
				Social.ActiveChat = nil
			end
			Save()
			Emit("friends")
			Emit("unread")
		end

	elseif evType == "msg" then
		-- Доступ к приватному чату только для подтверждённых друзей
		if not Data.friends[from] then
			return
		end
		local text = CleanText(ev.text, CONFIG.MAX_TEXT)
		if text:gsub("^%s+", ""):gsub("%s+$", "") == "" then
			return
		end
		local m = AppendMessage(from, false, text, tonumber(ev.t))
		if not ChatVisible(from) then
			Data.unread[from] = (tonumber(Data.unread[from]) or 0) + 1
		end
		Save()
		Emit("message", from, m)
		Emit("unread")
	end
end

local function PollInbox()
	if not HasServer() then
		return
	end
	local list = Firebase.Poll()
	if list == nil then
		Fail()
		return
	end
	failCount = 0
	for _, ev in ipairs(list) do
		local ok = pcall(ProcessEvent, ev)
		if ok then
			pcall(Firebase.Ack, ev.key)
		end
	end
end

local function RefreshOnline()
	if not HasServer() then
		return
	end
	local set = Firebase.OnlineSet()
	if set == nil then
		return
	end
	Social.Online = set
	Emit("online")
end

----------------------------------------------------------------
-- Публичный API для интерфейса (part4_friends_ui.lua)
----------------------------------------------------------------
function Social.HasServer()
	return HasServer()
end

function Social.Friends()
	local list = {}
	for uid, f in pairs(Data.friends) do
		local name = (type(f) == "table" and f.name) or ("User_" .. uid)
		local displayName = (type(f) == "table" and f.displayName) or name
		table.insert(list, {
			uid = uid,
			name = name,
			displayName = displayName,
			online = Social.Online[uid] == true,
			unread = tonumber(Data.unread[uid]) or 0,
		})
	end
	table.sort(list, function(a, b)
		if a.online ~= b.online then
			return a.online
		end
		return a.displayName:lower() < b.displayName:lower()
	end)
	return list
end

function Social.FriendCount()
	local n = 0
	for _ in pairs(Data.friends) do
		n += 1
	end
	return n
end

function Social.IsFriend(uid)
	return Data.friends[tostring(uid or "")] ~= nil
end

function Social.IsSent(uid)
	return Data.sent[tostring(uid or "")] ~= nil
end

function Social.SentRequests()
	local list = {}
	for uid, info in pairs(Data.sent) do
		local name = (type(info) == "table" and info.name) or ("User_" .. uid)
		local displayName = (type(info) == "table" and info.displayName) or name
		table.insert(list, {
			uid = uid,
			name = name,
			displayName = displayName,
			t = (type(info) == "table" and tonumber(info.t)) or 0,
		})
	end
	table.sort(list, function(a, b)
		return a.t > b.t
	end)
	return list
end

function Social.IsOnline(uid)
	return Social.Online[tostring(uid or "")] == true
end

function Social.OnlineCount()
	local n = 0
	for uid in pairs(Data.friends) do
		if Social.Online[uid] then
			n += 1
		end
	end
	return n
end

function Social.Requests()
	local list = {}
	for uid, r in pairs(Data.requests) do
		local name = (type(r) == "table" and r.name) or ("User_" .. uid)
		local displayName = (type(r) == "table" and r.displayName) or name
		table.insert(list, {
			uid = uid,
			name = name,
			displayName = displayName,
			t = (type(r) == "table" and tonumber(r.t)) or 0,
		})
	end
	table.sort(list, function(a, b)
		return a.t > b.t
	end)
	return list
end

function Social.RequestCount()
	local n = 0
	for _ in pairs(Data.requests) do
		n += 1
	end
	return n
end

function Social.GetChat(uid)
	uid = tostring(uid or "")
	if not Data.friends[uid] then
		return {}
	end
	return Data.chats[uid] or {}
end

function Social.TotalUnread()
	local n = 0
	for uid, c in pairs(Data.unread) do
		if Data.friends[uid] then
			n += tonumber(c) or 0
		end
	end
	return n
end

function Social.MarkRead(uid)
	uid = tostring(uid or "")
	if uid ~= "" and (tonumber(Data.unread[uid]) or 0) > 0 then
		Data.unread[uid] = nil
		Save()
		Emit("unread")
	end
end

function Social.Search(query, cb)
	local q = tostring(query or ""):gsub("^%s+", ""):gsub("%s+$", "")
	if q == "" then
		cb({})
		return
	end
	if not HasServer() then
		cb(nil, "сервер не настроен")
		return
	end

	task.spawn(function()
		local list, err = Firebase.SearchRegistered(q)
		if not list then
			Fail()
			cb(nil, err)
			return
		end
		failCount = 0
		for _, u in ipairs(list) do
			u.friend = Data.friends[u.uid] ~= nil
			u.sent = Data.sent[u.uid] ~= nil
		end
		cb(list)
	end)
end

function Social.CooldownLeft(uid)
	local t = cooldown[tostring(uid or "")]
	if not t then
		return 0
	end
	return math.max(0, t - os.clock())
end

function Social.SendRequest(uid, knownName, knownDisplayName)
	uid = tostring(uid or "")
	if not IsValidUid(uid) or uid == ME.uid then
		return false, "invalid"
	end
	if Data.friends[uid] then
		return false, "friend"
	end
	if Data.requests[uid] then
		Social.Accept(uid)
		return true, "accepted"
	end
	if Data.sent[uid] then
		return false, "already_sent"
	end
	if Social.CooldownLeft(uid) > 0 then
		return false, "cooldown"
	end
	if not HasServer() then
		D.ShowError("404 Укажите DB_URL в part3_social.lua")
		return false, "no_server"
	end

	local prof = Social.GetRobloxProfile(uid)
	local targetName = (prof and prof.name) or CleanText(knownName, 30)
	local targetDisp = (prof and prof.displayName) or CleanText(knownDisplayName, 30)
	if targetName == "" then
		targetName = "User_" .. uid
	end
	if targetDisp == "" then
		targetDisp = targetName
	end

	cooldown[uid] = os.clock() + CONFIG.REQUEST_COOLDOWN
	Data.sent[uid] = {
		name = targetName,
		displayName = targetDisp,
		t = os.time(),
	}
	Save()
	Emit("sent")

	task.spawn(function()
		local ok = Firebase.Send(uid, { type = "req" })
		if not ok then
			Fail()
		end
	end)
	return true, "sent"
end

function Social.CancelRequest(uid)
	uid = tostring(uid or "")
	if not IsValidUid(uid) or not Data.sent[uid] then
		return false
	end
	Data.sent[uid] = nil
	Save()
	Emit("sent")
	if HasServer() then
		task.spawn(function()
			pcall(Firebase.Send, uid, { type = "cancel" })
		end)
	end
	return true
end

function Social.Accept(uid)
	uid = tostring(uid or "")
	local r = Data.requests[uid]
	if not IsValidUid(uid) or not r then
		return false
	end
	local prof = Social.GetRobloxProfile(uid)
	local name = (prof and prof.name) or r.name or ("User_" .. uid)
	local displayName = (prof and prof.displayName) or r.displayName or name

	Data.requests[uid] = nil
	Data.sent[uid] = nil
	Data.friends[uid] = {
		name = name,
		displayName = displayName,
	}
	Save()

	if HasServer() then
		task.spawn(function()
			pcall(Firebase.Send, uid, { type = "acc" })
		end)
	end

	Emit("friends")
	Emit("sent")
	Emit("requests")
	return true
end

function Social.Decline(uid)
	uid = tostring(uid or "")
	if Data.requests[uid] then
		Data.requests[uid] = nil
		Save()
		Emit("requests")
		return true
	end
	return false
end

function Social.ClearRequests()
	Data.requests = {}
	Save()
	Emit("requests")
end

function Social.RemoveFriend(uid)
	uid = tostring(uid or "")
	if not Data.friends[uid] then
		return false
	end
	Data.friends[uid] = nil
	Data.unread[uid] = nil
	if Social.ActiveChat == uid then
		Social.ActiveChat = nil
	end
	Save()

	if HasServer() then
		task.spawn(function()
			pcall(Firebase.Send, uid, { type = "unfriend" })
		end)
	end

	Emit("friends")
	Emit("unread")
	return true
end

function Social.SendMessage(uid, text)
	uid = tostring(uid or "")
	if not IsValidUid(uid) or not Data.friends[uid] then
		return false
	end
	if not HasServer() then
		D.ShowError("404 Укажите DB_URL в part3_social.lua")
		return false
	end

	local cleaned = CleanText(text, CONFIG.MAX_TEXT):gsub("^%s+", ""):gsub("%s+$", "")
	if cleaned == "" then
		return false
	end

	local m = AppendMessage(uid, true, cleaned, os.time())
	Save()
	Emit("message", uid, m)

	task.spawn(function()
		local ok = Firebase.Send(uid, { type = "msg", text = cleaned })
		if not ok then
			Fail()
		end
	end)
	return true
end

function Social.Stop()
	alive = false
end

----------------------------------------------------------------
-- Фоновый цикл: регистрация, онлайн-статус и входящие события
----------------------------------------------------------------
task.spawn(function()
	pcall(Firebase.Register)
	local lastBeat, lastPoll, lastOnline = -100, -100, -100
	while alive do
		local now = os.clock()
		if now - lastBeat >= CONFIG.HEARTBEAT then
			lastBeat = now
			pcall(Firebase.Heartbeat)
		end
		local interval = (D.IsOpen or Social.ActiveChat) and CONFIG.POLL_OPEN or CONFIG.POLL_IDLE
		if now - lastPoll >= interval then
			lastPoll = now
			pcall(PollInbox)
		end
		if now - lastOnline >= CONFIG.ONLINE_REFRESH then
			lastOnline = now
			pcall(RefreshOnline)
		end
		task.wait(0.5)
	end
end)

if D.Gui then
	D.Gui.Destroying:Connect(function()
		alive = false
		D.Store.Flush()
	end)
end

print("[Dar3x] social engine loaded v1.1.0")
