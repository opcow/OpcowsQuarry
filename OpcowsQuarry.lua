-- Opcow's Quarry: one button (and a key) that looks for the creatures you're hunting.
--   The button runs the hunting macro with your quarries filled in, first one found alive wins:
--     /cleartarget  /targetexact A  /cleartarget [dead]  /targetexact [noexists] B  /cleartarget [dead]
--     ...  /stopmacro [noexists]  /tm 8
--   Right-click it to add quarries: your target, a creature you target next, a mob or a whole quest
--   from your quest log, or a recent one. /oq <name> adds one by typing.
--   A followed quest hunts its kill objectives that aren't done yet, and drops each as it fills.
--   It also watches nameplates: when a quarry's nameplate shows up it plays a sound, shows a
--   warning and makes the button glow. Targeting needs a click or key press, so it can't target
--   for you.

local ADDON = "OpcowsQuarry"
local PREFIX = "|cff66ccffQuarry:|r "
local ICON = "Interface\\Icons\\INV_Misc_Spyglass_03"
local RECENT_MAX = 10
-- the same creature (by GUID) is announced again only after this many seconds
local REALERT = 60
-- the longest macro text the button is given; names past it are watched but not searched
local MACRO_MAX = 1023

local DEFAULTS = {
    point = "CENTER", relPoint = "CENTER", x = 0, y = -160,
    scale = 1, locked = false, watch = true, sound = true, warn = true, mark = 8, automark = false,
}

local db
local issecret = issecretvalue or function() return false end

local function Print(msg)
    print(PREFIX .. msg)
end

-- a readable string or nil
local function Plain(s)
    if s == nil or issecret(s) or type(s) ~= "string" or s == "" then
        return nil
    end
    return s
end

-- the NPC ID in a creature's GUID (its 6th field), or nil
local function NpcID(guid)
    guid = Plain(guid)
    if not guid then
        return nil
    end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind ~= "Creature" and kind ~= "Vehicle" then
        return nil
    end
    return tonumber(id)
end

-- learn names by NPC ID from anything readable, so a target whose name is secret can still be named
local function Learn(unit)
    local name, id = Plain(UnitName(unit)), NpcID(UnitGUID(unit))
    if name and id then
        db.names[id] = name
    end
    return name, id
end

-- the quest log -------------------------------------------------------------------------------------------

-- "Slitherblade Naga slain: 0/7" or "0/7 Slitherblade Naga slain" -> "Slitherblade Naga", have, need
local function ObjectiveName(text)
    text = Plain(text)
    if not text then
        return nil
    end
    local have, need = text:match("(%d+)%s*/%s*(%d+)")
    local t = text:gsub("%s*:?%s*%d+%s*/%s*%d+%s*", " ")
    t = strtrim(t):gsub("%s+[Ss]lain$", ""):gsub("%s+[Kk]illed$", ""):gsub(":$", "")
    t = strtrim(t)
    if t == "" then
        return nil
    end
    return t, tonumber(have), tonumber(need)
end

-- quests with kill objectives: { { id, title, level, mobs = { { name, done } } } }, in log order
local function Quests()
    local list = {}
    local function Objective(q, text, kind, finished)
        if kind ~= "monster" then
            return
        end
        local name, have, need = ObjectiveName(text)
        if name then
            local done = finished or (have and need and have >= need) or false
            q.mobs[#q.mobs + 1] = { name = name, done = done }
        end
    end
    if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo and C_QuestLog.GetQuestObjectives then
        for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
            local info = C_QuestLog.GetInfo(i)
            if info and not info.isHeader and info.questID then
                local q = { id = info.questID, title = info.title or ("quest " .. info.questID), level = info.level, mobs = {} }
                for _, o in ipairs(C_QuestLog.GetQuestObjectives(info.questID) or {}) do
                    Objective(q, o.text, o.type, o.finished)
                end
                if #q.mobs > 0 then
                    list[#list + 1] = q
                end
            end
        end
    elseif GetNumQuestLogEntries and GetQuestLogLeaderBoard then
        for i = 1, GetNumQuestLogEntries() or 0 do
            local title, level, _, isHeader, _, _, _, id = GetQuestLogTitle(i)
            if not isHeader then
                local q = { id = id or title, title = title or "?", level = level, mobs = {} }
                for j = 1, GetNumQuestLeaderBoards(i) or 0 do
                    local t, kind, done = GetQuestLogLeaderBoard(j, i)
                    Objective(q, t, kind, done)
                end
                if #q.mobs > 0 then
                    list[#list + 1] = q
                end
            end
        end
    end
    return list
end

local function Left(q)
    local n = 0
    for _, m in ipairs(q.mobs) do
        if not m.done then
            n = n + 1
        end
    end
    return n
end

local function QuestLabel(q)
    return (q.level and ("[" .. q.level .. "] ") or "") .. q.title
end

-- what's hunted ------------------------------------------------------------------------------------------

-- the names hunted, in order: names you added, then followed quests' unfinished kills.
-- Also: lower-case name -> true, and the followed quests still in the log
local active, activeSet, followed = {}, {}, {}

local function Rebuild()
    wipe(active)
    wipe(activeSet)
    wipe(followed)
    local function Add(n)
        local k = n:lower()
        if not activeSet[k] then
            activeSet[k] = true
            active[#active + 1] = n
        end
    end
    for _, n in ipairs(db.list) do
        Add(n)
    end
    if #db.quests > 0 then
        local byId = {}
        for _, q in ipairs(Quests()) do
            byId[q.id] = q
        end
        for _, id in ipairs(db.quests) do
            local q = byId[id]
            if q then
                followed[#followed + 1] = q
                for _, m in ipairs(q.mobs) do
                    if not m.done then
                        Add(m.name)
                    end
                end
            end
        end
    end
end

local function Following(id)
    for _, v in ipairs(db.quests) do
        if v == id then
            return true
        end
    end
    return false
end

-- the macro ----------------------------------------------------------------------------------------------

-- the macro text for names in search order, and how many fit in it
local function MacroText(order)
    if #order == 0 then
        return nil, 0
    end
    local tail = "/stopmacro [noexists]"
    if (db.mark or 0) > 0 then
        tail = tail .. "\n/tm " .. db.mark
    end
    local t, n = "/cleartarget\n", 0
    for i, name in ipairs(order) do
        local line = (i == 1 and "/targetexact " or "/targetexact [noexists] ") .. name .. "\n/cleartarget [dead]\n"
        if #t + #line + #tail > MACRO_MAX then
            break
        end
        t, n = t .. line, n + 1
    end
    return t .. tail, n
end

-- the visible button ---------------------------------------------------------------------------------------

local f = CreateFrame("Button", "OpcowsQuarryButton", UIParent, "SecureActionButtonTemplate")
f:SetSize(120, 30)
f:SetFrameStrata("MEDIUM")
f:SetMovable(true)
f:SetClampedToScreen(true)
f:RegisterForDrag("LeftButton")
-- the template acts on the press or the release, whichever the game is set to
f:RegisterForClicks("AnyUp", "AnyDown")
f:Hide()

local bg = f:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints()
bg:SetColorTexture(0, 0, 0, 0.45)

local icon = f:CreateTexture(nil, "ARTWORK")
icon:SetSize(24, 24)
icon:SetPoint("LEFT", 3, 0)
icon:SetTexture(ICON)
icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

local text = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
text:SetPoint("LEFT", icon, "RIGHT", 6, 0)

-- a gold border that pulses while a quarry's nameplate is in sight
local glow = f:CreateTexture(nil, "OVERLAY")
glow:SetPoint("TOPLEFT", -3, 3)
glow:SetPoint("BOTTOMRIGHT", 3, -3)
glow:SetColorTexture(1, 0.82, 0, 0.35)
glow:SetBlendMode("ADD")
glow:Hide()
local pulse = glow:CreateAnimationGroup()
pulse:SetLooping("BOUNCE")
local fade = pulse:CreateAnimation("Alpha")
fade:SetFromAlpha(1)
fade:SetToAlpha(0.15)
fade:SetDuration(0.5)

-- the key binding's button (Bindings.xml); it searches whatever modifier keys are held
BINDING_HEADER_OPCOWSQUARRY = "Opcow's Quarry"
_G["BINDING_NAME_CLICK OpcowsQuarrySearch:LeftButton"] = "Search for your quarries"
BINDING_NAME_OPCOWSQUARRY_PICK = "Add your target to the quarries"

local key = CreateFrame("Button", "OpcowsQuarrySearch", UIParent, "SecureActionButtonTemplate")
key:SetSize(1, 1)
key:SetAlpha(0)
key:EnableMouse(false)
key:RegisterForClicks("AnyUp", "AnyDown")

local pending -- attributes or size to set once combat ends
local seen = {} -- shown nameplate units of a quarry: unit -> name
local alerted = {} -- guid -> time it was announced
local picking -- waiting for you to target a creature
local status -- short text after the name, ex: "not found"
local statusTimer
local fits = 0 -- how many names the macro holds
local order = {} -- the names in the order the macro tries them
local orderKey = "" -- order as one string, to see when it changes

-- how near a shown nameplate is: 1 within about 10 yards, 2 within about 28, 3 farther. The game
-- answers only out of combat.
local function Nearness(unit)
    local function In(i)
        local ok, r = pcall(CheckInteractDistance, unit, i)
        return ok and not issecret(r) and r
    end
    if In(3) then
        return 1
    elseif In(4) then
        return 2
    end
    return 3
end

-- search order: quarries in sight first, nearest first, then the rest; list order breaks ties
local function Order()
    local near = {}
    if not InCombatLockdown() and CheckInteractDistance then
        for u, name in pairs(seen) do
            local d = Nearness(u)
            if not near[name] or d < near[name] then
                near[name] = d
            end
        end
    else
        for _, name in pairs(seen) do
            near[name] = 3
        end
    end
    local list = {}
    for i, name in ipairs(active) do
        list[i] = { name = name, i = i, d = near[name] or 4 }
    end
    table.sort(list, function(a, b)
        if a.d ~= b.d then
            return a.d < b.d
        end
        return a.i < b.i
    end)
    local out = {}
    for i, e in ipairs(list) do
        out[i] = e.name
    end
    return out
end

local function Draw()
    if not db then
        return
    end
    local sight, first = 0, nil
    for _, n in pairs(seen) do
        sight = sight + 1
        first = first or n
    end
    if picking then
        text:SetText("|cff66ff66target a creature...|r")
    elseif #active == 0 then
        text:SetText(#followed > 0 and "|cff999999quest done|r" or "|cff999999no quarry|r")
    elseif sight > 0 then
        text:SetText("|cffffd100" .. first .. (sight > 1 and (" +" .. sight - 1) or "") .. " in sight|r")
    else
        local s = active[1] .. (#active > 1 and (" |cff999999+" .. #active - 1 .. "|r") or "")
        if status then
            s = s .. " |cff999999(" .. status .. ")|r"
        end
        text:SetText(s)
    end
    if sight > 0 then
        if not glow:IsShown() then
            glow:Show()
            pulse:Play()
        end
    else
        pulse:Stop()
        glow:Hide()
    end
    -- a protected frame can't change size in combat
    local w = 3 + 24 + 6 + text:GetStringWidth() + 8
    if InCombatLockdown() then
        pending = true
    else
        f:SetWidth(math.max(80, w))
    end
end

-- give both buttons the current macro; out of combat only
local function Apply()
    if InCombatLockdown() then
        pending = true
        return
    end
    order = Order()
    orderKey = table.concat(order, "\n")
    local m, n = MacroText(order)
    if n < #active and n ~= fits then
        Print(("only the first %d quarries fit in the search; the rest are watched only."):format(n))
    end
    fits = n
    -- unlocked, a click doesn't search, so dragging doesn't clear your target
    f:SetAttribute("type1", (m and db.locked) and "macro" or nil)
    f:SetAttribute("macrotext1", m)
    key:SetAttribute("type", m and "macro" or nil)
    key:SetAttribute("macrotext", m)
    pending = nil
    Draw()
end

local function ShowStatus(s)
    status = s
    if statusTimer then
        statusTimer:Cancel()
    end
    statusTimer = C_Timer.NewTimer(2, function()
        status, statusTimer = nil, nil
        Draw()
    end)
    Draw()
end

-- nameplate watch -----------------------------------------------------------------------------------------

-- the quarry's name if the unit is one
local function QuarryName(unit)
    local name, id = Learn(unit)
    if not name and id then
        name = db.names[id]
    end
    if name and activeSet[name:lower()] then
        return name
    end
end

local function Dead(unit)
    local d = UnitIsDeadOrGhost(unit)
    return not issecret(d) and d
end

local function Found(unit, name)
    local guid = Plain(UnitGUID(unit)) or unit
    seen[unit] = name
    local now = GetTime()
    if not alerted[guid] or now - alerted[guid] > REALERT then
        alerted[guid] = now
        if db.sound then
            PlaySound(SOUNDKIT and SOUNDKIT.RAID_WARNING or 8959, "Master")
        end
        if db.warn and RaidNotice_AddMessage and RaidWarningFrame then
            RaidNotice_AddMessage(RaidWarningFrame, name .. " is near!",
                ChatTypeInfo and ChatTypeInfo.RAID_WARNING or { r = 1, g = 0.82, b = 0 })
        end
        Print("|cffffd100" .. name .. "|r is in sight.")
        if db.automark and (db.mark or 0) > 0 and SetRaidTarget then
            SetRaidTarget(unit, db.mark)
        end
    end
end

local function Check(unit)
    local name = db.watch and UnitExists(unit) and not Dead(unit) and QuarryName(unit)
    if name then
        Found(unit, name)
    else
        seen[unit] = nil
    end
end

local function Rescan()
    wipe(seen)
    if db.watch and #active > 0 then
        for i = 1, 40 do
            local u = "nameplate" .. i
            if UnitExists(u) then
                Check(u)
            end
        end
    end
    Draw()
end

-- twice a second: drop shown units that died or went away, and while out of combat, put the
-- nearest quarry in sight first in the search
C_Timer.NewTicker(0.5, function()
    if not db then
        return
    end
    local changed
    for u in pairs(seen) do
        if not UnitExists(u) or Dead(u) then
            seen[u] = nil
            changed = true
        end
    end
    if changed then
        Draw()
    end
    if not InCombatLockdown() and #active > 1 and table.concat(Order(), "\n") ~= orderKey then
        Apply()
    end
end)

-- the list changed: hunt the new list
local function Refresh()
    Rebuild()
    Apply()
    Rescan()
end

-- choosing quarries ----------------------------------------------------------------------------------------

local function Remember(name)
    for i = #db.recent, 1, -1 do
        if db.recent[i]:lower() == name:lower() then
            table.remove(db.recent, i)
        end
    end
    table.insert(db.recent, 1, name)
    while #db.recent > RECENT_MAX do
        table.remove(db.recent)
    end
end

local function Later()
    return InCombatLockdown() and " The button and key change when combat ends." or ""
end

local function AddQuarry(name)
    name = name and strtrim(name)
    picking = nil
    if not name or name == "" then
        Draw()
        return
    end
    for _, n in ipairs(db.list) do
        if n:lower() == name:lower() then
            Print(name .. " is already a quarry.")
            Draw()
            return
        end
    end
    db.list[#db.list + 1] = name
    Remember(name)
    Print("hunting |cffffd100" .. name .. "|r." .. Later())
    Refresh()
end

local function RemoveQuarry(name)
    for i, n in ipairs(db.list) do
        if n:lower() == name:lower() then
            table.remove(db.list, i)
            Print("stopped hunting " .. n .. "." .. Later())
            Refresh()
            return true
        end
    end
    return false
end

local function FollowQuest(q)
    if Following(q.id) then
        return
    end
    db.quests[#db.quests + 1] = q.id
    for _, m in ipairs(q.mobs) do
        Remember(m.name)
    end
    Print("hunting for |cffffd100" .. q.title .. "|r: " .. Left(q) .. " kill objectives left." .. Later())
    Refresh()
end

local function UnfollowQuest(id, title)
    for i, v in ipairs(db.quests) do
        if v == id then
            table.remove(db.quests, i)
            Print("stopped hunting for " .. (title or "that quest") .. "." .. Later())
            Refresh()
            return
        end
    end
end

local function ClearAll()
    wipe(db.list)
    wipe(db.quests)
    wipe(alerted)
    picking = nil
    Print("no quarries." .. Later())
    Refresh()
end

-- the name of a unit, from its nameplate when the unit's own name is secret, or from learned names
local function NameOf(unit)
    local name, id = Learn(unit)
    if name then
        return name
    end
    for i = 1, 40 do
        local u = "nameplate" .. i
        if UnitExists(u) then
            local same = UnitIsUnit(u, unit)
            if not issecret(same) and same then
                local n = Plain(UnitName(u))
                if n then
                    return n
                end
            end
        end
    end
    return id and db.names[id]
end

-- add the target; with no creature targeted, wait for the next one
local function PickTarget()
    if UnitExists("target") and not UnitIsPlayer("target") then
        local name = NameOf("target")
        if name then
            AddQuarry(name)
        else
            Print("can't read that creature's name. Turn on enemy nameplates and try again, or type /oq <name>.")
        end
    else
        picking = true
        Print("target the creature to hunt (right-click the button to stop).")
        Draw()
    end
end
OpcowsQuarry_PickTarget = PickTarget

local function Menu(owner)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then
        Print("/oq <name> | /oq pick (your target) | /oq quests | /oq quest <n> | /oq clear")
        return
    end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        root:CreateTitle("Opcow's Quarry")
        root:CreateButton(picking and "Stop picking" or "Add my target (or the next one)", function()
            if picking then
                picking = nil
                Draw()
            else
                PickTarget()
            end
        end)
        local quests = Quests()
        if #quests > 0 then
            local sub = root:CreateButton("From quests")
            for _, q in ipairs(quests) do
                local left = Left(q)
                local qs = sub:CreateButton(QuestLabel(q) .. (left > 0 and (" (" .. left .. ")") or " (done)"))
                qs:CreateCheckbox("Hunt all its kills not done yet",
                    function() return Following(q.id) end,
                    function()
                        if Following(q.id) then
                            UnfollowQuest(q.id, q.title)
                        else
                            FollowQuest(q)
                        end
                    end)
                qs:CreateDivider()
                for _, m in ipairs(q.mobs) do
                    if m.done then
                        qs:CreateTitle(m.name .. " (done)")
                    else
                        qs:CreateButton(m.name, function() AddQuarry(m.name) end)
                    end
                end
            end
        end
        if #db.recent > 0 then
            local sub = root:CreateButton("Recent")
            for _, n in ipairs(db.recent) do
                sub:CreateButton(n, function() AddQuarry(n) end)
            end
        end
        if #db.list > 0 or #db.quests > 0 then
            local sub = root:CreateButton("Stop hunting")
            for _, n in ipairs(db.list) do
                sub:CreateButton(n, function() RemoveQuarry(n) end)
            end
            for _, q in ipairs(followed) do
                sub:CreateButton("Quest: " .. q.title, function() UnfollowQuest(q.id, q.title) end)
            end
            sub:CreateDivider()
            sub:CreateButton("All", ClearAll)
        end
        root:CreateDivider()
        root:CreateCheckbox("Watch nameplates", function() return db.watch end, function()
            db.watch = not db.watch
            Rescan()
        end)
        root:CreateCheckbox("Sound when found", function() return db.sound end, function()
            db.sound = not db.sound
        end)
        root:CreateCheckbox("Warning text when found", function() return db.warn end, function()
            db.warn = not db.warn
        end)
        root:CreateCheckbox("Lock (click searches)", function() return db.locked end, function()
            if InCombatLockdown() then
                Print("can't lock or unlock in combat.")
                return
            end
            db.locked = not db.locked
            Apply()
        end)
    end)
end

-- button scripts ------------------------------------------------------------------------------------------

local function Place()
    if InCombatLockdown() then
        pending = true
        return
    end
    f:ClearAllPoints()
    f:SetPoint(db.point, UIParent, db.relPoint, db.x, db.y)
    f:SetScale(db.scale)
end

local function ShowTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Opcow's Quarry")
    for i, n in ipairs(order) do
        local inSight
        for _, s in pairs(seen) do
            if s == n then
                inSight = true
            end
        end
        if i > fits then
            GameTooltip:AddLine(n .. " (watched only)", 0.6, 0.6, 0.6)
        elseif inSight then
            GameTooltip:AddLine(n .. " (in sight)", 1, 0.82, 0)
        else
            GameTooltip:AddLine(n, 1, 1, 1)
        end
    end
    for _, q in ipairs(followed) do
        GameTooltip:AddLine("Quest: " .. q.title .. " (" .. Left(q) .. " left)", 0.6, 0.8, 1)
    end
    GameTooltip:AddLine(" ")
    if db.locked then
        GameTooltip:AddLine("Click: search (the first one found alive)", 0.5, 0.5, 0.5)
        GameTooltip:AddLine("Shift-click: unlock to move", 0.5, 0.5, 0.5)
    else
        GameTooltip:AddLine("Drag: move. Shift-click: lock", 0.5, 0.5, 0.5)
        GameTooltip:AddLine("Lock it to search by clicking", 0.5, 0.5, 0.5)
    end
    GameTooltip:AddLine("Right-click: add or remove quarries", 0.5, 0.5, 0.5)
    GameTooltip:AddLine("Key: Options > Key Bindings > AddOns", 0.5, 0.5, 0.5)
    GameTooltip:Show()
end

-- after a search: say so when nothing was found
local checkTimer
local function AfterSearch()
    if checkTimer then
        checkTimer:Cancel()
    end
    checkTimer = C_Timer.NewTimer(0.15, function()
        checkTimer = nil
        if #active == 0 then
            Print("nothing to hunt: right-click the button to add a quarry.")
        elseif not UnitExists("target") then
            ShowStatus("not found")
        end
    end)
end

f:SetScript("OnDragStart", function(self)
    if not db.locked and not InCombatLockdown() then
        GameTooltip:Hide()
        self:StartMoving()
    end
end)
f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, relPoint, x, y = self:GetPoint()
    db.point, db.relPoint, db.x, db.y = point, relPoint, x, y
end)
f:SetScript("OnEnter", ShowTip)
f:SetScript("OnLeave", function() GameTooltip:Hide() end)
-- after the template's own click handling (which runs the macro on a plain left-click when locked)
f:SetScript("PostClick", function(self, button, down)
    if down then
        return
    end
    if button == "RightButton" then
        GameTooltip:Hide()
        Menu(self)
    elseif IsShiftKeyDown() then
        if InCombatLockdown() then
            Print("can't lock or unlock in combat.")
            return
        end
        db.locked = not db.locked
        Print(db.locked and "locked: click to search." or "unlocked: drag to move, Shift-click to lock.")
        Apply()
        ShowTip(self)
    elseif db.locked then
        AfterSearch()
    end
end)
key:SetScript("PostClick", function(_, _, down)
    if not down then
        AfterSearch()
    end
end)

-- events ----------------------------------------------------------------------------------------------------

-- quest log events come in bursts: look once after them
local questPending
local function QuestChanged()
    if questPending or #db.quests == 0 then
        return
    end
    questPending = true
    C_Timer.After(0.3, function()
        questPending = nil
        local before = table.concat(active, "\n")
        Rebuild()
        if table.concat(active, "\n") ~= before then
            -- say which kills are done
            local now = {}
            for _, n in ipairs(active) do
                now[n] = true
            end
            for n in before:gmatch("[^\n]+") do
                if not now[n] then
                    Print(n .. ": done.")
                end
            end
            Apply()
            Rescan()
        end
    end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:RegisterEvent("NAME_PLATE_UNIT_ADDED")
events:RegisterEvent("NAME_PLATE_UNIT_REMOVED")
events:RegisterEvent("QUEST_LOG_UPDATE")
-- a quest turned in or abandoned stops being hunted; older clients don't have the event
pcall(events.RegisterEvent, events, "QUEST_REMOVED")
events:SetScript("OnEvent", function(self, event, arg)
    if event == "ADDON_LOADED" then
        if arg ~= ADDON then
            return
        end
        OpcowsQuarryDB = OpcowsQuarryDB or {}
        db = OpcowsQuarryDB
        for k, v in pairs(DEFAULTS) do
            if db[k] == nil then
                db[k] = v
            end
        end
        db.recent = db.recent or {}
        db.names = db.names or {}
        db.list = db.list or {}
        db.quests = db.quests or {}
        -- 0.1.0 had one quarry
        if db.quarry then
            db.list[#db.list + 1] = db.quarry
            db.quarry, db.npc = nil, nil
        end
        self:UnregisterEvent("ADDON_LOADED")
        Rebuild()
        Place()
        f:SetShown(not db.hidden)
        Apply()
        if not db.welcomed then
            db.welcomed = true
            Print("drag the spyglass button where you want it, then Shift-click it to lock it. "
                .. "Right-click it to pick quarries; bind a key under Key Bindings > AddOns.")
        end
        return
    end
    if not db then
        return
    end
    if event == "PLAYER_ENTERING_WORLD" then
        -- the quest log is ready now
        Refresh()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pending then
            Place()
            f:SetShown(not db.hidden)
            Apply()
        end
    elseif event == "PLAYER_TARGET_CHANGED" then
        if picking and UnitExists("target") and not UnitIsPlayer("target") then
            PickTarget()
        end
    elseif event == "NAME_PLATE_UNIT_ADDED" then
        Check(arg)
        Draw()
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        if seen[arg] then
            seen[arg] = nil
            Draw()
        end
    elseif event == "QUEST_LOG_UPDATE" then
        QuestChanged()
    elseif event == "QUEST_REMOVED" then
        for i, v in ipairs(db.quests) do
            if v == arg then
                table.remove(db.quests, i)
                Refresh()
                break
            end
        end
    end
end)

-- slash command ---------------------------------------------------------------------------------------------

-- quests whose title contains text, or the n-th in /oq quests
local function FindQuest(s)
    local quests = Quests()
    local n = tonumber(s)
    if n then
        return quests[n]
    end
    s = s:lower()
    for _, q in ipairs(quests) do
        if q.title:lower():find(s, 1, true) then
            return q
        end
    end
end

SLASH_OPCOWSQUARRY1 = "/oq"
SLASH_OPCOWSQUARRY2 = "/quarry"
SlashCmdList.OPCOWSQUARRY = function(msg)
    msg = strtrim(msg or "")
    local cmd, rest = msg:match("^(%S*)%s*(.-)$")
    cmd = cmd:lower()
    if msg == "" or cmd == "help" then
        Print("hunting: " .. (#active > 0 and table.concat(active, ", ") or "nothing") .. ".")
        Print("/oq <name> | name <name> | remove <name> | pick | quests | quest <n or title> | clear")
        Print("/oq watch | sound | warn | mark <0-8> | automark | lock | unlock | scale <0.5-3> | show | hide | reset")
        Print("Right-click the button for a menu.")
    elseif cmd == "name" then
        AddQuarry(rest)
    elseif cmd == "remove" then
        if not RemoveQuarry(rest) then
            local q = FindQuest(rest)
            if q and Following(q.id) then
                UnfollowQuest(q.id, q.title)
            else
                Print(rest .. " isn't in your list.")
            end
        end
    elseif cmd == "pick" then
        PickTarget()
    elseif cmd == "clear" then
        ClearAll()
    elseif cmd == "quests" then
        local quests = Quests()
        if #quests == 0 then
            Print("no quests with creatures to kill.")
        end
        for i, q in ipairs(quests) do
            local mobs = {}
            for _, m in ipairs(q.mobs) do
                mobs[#mobs + 1] = m.done and ("|cff999999" .. m.name .. "|r") or m.name
            end
            Print(i .. ". " .. QuestLabel(q) .. (Following(q.id) and " |cff66ff66(hunting)|r" or "")
                .. ": " .. table.concat(mobs, ", "))
        end
    elseif cmd == "quest" then
        local q = rest ~= "" and FindQuest(rest)
        if q then
            if Following(q.id) then
                UnfollowQuest(q.id, q.title)
            else
                FollowQuest(q)
            end
        else
            Print("no such quest; /oq quests lists them.")
        end
    elseif cmd == "watch" or cmd == "sound" or cmd == "warn" or cmd == "automark" then
        db[cmd] = not db[cmd]
        Print(cmd .. (db[cmd] and " on." or " off."))
        Rescan()
    elseif cmd == "mark" and tonumber(rest) then
        db.mark = math.max(0, math.min(8, math.floor(tonumber(rest))))
        Print(db.mark > 0 and ("marks it with raid icon " .. db.mark .. ".") or "no raid icon.")
        Apply()
    elseif cmd == "lock" or cmd == "unlock" then
        if InCombatLockdown() then
            Print("can't lock or unlock in combat.")
            return
        end
        db.locked = cmd == "lock"
        Print(db.locked and "locked: click to search." or "unlocked: drag to move, Shift-click to lock.")
        Apply()
    elseif cmd == "scale" and tonumber(rest) then
        db.scale = math.max(0.5, math.min(3, tonumber(rest)))
        Place()
    elseif cmd == "show" or cmd == "hide" then
        db.hidden = cmd == "hide"
        if InCombatLockdown() then
            pending = true
        else
            f:SetShown(not db.hidden)
        end
    elseif cmd == "reset" then
        for _, k in ipairs({ "point", "relPoint", "x", "y", "scale" }) do
            db[k] = DEFAULTS[k]
        end
        Place()
        Print("position reset.")
    else
        AddQuarry(msg)
    end
end
