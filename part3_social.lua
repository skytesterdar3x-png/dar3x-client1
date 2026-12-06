-- Dar3x Client | part3_social.lua (v1.0.0)
--[[
	Движок друзей и чата, без интерфейса (интерфейс в part4_friends_ui.lua).

	Как это работает
	  * У каждого игрока Dar3x client на сервере есть "почтовый ящик" inbox/<uid>.
	    Заявки в друзья, принятие дружбы и сообщения отправляются туда событиями,
	    получатель забирает их и сразу удаляет с сервера.
	  * Список друзей, заявки и история чатов хранятся только на устройстве
	    (файл Dar3x/social.json) и не пропадают при перезапуске скрипта.
	  * Кто сейчас онлайн: каждый клиент раз в 20 секунд отмечается на сервере.
	  * Писать можно только друзьям, фильтра слов нет.

	Сервер: бесплатная Firebase Realtime Database (REST). Впиши её адрес в DB_URL ниже.
	Пока DB_URL пустой, работает ДЕМО-РЕЖИМ без сервера, чтобы проверить интерфейс.

	Правила базы (Firebase -> Realtime Database -> Rules):
		{
		  "rules": {
		    ".read": true,
		    ".write": true,
		    "users": { ".indexOn": ["lastSeen"] }
		  }
		}
	Важно: с такими правилами любой, кто знает адрес базы, может читать и писать в неё.
	Для закрытого круга друзей это приемлемо, для публичного релиза нужен сервер с авторизацией.
]]

local D = _G.Dar3xClient
if not D or not D.Store or not D.Util or not D.AddPage then
	warn("[Dar3x] part3_social: нужно ядро part1_core.lua v1.1.0 или новее")
	return
end

-- перезапуск: останавливаем старый движок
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
	DB_URL = "",          -- например "https://dar3x-default-rtdb.firebaseio.com" (пусто = демо-режим)
	POLL_OPEN = 3,        -- как часто проверять входящие, пока меню открыто (сек)
	POLL_IDLE = 8,        -- и пока закрыто
	HEARTBEAT = 20,       -- как часто отмечаться онлайн
	ONLINE_REFRESH = 12,  -- как часто обновлять, кто из друзей онлайн
	ONLINE_WINDOW = 45,   -- считаем онлайн, если отмечался не позже чем N секунд назад
	REQUEST_COOLDOWN = 15, -- пауза между заявками одному игроку (сек)
	MAX_CHAT = 200,       -- сколько последних сообщений хранить в каждом чате
	MAX_TEXT = 500,       -- максимальная длина сообщения
}

local DEMO = CONFIG.DB_URL == ""

local ME = {
	uid = tostring(LocalPlayer.UserId),
	name = LocalPlayer.Name,
}
local ME_KEY = (ME.name:lower():gsub("[^%w_]", ""))

----------------------------------------------------------------
-- Данные (сохраняются в Dar3x/social.json)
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

local seenSet = {}
for _, k in ipairs(Data.seen) do
	seenSet[k] = true
end

local function Save()
	D.Store.Write("social", Data)
end

local Social = {
	Me = ME,
	Demo = DEMO,
	Config = CONFIG,
	ActiveChat = nil, -- uid открытого чата (ставит интерфейс)
	Online = {},      -- uid -> true
}
_G.Dar3xSocial = Social

local alive = true
local listeners = {}
local cooldown = {} -- uid -> время, когда можно снова отправить заявку

function Social.On(evt, fn)
	listeners[evt] = listeners[evt] or {}
	table.insert(listeners[evt], fn)
end

local function Emit(evt, ...)
	for _, fn in ipairs(listeners[evt] or {}) do
		task.spawn(fn, ...)
	end
end

----------------------------------------------------------------
-- Транспорт: Firebase REST
----------------------------------------------------------------
local requestFn = (syn and syn.request) or http_request or request

local function Http(method, path, body, query)
	if not requestFn then
		return false, "нет функции request"
	end
	local url = (CONFIG.DB_URL:gsub("/+$", "")) .. "/" .. path .. ".json" .. (query or "")
	local ok, res = pcall(requestFn, {
		Url = url,
		Method = method,
		Headers = { ["Content-Type"] = "application/json" },
		Body = (body ~= nil) and HttpService:JSONEncode(body) or nil,
	})
	if not ok or type(res) ~= "table" then
		return false, "запрос не выполнен"
	end
	local code = res.StatusCode or 0
	if code < 200 or code >= 300 then
		return false, "http " .. tostring(code)
	end
	local text = res.Body
	if type(text) ~= "string" or text == "" or text == "null" then
		return true, nil
	end
	local okj, data = pcall(function()
		return HttpService:JSONDecode(text)
	end)
	if not okj then
		return true, nil
	end
	return true, data
end

local function Q(key, jsonValue)
	return key .. "=" .. HttpService:UrlEncode(jsonValue)
end

local Firebase = {}

function Firebase.Register()
	return (Http("PUT", "names/" .. ME_KEY, { uid = ME.uid, name = ME.name }))
end

function Firebase.Heartbeat()
	return (Http("PUT", "users/" .. ME.uid, { name = ME.name, lastSeen = os.time() }))
end

-- поиск игроков Dar3x по началу ника
function Firebase.Search(prefix)
	local query = "?" .. Q("orderBy", '"$key"')
		.. "&" .. Q("startAt", '"' .. prefix .. '"')
		.. "&" .. Q("endAt", '"' .. prefix .. "\u{f8ff}" .. '"')
		.. "&limitToFirst=15"
	local ok, data = Http("GET", "names", nil, query)
	if not ok then
		return nil, "сервер недоступен"
	end
	local list = {}
	for _, v in pairs(data or {}) do
		if type(v) == "table" and v.uid and tostring(v.uid) ~= ME.uid then
			table.insert(list, { uid = tostring(v.uid), name = tostring(v.name) })
		end
	end
	table.sort(list, function(a, b)
		return a.name:lower() < b.name:lower()
	end)
	return list
end

-- отправить событие в ящик другого игрока
function Firebase.Send(toUid, event)
	event.from, event.name, event.t = ME.uid, ME.name, os.time()
	return (Http("POST", "inbox/" .. toUid, event))
end

-- забрать свои события (nil = ошибка связи)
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
	Http("DELETE", "inbox/" .. ME.uid .. "/" .. key)
end

-- кто сейчас онлайн (nil = ошибка связи)
function Firebase.OnlineSet()
	local since = os.time() - CONFIG.ONLINE_WINDOW
	local ok, data = Http("GET", "users", nil, "?" .. Q("orderBy", '"lastSeen"') .. "&startAt=" .. since)
	if not ok then
		ok, data = Http("GET", "users") -- запасной вариант, если в правилах нет индекса
	end
	if not ok then
		return nil
	end
	local set = {}
	for uid, u in pairs(data or {}) do
		if type(u) == "table" and type(u.lastSeen) == "number" and u.lastSeen >= since then
			set[tostring(uid)] = true
		end
	end
	return set
end

----------------------------------------------------------------
-- Транспорт: демо-режим (без сервера, для проверки интерфейса)
----------------------------------------------------------------
local Demo = { queue = {}, n = 0 }
local DEMO_USERS = {
	{ uid = "1001", name = "KotakBoss" },
	{ uid = "1002", name = "RobloxUser" },
	{ uid = "1003", name = "ShadowX" },
	{ uid = "1004", name = "ItazParadoxDar4k" },
}

local function DemoName(uid)
	for _, u in ipairs(DEMO_USERS) do
		if u.uid == uid then
			return u.name
		end
	end
	return "Игрок"
end

local function DemoPush(ev)
	Demo.n += 1
	ev.key = string.format("demo%05d", Demo.n)
	ev.t = os.time()
	table.insert(Demo.queue, ev)
end

function Demo.Register() end
function Demo.Heartbeat() end

function Demo.Search(prefix)
	local list = {}
	for _, u in ipairs(DEMO_USERS) do
		if u.name:lower():sub(1, #prefix) == prefix then
			table.insert(list, { uid = u.uid, name = u.name })
		end
	end
	return list
end

function Demo.Send(toUid, event)
	if event.type == "req" then
		-- демо-друг принимает заявку через 3 секунды
		task.delay(3, function()
			DemoPush({ type = "acc", from = toUid, name = DemoName(toUid) })
		end)
	elseif event.type == "msg" then
		task.delay(1.6, function()
			DemoPush({ type = "msg", from = toUid, name = DemoName(toUid), text = "Отлично! 😊" })
		end)
	end
	return true
end

function Demo.Poll()
	local list = Demo.queue
	Demo.queue = {}
	return list
end

function Demo.Ack() end

function Demo.OnlineSet()
	return { ["1001"] = true }
end

-- через 8 секунд приходит демо-заявка, чтобы увидеть уведомление
task.delay(8, function()
	if alive and Social.Demo then
		DemoPush({ type = "req", from = "1005", name = "Roblox123" })
	end
end)

local T = DEMO and Demo or Firebase

if DEMO then
	print("[Dar3x] друзья: ДЕМО-режим (впиши DB_URL в part3_social.lua, чтобы общаться по-настоящему)")
end

----------------------------------------------------------------
-- Ошибки связи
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
-- Обработка входящих событий
----------------------------------------------------------------
local function Clean(text, maxLen)
	text = tostring(text or "")
	if #text > maxLen then
		text = text:sub(1, maxLen)
	end
	return text
end

local function ChatVisible(uid)
	return D.IsOpen and D.GetPage() == "Friends" and Social.ActiveChat == uid
end

local function Append(uid, mine, text, t)
	local chat = Data.chats[uid]
	if type(chat) ~= "table" then
		chat = {}
		Data.chats[uid] = chat
	end
	local m = { o = mine and "me" or "them", x = text, t = t or os.time() }
	table.insert(chat, m)
	while #chat > CONFIG.MAX_CHAT do
		table.remove(chat, 1)
	end
	return m
end

local function Process(ev)
	local key = tostring(ev.key or "")
	if key ~= "" then
		if seenSet[key] then
			return
		end
		seenSet[key] = true
		table.insert(Data.seen, key)
		while #Data.seen > 300 do
			seenSet[table.remove(Data.seen, 1)] = nil
		end
	end

	local from = tostring(ev.from or "")
	if from == "" or from == ME.uid then
		return
	end
	local name = Clean(ev.name, 30)
	if name == "" then
		name = "Игрок"
	end

	if ev.type == "req" then
		if Data.friends[from] then
			return
		end
		Data.requests[from] = { name = name, t = tonumber(ev.t) or os.time() }
		Save()
		Emit("requests")
		Emit("request_in", from, name)
	elseif ev.type == "acc" then
		if not Data.sent[from] then
			return -- мы не отправляли ему заявку
		end
		Data.sent[from] = nil
		Data.friends[from] = { name = name }
		Data.requests[from] = nil
		Save()
		Emit("friends")
		Emit("requests")
	elseif ev.type == "msg" then
		if not Data.friends[from] then
			return -- сообщения принимаем только от друзей
		end
		local text = Clean(ev.text, CONFIG.MAX_TEXT)
		if text == "" then
			return
		end
		local m = Append(from, false, text, tonumber(ev.t))
		if not ChatVisible(from) then
			Data.unread[from] = (tonumber(Data.unread[from]) or 0) + 1
		end
		Save()
		Emit("message", from, m)
		Emit("unread")
	end
end

local function PollInbox()
	local list = T.Poll()
	if list == nil then
		Fail()
		return
	end
	failCount = 0
	for _, ev in ipairs(list) do
		pcall(Process, ev)
		T.Ack(ev.key)
	end
end

local function RefreshOnline()
	local set = T.OnlineSet()
	if set == nil then
		return
	end
	Social.Online = set
	Emit("online")
end

----------------------------------------------------------------
-- Публичный интерфейс для интерфейса part4
----------------------------------------------------------------
function Social.Friends()
	local list = {}
	for uid, f in pairs(Data.friends) do
		table.insert(list, {
			uid = uid,
			name = f.name or "Игрок",
			online = Social.Online[uid] == true,
			unread = tonumber(Data.unread[uid]) or 0,
		})
	end
	table.sort(list, function(a, b)
		if a.online ~= b.online then
			return a.online
		end
		return a.name:lower() < b.name:lower()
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
	return Data.friends[tostring(uid)] ~= nil
end

function Social.IsOnline(uid)
	return Social.Online[tostring(uid)] == true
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
		table.insert(list, { uid = uid, name = r.name or "Игрок", t = r.t or 0 })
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
	return Data.chats[tostring(uid)] or {}
end

function Social.TotalUnread()
	local n = 0
	for _, c in pairs(Data.unread) do
		n += tonumber(c) or 0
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

-- поиск игроков, которые пользуются Dar3x client
function Social.Search(query, cb)
	local prefix = (tostring(query or ""):lower():gsub("[^%w_]", ""))
	if #prefix < 1 then
		cb({})
		return
	end
	task.spawn(function()
		local list, err = T.Search(prefix)
		if not list then
			Fail()
			cb(nil, err)
			return
		end
		failCount = 0
		for _, u in ipairs(list) do
			u.friend = Data.friends[u.uid] ~= nil
		end
		cb(list)
	end)
end

-- сколько секунд ещё нельзя слать заявку этому игроку
function Social.CooldownLeft(uid)
	local t = cooldown[tostring(uid)]
	if not t then
		return 0
	end
	return math.max(0, t - os.clock())
end

function Social.SendRequest(uid)
	uid = tostring(uid)
	if Data.friends[uid] then
		return false, "friend"
	end
	if Data.requests[uid] then
		Social.Accept(uid) -- он уже писал нам, значит просто принимаем
		return true
	end
	if Social.CooldownLeft(uid) > 0 then
		return false, "cooldown"
	end
	cooldown[uid] = os.clock() + CONFIG.REQUEST_COOLDOWN
	Data.sent[uid] = os.time()
	Save()
	task.spawn(function()
		if not T.Send(uid, { type = "req" }) then
			Fail()
		end
	end)
	return true
end

function Social.Accept(uid)
	uid = tostring(uid)
	local r = Data.requests[uid]
	if not r then
		return
	end
	Data.requests[uid] = nil
	Data.friends[uid] = { name = r.name }
	Save()
	task.spawn(function()
		T.Send(uid, { type = "acc" })
	end)
	Emit("friends")
	Emit("requests")
end

function Social.Decline(uid)
	uid = tostring(uid)
	if Data.requests[uid] then
		Data.requests[uid] = nil
		Save()
		Emit("requests")
	end
end

function Social.ClearRequests()
	Data.requests = {}
	Save()
	Emit("requests")
end

function Social.SendMessage(uid, text)
	uid = tostring(uid)
	if not Data.friends[uid] then
		return false
	end
	text = Clean(text, CONFIG.MAX_TEXT):gsub("^%s+", ""):gsub("%s+$", "")
	if text == "" then
		return false
	end
	local m = Append(uid, true, text)
	Save()
	Emit("message", uid, m)
	task.spawn(function()
		if not T.Send(uid, { type = "msg", text = text }) then
			Fail()
		end
	end)
	return true
end

function Social.Stop()
	alive = false
end

----------------------------------------------------------------
-- Фоновый цикл: отметка онлайн, входящие, кто в сети
----------------------------------------------------------------
task.spawn(function()
	pcall(T.Register)
	local lastBeat, lastPoll, lastOnline = -100, -100, -100
	while alive do
		local now = os.clock()
		if now - lastBeat >= CONFIG.HEARTBEAT then
			lastBeat = now
			pcall(T.Heartbeat)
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

-- выгрузка вместе с клиентом
if D.Gui then
	D.Gui.Destroying:Connect(function()
		alive = false
		D.Store.Flush()
	end)
end

print("[Dar3x] social engine loaded")
