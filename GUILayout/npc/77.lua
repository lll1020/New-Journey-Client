local npc = {}

local UIHelper = NPC_UI_HELPER
local FONT_MAIN = "fonts/font4.ttf"
local FONT_TITLE = "fonts/502.ttf"
local RES = "res/custom/six_city/ascension_path/"
local BG = RES .. "ascension_path_bottom.png"
local TITLE = RES .. "title.png"
local BACK = RES .. "return.png"
local HOME_BG = RES .. "home/ascension_path_1.png"
local HOME_BTN_RED = RES .. "home/view_details_red.png"
local HOME_BTN_YELLOW = RES .. "home/view_details_yellow.png"
local PATH_BG = {
    [1] = RES .. "path_selection/war_god_path.png",
    [2] = RES .. "path_selection/ghost_god_path.png",
}
local PATH_BTN = {
    [1] = {[1] = "path_cease_war.png", [2] = "path_slaughter.png"},
    [2] = {[1] = "path_impermanence.png", [2] = "path_yama.png"},
}
local PATH_CONFIRM = RES .. "path_selection/select_this_path.png"
local UPGRADE_BG = {
    [1] = RES .. "divine_path_upgrade/war_god_path_advanced.png",
    [2] = RES .. "divine_path_upgrade/ghost_god_path_advanced.png",
}
local UPGRADE_BTN = RES .. "divine_path_upgrade/divine_path_advanced.png"
local CERT_BG = {
    [1] = RES .. "divine_path_proof/war_god_path_advanced.png",
    [2] = RES .. "divine_path_proof/ghost_god_path_advanced.png",
}
local CERT_BTN = RES .. "divine_path_proof/start_proof.png"
local PATH_TIP_ICON = RES .. "path_selection/question.png"
local UPGRADE_TIP_ICON = RES .. "divine_path_upgrade/question.png"
local UPGRADE_PAGE_ON = RES .. "divine_path_proof/ui_buttons/state_bright/divine_path_advanced.png"
local UPGRADE_PAGE_OFF = RES .. "divine_path_proof/ui_buttons/state_dark/divine_path_advanced.png"
local CERT_PAGE_ON = RES .. "divine_path_upgrade/ui_buttons/state_bright/divine_path_proof.png"
local CERT_PAGE_OFF = RES .. "divine_path_upgrade/ui_buttons/state_dark/divine_path_proof.png"

npc._config = teshudata["npc_77"] or {}
npc._view = "home"
npc._god = 1

local function toNumber(value, defaultValue)
    local num = tonumber(value)
    if num == nil then
        return defaultValue or 0
    end
    return num
end

local function state()
    return (npc.data and npc.data.T_data) or {}
end

local function godState(god)
    local gods = state().gods or {}
    return gods[tostring(god)] or gods[god] or {}
end

local function godCfg(god)
    return (npc._config.shendao or {})[god] or {}
end

local function pathCfg(god, path)
    return (godCfg(god).paths or {})[path] or {}
end

local function selectedPath(god)
    return toNumber(godState(god).path, 0)
end

local function resolveActiveGod(preferGod)
    preferGod = toNumber(preferGod, 0)
    if preferGod == 1 or preferGod == 2 then
        return preferGod
    end
    local currentGod = toNumber(npc._god, 1)
    if currentGod == 1 or currentGod == 2 then
        return currentGod
    end
    return 1
end

local function resolveDefaultView(god)
    return selectedPath(god) > 0 and "upgrade" or "path"
end

local function rank(god)
    return math.max(1, toNumber(godState(god).rank, 1))
end

local function rankMultiplier(rankValue)
    for _, key in ipairs({"rank_mul", "rank_rate"}) do
        local multipliers = npc._config[key]
        if type(multipliers) == "table" and multipliers[rankValue] ~= nil then
            return toNumber(multipliers[rankValue], 1)
        end
    end
    return 1 + (rankValue - 1) * toNumber(npc._config.rank_mul_step, 1)
end

local function power(god)
    return toNumber(godState(god).power, 0)
end

local function cert(god)
    return toNumber(godState(god).cert, 0) >= 1
end

local function text(parent, name, x, y, size, color, value, font, ax, ay)
    local label = GUI:Text_Create(parent, name, x, y, size or 18, color or "#FFFFFF", tostring(value or ""))
    GUI:Text_setFontName(label, font or FONT_MAIN)
    GUI:Text_enableOutline(label, "#120806", 3)
    GUI:setAnchorPoint(label, ax == nil and 0.5 or ax, ay == nil and 0.5 or ay)
    return label
end

local function button(parent, name, x, y, skin, cb)
    local btn = GUI:Button_Create(parent, name, x, y, skin)
    GUI:setAnchorPoint(btn, 0.5, 0.5)
    GUI:addOnClickEvent(btn, cb)
    return btn
end

local function bindDescTip(target, tipText)
    if SL:GetMetaValue("WINPLAYMODE") then
        GUI:addMouseMoveEvent(target, {
            onEnterFunc = function()
                local pos = GUI:getWorldPosition(target)
                SL:OpenCommonDescTipsPop({str = tipText, worldPos = {x = pos.x, y = pos.y}, anchorPoint = {x = 0, y = 0}, formatWay = 1})
            end,
            onLeaveFunc = function()
                SL:CloseCommonDescTipsPop()
            end,
        })
    else
        GUI:setTouchEnabled(target, true)
        GUI:addOnTouchEvent(target, function()
            local pos = GUI:getWorldPosition(target)
            SL:OpenCommonDescTipsPop({str = tipText, worldPos = {x = pos.x, y = pos.y}, anchorPoint = {x = 0, y = 0}, formatWay = 1})
        end)
    end
end

local function getPathBtnSkin(god, path, state)
    local skinName = PATH_BTN[god] and PATH_BTN[god][path]
    if not skinName then
        return nil
    end
    local base = RES .. "path_selection/ui_buttons/" .. tostring(state or "state_bright") .. "/"
    return base .. skinName
end

local function pathStateText(god)
    local p = selectedPath(god)
    if p <= 0 then
        return "当前路线：未选择"
    end
    return "当前路线：" .. tostring(pathCfg(god, p).name or "未选择")
end

local function ensureWindow(npcid)
    npc._window = UIHelper.ensureWindow(npc._window, npcid, {
        titleText = UIHelper.formatNpcTitle(npcid, npc._config),
        subTitle = npc._config.name,
        background = {skin = BG, eff = false},
        closeButton = {x = 780, y = 438, skin = "res/wy/public/close_red_big.png"},
    })
    npc.node = npc._window.node
    return npc.node
end

local function send(npcid, action, god, payload)
    SL:SendLuaNetMsg(100, npcid, action, god or 0, SL:JsonEncode(payload or {god = god}, false))
end

local function renderTop(node)
    GUI:Image_Create(node, "title_img", -30, 42, TITLE)
end

local function renderBack(node, npcid)
    button(node, "back_btn", 80, 416, BACK, function()
        npc._view = "home"
        npc._god = 1
        npc.render(npcid)
    end)
end

local function renderHome(node, npcid)
    GUI:Image_Create(node, "home_bg", 0, 0, HOME_BG)
    local coords = {
        [1] = {x = 245, y = 148},
        [2] = {x = 575, y = 148},
    }
    for god = 1, 2 do
        local x, y = coords[god].x, coords[god].y
        button(node, "detail_" .. god, x, y - 76, god == 1 and HOME_BTN_YELLOW or HOME_BTN_RED, function()
            npc._view = selectedPath(god) > 0 and "upgrade" or "path"
            npc._god = god
            npc.render(npcid)
            send(npcid, 9, god, {god = god})
        end)
    end
end

local function renderPath(node, npcid, god)
    if selectedPath(god) > 0 then
        npc._view = "upgrade"
        npc._god = god
        npc.render(npcid)
        return
    end
    GUI:Image_Create(node, "path_bg", 0, 0, PATH_BG[god])
    renderBack(node, npcid)
    local cfg = godCfg(god)
    local equipCfg = (npc._config.npc_78 and npc._config.npc_78.equip) or ((teshudata["npc_78"] or {}).equip) or {}
    npc._path_preview = npc._path_preview or {}

    local function showStaticItem(parent, name, x, y, itemName)
        local frame = GUI:Image_Create(parent, name, x, y, "res/wy/public/70_70_k.png")
        local itemIndex = toNumber(SL:GetMetaValue("ITEM_INDEX_BY_NAME", itemName), 0)
        local itemData = itemIndex > 0 and SL:GetMetaValue("ITEM_DATA", itemIndex) or nil
        if itemData then
            UiTools.showItemData(frame, itemData, nil, nil, {movable = false, doubleTakeOff = false})
        end
        return frame
    end

    local function getPathEquip(path)
        local list = {}
        for _, equip in ipairs(equipCfg) do
            if toNumber(equip.god, 0) == god and toNumber(equip.path, 0) == path then
                list[#list + 1] = equip
            end
        end
        return list
    end

    local function renderPathContent(path)
        npc._path_preview[god] = path
        GUI:removeChildByName(node, "path_content_layer")
        local content = GUI:Node_Create(node, "path_content_layer", 0, 0)
        local pcfg = pathCfg(god, path)
        local pathTipText
        local attrDesc = path == 1 and "生命值" or "攻击力"
        if god == 1 then
            pathTipText = path == 1
                and "<font color='#F6D48A' size='18'>止戈路线说明</font><br></br><font color='#FFB347' size='16'>1.</font><font color='#F8F1DE' size='16'> 选择后不可更改</font><br></br><font color='#FFB347' size='16'>2.</font><font color='#F8F1DE' size='16'> 通过击杀玩家获得</font><font color='#7CFF7A' size='16'>神力值·兵</font><br></br><font color='#FFB347' size='16'>3.</font><font color='#F8F1DE' size='16'> 每次成长增加</font><font color='#9FE2FF' size='16'>固定生命</font><br></br><font color='#FFB347' size='16'>4.</font><font color='#F8F1DE' size='16'> 升阶后历史击杀会按当前阶级回溯重算</font><br></br><font color='#FFB347' size='16'>5.</font><font color='#F8F1DE' size='16'> 九阶后可进行神道自证</font>"
                or "<font color='#F6D48A' size='18'>杀伐路线说明</font><br></br><font color='#FFB347' size='16'>1.</font><font color='#F8F1DE' size='16'> 选择后不可更改</font><br></br><font color='#FFB347' size='16'>2.</font><font color='#F8F1DE' size='16'> 通过击杀玩家获得</font><font color='#7CFF7A' size='16'>神力值·兵</font><br></br><font color='#FFB347' size='16'>3.</font><font color='#F8F1DE' size='16'> 每次成长增加</font><font color='#FF8A5B' size='16'>固定攻击</font><br></br><font color='#FFB347' size='16'>4.</font><font color='#F8F1DE' size='16'> 升阶后历史击杀会按当前阶级回溯重算</font><br></br><font color='#FFB347' size='16'>5.</font><font color='#F8F1DE' size='16'> 九阶后可进行神道自证</font>"
        else
            pathTipText = path == 1
                and "<font color='#F6D48A' size='18'>无常路线说明</font><br></br><font color='#FFB347' size='16'>1.</font><font color='#F8F1DE' size='16'> 选择后不可更改</font><br></br><font color='#FFB347' size='16'>2.</font><font color='#F8F1DE' size='16'> 通过击杀六大陆怪物获得</font><font color='#7CFF7A' size='16'>神力值·鬼</font><br></br><font color='#FFB347' size='16'>3.</font><font color='#F8F1DE' size='16'> 每次成长增加</font><font color='#9FE2FF' size='16'>固定生命</font><br></br><font color='#FFB347' size='16'>4.</font><font color='#F8F1DE' size='16'> 升阶后历史击杀会按当前阶级回溯重算</font><br></br><font color='#FFB347' size='16'>5.</font><font color='#F8F1DE' size='16'> 九阶后可进行神道自证</font>"
                or "<font color='#F6D48A' size='18'>阎罗路线说明</font><br></br><font color='#FFB347' size='16'>1.</font><font color='#F8F1DE' size='16'> 选择后不可更改</font><br></br><font color='#FFB347' size='16'>2.</font><font color='#F8F1DE' size='16'> 通过击杀六大陆怪物获得</font><font color='#7CFF7A' size='16'>神力值·鬼</font><br></br><font color='#FFB347' size='16'>3.</font><font color='#F8F1DE' size='16'> 每次成长增加</font><font color='#FF8A5B' size='16'>固定攻击</font><br></br><font color='#FFB347' size='16'>4.</font><font color='#F8F1DE' size='16'> 升阶后历史击杀会按当前阶级回溯重算</font><br></br><font color='#FFB347' size='16'>5.</font><font color='#F8F1DE' size='16'> 九阶后可进行神道自证</font>"
        end

        text(content, "path_attr_value", 780 - 80, 248 + 22, 26, "#D63B32", attrDesc, FONT_TITLE, 0, 0.5)

        local positions = {[1] = {485, 342}, [2] = {690, 342}}
        for idx = 1, 2 do
            local skin = getPathBtnSkin(god, idx, idx == path and "state_bright" or "state_dark")
            if skin then
                button(content, "path_tab_" .. idx, positions[idx][1], positions[idx][2], skin, function()
                    if npc._path_preview[god] == idx then return end
                    renderPathContent(idx)
                end)
            end
        end

        local equips = getPathEquip(path)
        local iconX = 485
        for i, equip in ipairs(equips) do
            local x = iconX + (i - 1) * 120
            showStaticItem(content, "equip_" .. i, x, 78, tostring(equip.name or ""))
            text(content, "equip_name_" .. i, x + 35, 56, 16, "#F5E6C6", tostring(equip.name or ""), FONT_MAIN, 0.5, 0.5)
        end

        local pathTip = GUI:Image_Create(content, "path_rule_tip", 730, 92, PATH_TIP_ICON)
        bindDescTip(pathTip, pathTipText)

        button(content, "path_choose_btn", 266, 74, PATH_CONFIRM, function()
            SL:OpenCommonTipsPop({
                str = "确认选择【" .. tostring(cfg.name or "") .. "·" .. tostring(pcfg.name or "") .. "】吗？选择后不可切换。",
                btnType = 2,
                callback = function(atype)
                    if atype == 1 then
                        send(npcid, 1, god, {god = god, path = path})
                    end
                end,
            })
        end)
    end

    local selectedPreviewPath = toNumber(npc._path_preview[god], 1)
    if selectedPreviewPath ~= 1 and selectedPreviewPath ~= 2 then
        selectedPreviewPath = 1
    end
    renderPathContent(selectedPreviewPath)
end

-- 数值变化只改已有文字，背景、按钮和材料图标保持复用。
local function updateText(name, x, y, value, color, size)
    local fields = npc._fields
    local field = fields[name]
    value = tostring(value)
    if not field then
        field = {node = text(npc.node, name, x, y, size or 18, color, value, FONT_MAIN, 0, 0.5)}
        fields[name] = field
    end
    if field.value ~= value then
        GUI:Text_setString(field.node, value)
        field.value = value
    end
    if field.color ~= color then
        GUI:Text_setTextColor(field.node, color)
        field.color = color
    end
end

local function itemCount(name)
    local bound = bind_money and bind_money[name]
    if bound then
        return toNumber(SL:GetMetaValue("ITEM_COUNT", bound[1]))
            + toNumber(SL:GetMetaValue("ITEM_COUNT", bound[2]))
    end
    local index = SL:GetMetaValue("ITEM_INDEX_BY_NAME", name)
    return index and toNumber(SL:GetMetaValue("ITEM_COUNT", index)) or 0
end

-- 材料图标只创建一次；数量或需求改变时仅更新其文字与颜色。
local function updateCosts(costs)
    for i, cost in ipairs(costs) do
        local slot = npc._costs[i]
        if not slot then
            local frame = GUI:Image_Create(npc.node, "cost_frame_" .. i, 492 + (i - 1) * 128 + 50, 87, "res/wy/public/58-60.png")
            local index = SL:GetMetaValue("ITEM_INDEX_BY_NAME", cost[1])
            if index then
                local icon = GUI:ItemShow_Create(frame, "icon", 29, 30, {index = index, look = true})
                GUI:setAnchorPoint(icon, 0.5, 0.5)
            end
            slot = {frame = frame}
            npc._costs[i] = slot
        end
        GUI:setVisible(slot.frame, true)
        local count = itemCount(cost[1])
        local amount = function(v) return tostring(SL:GetSimpleNumber(v, 2)) end
        updateText("cost_count_" .. i, 492 + (i - 1) * 128 + 50, 82,
            amount(count) .. "/" .. amount(cost[2]), count >= cost[2] and "#4AE74A" or "#FB0000", 14)
        GUI:setVisible(npc._fields["cost_count_" .. i].node, true)
    end
    for i = #costs + 1, #npc._costs do
        GUI:setVisible(npc._costs[i].frame, false)
        GUI:setVisible(npc._fields["cost_count_" .. i].node, false)
    end
end

local function refreshUpgrade(god)
    local cfg = godCfg(god)
    local pcfg = pathCfg(god, selectedPath(god))
    local currentRank = rank(god)
    local nextRank = currentRank + 1
    local maxRank = toNumber(npc._config.max_rank, 9)
    local maxed = currentRank >= maxRank
    local baseAttr = (pcfg.attr or {})[1] or {}
    local baseValue = toNumber(baseAttr[2])
    local attrName = tostring(baseAttr[3] or "属性")
    local nextGain = math.floor(baseValue * rankMultiplier(math.min(nextRank, maxRank)))
    local growth = godState(god).growth_attr or {}
    local total = toNumber(growth[tostring(baseAttr[1])] or growth[baseAttr[1]])
    local needPower = maxed and toNumber(npc._config.power_max, 1000)
        or toNumber((npc._config.rank_need or {})[nextRank])
    updateText("rank_text", 504, 268, string.format("%d阶 / %d阶", currentRank, maxRank), "#F5E6C6")
    updateText("power_text", 504, 225, string.format("%d/%d%s", power(god), needPower, maxed and "" or "（升阶需求）"),
        power(god) >= needPower and "#4AE74A" or "#FB0000")
    updateText("gain_text", 504, 180, maxed and "已达最高阶"
        or string.format("每次%s+%d", attrName, nextGain), "#FFB85C")
    updateText("growth_text", 504 + 170 - 468, 180 - 114, string.format("已累计获得%s+%d", attrName, total), "#9FE2FF", 16)
    local costs = {}
    if not maxed then
        costs = {{"元宝", nextRank * toNumber(npc._config.upgrade_cost_base_yb, 500000)},
            {"业火结晶", nextRank * toNumber(npc._config.upgrade_cost_fire, 10)}}
    end
    updateCosts(costs)
    GUI:setVisible(npc._actionButton, not maxed)
    GUI:setVisible(npc._doneImage, maxed)
end

local function refreshCert(god)
    local maxRank = toNumber(npc._config.max_rank, 9)
    local needPower = toNumber(npc._config.certify_cost_power, 1000)
    local needYb = toNumber(npc._config.certify_cost_yb, 4500000)
    updateText("cert_rank", 410 - 240, 110, string.format("当前%d阶 / 需要%d阶", rank(god), maxRank),
        rank(god) >= maxRank and "#4AE74A" or "#FB0000", 16)
    updateText("cert_power", 410 - 240, 88, string.format("%s：%d/%d", tostring(godCfg(god).power_name or "神力值"), power(god), needPower),
        power(god) >= needPower and "#4AE74A" or "#FB0000", 16)
    updateText("cert_cost", 410 - 240, 66, string.format("元宝：%s/%s", SL:GetSimpleNumber(itemCount("元宝"), 2), SL:GetSimpleNumber(needYb, 2)),
        itemCount("元宝") >= needYb and "#4AE74A" or "#FB0000", 16)
    for _, name in ipairs({"cert_rank", "cert_power", "cert_cost"}) do
        GUI:setVisible(npc._fields[name].node, not cert(god))
    end
    GUI:setVisible(npc._actionButton, not cert(god))
    GUI:setVisible(npc._doneImage, cert(god))
end

local function renderGodPage(node, npcid, god, isCert)
    GUI:Image_Create(node, "page_bg", 0, 0, isCert and CERT_BG[god] or UPGRADE_BG[god])
    renderBack(node, npcid)
    if isCert then
        local certifyTitle = tostring(godCfg(god).certify_title or "")
        if certifyTitle ~= "" then
            local titleFrame = GUI:Image_Create(node, "certify_title", 720 - 130 + 124, 200, "res/wy/public/58_58_kuang.png")
            local titleIndex = SL:GetMetaValue("ITEM_INDEX_BY_NAME", certifyTitle .. "[称号]")
            local titleData = titleIndex and SL:GetMetaValue("ITEM_DATA", titleIndex) or nil
            if titleData then
                UiTools.showItemData(titleFrame, titleData)
            end
        end
    end
    npc._actionButton = button(node, "action_btn", 610, 35, isCert and CERT_BTN or UPGRADE_BTN, function()
        send(npcid, isCert and 3 or 2, god, {god = god})
    end)
    npc._doneImage = GUI:Image_Create(node, "done", 610, 35, "res/wy/public/7_1.png")
    GUI:setAnchorPoint(npc._doneImage, 0.5, 0.5)
    button(node, "upgrade_page", 451, 333, isCert and UPGRADE_PAGE_ON or UPGRADE_PAGE_OFF, function()
        npc._view = "cert"
        npc.render(npcid)
        send(npcid, 9, god, {god = god})
    end)
    button(node, "cert_page", 651, 333, isCert and CERT_PAGE_OFF or CERT_PAGE_ON, function()
        npc._view = "upgrade"
        npc.render(npcid)
        send(npcid, 9, god, {god = god})
    end)
    if not isCert then
        local cfg = godCfg(god)
        local perKill = toNumber(god == 1 and cfg.power_kill_player or cfg.power_kill_mon, god == 1 and 20 or 1)
        local tip = string.format("%s：%s+%d<br></br>升阶不扣除神力，自证扣除%d点。<br></br>升阶后历史击杀按当前阶级回算成长。<br></br>进阶获得显示下一阶的单次成长。", god == 1 and "击杀玩家" or "击杀六大陆怪物",
            tostring(cfg.power_name or "神力值"), perKill, toNumber(npc._config.certify_cost_power, 1000))
        bindDescTip(GUI:Image_Create(node, "power_tip", 730, 89, UPGRADE_TIP_ICON), tip)
    end
end

function npc.render(npcid)
    if not npc.node then return end
    if (npc._view == "upgrade" or npc._view == "cert") and selectedPath(npc._god) <= 0 then
        npc._view = "path"
    elseif npc._view == "path" and selectedPath(npc._god) > 0 then
        npc._view = "upgrade"
    end
    local page = npc._view .. ":" .. npc._god .. ":" .. selectedPath(npc._god)
    if npc._pageNode ~= npc.node or npc._page ~= page then
        GUI:removeAllChildren(npc.node)
        npc._pageNode, npc._page = npc.node, page
        npc._fields, npc._costs = {}, {}
        renderTop(npc.node)
        if npc._view == "path" then
            renderPath(npc.node, npcid, npc._god)
        elseif npc._view == "upgrade" or npc._view == "cert" then
            renderGodPage(npc.node, npcid, npc._god, npc._view == "cert")
        else
            renderHome(npc.node, npcid)
        end
    end
    if npc._view == "upgrade" then
        refreshUpgrade(npc._god)
    elseif npc._view == "cert" then
        refreshCert(npc._god)
    end
end

-- 背包/货币变化只刷新已有控件；窗口关闭后不再访问旧节点。
local function bindRefreshEvents(npcid)
    local key = "npc_77_refresh"
    local function refresh()
        if npc._window and GUI:GetWindow(nil, "npc_" .. npcid) == npc._window.parent then
            npc.render(npcid)
        end
    end
    for _, event in ipairs({LUA_EVENT_MONEYCHANGE, LUA_EVENT_BAG_ITEM_CHANGE}) do
        SL:UnRegisterLUAEvent(event, key)
        SL:RegisterLUAEvent(event, key, refresh)
    end
    SL:UnRegisterLUAEvent(LUA_EVENT_CLOSEWIN, key)
    SL:RegisterLUAEvent(LUA_EVENT_CLOSEWIN, key, function(name)
        if name ~= "npc_" .. npcid then return end
        SL:UnRegisterLUAEvent(LUA_EVENT_MONEYCHANGE, key)
        SL:UnRegisterLUAEvent(LUA_EVENT_BAG_ITEM_CHANGE, key)
        SL:UnRegisterLUAEvent(LUA_EVENT_CLOSEWIN, key)
        npc.node, npc._pageNode, npc._page = nil, nil, nil
    end)
end

function npc.main(npcid, p2, p3, msgData)
    local window = GUI:GetWindow(nil, "npc_" .. npcid)
    if p2 ~= 0 and not window then return end
    npc.data = SL:JsonDecode(msgData, false) or {}
    if p2 == 1 then
        npc._god = resolveActiveGod(p3)
        npc._view = resolveDefaultView(npc._god)
    elseif p2 == 0 then
        npc._view = "home"
        npc._god = resolveActiveGod(npc._god)
    end
    -- ensureWindow 会清空整窗，只在首次创建或重新打开时调用。
    if not window or not npc._window or window ~= npc._window.parent then
        ensureWindow(npcid)
        bindRefreshEvents(npcid)
    end
    npc.render(npcid)
end

return npc
