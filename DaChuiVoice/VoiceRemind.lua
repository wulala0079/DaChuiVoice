-- 大锤语音提醒（泰坦服）
-- 自带中文语音数据与音频文件，独立运行

local ui = {
    navItems = {}, specItems = {}, catItems = {}, rowFrames = {}, voiceMarks = {},
    statNums = {}, statCards = {},
    curClass = nil, curSpec = nil, curCat = "cast",
    waveTime = 0, resizing = nil,
    rsX = 0, rsY = 0, rsW = 0, rsH = 0,
    sbDragging = nil, sbStartY = 0, sbStartScroll = 0,
    commonRows = {}, commonFilter = "武器附魔",
}
local PREFIX = "Interface\\AddOns\\DaChuiVoice\\Sound\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local MIN_GAP = 0.45
local GLOBAL_GAP = 0.8
local READY_MIN_CD = 30
local SCAN_STEP = 0.25

local rows = {}
local byCast, byReady, byBuff = {}, {}, {}
local byCastName, byReadyName = {}, {}
local byTotemGone, byTargetMissing, byExecute, bySlotReady, byItemReady = {}, {}, {}, {}, {}
local byAuraApplied, bySpellDamage, byEvent = {}, {}, {}
local idNames = {}
local coolState, buffPrev, expireDone, lastPlay, pending = {}, {}, {}, {}, {}
local lastAnyPlay = -99
local slotState, itemState = {}, {}
local targetMissedAt, executeDone = {}, {}
local ownedSummons = {}  -- 玩家召唤物 GUID → true（用于判断图腾归属）
local playerName, playerGUID, playerSpecKey, playerClassId
local CLASS_TOKEN = {
    PALADIN = "Paladin", WARRIOR = "Warrior", ROGUE = "Rogue",
    SHAMAN = "Shaman", DEATHKNIGHT = "DeathKnight", DRUID = "Druid",
    MAGE = "Mage", PRIEST = "Priest", WARLOCK = "Warlock", HUNTER = "Hunter",
}
local inCombat, initialized, accum = false, false, 0

local CLASS_ORDER = {
    { id = "Paladin", name = "圣骑士" },
    { id = "Warrior", name = "战士" },
    { id = "Rogue", name = "盗贼" },
    { id = "Shaman", name = "萨满" },
    { id = "DeathKnight", name = "死亡骑士" },
    { id = "Druid", name = "德鲁伊" },
    { id = "Mage", name = "法师" },
    { id = "Priest", name = "牧师" },
    { id = "Warlock", name = "术士" },
    { id = "Hunter", name = "猎人" },
}
local CAT_FILTER = {
    { id = "cast", name = "施放技能" },
    { id = "ready", name = "冷却就绪" },
    { id = "alert", name = "到期与缺失" },
    { id = "finish", name = "Buff 结束" },
}
local CAT_RGB = {
    cast = { 0.85, 0.70, 0.36 },
    aura_applied = { 0.85, 0.70, 0.36 },
    spell_damage = { 0.85, 0.70, 0.36 },
    ready = { 0.39, 0.78, 0.91 },
    slot_ready = { 0.39, 0.78, 0.91 },
    item_ready = { 0.39, 0.78, 0.91 },
    expire = { 0.78, 0.49, 0.98 },
    gone = { 0.78, 0.49, 0.98 },
    aura_end = { 0.78, 0.49, 0.98 },
    aura_gain = { 0.78, 0.49, 0.98 },
    missing = { 0.78, 0.49, 0.98 },
    totem_gone = { 0.78, 0.49, 0.98 },
    target_missing = { 0.78, 0.49, 0.98 },
    execute = { 0.98, 0.45, 0.40 },
    player_dead = { 0.98, 0.45, 0.40 },
    resurrect_request = { 0.39, 0.78, 0.91 },
}
local CAT_SHORT = {
    cast = "施放", aura_applied = "触发", spell_damage = "触发",
    ready = "就绪", slot_ready = "就绪", item_ready = "就绪",
    expire = "提醒", gone = "提醒",
    aura_end = "提醒", aura_gain = "提醒", missing = "提醒",
    player_dead = "状态", resurrect_request = "状态",
}
local COMMON_TAG_SHORT = {
    ["武器附魔"] = "附魔", ["装备与武器特效"] = "装备",
    ["团队增益与援助"] = "团队", ["消耗品与爆发"] = "爆发",
    ["状态与提示"] = "状态", ["套装效果"] = "套装",
}
local C_BG = { 0.09, 0.09, 0.10, 1 }
local C_CARD = { 0.13, 0.13, 0.15, 1 }
local C_LINE = { 0.24, 0.24, 0.28, 1 }
local C_GOLD = { 0.85, 0.70, 0.36, 1 }
local C_GOLD_BG = { 0.25, 0.19, 0.10, 1 }
local C_TEXT = { 0.92, 0.92, 0.94, 1 }
local C_MUTED = { 0.62, 0.62, 0.68, 1 }
local C_DIM = { 0.44, 0.44, 0.50, 1 }

local DEFAULT_VOICE = "zh-CN-XiaoyiNeural:fast"
local VOICE_KEYS = {
    ["zh-CN-XiaoyiNeural:fast"] = "XiaoyiFast",
    ["zh-CN-XiaoxiaoNeural:fast"] = "XiaoxiaoFast",
}
local VOICE_OPTS = {
    { id = "zh-CN-XiaoyiNeural:fast", name = "晓伊 · 快", desc = "俏皮利落 · 语速加快（内置）" },
    { id = "zh-CN-XiaoxiaoNeural:fast", name = "晓晓 · 快", desc = "明亮柔和 · 语速加快（内置）" },
}
local function VoiceKey()
    local choice = VoiceRemindDB and VoiceRemindDB.voiceChoice
    return VOICE_KEYS[choice] or "XiaoyiFast"
end

local function SoundPath(className, file)
    return PREFIX .. VoiceKey() .. "\\" .. (className or "Paladin") .. "\\" .. (file or "")
end

local rowFramesResize = false
local MIN_W, MIN_H, MAX_W, MAX_H = 780, 700, 1400, 1100
local UpdateUI, BuildVoicePopup, BuildCommonSection, ApplyLayout, RefreshList, SpecMatch, UpdateScrollBar, RefreshCommonList
local UpdateCommonScrollBar, RefreshCommonStatus, BuildSettingsPopup, BuildAboutPopup, UpdateMinimapIcon, UpdateMinimapPos

local function InitDB()
    if type(VoiceRemindDB) ~= "table" then VoiceRemindDB = {} end
    if type(VoiceRemindDB.cats) ~= "table" then
        VoiceRemindDB.cats = { cast = true, ready = true, remind = true, finish = true }
    end
    for _, k in ipairs({ "cast", "ready", "remind", "finish" }) do
        if VoiceRemindDB.cats[k] == nil then VoiceRemindDB.cats[k] = true end
    end
    if VoiceRemindDB.enabled == nil then VoiceRemindDB.enabled = true end
    if VoiceRemindDB.commonEnabled == nil then VoiceRemindDB.commonEnabled = true end
    if VoiceRemindDB.scale == nil then VoiceRemindDB.scale = 1 end
    if type(VoiceRemindDB.disabled) ~= "table" then VoiceRemindDB.disabled = {} end
    if type(VoiceRemindDB.commonDisabled) ~= "table" then VoiceRemindDB.commonDisabled = {} end
    if type(VoiceRemindDB.spec) ~= "table" then VoiceRemindDB.spec = {} end
    -- 旧存档若指向已移除的常速音色，自动切到内置快音色
    if not VOICE_KEYS[VoiceRemindDB.voiceChoice] then VoiceRemindDB.voiceChoice = DEFAULT_VOICE end
    if VoiceRemindDB.showMinimapIcon == nil then VoiceRemindDB.showMinimapIcon = true end
    if type(VoiceRemindDB.minimapAngle) ~= "number" then VoiceRemindDB.minimapAngle = 225 end
end

local function ApplyScale(step)
    local s = VoiceRemindDB.scale or 1
    if step then s = s + step end
    if s < 0.7 then s = 0.7 elseif s > 1.5 then s = 1.5 end
    s = math.floor(s * 10 + 0.5) / 10
    VoiceRemindDB.scale = s
    if ui.panel then ui.panel:SetScale(s) end
    if ui.scaleText then ui.scaleText:SetText(math.floor(s * 100 + 0.5) .. "%") end
    ApplyLayout()
end

local function VoiceName(id)
    for _, v in ipairs(VOICE_OPTS) do if v.id == id then return v.name end end
    return "晓伊 · 快"
end

local function RefreshVoiceLabel()
    if not ui.voiceDisplay then return end
    local choice = VoiceRemindDB.voiceChoice or DEFAULT_VOICE
    ui.voiceDisplay:SetText(VoiceName(choice) .. " · 已内置")
    for i, m in ipairs(ui.voiceMarks) do
        m:SetAlpha(VOICE_OPTS[i].id == choice and 1 or 0)
    end
end

local function CatEnabled(cat)
    local c = VoiceRemindDB.cats
    if cat == "cast" or cat == "aura_applied" or cat == "spell_damage" then return c.cast end
    if cat == "ready" or cat == "slot_ready" or cat == "item_ready" then return c.ready end
    if cat == "aura_end" then return c.finish end
    -- 其余（expire/missing/gone/aura_gain/totem_gone/target_missing/execute/player_dead/resurrect_request）
    -- 统一归「到期与缺失」，与界面 CatMatch 的 alert 筛选口径保持一致
    return c.remind
end

local function TriggerWave(label)
    ui.waveTime = 1.15
    if ui.waveLabel then ui.waveLabel:SetText("|cffd9b45c" .. (label or "") .. "|r") end
    if ui.waveBar then ui.waveBar:SetAlpha(0.9) end
end

local function Play(row)
    if not VoiceRemindDB.enabled then return end
    -- 扫描类提醒（missing/aura_end/target_missing/...）按全表索引轮询，必须按职业隔离，避免跨职业串台
    if row.class ~= "Common" and playerClassId and row.class ~= playerClassId then return end
    -- 通用提醒中部分单职业光环（如套装效果）限定仅对应职业生效
    if row.onlyClass and playerClassId and row.onlyClass ~= playerClassId then return end
    if row.class == "Common" then
        if not VoiceRemindDB.commonEnabled or VoiceRemindDB.commonDisabled[row.key] then return end
    elseif VoiceRemindDB.disabled[row.key] or not CatEnabled(row.cat) then
        return
    end
    local activeSpec = VoiceRemindDB.spec and playerSpecKey and VoiceRemindDB.spec[playerSpecKey]
    if activeSpec and row.class == playerClassId and not SpecMatch(row, activeSpec) then return end
    local now = GetTime()
    if lastAnyPlay + GLOBAL_GAP > now then return end
    if (lastPlay[row.key] or -99) + MIN_GAP > now then return end
    lastPlay[row.key] = now
    lastAnyPlay = now
    PlaySoundFile(SoundPath(row.class, row.file), "Master")
    TriggerWave(row.text or "")
end

local function BuildIndex()
    rows = {}
    byCast, byReady, byBuff = {}, {}, {}
    byCastName, byReadyName = {}, {}
    byTotemGone, byTargetMissing, byExecute, bySlotReady, byItemReady = {}, {}, {}, {}, {}
    byAuraApplied, bySpellDamage, byEvent = {}, {}, {}
    slotState, itemState = {}, {}
    idNames = {}
    local sources = {}
    for className, list in pairs(VoiceRemindTable or {}) do
        sources[className] = list
    end
    sources["Common"] = VoiceRemindCommon or {}
    for className, list in pairs(sources) do
        for _, row in ipairs(list) do
            row.class = className
            rows[#rows + 1] = row
            for _, id in ipairs(row.spell or {}) do
                local nm = GetSpellInfo(id)
                if nm then
                    if not idNames[id] then idNames[id] = {} end
                    idNames[id][nm] = true
                end
            end
            row.names = {}
            for _, id in ipairs(row.spell or {}) do
                if idNames[id] then
                    for nm in pairs(idNames[id]) do row.names[nm] = true end
                end
            end
            for _, nm in ipairs(row.spellNames or {}) do row.names[nm] = true end
            local ids = row.spell or {}
            if row.event then
                if not byEvent[row.event] then byEvent[row.event] = {} end
                byEvent[row.event][#byEvent[row.event] + 1] = row
            elseif row.cat == "aura_applied" then
                for _, id in ipairs(ids) do
                    if not byAuraApplied[id] then byAuraApplied[id] = {} end
                    byAuraApplied[id][#byAuraApplied[id] + 1] = row
                end
            elseif row.cat == "spell_damage" then
                if row.requireAuraId then
                    row.requireAura = GetSpellInfo(row.requireAuraId)
                end
                for _, id in ipairs(ids) do
                    if not bySpellDamage[id] then bySpellDamage[id] = {} end
                    bySpellDamage[id][#bySpellDamage[id] + 1] = row
                end
            elseif row.cat == "slot_ready" then
                for _, slot in ipairs(row.slot or {}) do
                    if not bySlotReady[slot] then bySlotReady[slot] = {} end
                    bySlotReady[slot][#bySlotReady[slot] + 1] = row
                end
            elseif row.cat == "item_ready" then
                for _, item in ipairs(row.item or {}) do
                    if not byItemReady[item] then byItemReady[item] = {} end
                    byItemReady[item][#byItemReady[item] + 1] = row
                end
            elseif row.cat == "totem_gone" then
                for nm in pairs(row.names) do
                    if not byTotemGone[nm] then byTotemGone[nm] = {} end
                    byTotemGone[nm][#byTotemGone[nm] + 1] = row
                end
            elseif row.cat == "target_missing" then
                byTargetMissing[#byTargetMissing + 1] = row
            elseif row.cat == "execute" then
                byExecute[#byExecute + 1] = row
            elseif row.cat == "cast" then
                for _, id in ipairs(ids) do
                    if not byCast[id] then byCast[id] = {} end
                    byCast[id][#byCast[id] + 1] = row
                end
                for nm in pairs(row.names) do
                    if not byCastName[nm] then byCastName[nm] = {} end
                    byCastName[nm][#byCastName[nm] + 1] = row
                end
            elseif row.cat == "ready" then
                for _, id in ipairs(ids) do
                    if not byReady[id] then byReady[id] = {} end
                    byReady[id][#byReady[id] + 1] = row
                end
                for _, nm in ipairs(row.spellNames or {}) do
                    if not byReadyName[nm] then byReadyName[nm] = {} end
                    byReadyName[nm][#byReadyName[nm] + 1] = row
                end
            else
                byBuff[#byBuff + 1] = row
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.cat ~= b.cat then return a.cat < b.cat end
        return (a.text or "") < (b.text or "")
    end)
end

local function OnCombatLog(...)
    local subEvent, srcGUID, srcName, spellID, spellName, destName, destGUID
    if CombatLogGetCurrentEventInfo then
        -- 现代签名：timestamp, event, hideCaster, sourceGUID, sourceName, sourceFlags, sourceRaidFlags,
        --           destGUID, destName, destFlags, destRaidFlags, spellID, spellName, spellSchool
        local _, e, _, g, n, _, _, dg, dn, _, _, s, sn = CombatLogGetCurrentEventInfo()
        subEvent, srcGUID, srcName, destGUID, destName, spellID, spellName = e, g, n, dg, dn, s, sn
    else
        -- 旧版（3.3.5）签名：timestamp, event, sourceGUID, sourceName, sourceFlags,
        --                    destGUID, destName, destFlags, spellID, spellName, spellSchool
        local _, e, g, n, _, dg, dn, _, s, sn = ...
        subEvent, srcGUID, srcName, destGUID, destName, spellID, spellName = e, g, n, dg, dn, s, sn
    end
    -- 记录玩家召唤出的单位 GUID，用于判断后续图腾被摧毁时是否属于自己
    if subEvent == "SPELL_SUMMON" then
        if srcGUID == playerGUID and destGUID then ownedSummons[destGUID] = true end
        return
    end
    if subEvent == "UNIT_DESTROYED" then
        -- 被摧毁单位一般在 dest 侧；部分版本在 source 侧，两边都认，但必须属于玩家本人/玩家召唤物
        local dGUID, dName
        if destName and byTotemGone[destName] then
            dGUID, dName = destGUID, destName
        elseif srcName and byTotemGone[srcName] then
            dGUID, dName = srcGUID, srcName
        end
        if dName then
            local mine = dGUID ~= nil and (ownedSummons[dGUID] or dGUID == playerGUID)
            if mine then
                ownedSummons[dGUID] = nil
                for _, row in ipairs(byTotemGone[dName]) do Play(row) end
            end
        end
        return
    end
    if srcGUID ~= playerGUID and srcName ~= playerName then return end
    if subEvent == "SPELL_CAST_SUCCESS" then
        local list = byCast[spellID]
        if list then
            for _, row in ipairs(list) do Play(row) end
        end
        if spellName then
            list = byCastName[spellName]
            if list then
                for _, row in ipairs(list) do Play(row) end
            end
        end
    elseif subEvent == "SPELL_AURA_APPLIED" then
        local list = byAuraApplied[spellID]
        if list then
            for _, row in ipairs(list) do Play(row) end
        end
    elseif subEvent == "SPELL_DAMAGE" and bySpellDamage[spellID] then
        local list = bySpellDamage[spellID]
        for _, row in ipairs(list) do
            local ok = true
            if row.requireAura then
                ok = false
                for i = 1, 40 do
                    local bn = UnitBuff("player", i)
                    if not bn then break end
                    if bn == row.requireAura then ok = true; break end
                end
            end
            if ok then Play(row) end
        end
    end
end

local function HasPlayerBuffName(name)
    if not name then return false end
    for i = 1, 40 do
        local bn = UnitBuff("player", i)
        if not bn then break end
        if bn == name then return true end
    end
    return false
end

-- 按序号逐个比对名字：Classic 客户端（8.0+ API）已移除按名字查询光环，必须用 index
local function HasTargetDebuffName(name)
    if not name then return false end
    for i = 1, 40 do
        local dn = UnitDebuff("target", i)
        if not dn then break end
        if dn == name then return true end
    end
    return false
end

local function OnPlayerEvent(event)
    if event == "PLAYER_DEAD" then
        local saveName = GetSpellInfo and GetSpellInfo(160029)
        if HasPlayerBuffName(saveName) then return end
    end
    local list = byEvent[event]
    if list then
        for _, row in ipairs(list) do Play(row) end
    end
end

local function ScanCooldowns()
    for id, list in pairs(byReady) do
        local start, duration = GetSpellCooldown(id)
        local onCD = (start or 0) > 0 and (duration or 0) >= READY_MIN_CD
        local prev = coolState[id]
        coolState[id] = onCD
        if initialized and prev == true and not onCD then
            for _, row in ipairs(list) do Play(row) end
        end
    end
    for nm, list in pairs(byReadyName) do
        local start, duration = GetSpellCooldown(nm)
        local onCD = (start or 0) > 0 and (duration or 0) >= READY_MIN_CD
        local prev = coolState["N:" .. nm]
        coolState["N:" .. nm] = onCD
        if initialized and prev == true and not onCD then
            for _, row in ipairs(list) do Play(row) end
        end
    end
    -- 装备槽冷却就绪（饰品/手套等，按槽位检测，不依赖物品 ID）
    if GetInventoryItemCooldown then
        for slot, list in pairs(bySlotReady) do
            local start, duration = GetInventoryItemCooldown("player", slot)
            local onCD = (start or 0) > 0 and (duration or 0) >= READY_MIN_CD
            local prev = slotState[slot]
            slotState[slot] = onCD
            if initialized and prev == true and not onCD then
                for _, row in ipairs(list) do Play(row) end
            end
        end
    end
    -- 消耗品冷却就绪（炸弹/药水等）
    if GetItemCooldown then
        for item, list in pairs(byItemReady) do
            local start, duration = GetItemCooldown(item)
            local onCD = (start or 0) > 0 and (duration or 0) >= READY_MIN_CD
            local prev = itemState[item]
            itemState[item] = onCD
            if initialized and prev == true and not onCD then
                for _, row in ipairs(list) do Play(row) end
            end
        end
    end
end

local function HasAnyBuff(row, active)
    for nm in pairs(row.names or {}) do
        if active[nm] then return true end
    end
    return false
end

local function CheckMissing(row, active)
    if row.requireForm ~= nil and (GetShapeshiftForm() or 0) ~= row.requireForm then return end
    if row.requireTank ~= nil then
        local tank = (select(5, GetTalentInfo(2, 21)) or 0) > 0
        if tank ~= (row.requireTank == 1) then return end
    end
    local has = HasAnyBuff(row, active)
    if row.forbidBuff then
        local improved = (select(5, GetTalentInfo(2, 10)) or 0) > 0
        if has and not improved then Play(row) end
    elseif not has then
        Play(row)
    end
end

local function OnUpdate(self, elapsed)
    UpdateUI(elapsed)
    accum = accum + elapsed
    if accum < SCAN_STEP then return end
    accum = 0
    local now = GetTime()
    ScanCooldowns()

    local active = {}
    for i = 1, 40 do
        local name, _, _, _, _, exp = UnitBuff("player", i)
        if not name then break end
        if not active[name] or (exp or 0) > active[name] then active[name] = exp or 0 end
    end

    for key, item in pairs(pending) do
        if now >= item.at then
            pending[key] = nil
            if inCombat then CheckMissing(item.row, active) end
        end
    end

    for _, row in ipairs(byBuff) do
        local has = HasAnyBuff(row, active)
        local exp = 0
        if has then
            for nm in pairs(row.names) do
                if active[nm] and active[nm] > exp then exp = active[nm] end
            end
        end
        local prev = buffPrev[row.key]
        if initialized then
            if row.cat == "expire" and has and exp > 0 and exp - now <= (row.rem or 5) then
                if expireDone[row.key] ~= exp then
                    expireDone[row.key] = exp
                    Play(row)
                end
            elseif (row.cat == "gone" or row.cat == "aura_end") and prev == true and not has then
                Play(row)
            elseif row.cat == "aura_gain" and prev == false and has then
                Play(row)
            end
        end
        buffPrev[row.key] = has
    end

    -- 目标 debuff 缺失（补破甲 / 补雷霆），战斗中每 8 秒最多播一次
    local hasTarget = inCombat and UnitExists("target") and UnitCanAttack("player", "target")
    if hasTarget and #byTargetMissing > 0 then
        for _, row in ipairs(byTargetMissing) do
            local has = false
            for nm in pairs(row.names) do
                if HasTargetDebuffName(nm) then has = true; break end
            end
            if not has and (now - (targetMissedAt[row.key] or 0)) >= 8 then
                targetMissedAt[row.key] = now
                Play(row)
            end
        end
    end
    -- 斩杀阶段：目标血量首次 <=20% 播一次，换目标或脱战重置
    if #byExecute > 0 then
        if hasTarget then
            local tguid = UnitGUID("target")
            local hp = UnitHealth("target") or 0
            local hpm = UnitHealthMax("target") or 0
            if tguid and hpm > 0 and hp / hpm <= 0.2 and not executeDone[tguid] then
                executeDone[tguid] = true
                for _, row in ipairs(byExecute) do Play(row) end
            end
        else
            executeDone = {}
        end
    end
    initialized = true
end

-- ========== 简约界面层：纯色矩形 + 细线 + 原生字体 ==========

-- 本文件所有简化坐标均为「距顶部向下」的像素数，魔兽 y 轴向上为正，故统一取负
local function Rect(parent, color, x, y, w, h, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    t:SetTexture(WHITE)
    t:SetVertexColor(color[1], color[2], color[3], color[4] or 1)
    t:SetPoint("TOPLEFT", x, -y)
    t:SetSize(w, h)
    return t
end

local function Card(parent, x, y, w, h, bg, border)
    Rect(parent, border or C_LINE, x, y, w, h, "BACKGROUND")
    return Rect(parent, bg or C_CARD, x + 1, y + 1, w - 2, h - 2, "BACKGROUND")
end

local function Font(parent, text, template, color, x, y, w, h)
    local f = parent:CreateFontString(nil, "ARTWORK", template or "GameFontNormalSmall")
    if color then f:SetTextColor(color[1], color[2], color[3], color[4] or 1) end
    if type(x) == "table" then
        f:SetPoint(x[1], x[2], x[3], x[4], x[5])
    else
        f:SetPoint("TOPLEFT", x, -y)
    end
    if w then f:SetSize(w, h or 18) end
    f:SetText(text or "")
    return f
end

local function Button(parent, label, x, y, w, h, onClick, gold)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b:SetPoint("TOPLEFT", x, -y)
    local bg = Card(b, 0, 0, w, h, gold and C_GOLD_BG or C_CARD,
        gold and C_GOLD or C_LINE)
    local t = Font(b, label, "GameFontNormalSmall", gold and C_GOLD or C_TEXT,
        { "CENTER", b, "CENTER", 0, 0 })
    b:SetScript("OnEnter", function() bg:SetVertexColor(gold and 0.36 or 0.20,
        gold and 0.28 or 0.20, gold and 0.15 or 0.22, 1) end)
    b:SetScript("OnLeave", function() bg:SetVertexColor((gold and C_GOLD_BG or C_CARD)[1],
        (gold and C_GOLD_BG or C_CARD)[2], (gold and C_GOLD_BG or C_CARD)[3], 1) end)
    if onClick then b:SetScript("OnClick", onClick) end
    b.label = t
    return b
end

local function CatMatch(cat, filter)
    if filter == "all" then return true end
    if filter == "cast" then return cat == "cast" or cat == "aura_applied" or cat == "spell_damage" end
    if filter == "missing" then return cat == filter end
    if filter == "ready" then return cat == "ready" or cat == "slot_ready" or cat == "item_ready" end
    if filter == "alert" then
        return cat == "expire" or cat == "missing" or cat == "gone" or cat == "aura_gain"
            or cat == "totem_gone" or cat == "target_missing" or cat == "execute"
    end
    return cat == "aura_end"
end

-- 无 spec 标签 = 三专精通用；有标签则按逗号分隔匹配当前专精
SpecMatch = function(row, spec)
    if not spec then return true end
    local tags = row.spec
    if not tags or tags == "" then return true end
    for tag in string.gmatch(tags, "[^,]+") do
        if tag == spec then return true end
    end
    return false
end

local function SpecName(classId, specId)
    local list = VoiceRemindSpecs and VoiceRemindSpecs[classId]
    if list then
        for _, s in ipairs(list) do if s.id == specId then return s.name end end
    end
    return specId or "全部专精"
end

-- 天赋页顺序与专精映射（泰坦服 3.3.5a；圣骑士为 神圣/防护/惩戒）
local SPEC_TAB_ORDER = {
    Paladin = { "holy", "prot", "retri" },
    Warrior = { "arms", "fury", "prot" },
    Rogue = { "assa", "combat", "sub" },
    Shaman = { "ele", "enh", "resto" },
    DeathKnight = { "blood", "frost", "unholy" },
    Druid = { "balance", "feral", "resto" },
    Mage = { "arcane", "fire", "frost" },
    Priest = { "disc", "holy", "shadow" },
    Warlock = { "aff", "demo", "dest" },
    Hunter = { "bm", "mm", "surv" },
}
local SPEC_TAB_ALIAS = {
    retri = "惩戒", prot = "防护", holy = "神圣", arms = "武器", fury = "狂怒",
    assa = "刺杀", combat = "战斗", sub = "敏锐", ele = "元素", enh = "增强",
    resto = "恢复", blood = "鲜血", frost = "冰霜", unholy = "邪恶",
    balance = "平衡", feral = "野性", arcane = "奥术", fire = "火焰",
    disc = "戒律", shadow = "暗影", aff = "痛苦", demo = "恶魔",
    dest = "毁灭", bm = "兽王", mm = "射击", surv = "生存",
}
local SPEC_TAB_EN = {
    retri = "retribution", prot = "protection", holy = "holy", arms = "arms", fury = "fury",
    assa = "assassination", combat = "combat", sub = "subtlety", ele = "elemental", enh = "enhancement",
    resto = "restoration", blood = "blood", frost = "frost", unholy = "unholy",
    balance = "balance", feral = "feral", arcane = "arcane", fire = "fire",
    disc = "discipline", shadow = "shadow", aff = "affliction", demo = "demonology",
    dest = "destruction", bm = "beast mastery", mm = "marksmanship", surv = "survival",
}
local function DetectSpec()
    if not GetTalentTabInfo or not playerClassId then return nil end
    local list = VoiceRemindSpecs and VoiceRemindSpecs[playerClassId]
    if not list then return nil end
    local nTabs = (GetNumTalentTabs and GetNumTalentTabs()) or 3
    local bestTab, bestPts, activeName = 1, -1, nil
    for i = 1, nTabs do
        local name, _, pts = GetTalentTabInfo(i)
        pts = tonumber(pts) or 0
        if pts > bestPts then
            bestPts, bestTab, activeName = pts, i, name
        end
    end
    if bestPts <= 0 then return nil end
    -- 先按天赋页名称匹配，兼容泰坦服天赋页顺序与中英文客户端；匹配不到再按页序兜底
    if activeName then
        local lowerName = string.lower(activeName)
        for _, s in ipairs(list) do
            local cn = SPEC_TAB_ALIAS[s.id]
            local en = SPEC_TAB_EN[s.id]
            if (cn and (string.find(activeName, cn, 1, true) or string.find(cn, activeName, 1, true)))
                or (en and string.find(lowerName, en, 1, true)) then
                return s.id
            end
        end
    end
    local order = SPEC_TAB_ORDER[playerClassId]
    return order and order[bestTab]
end

local function RefreshStats()
    local active, ncast, nready, nalert = 0, 0, 0, 0
    for _, r in ipairs(rows) do
        if r.class == ui.curClass and SpecMatch(r, ui.curSpec) then
            if not VoiceRemindDB.disabled[r.key] then active = active + 1 end
            if r.cat == "cast" or r.cat == "aura_applied" or r.cat == "spell_damage" then ncast = ncast + 1
            elseif r.cat == "ready" or r.cat == "slot_ready" or r.cat == "item_ready" then nready = nready + 1
            else nalert = nalert + 1 end
        end
    end
    if ui.statNums then
        if ui.curClass then
            ui.statNums[1]:SetText(ncast)
            ui.statNums[2]:SetText(nready)
            ui.statNums[3]:SetText(nalert)
            ui.statNums[4]:SetText(active)
        else
            for i = 1, 4 do ui.statNums[i]:SetText("-") end
        end
    end
    if ui.toggleBtn then
        ui.toggleBtn.label:SetText(VoiceRemindDB.enabled and "|cff9be08a● 语音已开启|r"
            or "|cffff8b8b● 语音已静音|r")
    end
end

local function RefreshClassCounts()
    for _, it in ipairs(ui.navItems) do
        local n = 0
        for _, r in ipairs(rows) do if r.class == it.id then n = n + 1 end end
        if it.count then it.count:SetText(n > 0 and tostring(n) or "待扩展") end
    end
    local specList = (VoiceRemindSpecs and ui.curClass and VoiceRemindSpecs[ui.curClass]) or {}
    for i, it in ipairs(ui.specItems) do
        local sd = specList[i]
        local n = 0
        if sd then
            for _, r in ipairs(rows) do
                if r.class == ui.curClass and SpecMatch(r, sd.id) then n = n + 1 end
            end
        end
        if it.count then it.count:SetText(sd and tostring(n) or "0") end
    end
    for _, it in ipairs(ui.catItems) do
        local n = 0
        for _, r in ipairs(rows) do
            if r.class == ui.curClass and SpecMatch(r, ui.curSpec) and CatMatch(r.cat, it.id) then
                n = n + 1
            end
        end
        if it.count then it.count:SetText(tostring(n)) end
    end
end

local function RefreshNav()
    for _, it in ipairs(ui.navItems) do
        local on = (it.id == ui.curClass)
        it.bg:SetVertexColor(on and C_GOLD_BG[1] or C_CARD[1],
            on and C_GOLD_BG[2] or C_CARD[2], on and C_GOLD_BG[3] or C_CARD[3], 1)
        it.border:SetVertexColor(on and C_GOLD[1] or C_LINE[1],
            on and C_GOLD[2] or C_LINE[2], on and C_GOLD[3] or C_LINE[3], 1)
        it.bar:SetAlpha(on and 1 or 0)
        it.txt:SetTextColor(on and C_GOLD[1] or C_MUTED[1],
            on and C_GOLD[2] or C_MUTED[2], on and C_GOLD[3] or C_MUTED[3])
    end
    local specList = (VoiceRemindSpecs and ui.curClass and VoiceRemindSpecs[ui.curClass]) or {}
    for i, it in ipairs(ui.specItems) do
        local sd = specList[i]
        if sd then
            it.id, it.label = sd.id, sd.name
            it.txt:SetText(sd.name)
        else
            it.id, it.label = nil, ""
            it.txt:SetText("")
        end
        local on = (it.id ~= nil and it.id == ui.curSpec)
        it.bg:SetVertexColor(on and C_GOLD_BG[1] or C_CARD[1],
            on and C_GOLD_BG[2] or C_CARD[2], on and C_GOLD_BG[3] or C_CARD[3], 1)
        it.border:SetVertexColor(on and C_GOLD[1] or C_LINE[1],
            on and C_GOLD[2] or C_LINE[2], on and C_GOLD[3] or C_LINE[3], 1)
        it.bar:SetAlpha(on and 1 or 0)
        it.txt:SetTextColor(on and C_GOLD[1] or C_MUTED[1],
            on and C_GOLD[2] or C_MUTED[2], on and C_GOLD[3] or C_MUTED[3])
    end
    for _, it in ipairs(ui.catItems) do
        local on = (it.id == ui.curCat)
        it.bg:SetVertexColor(on and C_GOLD_BG[1] or C_CARD[1],
            on and C_GOLD_BG[2] or C_CARD[2], on and C_GOLD_BG[3] or C_CARD[3], 1)
        it.border:SetVertexColor(on and C_GOLD[1] or C_LINE[1],
            on and C_GOLD[2] or C_LINE[2], on and C_GOLD[3] or C_LINE[3], 1)
        it.txt:SetTextColor(on and C_GOLD[1] or C_MUTED[1],
            on and C_GOLD[2] or C_MUTED[2], on and C_GOLD[3] or C_MUTED[3])
    end
    local isCommon = (ui.curClass == "Common")
    local showClass = (ui.curClass ~= nil and not isCommon)
    if ui.commonNavBg then
        local on = isCommon
        ui.commonNavBg:SetVertexColor(on and C_GOLD_BG[1] or C_CARD[1],
            on and C_GOLD_BG[2] or C_CARD[2], on and C_GOLD_BG[3] or C_CARD[3], 1)
        ui.commonNavBorder:SetVertexColor(on and C_GOLD[1] or C_LINE[1],
            on and C_GOLD[2] or C_LINE[2], on and C_GOLD[3] or C_LINE[3], 1)
        ui.commonNavBar:SetAlpha(on and 1 or 0)
        ui.commonBtn:SetTextColor(on and C_GOLD[1] or C_MUTED[1],
            on and C_GOLD[2] or C_MUTED[2], on and C_GOLD[3] or C_MUTED[3])
    end
    if ui.headerTitle then
        if isCommon then
            ui.headerTitle:SetText("全职业通用触发提醒")
        elseif showClass then
            local cn = ui.curClass
            for _, c in ipairs(CLASS_ORDER) do if c.id == ui.curClass then cn = c.name end end
            ui.headerTitle:SetText(cn .. " · " .. SpecName(ui.curClass, ui.curSpec))
        else
            ui.headerTitle:SetText("语音提醒 · 请选择职业或通用提醒")
        end
    end
    if ui.headerSub then
        if isCommon then
            ui.headerSub:SetText("全职业通用触发 · 按分类勾选，立即生效")
        elseif showClass then
            local n = 0
            for _, r in ipairs(rows) do if r.class == ui.curClass then n = n + 1 end end
            ui.headerSub:SetText(n .. " 条自带中文语音 · 独立运行")
        else
            ui.headerSub:SetText("从左侧选择通用提醒或职业，查看对应的语音提醒")
        end
    end
    if ui.commonSection then
        if isCommon then ui.commonSection:Show() else ui.commonSection:Hide() end
    end
    if ui.catSection then
        if showClass then ui.catSection:Show() else ui.catSection:Hide() end
    end
    if ui.emptyHint then
        if ui.curClass then ui.emptyHint:Hide() else ui.emptyHint:Show() end
    end
    if ui.listHeader then
        if showClass then ui.listHeader:Show() else ui.listHeader:Hide() end
    end
    if ui.listScroll then
        if showClass then ui.listScroll:Show() else ui.listScroll:Hide() end
    end
    if ui.catBar then
        if showClass then ui.catBar:Show() else ui.catBar:Hide() end
    end
    if ui.statCards then
        for _, c in ipairs(ui.statCards) do
            if showClass then c:Show() else c:Hide() end
        end
    end
    if ui.bottomHint then
        if showClass then ui.bottomHint:Show() else ui.bottomHint:Hide() end
    end
    RefreshCommonStatus()
end

local function RefreshAll()
    RefreshNav()
    RefreshClassCounts()
    RefreshList()
    RefreshStats()
end

local function SelectClass(classId)
    ui.curClass = classId
    ui.curSpec = nil
    local list = VoiceRemindSpecs and VoiceRemindSpecs[classId]
    local saved = playerSpecKey and VoiceRemindDB.spec and VoiceRemindDB.spec[playerSpecKey]
    if list then
        for _, s in ipairs(list) do
            if saved and s.id == saved then ui.curSpec = s.id end
        end
        if not ui.curSpec and list[1] then ui.curSpec = list[1].id end
    end
    if ui.curSpec and playerSpecKey and classId == playerClassId and type(VoiceRemindDB.spec) == "table" then
        VoiceRemindDB.spec[playerSpecKey] = ui.curSpec
    end
    ui.curCat = CAT_FILTER[1].id
    RefreshAll()
end

local function SelectSpec(specId)
    ui.curSpec = specId
    if playerSpecKey and ui.curClass == playerClassId and type(VoiceRemindDB.spec) == "table" then
        VoiceRemindDB.spec[playerSpecKey] = specId
    end
    ui.curCat = CAT_FILTER[1].id
    RefreshAll()
end

local function SyncSpec()
    local detected = DetectSpec()
    if not detected then return end
    if playerSpecKey and type(VoiceRemindDB.spec) == "table" then
        VoiceRemindDB.spec[playerSpecKey] = detected
    end
    if ui.panel and ui.curClass == playerClassId and ui.curSpec ~= detected then
        ui.curSpec = detected
        RefreshAll()
    end
end

RefreshList = function()
    if not ui.listContent then return end
    if #ui.rowFrames == 0 then
        for _, row in ipairs(rows) do
            local f = CreateFrame("Frame", nil, ui.listContent)
            f:SetSize(562, 32)
            local bg = Rect(f, C_CARD, 0, 0, 562, 32, "BACKGROUND")
            bg:SetAlpha(0)
            local sep = Rect(f, C_LINE, 0, 31, 562, 1, "BACKGROUND")
            sep:SetAlpha(0.5)
            local cb = CreateFrame("Button", nil, f)
            cb:SetSize(18, 18)
            cb:SetPoint("LEFT", 8, 0)
            local cbBox = Card(cb, 0, 0, 18, 18, { 0.10, 0.10, 0.12, 1 }, C_LINE)
            local cbMark = Rect(cb, C_GOLD, 4, 4, 10, 10, "ARTWORK")
            local function sync()
                local on = not VoiceRemindDB.disabled[row.key]
                cbMark:SetAlpha(on and 1 or 0)
                cbBox:SetVertexColor(on and 0.25 or 0.10, on and 0.19 or 0.10,
                    on and 0.10 or 0.12, 1)
            end
            sync()
            cb:SetScript("OnClick", function()
                if VoiceRemindDB.disabled[row.key] then VoiceRemindDB.disabled[row.key] = nil
                else VoiceRemindDB.disabled[row.key] = true end
                sync()
                RefreshStats()
            end)
            local cc = CAT_RGB[row.cat] or C_GOLD
            local tagBg = Rect(f, cc, 32, 8, 42, 16, "ARTWORK")
            tagBg:SetAlpha(0.18)
            Font(f, CAT_SHORT[row.cat] or row.cat, "GameFontNormalSmall",
                { cc[1], cc[2], cc[3], 1 }, 34, 8, 38, 16)
            local nmCol = cc
            Font(f, row.text or "", "GameFontNormal", { nmCol[1], nmCol[2], nmCol[3], 1 },
                82, 7, 250, 18)
            local descText = row.desc or (row.spell and row.spell[1] and tostring(row.spell[1]))
            if descText then
                local d = Font(f, descText, "GameFontDisableSmall",
                    row.desc and C_MUTED or C_DIM,
                    { "TOPRIGHT", f, "TOPRIGHT", -68, -9 })
                d:SetSize(150, 18)
                d:SetJustifyH("RIGHT")
            end
            local pb = Button(f, "试听", 502, 5, 52, 22, function()
                PlaySoundFile(SoundPath(row.class, row.file), "Master")
                TriggerWave(row.text or "")
            end)
            pb:ClearAllPoints()
            pb:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -5)
            f:SetScript("OnEnter", function() bg:SetVertexColor(0.20, 0.20, 0.22, 1); bg:SetAlpha(1) end)
            f:SetScript("OnLeave", function() bg:SetAlpha(0) end)
            f.row = row
            f.sync = sync
            f.bg = bg
            f.sep = sep
            ui.rowFrames[#ui.rowFrames + 1] = f
        end
    end
    local list = {}
    for _, f in ipairs(ui.rowFrames) do
        local row = f.row
        if row.class == ui.curClass and SpecMatch(row, ui.curSpec) and CatMatch(row.cat, ui.curCat) then
            list[#list + 1] = f
            f.sync()
        else
            f:Hide()
        end
    end
    for i, f in ipairs(list) do
        f:SetPoint("TOPLEFT", 0, -(i - 1) * 32)
        f:Show()
    end
    ui.    listContent:SetHeight(#list * 32 + 8)
    if ui.listScroll and ui.listScroll.SetVerticalScroll then ui.listScroll:SetVerticalScroll(0) end
    UpdateScrollBar()
end

local function SampleVoice()
    local sample = {
        { "Paladin", "审判.ogg" },
        { "Paladin", "自由好了.ogg" },
        { "Warrior", "盾墙.ogg" },
    }
    local label = { "审判", "自由就绪", "盾墙" }
    for i = 1, 3 do
        local path = SoundPath(sample[i][1], sample[i][2])
        local n, lb = i, label[i]
        local go = function()
            PlaySoundFile(path, "Master")
            TriggerWave(lb)
        end
        if C_Timer and C_Timer.After then C_Timer.After((n - 1) * 1.25, go) else go() end
    end
end

local function BuildPanel()
    ui.panel = CreateFrame("Frame", "VoiceRemindPanel", UIParent)
    ui.panel:SetFrameStrata("DIALOG")
    local sw, sh = 780, 700
    if VoiceRemindDB.size and type(VoiceRemindDB.size) == "table" then
        sw = VoiceRemindDB.size[1] or sw
        sh = VoiceRemindDB.size[2] or sh
    end
    sw = math.max(MIN_W, math.min(MAX_W, sw))
    sh = math.max(MIN_H, math.min(MAX_H, sh))
    ui.panel:SetSize(sw, sh)
    ui.panel:SetMovable(true)
    ui.panel:SetResizable(true)
    ui.panel:EnableMouse(true)
    ui.panel:RegisterForDrag("LeftButton")
    if VoiceRemindDB.pos then
        local p = VoiceRemindDB.pos
        pcall(function() ui.panel:SetPoint(p[1], UIParent, p[1], p[2], p[3]) end)
    else
        ui.panel:SetPoint("CENTER")
    end
    ui.panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    ui.panel:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, _, x, y = self:GetPoint()
        VoiceRemindDB.pos = { p, x, y }
    end)
    ui.panel:SetScript("OnSizeChanged", function() ApplyLayout() end)
    ui.panel:SetScript("OnMouseUp", function(self)
        self:StopMovingOrSizing()
        if ui.resizing then
            ui.resizing = nil
            VoiceRemindDB.size = { self:GetSize() }
        end
    end)
    ui.panel:SetScript("OnHide", function(self) self:StopMovingOrSizing() end)
    if UISpecialFrames then tinsert(UISpecialFrames, "VoiceRemindPanel") end

    ui.bgRect = Rect(ui.panel, C_BG, 0, 0, sw, sh, "BACKGROUND")
    ui.bTop = Rect(ui.panel, C_LINE, 0, 0, sw, 1)
    ui.bBottom = Rect(ui.panel, C_LINE, 0, sh - 1, sw, 1)
    ui.bLeft = Rect(ui.panel, C_LINE, 0, 0, 1, sh)
    ui.bRight = Rect(ui.panel, C_LINE, sw - 1, 0, 1, sh)

    -- 左侧栏 10..170
    ui.sideLine = Rect(ui.panel, C_LINE, 170, 10, 1, 600)
    local icon = ui.panel:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\AddOns\\DaChuiVoice\\Media\\Icon.tga")
    icon:SetSize(32, 32)
    icon:SetPoint("TOPLEFT", 18, -20)
    Font(ui.panel, "大锤语音提醒", "GameFontNormal", C_TEXT, 58, 28)
    Rect(ui.panel, C_LINE, 18, 60, 144, 1)
    Font(ui.panel, "通用", "GameFontNormalSmall", C_MUTED, 20, 66)
    -- 通用提醒：与职业同款按钮，但独立类目
    local cb = CreateFrame("Button", "VoiceRemindCommonNav", ui.panel)
    cb:SetSize(144, 26)
    cb:SetPoint("TOPLEFT", 18, -86)
    ui.commonNavBg = Rect(cb, C_CARD, 1, 1, 142, 24, "BACKGROUND")
    ui.commonNavBorder = Rect(cb, C_LINE, 0, 0, 144, 26, "BACKGROUND")
    ui.commonNavBar = Rect(cb, C_GOLD, 0, 0, 2, 26)
    ui.commonBtn = Font(cb, "", "GameFontNormalSmall", C_MUTED, 12, 5)
    ui.commonNavCount = Font(cb, "", "GameFontDisableSmall", C_GOLD,
        { "TOPRIGHT", cb, "TOPRIGHT", -8, -5 })
    cb:SetScript("OnClick", function() SelectClass("Common") end)
    Rect(ui.panel, C_LINE, 18, 124, 144, 1)
    Font(ui.panel, "职业", "GameFontNormalSmall", C_MUTED, 20, 134)
    for i, c in ipairs(CLASS_ORDER) do
        local y = 154 + (i - 1) * 28
        local b = CreateFrame("Button", nil, ui.panel)
        b:SetSize(144, 26)
        b:SetPoint("TOPLEFT", 18, -y)
        local border = Rect(b, C_LINE, 0, 0, 144, 26, "BACKGROUND")
        local bg = Rect(b, C_CARD, 1, 1, 142, 24, "BACKGROUND")
        local bar = Rect(b, C_GOLD, 0, 0, 2, 26)
        local txt = Font(b, c.name, "GameFontNormalSmall", C_MUTED, 12, 5)
        local hasData = (VoiceRemindTable and VoiceRemindTable[c.id]) ~= nil
        local count = Font(b, hasData and "0" or "待扩展", "GameFontDisableSmall",
            hasData and C_GOLD or C_DIM, { "TOPRIGHT", b, "TOPRIGHT", -8, -5 })
        if hasData then
            b:SetScript("OnClick", function() SelectClass(c.id) end)
        end
        ui.navItems[#ui.navItems + 1] = { id = c.id, bg = bg, border = border,
            bar = bar, txt = txt, count = count }
    end

    -- 专精区：点击职业后才显示，三个专精
    ui.catSection = CreateFrame("Frame", "VoiceRemindCatSection", ui.panel)
    ui.catSection:SetPoint("TOPLEFT", ui.panel, "TOPLEFT", 0, 0)
    ui.catSection:SetSize(sw, sh)
    Rect(ui.catSection, C_LINE, 18, 440, 144, 1)
    Font(ui.catSection, "专精", "GameFontNormalSmall", C_MUTED, 20, 450)
    for i = 1, 3 do
        local y = 470 + (i - 1) * 28
        local b = CreateFrame("Button", nil, ui.catSection)
        b:SetSize(144, 26)
        b:SetPoint("TOPLEFT", 18, -y)
        local border = Rect(b, C_LINE, 0, 0, 144, 26, "BACKGROUND")
        local bg = Rect(b, C_CARD, 1, 1, 142, 24, "BACKGROUND")
        local bar = Rect(b, C_GOLD, 0, 0, 2, 26)
        local txt = Font(b, "", "GameFontNormalSmall", C_MUTED, 12, 5)
        local count = Font(b, "0", "GameFontDisableSmall", C_GOLD,
            { "TOPRIGHT", b, "TOPRIGHT", -8, -5 })
        local item = { id = nil, bg = bg, border = border, bar = bar,
            txt = txt, count = count }
        b:SetScript("OnClick", function()
            if item.id then SelectSpec(item.id) end
        end)
        ui.specItems[#ui.specItems + 1] = item
    end
    -- 音色区与左下角按钮（设置 / 关于）：随窗口高度贴底排列
    ui.voiceLine = Rect(ui.panel, C_LINE, 18, sh - 140, 144, 1)
    ui.voiceLabel = Font(ui.panel, "当前音色", "GameFontNormalSmall", C_MUTED, 20, sh - 136)
    ui.voiceDisplay = Font(ui.panel, "", "GameFontNormal", C_GOLD, 20, sh - 120)
    ui.voiceBtn = Button(ui.panel, "更换音色", 18, sh - 100, 144, 26, function()
        RefreshVoiceLabel()
        if ui.voicePopup then ui.voicePopup:Show() end
    end)
    ui.settingsBtn = Button(ui.panel, "设置", 18, sh - 68, 144, 26, function()
        if ui.settingsPopup then ui.settingsPopup:Show() end
    end)
    ui.aboutBtn = Button(ui.panel, "关于", 18, sh - 36, 144, 26, function()
        if ui.aboutPopup then ui.aboutPopup:Show() end
    end)

    -- 右侧主区 182..770
    ui.headerTitle = Font(ui.panel, "语音提醒 · 请选择职业", "GameFontNormalLarge", C_TEXT, 188, 20, 340, 26)
    ui.headerSub = Font(ui.panel, "从左侧选择一个职业，查看对应的技能语音提醒",
        "GameFontDisableSmall", C_MUTED, 188, 46)
    Button(ui.panel, "-", 546, 22, 26, 28, function() ApplyScale(-0.1) end)
    ui.scaleText = Font(ui.panel, "100%", "GameFontNormalSmall", C_TEXT,
        { "CENTER", ui.panel, "TOPLEFT", 602, -36 })
    Button(ui.panel, "+", 632, 22, 26, 28, function() ApplyScale(0.1) end)
    Button(ui.panel, "测试语音", 666, 22, 86, 28, SampleVoice, true)
    ui.waveBar = Rect(ui.panel, C_GOLD, 182, 59, sw - 182, 2, "OVERLAY")
    ui.waveBar:SetAlpha(0)
    ui.rLine1 = Rect(ui.panel, C_LINE, 182, 62, sw - 182, 1)

    local statNames = { "施放", "就绪", "提醒", "启用" }
    ui.statNums, ui.statCards = {}, {}
    for i = 1, 4 do
        local x = 188 + (i - 1) * 146
        local card = CreateFrame("Frame", nil, ui.panel)
        card:SetSize(134, 60)
        card:SetPoint("TOPLEFT", x, -74)
        Card(card, 0, 0, 134, 60, C_CARD, C_LINE)
        ui.statNums[i] = Font(card, "-", "GameFontNormalLarge", C_TEXT, 12, 8, 110, 26)
        Font(card, statNames[i], "GameFontDisableSmall", C_MUTED, 12, 37)
        ui.statCards[i] = card
    end
    ui.rLine2 = Rect(ui.panel, C_LINE, 182, 146, sw - 182, 1)
    -- 类别条：统计卡片行下方
    ui.catBar = CreateFrame("Frame", "VoiceRemindCatBar", ui.panel)
    ui.catBar:SetPoint("TOPLEFT", ui.panel, "TOPLEFT", 0, 0)
    ui.catBar:SetSize(sw, sh)
    ui.catItems = {}
    for i, c in ipairs(CAT_FILTER) do
        local b = CreateFrame("Button", nil, ui.catBar)
        b:SetSize(110, 28)
        local border = Rect(b, C_LINE, 0, 0, 110, 28, "BACKGROUND")
        local bg = Rect(b, C_CARD, 1, 1, 108, 26, "BACKGROUND")
        local txt = Font(b, c.name, "GameFontNormalSmall", C_MUTED, 10, 6, 74, 18)
        local count = Font(b, "0", "GameFontDisableSmall", C_GOLD,
            { "TOPRIGHT", b, "TOPRIGHT", -8, -5 })
        local item = { id = c.id, bg = bg, border = border, txt = txt,
            count = count, btn = b }
        b:SetScript("OnClick", function()
            ui.curCat = c.id
            RefreshNav()
            RefreshList()
        end)
        ui.catItems[#ui.catItems + 1] = item
    end

    ui.listHeader = CreateFrame("Frame", "VoiceRemindListHeader", ui.panel)
    ui.listHeader:SetPoint("TOPLEFT", ui.panel, "TOPLEFT", 0, 0)
    ui.listHeader:SetSize(sw, sh)
    Font(ui.listHeader, "提醒条目", "GameFontNormalSmall", C_MUTED, 188, 188)
    ui.waveLabel = Font(ui.listHeader, "", "GameFontNormalSmall", C_GOLD, 276, 187, 250, 18)
    ui.listHint = Font(ui.listHeader, "勾选启用", "GameFontDisableSmall", C_DIM, 0, 188)
    ui.listHint:SetSize(80, 18)
    ui.listHint:SetJustifyH("RIGHT")
    ui.emptyHint = Font(ui.panel, "从左侧选择职业以查看语音提醒", "GameFontNormal",
        C_MUTED, { "CENTER", ui.panel, "TOPLEFT", 476, -340 })
    ui.emptyHint:SetJustifyH("CENTER")

    ui.listScroll = CreateFrame("ScrollFrame", "VoiceRemindListScroll", ui.panel)
    ui.listScroll:SetSize(sw - 208, sh - 216 - 62)
    ui.listScroll:SetPoint("TOPLEFT", 188, -216)
    ui.listScroll:EnableMouseWheel(true)
    ui.listContent = CreateFrame("Frame", "VoiceRemindListContent", ui.listScroll)
    ui.listContent:SetSize(sw - 210, 1)
    ui.listScroll:SetScrollChild(ui.listContent)
    ui.listScroll:SetScript("OnMouseWheel", function(self, delta)
        local max = ui.listContent:GetHeight() - (ui.panel:GetHeight() - 216 - 62)
        if max < 0 then max = 0 end
        local v = self:GetVerticalScroll() - delta * 48
        if v < 0 then v = 0 elseif v > max then v = max end
        self:SetVerticalScroll(v)
        UpdateScrollBar()
    end)

    -- 自定义纵向滚动条：轨道点击 + 滑块拖动，与滚轮同步
    ui.sbTrack = CreateFrame("Button", "VoiceRemindScrollTrack", ui.panel)
    ui.sbTrack:SetSize(10, sh - 216 - 62)
    ui.sbTrack:SetPoint("TOPLEFT", sw - 16, -(216))
    ui.sbTrack:EnableMouse(true)
    Rect(ui.sbTrack, C_CARD, 0, 0, 10, sh - 216 - 62, "BACKGROUND")
    ui.sbThumb = CreateFrame("Button", "VoiceRemindScrollThumb", ui.sbTrack)
    ui.sbThumb:SetSize(10, 40)
    ui.sbThumb:SetPoint("TOPLEFT", 0, 0)
    ui.sbThumb:EnableMouse(true)
    ui.sbThumb:RegisterForDrag("LeftButton")
    ui.sbThumbBg = Rect(ui.sbThumb, C_MUTED, 1, 0, 8, 40)
    ui.sbThumbBg:SetVertexColor(0.45, 0.45, 0.52, 1)
    ui.sbThumb:SetScript("OnEnter", function() ui.sbThumbBg:SetVertexColor(C_GOLD[1], C_GOLD[2], C_GOLD[3], 1) end)
    ui.sbThumb:SetScript("OnLeave", function() ui.sbThumbBg:SetVertexColor(0.45, 0.45, 0.52, 1) end)
    ui.sbThumb:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        local _, y = GetCursorPosition()
        local s = ui.panel:GetEffectiveScale() or 1
        ui.sbDragging = true
        ui.sbStartY = y / s
        ui.sbStartScroll = ui.listScroll:GetVerticalScroll()
    end)
    ui.sbThumb:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" then ui.sbDragging = nil end
    end)
    ui.sbThumb:SetScript("OnDragStop", function() ui.sbDragging = nil end)
    ui.sbTrack:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        local lh = ui.panel:GetHeight() - 216 - 62
        local max = ui.listContent:GetHeight() - lh
        if max <= 0 then return end
        local _, my = self:GetMousePosition()
        local ratio = (self:GetHeight() - my) / lh
        if ratio < 0 then ratio = 0 elseif ratio > 1 then ratio = 1 end
        ui.listScroll:SetVerticalScroll(ratio * max)
        UpdateScrollBar()
    end)

    ui.rLine3 = Rect(ui.panel, C_LINE, 182, sh - 62, sw - 182, 1)
    ui.bottomHint = Font(ui.panel, "10 职业已内置 · 通用 + 专精语音提醒", "GameFontDisableSmall",
        C_DIM, 190, sh - 20)
    ui.toggleBtn = Button(ui.panel, "● 语音已开启", 430, sh - 50, 116, 26, function()
        if ui.curClass == "Common" then
            VoiceRemindDB.commonEnabled = not VoiceRemindDB.commonEnabled
            RefreshCommonStatus()
        else
            VoiceRemindDB.enabled = not VoiceRemindDB.enabled
            RefreshStats()
        end
    end)
    ui.bAllOn = Button(ui.panel, "全部启用", 554, sh - 50, 94, 26, function()
        if ui.curClass == "Common" then
            for k in pairs(VoiceRemindDB.commonDisabled) do VoiceRemindDB.commonDisabled[k] = nil end
            RefreshCommonList(); RefreshCommonStatus()
        else
            for k in pairs(VoiceRemindDB.disabled) do VoiceRemindDB.disabled[k] = nil end
            RefreshList(); RefreshStats()
        end
    end)
    ui.bAllOff = Button(ui.panel, "全部静音", 656, sh - 50, 94, 26, function()
        if ui.curClass == "Common" then
            for _, r in ipairs(rows) do
                if r.class == "Common" then VoiceRemindDB.commonDisabled[r.key] = true end
            end
            RefreshCommonList(); RefreshCommonStatus()
        else
            for _, r in ipairs(rows) do VoiceRemindDB.disabled[r.key] = true end
            RefreshList(); RefreshStats()
        end
    end)

    -- 右下角拖拽缩放手柄（大命中区 + 高帧层级，避免被底栏/滚动区抢走鼠标）
    ui.grip = CreateFrame("Button", "VoiceRemindResizeGrip", ui.panel)
    ui.grip:SetSize(34, 34)
    ui.grip:SetPoint("TOPLEFT", ui.panel, "TOPLEFT", sw - 36, -(sh - 36))
    ui.grip:SetFrameLevel(ui.panel:GetFrameLevel() + 20)
    ui.grip:EnableMouse(true)
    local gripBg = Rect(ui.grip, C_CARD, 0, 0, 34, 34, "BACKGROUND")
    gripBg:SetAlpha(0)
    for k = 0, 3 do
        local dot = Rect(ui.grip, C_GOLD, 8 + k * 5, 24 - k * 5, 3, 3)
        dot:SetAlpha(0.8)
    end
    ui.grip:SetScript("OnEnter", function() gripBg:SetAlpha(0.9) end)
    ui.grip:SetScript("OnLeave", function() gripBg:SetAlpha(0) end)
    ui.grip:SetScript("OnMouseDown", function(self, button)
        if button == "LeftButton" then
            local x, y = GetCursorPosition()
            local s = ui.panel:GetEffectiveScale() or 1
            ui.rsX, ui.rsY = x / s, y / s
            ui.rsW, ui.rsH = ui.panel:GetSize()
            ui.resizing = true
        end
    end)
    ui.grip:SetScript("OnDragStart", nil)
    ui.grip:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" and ui.resizing then
            ui.resizing = nil
            VoiceRemindDB.size = { ui.panel:GetSize() }
        end
    end)

    RefreshNav()
    RefreshClassCounts()
    RefreshList()
    RefreshStats()
    RefreshVoiceLabel()
    BuildVoicePopup()
    BuildCommonSection()
    ApplyScale()
    ApplyLayout()
    RefreshCommonStatus()
    ui.panel:Hide()
end

BuildVoicePopup = function()
    local H = 80 + #VOICE_OPTS * 34 + 42
    local p = CreateFrame("Frame", "VoiceRemindVoicePopup", UIParent)
    p:SetFrameStrata("FULLSCREEN_DIALOG")
    p:SetFrameLevel(ui.panel:GetFrameLevel() + 50)
    p:SetSize(430, H)
    p:SetPoint("CENTER", ui.panel, "CENTER")
    p:SetMovable(true)
    p:EnableMouse(true)
    p:RegisterForDrag("LeftButton")
    p:SetScript("OnDragStart", function(self) self:StartMoving() end)
    p:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    if UISpecialFrames then tinsert(UISpecialFrames, "VoiceRemindVoicePopup") end
    Rect(p, C_BG, 0, 0, 430, H, "BACKGROUND")
    Rect(p, C_LINE, 0, 0, 430, 1)
    Rect(p, C_LINE, 0, H - 1, 430, 1)
    Rect(p, C_LINE, 0, 0, 1, H)
    Rect(p, C_LINE, 429, 0, 1, H)
    Font(p, "更换音色", "GameFontNormalLarge", C_TEXT, 18, 16)
    Font(p, "两种加快音色已内置，选用后立即生效，无需重刷文件",
        "GameFontDisableSmall", C_MUTED, 18, 44, 396, 18)
    Rect(p, C_LINE, 18, 68, 394, 1)
    ui.voiceMarks = {}
    for i, v in ipairs(VOICE_OPTS) do
        local y = 78 + (i - 1) * 34
        Card(p, 18, y, 394, 30, C_CARD, C_LINE)
        ui.voiceMarks[i] = Rect(p, C_GOLD, 22, y + 6, 3, 18, "OVERLAY")
        Font(p, v.name, "GameFontNormalSmall", C_TEXT, 34, y + 7, 100, 18)
        Font(p, v.desc, "GameFontDisableSmall", C_MUTED, 140, y + 7, 210, 18)
        Button(p, "选用", 348, y + 4, 56, 22, function()
            VoiceRemindDB.voiceChoice = v.id
            RefreshVoiceLabel()
            DEFAULT_CHAT_FRAME:AddMessage("|cff33ccff大锤语音提醒|r 已切换音色为「" ..
                v.name .. "」，即时生效")
            p:Hide()
        end, true)
    end
    Rect(p, C_LINE, 18, H - 32, 394, 1)
    Button(p, "关闭", 336, H - 26, 76, 20, function() p:Hide() end)
    ui.voicePopup = p
    RefreshVoiceLabel()
    p:Hide()
end

UpdateMinimapPos = function()
    if not ui.minimapBtn or not Minimap then return end
    local rad = math.rad(VoiceRemindDB.minimapAngle or 225)
    ui.minimapBtn:ClearAllPoints()
    ui.minimapBtn:SetPoint("CENTER", Minimap, "CENTER",
        math.cos(rad) * 76, math.sin(rad) * 76)
end

UpdateMinimapIcon = function()
    if not ui.minimapBtn then return end
    if VoiceRemindDB.showMinimapIcon then
        UpdateMinimapPos()
        ui.minimapBtn:Show()
    else
        ui.minimapBtn:Hide()
    end
    if ui.minimapCheck then ui.minimapCheck:SetAlpha(VoiceRemindDB.showMinimapIcon and 1 or 0) end
end

local function BuildMinimapIcon()
    if not Minimap then return end
    local btn = CreateFrame("Button", "VoiceRemindMinimapButton", Minimap)
    btn:SetSize(32, 32)
    btn:SetFrameStrata("MEDIUM")
    btn:SetFrameLevel(8)
    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\AddOns\\DaChuiVoice\\Media\\Icon.tga")
    icon:SetSize(24, 24)
    icon:SetPoint("CENTER")
    local border = btn:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(52, 52)
    border:SetPoint("TOPLEFT")
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:RegisterForDrag("LeftButton")
    btn:SetScript("OnClick", function(self, button)
        if button == "RightButton" then
            VoiceRemindDB.enabled = not VoiceRemindDB.enabled
            RefreshStats()
            DEFAULT_CHAT_FRAME:AddMessage("|cff33ccff大锤语音提醒|r " ..
                (VoiceRemindDB.enabled and "已开启" or "已关闭"))
        else
            if ui.panel and ui.panel:IsShown() then ui.panel:Hide() else ui.panel:Show() end
        end
    end)
    btn:SetScript("OnDragStart", function() ui.minimapDragging = true end)
    btn:SetScript("OnDragStop", function() ui.minimapDragging = nil end)
    btn:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("大锤语音提醒")
        GameTooltip:AddLine("左键：打开设置  |  右键：开关语音  |  拖动：移动图标",
            0.85, 0.70, 0.36)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    ui.minimapBtn = btn
    UpdateMinimapIcon()
end

BuildSettingsPopup = function()
    local p = CreateFrame("Frame", "VoiceRemindSettingsPopup", UIParent)
    p:SetFrameStrata("FULLSCREEN_DIALOG")
    p:SetFrameLevel((ui.panel and ui.panel:GetFrameLevel() or 1) + 50)
    local H = 128
    p:SetSize(430, H)
    p:SetPoint("CENTER", ui.panel or UIParent, "CENTER")
    p:SetMovable(true)
    p:EnableMouse(true)
    p:RegisterForDrag("LeftButton")
    p:SetScript("OnDragStart", function(self) self:StartMoving() end)
    p:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    if UISpecialFrames then tinsert(UISpecialFrames, "VoiceRemindSettingsPopup") end
    Rect(p, C_BG, 0, 0, 430, H, "BACKGROUND")
    Rect(p, C_LINE, 0, 0, 430, 1)
    Rect(p, C_LINE, 0, H - 1, 430, 1)
    Rect(p, C_LINE, 0, 0, 1, H)
    Rect(p, C_LINE, 429, 0, 1, H)
    Font(p, "设置", "GameFontNormalLarge", C_TEXT, 18, 16)
    Rect(p, C_LINE, 18, 48, 394, 1)
    Card(p, 18, 60, 394, 34, C_CARD, C_LINE)
    Rect(p, C_LINE, 30, 68, 18, 18, "OVERLAY")
    ui.minimapCheck = Rect(p, C_GOLD, 34, 72, 10, 10, "OVERLAY")
    Font(p, "显示小地图图标", "GameFontNormalSmall", C_TEXT, 60, 69, 180, 18)
    Font(p, "可拖动图标调整位置", "GameFontDisableSmall", C_MUTED, 240, 70, 160, 18)
    local rowBtn = CreateFrame("Button", nil, p)
    rowBtn:SetSize(394, 34)
    rowBtn:SetPoint("TOPLEFT", 18, -60)
    rowBtn:SetScript("OnClick", function()
        VoiceRemindDB.showMinimapIcon = not VoiceRemindDB.showMinimapIcon
        UpdateMinimapIcon()
    end)
    Rect(p, C_LINE, 18, H - 32, 394, 1)
    Button(p, "关闭", 336, H - 26, 76, 20, function() p:Hide() end)
    ui.settingsPopup = p
    UpdateMinimapIcon()
    p:Hide()
end

BuildAboutPopup = function()
    local W, H = 560, 430
    local p = CreateFrame("Frame", "VoiceRemindAboutPopup", UIParent)
    p:SetFrameStrata("FULLSCREEN_DIALOG")
    p:SetFrameLevel((ui.panel and ui.panel:GetFrameLevel() or 1) + 50)
    p:SetSize(W, H)
    p:SetPoint("CENTER", ui.panel or UIParent, "CENTER")
    p:SetMovable(true)
    p:EnableMouse(true)
    p:RegisterForDrag("LeftButton")
    p:SetScript("OnDragStart", function(self) self:StartMoving() end)
    p:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    if UISpecialFrames then tinsert(UISpecialFrames, "VoiceRemindAboutPopup") end
    Rect(p, C_BG, 0, 0, W, H, "BACKGROUND")
    Rect(p, C_LINE, 0, 0, W, 1)
    Rect(p, C_LINE, 0, H - 1, W, 1)
    Rect(p, C_LINE, 0, 0, 1, H)
    Rect(p, C_LINE, W - 1, 0, 1, H)
    Font(p, "关于", "GameFontNormalLarge", C_GOLD, 18, 16)
    Font(p, "大锤语音提醒 · 时光服独立语音提醒", "GameFontNormalSmall", C_TEXT, 18, 50, W - 36, 18)
    Rect(p, C_LINE, 18, 76, W - 36, 1)
    local about = Font(p,
        "自带 10 职业与全职业通用中文语音，按冷却与增益状态播报，不依赖外部语音包。\n\n" ..
        "|cffd9b45c免责声明|r\n" ..
        "1. 本插件为个人自制的游戏辅助提醒工具，仅调用游戏公开的只读接口读取技能冷却与增益状态，并播放自带音频；不修改游戏程序，不采集或上传玩家数据，不含付费、广告或第三方脚本。\n" ..
        "2. 语音由 TTS 合成（晓伊/晓晓音色）、图标为自制素材，仅供个人娱乐。若相关素材涉及权利争议，请停止使用并删除本插件，本人不承担由此产生的任何责任。\n" ..
        "3. 提醒仅供参考，可能因网络延迟、客户端缓存、插件冲突或服务器改动而与实际情况存在偏差。因依赖提醒或误操作导致的战斗结果、装备与角色损失，由使用者自行承担。\n" ..
        "4. 本插件按「现状」提供，不附带任何明示或默示担保。请自行遵守游戏运营方的用户协议与插件规范；因安装、使用或传播本插件，以及使用被他人篡改的文件所产生的账号风险与后果，均由使用者自行承担。",
        "GameFontDisableSmall", C_MUTED, 18, 88, W - 36, H - 142)
    if about and about.SetJustifyH then about:SetJustifyH("LEFT") end
    Rect(p, C_LINE, 18, H - 44, W - 36, 1)
    Button(p, "关闭", W - 94, H - 38, 76, 24, function() p:Hide() end)
    ui.aboutPopup = p
    p:Hide()
end

UpdateScrollBar = function()
    if not ui.sbThumb or not ui.sbTrack or not ui.listScroll or not ui.listContent then return end
    local lh = ui.panel:GetHeight() - 216 - 62
    local ch = ui.listContent:GetHeight()
    local max = ch - lh
    if max < 0 then max = 0 end
    local thumbH = lh
    if ch > lh and ch > 0 then
        thumbH = math.max(28, math.floor(lh * lh / ch + 0.5))
    end
    if thumbH > lh then thumbH = lh end
    local v = ui.listScroll:GetVerticalScroll()
    local ratio = (max > 0) and (v / max) or 0
    local off = math.floor(ratio * (lh - thumbH) + 0.5)
    ui.sbThumb:SetSize(10, thumbH)
    ui.sbThumb:SetPoint("TOPLEFT", 0, -off)
    ui.sbThumbBg:SetSize(8, thumbH)
end

local function CommonFilterMatch(group, filter)
    return group == filter
end

RefreshCommonList = function()
    if not ui.commonContent then return end
    local list = {}
    for _, row in ipairs(rows) do
        if row.class == "Common" and CommonFilterMatch(row.group, ui.commonFilter) then
            list[#list + 1] = row
        end
    end
    if #ui.commonRows == 0 then
        for _, row in ipairs(rows) do
            if row.class == "Common" then
                local f = CreateFrame("Frame", nil, ui.commonContent)
                f:SetSize(562, 32)
                local bg = Rect(f, C_CARD, 0, 0, 562, 32, "BACKGROUND")
                bg:SetAlpha(0)
                local sep = Rect(f, C_LINE, 0, 31, 562, 1, "BACKGROUND")
                sep:SetAlpha(0.5)
                local cb = CreateFrame("Button", nil, f)
                cb:SetSize(18, 18)
                cb:SetPoint("LEFT", 8, 0)
                local box = Card(cb, 0, 0, 18, 18, { 0.10, 0.10, 0.12, 1 }, C_LINE)
                local mark = Rect(cb, C_GOLD, 4, 4, 10, 10)
                local function sync()
                    local on = not VoiceRemindDB.commonDisabled[row.key]
                    mark:SetAlpha(on and 1 or 0)
                    box:SetVertexColor(on and 0.25 or 0.10, on and 0.19 or 0.10,
                        on and 0.10 or 0.12, 1)
                end
                sync()
                cb:SetScript("OnClick", function()
                    if VoiceRemindDB.commonDisabled[row.key] then
                        VoiceRemindDB.commonDisabled[row.key] = nil
                    else
                        VoiceRemindDB.commonDisabled[row.key] = true
                    end
                    sync()
                    RefreshCommonStatus()
                end)
                local cc = CAT_RGB[row.cat] or C_GOLD
                local tagBg = Rect(f, cc, 32, 8, 42, 16, "ARTWORK")
                tagBg:SetAlpha(0.18)
                Font(f, COMMON_TAG_SHORT[row.group] or "通用", "GameFontNormalSmall",
                    { cc[1], cc[2], cc[3], 1 }, 34, 8, 38, 16)
                Font(f, row.text or "", "GameFontNormal", { cc[1], cc[2], cc[3], 1 },
                    82, 7, 250, 18)
                local descText = (row.spell and row.spell[1] and tostring(row.spell[1]))
                    or COMMON_TAG_SHORT[row.group] or row.group
                if descText then
                    local d = Font(f, descText, "GameFontDisableSmall", C_DIM,
                        { "TOPRIGHT", f, "TOPRIGHT", -68, -9 })
                    d:SetSize(150, 18)
                    d:SetJustifyH("RIGHT")
                    f.descFont = d
                end
                local pb = Button(f, "试听", 502, 5, 52, 22, function()
                    PlaySoundFile(SoundPath("Common", row.file), "Master")
                    TriggerWave(row.text or "")
                end)
                pb:ClearAllPoints()
                pb:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -5)
                f.pb = pb
                f:SetScript("OnEnter", function() bg:SetVertexColor(0.20, 0.20, 0.22, 1); bg:SetAlpha(1) end)
                f:SetScript("OnLeave", function() bg:SetAlpha(0) end)
                f.sync = sync
                f.bg = bg
                f.sep = sep
                f.row = row
                ui.commonRows[#ui.commonRows + 1] = f
            end
        end
    end
    local visible = {}
    for _, f in ipairs(ui.commonRows) do
        local row = f.row
        local show = false
        for _, r in ipairs(list) do if r == row then show = true; break end end
        if show then
            f.sync()
            visible[#visible + 1] = f
        else
            f:Hide()
        end
    end
    for i, f in ipairs(visible) do
        f:SetPoint("TOPLEFT", 0, -(i - 1) * 32)
        f:Show()
    end
    ui.commonContent:SetHeight(#visible * 32 + 8)
    if ui.commonScroll then ui.commonScroll:SetVerticalScroll(0) end
    UpdateCommonScrollBar()
end

BuildCommonSection = function()
    local p = CreateFrame("Frame", "VoiceRemindCommonSection", ui.panel)
    p:SetPoint("TOPLEFT", ui.panel, "TOPLEFT", 0, 0)
    p:SetSize(ui.panel:GetWidth(), ui.panel:GetHeight())
    -- 统计卡片：与职业视图同款同坐标
    local commonStatNames = { "附魔", "装备", "增益", "启用" }
    ui.commonStatNums = {}
    for i = 1, 4 do
        local x = 188 + (i - 1) * 146
        local card = CreateFrame("Frame", nil, p)
        card:SetSize(134, 60)
        card:SetPoint("TOPLEFT", x, -74)
        Card(card, 0, 0, 134, 60, C_CARD, C_LINE)
        ui.commonStatNums[i] = Font(card, "-", "GameFontNormalLarge", C_TEXT, 12, 8, 110, 26)
        Font(card, commonStatNames[i], "GameFontDisableSmall", C_MUTED, 12, 37)
    end
    Rect(p, C_LINE, 182, 146, ui.panel:GetWidth() - 182, 1)
    local groups = { "武器附魔", "装备与武器特效", "团队增益与援助",
        "消耗品与爆发", "状态与提示", "套装效果" }
    ui.commonFilterBtns = {}
    ui.commonFilterOrder = {}
    local n = #groups
    local bw = math.floor((ui.panel:GetWidth() - 196 - 6 * (n - 1)) / n)
    for i, g in ipairs(groups) do
        local b = Button(p, g, 188 + (i - 1) * (bw + 6), 152, bw, 28, function()
            ui.commonFilter = g
            RefreshCommonList()
            RefreshCommonStatus()
        end)
        ui.commonFilterBtns[g] = b
        ui.commonFilterOrder[i] = b
    end
    Font(p, "提醒条目", "GameFontNormalSmall", C_MUTED, 188, 188)
    ui.commonCount = Font(p, "", "GameFontDisableSmall", C_DIM,
        { "TOPRIGHT", p, "TOPRIGHT", -18, -189 })
    ui.commonScroll = CreateFrame("ScrollFrame", "VoiceRemindCommonScroll", p)
    ui.commonScroll:SetSize(ui.panel:GetWidth() - 208, ui.panel:GetHeight() - 216 - 62)
    ui.commonScroll:SetPoint("TOPLEFT", 188, -216)
    ui.commonScroll:EnableMouseWheel(true)
    ui.commonContent = CreateFrame("Frame", "VoiceRemindCommonContent", ui.commonScroll)
    ui.commonContent:SetSize(ui.panel:GetWidth() - 210, 1)
    ui.commonScroll:SetScrollChild(ui.commonContent)
    ui.commonScroll:SetScript("OnMouseWheel", function(self, delta)
        local max = ui.commonContent:GetHeight() - self:GetHeight()
        if max < 0 then max = 0 end
        local v = self:GetVerticalScroll() - delta * 48
        if v < 0 then v = 0 elseif v > max then v = max end
        self:SetVerticalScroll(v)
        UpdateCommonScrollBar()
    end)
    ui.commonTrack = CreateFrame("Button", "VoiceRemindCommonTrack", p)
    ui.commonTrack:SetSize(10, ui.panel:GetHeight() - 216 - 62)
    ui.commonTrack:SetPoint("TOPLEFT", ui.panel:GetWidth() - 22, -216)
    ui.commonTrack:EnableMouse(true)
    ui.commonTrackBg = Rect(ui.commonTrack, C_CARD, 0, 0, 10, ui.commonTrack:GetHeight(), "BACKGROUND")
    ui.commonThumb = CreateFrame("Button", "VoiceRemindCommonThumb", ui.commonTrack)
    ui.commonThumb:SetSize(10, 40)
    ui.commonThumb:SetPoint("TOPLEFT", 0, 0)
    ui.commonThumb:EnableMouse(true)
    ui.commonThumb:RegisterForDrag("LeftButton")
    ui.commonThumbBg = Rect(ui.commonThumb, C_MUTED, 1, 0, 8, 40)
    ui.commonThumbBg:SetVertexColor(0.45, 0.45, 0.52, 1)
    ui.commonThumb:SetScript("OnEnter", function()
        ui.commonThumbBg:SetVertexColor(C_GOLD[1], C_GOLD[2], C_GOLD[3], 1)
    end)
    ui.commonThumb:SetScript("OnLeave", function()
        ui.commonThumbBg:SetVertexColor(0.45, 0.45, 0.52, 1)
    end)
    ui.commonThumb:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        local _, y = GetCursorPosition()
        local s = ui.panel:GetEffectiveScale() or 1
        ui.commonDrag = true
        ui.commonStartY = y / s
        ui.commonStartScroll = ui.commonScroll:GetVerticalScroll()
    end)
    ui.commonThumb:SetScript("OnMouseUp", function(self, button)
        if button == "LeftButton" then ui.commonDrag = nil end
    end)
    ui.commonThumb:SetScript("OnDragStop", function() ui.commonDrag = nil end)
    ui.commonTrack:SetScript("OnMouseDown", function(self, button)
        if button ~= "LeftButton" then return end
        local max = ui.commonContent:GetHeight() - ui.commonScroll:GetHeight()
        if max <= 0 then return end
        local _, my = self:GetMousePosition()
        local ratio = (self:GetHeight() - my) / self:GetHeight()
        if ratio < 0 then ratio = 0 elseif ratio > 1 then ratio = 1 end
        ui.commonScroll:SetVerticalScroll(ratio * max)
        UpdateCommonScrollBar()
    end)
    ui.commonSection = p
    RefreshCommonList()
    RefreshCommonStatus()
    p:Hide()
end

UpdateCommonScrollBar = function()
    if not ui.commonThumb or not ui.commonContent or not ui.commonScroll then return end
    local lh = ui.commonScroll:GetHeight()
    local ch = ui.commonContent:GetHeight()
    local max = ch - lh
    if max < 0 then max = 0 end
    local thumbH = lh
    if ch > lh and ch > 0 then thumbH = math.max(28, math.floor(lh * lh / ch + 0.5)) end
    if thumbH > lh then thumbH = lh end
    local v = ui.commonScroll:GetVerticalScroll()
    local ratio = (max > 0) and (v / max) or 0
    local off = math.floor(ratio * (lh - thumbH) + 0.5)
    ui.commonThumb:SetSize(10, thumbH)
    ui.commonThumb:SetPoint("TOPLEFT", 0, -off)
    ui.commonThumbBg:SetSize(8, thumbH)
end

RefreshCommonStatus = function()
    local active, total, nEnchant, nGear, nBuff = 0, 0, 0, 0, 0
    for _, r in ipairs(rows) do
        if r.class == "Common" then
            total = total + 1
            if not VoiceRemindDB.commonDisabled[r.key] then active = active + 1 end
            if r.group == "武器附魔" then nEnchant = nEnchant + 1
            elseif r.group == "装备与武器特效" then nGear = nGear + 1
            else nBuff = nBuff + 1 end
        end
    end
    if ui.commonStatNums then
        ui.commonStatNums[1]:SetText(nEnchant)
        ui.commonStatNums[2]:SetText(nGear)
        ui.commonStatNums[3]:SetText(nBuff)
        ui.commonStatNums[4]:SetText(active)
    end
    if ui.commonBtn then ui.commonBtn:SetText("通用提醒") end
    if ui.commonNavCount then
        ui.commonNavCount:SetText(VoiceRemindDB.commonEnabled and
            (active .. "/" .. total) or "静音")
    end
    if ui.toggleBtn and ui.curClass == "Common" then
        ui.toggleBtn.label:SetText(VoiceRemindDB.commonEnabled and
            "|cff9be08a● 通用已开启|r" or "|cffff8b8b● 通用已静音|r")
    end
    if ui.commonCount then
        ui.commonCount:SetText("勾选启用")
    end
    if ui.commonFilterBtns then
        for g, b in pairs(ui.commonFilterBtns) do
            local on = (g == ui.commonFilter)
            local col = on and C_GOLD or C_LINE
            local bg = on and C_GOLD_BG or C_CARD
            b.label:SetTextColor(on and C_GOLD[1] or C_MUTED[1],
                on and C_GOLD[2] or C_MUTED[2], on and C_GOLD[3] or C_MUTED[3])
        end
    end
end

ApplyLayout = function()
    if not ui.panel then return end
    local w, h = ui.panel:GetSize()
    if w < MIN_W then w = MIN_W end
    if h < MIN_H then h = MIN_H end
    if w > MAX_W then w = MAX_W end
    if h > MAX_H then h = MAX_H end
    if ui.bgRect then ui.bgRect:SetSize(w, h) end
    if ui.bTop then ui.bTop:SetSize(w, 1) end
    if ui.bBottom then ui.bBottom:SetSize(w, 1); ui.bBottom:SetPoint("TOPLEFT", 0, -(h - 1)) end
    if ui.bLeft then ui.bLeft:SetSize(1, h) end
    if ui.bRight then ui.bRight:SetSize(1, h); ui.bRight:SetPoint("TOPLEFT", w - 1, 0) end
    if ui.sideLine then ui.sideLine:SetSize(1, h - 20) end
    if ui.rLine1 then ui.rLine1:SetSize(w - 182, 1) end
    if ui.rLine2 then ui.rLine2:SetSize(w - 182, 1) end
    if ui.rLine3 then ui.rLine3:SetSize(w - 182, 1); ui.rLine3:SetPoint("TOPLEFT", 182, -(h - 62)) end
    if ui.listHint then ui.listHint:SetPoint("TOPLEFT", ui.panel, "TOPLEFT", w - 100, -188) end
    if ui.emptyHint then ui.emptyHint:SetPoint("CENTER", ui.panel, "TOPLEFT", 182 + (w - 182) / 2, -340) end
    if ui.catSection then ui.catSection:SetSize(w, h) end
    if ui.catBar then ui.catBar:SetSize(w, h) end
    if ui.listHeader then ui.listHeader:SetSize(w, h) end
    if #ui.catItems > 0 then
        local n = #ui.catItems
        local gap = 6
        local total = w - 196
        local bw = math.floor((total - gap * (n - 1)) / n)
        for i, it in ipairs(ui.catItems) do
            local cw = bw
            it.btn:SetSize(cw, 28)
            it.btn:SetPoint("TOPLEFT", ui.catBar, "TOPLEFT", 188 + (i - 1) * (bw + gap), -152)
            it.border:SetSize(cw, 28)
            it.bg:SetSize(cw - 2, 26)
            it.txt:SetSize(cw - 36, 18)
        end
    end
    if ui.bottomHint then ui.bottomHint:SetPoint("TOPLEFT", ui.panel, "TOPLEFT", 190, -(h - 20)) end
    if ui.voiceLine then ui.voiceLine:SetPoint("TOPLEFT", 18, -(h - 140)) end
    if ui.voiceLabel then ui.voiceLabel:SetPoint("TOPLEFT", 20, -(h - 136)) end
    if ui.voiceDisplay then ui.voiceDisplay:SetPoint("TOPLEFT", 20, -(h - 120)) end
    if ui.voiceBtn then ui.voiceBtn:SetPoint("TOPLEFT", ui.panel, "TOPLEFT", 18, -(h - 100)) end
    if ui.settingsBtn then ui.settingsBtn:SetPoint("TOPLEFT", ui.panel, "TOPLEFT", 18, -(h - 68)) end
    if ui.aboutBtn then ui.aboutBtn:SetPoint("TOPLEFT", ui.panel, "TOPLEFT", 18, -(h - 36)) end
    -- 底部三按钮整体水平居中（总宽 116+10+94+10+94 = 324），缩放/改尺寸后始终居中
    local bx = math.floor((w - 324) / 2 + 0.5)
    local by = -(h - 50)
    if ui.toggleBtn then ui.toggleBtn:SetPoint("TOPLEFT", ui.panel, "TOPLEFT", bx, by) end
    if ui.bAllOn then ui.bAllOn:SetPoint("TOPLEFT", ui.panel, "TOPLEFT", bx + 126, by) end
    if ui.bAllOff then ui.bAllOff:SetPoint("TOPLEFT", ui.panel, "TOPLEFT", bx + 230, by) end
    if ui.grip then ui.grip:SetPoint("TOPLEFT", ui.panel, "TOPLEFT", w - 36, -(h - 36)) end
    if ui.waveBar then ui.waveBar:SetSize(w - 182, 2) end
    if ui.commonSection then
        ui.commonSection:SetSize(w, h)
        local clh = h - 216 - 62
        if ui.commonScroll then
            ui.commonScroll:SetPoint("TOPLEFT", 188, -216)
            ui.commonScroll:SetSize(w - 208, clh)
        end
        if ui.commonContent then ui.commonContent:SetSize(w - 210, ui.commonContent:GetHeight()) end
        for _, f in ipairs(ui.commonRows or {}) do
            f:SetSize(w - 210, 32)
            if f.bg then f.bg:SetSize(w - 210, 32) end
            if f.sep then f.sep:SetSize(w - 210, 1) end
            if f.descFont then
                f.descFont:ClearAllPoints()
                f.descFont:SetPoint("TOPRIGHT", f, "TOPRIGHT", -68, -9)
            end
            if f.pb then
                f.pb:ClearAllPoints()
                f.pb:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -5)
            end
        end
        if ui.commonTrack then
            ui.commonTrack:SetPoint("TOPLEFT", w - 22, -216)
            ui.commonTrack:SetSize(10, clh)
            ui.commonTrackBg:SetSize(10, clh)
        end
        if ui.commonFilterOrder then
            local n = #ui.commonFilterOrder
            local bw = math.floor((w - 196 - 6 * (n - 1)) / n)
            for i, b in ipairs(ui.commonFilterOrder) do
                b:SetSize(bw, 28)
                b:SetPoint("TOPLEFT", 188 + (i - 1) * (bw + 6), -152)
            end
        end
        UpdateCommonScrollBar()
    end
    if ui.listScroll then
        local lh = h - 216 - 62
        ui.listScroll:SetSize(w - 208, lh)
        ui.listContent:SetSize(w - 210, ui.listContent:GetHeight())
        for _, f in ipairs(ui.rowFrames) do
            f:SetSize(w - 210, 32)
            if f.bg then f.bg:SetSize(w - 210, 32) end
            if f.sep then f.sep:SetSize(w - 210, 1) end
        end
    end
    if ui.sbTrack then
        local lh = h - 216 - 62
        ui.sbTrack:SetSize(10, lh)
        ui.sbTrack:SetPoint("TOPLEFT", ui.panel, "TOPLEFT", w - 16, -216)
    end
    UpdateScrollBar()
end

UpdateUI = function(elapsed)
    if ui.minimapDragging and Minimap and Minimap.GetCenter then
        local mx, my = Minimap:GetCenter()
        local cx, cy = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale() or 1
        local deg = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
        if deg < 0 then deg = deg + 360 end
        VoiceRemindDB.minimapAngle = deg
        UpdateMinimapPos()
    end
    if ui.commonDrag and ui.commonScroll and ui.commonContent and ui.commonThumb then
        local _, y = GetCursorPosition()
        local s = ui.panel and ui.panel:GetEffectiveScale() or 1
        local lh = ui.commonScroll:GetHeight()
        local max = ui.commonContent:GetHeight() - lh
        if max < 0 then max = 0 end
        local travel = math.max(1, lh - ui.commonThumb:GetHeight())
        local v = ui.commonStartScroll + (ui.commonStartY - y / s) * max / travel
        if v < 0 then v = 0 elseif v > max then v = max end
        ui.commonScroll:SetVerticalScroll(v)
        UpdateCommonScrollBar()
    end
    if not ui.panel or not ui.panel:IsShown() then return end
    if ui.sbDragging and ui.listScroll then
        local _, y = GetCursorPosition()
        local s = ui.panel:GetEffectiveScale() or 1
        local lh = ui.panel:GetHeight() - 216 - 62
        local max = ui.listContent:GetHeight() - lh
        if max < 0 then max = 0 end
        local travel = math.max(1, lh - ui.sbThumb:GetHeight())
        local delta = (ui.sbStartY - y / s) * max / travel
        local v = ui.sbStartScroll + delta
        if v < 0 then v = 0 elseif v > max then v = max end
        ui.listScroll:SetVerticalScroll(v)
        UpdateScrollBar()
    end
    if ui.resizing then
        local x, y = GetCursorPosition()
        local s = ui.panel:GetEffectiveScale() or 1
        local nw = ui.rsW + (x / s - ui.rsX)
        local nh = ui.rsH - (y / s - ui.rsY)
        if nw < MIN_W then nw = MIN_W elseif nw > MAX_W then nw = MAX_W end
        if nh < MIN_H then nh = MIN_H elseif nh > MAX_H then nh = MAX_H end
        nw, nh = math.floor(nw + 0.5), math.floor(nh + 0.5)
        local cw, ch = ui.panel:GetSize()
        if nw ~= cw or nh ~= ch then ui.panel:SetSize(nw, nh) end
    end
    if ui.waveTime > 0 then
        ui.waveTime = ui.waveTime - elapsed
        local w = math.max(0, ui.waveTime / 1.15) * (ui.panel:GetWidth() - 182)
        if ui.waveBar then
            ui.waveBar:SetWidth(w)
            ui.waveBar:SetAlpha(0.9)
        end
        if ui.waveTime <= 0 then
            if ui.waveBar then ui.waveBar:SetAlpha(0) end
            if ui.waveLabel then ui.waveLabel:SetText("") end
        end
    end
end

local frame = CreateFrame("Frame", "VoiceRemindFrame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
frame:RegisterEvent("SPELL_UPDATE_COOLDOWN")
frame:RegisterEvent("PLAYER_REGEN_DISABLED")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
frame:RegisterEvent("PLAYER_DEAD")
frame:RegisterEvent("RESURRECT_REQUEST")
frame:RegisterEvent("PLAYER_TALENT_UPDATE")
frame:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
frame:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" then
        InitDB()
        playerName = UnitName("player")
        playerGUID = UnitGUID("player")
        playerSpecKey = playerName and (playerGUID or playerName) or nil
        local _, clsToken = UnitClass("player")
        playerClassId = CLASS_TOKEN[clsToken]
        BuildIndex()
        SyncSpec()
        local ok, err = pcall(BuildPanel)
        if not ok then
            DEFAULT_CHAT_FRAME:AddMessage("|cffff0000大锤语音提醒|r 设置面板加载失败：" .. tostring(err))
        end
        pcall(BuildSettingsPopup)
        pcall(BuildAboutPopup)
        pcall(BuildMinimapIcon)
        DEFAULT_CHAT_FRAME:AddMessage("|cff33ccff大锤语音提醒|r 已加载：" .. #rows .. " 条，/dc 打开设置")
    elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
        OnCombatLog(...)
    elseif event == "PLAYER_DEAD" or event == "RESURRECT_REQUEST" then
        OnPlayerEvent(event)
    elseif event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_TALENT_GROUP_CHANGED" then
        SyncSpec()
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        ScanCooldowns()
    elseif event == "PLAYER_REGEN_DISABLED" then
        inCombat = true
        local now = GetTime()
        for _, row in ipairs(byBuff) do
            if row.cat == "missing" then
                pending[row.key] = { row = row, at = now + (row.delay or 2) }
            end
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        inCombat = false
        pending = {}
        targetMissedAt = {}
        executeDone = {}
    end
end)
frame:SetScript("OnUpdate", OnUpdate)

SLASH_VOICEREMIND1 = "/dc"
SLASH_VOICEREMIND2 = "/dachui"
SlashCmdList["VOICEREMIND"] = function(msg)
    msg = string.lower((msg or ""):gsub("^%s+", ""):gsub("%s+$", ""))
    if msg == "on" then
        VoiceRemindDB.enabled = true
        RefreshStats()
        DEFAULT_CHAT_FRAME:AddMessage("|cff33ccff大锤语音提醒|r 已开启")
    elseif msg == "off" then
        VoiceRemindDB.enabled = false
        RefreshStats()
        DEFAULT_CHAT_FRAME:AddMessage("|cff33ccff大锤语音提醒|r 已关闭")
    elseif msg == "test" then
        SampleVoice()
    elseif msg == "reset" then
        VoiceRemindDB = nil
        InitDB()
        RefreshStats()
        DEFAULT_CHAT_FRAME:AddMessage("|cff33ccff大锤语音提醒|r 已重置设置")
    else
        if ui.panel and ui.panel:IsShown() then ui.panel:Hide() else ui.panel:Show() end
    end
end
