
--[[
NPC 44 (仙府玩法) 客户端界面；负责渲染 UI、同步服务器状态、发送操作。
结构：配置/布局 -> 状态与工具 -> 功能模块渲染 -> 菜单调度 -> NPC 入口。
]]

local npc = {}

-- 策划下发的玩法配置（PlantCfg/ShopCfg/...），用于驱动前端数据。
npc._config = teshudata["npc_44"] or {}

-- NPC 窗口的皮肤/关闭按钮等基础参数。

-- 用于定位各个功能模块的锚点与尺寸，方便统一排版。
local layout = {
    top = {x = 0, y = 250},
    farm = {x = -360, y = 160, size = 120, gap = 8, perRow = 3},
    farmDetail = {x = -360, y = -120},
    inventory = {x = 0, y = 170},
    quick = {x = 0, y = 40},
    visitor = {x = 0, y = -140},
    system = {x = 0, y = -240},
    shop = {x = 320, y = 170},
    refine = {x = 320, y = 20},
    pet = {x = 320, y = -140},
    rank = {x = 320, y = -260},
    menu = {x = 0, y = 210},
}

-- 顶部菜单栏配置：id 为逻辑关键字，label 为按钮文本。
local MENU_TABS = {
    {id = 'overview', label = '总览'},
    {id = 'farm', label = '菜园'},
    {id = 'inventory', label = '灵草仓储'},
    {idx = 1,id = 'social', label = '社交互动'},
    {idx = 4,id = 'refine', label = '炼丹炉'},
    {idx = 9,id = 'pet', label = '仙府升级'},
    {id = 'rank', label = '排行称号'},
    {id = 'system', label = '系统提示'},
}
local MENU_TABS_LIST = {
    [1] = {4},
    [2] = {5,6},
}

-- UI 文本及按钮常用配色，集中管理方便整体调色。

local MENU_PERMISSIONS = {
    self = {overview = true, farm = true, inventory = true, social = true, refine = true, pet = true, rank = true, system = true},
    guest = {farm = true, social = true},
}

local colors = {
    primary = '#ffe9c2',
    accent = '#8af5ff',
    detail = '#c0f7a2',
    warning = '#ffcd7f',
    danger = '#ff8686',
    muted = '#9fb0c0',
}

local XIANFU_LEVEL_TEXT = {
    [1] = '一',
    [2] = '二',
    [3] = '三',
    [4] = '四',
    [5] = '五',
    [6] = '六',
}

local function formatXianfuLevel(level)
    local lv = tonumber(level or 1) or 1
    return XIANFU_LEVEL_TEXT[lv] or tostring(lv)
end

local function getFairyBgByLevel(level)
    local lv = tonumber(level or 1) or 1
    if lv <= 1 then
        return 'res/custom/three_city/xianfu/bg.png'
    elseif lv == 2 then
        return 'res/custom/three_city/xianfu/bg_1.png'
    elseif lv == 3 then
        return 'res/custom/three_city/xianfu/bg_2.png'
    end
    return 'res/custom/three_city/xianfu/bg_3.png'
end
local buildUnlockedPlantList
local buildLevelSummary
local ensureState
local sendAction
local formatNumber
local queuePlotAdvance
local describePlot
local canPlotBeStolen
local findFirstStealablePlot

local function closePlantSelectPopup()
    if npc.plantSelectPopup then
        GUI:removeFromParent(npc.plantSelectPopup)
        npc.plantSelectPopup = nil
    end
end

-- 判断当前仙府是否还有可播种的空地，用于控制一键种植按钮状态。
local function hasEmptyUnlockedPlot(snapshot)
    local player = (snapshot and snapshot.player) or {}
    for _, plot in ipairs(player.fields or {}) do
        if type(plot) == 'table' and plot.state == 'empty' then
            return true
        end
    end
    return false
end

-- 复用种植灵草选择弹窗。
-- options.gridId: 当前选中的目标地块编号；弹窗内可选单块播种或一键种植。
local function openPlantSelectPopup(node, snapshot, npcid, options)
    if not npcid then
        return
    end

    local state = ensureState()
    local targetGridId = tonumber((options or {}).gridId) or tonumber(state.selectedPlot) or 1
    local plantCfg = (snapshot and snapshot.cfg and snapshot.cfg.plant) or {}
    local player = (snapshot and snapshot.player) or {}
    local playerLevel = tonumber(player.level or 1) or 1
    local canPlantAll = hasEmptyUnlockedPlot(snapshot)
    local plantList = {}

    for id, cfg in pairs(plantCfg) do
        plantList[#plantList + 1] = {id = id, cfg = cfg}
    end
    table.sort(plantList, function(a, b)
        local aid = tonumber((a.cfg or {}).id or a.id) or 0
        local bid = tonumber((b.cfg or {}).id or b.id) or 0
        if aid == bid then
            return tostring((a.cfg or {}).name or a.id or '') < tostring((b.cfg or {}).name or b.id or '')
        end
        return aid < bid
    end)
    if #plantList <= 0 then
        return
    end

    closePlantSelectPopup()
    local popup = GUI:Node_Create(npc.bg or node, 'plant_select_popup', 0, 0)
    npc.plantSelectPopup = popup

    local overlay = GUI:Image_Create(popup, 'overlay', -100, -100, 'res/public/1900000651_1.png')
    GUI:setContentSize(overlay, SL:GetMetaValue("SCREEN_WIDTH") + 200, SL:GetMetaValue("SCREEN_HEIGHT") + 200)
    GUI:setTouchEnabled(overlay, true)
    GUI:addOnClickEvent(overlay, function()
        closePlantSelectPopup()
    end)

    local box = GUI:Image_Create(popup, 'box', 410, 270, 'res/wy/public/500-300.png')
    GUI:setAnchorPoint(box, 0.5, 0.5)
    GUI:setContentSize(box, 500, 280)
    GUI:setTouchEnabled(box, true)

    local title = GUI:Text_Create(box, 'title', 250, 252, 23, colors.primary, '选择种植灵草')
    GUI:setAnchorPoint(title, 0.5, 0.5)
    GUI:Text_enableOutline(title, '#1d0f09', 1)
    GUI:Text_setFontName(title, 'fonts/502.ttf')

    local subTitle = GUI:Text_Create(box, 'sub_title', 250, 228, 17, '#d8c8a8', '左右滑动选择灵草')
    GUI:setAnchorPoint(subTitle, 0.5, 0.5)
    GUI:Text_enableOutline(subTitle, '#1d0f09', 1)
    GUI:Text_setFontName(subTitle, 'fonts/502.ttf')

    local trackBg = GUI:Image_Create(box, 'track_bg', 250, 117, 'res/public/bg_npc_desc_tip.png')
    GUI:setAnchorPoint(trackBg, 0.5, 0.5)
    GUI:setContentSize(trackBg, 474, 210)

    local leftHint = GUI:Text_Create(box, 'left_hint', 16, 117, 21, '#c9b899', '<')
    GUI:setAnchorPoint(leftHint, 0.5, 0.5)
    GUI:Text_enableOutline(leftHint, '#1d0f09', 1)
    GUI:Text_setFontName(leftHint, 'fonts/502.ttf')

    local rightHint = GUI:Text_Create(box, 'right_hint', 484, 117, 21, '#c9b899', '>')
    GUI:setAnchorPoint(rightHint, 0.5, 0.5)
    GUI:Text_enableOutline(rightHint, '#1d0f09', 1)
    GUI:Text_setFontName(rightHint, 'fonts/502.ttf')

    local cardW = 166 + 30
    local cardH = 210
    local gap = 12
    local scrollW = 446
    local scrollH = 210
    local innerW = math.max(scrollW, #plantList * (cardW + gap) + gap)
    local scroll = GUI:ScrollView_Create(box, 'plant_list_scroll', 27, 12, scrollW, scrollH, 2)
    GUI:ScrollView_setDirection(scroll, 2)
    GUI:ScrollView_setBounceEnabled(scroll, true)
    GUI:ScrollView_setInnerContainerSize(scroll, innerW, scrollH)
    local listLayout = GUI:Layout_Create(scroll, 'plant_list_layout', 0, 0, innerW, scrollH)

    for idx, entry in ipairs(plantList) do
        local seedCfg = entry.cfg or {}
        local needLevel = tonumber(seedCfg.need_level or 1) or 1
        local unlocked = playerLevel >= needLevel
        local itemName = tostring(seedCfg.name or entry.id)
        local itemIndex = SL:GetMetaValue("ITEM_INDEX_BY_NAME", itemName)
        local cardX = gap + (idx - 1) * (cardW + gap)
        local card = GUI:Layout_Create(listLayout, 'plant_card_' .. tostring(entry.id), cardX, 0, cardW, cardH, false)
        local cardBg = GUI:Image_Create(card, 'plant_card_bg_' .. tostring(entry.id), 0, 0, "res/wy/public/anniu_999_bj.png")
        GUI:setContentSize(cardBg, cardW, cardH)

        local nameText = GUI:Text_Create(card, 'plant_name_' .. tostring(entry.id), cardW / 2, 184, 22, '#00FFFF', itemName)
        GUI:setAnchorPoint(nameText, 0.5, 0.5)
        GUI:Text_enableOutline(nameText, '#000000', 1)
        GUI:Text_setFontName(nameText, 'fonts/502.ttf')

        local statusColor = unlocked and '#2f6d35' or '#a92a23'
        local statusText = GUI:Text_Create(card, 'plant_status_' .. tostring(entry.id), cardW / 2, 164, 20, statusColor, unlocked and '可种植' or '未解锁')
        GUI:setAnchorPoint(statusText, 0.5, 0.5)
        GUI:Text_enableOutline(statusText, '#000000', 1)
        GUI:Text_setFontName(statusText, 'fonts/502.ttf')

        local plant_name_give = GUI:Text_Create(card, 'plant_name_give_' .. tostring(entry.id), 50, 184 - 70 - 20, 22, '#00FFFF', "产出：")
        GUI:setAnchorPoint(plant_name_give, 0.5, 0.5)
        GUI:Text_enableOutline(plant_name_give, '#000000', 1)
        GUI:Text_setFontName(plant_name_give, 'fonts/502.ttf')

        if itemIndex and tonumber(itemIndex) and tonumber(itemIndex) > 0 then
            local itemShow = GUI:ItemShow_Create(card, 'plant_item_' .. tostring(entry.id), cardW / 2, 122 + 16, {
                index = itemIndex,
                count = 1,
                look = true,
                bgVisible = true
            })
            GUI:setAnchorPoint(itemShow, 0.5, 0.5)
        end

        local rewardList = {}
        for _, reward in ipairs(seedCfg.product or {}) do
            local give = reward.give or {}
            local rewardName = tostring((give[1] or {})[1] or '')
            local itemCount = tonumber((give[1] or {})[2] or 0) or 0
            local rate = tonumber(reward.rate or 0) or 0
            if rewardName ~= '' and itemCount > 0 and rate > 0 then
                rewardList[#rewardList + 1] = {name = rewardName}
            end
        end
        for rewardIdx = 1, math.min(#rewardList, 2) do
            local rewardInfo = rewardList[rewardIdx]
            local rewardIndex = SL:GetMetaValue("ITEM_INDEX_BY_NAME", rewardInfo.name)
            local rewardX = (rewardIdx == 1 and (cardW / 2 - 30) or (cardW / 2 + 30)) + 40 - 15
            if rewardIndex and tonumber(rewardIndex) and tonumber(rewardIndex) > 0 then
                local rewardShow = GUI:ItemShow_Create(card, 'plant_reward_item_' .. tostring(entry.id) .. '_' .. rewardIdx, rewardX, 74 + 16, {
                    index = rewardIndex,
                    look = true,
                    bgVisible = true
                })
                GUI:setAnchorPoint(rewardShow, 0.5, 0.5)
            end
        end

        local matureMinutes = math.floor((tonumber(seedCfg.matureTime or 0) or 0) / 60)
        local matureText = GUI:Text_Create(card, 'plant_mature_' .. tostring(entry.id), cardW / 2, 42 + 16, 15, '#FFFF00', string.format('%s分钟成熟', tostring(matureMinutes)))
        GUI:setAnchorPoint(matureText, 0.5, 0.5)
        GUI:Text_enableOutline(matureText, '#000000', 1)

        -- local btnBg = GUI:Image_Create(card, 'plant_btn_bg_' .. tostring(entry.id), cardW / 2, 19 + 16, 'res/wy/public/new_kuang.png')
        -- GUI:setAnchorPoint(btnBg, 0.5, 0.5)
        -- GUI:setContentSize(btnBg, 152, 32)

        if unlocked then
            local chooseBtn = NPC_UI_HELPER.createPrimaryButton(card, 'choose_seed_' .. tostring(entry.id), cardW / 2 - 45, 25, '种植', function()
                closePlantSelectPopup()
                queuePlotAdvance("plant", targetGridId)
                sendAction(npcid, "plant", {gridId = targetGridId, seedId = entry.id})
            end, {w = 58, skin = "res/wy/public/kb_btn.png",fontSize = 22})
            GUI:setAnchorPoint(chooseBtn, 0.5, 0.5)
            GUI:Button_setTitleFontName(chooseBtn, "fonts/502.ttf")

            local plantAllBtn = NPC_UI_HELPER.createPrimaryButton(card, 'choose_seed_all_' .. tostring(entry.id), cardW / 2 + 45, 25, '种满', function()
                closePlantSelectPopup()
                sendAction(npcid, "plantAll", {seedId = entry.id})
            end, {w = 58, skin = "res/wy/public/kb_btn.png",fontSize = 22})
            GUI:setAnchorPoint(plantAllBtn, 0.5, 0.5)
            GUI:Button_setTitleFontName(plantAllBtn, "fonts/502.ttf")
            if not canPlantAll then
                GUI:Button_setBright(plantAllBtn, false)
                GUI:setTouchEnabled(plantAllBtn, false)
            end
        else
            -- local lockedTip = GUI:Text_Create(btnBg, 'plant_lock_tip_' .. tostring(entry.id), 76, 16, 16, '#a92a23', '未解锁')
            -- GUI:setAnchorPoint(lockedTip, 0.5, 0.5)
            -- GUI:Text_enableOutline(lockedTip, '#f8f0df', 1)
            -- GUI:Text_setFontName(lockedTip, 'fonts/502.ttf')
        end
    end

    local closeBtn = GUI:Button_Create(box, 'close_popup', 470, 252, 'res/wy/public/close_red_big.png')
    GUI:setTouchEnabled(closeBtn, true)
    GUI:addOnClickEvent(closeBtn, function()
        closePlantSelectPopup()
    end)
end

-- 外部入口可通过 MetaValue 指定仙府首次打开的默认页签。
local function consumeRequestedTab()
    if not SL or not SL.GetMetaValue then
        return nil
    end
    local tab = SL:GetMetaValue("XIANFU_OPEN_TAB")
    if tab and tab ~= "" and SL.SetMetaValue then
        SL:SetMetaValue("XIANFU_OPEN_TAB", "")
        return tostring(tab)
    end
    return nil
end

-- 维护前端本地状态（选中地块、菜单页签等），避免 nil。
ensureState = function()
    npc._state = npc._state or {}
    local state = npc._state
    state.selectedPlot = state.selectedPlot or 1
    state.shopTab = state.shopTab or 'seeds'
    state.friendKey = state.friendKey or ''
    state.lastMessage = state.lastMessage or ''
    state.lastActionOk = state.lastActionOk or false
    state.menuTab = state.menuTab or 'farm'
    state.viewMode = state.viewMode or 'self'
    state.lastDollResult = state.lastDollResult or nil
    state.remoteGridId = math.max(1, math.min(npc._config.gridSize or 9, tonumber(state.remoteGridId) or 1))
    state.xianfuLevelDrawerOpen = state.xianfuLevelDrawerOpen == true
    return state
end

-- === 通用工具：时间/序列化/通信 ===
local function serverNow()
    if SL and SL.GetMetaValue then
        return SL:GetMetaValue('SERVER_TIME') or os.time()
    end
    return os.time()
end

-- JSON 解码封装，保护未知结构。
local function parseJson(msg)
    if not msg or msg == '' then
        return nil
    end
    if not SL or not SL.JsonDecode then
        return nil
    end
    local ok, data = pcall(function()
        return SL:JsonDecode(msg, false)
    end)
    if ok then
        return data
    end
    return nil
end

-- JSON 编码封装，所有 action 复用。
local function encodeJson(payload)
    if not payload or not SL or not SL.JsonEncode then
        return ''
    end
    return SL:JsonEncode(payload, false)
end

-- 统一发送 action -> 服务器。
sendAction = function(npcid, action, param)
    if not npcid or not action then
        return
    end
    local payload = {action = action, param = param}
    SL:SendLuaNetMsg(100, npcid, 1, 0, encodeJson(payload))
end

local function getSnapshot()
    local state = ensureState()
    return state.snapshot or {}
end

local function buildLocalSnapshotCfg()
    local cfg = npc._config or {}
    return {
        plant = cfg.PlantCfg or {},
        steal = cfg.StealCfg or {},
        like = cfg.LikeCfg or {},
        refine = cfg.RefineCfg or {},
        decorate = cfg.DecorateCfg or {},
        pet = cfg.PetCfg or {},
        shop = cfg.ShopCfg or {},
        doll = cfg.DollCfg or {},
        level_cfg = cfg.level_cfg or {},
        growth_rules = cfg.growth_rules or {},
        level_max = cfg.level_max or 0,
        growth_daily_limit = cfg.growth_daily_limit or 0,
    }
end

local function ensureSnapshotCompat(data)
    if type(data) ~= 'table' then
        data = {}
    end
    data.player = data.player or {}
    data.cfg = buildLocalSnapshotCfg()
    if type(data.rank) ~= 'table' then
        data.rank = {}
    end
    return data
end

local function mergeSnapshotPatch(base, patch)
    if type(base) ~= 'table' then
        base = {}
    end
    if type(patch) ~= 'table' then
        return ensureSnapshotCompat(base)
    end

    for key, value in pairs(patch) do
        if key == 'player' and type(value) == 'table' then
            base.player = base.player or {}
            for playerKey, playerValue in pairs(value) do
                base.player[playerKey] = playerValue
            end
        elseif key == 'cfg' and type(value) == 'table' then
            base.cfg = base.cfg or {}
            for cfgKey, cfgValue in pairs(value) do
                base.cfg[cfgKey] = cfgValue
            end
        elseif key == 'rank' and type(value) == 'table' then
            base.rank = value
        else
            base[key] = value
        end
    end

    return ensureSnapshotCompat(base)
end

local function hasRefinePermit(refineCfg)
    local needEquip = refineCfg and refineCfg.needEquip
    if not needEquip or needEquip == '' then
        return true
    end
    for pos = 0, 20 do
        if Player:getEquipNameByPos(pos) == needEquip then
            return true
        end
    end
    return false
end

local function wrapGuestSnapshot(target)
    if not target then
        return nil
    end
    local base = getSnapshot()
    local wrapped = {
        player = {
            key = target.key,
            name = target.name,
            xiangHua = target.xiangHua or 0,
            likenum = target.likenum or 0,
            herbs = target.herbs or {},
            seeds = target.seeds or {},
            fields = target.fields or {},
            steal = {},
            guard = {},
            likes = {},
            decoration = target.decoration or {},
            refine = {},
            pet = target.pet or {},
            visitor = target.visitor or {},
        },
        cfg = buildLocalSnapshotCfg(),
        rank = base and base.rank or {},
    }
    return ensureSnapshotCompat(wrapped)
end

local function isGuestMode()
    return ensureState().viewMode == 'guest'
end

local function enterGuestMode(targetSnapshot)
    local wrapped = wrapGuestSnapshot(targetSnapshot)
    if not wrapped then
        return
    end
    local state = ensureState()
    state.viewMode = 'guest'
    state.guestSnapshot = wrapped
    state.menuTab = 'farm'
    state.friendKey = (targetSnapshot and (targetSnapshot.name or targetSnapshot.key)) or state.friendKey
    local fields = (wrapped.player and wrapped.player.fields) or {}
    if type(findFirstStealablePlot) == 'function' then
        state.selectedPlot = findFirstStealablePlot(fields) or 1
    else
        state.selectedPlot = 1
    end
end

local function exitGuestMode()
    local state = ensureState()
    state.viewMode = 'self'
    state.guestSnapshot = nil
    state.menuTab = 'farm'
end

local function getGuestTargetName()
    local state = ensureState()
    local guest = state.guestSnapshot and state.guestSnapshot.player
    if guest then
        return guest.name or guest.key or ''
    end
    return state.friendKey or ''
end

local function getActiveSnapshot()
    local state = ensureState()
    if state.viewMode == 'guest' and state.guestSnapshot then
        return state.guestSnapshot
    end
    return getSnapshot()
end

-- 刷新服务器快照，顺带修正当前选中地块。
local function updateSnapshot(data, isPartial)
    if not data then
        return
    end
    local state = ensureState()
    if isPartial then
        state.snapshot = mergeSnapshotPatch(state.snapshot, data)
    else
        state.snapshot = ensureSnapshotCompat(data)
    end
    state.lastSyncAt = serverNow()
    local fields = (state.snapshot.player and state.snapshot.player.fields) or {}
    if state.selectedPlot then
        local slot = fields[state.selectedPlot]
        if not slot then
            state.selectedPlot = 1
        end
    else
        state.selectedPlot = 1
    end
    if isGuestMode() and type(findFirstStealablePlot) == 'function' then
        local selected = fields[state.selectedPlot]
        if not canPlotBeStolen(selected) then
            state.selectedPlot = findFirstStealablePlot(fields) or state.selectedPlot or 1
        end
    end
end

-- ===== 文本/数值格式化辅助 =====
formatNumber = function(value)
    local num = tonumber(value) or 0
    local formatted = tostring(math.floor(num + 0.5))
    local result = formatted
    local k = 0
    result = formatted
    while true do
        result, k = result:gsub('^(-?%d+)(%d%d%d)', '%1,%2')
        if k == 0 then break end
    end
    return result
end

local function formatCost(cost)
    if type(cost) ~= 'table' then
        return '—'
    end
    local parts = {}
    for key, value in pairs(cost) do
        if type(value) == 'table' then
            local name = value[1]
            local amount = value[2]
            if name then
                parts[#parts + 1] = string.format('%s x%s', name, formatNumber(amount or 0))
            end
        elseif type(key) == 'string' then
            parts[#parts + 1] = string.format('%s x%s', key, formatNumber(value))
        end
    end
    table.sort(parts)
    return (#parts > 0) and table.concat(parts, ' / ') or '—'
end

local function formatAddValue(add)
    if type(add) ~= 'table' then
        return ''
    end
    local parts = {}
    for k, v in pairs(add) do
        parts[#parts + 1] = string.format('%s+%s', k, formatNumber(v))
    end
    table.sort(parts)
    return table.concat(parts, '、')
end

local function formatSeconds(seconds)
    seconds = math.max(0, math.floor(tonumber(seconds) or 0))
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60)
    local s = seconds % 60
    if h > 0 then
        return string.format('%02d:%02d:%02d', h, m, s)
    end
    return string.format('%02d:%02d', m, s)
end

local function renderPlotText(parent, plotIndex, plot, cellSize)
    local stateName = tostring((plot or {}).state or 'empty')
    if stateName == 'growing' then
        local textHost = GUI:Node_Create(parent, 'plot_text_host_' .. plotIndex, 10, 0)
        local statusText = GUI:Text_Create(textHost, 'status', 0, 10, 16, '#9fe9ff', '')
        GUI:setAnchorPoint(statusText, 0.5, 0.5)
        GUI:Text_enableOutline(statusText, '#100808', 2)
        local timerText = GUI:Text_Create(textHost, 'timer', 0, -16, 15, '#c8ffb4', '')
        GUI:setAnchorPoint(timerText, 0.5, 0.5)
        GUI:Text_enableOutline(timerText, '#100808', 2)
        local finished = false
        local function refresh()
            if finished then
                return
            end
            local remain = math.max(0, (tonumber(plot.finishAt or 0) or 0) - serverNow())
            if remain <= 0 then
                finished = true
                plot.state = 'mature'
                GUI:Text_setString(statusText, isGuestMode() and '可偷取' or '可收获')
                GUI:Text_setString(timerText, '')
                local state = ensureState()
                if (state.menuTab or 'farm') == 'farm' and tonumber(state.selectedPlot or 0) == tonumber(plot.gridId or plotIndex) then
                    npc.render()
                end
                return
            end
            GUI:Text_setString(statusText, '成长中')
            GUI:Text_setString(timerText, formatSeconds(remain))
        end
        refresh()
        SL:schedule(textHost, refresh, 1)
        return
    end
    local status, tip = describePlot(plot)
    if (status == nil or status == '') and (tip == nil or tip == '') then
        return
    end
    local content = string.format('<font size="16" color="#9fe9ff">%s</font><br/><font size="14" color="#c8ffb4">%s</font>', status, tip)
    NPC_UI_HELPER.createRichText(parent, 'plot_text_' .. plotIndex, 10, 0, content, {width = cellSize - 10, height = 20, anchor = {x = 0.5, y = 0.5}})
end

local DIRECT_PERCENT_ATTRS = {
    [280] = true, [281] = true, [282] = true, [283] = true, [284] = true, [285] = true,
    [286] = true, [287] = true, [288] = true, [289] = true, [290] = true, [291] = true,
    [300] = true,
}

local function formatAttrValue(value, percent, directPercent, attrId)
    local num = tonumber(value) or 0
    if percent and tonumber(percent) == 1 then
        if directPercent == true or DIRECT_PERCENT_ATTRS[tonumber(attrId)] then
            return string.format('%s%%', tostring(math.floor(num)))
        end
        return string.format('%s%%', tostring(math.floor(num / 100)))
    end
    return formatNumber(num)
end

local function getDollData(snapshot)
    return ((snapshot or {}).player or {}).doll or {}
end

local function getDollCfg()
    return ((npc._config or {}).DollCfg or {})
end

local function getDollResultCfg(resultId)
    return (((npc._config or {}).DollCfg or {}).results or {})[resultId]
end

local function getDollAsset(resultId)
    local cfg = getDollResultCfg(resultId)
    if not cfg then
        return nil
    end
    local qualityMap = {
        normal = '普通',
        red = '红',
        hidden = '隐藏',
    }
    local group = math.max(1, math.min(5, tonumber(cfg.asset_group or 1) or 1))
    local qualityAsset = {
        normal = "normal.png",
        red = "red.png",
        hidden = "hidden.png",
    }
    local quality = qualityAsset[cfg.quality or "normal"] or qualityAsset.normal
    local dollDir = "doll_" .. group
    return string.format("res/custom/three_city/xianfu/immortal_estate_panel/collection_cabinet/doll/%s/%s", dollDir, quality)
end

local function switchDollTab(tabId)
    local state = ensureState()
    state.menuTab = tabId
    npc.render()
end

local function drawDollSideTabs(parent, currentTab)
    local baseX = -cogin.w / 2 + 24
    local baseY = cogin.h / 2 - 120
    local tabs = {
        {id = 'doll_machine', normal = "res/custom/three_city/xianfu/immortal_estate_panel/left_buttons/doll_machine/dark.png", active = "res/custom/three_city/xianfu/immortal_estate_panel/left_buttons/doll_machine/bright.png"},
        {id = 'doll_cabinet', normal = "res/custom/three_city/xianfu/immortal_estate_panel/left_buttons/collection_cabinet/dark.png", active = "res/custom/three_city/xianfu/immortal_estate_panel/left_buttons/collection_cabinet/bright.png"},
    }
    for idx, tab in ipairs(tabs) do
        local skin = currentTab == tab.id and tab.active or tab.normal
        local btn = GUI:Button_Create(parent, 'doll_side_tab_' .. tab.id, baseX, baseY - (idx - 1) * 125, skin)
        GUI:setAnchorPoint(btn, 0, 1)
        GUI:addOnClickEvent(btn, function()
            if currentTab ~= tab.id then
                switchDollTab(tab.id)
            end
        end)
    end
end

local function safePairs(list)
    local arr = {}
    if type(list) ~= 'table' then
        return arr
    end
    for _, value in pairs(list) do
        arr[#arr + 1] = value
    end
    return arr
end

-- 读取地块配置（低阶/高阶灵草）。
local function buildPlantList(plantCfg)
    local list = {}
    for id, cfg in pairs(plantCfg or {}) do
        list[#list + 1] = {id = id, cfg = cfg}
    end
    table.sort(list, function(a, b)
        local aid = tonumber(a.cfg.id or a.id) or 0
        local bid = tonumber(b.cfg.id or b.id) or 0
        if aid == bid then
            return (a.cfg.name or a.id or '') < (b.cfg.name or b.id or '')
        end
        return aid < bid
    end)
    return list
end

local function resolveHerbCount(herbs, plantCfg, herbName)
    herbs = herbs or {}
    if herbs[herbName] ~= nil then
        return herbs[herbName]
    end
    for id, cfg in pairs(plantCfg or {}) do
        if cfg.name == herbName and herbs[id] ~= nil then
            return herbs[id]
        end
    end
    if (herbName == '仙草' or herbName == '低阶灵草') and herbs.Low ~= nil then
        return herbs.Low
    end
    if herbName == '中阶灵草' and herbs.Mid ~= nil then
        return herbs.Mid
    end
    if herbName == '高阶灵草' and herbs.High ~= nil then
        return herbs.High
    end
    return herbs[herbName] or 0
end

local function pickStealTipNames(plantCfg)
    local stealable, safe = nil, nil
    for _, cfg in pairs(plantCfg or {}) do
        if cfg.canSteal and not stealable then
            stealable = cfg.name or cfg.id
        elseif cfg.canSteal == false and not safe then
            safe = cfg.name or cfg.id
        end
    end
    return stealable, safe
end

local function hasProductReward(product)
    if type(product) ~= 'table' then
        return false
    end
    for _, entry in pairs(product) do
        if type(entry) == 'table' then
            return true
        end
    end
    return false
end

local function summarizeProduct(product)
    if not hasProductReward(product) then
        return ''
    end
    local parts = {}
    for _, item in ipairs(product or {}) do
        if type(item) == 'table' then
            local name = item[1] or '?'
            local count = formatNumber(item[2] or 0)
            parts[#parts + 1] = string.format('%s*%s', name, count)
        end
    end
    return table.concat(parts, '、')
end

local function getPlantCfg(seedId)
    local cfg = (getSnapshot().cfg or {}).plant or {}
    return cfg[seedId]
end

canPlotBeStolen = function(plot)
    if not plot or plot.state ~= 'mature' then
        return false
    end
    -- 拜访快照可能未完整携带 product，是否可偷由服务端最终校验。
    if isGuestMode() then
        return true
    end
    if not hasProductReward(plot.product) then
        return false
    end
    local cfg = getPlantCfg(plot.seedId)
    return cfg and cfg.canSteal and true or false
end

findFirstStealablePlot = function(fields)
    for idx, plot in ipairs(fields or {}) do
        if canPlotBeStolen(plot) then
            return tonumber(plot.gridId) or idx
        end
    end
    return nil
end

local function getClientItemCount(name)
    if not name or name == '' or not SL or not SL.GetMetaValue then
        return 0
    end
    local bindMoney = {
        ["金币"] = {3, 1},
        ["元宝"] = {4, 2},
        ["灵石"] = {8, 7},
        ["剧情点"] = {9},
    }
    if bindMoney[name] then
        local total = 0
        for _, idx in ipairs(bindMoney[name]) do
            total = total + (tonumber(SL:GetMetaValue("ITEM_COUNT", idx)) or 0)
        end
        return total
    end
    local idx = SL:GetMetaValue("ITEM_INDEX_BY_NAME", name)
    if not idx then
        return 0
    end
    return tonumber(SL:GetMetaValue("ITEM_COUNT", idx)) or 0
end

local function getPlotUnlockNeedLevel(gridId)
    gridId = tonumber(gridId or 1) or 1
    if gridId <= 1 then
        return 1
    elseif gridId <= 3 then
        return 2
    elseif gridId <= 6 then
        return 3
    end
    return 4
end



-- 根据地块状态拼装提示文案。
describePlot = function(plot)
    plot = plot or {}
    local stateName = plot.state or 'empty'
    local guestMode = isGuestMode()
    local cfg = getPlantCfg(plot.seedId)
    local name = cfg and cfg.name or (plot.seedId == 'High' and '高阶灵草' or (plot.seedId == 'Mid' and '中阶灵草' or (plot.seedId == 'Low' and '低阶灵草' or '未播种')))
    local now = serverNow()
    if stateName == 'growing' then
        local remain = math.max(0, (plot.finishAt or now) - now)
        -- return string.format('成长中\n%s', formatSeconds(remain)), cfg and cfg.canSteal and '可被偷' or '安全'
        return string.format('成长中\n%s', formatSeconds(remain)), ""
    elseif stateName == 'mature' then
        return guestMode and '可偷取' or '可收获', ""
    elseif stateName == 'empty' then
        if guestMode then
            return '', ''
        end
        return '空地', '可播种'
    elseif stateName == 'locked' then
        local needLevel = getPlotUnlockNeedLevel(plot.gridId)
        return string.format('%s级仙府', formatXianfuLevel(needLevel)), '解锁'
    end
    return stateName, name
end

-- 选中下一块地块（循环到 1），用于种植/采摘后自动跳转。
local function selectNextPlot(currentGridId)
    local state = ensureState()
    local gridSize = math.max(1, tonumber(npc._config.gridSize) or 9)
    local current = math.max(1, math.min(gridSize, tonumber(currentGridId) or tonumber(state.selectedPlot) or 1))
    local nextIdx = current + 1
    if nextIdx > gridSize then
        nextIdx = 1
    end
    state.selectedPlot = nextIdx
end

-- 记录需要在服务端成功回包后执行的“跳到下一地块”动作。
queuePlotAdvance = function(action, gridId)
    if not action then
        return
    end
    local state = ensureState()
    state.pendingPlotAdvance = {
        action = action,
        gridId = tonumber(gridId) or tonumber(state.selectedPlot) or 1,
        createdAt = serverNow(),
    }
end

-- 小工具：统计 table 元素个数。
local function countTableSize(t)
    local n = 0
    if type(t) ~= 'table' then
        return 0
    end
    for _ in pairs(t) do
        n = n + 1
    end
    return n
end

local function ensureWindow(npcid)
    local parent = GUI:GetWindow(nil, "npc_44")
    if parent then
        GUI:removeAllChildren(parent)
        GUI:setPosition(parent, cogin.w / 2, cogin.h / 2)
    else
        parent = GUI:Win_Create("npc_44", cogin.w / 2, cogin.h / 2, 0, 0, false, false, true, true, true, 0, 1)
    end

    local bjt = GUI:Image_Create(parent, 'bjt', 0, 0, getFairyBgByLevel((snapshot and snapshot.player and snapshot.player.level) or 1))
    GUI:setAnchorPoint(bjt, 0.5, 0.5)
    GUI:setContentSize(bjt, cogin.w, cogin.h)
    GUI:setTouchEnabled(bjt, true)
    GUI:addMouseOverTips(bjt, "", {x = 0, y = 0}, {x = 0, y = 0})
    npc.bg = bjt
    npc.node = GUI:Node_Create(bjt, 'node', cogin.w / 2, cogin.h / 2)

    local closeBtn = GUI:Button_Create(npc.bg, 'close', cogin.w-100, cogin.h-100, 'res/wy/public/anniu_4_x_close.png')
    GUI:setLocalZOrder(closeBtn, 100)
    GUI:addOnClickEvent(closeBtn, function()
        GUI:Win_Close(parent)
    end)

end

-- 顶部概览：玩家昵称/仙华/排行提示。
local function buildTopOverview(node, snapshot, baseSnapshot, npcid)

    local state = ensureState()
    local guestMode = isGuestMode()
    local player = snapshot.player or {}
    local rankList = (snapshot.rank and #snapshot.rank > 0) and snapshot.rank or ((baseSnapshot and baseSnapshot.rank) or {})

    local d_2 = GUI:Image_Create(node, 'd_2', 0, cogin.h / 2 - 40, "res/custom/three_city/xianfu/d_2.png")
    GUI:setAnchorPoint(d_2, 0.5, 1)


    local top_img = GUI:Image_Create(node, 'top_img', cogin.w / 2, cogin.h / 2, "res/custom/three_city/xianfu/d_4.png")
    GUI:setAnchorPoint(top_img, 1, 1)
    GUI:setContentSize(top_img, cogin.w, GUI:getContentSize(top_img).height)

    local wz1 = GUI:Image_Create(top_img, 'wz1', cogin.w - 500, 10, "res/custom/three_city/xianfu/wz1.png")
    local wz2 = GUI:Image_Create(top_img, 'wz2', cogin.w - 300, 10, "res/custom/three_city/xianfu/wz2.png")


    local titleFmt = guestMode and '[%s]的仙府' or '[%s]的仙府'
    local topText = string.format(titleFmt, player.name)
    local label = GUI:Text_Create(top_img, 'top_main', 20, 15, 22, colors.primary, topText)
    GUI:setAnchorPoint(label, 0, 0)
    GUI:Text_enableOutline(label, '#1d0f09', 2)

    local xiangHua = GUI:TextAtlas_Create(wz1, "xiangHua", 120, 3, tonumber(player.xiangHua or 0), "res/custom/public/text1.png", 14, 30, ".")

    local likenum = GUI:TextAtlas_Create(wz2, "likenum", 120, 3, tonumber(player.likenum or 0), "res/custom/public/text1.png", 14, 30, ".")

    if not guestMode then
        local levelInfo = buildLevelSummary(snapshot)
        local drawerOpen = state.xianfuLevelDrawerOpen == true

        local levelHeader = GUI:Layout_Create(top_img, "xianfu_level_header", 18, -22 + 57, 320, 40, false)
        GUI:setAnchorPoint(levelHeader, 0, 1)

        local levelText = GUI:Text_Create(levelHeader, "xianfu_level_title", 0, 0, 22, colors.primary, string.format("%s级仙府", formatXianfuLevel(levelInfo.level)))
        GUI:setAnchorPoint(levelText, 0, 1)
        GUI:Text_enableOutline(levelText, "#1d0f09", 2)

        local tipBtn = GUI:Button_Create(levelHeader, "xianfu_level_tip", 112, 2, "res/wy/public/xqh_tip.png")
        GUI:setAnchorPoint(tipBtn, 0, 1)
        GUI:setScale(tipBtn, 0.8)
        GUI:setTouchEnabled(tipBtn, true)
        GUI:addOnClickEvent(tipBtn, function()
            local s = ensureState()
            s.xianfuLevelDrawerOpen = not (s.xianfuLevelDrawerOpen == true)
            npc.render()
        end)

        -- local drawerHint = GUI:Text_Create(levelHeader, "xianfu_level_hint", 148, -2, 16, drawerOpen and colors.accent or colors.muted, drawerOpen and "点击收起" or "点击展开")
        -- GUI:setAnchorPoint(drawerHint, 0, 1)
        -- GUI:Text_enableOutline(drawerHint, "#100808", 1)

        if drawerOpen then
            local drawerHeight = levelInfo.hasNext and math.max(138, 78 + (#(levelInfo.progress or {}) * 28)) or 104
            local infoBg = GUI:Image_Create(top_img, "xianfu_level_info_bg", 18, -54, "res/custom/three_city/xianfu/kanshu/heidi.png")
            GUI:setAnchorPoint(infoBg, 0, 1)
            GUI:setContentSize(infoBg, 760, drawerHeight)

            NPC_UI_HELPER.createRichText(infoBg, "xianfu_level_info", 18, drawerHeight - 12, levelInfo.summary or "", {
                width = 724,
                height = 58,
                anchor = {x = 0, y = 1},
                color = colors.primary
            })

            if levelInfo.hasNext and type(levelInfo.progress) == "table" and #levelInfo.progress > 0 then
                local startY = drawerHeight
                for idx, row in ipairs(levelInfo.progress) do
                    local rowY = startY - (idx - 1) * 28
                    local now = tonumber(row.now or 0) or 0
                    local need = tonumber(row.need or 0) or 0
                    local percent = 100
                    if need > 0 then
                        percent = math.max(0, math.min(100, math.floor((math.min(now, need) / need) * 100)))
                    end
                    local done = need <= 0 or now >= need
                    local labelColor = done and "#a6f0a1" or "#ffe8a3"
                    local valueColor = done and "#a6f0a1" or "#ffffff"

                    local rowNode = GUI:Node_Create(infoBg, "xianfu_level_progress_" .. idx, 18 + 200, rowY)
                    GUI:setAnchorPoint(rowNode, 0, 1)

                    local labelText = GUI:Text_Create(rowNode, "label", 0, 0, 17, labelColor, row.label or "")
                    GUI:setAnchorPoint(labelText, 0, 1)
                    GUI:Text_enableOutline(labelText, "#100808", 1)

                    local bg = GUI:Image_Create(rowNode, "bar_bg", 114, -2, "res/custom/fairyFate/1/progress_bg.png")
                    GUI:setAnchorPoint(bg, 0, 1)
                    GUI:setScaleX(bg, 0.52)
                    GUI:setScaleY(bg, 0.68)

                    local bar = GUI:LoadingBar_Create(rowNode, "bar", 116, -2, "res/custom/fairyFate/1/progress_fill.png", 0)
                    GUI:setAnchorPoint(bar, 0, 1)
                    GUI:setScaleX(bar, 0.52)
                    GUI:setScaleY(bar, 0.68)
                    GUI:LoadingBar_setPercent(bar, percent)

                    local valueText = GUI:Text_Create(rowNode, "value", 322, 0, 17, valueColor, string.format("%s/%s", formatNumber(now), formatNumber(need)))
                    GUI:setAnchorPoint(valueText, 1, 1)
                    GUI:Text_enableOutline(valueText, "#100808", 1)

                    local statusText = GUI:Text_Create(rowNode, "status", 336, 0, 17, done and "#7cf59a" or "#7cd6ff", done and "已满" or "未满")
                    GUI:setAnchorPoint(statusText, 0, 1)
                    GUI:Text_enableOutline(statusText, "#100808", 1)
                end
            end
        end
    end


    --SL:dump(player,"playerdata")


    -- local tip = guestMode and '拜访模式仅开放菜园与社交功能，其余操作需返回自宅。' or '仙华值通过点赞、装扮、炼丹等玩法提升，今日排名实时更新。'
    -- local tipLabel = GUI:Text_Create(summary, 'top_tip', 0, -26, 18, colors.detail, tip)
    -- GUI:setAnchorPoint(tipLabel, 0.5, 0)
    -- GUI:Text_enableOutline(tipLabel, '#0c1a22', 1)
    -- local rankN = math.min(#rankList, (npc._config.RankCfg and npc._config.RankCfg.topN) or #rankList)
    -- local parts = {}
    -- for i = 1, math.min(rankN, 5) do
    --     local entry = rankList[i]
    --     parts[#parts + 1] = string.format('%d.%s(%s)', i, entry and entry.name or '--', entry and formatNumber(entry.value or 0) or '0')
    -- end
    -- local rankText = (#parts > 0) and table.concat(parts, '  ') or '暂无排行数据'
    -- local rankLabel = GUI:Text_Create(summary, 'top_rank', 0, -52, 18, colors.accent, string.format('今日排行 Top %d：%s', math.max(rankN, 1), rankText))
    -- GUI:setAnchorPoint(rankLabel, 0.5, 0)
    -- GUI:Text_enableOutline(rankLabel, '#0d1b26', 1)
    -- local titleCfg = npc._config.TitleCfg or {}
    -- local rankTitle = titleCfg.XianHuaRank1 and titleCfg.XianHuaRank1.name or '荣华天下'
    -- local rewardTip = string.format('今日第一可获得称号「%s」（当天有效）', rankTitle)
    -- local rewardLabel = GUI:Text_Create(summary, 'top_reward', 0, -76, 18, colors.warning, rewardTip)
    -- GUI:setAnchorPoint(rewardLabel, 0.5, 0)
    -- GUI:Text_enableOutline(rewardLabel, '#1b0f07', 1)
    if guestMode then
    --返回自宅
        NPC_UI_HELPER.createPrimaryButton(top_img, 'btn_exit_guest', cogin.w - 260, -200, '', function()
            exitGuestMode()
            npc.render()
        end,{skin = "res/custom/three_city/xianfu/btn/l/3.png"})

        NPC_UI_HELPER.createPrimaryButton(top_img, 'btn_like_guest', cogin.w - 400, -200, '', function()
            sendAction(npcid, 'like', {targetName = player.name})
        end,{skin = "res/custom/three_city/xianfu/btn/l/2.png"})
    end
end

local function drawMenuBar(node)

    local under_img = GUI:Image_Create(node, 'under_img', cogin.w / 2,  - cogin.h / 2, "res/custom/three_city/xianfu/d_3.png")
    GUI:setAnchorPoint(under_img, 1, 0)
    GUI:setContentSize(under_img, cogin.w, GUI:getContentSize(under_img).height)

    local btn_list_img = GUI:Image_Create(under_img, 'btn_list_img', cogin.w / 2,  10, "res/custom/three_city/xianfu/d_1.png")
    GUI:setAnchorPoint(btn_list_img, 0.5, 0)

    local bar = GUI:Node_Create(node, 'menu_bar', layout.menu.x, layout.menu.y)
    GUI:setAnchorPoint(bar, 0.5, 0.5)
    local state = ensureState()
    local permission = MENU_PERMISSIONS[isGuestMode() and 'guest' or 'self'] or {}
    local total = #MENU_TABS
    local startX = -((total - 1) * 70)
    -- for idx, tab in ipairs(MENU_TABS) do
    --     local x = startX 
    --     local allowed = permission[tab.id]
    --     local btn = NPC_UI_HELPER.createPrimaryButton(bar, 'menu_btn_x' .. tab.id, x, - (idx - 1) * 50, tab.label, function()
    --         local s = ensureState()
    --         if not allowed then
    --             s.lastMessage = '拜访模式仅开放菜园与社交功能'
    --             npc.render()
    --             return
    --         end
    --         if s.menuTab ~= tab.id then
    --             s.menuTab = tab.id
    --             npc.render()
    --         end
    --     end)
    --     GUI:setAnchorPoint(btn, 0.5, 0.5)
    --     if allowed then
    --         GUI:Button_setBright(btn, state.menuTab ~= tab.id)
    --     else
    --         GUI:Button_setBright(btn, false)
    --     end
    -- end

    local leftIndex = 0
    for _, k in ipairs(MENU_TABS_LIST[1]) do
        local tab = MENU_TABS[k]
        local allowed = permission[tab.id]
        if not (isGuestMode() and not allowed) then
            leftIndex = leftIndex + 1
            local btn = NPC_UI_HELPER.createPrimaryButton(node, 'menu_btn_' .. tab.id, cogin.w / 2 + 10, - (leftIndex - 1) * 100 + 150, "", function()
                local s = ensureState()
                if not allowed then
                    s.lastMessage = '拜访模式仅开放菜园与社交功能'
                    npc.render()
                    return
                end
                if s.menuTab ~= tab.id then
                    s.menuTab = tab.id
                    npc.render()
                end
            end,{skin = "res/custom/three_city/xianfu/list/l/"..tab.idx..".png",Disabled_skin = "res/custom/three_city/xianfu/list/n/"..tab.idx..".png"})
            GUI:setAnchorPoint(btn, 1, 0)
            if allowed then
                GUI:Button_setBright(btn, state.menuTab ~= tab.id)
            else
                GUI:Button_setBright(btn, false)
            end
        end
    end

    local bottomIndex = 0
    for _, k in ipairs(MENU_TABS_LIST[2]) do
        local tab = MENU_TABS[k]
        local allowed = permission[tab.id]
        if not (isGuestMode() and not allowed) then
            bottomIndex = bottomIndex + 1
            local btn = NPC_UI_HELPER.createPrimaryButton(btn_list_img, 'menux_btn_' .. tab.id, 560 + (bottomIndex - 1) * 150, -10, "", function()
                local s = ensureState()
                if not allowed then
                    s.lastMessage = '拜访模式仅开放菜园与社交功能'
                    npc.render()
                    return
                end
                if s.menuTab ~= tab.id then
                    s.menuTab = tab.id
                    npc.render()
                end
            end, {skin = "res/custom/three_city/xianfu/btn/l/" .. tostring(tab.idx) .. ".png", Disabled_skin = "res/custom/three_city/xianfu/btn/n/" .. tostring(tab.idx) .. ".png"})
            GUI:setAnchorPoint(btn, 0.5, 0)
            if allowed then
                GUI:Button_setBright(btn, state.menuTab ~= tab.id)
            else
                GUI:Button_setBright(btn, false)
            end
        end
    end
end



-- ===== 菜园九宫格 =====
local function drawPlotCells(node, snapshot)
    local fields = (snapshot.player and snapshot.player.fields) or {}
    local gridSize = npc._config.gridSize or 9
    local perRow = layout.farm.perRow
    local cellSize = layout.farm.size
    local gap = layout.farm.gap
    local origin = GUI:Node_Create(node, 'farm_grid', 0, 0)
    GUI:setAnchorPoint(origin, 0.5, 0.5)

    local Pos = {
        {0,90,0.35,-15,-15,-18},
        {-120,45,0.37,-10,-10,-14},
        {120,45,0.4,-14,-10,-14},
        {-240,0,0.4,-10,-10,-14},
        {0,0,0.4,-10,-10,-14},
        {240,0,0.4,-10,-10,-14},
        {-120,-45,0.4,0,0,-14},
        {120,-45,0.4,4,-5,-14},
        {0,-90,0.4,4,4,-14},
    }



    -- local title = GUI:Text_Create(origin, 'farm_title', 0, cellSize + 40, 20, colors.primary, '菜园九宫格')
    -- GUI:Text_enableOutline(title, '#1d0f09', 1)
    local state = ensureState()
    for i = 1, gridSize do
        local row = math.floor((i - 1) / perRow)
        local col = (i - 1) % perRow
        local x = (col - 1) * (cellSize + gap)
        local y = -(row) * (cellSize + gap)
        local itme = GUI:Node_Create(origin, 'itme'.. i, Pos[i][1], Pos[i][2] - 50)

        local plot_img = GUI:Image_Create(itme, "plot_img", 0, 0, "res/custom/three_city/xianfu/plot/p_"..i.."/k_2.png")
        GUI:setAnchorPoint(plot_img, 0.5, 0.5)

        local Layout = GUI:Layout_Create(itme, "Layout"..i, 0, 0, 100, 100)
        GUI:setAnchorPoint(Layout, 0.5, 0.5)

        
        

        local btn = GUI:Button_Create(Layout, 'plot_btn_' .. i, 50, 50 + (Pos[i][6] or 0), 'res/public/0.png')
        GUI:setRotation(btn,45)
        GUI:setAnchorPoint(btn, 0.5, 0.5)
        GUI:setContentSize(btn, cellSize + Pos[i][4], cellSize + Pos[i][5] + Pos[i][5])

        GUI:setScaleY(Layout, Pos[i][3])

        GUI:addOnClickEvent(btn, function()
            local s = ensureState()
            s.selectedPlot = i
            npc.render()
        end)


        local plot = fields[i] or {state = 'empty', gridId = i}

        local stateName = plot.state or 'empty'
        local cfg = getPlantCfg(plot.seedId)
        local name = cfg and cfg.name or (plot.seedId == 'High' and '高阶灵草' or (plot.seedId == 'Mid' and '中阶灵草' or (plot.seedId == 'Low' and '低阶灵草' or '未播种')))
        if state.selectedPlot == i then
            -- GUI:Button_setBright(btn, false)
            local guang = GUI:Image_Create(btn, "guang", GUI:getContentSize(btn).width/2, GUI:getContentSize(btn).height/2, "res/wy/public/itembg.png")
            GUI:setAnchorPoint(guang, 0.5, 0.5)
            GUI:setContentSize(guang, GUI:getContentSize(btn).width + 70, GUI:getContentSize(btn).height + 70)
        elseif GUI:getChildByName(btn,"guang") then
            -- GUI:Button_setBright(btn, true)
            GUI:removeChildByName(btn, "guang")
        end

        if stateName == 'growing' then
            GUI:setAnchorPoint(GUI:Image_Create(itme, "plot_sl", 0, 0, "res/custom/three_city/xianfu/plot/p_"..i.."/k_1.png")
            , 0.5, 0.5)

            -- local remain = math.max(0, (plot.finishAt or now) - now)
            -- return string.format('成长中\n%s', formatSeconds(remain)), cfg and cfg.canSteal and '可被偷' or '安全'
        elseif stateName == 'mature' then
            if name == '低阶灵草' then
                GUI:setAnchorPoint(GUI:Image_Create(itme, "plot_sl", 0, 0, "res/custom/three_city/xianfu/plot/p_"..i.."/k_3.png")
                , 0.5, 0.5)

            elseif name == '中阶灵草' or name == '高阶灵草' then
                GUI:setAnchorPoint(GUI:Image_Create(itme, "plot_sl", 0, 0, "res/custom/three_city/xianfu/plot/p_"..i.."/k_4.png")
                , 0.5, 0.5)

            end

            -- local reward = summarizeProduct(plot.product)
            -- local tips = (cfg and cfg.canSteal) and '未收获可被偷' or '不可被偷'
            -- local statusText = '可收获'
            -- if reward ~= '' then
            --     statusText = statusText .. '\n' .. reward
            -- end
            -- return statusText, tips
        elseif stateName == 'empty' then
            -- return '空地', '可播种'
        end
        renderPlotText(itme, i, plot, cellSize)

        
    end
end

-- 地块详情 + 播种/收获操作提示。
local function drawPlotDetail(node, snapshot, npcid)
    local state = ensureState()
    local panel = GUI:ui_delegate(GUI:ui_delegate(node).under_img).btn_list_img

    local player = snapshot.player or {}
    local fields = player.fields or {}
    local selected = math.max(1, math.min(state.selectedPlot or 1, npc._config.gridSize or 9))
    local plot = fields[selected] or {state = 'empty', gridId = selected}
    local cfg = getPlantCfg(plot.seedId)
    local plantCfg = snapshot.cfg and snapshot.cfg.plant or {}
    local stealableName, safeName = pickStealTipNames(plantCfg)
    local status, tip = describePlot(plot)
    
    -- local title = GUI:Text_Create(panel, 'farm_detail_title', 0, 0, 20, colors.primary, '地块详情')
    -- GUI:setAnchorPoint(title, 0, 1)
    -- GUI:Text_enableOutline(title, '#1d0f09', 1)
    
    -- local detailText = string.format('地块 %s｜状态：%s｜提示：%s', selected, status, tip)
    -- NPC_UI_HELPER.createRichText(panel, 'farm_detail_text', 0, -28, detailText, {width = 360, height = 40, anchor = {x = 0, y = 1}})
    -- local seedLabel = cfg and cfg.name or (plot.state == 'empty' and '未播种' or '未知种子')
    -- local rewardText = summarizeProduct(plot.product)
    -- local harvestInfo = string.format('作物：%s', seedLabel)
    -- if rewardText ~= '' then
    --     harvestInfo = harvestInfo .. string.format('｜奖励：%s', rewardText)
    -- end
    -- if plot.state == 'growing' and plot.finishAt then
    --     harvestInfo = harvestInfo .. string.format('｜成熟倒计时：%s', formatSeconds((plot.finishAt or 0) - serverNow()))
    -- end
    -- if plot.state == 'mature' then
    --     local theftTip = nil
    --     if cfg then
    --         if cfg.canSteal then
    --             theftTip = string.format('%s成熟后请尽快收取，超时可被偷。', cfg.name or '灵草')
    --         else
    --             theftTip = string.format('%s成熟不可偷，安心收获。', cfg.name or '灵草')
    --         end
    --     elseif stealableName then
    --         theftTip = string.format('%s成熟后请尽快收取，超时可被偷。', stealableName)
    --     end
    --     if theftTip then
    --         harvestInfo = harvestInfo .. '\n' .. theftTip
    --     end
    -- elseif plot.state == 'empty' then
    --     local baseTip
    --     if stealableName and safeName then
    --         baseTip = string.format('%s成熟未收会被偷，%s成熟不可偷。', stealableName, safeName)
    --     elseif stealableName then
    --         baseTip = string.format('%s成熟未收会被偷。', stealableName)
    --     elseif safeName then
    --         baseTip = string.format('%s成熟不可偷。', safeName)
    --     else
    --         baseTip = '请及时收获成熟灵草，避免损失。'
    --     end
    --     harvestInfo = harvestInfo .. '\n' .. baseTip
    -- end
    -- NPC_UI_HELPER.createRichText(panel, 'farm_detail_desc', 0, -64, harvestInfo, {width = 360, height = 60, anchor = {x = 0, y = 1}})

    local guestMode = isGuestMode()
    if guestMode then
        local guestTarget = getGuestTargetName()
        NPC_UI_HELPER.createRichText(panel, 'farm_guest_tip', 0, -100, '拜访模式仅可偷取成熟灵草，无法播种/收获。', {width = 360, height = 40, anchor = {x = 0, y = 1}, color = colors.warning})
        local canSteal = canPlotBeStolen(plot)
        -- '偷取'
        local btn = NPC_UI_HELPER.createPrimaryButton(panel, 'guest_steal_btn', 245, -10, '', function()
            if not guestTarget or guestTarget == '' then
                state.lastMessage = '拜访对象无效，请返回自宅后重试'
                npc.render()
                return
            end
            if not canSteal then
                state.lastMessage = '当前地块不可偷取，请选择可偷的成熟灵草'
                npc.render()
                return
            end
            sendAction(npcid, 'steal', {targetName = guestTarget, gridId = plot.gridId or selected})
        end,{skin = "res/custom/three_city/xianfu/btn/l/6.png",Disabled_skin = "res/custom/three_city/xianfu/btn/n/6.png"})
        GUI:setAnchorPoint(btn, 0.5, 0)
        if not canSteal then
            GUI:Button_setBright(btn, false)
        end
        return
    end

    local buttonY = -10
    local function createActionButton(name, x, text, callback, enabled,opts)
        local btn = NPC_UI_HELPER.createPrimaryButton(panel, name, x, buttonY, text, callback,opts)
        if enabled == false then
            GUI:Button_setBright(btn, false)
        end
        return btn
    end

    local unlockedPlantList = buildUnlockedPlantList(snapshot)
    local canPlant = plot.state == 'empty'
    local canHarvest = plot.state == 'mature'

    if #unlockedPlantList <= 0 then
        NPC_UI_HELPER.createRichText(panel, "farm_empty_tip", 0, -70, "当前仙府等级暂无可种植灵草", {
            width = 360,
            height = 30,
            anchor = {x = 0, y = 1},
            color = colors.warning
        })
    else
        NPC_UI_HELPER.createRichText(panel, "farm_choose_tip", 0, -72, "点击种植后选择灵草类型，弹窗内可直接一键播种所有空地", {
            width = 420,
            height = 24,
            anchor = {x = 0, y = 1},
            color = "#ffe8a3"
        })
        local plantBtn = createActionButton('btn_plant', 85, '', function()
            if not canPlant then
                return
            end
            openPlantSelectPopup(node, snapshot, npcid, {gridId = plot.gridId or selected})
        end, canPlant, {skin = "res/custom/three_city/xianfu/btn/l/8.png", Disabled_skin = "res/custom/three_city/xianfu/btn/n/8.png"})
        GUI:setAnchorPoint(plantBtn, 0.5, 0)
    end

    local btn = createActionButton('btn_harvest', 245, '', function()
        if not canHarvest then
            return
        end
        local gridId = plot.gridId or selected
        queuePlotAdvance('harvest', gridId)
        sendAction(npcid, 'harvest', {gridId = gridId})
    end, canHarvest,{skin = "res/custom/three_city/xianfu/btn/l/5.png",Disabled_skin = "res/custom/three_city/xianfu/btn/n/5.png"})
    GUI:setAnchorPoint(btn, 0.5, 0)
end

local function drawInventory(node, snapshot, npcid)
    local panel = GUI:Node_Create(node, 'inventory_panel', layout.inventory.x, layout.inventory.y)
    GUI:setAnchorPoint(panel, 0.5, 0.5)
    local title = GUI:Text_Create(panel, 'inventory_title', 0, 80, 20, colors.primary, '灵草与库存')
    GUI:setAnchorPoint(title, 0.5, 0)
    GUI:Text_enableOutline(title, '#1d0f09', 1)
    if isGuestMode() then
        NPC_UI_HELPER.createRichText(panel, 'inventory_guest_tip', 0, 20, '拜访模式不可查看仓库，请返回自宅后再尝试。', {width = 360, height = 40, anchor = {x = 0.5, y = 1}, color = colors.warning})
        return
    end
    local player = snapshot.player or {}
    local herbs = player.herbs or {}
    local plantCfg = snapshot.cfg and snapshot.cfg.plant or {}
    local plantList = buildPlantList(plantCfg)

    local y = 50
    local herbHeader = GUI:Text_Create(panel, 'inventory_herb_header', -170, y, 18, colors.detail, '仙府材料库存')
    GUI:setAnchorPoint(herbHeader, 0, 0.5)
    GUI:Text_enableOutline(herbHeader, '#1d0f09', 1)
    y = y - 26
    local rows = {}
    for _, plant in ipairs(plantList) do
        local herbName = plant.cfg.name or plant.id
        rows[#rows + 1] = string.format('%s：%s', herbName, formatNumber(resolveHerbCount(herbs, plantCfg, herbName)))
    end
    rows[#rows + 1] = string.format('下品丹材：%s', formatNumber(herbs["下品丹材"] or 0))
    rows[#rows + 1] = string.format('中品丹材：%s', formatNumber(herbs["中品丹材"] or 0))
    rows[#rows + 1] = string.format('上品丹材：%s', formatNumber(herbs["上品丹材"] or 0))
    rows[#rows + 1] = string.format('仙府币：%s', formatNumber(herbs["仙府币"] or 0))
    rows[#rows + 1] = string.format('神石碎片：%s', formatNumber(herbs["神石碎片"] or 0))
    if #rows == 0 then
        local emptyTip = GUI:Text_Create(panel, 'inventory_herb_empty', -170, y, 18, colors.warning, '暂无仙府材料')
        GUI:setAnchorPoint(emptyTip, 0, 0.5)
    else
        for idx, text in ipairs(rows) do
            local rowY = y - (idx - 1) * 26
            local rowLabel = GUI:Text_Create(panel, 'inventory_herb_' .. idx, -170, rowY, 18, colors.primary, text)
            GUI:setAnchorPoint(rowLabel, 0, 0.5)
            GUI:Text_enableOutline(rowLabel, '#1d0f09', 1)
        end
    end
end

local function drawQuickActions(node, snapshot, npcid, selfSnapshot)
    local panel = GUI:Node_Create(node, 'quick_panel', layout.quick.x, layout.quick.y)
    GUI:setAnchorPoint(panel, 0.5, 0.5)
    local title = GUI:Text_Create(panel, 'quick_title', 0, 70, 20, colors.primary, '偷菜 / 点赞入口')
    GUI:setAnchorPoint(title, 0.5, 0)
    GUI:Text_enableOutline(title, '#1d0f09', 1)
    local state = ensureState()
    local guestMode = isGuestMode()
    local baseSnapshot = selfSnapshot or snapshot
    local basePlayer = (baseSnapshot and baseSnapshot.player) or {}
    local stealCfg = baseSnapshot.cfg and baseSnapshot.cfg.steal or {}
    local likeCfg = baseSnapshot.cfg and baseSnapshot.cfg.like or {}
    local daily = (basePlayer.steal and basePlayer.steal.daily) or {}
    local stealLimit = stealCfg.dailyStealLimit or 0
    local stealUsed = daily.count or 0
    local remain = math.max(0, stealLimit - stealUsed)
    local stealTip = string.format('今日还可偷 %s 次（上限 %s 次 / 目标最多 %s 次）', formatNumber(remain), formatNumber(stealLimit), formatNumber(stealCfg.perTargetDailyLimit or 0))
    local likeTip = string.format('每日对同一目标可点赞 %s 次，点赞者 +%s 仙华，被点赞者 +%s 仙华',
        formatNumber(likeCfg.dailyLikePerTarget or 0), formatNumber(likeCfg.actorValue or 0), formatNumber(likeCfg.likeValue or 0))

    local targetName
    local gridIdInput = nil
    local function clampGrid(value)
        local gridSize = npc._config.gridSize or 9
        value = math.max(1, math.min(gridSize, value))
        state.remoteGridId = value
        return value
    end

    if guestMode then
        targetName = getGuestTargetName()
        NPC_UI_HELPER.createRichText(panel, 'quick_guest_label', -170, 30, string.format('当前拜访：%s', targetName ~= '' and targetName or '未知'), {width = 360, height = 20, anchor = {x = 0, y = 0.5}, color = colors.detail})
    else
        local inputBg = GUI:Image_Create(panel, 'quick_input_bg', -120, 30, 'res/public/1900000656.png')
        GUI:setAnchorPoint(inputBg, 0, 0.5)
        GUI:setContentSize(inputBg, 200, 36)
        local input = GUI:TextInput_Create(inputBg, 'quick_input', 100, 18, 190, 30, 18)
        GUI:setAnchorPoint(input, 0.5, 0.5)
        GUI:TextInput_setPlaceHolder(input, '输入目标名字')
        GUI:TextInput_setString(input, state.friendKey or '')
        GUI:TextInput_addOnEvent(input, function(_, eventType)
            if eventType == 1 then
                local textValue = GUI:TextInput_getString(input)
                state.friendKey = textValue or ''
            end
        end)
        local gridBg = GUI:Image_Create(panel, 'quick_grid_bg', 90, 30, 'res/public/1900000656.png')
        GUI:setAnchorPoint(gridBg, 0, 0.5)
        GUI:setContentSize(gridBg, 80, 36)
        gridIdInput = GUI:TextInput_Create(gridBg, 'quick_grid_input', 40, 18, 70, 30, 18)
        GUI:setAnchorPoint(gridIdInput, 0.5, 0.5)
        GUI:TextInput_setPlaceHolder(gridIdInput, '地块')
        GUI:TextInput_setString(gridIdInput, tostring(state.remoteGridId or 1))
        GUI:TextInput_addOnEvent(gridIdInput, function(_, eventType)
            if eventType == 1 then
                local num = tonumber(GUI:TextInput_getString(gridIdInput)) or 1
                num = clampGrid(num)
                GUI:TextInput_setString(gridIdInput, tostring(num))
            end
        end)

        local function ensureTarget(actionName, needGrid)
            local key = GUI:TextInput_getString(input) or ''
            if key == '' then
                state.lastMessage = '请输入目标名字后再尝试' .. actionName
                state.lastActionOk = false
                npc.render()
                return nil
            end
            state.friendKey = key
            local grid = state.remoteGridId or 1
            if needGrid then
                local gridStr = GUI:TextInput_getString(gridIdInput)
                grid = clampGrid(tonumber(gridStr) or grid)
                GUI:TextInput_setString(gridIdInput, tostring(grid))
            end
            return key, grid
        end

        NPC_UI_HELPER.createPrimaryButton(panel, 'quick_visit', 140, 30, '拜访', function()
            local key = ensureTarget('拜访', false)
            if key then
                sendAction(npcid, 'visit', {targetName = key})
            end
        end)
        NPC_UI_HELPER.createPrimaryButton(panel, 'quick_like', 210, 30, '点赞', function()
            local key = ensureTarget('点赞', false)
            if key then
                sendAction(npcid, 'like', {targetName = key})
            end
        end)
        NPC_UI_HELPER.createPrimaryButton(panel, 'quick_steal', 280, 30, '偷菜', function()
            local key, grid = ensureTarget('偷菜', true)
            if key and grid then
                sendAction(npcid, 'steal', {targetName = key, gridId = grid})
            end
        end)
    end

    if guestMode then
        local function ensureGuestGrid(actionName)
            local gridId = state.selectedPlot or 1
            local fields = (snapshot.player or {}).fields or {}
            local plot = fields[gridId]
            if not canPlotBeStolen(plot) then
                state.lastMessage = actionName .. '前请先选中可偷的成熟灵草'
                npc.render()
                return nil
            end
            return gridId
        end
        local function sendGuest(action, needGrid)
            targetName = getGuestTargetName()
            if not targetName or targetName == '' then
                state.lastMessage = '拜访对象无效，请返回自宅后重试'
                npc.render()
                return
            end
            local gridId
            if needGrid then
                gridId = ensureGuestGrid('偷菜')
                if not gridId then
                    return
                end
            end
            local payload = {targetName = targetName}
            if gridId then
                payload.gridId = gridId
            end
            sendAction(npcid, action, payload)
        end
        NPC_UI_HELPER.createPrimaryButton(panel, 'guest_like', 210, 30, '点赞', function()
            sendGuest('like', false)
        end)
        NPC_UI_HELPER.createPrimaryButton(panel, 'guest_steal', 280, 30, '偷菜', function()
            sendGuest('steal', true)
        end)
    end

    NPC_UI_HELPER.createRichText(panel, 'quick_tip_steal', 0, -10, stealTip, {width = 520, height = 18, anchor = {x = 0.5, y = 1}, color = colors.detail})
    NPC_UI_HELPER.createRichText(panel, 'quick_tip_like', 0, -40, likeTip, {width = 520, height = 18, anchor = {x = 0.5, y = 1}, color = colors.detail})
end

local function drawVisitorLog(node, snapshot, npcid)
    local function GUI_Visitor_createLabel(Label_node)
        GUI:removeAllChildren(Label_node)

        local logs = ((snapshot.player or {}).visitor or {}).log or {}
        local lines = {}
        local actionLabel = {like = '点赞', steal = '偷菜', visit = '拜访'}
        --SL:dump(logs,"logslogslogslogslogslogslogslogs")

        local ScrollView = GUI:ScrollView_Create(Label_node, "ScrollView", 30,15, 330, 330, 1)
        GUI:ScrollView_setBounceEnabled(ScrollView, true)
        GUI:ScrollView_setInnerContainerSize(ScrollView, 330, ((30) * math.ceil(#logs)) > 330 and ((30) * math.ceil(#logs)) or 330)
        local dbLayout = GUI:Layout_Create(ScrollView, "dbLayout", 0,0, 330, ((30) * math.ceil(#logs)) > 330 and ((30) * math.ceil(#logs)) or 330)
        for index, entry in ipairs(logs) do
            local kuang = GUI:Image_Create(dbLayout, "kuang"..index, 0, 0.00, "res/custom/three_city/xianfu/baifang/Visitor/k"..(index%2 == 1 and 1 or 2)..".png")
            local timeText = os.date('%H:%M', (entry.time or 0))
            local actionText = actionLabel[entry.action] or (entry.action or '')
            local detail = entry.detail or ''
            GUI:Text_Create(kuang, "wz",40, 6, 16, "#00FB00", string.format('[%s] %s %s %s', timeText, entry.from or '??', actionText, detail))
        end
        if #logs == 0 then
            local kuang = GUI:Image_Create(dbLayout, "kuang", 0, 0.00, "res/custom/three_city/xianfu/baifang/Visitor/k2.png")
            GUI:Text_Create(kuang, "wz",40, 3, 18, "#00FB00", '暂无访客记录')

        end
        GUI:UserUILayout(dbLayout, {dir=3,addDir=1,colnum = 1,gap = {x=0, y=0}})


        local rankList = snapshot.rank or {}
        if #rankList > 0 then
            local btn = NPC_UI_HELPER.createPrimaryButton(Label_node, 'btn_rank', 550, 80, "", function()
                npc.xxjm_window = NPC_UI_HELPER.ensureWindow(nil, npcid, {
                    windowName = "npc_anniu_44_xxjm",
                    overlay = {skin = "res/public/1900000651_1.png"},
                    background = {skin = "res/custom/three_city/xianfu/baifang/rank/bg.png"},
                    closeButton = {x = 300 + 504, y = 180 + 140 + 119, skin = "res/wy/public/close_red_big.png"},
                })
                npc.xxjm_node = npc.xxjm_window.node
                npc.xx_Label = GUI:Node_Create(npc.xxjm_node, "Label", 0, 0)
                local list = snapshot.rank or {}

                local innerHeight = math.max(295, 38 * math.max(#list, 1))
                local ScrollView = GUI:ScrollView_Create(npc.xx_Label, "ScrollView", 100, 140, 736, 295, 1)
                GUI:ScrollView_setBounceEnabled(ScrollView, true)
                GUI:ScrollView_setInnerContainerSize(ScrollView, 736, innerHeight)
                local dbLayout = GUI:Layout_Create(ScrollView, "dbLayout", 10, 0, 736, innerHeight)

                if #list == 0 then
                    local kuang = GUI:Image_Create(dbLayout, "kuang_empty", 0, 0, "res/custom/three_city/xianfu/baifang/rank/k1.png")
                    GUI:Text_Create(kuang, 'rank_empty', 0, 20, 18, colors.muted, '暂无排行数据')
                    return
                end
                for i, entry in ipairs(list) do
                    if i > 10 then
                        break
                    end
                    local kuang = GUI:Image_Create(dbLayout, "kuang"..i, 0, 0, "res/custom/three_city/xianfu/baifang/rank/k"..(i%2 == 1 and 1 or 2)..".png")
                    local color = (i == 1) and colors.warning or colors.primary
                    GUI:setAnchorPoint(GUI:Text_Create(kuang, 'i', 60, 19, 18, color, tostring(i)), 0.5, 0.5)
                    GUI:setAnchorPoint(GUI:Text_Create(kuang, 'name', 266, 19, 18, color, tostring(entry.name)), 0.5, 0.5)
                    GUI:setAnchorPoint(GUI:Text_Create(kuang, 'value', 640, 19, 18, color, tostring(entry.value or 0)), 0.5, 0.5)
                    GUI:setAnchorPoint(GUI:Text_Create(kuang, 'likenum', 480, 19, 18, color, tostring(entry.likenum or 0)), 0.5, 0.5)
                end
                GUI:UserUILayout(dbLayout, {dir=3,addDir=1,colnum = 1,gap = {x=0, y=0}})
            end,{skin = "res/custom/three_city/xianfu/baifang/Visitor/btn_rank.png"})
            GUI:setAnchorPoint(btn, 0.5, 0.5)
        end

    end

    

    npc.xjm_window = NPC_UI_HELPER.ensureWindow(nil, npcid, {
        windowName = "npc_anniu_44_xjm",
        overlay = {skin = "res/public/1900000651_1.png"},
        background = {skin = "res/custom/three_city/xianfu/baifang/Visitor/bg.png"},
        closeButton = {x = 330 + 220 + 170, y = 180 + 180 + 50, skin = "res/wy/public/close_red_big.png"},
    })
    npc.xjm_node = npc.xjm_window.node
    npc.xjm_Label = GUI:Node_Create(npc.xjm_node, "Label", 0, 0)

    
    GUI_Visitor_createLabel(npc.xjm_Label)

    SL:RegisterLUAEvent(LUA_EVENT_CLOSEWIN, "关闭界面", function(self)
        if self == "npc_anniu_44_xjm"  then
            SL:UnRegisterLUAEvent(LUA_EVENT_CLOSEWIN, "关闭界面")
            local s = ensureState()
            if s.menuTab ~= "farm" then
                s.menuTab = "farm"
                npc.render()
            end
        end
    end)
    -- local panel = GUI:Node_Create(node, 'visitor_panel', layout.visitor.x, layout.visitor.y)
    -- GUI:setAnchorPoint(panel, 0.5, 0.5)
    -- local title = GUI:Text_Create(panel, 'visitor_title', 0, 80, 20, colors.primary, '访客石')
    -- GUI:setAnchorPoint(title, 0.5, 0)
    -- GUI:Text_enableOutline(title, '#1d0f09', 1)
    -- local logs = ((snapshot.player or {}).visitor or {}).log or {}
    -- local lines = {}
    -- local actionLabel = {like = '点赞', steal = '偷菜', visit = '拜访'}
    -- for index, entry in ipairs(logs) do
    --     if index > 6 then
    --         break
    --     end
    --     local timeText = os.date('%H:%M', (entry.time or 0))
    --     local actionText = actionLabel[entry.action] or (entry.action or '')
    --     local detail = entry.detail or ''
    --     lines[#lines + 1] = string.format('[%s] %s %s %s', timeText, entry.from or '??', actionText, detail)
    -- end
    -- if #lines == 0 then
    --     lines[1] = '暂无访客记录'
    -- end
    -- local content = table.concat(lines, '\n') .. '\n最多保留30条，自动滚动。'
    -- NPC_UI_HELPER.createRichText(panel, 'visitor_text', 0, 40, content, {width = 520, height = 20, anchor = {x = 0.5, y = 1}, color = colors.primary})
end

local shopTabs = {
    {id = 'seeds', label = '种子'},
    {id = 'materials', label = '材料'},
    {id = 'eggs', label = '灵蛋'},
    {id = 'decorate', label = '装扮'},
}
local shapeTabs = {
    {id = 'statue', label = '种子'},
    {id = 'cave', label = '材料'},
    {id = 'welcome', label = '灵蛋'},
    {id = 'spring', label = '装扮'},
    {id = 'wall', label = '装扮'},
}



-- ===== 商城与装扮 =====
local function drawShop(node, snapshot, npcid)

    local function GUI_Shop_createLabel(Label_node,titles_sign)
        GUI:removeAllChildren(Label_node)
        if shopTabs[titles_sign] == nil then
            return
        end

        local cfg = snapshot.cfg or {}
        local player = snapshot.player or {}

        if shopTabs[titles_sign].id == 'seeds' then
            local config = cfg.shop and cfg.shop.seeds or {}

            GUI:Image_Create(Label_node, "wz1", 550, 20, "res/custom/one_city/shape/wz1.png")


            local ScrollView = GUI:ScrollView_Create(Label_node, "ScrollView", 40, 0, 670, 440, 1)
            GUI:ScrollView_setBounceEnabled(ScrollView, true)
            GUI:ScrollView_setInnerContainerSize(ScrollView, 670, ((180 + 20) * math.ceil(#config/3)) > 440 and ((180 + 20) * math.ceil(#config/3)) or 440)
            local dbLayout = GUI:Layout_Create(ScrollView, "dbLayout", 0,0, 670, ((180 + 20) * math.ceil(#config/3)) > 440 and ((180 + 20) * math.ceil(#config/3)) or 440)
            for k,v in ipairs(config) do
                local kuang = GUI:Image_Create(dbLayout, "kuang"..k, 0, 0.00, "res/custom/three_city/xianfu/shop/kuang.png")
                local wz5 = GUI:Text_Create(kuang, "wz5",142/2, 162, 18, "#FF0000", v.name)
                GUI:setAnchorPoint(wz5, 0.5, 0.5)

                local cost = GUI:RichText_Create(kuang, "cost", 142/2, 50,  ItemNumByTable(v.cost), 500, 18, "#f7f7de", 3,nil,nil,{outlineSize = 2,outlineColor = SL:ConvertColorFromHexString("#100808")})
                GUI:setAnchorPoint(cost, 0.5, 0.5)
                
                GUI:setAnchorPoint(GUI:ItemShow_Create(kuang, "item", 70, 118, {index= SL:GetMetaValue("ITEM_INDEX_BY_NAME",v.seed),count = 1,look= true})
                , 0.5, 0.5)

                local btn = NPC_UI_HELPER.createPrimaryButton(kuang, 'btn', 142/2, 18, "", function()
                    sendAction(npcid, 'buySeed', {id = v.id, amount = 1})
                end,{skin = "res/custom/three_city/xianfu/shop/btn.png"})
                GUI:setAnchorPoint(btn, 0.5, 0.5)
                    
            end
            GUI:UserUILayout(dbLayout, {dir=3,addDir=1,colnum = 3,gap = {x=30, y=20}})
        elseif shopTabs[titles_sign].id == 'materials' then
            -- 材料 
            local config = cfg.shop and cfg.shop.materials or {}

            GUI:Image_Create(Label_node, "wz1", 550, 20, "res/custom/one_city/shape/wz1.png")


            local ScrollView = GUI:ScrollView_Create(Label_node, "ScrollView", 40, 0, 670, 440, 1)
            GUI:ScrollView_setBounceEnabled(ScrollView, true)
            GUI:ScrollView_setInnerContainerSize(ScrollView, 670, ((180 + 20) * math.ceil(#config/3)) > 440 and ((180 + 20) * math.ceil(#config/3)) or 440)
            local dbLayout = GUI:Layout_Create(ScrollView, "dbLayout", 0,0, 670, ((180 + 20) * math.ceil(#config/3)) > 440 and ((180 + 20) * math.ceil(#config/3)) or 440)
            for k,v in ipairs(config) do
                local kuang = GUI:Image_Create(dbLayout, "kuang"..k, 0, 0.00, "res/custom/three_city/xianfu/shop/kuang.png")
                local wz5 = GUI:Text_Create(kuang, "wz5",142/2, 162, 18, "#FF0000", v.name)
                GUI:setAnchorPoint(wz5, 0.5, 0.5)

                local cost = GUI:RichText_Create(kuang, "cost", 142/2, 50,  ItemNumByTable(v.cost), 500, 18, "#f7f7de", 3,nil,nil,{outlineSize = 2,outlineColor = SL:ConvertColorFromHexString("#100808")})
                GUI:setAnchorPoint(cost, 0.5, 0.5)
                
                GUI:setAnchorPoint(GUI:ItemShow_Create(kuang, "item", 70, 118, {index= SL:GetMetaValue("ITEM_INDEX_BY_NAME",v.seed),count = 1,look= true})
                , 0.5, 0.5)

                local btn = NPC_UI_HELPER.createPrimaryButton(kuang, 'btn', 142/2, 18, "", function()
                    sendAction(npcid, 'buyMaterial', {id = v.id, amount = 1})
                end,{skin = "res/custom/three_city/xianfu/shop/btn.png"})
                GUI:setAnchorPoint(btn, 0.5, 0.5)
                    
            end
            GUI:UserUILayout(dbLayout, {dir=3,addDir=1,colnum = 3,gap = {x=30, y=20}})
        elseif shopTabs[titles_sign].id == 'eggs' then
            -- 蛋类 
            local config = cfg.shop and cfg.shop.eggs or {}

            GUI:Image_Create(Label_node, "wz1", 550, 20, "res/custom/one_city/shape/wz1.png")


            local ScrollView = GUI:ScrollView_Create(Label_node, "ScrollView", 40, 0, 670, 440, 1)
            GUI:ScrollView_setBounceEnabled(ScrollView, true)
            GUI:ScrollView_setInnerContainerSize(ScrollView, 670, ((180 + 20) * math.ceil(#config/3)) > 440 and ((180 + 20) * math.ceil(#config/3)) or 440)
            local dbLayout = GUI:Layout_Create(ScrollView, "dbLayout", 0,0, 670, ((180 + 20) * math.ceil(#config/3)) > 440 and ((180 + 20) * math.ceil(#config/3)) or 440)
            for k,v in ipairs(config) do
                local kuang = GUI:Image_Create(dbLayout, "kuang"..k, 0, 0.00, "res/custom/three_city/xianfu/shop/kuang.png")
                local wz5 = GUI:Text_Create(kuang, "wz5",142/2, 162, 18, "#FF0000", v.name)
                GUI:setAnchorPoint(wz5, 0.5, 0.5)

                local cost = GUI:RichText_Create(kuang, "cost", 142/2, 50,  ItemNumByTable(v.cost), 500, 18, "#f7f7de", 3,nil,nil,{outlineSize = 2,outlineColor = SL:ConvertColorFromHexString("#100808")})
                GUI:setAnchorPoint(cost, 0.5, 0.5)
                
                GUI:setAnchorPoint(GUI:ItemShow_Create(kuang, "item", 70, 118, {index= SL:GetMetaValue("ITEM_INDEX_BY_NAME",v.seed),count = 1,look= true})
                , 0.5, 0.5)

                local btn = NPC_UI_HELPER.createPrimaryButton(kuang, 'btn', 142/2, 18, "", function()
                    sendAction(npcid, 'buyEgg', {id = v.id, amount = 1})
                end,{skin = "res/custom/three_city/xianfu/shop/btn.png"})
                GUI:setAnchorPoint(btn, 0.5, 0.5)
                    
            end
            GUI:UserUILayout(dbLayout, {dir=3,addDir=1,colnum = 3,gap = {x=30, y=20}})
        elseif shopTabs[titles_sign].id == 'decorate' then
            -- 装扮
            local config = safePairs(cfg.decorate or {})

            GUI:Image_Create(Label_node, "wz1", 550, 20, "res/custom/one_city/shape/wz1.png")

            local ScrollView = GUI:ScrollView_Create(Label_node, "ScrollView", 40, 0, 670, 440, 1)
            GUI:ScrollView_setBounceEnabled(ScrollView, true)
            GUI:ScrollView_setInnerContainerSize(ScrollView, 670, ((180 + 20) * math.ceil(#config/3)) > 440 and ((180 + 20) * math.ceil(#config/3)) or 440)
            local dbLayout = GUI:Layout_Create(ScrollView, "dbLayout", 0,0, 670, ((180 + 20) * math.ceil(#config/3)) > 440 and ((180 + 20) * math.ceil(#config/3)) or 440)

            local owned = ((player.decoration or {}).owned) or {}
            local equipped = (player.decoration or {}).equipped

            for k,v in ipairs(config) do
                local kuang = GUI:Image_Create(dbLayout, "kuang"..k, 0, 0.00, "res/custom/three_city/xianfu/shop/kuang.png")
                local wz5 = GUI:Text_Create(kuang, "wz5",142/2, 162, 18, "#FF0000", string.format("%s +%s仙华", v.name or v.id or "装扮", formatNumber(v.xiangHua or 0)))
                GUI:setAnchorPoint(wz5, 0.5, 0.5)

                local costText = ItemNumByTable(v.cost)
                local cost = GUI:RichText_Create(kuang, "cost", 142/2, 50, costText, 500, 18, "#f7f7de", 3,nil,nil,{outlineSize = 2,outlineColor = SL:ConvertColorFromHexString("#100808")})
                GUI:setAnchorPoint(cost, 0.5, 0.5)

                -- 装扮不一定有物品条目，优先使用 icon 字段，其次尝试道具索引
                if v.icon then
                    local icon = GUI:Image_Create(kuang, "icon"..k, 70, 118, v.icon)
                    GUI:setAnchorPoint(icon, 0.5, 0.5)
                else
                    local index = SL:GetMetaValue("ITEM_INDEX_BY_NAME", v.item or v.id or "")
                    if index then
                        GUI:setAnchorPoint(GUI:ItemShow_Create(kuang, "item"..k, 70, 118, {index = index,count = 1,look= true}), 0.5, 0.5)
                    end
                end
                local own = owned[""..v.id]
                if own then
                    
                    GUI:setAnchorPoint(GUI:Image_Create(kuang, "ok", 142/2, 23, "res/wy/public/6.png")
                    , 0.5, 0.5)
                else
                    local btn = NPC_UI_HELPER.createPrimaryButton(kuang, 'btn', 142/2, 18, "", 
                        function()
                            sendAction(npcid, 'buyDecoration', {decoId = v.id})
                        end
                    , {skin = "res/custom/three_city/xianfu/shop/btn.png"})
                    GUI:setAnchorPoint(btn, 0.5, 0.5)
                end

            end

            GUI:UserUILayout(dbLayout, {dir=3,addDir=1,colnum = 3,gap = {x=30, y=20}})
        end

    end

    

    npc.xjm_window = NPC_UI_HELPER.ensureWindow(nil, npcid, {
        windowName = "npc_anniu_44_xjm",
        overlay = {skin = "res/public/1900000651_1.png"},
        background = {skin = "res/custom/three_city/xianfu/shop/bg.png"},
        title = {x = 56, y = 464, skin = "res/custom/three_city/xianfu/shop/title.png"},
        closeButton = {x = 330 + 220 + 185, y = 180 + 180 + 103, skin = "res/wy/public/close_red_big.png"},
    })
    npc.xjm_node = npc.xjm_window.node

    if isGuestMode() then
        SL:ShowSystemTips("<font color='#FF0000'>拜访模式不可使用商城与装扮功能，请返回自宅后再尝试。</font>")
        return
    end
    
    GUI:Text_Create(npc.xjm_node, "t_money", 170 + 200, 440 + 28, 18, "#f7f7de", string.format("当前仙府币：%s", SL:GetMetaValue("TMONEY", "仙府币")), nil, nil, {outlineSize = 2,outlineColor = SL:ConvertColorFromHexString("#100808")})

    npc.cbl_list = GUI:ListView_Create(npc.xjm_node, "cbl_list", -5, 10, 170, 440, 1)
    GUI:ListView_setGravity(npc.cbl_list, 1)
    GUI:ListView_setItemsMargin(npc.cbl_list, 10)
    npc.Label = GUI:Node_Create(npc.xjm_node, "Label", 170, 15)

    npc.titles_sign = npc.titles_sign or 1
    for i = 1, 4 do
        if not (i == 2 or i == 3) then
            local cbl_item = GUI:Button_Create(npc.cbl_list, "item" .. i, 0, 0, "res/custom/three_city/xianfu/shop/list/"..(npc.titles_sign == i and "l" or "n").."/"..i..".png")
            -- GUI:Button_setTitleText(cbl_item, titles[i])
            -- GUI:Button_setTitleFontSize(cbl_item, 14)
            GUI:Image_Create(npc.cbl_list, "fgx"..i, 0, 0, "res/custom/fulitating/list/fgx.png")
            GUI:addOnClickEvent(cbl_item, function()
                GUI:Button_loadTextureNormal(GUI:ui_delegate(npc.cbl_list)["item" .. npc.titles_sign], "res/custom/three_city/xianfu/shop/list/n/"..npc.titles_sign..".png")
                npc.titles_sign = i
                GUI_Shop_createLabel(npc.Label,i)

                GUI:Button_loadTextureNormal(GUI:ui_delegate(npc.cbl_list)["item" .. npc.titles_sign], "res/custom/three_city/xianfu/shop/list/l/"..npc.titles_sign..".png")
            end)
        end
        
    end
    GUI_Shop_createLabel(npc.Label,npc.titles_sign)

    SL:RegisterLUAEvent(LUA_EVENT_CLOSEWIN, "关闭界面", function(self)
        if self == "npc_anniu_44_xjm"  then
            SL:UnRegisterLUAEvent(LUA_EVENT_CLOSEWIN, "关闭界面")
            local s = ensureState()
            if s.menuTab ~= "farm" then
                s.menuTab = "farm"
                npc.titles_sign = 1
                npc.render()
            end
        end
    end)


    -- local panel = GUI:Node_Create(node, 'shop_panel', layout.shop.x, layout.shop.y)
    -- GUI:setAnchorPoint(panel, 0.5, 0.5)
    -- local title = GUI:Text_Create(panel, 'shop_title', 0, 120, 20, colors.primary, '商城 / 装扮')
    -- GUI:setAnchorPoint(title, 0.5, 0)
    -- GUI:Text_enableOutline(title, '#1d0f09', 1)

    -- local state = ensureState()
    -- for idx, tab in ipairs(shopTabs) do
    --     local btn = NPC_UI_HELPER.createPrimaryButton(panel, 'shop_tab_' .. tab.id, -150 + (idx - 1) * 100, 90, tab.label, function()
    --         state.shopTab = tab.id
    --         npc.render()
    --     end)
    --     GUI:Button_setBright(btn, state.shopTab ~= tab.id)
    -- end

    -- local rows = {}
    -- local cfg = snapshot.cfg or {}
    -- local player = snapshot.player or {}
    -- local tabId = state.shopTab
    -- if tabId == 'seeds' then
    --     for _, entry in ipairs(cfg.shop and cfg.shop.seeds or {}) do
    --         local plant = (cfg.plant or {})[entry.seed]
    --         local canSteal = plant and plant.canSteal and '可偷' or '不可偷'
    --         local reward = summarizeProduct(plant and plant.product)
    --         local desc = string.format('成熟：%s｜奖励：%s｜%s', formatSeconds((plant and plant.matureTime) or 0), reward ~= '' and reward or '—', canSteal)
    --         rows[#rows + 1] = {
    --             name = entry.name,
    --             desc = string.format('%s｜价格：%s', desc, formatCost(entry.cost)),
    --             button = '购买',
    --             callback = function()
    --                 sendAction(npcid, 'buySeed', {id = entry.id, amount = 1})
    --             end,
    --         }
    --     end
    -- elseif tabId == 'eggs' then
    --     for _, entry in ipairs(cfg.shop and cfg.shop.eggs or {}) do
    --         local eggCfg = (cfg.pet and cfg.pet.eggs) and cfg.pet.eggs[entry.id]
    --         local beast = eggCfg and eggCfg.beast or {}
    --         local desc = string.format('灵兽：%s｜上限：%s级｜价格：%s', beast.type or '--', formatNumber(beast.maxLevel or 1), formatCost(entry.cost))
    --         rows[#rows + 1] = {
    --             name = entry.name,
    --             desc = desc,
    --             button = '购买',
    --             callback = function()
    --                 sendAction(npcid, 'buyEgg', {id = entry.id, amount = 1})
    --             end,
    --         }
    --     end
    -- elseif tabId == 'materials' then
    --     for _, entry in ipairs(cfg.shop and cfg.shop.materials or {}) do
    --         local desc = string.format('宠物养成材料｜价格：%s', formatCost(entry.cost))
    --         rows[#rows + 1] = {
    --             name = entry.name,
    --             desc = desc,
    --             button = '购买',
    --             callback = function()
    --                 sendAction(npcid, 'buyMaterial', {id = entry.id, amount = 1})
    --             end,
    --         }
    --     end
    -- elseif tabId == 'decorate' then
    --     local owned = ((player.decoration or {}).owned) or {}
    --     local equipped = (player.decoration or {}).equipped
    --     for _, entry in ipairs(safePairs(cfg.decorate or {})) do
    --         local own = owned[entry.id]
    --         local status
    --         local button
    --         local callback
    --         if own then
    --             if equipped == entry.id then
    --                 status = '已佩戴'
    --             else
    --                 button = '佩戴'
    --                 callback = function()
    --                     sendAction(npcid, 'equipDecoration', {decoId = entry.id})
    --                 end
    --             end
    --         else
    --             button = '购买'
    --             callback = function()
    --                 sendAction(npcid, 'buyDecoration', {decoId = entry.id})
    --             end
    --         end
    --         rows[#rows + 1] = {
    --             name = string.format('%s（+%s仙华）', entry.name, formatNumber(entry.xiangHua or 0)),
    --             desc = string.format('价格：%s｜%s', formatCost(entry.cost), status or '装扮可永久增加仙华（装备时生效）'),
    --             button = button,
    --             status = status,
    --             callback = callback,
    --         }
    --     end
    -- end

    -- local startY = 60
    -- for idx, row in ipairs(rows) do
    --     local y = startY - (idx - 1) * 30
    --     local nameLabel = GUI:Text_Create(panel, 'shop_row_name_' .. idx, -150, y, 18, colors.primary, row.name or '')
    --     GUI:setAnchorPoint(nameLabel, 0, 0.5)
    --     GUI:Text_enableOutline(nameLabel, '#1d0f09', 1)
    --     local descLabel = GUI:Text_Create(panel, 'shop_row_desc_' .. idx, -150, y - 16, 16, colors.detail, row.desc or '')
    --     GUI:setAnchorPoint(descLabel, 0, 0.5)
    --     GUI:Text_enableOutline(descLabel, '#0d1b26', 1)
    --     if row.button and row.callback then
    --         local btn = NPC_UI_HELPER.createPrimaryButton(panel, 'shop_btn_' .. idx, 140, y - 8, row.button, row.callback)
    --         GUI:setAnchorPoint(btn, 0, 0.5)
    --     elseif row.status then
    --         local statusLabel = GUI:Text_Create(panel, 'shop_status_' .. idx, 140, y - 8, 16, colors.warning, row.status)
    --         GUI:setAnchorPoint(statusLabel, 0, 0.5)
    --     end
    -- end

    -- NPC_UI_HELPER.createRichText(panel, 'shop_tip', 0, -80, '装扮可永久增加仙华值（装备时生效）', {width = 360, height = 18, anchor = {x = 0.5, y = 1}, color = colors.warning})
end

-- ===== 装扮 =====
local function drawshape(node, snapshot, npcid)

    local function GUI_Shop_createLabel(Label_node,titles_sign)
        GUI:removeAllChildren(Label_node)
        if shapeTabs[titles_sign] == nil then
            return
        end
        local config = npc._config.DecorateplaceCfg[shapeTabs[titles_sign].id] or {}


        GUI:Image_Create(Label_node, "wz1", 550, 100, "res/custom/one_city/shape/wz1.png")
        local player = snapshot.player or {}

        local owned = ((player.decoration or {}).owned) or {}
        local equipped = (player.decoration or {}).equipped
        -- --SL:dump(owned, "owned")
        -- --SL:dump(equipped, "equipped")


        local ScrollView = GUI:ScrollView_Create(Label_node, "ScrollView", 40, 0, 670, 440, 1)
        GUI:ScrollView_setBounceEnabled(ScrollView, true)
        GUI:ScrollView_setInnerContainerSize(ScrollView, 670, ((180 + 20) * math.ceil(#config.list/3)) > 440 and ((180 + 20) * math.ceil(#config.list/3)) or 440)
        local dbLayout = GUI:Layout_Create(ScrollView, "dbLayout", 0,0, 670, ((180 + 20) * math.ceil(#config.list/3)) > 440 and ((180 + 20) * math.ceil(#config.list/3)) or 440)
        local num = 0
        for k,v in ipairs(config.list) do
            if owned[tostring(v)] == nil then
                goto continue
            end
            num = num + 1
            local kuang = GUI:Image_Create(dbLayout, "kuang"..k, 0, 0.00, "res/custom/three_city/xianfu/zhuangshi/kuang.png")
            local itme = npc._config.DecorateCfg[v]
            local wz5 = GUI:Text_Create(kuang, "wz5",145/2, 143, 16, "#FF0000", itme.name)
            GUI:setAnchorPoint(wz5, 0.5, 0.5)

            
            GUI:setAnchorPoint(GUI:Text_Create(kuang, "xhz",145/2, 42, 16, "#FF0000", "+"..itme.xiangHua)
            , 0.5, 0.5)
            if equipped and equipped[shapeTabs[titles_sign].id] == tostring(v) then
                local yifu = GUI:Image_Create(kuang, "yifu", 145/2, 18, "res/custom/three_city/xianfu/zhuangshi/new.png")
                GUI:setAnchorPoint(yifu, 0.5, 0.5)
            else
                local btn = NPC_UI_HELPER.createPrimaryButton(kuang, 'btn', 145/2, 18, "", function()
                    sendAction(npcid, 'equipDecoration', {decoId = v})
                end,{skin = "res/custom/three_city/xianfu/zhuangshi/btn.png"})
                GUI:setAnchorPoint(btn, 0.5, 0.5)
            end
            ::continue::
        end
        GUI:UserUILayout(dbLayout, {dir=3,addDir=1,colnum = 3,gap = {x=30, y=20}})
        if num == 0 then
            local emptyTip = GUI:Text_Create(Label_node, 'empty_tip', 300, 200, 20, colors.warning, '暂无已拥有的装扮，快去商城购买吧！')
            GUI:setAnchorPoint(emptyTip, 0.5, 0.5)
        end
    end

        

    

    npc.xjm_window = NPC_UI_HELPER.ensureWindow(nil, npcid, {
        windowName = "npc_anniu_44_xjm",
        overlay = {skin = "res/public/1900000651_1.png"},
        background = {skin = "res/custom/three_city/xianfu/zhuangshi/bg.png"},
        title = {x = 56, y = 464, skin = "res/custom/three_city/xianfu/zhuangshi/title.png"},
        closeButton = {x = 330 + 220 + 185, y = 180 + 180 + 103, skin = "res/wy/public/close_red_big.png"},
    })
    npc.xjm_node = npc.xjm_window.node

    if isGuestMode() then
        SL:ShowSystemTips("<font color='#FF0000'>拜访模式不可使用商城与装扮功能，请返回自宅后再尝试。</font>")
        return
    end

    npc.cbl_list = GUI:ListView_Create(npc.xjm_node, "cbl_list", -5, 10, 170, 440, 1)
    GUI:ListView_setGravity(npc.cbl_list, 1)
    GUI:ListView_setItemsMargin(npc.cbl_list, 10)
    npc.Label = GUI:Node_Create(npc.xjm_node, "Label", 170, 15)

    npc.titles_sign = npc.titles_sign or 1
    for i = 1, 5 do
        local cbl_item = GUI:Button_Create(npc.cbl_list, "item" .. i, 0, 0, "res/custom/three_city/xianfu/zhuangshi/list/"..(npc.titles_sign == i and "l" or "n").."/"..i..".png")
        -- GUI:Button_setTitleText(cbl_item, titles[i])
        -- GUI:Button_setTitleFontSize(cbl_item, 14)
        GUI:Image_Create(npc.cbl_list, "fgx"..i, 0, 0, "res/custom/fulitating/list/fgx.png")
        GUI:addOnClickEvent(cbl_item, function()
            GUI:Button_loadTextureNormal(GUI:ui_delegate(npc.cbl_list)["item" .. npc.titles_sign], "res/custom/three_city/xianfu/zhuangshi/list/n/"..npc.titles_sign..".png")
            npc.titles_sign = i
            GUI_Shop_createLabel(npc.Label,i)

            GUI:Button_loadTextureNormal(GUI:ui_delegate(npc.cbl_list)["item" .. npc.titles_sign], "res/custom/three_city/xianfu/zhuangshi/list/l/"..npc.titles_sign..".png")
        end)
    end
    GUI_Shop_createLabel(npc.Label,npc.titles_sign)

    local btn = NPC_UI_HELPER.createPrimaryButton(npc.xjm_node, 'btn', 650, 50, "", function()
        npc.titles_sign = 4
        drawShop(node, snapshot, npcid)
    end,{skin = "res/custom/three_city/xianfu/zhuangshi/btn_shop.png"})
    GUI:setAnchorPoint(btn, 0.5, 0.5)

    SL:RegisterLUAEvent(LUA_EVENT_CLOSEWIN, "关闭界面", function(self)
        if self == "npc_anniu_44_xjm"  then
            SL:UnRegisterLUAEvent(LUA_EVENT_CLOSEWIN, "关闭界面")
            local s = ensureState()
            if s.menuTab ~= "farm" then
                s.menuTab = "farm"
                npc.titles_sign = 1
                npc.render()
            end
        end
    end)
end

-- 读取当前仙府等级可用的灵草列表，仅展示已解锁的播种项。
buildUnlockedPlantList = function(snapshot)
    local player = (snapshot and snapshot.player) or {}
    local plantCfg = (snapshot and snapshot.cfg and snapshot.cfg.plant) or {}
    local playerLevel = tonumber(player.level or 1) or 1
    local result = {}
    for _, entry in ipairs(buildPlantList(plantCfg)) do
        local needLevel = tonumber((entry.cfg or {}).need_level or 1) or 1
        if playerLevel >= needLevel then
            result[#result + 1] = entry
        end
    end
    return result
end

-- 组装当前等级与下一级需求说明，供顶部总览与升级按钮提示复用。
buildLevelSummary = function(snapshot)
    local player = (snapshot and snapshot.player) or {}
    local cfg = (snapshot and snapshot.cfg) or {}
    local level = tonumber(player.level or 1) or 1
    local openSlots = tonumber(player.open_slots or 0) or 0
    local plotUnlock = tonumber(player.plot_unlock or 0) or 0
    local growth = ((player.growth or {}).total) or 0
    local dailyGrowth = (((player.growth or {}).daily_total or {}).count) or 0
    local levelStats = player.level_stats or {}
    local nextCfg = (cfg.level_cfg or {})[level + 1]
    local lines = {
        string.format("<font size='18' color='#9fe9ff'>已解锁地块</font><font size='18' color='#ffffff'>%s</font>   \n <font size='18' color='#9fe9ff'>已解锁神石槽</font><font size='18' color='#ffffff'>%s</font>", formatNumber(plotUnlock), formatNumber(openSlots)),
        string.format("<font size='18' color='#9fe9ff'>今日成长</font><font size='18' color='#ffffff'>%s/%s</font>  \n  <font size='18' color='#9fe9ff'>累计成长</font><font size='18' color='#ffffff'>%s</font>  \n  <font size='18' color='#FF00FF'>成长值可以通过仙府的各种行为获得</font>", formatNumber(dailyGrowth), formatNumber(cfg.growth_daily_limit or 0), formatNumber(growth)),
    }
    local progressList = {}
    if nextCfg then
        -- lines[#lines + 1] = string.format("<font size='18' color='#ffd27a'>升%d级需求</font>", level + 1)
        progressList[#progressList + 1] = {
            label = "成长值",
            now = tonumber(growth or 0) or 0,
            need = tonumber(nextCfg.need_growth or 0) or 0,
        }
        if tonumber(nextCfg.need_harvest or 0) > 0 then
            progressList[#progressList + 1] = {
                label = "收获低阶灵草",
                now = tonumber(levelStats.harvest_low or 0) or 0,
                need = tonumber(nextCfg.need_harvest or 0) or 0,
            }
        end
        if tonumber(nextCfg.need_refine_low or 0) > 0 then
            progressList[#progressList + 1] = {
                label = "炼制下品丹药",
                now = tonumber(levelStats.refine_low or 0) or 0,
                need = tonumber(nextCfg.need_refine_low or 0) or 0,
            }
        elseif tonumber(nextCfg.need_refine_mid or 0) > 0 then
            progressList[#progressList + 1] = {
                label = "炼制中品丹药",
                now = tonumber(levelStats.refine_mid or 0) or 0,
                need = tonumber(nextCfg.need_refine_mid or 0) or 0,
            }
        end
        for _, cost in ipairs(nextCfg.cost or {}) do
            local itemName = tostring(cost[1] or "")
            local needNum = tonumber(cost[2] or 0) or 0
            if itemName ~= "" and needNum > 0 then
                progressList[#progressList + 1] = {
                    label = itemName,
                    now = getClientItemCount(itemName),
                    need = needNum,
                }
            end
        end
    else
        lines[#lines + 1] = "<font size='18' color='#a6f0a1'>当前已达仙府最高等级</font>"
    end
    return {
        level = level,
        summary = table.concat(lines, "<br>"),
        progress = progressList,
        hasNext = nextCfg ~= nil,
    }
end

-- ===== 仙府娃娃机 =====
local function drawDollMachine(node, snapshot, npcid)
    if isGuestMode() then
        SL:ShowSystemTips("<font color='#FF0000'>拜访模式不可使用娃娃机。</font>")
        return
    end

    local doll = getDollData(snapshot)
    local cfg = getDollCfg()
    local state = ensureState()

    local root = GUI:Node_Create(node, 'doll_machine_panel', 0, 0)
    drawDollSideTabs(root, 'doll_machine')

    local title = GUI:Image_Create(root, 'doll_machine_title', -300, cogin.h / 2 - 78, "res/custom/three_city/xianfu/immortal_estate_panel/title.png")
    GUI:setAnchorPoint(title, 0, 1)

    local machineWrap = GUI:Node_Create(root, 'machine_wrap', -360, -182)
    GUI:setAnchorPoint(machineWrap, 0, 0)
    local anim = GUI:Frames_Create(machineWrap, "machine_anim", 0, 0, "res/custom/three_city/xianfu/immortal_estate_panel/doll_machine/bg/eff_", ".png", 1, 150, {speed = 60, count = 150, loop = -1})
    GUI:setAnchorPoint(anim, 0, 0)
    GUI:setScale(anim, 0.86)

    GUI:Image_Create(root, 'rule_title', 210, 118, "res/custom/three_city/xianfu/immortal_estate_panel/doll_machine/game_rules.png")
    GUI:Image_Create(root, 'cost_title', 210, 2, "res/custom/three_city/xianfu/immortal_estate_panel/doll_machine/required_materials.png")
    local infoBg = GUI:Image_Create(root, 'info_bg', 135, -220, "res/custom/three_city/xianfu/immortal_estate_panel/doll_machine/bottom_transparent.png")
    GUI:setContentSize(infoBg, 352, 170)

    local costText = formatCost(doll.current_cost or cfg.normal_draw_cost or {})
    local fixedRewardText = formatCost(cfg.every_draw_reward or {})
    local pityNeed = doll.pity_need or cfg.pity_need or 35

    local resultCfg = nil
    local lastResultId = ((state.lastDollResult or {}).resultId) or doll.last_result
    if lastResultId and lastResultId ~= '' then
        resultCfg = getDollResultCfg(lastResultId)
    end

    if resultCfg then
        GUI:Text_Create(root, 'doll_result_name', 165, -145, 19, "#ffd66b", string.format("最近获得：%s[%s]", resultCfg.name or "", resultCfg.quality_name or ""), nil, nil, {outlineSize = 2, outlineColor = SL:ConvertColorFromHexString("#100808")})
        GUI:Text_Create(root, 'doll_result_desc', 165, -173, 17, "#ffffff", resultCfg.attr_desc or "", nil, nil, {outlineSize = 2, outlineColor = SL:ConvertColorFromHexString("#100808")})
        local asset = getDollAsset(lastResultId)
        if asset then
            local preview = GUI:Image_Create(root, 'doll_preview', 328, -196, asset)
            GUI:setScale(preview, 0.82)
        end
    else
        GUI:Text_Create(root, 'doll_result_empty', 165, -160, 18, "#ffffff", "尚未抓到娃娃", nil, nil, {outlineSize = 2, outlineColor = SL:ConvertColorFromHexString("#100808")})
    end

    local drawBtn = NPC_UI_HELPER.createPrimaryButton(root, 'doll_draw_btn', 245, -240, "", function()
        sendAction(npcid, 'dollDraw', {})
    end, {skin = "res/custom/three_city/xianfu/immortal_estate_panel/doll_machine/draw_one.png"})
    GUI:setAnchorPoint(drawBtn, 0.5, 0.5)
end

-- ===== 收藏柜 =====
local function drawDollCabinet(node, snapshot, npcid)
    if isGuestMode() then
        SL:ShowSystemTips("<font color='#FF0000'>拜访模式不可查看收藏柜。</font>")
        return
    end

    local doll = getDollData(snapshot)
    local cfg = getDollCfg()
    local root = GUI:Node_Create(node, 'doll_cabinet_panel', 0, 0)
    drawDollSideTabs(root, 'doll_cabinet')

    local title = GUI:Image_Create(root, 'doll_cabinet_title', -300, cogin.h / 2 - 78, "res/custom/three_city/xianfu/immortal_estate_panel/title.png")
    GUI:setAnchorPoint(title, 0, 1)

    local bg = GUI:Image_Create(root, 'cabinet_bg', -370, -215, "res/custom/three_city/xianfu/immortal_estate_panel/collection_cabinet/collection_cabinet_background.png")
    GUI:setAnchorPoint(bg, 0, 0)


    local scroll = GUI:ScrollView_Create(root, "cabinet_scroll", -332, -176, 690, 432, 1)
    GUI:ScrollView_setBounceEnabled(scroll, true)

    local order = cfg.cabinet_order or {}
    local totalRows = math.ceil(math.max(#order, 1) / 5)
    local innerH = math.max(432, totalRows * 238)
    GUI:ScrollView_setInnerContainerSize(scroll, 690, innerH)
    local container = GUI:Layout_Create(scroll, "cabinet_layout", 0, 0, 690, innerH)

    for idx, resultId in ipairs(order) do
        local resultCfg = getDollResultCfg(resultId)
        local col = (idx - 1) % 5
        local row = math.floor((idx - 1) / 5)
        local posX = 18 + col * 132
        local posY = innerH - 18 - row * 214
        local itemNode = GUI:Node_Create(container, 'cabinet_item_' .. idx, posX, posY)
        local asset = getDollAsset(resultId)
        if asset then
            local img = GUI:Image_Create(itemNode, 'cabinet_img_' .. idx, 0, -190, asset)
            GUI:setScale(img, 0.9)
        else
            GUI:Image_Create(itemNode, 'cabinet_empty_' .. idx, 47, -150, "res/custom/three_city/xianfu/immortal_estate_panel/doll_machine/empty.png")
        end
        local ownedCount = tonumber((doll.owned or {})[resultId]) or 0
        if ownedCount > 0 then
            GUI:Image_Create(itemNode, 'cabinet_has_' .. idx, 47, -34, "res/custom/three_city/xianfu/immortal_estate_panel/doll_machine/check_symbol.png")
        end
    end

    GUI:Image_Create(root, 'cabinet_hint', 372, -12, "res/custom/three_city/xianfu/immortal_estate_panel/collection_cabinet/swipe_to_view_all.png")
end

-- 炼丹模块，展示配方/冷却。
local function drawRefine(node, snapshot, npcid)

    local function GUI_Refine_createLabel(Label_node,titles_sign)
        GUI:removeAllChildren(Label_node)

        local cfg = snapshot.cfg or buildLocalSnapshotCfg()
        local refineCfg = cfg.refine or {}
        local recipes = refineCfg.recipes or {}
        local player = snapshot.player or {}
        local lastTime = (player.refine or {}).lastTime or 0
        local cd = refineCfg.furnaceCd or 0
        local remainCd = math.max(0, (lastTime + cd) - serverNow())
        local ready = remainCd <= 0
        local collection = player.refine and player.refine.collection or {}
        local recipeNames = {}
        for recipeName in pairs(recipes) do
            recipeNames[#recipeNames + 1] = recipeName
        end
        table.sort(recipeNames, function(a, b)
            local aid = tonumber(SL:GetMetaValue("ITEM_INDEX_BY_NAME", a)) or 0
            local bid = tonumber(SL:GetMetaValue("ITEM_INDEX_BY_NAME", b)) or 0
            if aid == bid then
                return tostring(a) < tostring(b)
            end
            return aid < bid
        end)
        if #recipeNames == 0 then
            local emptyText = GUI:Text_Create(Label_node, "empty_recipe", 375, 210, 20, colors.warning, "当前暂无可炼制丹方")
            GUI:setAnchorPoint(emptyText, 0.5, 0.5)
            GUI:Text_enableOutline(emptyText, "#1d0f09", 1)
            return
        end
        if not recipes[npc.name_sign] then
            npc.name_sign = recipeNames[1]
        end
        local selectedRecipe = recipes[npc.name_sign] or {}
        local selectedCost = selectedRecipe.cost or {}
        local needEquip = refineCfg.needEquip or ""
        local permitReady = hasRefinePermit(refineCfg)

        -- if needEquip ~= "" then
        --     local permitText = permitReady and string.format("已装备：%s", needEquip) or string.format("炼丹前需装备：%s", needEquip)
        --     local permitLabel = GUI:Text_Create(Label_node, "permit_tip", 375, 340, 18, permitReady and colors.detail or colors.warning, permitText)
        --     GUI:setAnchorPoint(permitLabel, 0.5, 0.5)
        --     GUI:Text_enableOutline(permitLabel, "#1d0f09", 1)
        -- end
        -- if not ready then
        --     local cdLabel = GUI:Text_Create(Label_node, "remainCd", 375, 312, 18, colors.primary, string.format("冷却中：%s", formatSeconds(remainCd)))
        --     GUI:setAnchorPoint(cdLabel, 0.5, 0.5)
        --     GUI:Text_enableOutline(cdLabel, "#1d0f09", 1)
        -- end

        for k, v in ipairs(selectedCost) do
            local kuang = GUI:Image_Create(Label_node, "cost_"..k, 115, 300.00 - (k-1)*60, "res/custom/three_city/xianfu/ldl/kuang.png")
            GUI:setAnchorPoint(
                GUI:ItemShow_Create(kuang, "item", 48 / 2, 52 / 2, { index = SL:GetMetaValue("ITEM_INDEX_BY_NAME",v[1]),count = v[2], look = true, bgVisible = false })
            , 0.5, 0.5)
        end

        GUI:Image_Create(Label_node, "cost", 80, 140.00, "res/custom/three_city/xianfu/ldl/cost.png")

        local btn = NPC_UI_HELPER.createPrimaryButton(Label_node, 'btn_make', 750/2, 80, "", function()
            sendAction(npcid, 'refine', {recipeId = npc.name_sign})
        end,{skin = "res/custom/three_city/xianfu/ldl/btn_make.png"})
        GUI:setAnchorPoint(btn, 0.5, 0.5)
        -- if (not permitReady) or (not ready) then
        --     GUI:setTouchEnabled(btn, false)
        --     GUI:Button_setBright(btn, false)
        -- end

        -- btn = NPC_UI_HELPER.createPrimaryButton(Label_node, 'btn_tj', 750/2 - 230, 80, "", function()
        --     npc.xxjm_window = NPC_UI_HELPER.ensureWindow(nil, npcid, {
        --         windowName = "npc_anniu_44_xxjm",
        --         overlay = {skin = "res/public/1900000651_1.png"},
        --         background = {skin = "res/custom/three_city/xianfu/ldl/tj/bg.png"},
        --         title = {x = 56, y = 464, skin = "res/custom/three_city/xianfu/ldl/tj/title.png"},
        --         closeButton = {x = 330 + 220 + 185, y = 180 + 180 + 103, skin = "res/wy/public/close_red_big.png"},
        --     })
        --     npc.xxjm_node = npc.xxjm_window.node
        --     npc.xx_Label = GUI:Node_Create(npc.xxjm_node, "Label", 15, 15 + 75)

        --     local ScrollView = GUI:ScrollView_Create(npc.xx_Label, "ScrollView", 10, 0, 720, 370, 1)
        --     GUI:ScrollView_setBounceEnabled(ScrollView, true)
        --     local gridHeight = math.max(370, 190 * math.ceil(#recipeNames / 6))
        --     GUI:ScrollView_setInnerContainerSize(ScrollView, 720, gridHeight)
        --     local dbLayout = GUI:Layout_Create(ScrollView, "dbLayout", 0, 0, 720, gridHeight)
        --     for _, recipeName in ipairs(recipeNames) do
        --         local kuang = GUI:Image_Create(dbLayout, "kuang"..recipeName, 0, 0, "res/custom/three_city/xianfu/ldl/tj/kuang.png")
        --         local wz5 = GUI:Text_Create(kuang, "wz5",121/2, 155, 18, "#FF0000", recipeName)
        --         GUI:setAnchorPoint(wz5, 0.5, 0.5)

        --         local itme_kuang = GUI:Image_Create(kuang, "xz_kuang", 121/2, 105.00, "res/custom/three_city/xianfu/ldl/kuang.png")
        --         GUI:setAnchorPoint(itme_kuang, 0.5, 0.5)
        --         UiTools.showItemData(itme_kuang, SL:GetMetaValue("ITEM_DATA",SL:GetMetaValue("ITEM_INDEX_BY_NAME",recipeName)))

        --         if collection and collection[recipeName] then
        --             GUI:setAnchorPoint(GUI:Image_Create(kuang, "ok", 121/2, 55, "res/custom/three_city/xianfu/ldl/tj/ydl.png")
        --             , 0.5, 0.5)
        --         else
        --             local btn = NPC_UI_HELPER.createPrimaryButton(kuang, 'btn', 121/2, 55, "", function()
        --                 npc.name_sign = recipeName
        --                 GUI_Refine_createLabel(npc.Label,npc.name_sign)
        --                 local parent = GUI:GetWindow(nil, "npc_anniu_44_xxjm")
        --                 if parent then
        --                     GUI:Win_Close(parent)
        --                 end
        --             end,{skin = "res/custom/three_city/xianfu/ldl/tj/bntn_lz.png"})
        --             GUI:setAnchorPoint(btn, 0.5, 0.5)
        --         end 
        --     end
        --     GUI:UserUILayout(dbLayout, {dir=3,addDir=1,colnum = 6,gap = {x=0, y=0}})
        -- end,{skin = "res/custom/three_city/xianfu/ldl/btn_tj.png"})
        -- GUI:setAnchorPoint(btn, 0.5, 0.5)
        local recipeNames_f = {
            "下品丹药",
            "中品丹药",
            "上品丹药",
        }

        btn = NPC_UI_HELPER.createPrimaryButton(Label_node, 'btn_xz', 750/2 + 230, 80, "", function()
            npc.xxjm_window = NPC_UI_HELPER.ensureWindow(nil, npcid, {
                windowName = "npc_anniu_44_xxjm",
                overlay = {skin = "res/public/1900000651_1.png"},
                background = {skin = "res/custom/three_city/xianfu/ldl/xz_bg.png"},
                closeButton = {x = 300, y = 180 + 140, skin = "res/wy/public/close_red_big.png"},
            })
            npc.xxjm_node = npc.xxjm_window.node
            npc.xx_Label = GUI:Node_Create(npc.xxjm_node, "Label", 0, 0)

            local ScrollView = GUI:ScrollView_Create(npc.xx_Label, "ScrollView", 45, 40, 280, 240, 1)
            GUI:ScrollView_setBounceEnabled(ScrollView, true)
            GUI:ScrollView_setClippingEnabled(ScrollView, false)
            local iconHeight = math.max(240, (52 + 70) * math.ceil(#recipeNames / 4))
            GUI:ScrollView_setInnerContainerSize(ScrollView, 280, iconHeight + 70)
            local dbLayout = GUI:Layout_Create(ScrollView, "dbLayout", 10, 0, 280, iconHeight + 70)

            for i, recipeName in ipairs(recipeNames) do
                local kuang = GUI:Image_Create(dbLayout, "kuang"..recipeName, 0, 0, "res/custom/three_city/xianfu/ldl/kuang.png")

                local itemShow = GUI:ItemShow_Create(kuang, "item", 48 / 2, 52 / 2, { index = SL:GetMetaValue("ITEM_INDEX_BY_NAME",recipeName), look = true, bgVisible = false })
                GUI:setAnchorPoint(itemShow, 0.5, 0.5)

                local desc = GUI:Text_Create(kuang, "desc",48 / 2,-10, 20, "#FF00FF", recipeNames_f[(i-1)%3 + 1])
                GUI:setAnchorPoint(desc, 0.5, 0.5)
                GUI:Text_setFontName(desc, "fonts/502.ttf")
                GUI:Text_enableOutline(desc, "#100808", 1)

                desc = GUI:Text_Create(kuang, "desc2",48 / 2,-10 - 20, 20, "#8A5A22", recipeName)
                GUI:setAnchorPoint(desc, 0.5, 0.5)
                GUI:Text_setFontName(desc, "fonts/502.ttf")
                GUI:Text_enableOutline(desc, "#100808", 1)

                local btn = NPC_UI_HELPER.createPrimaryButton(kuang, 'btn', 25, -40 - 20, "", function()
                    npc.name_sign = recipeName
                    GUI_Refine_createLabel(npc.Label,npc.name_sign)
                    local parent = GUI:GetWindow(nil, "npc_anniu_44_xxjm")
                    if parent then
                        GUI:Win_Close(parent)
                    end
                end,{skin = "res/custom/three_city/xianfu/ldl/btn_xz1.png"})
                GUI:setAnchorPoint(btn, 0.5, 0.5)
                
            end
            GUI:UserUILayout(dbLayout, {dir=3,addDir=1,colnum = 4,gap = {x=50, y=50}})

        end,{skin = "res/custom/three_city/xianfu/ldl/btn_xz.png"})
        GUI:setAnchorPoint(btn, 0.5, 0.5)

        
        GUI:setAnchorPoint(GUI:Image_Create(btn, "xz_itme", 150/2, 60, "res/custom/three_city/xianfu/ldl/jt.png")
        , 0.5, 0.5)
        local xz_kuang = GUI:Image_Create(btn, "xz_kuang", 150/2, 100.00, "res/custom/three_city/xianfu/ldl/kuang.png")
        GUI:setAnchorPoint(xz_kuang, 0.5, 0.5)
        local itemShow = GUI:ItemShow_Create(xz_kuang, "item", 48 / 2, 52 / 2, { index = SL:GetMetaValue("ITEM_INDEX_BY_NAME",npc.name_sign), look = true, bgVisible = false })
        GUI:setAnchorPoint(itemShow, 0.5, 0.5)

        local desc = GUI:Text_Create(xz_kuang, "desc",50,0, 20, "#8A5A22", npc.name_sign)
        GUI:Text_setFontName(desc, "fonts/502.ttf")
        GUI:Text_enableOutline(desc, "#100808", 1)
    end

        

    

    npc.xjm_window = NPC_UI_HELPER.ensureWindow(nil, npcid, {
        windowName = "npc_anniu_44_xjm",
        overlay = {skin = "res/public/1900000651_1.png"},
        background = {skin = "res/custom/three_city/xianfu/ldl/bg/eff_1.png"},
        title = {x = 56 + 222, y = 464 - 105, skin = "res/custom/three_city/xianfu/ldl/title.png"},
        closeButton = {x = 330 + 220 + 130, y = 180 + 180, skin = "res/wy/public/close_red_big.png"},
    })
    npc.xjm_node = npc.xjm_window.node

    if isGuestMode() then
        SL:ShowSystemTips("<font color='#FF0000'>拜访模式不可使用商城与装扮功能，请返回自宅后再尝试。</font>")
        return
    end

    local eff = GUI:Frames_Create(npc.xjm_window.bg, "eff", 0, 0, "res/custom/three_city/xianfu/ldl/bg/eff_", ".png", 1, 120,
            { speed = 75, count = 120, loop = -1})
    GUI:setLocalZOrder(eff, -1)

    npc.Label = GUI:Node_Create(npc.xjm_node, "Label", 0, 0)

    
    GUI_Refine_createLabel(npc.Label,npc.titles_sign)


    SL:RegisterLUAEvent(LUA_EVENT_CLOSEWIN, "关闭界面", function(self)
        if self == "npc_anniu_44_xjm"  then
            SL:UnRegisterLUAEvent(LUA_EVENT_CLOSEWIN, "关闭界面")
            local s = ensureState()
            if s.menuTab ~= "farm" then
                s.menuTab = "farm"
                npc.render()
            end
        end
    end)


    -- local panel = GUI:Node_Create(node, 'refine_panel', layout.refine.x, layout.refine.y)
    -- GUI:setAnchorPoint(panel, 0.5, 0.5)
    -- local title = GUI:Text_Create(panel, 'refine_title', 0, 80, 20, colors.primary, '炼丹炉')
    -- GUI:setAnchorPoint(title, 0.5, 0)
    -- GUI:Text_enableOutline(title, '#1d0f09', 1)
    -- if isGuestMode() then
    --     NPC_UI_HELPER.createRichText(panel, 'refine_guest_tip', 0, 40, '拜访模式不可使用炼丹炉，请回到自宅。', {width = 360, height = 40, anchor = {x = 0.5, y = 1}, color = colors.warning})
    --     return
    -- end
    -- local cfg = snapshot.cfg or {}
    -- local recipes = cfg.refine and cfg.refine.recipes or {}
    -- local player = snapshot.player or {}
    -- local herbs = player.herbs or {}
    -- local plantCfg = cfg.plant or {}
    -- local lastTime = (player.refine or {}).lastTime or 0
    -- local cd = (cfg.refine and cfg.refine.furnaceCd) or 0
    -- local remainCd = math.max(0, (lastTime + cd) - serverNow())
    -- local ready = remainCd <= 0
    -- local rowIndex = 0
    -- for name, recipe in pairs(recipes) do
    --     rowIndex = rowIndex + 1
    --     local y = 50 - (rowIndex - 1) * 40
    --     local costHerb = formatCost(recipe.costHerb)
    --     local costCurrency = formatCost(recipe.costCurrency)
    --     local desc = string.format('%s｜灵草：%s｜货币：%s｜效果：%s', name, costHerb, costCurrency, formatAddValue(recipe.addValue))
    --     NPC_UI_HELPER.createRichText(panel, 'refine_row_' .. rowIndex, -150, y, desc, {width = 360, height = 36, anchor = {x = 0, y = 0.5}, color = colors.primary})
    --     local hasHerb = true
    --     if type(recipe.costHerb) == 'table' then
    --         for _, entry in pairs(recipe.costHerb) do
    --             if type(entry) == 'table' then
    --                 local herbName = entry[1]
    --                 local need = entry[2] or 0
    --                 if resolveHerbCount(herbs, plantCfg, herbName) < need then
    --                     hasHerb = false
    --                     break
    --                 end
    --             elseif type(entry) == 'string' then
    --                 if resolveHerbCount(herbs, plantCfg, entry) <= 0 then
    --                     hasHerb = false
    --                     break
    --                 end
    --             end
    --         end
    --     end
    --     local btnText = ready and '炼制' or string.format('冷却 %s', formatSeconds(remainCd))
    --     local enabled = ready and hasHerb
    --     local btn = NPC_UI_HELPER.createPrimaryButton(panel, 'refine_btn_' .. rowIndex, 150, y, btnText, function()
    --         sendAction(npcid, 'refine', {recipeId = name})
    --     end)
    --     GUI:setAnchorPoint(btn, 0, 0.5)
    --     if not enabled then
    --         GUI:Button_setBright(btn, false)
    --     end
    -- end
    -- local tip = '集齐全部丹方自动授予称号「极品炼丹师」'
    -- NPC_UI_HELPER.createRichText(panel, 'refine_tip', 0, -40, tip, {width = 360, height = 30, anchor = {x = 0.5, y = 1}, color = colors.warning})
end

local function drawPet(node, snapshot, npcid)
    local panel = GUI:Node_Create(node, 'pet_panel', 0, 0)
    GUI:setAnchorPoint(panel, 0.5, 0.5)
    if isGuestMode() then
        NPC_UI_HELPER.createRichText(panel, 'pet_guest_tip', 0, 0, '拜访模式不可操作仙府升级，请返回自宅。', {width = 360, height = 40, anchor = {x = 0.5, y = 0.5}, color = colors.warning})
        return
    end

    local player = snapshot.player or {}
    local cfg = snapshot.cfg or {}
    local levelInfo = buildLevelSummary(snapshot)
    local currentLevel = tonumber(player.level or 1) or 1
    local nextLevel = currentLevel + 1
    local nextCfg = (cfg.level_cfg or {})[nextLevel]

    local bg = GUI:Image_Create(panel, 'upgrade_bg', 0, 0, 'res/custom/three_city/xianfu/immortal_estate_new/immortal_estate_upgrade/immortal_estate_upgrade.png')
    GUI:setAnchorPoint(bg, 0.5, 0.5)
    local closeBtn = GUI:Button_Create(bg, 'upgrade_close_btn', 760 - 58, 444 - 64, 'res/wy/public/close_red_big.png')
    GUI:setAnchorPoint(closeBtn, 0.5, 0.5)
    GUI:setTouchEnabled(closeBtn, true)
    GUI:addOnClickEvent(closeBtn, function()
        local state = ensureState()
        state.menuTab = 'farm'
        npc.render()
    end)


    local function drawConditionRow(parent, idx, row)
        local rowY = 328 - (idx - 1) * 45 + 30
        local now = tonumber(row.now or 0) or 0
        local need = tonumber(row.need or 0) or 0
        local done = need <= 0 or now >= need
        local percent = 100
        if need > 0 then
            percent = math.max(0, math.min(100, math.floor((math.min(now, need) / need) * 100)))
        end

        local rowNode = GUI:Node_Create(parent, 'upgrade_row_' .. idx, 26, rowY)
        GUI:setAnchorPoint(rowNode, 0, 1)

        local label = GUI:Text_Create(rowNode, 'label', 14 + 20, -8 - 20 - 43, 18, '#2c2c2c', tostring(row.label or ''))
        GUI:setAnchorPoint(label, 0, 1)
        GUI:Text_enableOutline(label, '#f3e8d1', 1)

        local barBg = GUI:Image_Create(rowNode, 'bar_bg', 30, -58, 'res/custom/three_city/xianfu/immortal_estate_new/immortal_estate_upgrade/light.png')
        GUI:setAnchorPoint(barBg, 0, 1)

        -- local bar = GUI:Image_Create(rowNode, 'bar_bg', 0, -58, 'res/custom/three_city/xianfu/immortal_estate_new/immortal_estate_upgrade/deep.png')
        -- GUI:setAnchorPoint(bar, 0, 1)

        local value = GUI:Text_Create(rowNode, 'value', 300 - 50, -8 - 20 - 43, 18, done and '#2fbf71' or '#7b4f35', string.format('%s/%s', formatNumber(now), formatNumber(need)))
        GUI:setAnchorPoint(value, 1, 1)
        GUI:Text_enableOutline(value, '#f3e8d1', 1)

        local markSkin = done and 'res/custom/three_city/xianfu/immortal_estate_new/immortal_estate_upgrade/check_symbol.png' or 'res/custom/three_city/xianfu/immortal_estate_new/immortal_estate_upgrade/empty.png'
        local mark = GUI:Image_Create(rowNode, 'mark', 354 - 50, -22 - 20 - 38, markSkin)
        GUI:setAnchorPoint(mark, 0.5, 0.5)
    end

    local progressList = levelInfo.progress or {}
    if #progressList > 0 then
        for idx, row in ipairs(progressList) do
            drawConditionRow(bg, idx, row)
        end
    else
        local doneTip = GUI:Text_Create(bg, 'done_tip', 170, 220, 20, '#2fbf71', '当前已达仙府最高等级')
        GUI:setAnchorPoint(doneTip, 0.5, 0.5)
        GUI:Text_enableOutline(doneTip, '#f3e8d1', 1)
    end

    -- local currentTitle = GUI:Text_Create(bg, 'current_title', 540, 332, 18, '#ffffff', '当前仙府特权')
    -- GUI:setAnchorPoint(currentTitle, 0.5, 0.5)
    -- GUI:Text_enableOutline(currentTitle, '#2d4837', 1)

    -- local nextTitle = GUI:Text_Create(bg, 'next_title', 540, 170, 18, '#ffffff', nextCfg and '下级仙府特权' or '已满级')
    -- GUI:setAnchorPoint(nextTitle, 0.5, 0.5)
    -- GUI:Text_enableOutline(nextTitle, '#4d2d24', 1)

    local function collectPlantUnlockNames(level, onlyNew)
        local names = {}
        for _, plantEntry in ipairs(buildPlantList((cfg or {}).plant or {})) do
            local plant = plantEntry.cfg or {}
            local needLevel = tonumber(plant.need_level or 1) or 1
            local matched = onlyNew and (needLevel == level) or ((not onlyNew) and needLevel <= level)
            if matched and tostring(plant.name or '') ~= '' then
                names[#names + 1] = tostring(plant.name)
            end
        end
        return names
    end

    local currentUnlockNames = collectPlantUnlockNames(currentLevel, true)
    local currentText = string.format('仙府等级：%s级\n神石槽位：%s',
        formatXianfuLevel(currentLevel),
        -- formatNumber(tonumber(player.plot_unlock or 0) or 0),
        formatNumber(tonumber(player.open_slots or 0) or 0)
    )
    if #currentUnlockNames > 0 then
        currentText = currentText .. '\n解锁仙草：' .. table.concat(currentUnlockNames, '、')
    end
    NPC_UI_HELPER.createRichText(bg, 'current_privilege', 406, 296, currentText, {
        width = 270,
        height = 140,
        anchor = {x = 0, y = 1},
        color = '#00FF00',
    })

    local nextText = '当前已达最高等级'
    if nextCfg then
        nextText = string.format('升级后达到：%s级\n神石槽位：%s',
            formatXianfuLevel(nextLevel),
            -- formatNumber(tonumber(nextCfg.plot_unlock or 0) or 0),
            formatNumber(tonumber(nextCfg.open_slots or 0) or 0)
        )
        local nextUnlockNames = collectPlantUnlockNames(nextLevel, true)
        if #nextUnlockNames > 0 then
            nextText = nextText .. '\n解锁仙草：' .. table.concat(nextUnlockNames, '、')
        end
    end
    NPC_UI_HELPER.createRichText(bg, 'next_privilege', 406, 154, nextText, {
        width = 270,
        height = 140,
        anchor = {x = 0, y = 1},
        color = '#00FFFF',
    })

    local upgradeBtn = GUI:Button_Create(bg, 'upgrade_btn', 169 + 50, 54, 'res/custom/three_city/xianfu/immortal_estate_new/immortal_estate_upgrade/immediate_upgrade.png')
    GUI:setAnchorPoint(upgradeBtn, 0.5, 0.5)
    GUI:setTouchEnabled(upgradeBtn, true)
    GUI:addOnClickEvent(upgradeBtn, function()
        if not nextCfg then
            SL:ShowSystemTips('当前已达仙府最高等级')
            return
        end
        sendAction(npcid, 'levelUp', {})
    end)

    if nextCfg and #progressList > 0 then
        local canUpgrade = true
        for _, row in ipairs(progressList) do
            local now = tonumber(row.now or 0) or 0
            local need = tonumber(row.need or 0) or 0
            if need > 0 and now < need then
                canUpgrade = false
                break
            end
        end
        if canUpgrade then
            NPC_UI_HELPER.redpoint_create(upgradeBtn, {x = 156, y = 52})
        end
    else
        GUI:Button_setBright(upgradeBtn, false)
    end
end

-- 排行榜卡片。
local function drawRank(node, snapshot)
    local panel = GUI:Node_Create(node, 'rank_panel', layout.rank.x, layout.rank.y)
    GUI:setAnchorPoint(panel, 0.5, 0.5)
    local title = GUI:Text_Create(panel, 'rank_title', 0, 60, 20, colors.primary, '排行卡片')
    GUI:setAnchorPoint(title, 0.5, 0)
    GUI:Text_enableOutline(title, '#1d0f09', 1)
    local list = snapshot.rank or {}
    if #list == 0 then
        GUI:Text_Create(panel, 'rank_empty', 0, 20, 18, colors.muted, '暂无排行数据')
        return
    end
    for i, entry in ipairs(list) do
        if i > 5 then
            break
        end
        local y = 40 - (i - 1) * 22
        local line = string.format('%d. %s  %s', i, entry.name or '--', formatNumber(entry.value or 0))
        local color = (i == 1) and colors.warning or colors.primary
        local label = GUI:Text_Create(panel, 'rank_row_' .. i, -100, y, 18, color, line)
        GUI:setAnchorPoint(label, 0, 0.5)
        GUI:Text_enableOutline(label, '#1d0f09', 1)
    end
    NPC_UI_HELPER.createRichText(panel, 'rank_tip', 0, -10, '每日0点结算昨日排行并发放称号', {width = 320, height = 18, anchor = {x = 0.5, y = 1}, color = colors.detail})
end

-- 系统提示区域（服务器信息 + 策划文案）。
local function drawSystemMessages(node, snapshot)
    local panel = GUI:Node_Create(node, 'system_panel', layout.system.x, layout.system.y)
    GUI:setAnchorPoint(panel, 0.5, 0.5)
    local title = GUI:Text_Create(panel, 'system_title', 0, 40, 20, colors.primary, '系统提示')
    GUI:setAnchorPoint(title, 0.5, 0)
    GUI:Text_enableOutline(title, '#1d0f09', 1)
    local state = ensureState()
    local base = {
        string.format('服务器提示：%s', state.lastMessage ~= '' and state.lastMessage or '准备就绪'),
        '所有消耗以配置表 cost 为准，按钮旁提示具体材料/货币名称。',
        '您还未开辟仙府，暂不可进入。',
        '点击拜访可查看对方菜园、访客记录和点赞/偷菜入口。',
    }
    local stealDaily = ((snapshot.player or {}).steal or {}).daily or {}
    local likeGiven = ((snapshot.player or {}).likes or {}).given or {}
    local stealInfo = string.format('今日偷菜 %s/%s 次', formatNumber(stealDaily.count or 0), formatNumber(((snapshot.cfg or {}).steal or {}).dailyStealLimit or 0))
    base[#base + 1] = stealInfo
    local likeInfo = string.format('累计点赞次数：%s', formatNumber(countTableSize(likeGiven)))
    base[#base + 1] = likeInfo
    local content = table.concat(base, '\n')
    NPC_UI_HELPER.createRichText(panel, 'system_text', 0, 10, content, {width = 520, height = 20, anchor = {x = 0.5, y = 1}, color = colors.primary})
end

-- 根据菜单标签渲染对应模块，默认 overview 为常用组合。
local function renderSection(tab, snapshot, baseSnapshot, npcid)
    local guestMode = isGuestMode()
    local permission = MENU_PERMISSIONS[guestMode and 'guest' or 'self'] or {}
    if guestMode and not permission[tab] and tab ~= 'overview' then
        NPC_UI_HELPER.createRichText(npc.node, 'guest_block_tip', 0, -40, '拜访模式仅开放菜园与社交功能', {width = 520, height = 30, anchor = {x = 0.5, y = 0}, color = colors.warning})
        return
    end
    if tab == 'farm' then
        drawPlotCells(npc.node, snapshot)
        drawPlotDetail(npc.node, snapshot, npcid)
    elseif tab == 'inventory' then
        drawInventory(npc.node, snapshot, npcid)
    elseif tab == 'social' then
        -- drawQuickActions(npc.node, snapshot, npcid, baseSnapshot)
        drawVisitorLog(npc.node, snapshot, npcid)
    elseif tab == 'refine' then
        drawRefine(npc.node, snapshot, npcid)
    elseif tab == 'pet' then
        drawPet(npc.node, snapshot, npcid)
    elseif tab == 'rank' then
        drawRank(npc.node, snapshot)
    elseif tab == 'system' then
        drawSystemMessages(npc.node, snapshot)
    else
        drawPlotCells(npc.node, snapshot)
        drawPlotDetail(npc.node, snapshot, npcid)
    end
end

-- 主渲染：顶部概览 + 菜单 + 当前模块。
function npc.render()
    if not npc.node then
        return
    end
    closePlantSelectPopup()
    GUI:removeAllChildren(npc.node)
    local baseSnapshot = getSnapshot()
    if not baseSnapshot.player then
        local label = GUI:Text_Create(npc.node, 'loading', 0, 0, 20, colors.primary, '正在同步仙府数据...')
        GUI:setAnchorPoint(label, 0.5, 0.5)
        return
    end
    local displaySnapshot = getActiveSnapshot()
    local state = ensureState()
    local npcid = state.npcid
    local guestMode = isGuestMode()
    local permission = MENU_PERMISSIONS[guestMode and 'guest' or 'self'] or {}
    local currentTab = state.menuTab or 'farm'
    if not permission[currentTab] then
        state.menuTab = 'farm'
    end
    buildTopOverview(npc.node, displaySnapshot, baseSnapshot, npcid)
    drawMenuBar(npc.node)
    if not guestMode then
        local btn_knashu = GUI:Frames_Create(npc.node, "eff1", -cogin.w / 2, -cogin.h / 2 + 150, "res/custom/three_city/xianfu/kanshu/btn/eff_", ".png", 1, 75, {
            speed = 75,
            count = 75,
            loop = -1
        })
        GUI:setAnchorPoint(btn_knashu, 0, 0)
        GUI:setTouchEnabled(btn_knashu, true)
        GUI:addOnClickEvent(btn_knashu, function()
            SL:SendLuaNetMsg(101, 30, 0, 0, '')
        end)
        NPC_UI_HELPER.tryStartXylGuide(npc, btn_knashu, npc.node, "woodcut_start", {
            taskName = "了解砍树",
            dir = 5,
            desc = "开启砍树界面",
        })
    end
    renderSection(state.menuTab or 'farm', displaySnapshot, baseSnapshot, npcid)
end

-- 处理首次进入 NPC 的快照。
local function handleInitial(msgData)
    local data = parseJson(msgData)
    updateSnapshot(data)
    exitGuestMode()
    local state = ensureState()
    if state.requestedMenuTab and MENU_PERMISSIONS.self[state.requestedMenuTab] then
        state.menuTab = state.requestedMenuTab
        state.requestedMenuTab = nil
    end
    npc.render()
end

-- 处理服务器 action 回执。
local function handleAction(npcid, msgData)
    local payload = parseJson(msgData)
    if not payload then
        return
    end
    local state = ensureState()

    local pending = state.pendingPlotAdvance
    if pending and pending.createdAt and (serverNow() - pending.createdAt > 15) then
        state.pendingPlotAdvance = nil
        pending = nil
    end

    state.lastMessage = payload.message or ''
    state.lastActionOk = payload.ok and true or false
    if payload.state then
        updateSnapshot(payload.state, payload.partial == 1)
    end
    if payload.action == 'dollDraw' and payload.extra then
        state.lastDollResult = payload.extra
        state.menuTab = 'farm'
    end
    local extra = payload.extra
    if extra and extra.visitMode and extra.target then
        enterGuestMode(extra.target)
    elseif not extra and payload.action == 'sync' then
        exitGuestMode()
    end

    if pending then
        local replyAction = payload.action
        local matched = false
        if replyAction ~= nil then
            matched = (replyAction == pending.action)
        else
            -- 兼容无 action 字段的旧回包：有 ok 即视为动作回执
            matched = (payload.ok ~= nil)
        end
        if matched then
            if payload.ok then
                selectNextPlot(pending.gridId)
            end
            state.pendingPlotAdvance = nil
        end
    end

    npc.render()
end

-- NPC 入口：注册窗口并分发消息。
function npc.main(npcid, p2, p3, msgData)
    local state = ensureState()
    state.npcid = npcid
    local requestedTab = consumeRequestedTab()
    if requestedTab and MENU_PERMISSIONS.self[requestedTab] then
        state.requestedMenuTab = requestedTab
        state.menuTab = requestedTab
    end
    ensureWindow(npcid)
    if p2 == 0 then
        handleInitial(msgData)
    else
        handleAction(npcid, msgData)
    end
end

return npc

