-- Dar3x Client | part3_social.lua
-- Социальный движок для part4_friends_ui.lua (Firebase RTDB + typing + очистка чата)

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer

local S = {}
_G.Dar3xSocial = S

S.Config = {
	DB_URL = "https://dar3x-social-default-rtdb.europe-west1.firebasedatabase.app",
	SAVE_DIR = "Dar3x",
	SAVE_FILE = "Dar3x/social.json",
	REQUEST_COOLDOWN = 15,
	MESSAGE_COOLDOWN = 1.2,
	HEARTBEAT_INTERVAL = 20,
	POLL_INTERVAL = 2.5,
	ONLINE_TIMEOUT = 75,
	TYPING_TIMEOUT = 4,
	MAX_MESSAGES = 120,
}

S.ActiveChat = nil

local MY_UID = tostring(LocalPlayer.UserId)
local MY_NAME = LocalPlayer.Name

local state = {
	friends = {},     -- [uid] = { uid = "123", name = "Player", addedAt = 0 }
	incoming = {},    -- [uid] = { uid = "123", name = "Player", sentAt = 0 }
	chats = {},       -- [uid] = { { id, o = "me"|"them", x = "text", t = unix } }
	unread = {},      -- [uid] = count
	dar3xUsers = {},  -- [uid] = { uid, name, lastSeen }
	typing = {},      -- [uid] = expiresAtUnix
}

local cooldowns = {} -- [uid] = expiresAtUnix
local lastMsgAt = 0
local lastTypingSentAt = 0
local lastTypingState = false
local listeners = {}
local seenMsgIds = {}

----------------------------------------------------------------
-- Утилиты
----------------------------------------------------------------
local function trimUrl(u)
	if type(u) ~= "string" then return "" end
	return (u:match("^%s*(.-)%s*$") or ""):gsub("/+$", "")
end

local function validUid(uid)
	local n = tonumber(uid)
	return n ~= nil and n > 0 and math.floor(n) == n
end

local function cleanStr(v, maxLen)
	if type(v) ~= "string" then return "" end
	v = v:gsub("[%z\1-\8\11-\12\14-\31\127]", "")
	v = v:match("^%s*(.-)%s*$") or ""
	if maxLen and #v > maxLen then
		v = v:sub(1, maxLen)
	end
	return v
end

local function chatKey(a, b)
	local na, nb = tonumber(a), tonumber(b)
	if na > nb then na, nb = nb, na end
	return tostring(na) .. "_" .. tostring(nb)
end

local function jsonEncode(tbl)
	local ok, res = pcall(function()
		return HttpService:JSONEncode(tbl)
	end)
	return ok and res or nil
end

local function jsonDecode(raw)
	if type(raw) ~= "string" or raw == "" or raw == "null" then
		return nil
	end
	local ok, res = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	return ok and res or nil
end

local function httpReq(opts)
	local reqFn = (syn and syn.request)
		or (http and http.request)
		or http_request
		or (fluxus and fluxus.request)
		or request

	if type(reqFn) == "function" then
		local ok, res = pcall(reqFn, opts)
		if ok and type(res) == "table" then
			local code = tonumber(res.StatusCode or res.Status or 200) or 200
			return code >= 200 and code < 300, res.Body, code
		end
	end

	if opts.Method == "GET" then
		local ok, body = pcall(function()
			return game:HttpGet(opts.Url, true)
		end)
		if ok then
			return true, body, 200
		end
	end

	return false, nil, 0
end

local function hasDb()
	local u = trimUrl(S.Config.DB_URL)
	return u:match("^https://.+") ~= nil
end

local function dbGet(path)
	if not hasDb() then return false, nil, 404 end
	local u = trimUrl(S.Config.DB_URL) .. "/" .. tostring(path):gsub("^/+", "") .. ".json"
	local ok, body, code = httpReq({ Url = u, Method = "GET" })
	if not ok then return false, nil, code end
	return true, jsonDecode(body), code
end

local function dbPut(path, data)
	if not hasDb() then return false, 404 end
	local body = jsonEncode(data)
	if not body then return false, 400 end
	local u = trimUrl(S.Config.DB_URL) .. "/" .. tostring(path):gsub("^/+", "") .. ".json"
	local ok, _, code = httpReq({
		Url = u,
		Method = "PUT",
		Headers = { ["Content-Type"] = "application/json" },
		Body = body,
	})
	return ok, code
end

local function dbPatch(path, data)
	if not hasDb() then return false, 404 end
	local body = jsonEncode(data)
	if not body then return false, 400 end
	local u = trimUrl(S.Config.DB_URL) .. "/" .. tostring(path):gsub("^/+", "") .. ".json"
	local ok, _, code = httpReq({
		Url = u,
		Method = "PATCH",
		Headers = { ["Content-Type"] = "application/json" },
		Body = body,
	})
	return ok, code
end

local function dbDelete(path)
	if not hasDb() then return false, 404 end
	local u = trimUrl(S.Config.DB_URL) .. "/" .. tostring(path):gsub("^/+", "") .. ".json"
	local ok, _, code = httpReq({ Url = u, Method = "DELETE" })
	return ok, code
end

----------------------------------------------------------------
-- Локальное хранилище и события
----------------------------------------------------------------
function S.On(eventName, fn)
	if type(fn) ~= "function" then return end
	listeners[eventName] = listeners[eventName] or {}
	table.insert(listeners[eventName], fn)
end

local function emit(eventName, ...)
	local list = listeners[eventName]
	if not list then return end
	for _, fn in ipairs(list) do
		task.spawn(fn, ...)
	end
end

local function saveLocal()
	if type(writefile) ~= "function" then return end
	pcall(function()
		if type(makefolder) == "function" and type(isfolder) == "function" then
			if not isfolder(S.Config.SAVE_DIR) then
				makefolder(S.Config.SAVE_DIR)
			end
		end
		local enc = jsonEncode({
			friends = state.friends,
			incoming = state.incoming,
			chats = state.chats,
			unread = state.unread,
			dar3xUsers = state.dar3xUsers,
		})
		if enc then
			writefile(S.Config.SAVE_FILE, enc)
		end
	end)
end

local function loadLocal()
	if type(readfile) ~= "function" or type(isfile) ~= "function" then return end
	pcall(function()
		if isfile(S.Config.SAVE_FILE) then
			local dec = jsonDecode(readfile(S.Config.SAVE_FILE))
			if type(dec) == "table" then
				state.friends = type(dec.friends) == "table" and dec.friends or {}
				state.incoming = type(dec.incoming) == "table" and dec.incoming or {}
				state.chats = type(dec.chats) == "table" and dec.chats or {}
				state.unread = type(dec.unread) == "table" and dec.unread or {}
				state.dar3xUsers = type(dec.dar3xUsers) == "table" and dec.dar3xUsers or {}
				for _, list in pairs(state.chats) do
					if type(list) == "table" then
						for _, m in ipairs(list) do
							if type(m) == "table" and m.id then
								seenMsgIds[tostring(m.id)] = true
							end
						end
					end
				end
			end
		end
	end)
end

loadLocal()

----------------------------------------------------------------
-- Присутствие в Dar3x Client и статус онлайн
----------------------------------------------------------------
local function announcePresence()
	if not hasDb() then return end
	local rec = {
		uid = tonumber(MY_UID),
		name = MY_NAME,
		hasClient = true,
		lastSeen = os.time(),
	}
	dbPatch("users/" .. MY_UID, rec)
	state.dar3xUsers[MY_UID] = rec
end

local function fetchDar3xUser(uid)
	uid = tostring(uid)
	if not validUid(uid) then return nil end
	local ok, data = dbGet("users/" .. uid)
	if ok and type(data) == "table" and data.hasClient == true then
		local rec = {
			uid = uid,
			name = cleanStr(data.name or uid, 40),
			hasClient = true,
			lastSeen = tonumber(data.lastSeen) or 0,
		}
		state.dar3xUsers[uid] = rec
		saveLocal()
		return rec
	end
	return nil
end

function S.IsOnline(uid)
	uid = tostring(uid)
	local rec = state.dar3xUsers[uid]
	if not rec then return false end
	return (os.time() - (tonumber(rec.lastSeen) or 0)) <= S.Config.ONLINE_TIMEOUT
end

function S.OnlineCount()
	local n = 0
	for uid in pairs(state.friends) do
		if S.IsOnline(uid) then
			n += 1
		end
	end
	return n
end

----------------------------------------------------------------
-- Статус "печатает..."
----------------------------------------------------------------
function S.IsTyping(uid)
	uid = tostring(uid)
	local exp = state.typing[uid]
	return exp ~= nil and os.clock() < exp
end

function S.SetTyping(targetUid, active)
	if not hasDb() then return end
	targetUid = targetUid and tostring(targetUid) or nil
	local isAct = (active == true) and targetUid ~= nil and validUid(targetUid) and S.IsFriend(targetUid)
	local now = os.clock()

	if isAct then
		if lastTypingState and (now - lastTypingSentAt) < 1.8 then
			return
		end
		lastTypingState = true
		lastTypingSentAt = now
		task.spawn(function()
			dbPut("typing/" .. targetUid .. "/" .. MY_UID, {
				typing = true,
				updatedAt = os.time(),
			})
		end)
	elseif lastTypingState then
		lastTypingState = false
		lastTypingSentAt = now
		local prevTarget = targetUid
		task.spawn(function()
			if prevTarget then
				dbDelete("typing/" .. prevTarget .. "/" .. MY_UID)
			end
		end)
	end
end

----------------------------------------------------------------
-- Друзья и непрочитанные
----------------------------------------------------------------
function S.IsFriend(uid)
	return state.friends[tostring(uid)] ~= nil
end

function S.FriendCount()
	local n = 0
	for _ in pairs(state.friends) do
		n += 1
	end
	return n
end

function S.Friends()
	local out = {}
	for uid, f in pairs(state.friends) do
		table.insert(out, {
			uid = tostring(uid),
			name = f.name or tostring(uid),
			online = S.IsOnline(uid),
			typing = S.IsTyping(uid),
			unread = tonumber(state.unread[uid]) or 0,
		})
	end
	table.sort(out, function(a, b)
		if a.online ~= b.online then return a.online end
		return a.name:lower() < b.name:lower()
	end)
	return out
end

function S.TotalUnread()
	local total = 0
	for uid, cnt in pairs(state.unread) do
		if state.friends[uid] then
			total += tonumber(cnt) or 0
		end
	end
	return total
end

function S.MarkRead(uid)
	uid = tostring(uid)
	if state.unread[uid] and state.unread[uid] > 0 then
		state.unread[uid] = 0
		saveLocal()
		emit("unread")
	end
end

----------------------------------------------------------------
-- Поиск игроков и заявки в друзья
----------------------------------------------------------------
function S.CooldownLeft(uid)
	local exp = cooldowns[tostring(uid)]
	if not exp then return 0 end
	local left = exp - os.time()
	return left > 0 and left or 0
end

function S.Search(query, callback)
	task.spawn(function()
		local q = cleanStr(tostring(query or ""), 50)
		if q == "" then
			if callback then callback({}) end
			return
		end

		if not hasDb() then
			if callback then callback(nil) end
			return
		end

		local foundUid, foundName = nil, nil

		if q:match("^%d+$") then
			local numId = tonumber(q)
			if validUid(numId) then
				for _, plr in ipairs(Players:GetPlayers()) do
					if plr.UserId == numId then
						foundUid = tostring(plr.UserId)
						foundName = plr.Name
						break
					end
				end
				if not foundUid then
					local ok, name = pcall(function()
						return Players:GetNameFromUserIdAsync(numId)
					end)
					if ok and type(name) == "string" and name ~= "" then
						foundUid = tostring(numId)
						foundName = name
					end
				end
			end
		else
			local lowerQ = q:lower()
			for _, plr in ipairs(Players:GetPlayers()) do
				if plr.Name:lower() == lowerQ or (plr.DisplayName and plr.DisplayName:lower() == lowerQ) then
					foundUid = tostring(plr.UserId)
					foundName = plr.Name
					break
				end
			end
			if not foundUid then
				local ok, uidNum = pcall(function()
					return Players:GetUserIdFromNameAsync(q)
				end)
				if ok and validUid(uidNum) then
					foundUid = tostring(uidNum)
					foundName = q
					local okN, realName = pcall(function()
						return Players:GetNameFromUserIdAsync(tonumber(foundUid))
					end)
					if okN and type(realName) == "string" and realName ~= "" then
						foundName = realName
					end
				end
			end
		end

		local list = {}
		if foundUid and foundName and foundUid ~= MY_UID then
			local dInfo = fetchDar3xUser(foundUid)
			local label = dInfo and foundName or (foundName .. " (не в Dar3x)")
			table.insert(list, {
				uid = foundUid,
				name = label,
				rawName = foundName,
				hasClient = dInfo ~= nil,
				friend = S.IsFriend(foundUid),
			})
		end

		if callback then
			callback(list)
		end
	end)
end

function S.SendRequest(targetUid)
	targetUid = tostring(targetUid)
	if not hasDb() or not validUid(targetUid) or targetUid == MY_UID then
		return false
	end
	if S.IsFriend(targetUid) or S.CooldownLeft(targetUid) > 0 then
		return false
	end

	local targetClient = fetchDar3xUser(targetUid)
	if not targetClient then
		return false
	end

	announcePresence()

	local ok = dbPut("requests/" .. targetUid .. "/" .. MY_UID, {
		fromUid = tonumber(MY_UID),
		fromName = MY_NAME,
		sentAt = os.time(),
	})
	if ok then
		cooldowns[targetUid] = os.time() + S.Config.REQUEST_COOLDOWN
		return true
	end
	return false
end

function S.RequestCount()
	local n = 0
	for _ in pairs(state.incoming) do
		n += 1
	end
	return n
end

function S.Requests()
	local out = {}
	for uid, r in pairs(state.incoming) do
		table.insert(out, {
			uid = tostring(uid),
			name = r.name or tostring(uid),
		})
	end
	return out
end

function S.Accept(fromUid)
	fromUid = tostring(fromUid)
	local req = state.incoming[fromUid]
	if not req or not validUid(fromUid) then return false end

	local now = os.time()
	local fName = cleanStr(req.name or fromUid, 40)

	dbPut("friends/" .. MY_UID .. "/" .. fromUid, {
		uid = tonumber(fromUid),
		name = fName,
		addedAt = now,
	})
	dbPut("friends/" .. fromUid .. "/" .. MY_UID, {
		uid = tonumber(MY_UID),
		name = MY_NAME,
		addedAt = now,
	})
	dbDelete("requests/" .. MY_UID .. "/" .. fromUid)

	state.incoming[fromUid] = nil
	state.friends[fromUid] = {
		uid = fromUid,
		name = fName,
		addedAt = now,
	}
	saveLocal()
	emit("requests")
	emit("friends")
	return true
end

function S.Decline(fromUid)
	fromUid = tostring(fromUid)
	if not validUid(fromUid) then return false end
	dbDelete("requests/" .. MY_UID .. "/" .. fromUid)
	state.incoming[fromUid] = nil
	saveLocal()
	emit("requests")
	return true
end

function S.ClearRequests()
	for uid in pairs(state.incoming) do
		dbDelete("requests/" .. MY_UID .. "/" .. uid)
	end
	state.incoming = {}
	saveLocal()
	emit("requests")
end

----------------------------------------------------------------
-- Чат и очистка переписки
----------------------------------------------------------------
function S.GetChat(uid)
	uid = tostring(uid)
	state.chats[uid] = state.chats[uid] or {}
	return state.chats[uid]
end

function S.ClearChat(targetUid)
	targetUid = tostring(targetUid)
	if not validUid(targetUid) then return false end

	if type(state.chats[targetUid]) == "table" then
		for _, m in ipairs(state.chats[targetUid]) do
			if type(m) == "table" and m.id then
				seenMsgIds[tostring(m.id)] = nil
			end
		end
	end

	state.chats[targetUid] = {}
	state.unread[targetUid] = 0
	saveLocal()
	emit("chat_cleared", targetUid)
	emit("unread")

	if hasDb() then
		task.spawn(function()
			dbDelete("messages/" .. chatKey(MY_UID, targetUid))
		end)
	end
	return true
end

local function pushMsg(peerUid, id, side, text, ts)
	peerUid = tostring(peerUid)
	text = cleanStr(text, 400)
	if text == "" then return false end

	state.chats[peerUid] = state.chats[peerUid] or {}
	local list = state.chats[peerUid]

	if id and seenMsgIds[id] then
		return false
	end
	if id then
		seenMsgIds[id] = true
	end

	local msg = {
		id = id or (tostring(os.time()) .. "_" .. tostring(math.random(1000, 9999))),
		o = side,
		x = text,
		t = tonumber(ts) or os.time(),
	}
	table.insert(list, msg)
	table.sort(list, function(a, b)
		return (a.t or 0) < (b.t or 0)
	end)
	while #list > S.Config.MAX_MESSAGES do
		table.remove(list, 1)
	end
	return msg
end

function S.SendMessage(targetUid, text)
	targetUid = tostring(targetUid)
	if not hasDb() or not validUid(targetUid) or not S.IsFriend(targetUid) then
		return false
	end
	local clean = cleanStr(text, 400)
	if clean == "" then return false end

	local now = os.time()
	if (now - lastMsgAt) < S.Config.MESSAGE_COOLDOWN then
		return false
	end

	S.SetTyping(targetUid, false)

	local msgId = tostring(now) .. "_" .. tostring(math.random(10000, 99999))
	local key = chatKey(MY_UID, targetUid)
	local ok = dbPut("messages/" .. key .. "/" .. msgId, {
		id = msgId,
		senderUid = tonumber(MY_UID),
		senderName = MY_NAME,
		text = clean,
		t = now,
	})
	if not ok then return false end

	lastMsgAt = now
	local msg = pushMsg(targetUid, msgId, "me", clean, now)
	saveLocal()
	if msg then
		emit("message", targetUid, msg)
	end
	return true
end

----------------------------------------------------------------
-- Фоновая синхронизация
----------------------------------------------------------------
local function pollOnce()
	if not hasDb() then return end

	-- Заявки
	local okR, rMap = dbGet("requests/" .. MY_UID)
	if okR then
		local nextInc = {}
		local newOnes = {}
		if type(rMap) == "table" then
			for fromUid, item in pairs(rMap) do
				fromUid = tostring(fromUid)
				if validUid(fromUid) and fromUid ~= MY_UID and type(item) == "table" then
					local rName = cleanStr(item.fromName or fromUid, 40)
					nextInc[fromUid] = {
						uid = fromUid,
						name = rName,
						sentAt = tonumber(item.sentAt) or os.time(),
					}
					if not state.incoming[fromUid] then
						table.insert(newOnes, { uid = fromUid, name = rName })
					end
				end
			end
		end
		state.incoming = nextInc
		emit("requests")
		for _, n in ipairs(newOnes) do
			emit("request_in", n.uid, n.name)
		end
	end

	-- Друзья
	local okF, fMap = dbGet("friends/" .. MY_UID)
	if okF then
		local nextFr = {}
		if type(fMap) == "table" then
			for fUid, item in pairs(fMap) do
				fUid = tostring(fUid)
				if validUid(fUid) and fUid ~= MY_UID and type(item) == "table" then
					nextFr[fUid] = {
						uid = fUid,
						name = cleanStr(item.name or fUid, 40),
						addedAt = tonumber(item.addedAt) or os.time(),
					}
				end
			end
		end
		state.friends = nextFr
		emit("friends")
	end

	-- Кто печатает мне
	local okT, tMap = dbGet("typing/" .. MY_UID)
	if okT then
		local nowUnix = os.time()
		local nowClk = os.clock()
		local nextTyping = {}
		if type(tMap) == "table" then
			for fromUid, item in pairs(tMap) do
				fromUid = tostring(fromUid)
				if type(item) == "table" and item.typing == true then
					local upd = tonumber(item.updatedAt) or 0
					if (nowUnix - upd) <= S.Config.TYPING_TIMEOUT then
						nextTyping[fromUid] = nowClk + S.Config.TYPING_TIMEOUT
					end
				end
			end
		end
		state.typing = nextTyping
		emit("typing")
	end

	-- Сообщения и онлайн друзей
	local unreadChanged = false
	for fUid in pairs(state.friends) do
		local okU, uData = dbGet("users/" .. fUid)
		if okU and type(uData) == "table" and uData.hasClient == true then
			state.dar3xUsers[fUid] = {
				uid = fUid,
				name = cleanStr(uData.name or fUid, 40),
				hasClient = true,
				lastSeen = tonumber(uData.lastSeen) or 0,
			}
		end

		local okM, mMap = dbGet("messages/" .. chatKey(MY_UID, fUid))
		if okM and type(mMap) == "table" then
			for _, mItem in pairs(mMap) do
				if type(mItem) == "table" then
					local mId = tostring(mItem.id or "")
					if mId ~= "" and not seenMsgIds[mId] then
						local isMine = tostring(mItem.senderUid) == MY_UID
						local msg = pushMsg(fUid, mId, isMine and "me" or "them", mItem.text, mItem.t)
						if msg then
							emit("message", fUid, msg)
							if not isMine and S.ActiveChat ~= fUid then
								state.unread[fUid] = (tonumber(state.unread[fUid]) or 0) + 1
								unreadChanged = true
							end
						end
					end
				end
			end
		end
	end

	if unreadChanged then
		emit("unread")
	end
	emit("online")
	saveLocal()
end

task.spawn(function()
	announcePresence()
	pollOnce()
	while true do
		task.wait(S.Config.POLL_INTERVAL)
		pollOnce()
	end
end)

task.spawn(function()
	while true do
		task.wait(S.Config.HEARTBEAT_INTERVAL)
		announcePresence()
	end
end)

print("[Dar3x] social engine loaded")
return S
