OfficerRaidTool = {}
local ORT = OfficerRaidTool
ORT.IS_CLASSIC = (WOW_PROJECT_ID ~= nil)
local BACKDROP_TEMPLATE = BackdropTemplateMixin and "BackdropTemplate" or nil
local gfind = string.gmatch or string.gfind
if not table.getn then
    table.getn = function(t)
        local n = 0
        for _ in ipairs(t) do n = n + 1 end
        return n
    end
end

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
    C_ChatInfo.RegisterAddonMessagePrefix("ORT_SYNC")
elseif RegisterAddonMessagePrefix then
    RegisterAddonMessagePrefix("ORT_SYNC")
end

local CLASS_ORDER = {
    "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID"
}

local CLASS_ORDER_MAP = {}
for idx, cName in ipairs(CLASS_ORDER) do
    CLASS_ORDER_MAP[cName] = idx
end

local CLASS_COLORS = {
    WARRIOR = "ffc79c6e", PALADIN = "fff58cba", HUNTER = "ffabd473",
    ROGUE = "fffff569", PRIEST = "ffffffff", SHAMAN = "ff0070de",
    MAGE = "ff69ccf0", WARLOCK = "ff9482c9", DRUID = "ffff7d0a",
    UNKNOWN = "ffaaaaaa"
}

local CLASS_ICON_COORDS = {
    WARRIOR = { 0, 0.25, 0, 0.25 }, MAGE = { 0.25, 0.5, 0, 0.25 },
    ROGUE = { 0.5, 0.75, 0, 0.25 }, DRUID = { 0.75, 1, 0, 0.25 },
    HUNTER = { 0, 0.25, 0.25, 0.5 }, SHAMAN = { 0.25, 0.5, 0.25, 0.5 },
    PRIEST = { 0.5, 0.75, 0.25, 0.5 }, WARLOCK = { 0.75, 1, 0.25, 0.5 },
    PALADIN = { 0, 0.25, 0.5, 0.75 }
}

local ROLE_ORDER = { "TANK", "HEALER", "DPS", "LATE", "TENTATIVE", "ABSENCE" }
local ROLE_LABELS = {
    TANK = "|cff69ccf0TANK|r", HEALER = "|cff00ff00HEALER|r",
    DPS = "|cffff5252DPS|r", LATE = "|cffffd100LATE|r",
    TENTATIVE = "|cffffa500TENTATIVE|r", ABSENCE = "|cffaaaaaaABSENCE|r"
}

local origLower = string.lower
string.lower = function(s)
    if type(s) ~= "string" then return "" end
    return origLower(s)
end

local function Trim(s)
    if type(s) ~= "string" then return "" end
    return (string.gsub(s, "^%s*(.-)%s*$", "%1"))
end

local function NormalizeName(name)
    if type(name) ~= "string" then return "" end
    name = Trim(name)
    name = string.gsub(name, "%-.*$", "")
    if name == "" then return "" end
    return string.upper(string.sub(name, 1, 1) or "") .. string.lower(string.sub(name, 2) or "")
end

local function SafeLower(s)
    if type(s) ~= "string" then return "" end
    return string.lower(s)
end

local function GetRaidRosterMap()
    local map = {}
    local num = (GetNumGroupMembers and IsInRaid and IsInRaid() and GetNumGroupMembers()) or (GetNumRaidMembers and GetNumRaidMembers()) or 0
    if num > 0 then
        for rIdx = 1, num do
            local name, rank, subgroup, level, classLoc, fileName, zone, online = GetRaidRosterInfo(rIdx)
            if name then
                local clean = NormalizeName(name)
                map[string.lower(clean)] = { name = clean, class = string.upper(fileName or "UNKNOWN"), online = online, group = subgroup or 1 }
            end
        end
    else
        local myName = NormalizeName(UnitName("player"))
        local _, myClass = UnitClass("player")
        map[string.lower(myName)] = { name = myName, class = string.upper(myClass or "UNKNOWN"), online = true, group = 1 }
        local pNum = (GetNumGroupMembers and not (IsInRaid and IsInRaid()) and (GetNumGroupMembers() - 1)) or (GetNumPartyMembers and GetNumPartyMembers()) or 0
        for pIdx = 1, pNum do
            local u = "party" .. pIdx
            if UnitExists(u) then
                local n = NormalizeName(UnitName(u))
                local _, c = UnitClass(u)
                map[string.lower(n)] = { name = n, class = string.upper(c or "UNKNOWN"), online = UnitIsConnected(u), group = 1 }
            end
        end
    end
    return map
end

local function GetGuildClassMap()
    local gMap = {}
    if IsInGuild and IsInGuild() and GetNumGuildMembers then
        for gIdx = 1, GetNumGuildMembers() do
            local name, _, _, _, _, _, _, _, _, _, classFile = GetGuildRosterInfo(gIdx)
            if name and classFile then
                gMap[string.lower(NormalizeName(name))] = string.upper(classFile)
            end
        end
    end
    return gMap
end

local function DetectClassFromText(txt)
    if type(txt) ~= "string" or txt == "" then return nil end
    local l = string.lower(txt)
    if string.find(l, "warrior") or string.find(l, "protection") or string.find(l, "fury") or string.find(l, "arms") then return "WARRIOR" end
    if string.find(l, "paladin") or string.find(l, "retribution") then return "PALADIN" end
    if string.find(l, "hunter") or string.find(l, "beast") or string.find(l, "marksmanship") or string.find(l, "survival") then return "HUNTER" end
    if string.find(l, "rogue") or string.find(l, "combat") or string.find(l, "assassination") or string.find(l, "subtlety") then return "ROGUE" end
    if string.find(l, "priest") or string.find(l, "shadow") or string.find(l, "discipline") then return "PRIEST" end
    if string.find(l, "shaman") or string.find(l, "elemental") or string.find(l, "enhancement") then return "SHAMAN" end
    if string.find(l, "mage") or string.find(l, "frost") or string.find(l, "fire") or string.find(l, "arcane") then return "MAGE" end
    if string.find(l, "warlock") or string.find(l, "affliction") or string.find(l, "demonology") or string.find(l, "destruction") then return "WARLOCK" end
    if string.find(l, "druid") or string.find(l, "feral") or string.find(l, "balance") or string.find(l, "guardian") then return "DRUID" end
    return nil
end
local function AddParsedPlayer(rawToken, role, classHint, rosterMap, guildMap, signups)
    if not rawToken then return end
    local s = Trim(rawToken)
    s = string.gsub(s, ":[%w_]+:", " ")
    s = string.gsub(s, "<[^>]+>", " ")
    s = string.gsub(s, "^%d+[%.%)%-:%s]*", "")
    s = string.gsub(s, "%-.*$", "")
    s = Trim(s)

    local _, _, nameMatch = string.find(s, "^([%a\128-\255]+)")
    if not nameMatch or string.len(nameMatch) < 1 then return end

    local lowWord = SafeLower(nameMatch)
    if lowWord == "signups" or lowWord == "signed" or lowWord == "created" or lowWord == "leader"
        or lowWord == "date" or lowWord == "time" or lowWord == "raid" or lowWord == "molten"
        or lowWord == "onyxia" or lowWord == "tanks" or lowWord == "healers" or lowWord == "ranged"
        or lowWord == "melee" or lowWord == "web" or lowWord == "view" then
        return
    end

    local pName = NormalizeName(nameMatch)
    local rInfo = rosterMap[SafeLower(pName)]
    local cls = (rInfo and rInfo.class) or classHint or guildMap[SafeLower(pName)] or "UNKNOWN"

    local finalRole = role
    if finalRole == "DPS" and (cls == "PRIEST" or cls == "PALADIN" or cls == "SHAMAN" or cls == "DRUID") then
        if classHint == "PRIEST" then
            finalRole = "HEALER"
        end
    end

    signups[SafeLower(pName)] = { name = pName, role = finalRole, class = cls }
end

local function ParseSingleLine(l, state, rosterMap, guildMap, signups)
    local cleanLine = string.gsub(l, ":[%w_]+:", " ")
    cleanLine = string.gsub(cleanLine, "<[^>]+>", " ")
    cleanLine = Trim(cleanLine)
    if cleanLine == "" then return end

    local lower = SafeLower(cleanLine)

    if string.find(lower, "^late%s*%(") or string.find(lower, "^late%s*:") then
        state.role = "LATE"
        state.cls = nil
        local _, _, rest = string.find(cleanLine, ":%s*(.+)$")
        if rest then
            for part in gfind(rest .. ",", "([^,]*),") do
                AddParsedPlayer(part, "LATE", nil, rosterMap, guildMap, signups)
            end
        end
        return
    elseif string.find(lower, "^tentative%s*%(") or string.find(lower, "^tentative%s*:") then
        state.role = "TENTATIVE"
        state.cls = nil
        local _, _, rest = string.find(cleanLine, ":%s*(.+)$")
        if rest then
            for part in gfind(rest .. ",", "([^,]*),") do
                AddParsedPlayer(part, "TENTATIVE", nil, rosterMap, guildMap, signups)
            end
        end
        return
    elseif string.find(lower, "^absence%s*%(") or string.find(lower, "^absence%s*:") or string.find(lower, "^absent%s*%(") then
        state.role = "ABSENCE"
        state.cls = nil
        local _, _, rest = string.find(cleanLine, ":%s*(.+)$")
        if rest then
            for part in gfind(rest .. ",", "([^,]*),") do
                AddParsedPlayer(part, "ABSENCE", nil, rosterMap, guildMap, signups)
            end
        end
        return
    end

    if string.find(lower, "^tank%s*%(") or string.find(lower, "^tanks%s*%(") or lower == "tank" then
        state.role = "TANK"; state.cls = nil; return
    elseif string.find(lower, "^healer%s*%(") or string.find(lower, "^healers%s*%(") or lower == "healer" then
        state.role = "HEALER"; state.cls = nil; return
    elseif string.find(lower, "^dps%s*%(") or string.find(lower, "^melee%s*%(") or string.find(lower, "^ranged%s*%(") then
        state.role = "DPS"; state.cls = nil; return
    end

    local detCls = DetectClassFromText(lower)
    if detCls and string.find(lower, "^%a+%s*%(") then
        state.cls = detCls
        if state.role ~= "LATE" and state.role ~= "TENTATIVE" and state.role ~= "ABSENCE" then
            if string.find(lower, "protection") then state.role = "TANK"
            elseif string.find(lower, "holy") or string.find(lower, "restoration") or string.find(lower, "discipline") then state.role = "HEALER"
            else state.role = "DPS" end
        end
        return
    end

    if string.find(cleanLine, ",") then
        for part in gfind(cleanLine .. ",", "([^,]*),") do
            AddParsedPlayer(part, state.role, state.cls, rosterMap, guildMap, signups)
        end
    else
        AddParsedPlayer(cleanLine, state.role, state.cls, rosterMap, guildMap, signups)
    end
end

local function ExtractJsonField(block, key)
    if type(block) ~= "string" or type(key) ~= "string" then return nil end
    local searchKey = '"' .. key .. '"'
    local kStart, kEnd = string.find(block, searchKey, 1)
    if not kStart or not kEnd then return nil end
    local rest = string.sub(block, kEnd + 1)
    local cPos = string.find(rest, ":", 1)
    if not cPos then return nil end
    local afterColon = string.sub(rest, cPos + 1)
    local q1 = string.find(afterColon, '"', 1)
    if not q1 then return nil end
    local afterQ1 = string.sub(afterColon, q1 + 1)
    local q2 = string.find(afterQ1, '"', 1)
    if not q2 then return nil end
    return string.sub(afterQ1, 1, q2 - 1)
end

local function ParseRaidHelperJSON(raw, rosterMap, guildMap, signups)
    if type(raw) ~= "string" then return end
    local searchArea = raw
    local sStart = string.find(raw, '"signUps"', 1)
    local sEnd = string.find(raw, '"classes"', 1)
    if sStart then
        if sEnd and sEnd > sStart then
            searchArea = string.sub(raw, sStart, sEnd - 1)
        else
            searchArea = string.sub(raw, sStart)
        end
    end

    local pos = 1
    local len = string.len(searchArea)
    while pos <= len do
        local objStart = string.find(searchArea, "%{", pos)
        if not objStart then break end
        local objEnd = string.find(searchArea, "%}", objStart + 1)
        if not objEnd then break end
        pos = objEnd + 1

        local block = string.sub(searchArea, objStart + 1, objEnd - 1)
        local jName = ExtractJsonField(block, "name")
        if type(jName) == "string" and jName ~= "" then
            local jClass = ExtractJsonField(block, "className") or ExtractJsonField(block, "class") or ""
            local jSpec = ExtractJsonField(block, "specName") or ExtractJsonField(block, "spec") or ""
            local jRole = ExtractJsonField(block, "roleName") or ExtractJsonField(block, "role") or ""
            local jStatus = ExtractJsonField(block, "status") or ""

            local cleanName = Trim(string.gsub(jName, "%-.*$", ""))
            cleanName = string.gsub(cleanName, "^%d+%s*", "")
            cleanName = NormalizeName(cleanName)
            local keyName = SafeLower(cleanName)

            if keyName ~= "" then
                local role = "DPS"
                local lowCombo = SafeLower(jRole) .. " " .. SafeLower(jStatus) .. " " .. SafeLower(jClass) .. " " .. SafeLower(jSpec)
                if string.find(lowCombo, "late", 1) then role = "LATE"
                elseif string.find(lowCombo, "tentative", 1) then role = "TENTATIVE"
                elseif string.find(lowCombo, "absence", 1) or string.find(lowCombo, "absent", 1) then role = "ABSENCE"
                elseif string.find(lowCombo, "bench", 1) then role = "TENTATIVE"
                elseif string.find(lowCombo, "tank", 1) or string.find(lowCombo, "protection", 1) or string.find(lowCombo, "guardian", 1) then role = "TANK"
                elseif string.find(lowCombo, "heal", 1) or string.find(lowCombo, "holy", 1) or string.find(lowCombo, "restoration", 1) or string.find(lowCombo, "discipline", 1) then role = "HEALER"
                end

                local rInfo = rosterMap[keyName]
                local cls = DetectClassFromText(jClass)
                    or DetectClassFromText(jSpec)
                    or (rInfo and rInfo.class)
                    or guildMap[keyName]
                    or (role == "TANK" and "WARRIOR")
                    or "UNKNOWN"

                signups[keyName] = { name = cleanName, role = role, class = cls }
            end
        end
    end
end

function ORT:ParseRaidHelperText(raw)
    local signups = {}
    if not raw or Trim(raw) == "" then return signups end
    if C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() elseif GuildRoster then GuildRoster() end
    local rosterMap = GetRaidRosterMap()
    local guildMap = GetGuildClassMap()

    if string.find(raw, '"signUps"', 1) or string.find(raw, '"cClassName"', 1) then
        ParseRaidHelperJSON(raw, rosterMap, guildMap, signups)
        return signups
    end

    local state = { role = "DPS", cls = nil }
    raw = string.gsub(raw, "\r\n", "\n")
    raw = string.gsub(raw, "\r", "\n")
    local pos = 1
    local len = string.len(raw)
    while pos <= len do
        local nl = string.find(raw, "\n", pos, true)
        local line
        if nl then
            line = string.sub(raw, pos, nl - 1)
            pos = nl + 1
        else
            line = string.sub(raw, pos)
            pos = len + 1
        end
        local trimmed = Trim(line)
        if trimmed ~= "" then
            ParseSingleLine(trimmed, state, rosterMap, guildMap, signups)
        end
    end
    return signups
end
local function IsPlayerAuthorized(targetName)
    local myName = NormalizeName(UnitName("player"))
    local checkName = targetName and NormalizeName(targetName) or myName
    if checkName == "" then return false end

    if IsInGuild and IsInGuild() and GetNumGuildMembers then
        local total = GetNumGuildMembers()
        for i = 1, total do
            local name, rankName, rankIndex = GetGuildRosterInfo(i)
            if name and NormalizeName(name) == checkName then
                local rLow = SafeLower(rankName or "")
                if (rankIndex ~= nil and rankIndex <= 2)
                    or string.find(rLow, "officer")
                    or string.find(rLow, "master")
                    or string.find(rLow, "leader") then
                    return true
                end
                break
            end
        end
    end

    local numRaid = (GetNumGroupMembers and IsInRaid and IsInRaid() and GetNumGroupMembers()) or (GetNumRaidMembers and GetNumRaidMembers()) or 0
    if numRaid > 0 then
        for i = 1, numRaid do
            local name, rank = GetRaidRosterInfo(i)
            if name and NormalizeName(name) == checkName then
                if rank and rank >= 1 then
                    return true
                end
                break
            end
        end
    end

    if checkName == myName and not (IsInGuild and IsInGuild()) and numRaid == 0 then
        return true
    end

    return false
end

local syncBuffer = {}
local lastSyncSentTime = 0
local hasRequestedInitialSync = false

local function SendSyncRaw(msg, channel)
    if C_ChatInfo and C_ChatInfo.SendAddonMessage then
        C_ChatInfo.SendAddonMessage("ORT_SYNC", msg, channel)
    elseif SendAddonMessage then
        SendAddonMessage("ORT_SYNC", msg, channel)
    end
end

local function BroadcastAddonMsg(msg)
    local numRaid = (GetNumGroupMembers and IsInRaid and IsInRaid() and GetNumGroupMembers()) or (GetNumRaidMembers and GetNumRaidMembers()) or 0
    if numRaid > 0 then
        SendSyncRaw(msg, "RAID")
    else
        local numParty = (GetNumGroupMembers and not (IsInRaid and IsInRaid()) and (GetNumGroupMembers() - 1)) or (GetNumPartyMembers and GetNumPartyMembers()) or 0
        if numParty > 0 then
            SendSyncRaw(msg, "PARTY")
        end
    end
end

function ORT:BroadcastFlagChange(playerName, isBanned, isNoShow, isLateNoNotice)
    if not IsPlayerAuthorized() then return end
    local sender = NormalizeName(UnitName("player"))
    local cleanTarget = NormalizeName(playerName)
    local flags = (isBanned and "1" or "0") .. (isNoShow and "1" or "0") .. (isLateNoNotice and "1" or "0")
    BroadcastAddonMsg(string.format("FLAG~%s~%s~%s", sender, cleanTarget, flags))
end

function ORT:BroadcastSignups()
    if not IsPlayerAuthorized() then return end
    local sender = NormalizeName(UnitName("player"))
    local ts = date("%H:%M")
    local epoch = time()
    OfficerRaidToolDB.lastImportBy = sender
    OfficerRaidToolDB.lastImportAt = ts
    OfficerRaidToolDB.lastImportEpoch = epoch
    lastSyncSentTime = GetTime and GetTime() or 0

    local entries = {}
    for _, su in pairs(OfficerRaidToolDB.signups or {}) do
        local flags = (su.noShow and "1" or "0") .. (su.lateNoNotice and "1" or "0")
        table.insert(entries, (su.name or "") .. ":" .. (su.role or "DPS") .. ":" .. (su.class or "UNKNOWN") .. ":" .. flags)
    end

    if table.getn(entries) == 0 then
        OfficerRaidToolDB.lastActionType = "CLEAR"
        BroadcastAddonMsg("CLEAR~" .. sender .. "~" .. ts .. "~" .. epoch)
        return
    end

    OfficerRaidToolDB.lastActionType = "IMPORT"
    local chunks = {}
    local cur = ""
    for _, item in ipairs(entries) do
        if string.len(cur) + string.len(item) + 1 > 200 then
            table.insert(chunks, cur)
            cur = item
        else
            cur = (cur == "" and item) or (cur .. ";" .. item)
        end
    end
    if cur ~= "" then table.insert(chunks, cur) end

    local total = table.getn(chunks)
    for idx, chunkData in ipairs(chunks) do
        local header = string.format("DATA~%s~%s~%d~%d~%d~", sender, ts, epoch, idx, total)
        BroadcastAddonMsg(header .. chunkData)
    end
end

function ORT:BroadcastLootBanned()
    if not IsPlayerAuthorized() then return end
    local sender = NormalizeName(UnitName("player"))
    local ts = date("%H:%M")
    local epoch = time()
    OfficerRaidToolDB.lastBanEpoch = epoch

    local names = {}
    for k, val in pairs(OfficerRaidToolDB.lootBanned or {}) do
        if val then
            table.insert(names, NormalizeName(k))
        end
    end
    table.sort(names)
    local payload = table.concat(names, ";")
    BroadcastAddonMsg(string.format("BAN~%s~%s~%d~%s", sender, ts, epoch, payload))
end

function ORT:RequestSync()
    BroadcastAddonMsg("REQ~" .. tostring(OfficerRaidToolDB.lastImportEpoch or 0) .. "~" .. tostring(OfficerRaidToolDB.lastBanEpoch or 0))
end
local function HandleSyncMessage(prefix, msg, dist, sender)
    if prefix ~= "ORT_SYNC" or type(msg) ~= "string" then return end
    if dist ~= "RAID" and dist ~= "PARTY" then return end
    local myName = NormalizeName(UnitName("player"))
    local cleanSender = NormalizeName(sender)
    if cleanSender == "" or cleanSender == myName then return end

    local rosterMap = GetRaidRosterMap()
    if not rosterMap[SafeLower(cleanSender)] then return end

    if string.sub(msg, 1, 4) == "REQ~" then
        if not IsPlayerAuthorized() then return end
        local now = GetTime and GetTime() or 0
        if (now - lastSyncSentTime) < 12 then return end

        local rest = string.sub(msg, 5)
        local p1 = string.find(rest, "~", 1)
        local theirImpEp = tonumber(p1 and string.sub(rest, 1, p1 - 1) or rest) or 0
        local theirBanEp = tonumber(p1 and string.sub(rest, p1 + 1) or "0") or 0

        local myImpEp = tonumber(OfficerRaidToolDB.lastImportEpoch) or 0
        local myBanEp = tonumber(OfficerRaidToolDB.lastBanEpoch) or 0

        if myImpEp > theirImpEp and OfficerRaidToolDB.lastImportBy then
            ORT:BroadcastSignups()
        end
        if myBanEp > theirBanEp then
            lastSyncSentTime = now
            ORT:BroadcastLootBanned()
        end
        return
    end

    if not IsPlayerAuthorized(cleanSender) then
        return
    end

    if string.sub(msg, 1, 5) == "FLAG~" then
        local rest = string.sub(msg, 6)
        local p1 = string.find(rest, "~", 1)
        local p2 = p1 and string.find(rest, "~", p1 + 1)
        if p1 and p2 then
            local targetName = NormalizeName(string.sub(rest, p1 + 1, p2 - 1))
            local fl = string.sub(rest, p2 + 1)
            local pKey = SafeLower(targetName)
            if pKey ~= "" then
                OfficerRaidToolDB.lootBanned = OfficerRaidToolDB.lootBanned or {}
                if string.sub(fl, 1, 1) == "1" then
                    OfficerRaidToolDB.lootBanned[pKey] = targetName
                else
                    OfficerRaidToolDB.lootBanned[pKey] = nil
                end
                local su = OfficerRaidToolDB.signups and OfficerRaidToolDB.signups[pKey]
                if su then
                    su.noShow = (string.sub(fl, 2, 2) == "1")
                    su.lateNoNotice = (string.sub(fl, 3, 3) == "1")
                end
                ORT:RefreshUI()
            end
        end
        return
    end

    if string.sub(msg, 1, 4) == "BAN~" then
        local rest = string.sub(msg, 5)
        local p1 = string.find(rest, "~", 1)
        local p2 = p1 and string.find(rest, "~", p1 + 1)
        local p3 = p2 and string.find(rest, "~", p2 + 1)
        if p1 and p2 and p3 then
            local banBy = string.sub(rest, 1, p1 - 1)
            local banAt = string.sub(rest, p1 + 1, p2 - 1)
            local banEp = tonumber(string.sub(rest, p2 + 1, p3 - 1)) or time()
            local payload = string.sub(rest, p3 + 1)
            local myBanEp = tonumber(OfficerRaidToolDB.lastBanEpoch) or 0
            if banEp > myBanEp then
                local newBanned = {}
                if payload ~= "" then
                    for item in gfind(payload .. ";", "([^;]+);") do
                        local clean = NormalizeName(item)
                        if clean ~= "" then
                            newBanned[SafeLower(clean)] = clean
                        end
                    end
                end
                OfficerRaidToolDB.lootBanned = newBanned
                OfficerRaidToolDB.lastBanEpoch = banEp
                DEFAULT_CHAT_FRAME:AddMessage(string.format("|cffff5252[OfficerRaidTool]|r Loot Banned list updated by |cffffd100%s|r (%s).", banBy, banAt))
                ORT:RefreshUI()
            end
        end
        return
    end

    if string.sub(msg, 1, 6) == "CLEAR~" then
        local rest = string.sub(msg, 7)
        local p1 = string.find(rest, "~", 1)
        local p2 = p1 and string.find(rest, "~", p1 + 1)
        if p1 and p2 then
            local impBy = string.sub(rest, 1, p1 - 1)
            local impAt = string.sub(rest, p1 + 1, p2 - 1)
            local impEp = tonumber(string.sub(rest, p2 + 1)) or time()
            local myImpEp = tonumber(OfficerRaidToolDB.lastImportEpoch) or 0
            if impEp > myImpEp then
                OfficerRaidToolDB.signups = {}
                OfficerRaidToolDB.lastActionType = "CLEAR"
                OfficerRaidToolDB.lastImportBy = impBy
                OfficerRaidToolDB.lastImportAt = impAt
                OfficerRaidToolDB.lastImportEpoch = impEp
                DEFAULT_CHAT_FRAME:AddMessage(string.format("|cffff5252[OfficerRaidTool]|r Signups CLEARED by |cffffd100%s|r at %s!", impBy, impAt))
                ORT:RefreshUI()
            end
        end
        return
    end

    if string.sub(msg, 1, 5) == "DATA~" then
        local parts = {}
        local startPos = 6
        for i = 1, 5 do
            local barPos = string.find(msg, "~", startPos)
            if not barPos then return end
            parts[i] = string.sub(msg, startPos, barPos - 1)
            startPos = barPos + 1
        end
        local payload = string.sub(msg, startPos)
        local impBy = parts[1]
        local impAt = parts[2]
        local impEp = tonumber(parts[3]) or time()
        local idx = tonumber(parts[4]) or 1
        local total = tonumber(parts[5]) or 1

        local myImpEp = tonumber(OfficerRaidToolDB.lastImportEpoch) or 0
        if impEp <= myImpEp then return end

        local bufKey = impBy .. "_" .. tostring(impEp)
        syncBuffer[bufKey] = syncBuffer[bufKey] or { count = 0, chunks = {} }
        if not syncBuffer[bufKey].chunks[idx] then
            syncBuffer[bufKey].chunks[idx] = payload
            syncBuffer[bufKey].count = syncBuffer[bufKey].count + 1
        end

        if syncBuffer[bufKey].count >= total then
            local fullPayload = table.concat(syncBuffer[bufKey].chunks, ";")
            syncBuffer[bufKey] = nil
            local newSignups = {}
            for entry in gfind(fullPayload .. ";", "([^;]+);") do
                local c1 = string.find(entry, ":", 1)
                local c2 = c1 and string.find(entry, ":", c1 + 1)
                if c1 and c2 then
                    local pName = NormalizeName(string.sub(entry, 1, c1 - 1))
                    local pRole = string.sub(entry, c1 + 1, c2 - 1)
                    local restPart = string.sub(entry, c2 + 1)
                    local c3 = string.find(restPart, ":", 1)
                    local pClass = restPart
                    local fNoShow, fLateNN = false, false
                    if c3 then
                        pClass = string.sub(restPart, 1, c3 - 1)
                        local fl = string.sub(restPart, c3 + 1)
                        fNoShow = (string.sub(fl, 1, 1) == "1")
                        fLateNN = (string.sub(fl, 2, 2) == "1")
                    end
                    if pName ~= "" then
                        newSignups[SafeLower(pName)] = {
                            name = pName,
                            role = pRole,
                            class = pClass,
                            noShow = fNoShow,
                            lateNoNotice = fLateNN
                        }
                    end
                end
            end
            OfficerRaidToolDB.signups = newSignups
            OfficerRaidToolDB.lastActionType = "IMPORT"
            OfficerRaidToolDB.lastImportBy = impBy
            OfficerRaidToolDB.lastImportAt = impAt
            OfficerRaidToolDB.lastImportEpoch = impEp
            DEFAULT_CHAT_FRAME:AddMessage(string.format("|cff00ff00[OfficerRaidTool]|r Synced signups from |cffffd100%s|r (%s).", impBy, impAt))
            ORT:RefreshUI()
        end
    end
end

local function SortByClassAndName(a, b)
    local ca = CLASS_ORDER_MAP[a.class] or 99
    local cb = CLASS_ORDER_MAP[b.class] or 99
    if ca ~= cb then return ca < cb end
    return (a.name or "") < (b.name or "")
end

local RAID_DEFS = {
    { key = "raidMC",   tag = "MC",   name = "Molten Core",        label = "Molten Core", row = 1, col = 1 },
    { key = "raidOny",  tag = "ONY",  name = "Onyxia's Lair",      label = "Onyxia's Lair", row = 1, col = 2 },
    { key = "raidBWL",  tag = "BWL",  name = "Blackwing Lair",     label = "BWL",         row = 1, col = 3 },
    { key = "raidZG",   tag = "ZG",   name = "Zul'Gurub",          label = "ZG",          row = 1, col = 4 },
    { key = "raidAQ20", tag = "AQ20", name = "Ruins of Ahn'Qiraj", label = "AQ 20",       row = 2, col = 1 },
    { key = "raidAQ40", tag = "AQ40", name = "Temple of Ahn'Qiraj",label = "AQ 40",       row = 2, col = 2 },
    { key = "raidNaxx", tag = "NAXX", name = "Naxxramas",          label = "Naxx",        row = 2, col = 3 },
}

function ORT:GetRaidTag()
    local tags = {}
    for _, rd in ipairs(RAID_DEFS) do
        if OfficerRaidToolDB[rd.key] then table.insert(tags, rd.tag) end
    end
    if table.getn(tags) == 0 then return "NONE" end
    return table.concat(tags, "_")
end

function ORT:GetRaidFullNames()
    local names = {}
    for _, rd in ipairs(RAID_DEFS) do
        if OfficerRaidToolDB[rd.key] then table.insert(names, rd.name) end
    end
    if table.getn(names) == 0 then return "No Raid Selected" end
    return table.concat(names, " + ")
end

function ORT:RecordAttendance()
    local tag = self:GetRaidTag()
    if tag == "NONE" then
        DEFAULT_CHAT_FRAME:AddMessage("|cffff5252[OfficerRaidTool]|r Please check at least one raid!")
        return
    end

    local ts = date("%Y-%m-%d_%H-%M")
    local displayTime = date("%Y-%m-%d %H:%M:%S")
    local fileName = tag .. "_" .. ts .. ".txt"

    local rosterMap = GetRaidRosterMap()
    local signups = OfficerRaidToolDB.signups or {}
    local bannedMap = OfficerRaidToolDB.lootBanned or {}
    local onTime, lateList, unsignedPresent, absentList = {}, {}, {}, {}

    for k, r in pairs(rosterMap) do
        local su = signups[k]
        if bannedMap[k] then
            r.banReason = "LOOT BANNED"
            table.insert(unsignedPresent, r)
        elseif su then
            if su.role == "LATE" then
                table.insert(lateList, r)
            else
                table.insert(onTime, r)
            end
        else
            table.insert(unsignedPresent, r)
        end
    end

    for k, su in pairs(signups) do
        if not rosterMap[k] then
            table.insert(absentList, su)
        end
    end
    table.sort(onTime, SortByClassAndName)
    table.sort(lateList, SortByClassAndName)
    table.sort(unsignedPresent, SortByClassAndName)
    table.sort(absentList, SortByClassAndName)

    local lines = {}
    table.insert(lines, "==========================================")
    table.insert(lines, "RAID ATTENDANCE: " .. self:GetRaidFullNames())
    table.insert(lines, "TIMESTAMP: " .. displayTime)
    table.insert(lines, "FILE NAME: " .. fileName)
    table.insert(lines, "==========================================")
    table.insert(lines, "")

    table.insert(lines, string.format("(ON TIME - SIGNED UP) (%d):", table.getn(onTime)))
    for _, item in ipairs(onTime) do
        local st = signups[string.lower(item.name)].role
        table.insert(lines, string.format("  - %s (%s) (%s)", item.name, item.class, st))
    end
    table.insert(lines, "")

    table.insert(lines, string.format("(LATE - SIGNED UP AS LATE) (%d):", table.getn(lateList)))
    for _, item in ipairs(lateList) do
        table.insert(lines, string.format("  - %s (%s)", item.name, item.class))
    end
    table.insert(lines, "")

    table.insert(lines, string.format("(PRESENT - NOT SIGNED UP / NO LOOT) (%d):", table.getn(unsignedPresent)))
    for _, item in ipairs(unsignedPresent) do
        local reason = item.banReason and (" [" .. item.banReason .. "]") or ""
        table.insert(lines, string.format("  - %s (%s)%s", item.name, item.class, reason))
    end
    table.insert(lines, "")

    table.insert(lines, string.format("(NOT IN RAID / ABSENT) (%d):", table.getn(absentList)))
    for _, item in ipairs(absentList) do
        local nsTag = item.noShow and " [NO SHOW]" or ""
        table.insert(lines, string.format("  - %s (%s) (Signup: %s)%s", item.name, item.class, item.role, nsTag))
    end
    table.insert(lines, "")

    local noShowList, lateNoNoticeList = {}, {}
    for _, su in pairs(signups) do
        if su.noShow then table.insert(noShowList, su) end
        if su.lateNoNotice then table.insert(lateNoNoticeList, su) end
    end
    table.sort(noShowList, SortByClassAndName)
    table.sort(lateNoNoticeList, SortByClassAndName)

    table.insert(lines, string.format("(NOT SHOW UP) (%d):", table.getn(noShowList)))
    for _, item in ipairs(noShowList) do
        table.insert(lines, string.format("  - %s (%s)", item.name, item.class))
    end
    table.insert(lines, "")

    table.insert(lines, string.format("(LATE WITHOUT NOTICE) (%d):", table.getn(lateNoNoticeList)))
    for _, item in ipairs(lateNoNoticeList) do
        table.insert(lines, string.format("  - %s (%s)", item.name, item.class))
    end

    local fullText = table.concat(lines, "\n")

    OfficerRaidToolDB.exports = OfficerRaidToolDB.exports or {}
    OfficerRaidToolDB.exports[fileName] = fullText
    OfficerRaidToolDB.lastExportFile = fileName

    if type(WriteCustomFile) == "function" then
        WriteCustomFile(fileName, fullText)
        DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00[OfficerRaidTool]|r Attendance saved to |cffffd100CustomData\\" .. fileName .. "|r!")
    elseif type(ExportFile) == "function" then
        ExportFile(fileName, fullText)
        DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00[OfficerRaidTool]|r Attendance saved: |cffffd100" .. fileName .. "|r!")
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00[OfficerRaidTool]|r Attendance saved: |cffffd100" .. fileName .. "|r!")
    end
end
local mainFrame, lootPage, signupPage, textModal, textModalEdit, textModalTitle
local tabLoot, tabSignup
local activeTab = 1
local rowPool = {}

local function CreateTinyFlagCheckbox(parent, tagText, r, g, b, tooltipTitle)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetWidth(18)
    cb:SetHeight(18)

    local lbl = cb:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    lbl:SetPoint("RIGHT", cb, "LEFT", 1, 0)
    lbl:SetText(tagText)
    lbl:SetTextColor(r, g, b)
    cb.lbl = lbl

    cb:SetScript("OnEnter", function()
        GameTooltip:SetOwner(cb, "ANCHOR_RIGHT")
        GameTooltip:SetText(tooltipTitle, r, g, b)
        GameTooltip:Show()
    end)
    cb:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    return cb
end

local function AcquireRow(parent, idx)
    local key = tostring(parent) .. "_" .. idx
    if rowPool[key] then return rowPool[key] end

    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(18)

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetWidth(15)
    icon:SetHeight(15)
    icon:SetPoint("LEFT", f, "LEFT", 2, 0)
    icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
    f.icon = icon

    local txt = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    txt:SetPoint("LEFT", icon, "RIGHT", 5, 0)
    txt:SetJustifyH("LEFT")
    f.txt = txt

    local cbLW = CreateTinyFlagCheckbox(f, "LW", 1.0, 0.65, 0.0, "Late Without Notice")
    cbLW:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    f.cbLW = cbLW

    local cbNS = CreateTinyFlagCheckbox(f, "NS", 1.0, 0.32, 0.32, "Not Show Up")
    cbNS:SetPoint("RIGHT", cbLW.lbl, "LEFT", -3, 0)
    f.cbNS = cbNS

    local cbLB = CreateTinyFlagCheckbox(f, "LB", 0.85, 0.35, 0.95, "Loot Banned (persists across raids)")
    cbLB:SetPoint("RIGHT", cbNS.lbl, "LEFT", -3, 0)
    f.cbLB = cbLB

    rowPool[key] = f
    return f
end

local function RenderPlayerRow(parent, idx, yOffset, playerObj, extraTag, checkMode)
    local row = AcquireRow(parent, idx)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", parent, "TOPLEFT", 4, yOffset)
    row:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4, yOffset)

    local cls = playerObj.class or "UNKNOWN"
    local coords = CLASS_ICON_COORDS[cls]
    if coords then
        row.icon:SetTexture("Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes")
        row.icon:SetTexCoord(unpack(coords))
        row.icon:Show()
    else
        row.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.icon:Show()
    end

    local hex = CLASS_COLORS[cls] or CLASS_COLORS.UNKNOWN
    local label = "|c" .. hex .. (playerObj.name or "Unknown") .. "|r"
    if extraTag and extraTag ~= "" then
        label = label .. " " .. extraTag
    end
    row.txt:SetText(label)

    local canEdit = IsPlayerAuthorized()

    if checkMode == "FULL" then
        local pKey = SafeLower(playerObj.name)
        local bannedMap = OfficerRaidToolDB.lootBanned or {}
        row.cbLB:Show()
        row.cbNS:Show()
        row.cbLW:Show()
        row.cbNS:ClearAllPoints()
        row.cbNS:SetPoint("RIGHT", row.cbLW.lbl, "LEFT", -3, 0)
        row.cbLB:SetChecked(bannedMap[pKey] and true or false)
        row.cbNS:SetChecked(playerObj.noShow and true or false)
        row.cbLW:SetChecked(playerObj.lateNoNotice and true or false)

        if canEdit then row.cbLB:Enable(); row.cbNS:Enable(); row.cbLW:Enable()
        else row.cbLB:Disable(); row.cbNS:Disable(); row.cbLW:Disable() end

        row.cbLB:SetScript("OnClick", function()
            if not IsPlayerAuthorized() then return end
            OfficerRaidToolDB.lootBanned = OfficerRaidToolDB.lootBanned or {}
            local isChecked = (row.cbLB:GetChecked() == 1 or row.cbLB:GetChecked() == true)
            if isChecked then
                OfficerRaidToolDB.lootBanned[pKey] = NormalizeName(playerObj.name)
            else
                OfficerRaidToolDB.lootBanned[pKey] = nil
            end
            OfficerRaidToolDB.lastBanEpoch = time()
            local su = OfficerRaidToolDB.signups and OfficerRaidToolDB.signups[pKey]
            ORT:BroadcastFlagChange(playerObj.name, isChecked, su and su.noShow, su and su.lateNoNotice)
            ORT:RefreshUI()
        end)

        row.cbNS:SetScript("OnClick", function()
            if not IsPlayerAuthorized() then return end
            local su = OfficerRaidToolDB.signups and OfficerRaidToolDB.signups[pKey]
            if su then
                su.noShow = (row.cbNS:GetChecked() == 1 or row.cbNS:GetChecked() == true)
                local isBan = (OfficerRaidToolDB.lootBanned and OfficerRaidToolDB.lootBanned[pKey]) and true or false
                ORT:BroadcastFlagChange(playerObj.name, isBan, su.noShow, su.lateNoNotice)
                ORT:RefreshUI()
            end
        end)

        row.cbLW:SetScript("OnClick", function()
            if not IsPlayerAuthorized() then return end
            local su = OfficerRaidToolDB.signups and OfficerRaidToolDB.signups[pKey]
            if su then
                su.lateNoNotice = (row.cbLW:GetChecked() == 1 or row.cbLW:GetChecked() == true)
                local isBan = (OfficerRaidToolDB.lootBanned and OfficerRaidToolDB.lootBanned[pKey]) and true or false
                ORT:BroadcastFlagChange(playerObj.name, isBan, su.noShow, su.lateNoNotice)
                ORT:RefreshUI()
            end
        end)
    elseif checkMode == "LATE_ONLY" then
        local pKey = SafeLower(playerObj.name)
        row.cbLB:Hide()
        row.cbLW:Hide()
        row.cbNS:Show()
        row.cbNS:ClearAllPoints()
        row.cbNS:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        row.cbNS:SetChecked(playerObj.noShow and true or false)

        if canEdit then row.cbNS:Enable() else row.cbNS:Disable() end

        row.cbNS:SetScript("OnClick", function()
            if not IsPlayerAuthorized() then return end
            local su = OfficerRaidToolDB.signups and OfficerRaidToolDB.signups[pKey]
            if su then
                su.noShow = (row.cbNS:GetChecked() == 1 or row.cbNS:GetChecked() == true)
                local isBan = (OfficerRaidToolDB.lootBanned and OfficerRaidToolDB.lootBanned[pKey]) and true or false
                ORT:BroadcastFlagChange(playerObj.name, isBan, su.noShow, su.lateNoNotice)
                ORT:RefreshUI()
            end
        end)
    else
        row.cbLB:Hide()
        row.cbNS:Hide()
        row.cbLW:Hide()
    end

    row:Show()
    return yOffset - 19
end

local function HideUnusedRows(parent, fromIdx)
    local idx = fromIdx
    while true do
        local key = tostring(parent) .. "_" .. idx
        if not rowPool[key] then break end
        rowPool[key]:Hide()
        idx = idx + 1
    end
end

function ORT:RefreshUI()
    if not mainFrame or not mainFrame:IsVisible() then return end

    local rosterMap = GetRaidRosterMap()
    local signups = OfficerRaidToolDB.signups or {}

    for k, r in pairs(rosterMap) do
        if signups[k] and (not signups[k].class or signups[k].class == "UNKNOWN") then
            signups[k].class = r.class
        end
    end

    if lootPage and lootPage:IsVisible() then
        local bannedMap = OfficerRaidToolDB.lootBanned or {}
        local eligible, ineligible = {}, {}
        for k, r in pairs(rosterMap) do
            if bannedMap[k] then
                table.insert(ineligible, { name = r.name, class = r.class, tag = "|cffff5252(LOOT BANNED)|r" })
            elseif signups[k] then
                table.insert(eligible, { name = r.name, class = r.class, role = signups[k].role })
            else
                table.insert(ineligible, { name = r.name, class = r.class, tag = "|cff888888(No signup)|r" })
            end
        end
        table.sort(eligible, SortByClassAndName)
        table.sort(ineligible, SortByClassAndName)

        lootPage.noLootTitle:SetText(string.format("|cffff5252NO LOOT (%d)|r", table.getn(ineligible)))
        lootPage.yesLootTitle:SetText(string.format("|cff00ff00LOOT ELIGIBLE (%d)|r", table.getn(eligible)))

        local y1 = -4
        for idx, item in ipairs(ineligible) do
            y1 = RenderPlayerRow(lootPage.noLootChild, idx, y1, item, item.tag)
        end
        HideUnusedRows(lootPage.noLootChild, table.getn(ineligible) + 1)
        lootPage.noLootChild:SetHeight(math.max(20, -y1 + 10))
        lootPage.noLootSF:UpdateScrollChildRect()

        local y2 = -4
        for idx, item in ipairs(eligible) do
            local su = signups[SafeLower(item.name)]
            local tags = {}
            if item.role == "LATE" or item.role == "TENTATIVE" or item.role == "ABSENCE" then
                table.insert(tags, "|cffffd100(" .. item.role .. ")|r")
            end
            if su and su.lateNoNotice then
                table.insert(tags, "|cffffa500(LATE W/O NOTICE)|r")
            end
            y2 = RenderPlayerRow(lootPage.yesLootChild, idx, y2, item, table.concat(tags, " "))
        end
        HideUnusedRows(lootPage.yesLootChild, table.getn(eligible) + 1)
        lootPage.yesLootChild:SetHeight(math.max(20, -y2 + 10))
        lootPage.yesLootSF:UpdateScrollChildRect()
    end

    if signupPage and signupPage:IsVisible() then
        if signupPage.importBtn and signupPage.clearBtn then
            if IsPlayerAuthorized() then
                signupPage.importBtn:Enable()
                signupPage.clearBtn:Enable()
            else
                signupPage.importBtn:Disable()
                signupPage.clearBtn:Disable()
            end
        end
        if signupPage.syncInfoText then
            if OfficerRaidToolDB.lastImportBy and OfficerRaidToolDB.lastImportAt then
                if OfficerRaidToolDB.lastActionType == "CLEAR" then
                    signupPage.syncInfoText:SetText(string.format("|cffff5252Cleared by:|r |cffffd100%s|r |cffff5252at %s|r", OfficerRaidToolDB.lastImportBy, OfficerRaidToolDB.lastImportAt))
                else
                    signupPage.syncInfoText:SetText(string.format("|cffaaaaaaLast imported:|r |cff00ff00%s|r |cffaaaaaaat %s|r", OfficerRaidToolDB.lastImportBy, OfficerRaidToolDB.lastImportAt))
                end
            else
                signupPage.syncInfoText:SetText("|cff888888Not imported yet|r")
            end
        end
        local buckets = { TANK = {}, HEALER = {}, DPS = {}, LATE = {}, TENTATIVE = {}, ABSENCE = {} }
        for _, su in pairs(signups) do
            local b = buckets[su.role] or buckets.DPS
            table.insert(b, su)
        end
        for _, rName in ipairs(ROLE_ORDER) do
            table.sort(buckets[rName], SortByClassAndName)
        end

        local yL = -4
        local leftIdx = 1
        for _, rk in ipairs({ "TANK", "HEALER", "DPS" }) do
            local list = buckets[rk]
            local hdr = signupPage.leftHeaders[rk]
            hdr:ClearAllPoints()
            hdr:SetPoint("TOPLEFT", signupPage.leftChild, "TOPLEFT", 6, yL)
            hdr:SetText(string.format("%s (%d)", ROLE_LABELS[rk], table.getn(list)))
            hdr:Show()
            yL = yL - 18
            for _, item in ipairs(list) do
                local inRaidTag = rosterMap[string.lower(item.name)] and "|cff00ff00*|r" or ""
                yL = RenderPlayerRow(signupPage.leftChild, leftIdx, yL, item, inRaidTag, "FULL")
                leftIdx = leftIdx + 1
            end
            yL = yL - 6
        end
        HideUnusedRows(signupPage.leftChild, leftIdx)
        signupPage.leftChild:SetHeight(math.max(20, -yL + 10))
        signupPage.leftSF:UpdateScrollChildRect()

        local yR = -4
        local rightIdx = 1
        for _, rk in ipairs({ "LATE", "TENTATIVE", "ABSENCE" }) do
            local list = buckets[rk]
            local hdr = signupPage.rightHeaders[rk]
            hdr:ClearAllPoints()
            hdr:SetPoint("TOPLEFT", signupPage.rightChild, "TOPLEFT", 6, yR)
            hdr:SetText(string.format("%s (%d)", ROLE_LABELS[rk], table.getn(list)))
            hdr:Show()
            yR = yR - 18
            for _, item in ipairs(list) do
                local inRaidTag = rosterMap[string.lower(item.name)] and "|cff00ff00*|r" or ""
                local cMode = (rk == "LATE") and "LATE_ONLY" or nil
                yR = RenderPlayerRow(signupPage.rightChild, rightIdx, yR, item, inRaidTag, cMode)
                rightIdx = rightIdx + 1
            end
            yR = yR - 6
        end
        HideUnusedRows(signupPage.rightChild, rightIdx)
        signupPage.rightChild:SetHeight(math.max(20, -yR + 10))
        signupPage.rightSF:UpdateScrollChildRect()
    end
end
local function SelectTab(idx)
    activeTab = idx
    if PanelTemplates_SetTab then
        PanelTemplates_SetTab(mainFrame, idx)
    end
    if idx == 1 then
        lootPage:Show()
        signupPage:Hide()
    else
        lootPage:Hide()
        signupPage:Show()
    end
    ORT:RefreshUI()
end

local function CreateScrollArea(parent, w, h, x, y)
    local box = CreateFrame("Frame", nil, parent, BACKDROP_TEMPLATE)
    box:SetWidth(w)
    box:SetHeight(h)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    box:SetBackdrop({
        bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 }
    })
    box:SetBackdropColor(0.05, 0.05, 0.07, 0.85)
    box:SetBackdropBorderColor(0.4, 0.4, 0.45, 0.9)

    local sfName = "ORT_SF_" .. tostring(math.random(100000, 999999))
    local sf = CreateFrame("ScrollFrame", sfName, box, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", box, "TOPLEFT", 4, -4)
    sf:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -24, 4)

    local child = CreateFrame("Frame", nil, sf)
    child:SetWidth(w - 28)
    child:SetHeight(200)
    sf:SetScrollChild(child)
    return box, sf, child
end

function ORT:ShowTextModal(title, initialText, isImportMode)
    if not textModal then
        textModal = CreateFrame("Frame", "ORTTextModal", UIParent, BACKDROP_TEMPLATE)
        textModal:SetWidth(480)
        textModal:SetHeight(340)
        textModal:SetPoint("CENTER", UIParent, "CENTER", 0, 20)
        textModal:SetFrameStrata("FULLSCREEN_DIALOG")
        textModal:EnableMouse(true)
        textModal:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true, tileSize = 32, edgeSize = 24,
            insets = { left = 8, right = 8, top = 8, bottom = 8 }
        })

        textModalTitle = textModal:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        textModalTitle:SetPoint("TOP", textModal, "TOP", 0, -14)

        local closeX = CreateFrame("Button", nil, textModal, "UIPanelCloseButton")
        closeX:SetPoint("TOPRIGHT", textModal, "TOPRIGHT", -4, -4)

        local _, sf, child = CreateScrollArea(textModal, 444, 240, 18, -42)
        textModalEdit = CreateFrame("EditBox", nil, child)
        textModalEdit:SetWidth(410)
        textModalEdit:SetHeight(1600)
        textModalEdit:SetMultiLine(true)
        textModalEdit:SetAutoFocus(false)
        textModalEdit:SetFontObject(ChatFontNormal)
        textModalEdit:SetPoint("TOPLEFT", child, "TOPLEFT", 4, -4)
        textModalEdit:SetScript("OnEscapePressed", function() textModal:Hide() end)
        sf:SetScript("OnMouseDown", function() textModalEdit:SetFocus() end)

        local actionBtn = CreateFrame("Button", nil, textModal, "UIPanelButtonTemplate")
        actionBtn:SetWidth(130)
        actionBtn:SetHeight(24)
        actionBtn:SetPoint("BOTTOMLEFT", textModal, "BOTTOMLEFT", 20, 14)
        textModal.actionBtn = actionBtn

        local cancelBtn = CreateFrame("Button", nil, textModal, "UIPanelButtonTemplate")
        cancelBtn:SetWidth(100)
        cancelBtn:SetHeight(24)
        cancelBtn:SetPoint("BOTTOMRIGHT", textModal, "BOTTOMRIGHT", -20, 14)
        cancelBtn:SetText("Close")
        cancelBtn:SetScript("OnClick", function() textModal:Hide() end)
    end

    textModalTitle:SetText(title)
    textModalEdit:SetText(initialText or "")

    if isImportMode then
        textModal.actionBtn:SetText("Import Signups")
        textModal.actionBtn:SetScript("OnClick", function()
            if not IsPlayerAuthorized() then
                DEFAULT_CHAT_FRAME:AddMessage("|cffff5252[OfficerRaidTool]|r Only Officers / Raid Leaders can import signups!")
                return
            end
            local parsed = ORT:ParseRaidHelperText(textModalEdit:GetText())
            local count = 0
            for _ in pairs(parsed) do count = count + 1 end
            OfficerRaidToolDB.signups = parsed
            ORT:BroadcastSignups()
            DEFAULT_CHAT_FRAME:AddMessage(string.format("|cff00ff00[OfficerRaidTool]|r Imported and synced |cffffd100%d|r signed-up players!", count))
            textModal:Hide()
            ORT:RefreshUI()
        end)
    else
        textModal.actionBtn:SetText("Select All (Ctrl+C)")
        textModal.actionBtn:SetScript("OnClick", function()
            textModalEdit:SetFocus()
            textModalEdit:HighlightText()
        end)
    end

    textModal:Show()
    textModalEdit:SetFocus()
    if not isImportMode then
        textModalEdit:HighlightText()
    end
end
local function BuildMainUI()
    if mainFrame then return end

    mainFrame = CreateFrame("Frame", "OfficerRaidToolFrame", UIParent, BACKDROP_TEMPLATE)
    mainFrame:SetWidth(OfficerRaidToolDB.winW or 580)
    mainFrame:SetHeight(OfficerRaidToolDB.winH or 450)
    mainFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    mainFrame:SetMovable(true)
    mainFrame:SetResizable(true)
    if mainFrame.SetMinResize then
        mainFrame:SetMinResize(480, 340)
        mainFrame:SetMaxResize(1100, 850)
    elseif mainFrame.SetResizeBounds then
        mainFrame:SetResizeBounds(480, 340, 1100, 850)
    end
    mainFrame:EnableMouse(true)
    mainFrame:RegisterForDrag("LeftButton")
    mainFrame:SetScript("OnDragStart", function() mainFrame:StartMoving() end)
    mainFrame:SetScript("OnDragStop", function() mainFrame:StopMovingOrSizing() end)
    mainFrame:SetFrameStrata("DIALOG")
    mainFrame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true, tileSize = 32, edgeSize = 24,
        insets = { left = 8, right = 8, top = 8, bottom = 8 }
    })
    mainFrame:Hide()
    table.insert(UISpecialFrames, "OfficerRaidToolFrame")

    local title = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", mainFrame, "TOP", 0, -14)
    title:SetText("|cffffd100OfficerRaidTool|r")

    local closeBtn = CreateFrame("Button", nil, mainFrame, "UIPanelCloseButton")
    closeBtn:SetPoint("TOPRIGHT", mainFrame, "TOPRIGHT", -5, -5)

    mainFrame.numTabs = 2

    tabLoot = CreateFrame("Button", "OfficerRaidToolFrameTab1", mainFrame, "CharacterFrameTabButtonTemplate")
    tabLoot:SetID(1)
    tabLoot:SetText("Raid Loot Check")
    tabLoot:SetPoint("TOPLEFT", mainFrame, "BOTTOMLEFT", 12, 5)
    tabLoot:SetScript("OnClick", function() SelectTab(1) end)
    if PanelTemplates_TabResize then
        if ORT.IS_CLASSIC then
            PanelTemplates_TabResize(tabLoot, 0)
        else
            PanelTemplates_TabResize(0, tabLoot)
        end
    end

    tabSignup = CreateFrame("Button", "OfficerRaidToolFrameTab2", mainFrame, "CharacterFrameTabButtonTemplate")
    tabSignup:SetID(2)
    tabSignup:SetText("Raid Signups")
    tabSignup:SetPoint("LEFT", tabLoot, "RIGHT", -15, 0)
    tabSignup:SetScript("OnClick", function() SelectTab(2) end)
    if PanelTemplates_TabResize then
        if ORT.IS_CLASSIC then
            PanelTemplates_TabResize(tabSignup, 0)
        else
            PanelTemplates_TabResize(0, tabSignup)
        end
    end

    local syncBtn = CreateFrame("Button", nil, mainFrame, "UIPanelButtonTemplate")
    syncBtn:SetWidth(80)
    syncBtn:SetHeight(20)
    syncBtn:SetPoint("TOPLEFT", mainFrame, "TOPLEFT", 16, -12)
    syncBtn:SetText("Sync Now")
    syncBtn:SetScript("OnClick", function()
        ORT:RequestSync()
        DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00[OfficerRaidTool]|r Sync request sent to raid/party.")
    end)

    lootPage = CreateFrame("Frame", nil, mainFrame)
    lootPage:SetPoint("TOPLEFT", mainFrame, "TOPLEFT", 14, -38)
    lootPage:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", -14, 14)

    local colOffsets = { 6, 118, 224, 286 }
    local rowY = { -2, -24 }
    for _, rd in ipairs(RAID_DEFS) do
        local cbName = "ORT_Check_" .. rd.tag
        local cb = CreateFrame("CheckButton", cbName, lootPage, "UICheckButtonTemplate")
        cb:SetWidth(22)
        cb:SetHeight(22)
        cb:SetPoint("TOPLEFT", lootPage, "TOPLEFT", colOffsets[rd.col], rowY[rd.row])
        local txtObj = getglobal(cbName .. "Text")
        if txtObj then txtObj:SetText(rd.label) end
        cb:SetChecked(OfficerRaidToolDB[rd.key])
        local dbKey = rd.key
        cb:SetScript("OnClick", function()
            OfficerRaidToolDB[dbKey] = (cb:GetChecked() == 1 or cb:GetChecked() == true)
        end)
    end

    local recBtn = CreateFrame("Button", nil, lootPage, "UIPanelButtonTemplate")
    recBtn:SetWidth(140)
    recBtn:SetHeight(24)
    recBtn:SetPoint("TOPRIGHT", lootPage, "TOPRIGHT", -6, -8)
    recBtn:SetText("Record Attendance")
    recBtn:SetScript("OnClick", function() ORT:RecordAttendance() end)

    lootPage.noLootTitle = lootPage:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    lootPage.noLootTitle:SetPoint("TOPLEFT", lootPage, "TOPLEFT", 8, -54)

    lootPage.yesLootTitle = lootPage:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    lootPage.yesLootTitle:SetPoint("TOPLEFT", lootPage, "TOPLEFT", 282, -54)

    local box1, sf1, ch1 = CreateScrollArea(lootPage, 264, 315, 6, -72)
    lootPage.noLootBox = box1
    lootPage.noLootSF = sf1
    lootPage.noLootChild = ch1

    local box2, sf2, ch2 = CreateScrollArea(lootPage, 264, 315, 280, -72)
    lootPage.yesLootBox = box2
    lootPage.yesLootSF = sf2
    lootPage.yesLootChild = ch2

    signupPage = CreateFrame("Frame", nil, mainFrame)
    signupPage:SetPoint("TOPLEFT", mainFrame, "TOPLEFT", 14, -38)
    signupPage:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", -14, 14)
    signupPage:Hide()

    local impBtn = CreateFrame("Button", nil, signupPage, "UIPanelButtonTemplate")
    impBtn:SetWidth(145)
    impBtn:SetHeight(24)
    impBtn:SetPoint("TOPLEFT", signupPage, "TOPLEFT", 6, -4)
    impBtn:SetText("Import Raid-Helper")
    impBtn:SetScript("OnClick", function()
        if not IsPlayerAuthorized() then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff5252[OfficerRaidTool]|r Only Officers / Raid Leaders can import!")
            return
        end
        ORT:ShowTextModal("Paste Raid-Helper Text or JSON", "", true)
    end)
    signupPage.importBtn = impBtn

    local clrBtn = CreateFrame("Button", nil, signupPage, "UIPanelButtonTemplate")
    clrBtn:SetWidth(105)
    clrBtn:SetHeight(24)
    clrBtn:SetPoint("LEFT", impBtn, "RIGHT", 8, 0)
    clrBtn:SetText("Clear Signups")
    clrBtn:SetScript("OnClick", function()
        if not IsPlayerAuthorized() then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff5252[OfficerRaidTool]|r Only Officers / Raid Leaders can clear signups!")
            return
        end
        OfficerRaidToolDB.signups = {}
        ORT:BroadcastSignups()
        ORT:RefreshUI()
    end)
    signupPage.clearBtn = clrBtn

    local syncInfo = signupPage:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    syncInfo:SetPoint("TOPRIGHT", signupPage, "TOPRIGHT", -8, -10)
    signupPage.syncInfoText = syncInfo

    local boxL, sL, cL = CreateScrollArea(signupPage, 264, 322, 6, -36)
    signupPage.leftBox = boxL
    signupPage.leftSF = sL
    signupPage.leftChild = cL
    signupPage.leftHeaders = {}
    for _, rk in ipairs({ "TANK", "HEALER", "DPS" }) do
        local h = cL:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        h:Hide()
        signupPage.leftHeaders[rk] = h
    end

    local boxR, sR, cR = CreateScrollArea(signupPage, 264, 322, 280, -36)
    signupPage.rightBox = boxR
    signupPage.rightSF = sR
    signupPage.rightChild = cR
    signupPage.rightHeaders = {}
    for _, rk in ipairs({ "LATE", "TENTATIVE", "ABSENCE" }) do
        local h = cR:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        h:Hide()
        signupPage.rightHeaders[rk] = h
    end

    local function UpdateLayoutSizes()
        local w = mainFrame:GetWidth() or 580
        local h = mainFrame:GetHeight() or 450
        local innerW = w - 28
        local colW = math.floor((innerW - 22) / 2)
        local rightX = 6 + colW + 10

        local lootH = math.max(120, h - 132)
        lootPage.yesLootTitle:ClearAllPoints()
        lootPage.yesLootTitle:SetPoint("TOPLEFT", lootPage, "TOPLEFT", rightX + 2, -54)

        lootPage.noLootBox:SetWidth(colW)
        lootPage.noLootBox:SetHeight(lootH)
        lootPage.noLootChild:SetWidth(colW - 28)

        lootPage.yesLootBox:ClearAllPoints()
        lootPage.yesLootBox:SetPoint("TOPLEFT", lootPage, "TOPLEFT", rightX, -72)
        lootPage.yesLootBox:SetWidth(colW)
        lootPage.yesLootBox:SetHeight(lootH)
        lootPage.yesLootChild:SetWidth(colW - 28)

        local sigH = math.max(120, h - 98)
        signupPage.leftBox:SetWidth(colW)
        signupPage.leftBox:SetHeight(sigH)
        signupPage.leftChild:SetWidth(colW - 28)

        signupPage.rightBox:ClearAllPoints()
        signupPage.rightBox:SetPoint("TOPLEFT", signupPage, "TOPLEFT", rightX, -36)
        signupPage.rightBox:SetWidth(colW)
        signupPage.rightBox:SetHeight(sigH)
        signupPage.rightChild:SetWidth(colW - 28)
    end

    local grip = CreateFrame("Button", nil, mainFrame)
    grip:SetWidth(16)
    grip:SetHeight(16)
    grip:SetPoint("BOTTOMRIGHT", mainFrame, "BOTTOMRIGHT", -6, 6)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnMouseDown", function()
        mainFrame:StartSizing("BOTTOMRIGHT")
    end)
    grip:SetScript("OnMouseUp", function()
        mainFrame:StopMovingOrSizing()
        OfficerRaidToolDB.winW = mainFrame:GetWidth()
        OfficerRaidToolDB.winH = mainFrame:GetHeight()
        UpdateLayoutSizes()
        ORT:RefreshUI()
    end)
    mainFrame:SetScript("OnSizeChanged", function()
        UpdateLayoutSizes()
    end)

    UpdateLayoutSizes()
    SelectTab(1)
end

function ORT:ToggleUI()
    if not mainFrame then BuildMainUI() end
    if mainFrame:IsVisible() then
        mainFrame:Hide()
    else
        mainFrame:Show()
        self:RefreshUI()
        if not hasRequestedInitialSync then
            hasRequestedInitialSync = true
            self:RequestSync()
        end
    end
end

local evFrame = CreateFrame("Frame")
local function SafeRegisterEvent(frame, ev)
    pcall(frame.RegisterEvent, frame, ev)
end

SafeRegisterEvent(evFrame, "ADDON_LOADED")
SafeRegisterEvent(evFrame, "GROUP_ROSTER_UPDATE")
SafeRegisterEvent(evFrame, "RAID_ROSTER_UPDATE")
SafeRegisterEvent(evFrame, "PARTY_MEMBERS_CHANGED")
SafeRegisterEvent(evFrame, "CHAT_MSG_ADDON")
SafeRegisterEvent(evFrame, "PLAYER_ENTERING_WORLD")

evFrame:SetScript("OnEvent", function(a1, a2, a3, a4, a5, a6)
    local ev, p1, p2, p3, p4
    if type(a1) == "table" and type(a2) == "string" then
        ev, p1, p2, p3, p4 = a2, a3, a4, a5, a6
    else
        ev, p1, p2, p3, p4 = event, arg1, arg2, arg3, arg4
    end

    if ev == "ADDON_LOADED" and p1 == "OfficerRaidTool" then
        OfficerRaidToolDB = OfficerRaidToolDB or {}
        OfficerRaidToolDB.signups = OfficerRaidToolDB.signups or {}
        OfficerRaidToolDB.lootBanned = OfficerRaidToolDB.lootBanned or {}
        if OfficerRaidToolDB.raidMC == nil then OfficerRaidToolDB.raidMC = true end
        if OfficerRaidToolDB.raidOny == nil then OfficerRaidToolDB.raidOny = false end
        DEFAULT_CHAT_FRAME:AddMessage("|cff00ff00[OfficerRaidTool]|r Loaded! Type |cffffd100/ort|r to open.")
    elseif ev == "CHAT_MSG_ADDON" then
        HandleSyncMessage(p1, p2, p3, p4)
    elseif ev == "PLAYER_ENTERING_WORLD" then
        ORT:RequestSync()
    elseif ev == "GROUP_ROSTER_UPDATE" or ev == "RAID_ROSTER_UPDATE" or ev == "PARTY_MEMBERS_CHANGED" then
        ORT:RefreshUI()
    end
end)

SLASH_OFFICERRAIDTOOL1 = "/ort"
SLASH_OFFICERRAIDTOOL2 = "/officerraidtool"
SlashCmdList["OFFICERRAIDTOOL"] = function()
    ORT:ToggleUI()
end