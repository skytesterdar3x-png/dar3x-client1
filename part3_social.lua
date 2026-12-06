-- Dar3x Client | part3_social.lua
-- Социальный движок (поиск игроков, заявки в друзья, чат, синхронизация через Firebase RTDB)

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

local LocalPlayer = Players.LocalPlayer

local Social = {}
Social.__index = Social

Social.CONFIG = {
    DB_URL = "https://dar3x-social-default-rtdb.europe-west1.firebasedatabase.app",
    SAVE_DIR = "Dar3x",
    SAVE_FILE = "Dar3x/social.json",
    HEARTBEAT_INTERVAL = 20,
    POLL_INTERVAL = 3,
    REQUEST_COOLDOWN = 4,
    MESSAGE_COOLDOWN = 1.2,
    ONLINE_TIMEOUT = 75,
    MAX_MESSAGES_PER_CHAT = 120,
}

local function normalizeUrl(url)
    if type(url) ~= "string" then return "" end
    url = url:match("^%s*(.-)%s*$")
    url = url:gsub("/+$", "")
    return url
end

local function isValidUserId(uid)
    local n = tonumber(uid)
    return n ~= nil and n > 0 and math.floor(n) == n
end

local function sanitizeText(str, maxLen)
    if type(str) ~= "string" then return "" end
    str = str:gsub("[%z\1-\8\11-\12\14-\31\127]", "")
    str = str:match("^%s*(.-)%s*$") or ""
    if maxLen and #str > maxLen then
        str = str:sub(1, maxLen)
    end
    return str
end

local function getChatKey(uidA, uidB)
    local a, b = tonumber(uidA), tonumber(uidB)
    if a > b then a, b = b, a end
    return tostring(a) .. "_" .. tostring(b)
end

local function encodeJson(tbl)
    local ok, res = pcall(function()
        return HttpService:JSONEncode(tbl)
    end)
    return ok and res or nil
end

local function decodeJson(raw)
    if type(raw) ~= "string" or raw == "" or raw == "null" then
        return nil
    end
    local ok, res = pcall(function()
        return HttpService:JSONDecode(raw)
    end)
    return ok and res or nil
end

-- Универсальный HTTP-запрос под мобильные/ПК экзекуторы
local function rawHttpRequest(opts)
    local reqFunc = (syn and syn.request)
        or (http and http.request)
        or http_request
        or (fluxus and fluxus.request)
        or request

    if type(reqFunc) == "function" then
        local ok, res = pcall(reqFunc, opts)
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

function Social.new(customConfig)
    local self = setmetatable({}, Social)

    self.config = {}
    for k, v in pairs(Social.CONFIG) do
        self.config[k] = v
    end
    if type(customConfig) == "table" then
        for k, v in pairs(customConfig) do
            self.config[k] = v
        end
    end
    self.config.DB_URL = normalizeUrl(self.config.DB_URL)

    self.myUid = tostring(LocalPlayer.UserId)
    self.myName = LocalPlayer.Name
    self.myDisplayName = LocalPlayer.DisplayName or LocalPlayer.Name

    self.state = {
        friends = {},         -- [uid] = { uid, username, displayName, addedAt }
        incoming = {},        -- [uid] = { fromUid, fromName, fromDisplay, sentAt }
        outgoing = {},        -- [uid] = { toUid, toName, toDisplay, sentAt }
        blocked = {},         -- [uid] = true
        messages = {},        -- [chatKey] = { { id, senderUid, senderName, text, timestamp } }
        knownDar3xUsers = {}, -- [uid] = { uid, username, displayName, lastSeen, hasClient }
    }

    self.lastRequestSentAt = 0
    self.lastMessageSentAt = 0
    self.listeners = {}
    self._running = false

    self:loadLocalState()
    return self
end

function Social:isDbConfigured()
    local u = self.config.DB_URL
    return type(u) == "string" and u:match("^https://.+") ~= nil
end

function Social:dbUrl(path)
    path = tostring(path or ""):gsub("^/+", "")
    return string.format("%s/%s.json", self.config.DB_URL, path)
end

function Social:dbGet(path)
    if not self:isDbConfigured() then
        return false, nil, 404
    end
    local ok, body, code = rawHttpRequest({
        Url = self:dbUrl(path),
        Method = "GET",
    })
    if not ok then
        return false, nil, code
    end
    return true, decodeJson(body), code
end

function Social:dbPut(path, data)
    if not self:isDbConfigured() then
        return false, 404
    end
    local payload = encodeJson(data)
    if not payload then return false, 400 end
    local ok, _, code = rawHttpRequest({
        Url = self:dbUrl(path),
        Method = "PUT",
        Headers = { ["Content-Type"] = "application/json" },
        Body = payload,
    })
    return ok, code
end

function Social:dbPatch(path, data)
    if not self:isDbConfigured() then
        return false, 404
    end
    local payload = encodeJson(data)
    if not payload then return false, 400 end
    local ok, _, code = rawHttpRequest({
        Url = self:dbUrl(path),
        Method = "PATCH",
        Headers = { ["Content-Type"] = "application/json" },
        Body = payload,
    })
    return ok, code
end

function Social:dbDelete(path)
    if not self:isDbConfigured() then
        return false, 404
    end
    local ok, _, code = rawHttpRequest({
        Url = self:dbUrl(path),
        Method = "DELETE",
    })
    return ok, code
end

function Social:on(eventName, callback)
    if type(callback) ~= "function" then return end
    self.listeners[eventName] = self.listeners[eventName] or {}
    table.insert(self.listeners[eventName], callback)
end

function Social:emit(eventName, ...)
    local list = self.listeners[eventName]
    if not list then return end
    for _, cb in ipairs(list) do
        task.spawn(cb, ...)
    end
end

-- Локальное сохранение Dar3x/social.json
function Social:saveLocalState()
    if type(writefile) ~= "function" then return end
    pcall(function()
        if type(makefolder) == "function" and type(isfolder) == "function" then
            if not isfolder(self.config.SAVE_DIR) then
                makefolder(self.config.SAVE_DIR)
            end
        end
        local encoded = encodeJson(self.state)
        if encoded then
            writefile(self.config.SAVE_FILE, encoded)
        end
    end)
end

function Social:loadLocalState()
    if type(readfile) ~= "function" or type(isfile) ~= "function" then return end
    pcall(function()
        if isfile(self.config.SAVE_FILE) then
            local raw = readfile(self.config.SAVE_FILE)
            local decoded = decodeJson(raw)
            if type(decoded) == "table" then
                self.state.friends = type(decoded.friends) == "table" and decoded.friends or {}
                self.state.incoming = type(decoded.incoming) == "table" and decoded.incoming or {}
                self.state.outgoing = type(decoded.outgoing) == "table" and decoded.outgoing or {}
                self.state.blocked = type(decoded.blocked) == "table" and decoded.blocked or {}
                self.state.messages = type(decoded.messages) == "table" and decoded.messages or {}
                self.state.knownDar3xUsers = type(decoded.knownDar3xUsers) == "table" and decoded.knownDar3xUsers or {}
            end
        end
    end)
end

-- Регистрация присутствия в Dar3x Client
function Social:announcePresence()
    if not self:isDbConfigured() then return false end
    local payload = {
        uid = tonumber(self.myUid),
        username = self.myName,
        displayName = self.myDisplayName,
        hasClient = true,
        client = "Dar3x Client",
        lastSeen = os.time(),
    }
    local ok = self:dbPatch("users/" .. self.myUid, payload)
    if ok then
        self.state.knownDar3xUsers[self.myUid] = payload
    end
    return ok
end

-- Проверка, пользуется ли игрок Dar3x Client (и онлайн ли он)
function Social:getDar3xUserInfo(uid)
    uid = tostring(uid or "")
    if not isValidUserId(uid) then return nil end

    local ok, data = self:dbGet("users/" .. uid)
    if ok and type(data) == "table" and data.hasClient == true then
        local lastSeen = tonumber(data.lastSeen) or 0
        local isOnline = (os.time() - lastSeen) <= self.config.ONLINE_TIMEOUT
        local info = {
            uid = uid,
            username = sanitizeText(data.username or "", 40),
            displayName = sanitizeText(data.displayName or data.username or "", 40),
            hasClient = true,
            lastSeen = lastSeen,
            isOnline = isOnline,
        }
        self.state.knownDar3xUsers[uid] = info
        self:saveLocalState()
        return info
    end

    local cached = self.state.knownDar3xUsers[uid]
    if cached then
        return {
            uid = cached.uid,
            username = cached.username,
            displayName = cached.displayName,
            hasClient = true,
            lastSeen = tonumber(cached.lastSeen) or 0,
            isOnline = false,
        }
    end

    return nil
end

-- Глобальный поиск любого реального игрока Roblox по Username или UserId
function Social:searchPlayer(query)
    query = sanitizeText(tostring(query or ""), 50)
    if query == "" then
        return nil, "Введите ник или UserId игрока"
    end

    local targetUid = nil
    local targetUsername = nil
    local targetDisplayName = nil

    -- 1. Проверка по UserId
    if query:match("^%d+$") then
        local numId = tonumber(query)
        if not isValidUserId(numId) then
            return nil, "Некорректный UserId"
        end
        targetUid = tostring(numId)

        -- Сначала смотрим среди игроков текущей сессии
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr.UserId == numId then
                targetUsername = plr.Name
                targetDisplayName = plr.DisplayName or plr.Name
                break
            end
        end

        -- Если не на сервере — запрашиваем имя у Roblox API
        if not targetUsername then
            local ok, nameRes = pcall(function()
                return Players:GetNameFromUserIdAsync(numId)
            end)
            if ok and type(nameRes) == "string" and nameRes ~= "" then
                targetUsername = nameRes
                targetDisplayName = nameRes
            else
                return nil, "Игрок с таким UserId не найден"
            end
        end
    else
        -- 2. Поиск по Username (сначала на сервере, затем через GetUserIdFromNameAsync)
        local lowerQuery = query:lower()
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr.Name:lower() == lowerQuery or (plr.DisplayName and plr.DisplayName:lower() == lowerQuery) then
                targetUid = tostring(plr.UserId)
                targetUsername = plr.Name
                targetDisplayName = plr.DisplayName or plr.Name
                break
            end
        end

        if not targetUid then
            local ok, idRes = pcall(function()
                return Players:GetUserIdFromNameAsync(query)
            end)
            if ok and isValidUserId(idRes) then
                targetUid = tostring(idRes)
                targetUsername = query
                targetDisplayName = query
                local okName, realName = pcall(function()
                    return Players:GetNameFromUserIdAsync(tonumber(targetUid))
                end)
                if okName and type(realName) == "string" and realName ~= "" then
                    targetUsername = realName
                    targetDisplayName = realName
                end
            else
                return nil, "Игрок не найден"
            end
        end
    end

    -- Защита от фейков/некорректных данных
    if not isValidUserId(targetUid) or not targetUsername or targetUsername == "" then
        return nil, "Некорректный профиль игрока"
    end

    local dar3xInfo = self:getDar3xUserInfo(targetUid)
    local isFriend = self.state.friends[targetUid] ~= nil
    local isPendingOut = self.state.outgoing[targetUid] ~= nil
    local isPendingIn = self.state.incoming[targetUid] ~= nil
    local isBlocked = self.state.blocked[targetUid] == true

    return {
        uid = targetUid,
        username = targetUsername,
        displayName = (dar3xInfo and dar3xInfo.displayName ~= "" and dar3xInfo.displayName) or targetDisplayName or targetUsername,
        isSelf = (targetUid == self.myUid),
        hasDar3x = dar3xInfo ~= nil,
        isOnline = dar3xInfo and dar3xInfo.isOnline or false,
        isFriend = isFriend,
        isPendingOut = isPendingOut,
        isPendingIn = isPendingIn,
        isBlocked = isBlocked,
    }, nil
end

-- Отправка заявки в друзья (только пользователям Dar3x Client)
function Social:sendFriendRequest(targetUid, knownUsername, knownDisplayName)
    if not self:isDbConfigured() then
        return false, "404 Укажите DB_URL в part3_social.lua"
    end

    targetUid = tostring(targetUid or "")
    if not isValidUserId(targetUid) then
        return false, "Некорректный UserId"
    end
    if targetUid == self.myUid then
        return false, "Нельзя добавить самого себя"
    end
    if self.state.blocked[targetUid] then
        return false, "Пользователь заблокирован"
    end
    if self.state.friends[targetUid] then
        return false, "Уже в друзьях"
    end
    if self.state.outgoing[targetUid] then
        return false, "Заявка уже отправлена"
    end
    if self.state.incoming[targetUid] then
        return self:acceptFriendRequest(targetUid)
    end

    local now = os.time()
    if (now - self.lastRequestSentAt) < self.config.REQUEST_COOLDOWN then
        return false, "Подождите пару секунд перед новой заявкой"
    end

    -- Проверяем, есть ли у цели Dar3x Client
    local targetClient = self:getDar3xUserInfo(targetUid)
    if not targetClient then
        return false, "Игрок не использует Dar3x Client"
    end

    self:announcePresence()

    local reqData = {
        fromUid = tonumber(self.myUid),
        fromName = self.myName,
        fromDisplay = self.myDisplayName,
        toUid = tonumber(targetUid),
        toName = sanitizeText(knownUsername or targetClient.username, 40),
        toDisplay = sanitizeText(knownDisplayName or targetClient.displayName, 40),
        sentAt = now,
    }

    local okPut = self:dbPut("requests/" .. targetUid .. "/" .. self.myUid, reqData)
    if not okPut then
        return false, "Ошибка отправки заявки в базу"
    end

    self.lastRequestSentAt = now
    self.state.outgoing[targetUid] = reqData
    self:saveLocalState()
    self:emit("requestsChanged", self.state.incoming, self.state.outgoing)
    return true, "Заявка отправлена"
end

function Social:acceptFriendRequest(fromUid)
    if not self:isDbConfigured() then
        return false, "404 Укажите DB_URL в part3_social.lua"
    end
    fromUid = tostring(fromUid or "")
    local req = self.state.incoming[fromUid]
    if not req or not isValidUserId(fromUid) then
        return false, "Заявка не найдена"
    end

    local now = os.time()
    local friendForMe = {
        uid = tonumber(fromUid),
        username = sanitizeText(req.fromName or fromUid, 40),
        displayName = sanitizeText(req.fromDisplay or req.fromName or fromUid, 40),
        addedAt = now,
    }
    local friendForThem = {
        uid = tonumber(self.myUid),
        username = self.myName,
        displayName = self.myDisplayName,
        addedAt = now,
    }

    self:dbPut("friends/" .. self.myUid .. "/" .. fromUid, friendForMe)
    self:dbPut("friends/" .. fromUid .. "/" .. self.myUid, friendForThem)
    self:dbDelete("requests/" .. self.myUid .. "/" .. fromUid)
    self:dbDelete("requests/" .. fromUid .. "/" .. self.myUid)

    self.state.incoming[fromUid] = nil
    self.state.outgoing[fromUid] = nil
    self.state.friends[fromUid] = friendForMe

    self:saveLocalState()
    self:emit("friendsChanged", self.state.friends)
    self:emit("requestsChanged", self.state.incoming, self.state.outgoing)
    return true, "Добавлен в друзья"
end

function Social:declineFriendRequest(fromUid)
    fromUid = tostring(fromUid or "")
    if not isValidUserId(fromUid) then return false end
    self:dbDelete("requests/" .. self.myUid .. "/" .. fromUid)
    self.state.incoming[fromUid] = nil
    self:saveLocalState()
    self:emit("requestsChanged", self.state.incoming, self.state.outgoing)
    return true
end

function Social:removeFriend(targetUid)
    targetUid = tostring(targetUid or "")
    if not isValidUserId(targetUid) then return false end
    self:dbDelete("friends/" .. self.myUid .. "/" .. targetUid)
    self:dbDelete("friends/" .. targetUid .. "/" .. self.myUid)
    self.state.friends[targetUid] = nil
    self:saveLocalState()
    self:emit("friendsChanged", self.state.friends)
    return true
end

-- Личный чат в реальном времени (только между друзьями с Dar3x Client)
function Social:sendMessage(targetUid, text)
    if not self:isDbConfigured() then
        return false, "404 Укажите DB_URL в part3_social.lua"
    end

    targetUid = tostring(targetUid or "")
    if not isValidUserId(targetUid) or targetUid == self.myUid then
        return false, "Некорректный получатель"
    end
    if self.state.blocked[targetUid] then
        return false, "Пользователь заблокирован"
    end
    if not self.state.friends[targetUid] then
        return false, "Чат доступен только друзьям в Dar3x Client"
    end

    local cleanText = sanitizeText(text, 400)
    if cleanText == "" then
        return false, "Сообщение пустое"
    end

    local now = os.time()
    if (now - self.lastMessageSentAt) < self.config.MESSAGE_COOLDOWN then
        return false, "Не флуди, подожди секунду"
    end

    local msgId = tostring(now) .. "_" .. tostring(math.random(10000, 99999))
    local chatKey = getChatKey(self.myUid, targetUid)
    local msgObj = {
        id = msgId,
        senderUid = tonumber(self.myUid),
        senderName = self.myName,
        senderDisplay = self.myDisplayName,
        receiverUid = tonumber(targetUid),
        text = cleanText,
        timestamp = now,
    }

    local ok = self:dbPut("messages/" .. chatKey .. "/" .. msgId, msgObj)
    if not ok then
        return false, "Ошибка отправки сообщения"
    end

    self.lastMessageSentAt = now
    self:appendMessageLocal(chatKey, msgObj)
    self:emit("messageReceived", targetUid, msgObj)
    return true, "Отправлено"
end

function Social:appendMessageLocal(chatKey, msgObj)
    if type(msgObj) ~= "table" then return end
    local senderUid = tostring(msgObj.senderUid or "")
    if not isValidUserId(senderUid) then return end
    if self.state.blocked[senderUid] then return end

    local text = sanitizeText(msgObj.text or "", 400)
    if text == "" then return end

    self.state.messages[chatKey] = self.state.messages[chatKey] or {}
    local list = self.state.messages[chatKey]

    for _, existing in ipairs(list) do
        if existing.id == msgObj.id then
            return
        end
    end

    table.insert(list, {
        id = tostring(msgObj.id),
        senderUid = senderUid,
        senderName = sanitizeText(msgObj.senderName or senderUid, 40),
        senderDisplay = sanitizeText(msgObj.senderDisplay or msgObj.senderName or senderUid, 40),
        text = text,
        timestamp = tonumber(msgObj.timestamp) or os.time(),
    })

    table.sort(list, function(a, b)
        return (a.timestamp or 0) < (b.timestamp or 0)
    end)

    while #list > self.config.MAX_MESSAGES_PER_CHAT do
        table.remove(list, 1)
    end
end

function Social:getMessages(targetUid)
    targetUid = tostring(targetUid or "")
    if not isValidUserId(targetUid) then return {} end
    local chatKey = getChatKey(self.myUid, targetUid)
    return self.state.messages[chatKey] or {}
end

function Social:getFriendsList()
    local list = {}
    for uid, info in pairs(self.state.friends) do
        if isValidUserId(uid) and not self.state.blocked[uid] then
            local cachedUser = self.state.knownDar3xUsers[uid]
            local isOnline = false
            if cachedUser and cachedUser.lastSeen then
                isOnline = (os.time() - tonumber(cachedUser.lastSeen)) <= self.config.ONLINE_TIMEOUT
            end
            table.insert(list, {
                uid = tostring(uid),
                username = info.username or tostring(uid),
                displayName = info.displayName or info.username or tostring(uid),
                isOnline = isOnline,
            })
        end
    end
    table.sort(list, function(a, b)
        if a.isOnline ~= b.isOnline then
            return a.isOnline
        end
        return a.username:lower() < b.username:lower()
    end)
    return list
end

-- Синхронизация заявок, друзей и чатов
function Social:syncOnce()
    if not self:isDbConfigured() then
        return false
    end

    local changedRequests = false
    local changedFriends = false

    -- 1. Входящие заявки
    local okReq, reqData = self:dbGet("requests/" .. self.myUid)
    if okReq then
        local newIncoming = {}
        if type(reqData) == "table" then
            for fromUid, item in pairs(reqData) do
                fromUid = tostring(fromUid)
                if isValidUserId(fromUid) and fromUid ~= self.myUid and not self.state.blocked[fromUid] and type(item) == "table" then
                    if isValidUserId(item.fromUid) and type(item.fromName) == "string" and item.fromName ~= "" then
                        newIncoming[fromUid] = {
                            fromUid = tonumber(fromUid),
                            fromName = sanitizeText(item.fromName, 40),
                            fromDisplay = sanitizeText(item.fromDisplay or item.fromName, 40),
                            sentAt = tonumber(item.sentAt) or os.time(),
                        }
                    end
                end
            end
        end
        self.state.incoming = newIncoming
        changedRequests = true
    end

    -- 2. Друзья
    local okFr, frData = self:dbGet("friends/" .. self.myUid)
    if okFr then
        local newFriends = {}
        if type(frData) == "table" then
            for fUid, item in pairs(frData) do
                fUid = tostring(fUid)
                if isValidUserId(fUid) and fUid ~= self.myUid and not self.state.blocked[fUid] and type(item) == "table" then
                    newFriends[fUid] = {
                        uid = tonumber(fUid),
                        username = sanitizeText(item.username or fUid, 40),
                        displayName = sanitizeText(item.displayName or item.username or fUid, 40),
                        addedAt = tonumber(item.addedAt) or os.time(),
                    }
                end
            end
        end
        self.state.friends = newFriends
        changedFriends = true
    end

    -- 3. Сообщения с друзьями
    for fUid in pairs(self.state.friends) do
        local chatKey = getChatKey(self.myUid, fUid)
        local okMsg, msgMap = self:dbGet("messages/" .. chatKey)
        if okMsg and type(msgMap) == "table" then
            for _, msgObj in pairs(msgMap) do
                if type(msgObj) == "table" then
                    local senderUid = tostring(msgObj.senderUid or "")
                    local listBefore = #(self.state.messages[chatKey] or {})
                    self:appendMessageLocal(chatKey, msgObj)
                    local listAfter = #(self.state.messages[chatKey] or {})
                    if listAfter > listBefore and senderUid ~= self.myUid then
                        self:emit("messageReceived", fUid, msgObj)
                    end
                end
            end
        end

        -- Обновляем статус онлайн друга
        local okU, uData = self:dbGet("users/" .. fUid)
        if okU and type(uData) == "table" and uData.hasClient == true then
            self.state.knownDar3xUsers[fUid] = {
                uid = fUid,
                username = sanitizeText(uData.username or fUid, 40),
                displayName = sanitizeText(uData.displayName or uData.username or fUid, 40),
                hasClient = true,
                lastSeen = tonumber(uData.lastSeen) or 0,
            }
        end
    end

    self:saveLocalState()

    if changedRequests then
        self:emit("requestsChanged", self.state.incoming, self.state.outgoing)
    end
    if changedFriends then
        self:emit("friendsChanged", self.state.friends)
    end

    return true
end

function Social:start()
    if self._running then return end
    self._running = true

    task.spawn(function()
        self:announcePresence()
        self:syncOnce()

        while self._running do
            self:syncOnce()
            task.wait(self.config.POLL_INTERVAL)
        end
    end)

    task.spawn(function()
        while self._running do
            task.wait(self.config.HEARTBEAT_INTERVAL)
            self:announcePresence()
        end
    end)
end

function Social:stop()
    self._running = false
end

return Social
