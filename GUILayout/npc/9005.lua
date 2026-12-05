local npc = {}
local UI = SL:Require("GUILayout/npc/ui_helper", true)

local WIDTH, HEIGHT = 1000, 484
local BODY_W, BODY_H = 646, 274
local BODY_X, BODY_Y = 66 + 110, 52
local TAB_X, TAB_Y = 66 + 100, 330 + 56
local TAB_W, TAB_H, TAB_STEP = 156, 40, 164

local GOLD = "#F2C878"
local GOLD_DEEP = "#EBB760"
local INK = "#F6ECDA"
local MUTED = "#CDBBA2"
local TITLE_NAME = "一念万古皆成空"
local TITLE_EFFECT = 30151

local RES = "res/wy/public/csyj/"
local BG_SKIN = RES .. "bg.png"

local function text(parent, name, x, y, size, color, value, centered)
    local node = GUI:Text_Create(parent, name, x, y, size, color, value)
    GUI:setAnchorPoint(node, centered and 0.5 or 0, 0.5)
    GUI:Text_setFontName(node, "fonts/502.ttf")
    return node
end

local function band(parent, name, x, y, width, height, color, opacity)
    local node = GUI:Layout_Create(parent, name, x, y, width, height, false)
    GUI:setAnchorPoint(node, 0, 0)
    GUI:Layout_setBackGroundColorType(node, 1)
    GUI:Layout_setBackGroundColor(node, color)
    GUI:Layout_setBackGroundColorOpacity(node, opacity)
    return node
end

local function pic(parent, name, x, y, path, ax, ay)
    local node = GUI:Image_Create(parent, name, x, y, path)
    GUI:setAnchorPoint(node, ax or 0.5, ay or 0.5)
    return node
end

-- 一、测试返利
local function showRebate(body)
    pic(body, "banner", BODY_W / 2, BODY_H - 168, RES .. "p1.png", 0.5, 0.5)
    text(body, "rule", BODY_W / 2, BODY_H - 74 + 20, 24, INK, "测试期间充值，正式区额外返利 20%！", true)
    text(body, "exclusion", BODY_W / 2, BODY_H - 48 + 20, 24, MUTED, "首充礼包、超级特权不计入返利。", true)
end

-- 二、发现 BUG
local BUG_REWARDS = {
    {"普通BUG", "首充礼包", "不影响玩家正常游玩的小BUG。","#FFAA99"},
    {"严重BUG", "超级特权 + 首充礼包", "影响正常游玩，或导致玩法流程无法正常完成。","#FF7700"},
    {"漏洞刷资源BUG", "直接获得冠名", "可利用漏洞刷取货币、材料等资源，影响游戏平衡。","#FF0000"},
}

local function showBugs(body)
    text(body, "heading", 10 + 230, BODY_H - 18, 21, GOLD_DEEP, "BUG评判标准", false)
    local rh = text(body, "reward_heading", BODY_W - 10, BODY_H - 18, 18, MUTED, "测试奖励")
    GUI:setAnchorPoint(rh, 1, 0.5)
    band(body, "divider", 10 + 200, BODY_H - 38, BODY_W - 20 - 200, 2, GOLD_DEEP, 70)
    local erwm = GUI:Image_Create(body, "erwm", -20, 1, "res/wy/public/kf_2wm.png")
    GUI:setContentSize(erwm, 210, 240)
    for i, entry in ipairs(BUG_REWARDS) do
        local rowY = BODY_H - 56 - i * 68
        local row = band(body, "bug_" .. i, 6 + 200, rowY, BODY_W - 12 - 200, 62, "#4A3020", i % 2 == 1 and 40 or 18)
        text(row, "name", 14, 42, 20, BUG_REWARDS[i][4], entry[1])
        local reward = text(row, "reward", BODY_W - 26 - 200, 42, 20, GOLD, entry[2])
        GUI:setAnchorPoint(reward, 1, 0.5)
        text(row, "rule", 14, 16, 20, MUTED, entry[3])
    end
end

-- 三、测试冲级
local LEVEL_REWARDS = {{100, 5}, {130, 10}, {150, 20}, {160, 30}, {170, 50}}

local function showLevels(body)
    text(body, "rule", 10, BODY_H - 30, 28, INK, "等级以测试结束时为准，每个区每个账号仅限领取1次。")
    local header = band(body, "table_header", 6, BODY_H - 50 - 40, BODY_W - 12, 30, "#6B4A28", 60)
    text(header, "level", BODY_W / 2 - 140, 15, 24, GOLD, "等级", true)
    text(header, "reward", BODY_W / 2 + 60, 15, 24, GOLD, "奖励", true)
    for i, entry in ipairs(LEVEL_REWARDS) do
        local row = band(body, "level_" .. i, 6, BODY_H - 50 - i * 36 - 50, BODY_W - 12, 34, "#4A3020", i % 2 == 1 and 40 or 18)
        text(row, "level", BODY_W / 2 - 140, 17, 22, INK, tostring(entry[1]), true)
        text(row, "reward", BODY_W / 2 + 60, 17, 22, GOLD, "1元真实充值 × " .. entry[2], true)
    end
end

-- 四、绝版称号
local function showTitle(body)
    text(body, "requirement", BODY_W / 2, BODY_H - 18, 24, MUTED, "每个区每个账号仅限领取1次。", true)
    local preview = GUI:Layout_Create(body, "title_preview", 120, BODY_H - 196, 408, 200, true)
    local effect = GUI:Effect_Create(preview, "title_effect", 204, 66, 0, TITLE_EFFECT, 0, 0, 3, 0.86)
    if effect then
        GUI:setScale(effect, 0.8)
    end
    text(body, "title_name", BODY_W / 2, BODY_H - 190, 28, GOLD_DEEP, TITLE_NAME, true)
    text(body, "description", BODY_W / 2, BODY_H - 218, 18, INK, "为感谢您在测试期间所作贡献，特以此称号作为奖励！", true)
    text(body, "attribute", BODY_W / 2, BODY_H - 246, 18, MUTED, "本服贡献值 +99999", true)
end

local PAGES = {
    {label = "测试返利", render = showRebate},
    {label = "发现BUG", render = showBugs},
    {label = "测试冲级", render = showLevels},
    {label = "绝版称号", render = showTitle},
}

function npc.main()
    local win = UI.ensureWindow(nil, 9005, {
        background = {skin = BG_SKIN},
        closeButton = {
            x = 740 + 107,
            y = 460 - 118,
            skin = "res/wy/public/close_red_big.png",
        },
    })
    local node = win.node

    pic(node, "title", WIDTH / 2, HEIGHT - 52, RES .. "title.png", 0.5, 0.5)
    local xbg = GUI:Image_Create(node, "xbg", WIDTH / 2, HEIGHT / 2 - 60, "res/wy/public/tycccc.png")
    GUI:setAnchorPoint(xbg, 0.5, 0.5)
    GUI:setContentSize(xbg, 720, 300)

    local tabs = GUI:Node_Create(node, "tabs", TAB_X, TAB_Y)
    local body = GUI:Node_Create(node, "display", BODY_X, BODY_Y)
    


    local function selectPage(active)
        GUI:removeAllChildren(tabs)
        GUI:removeAllChildren(body)
        for i, page in ipairs(PAGES) do
            local pageIndex = i
            local selected = i == active
            local tab = pic(tabs, "tab_" .. i, (i - 1) * TAB_STEP, 0,
                RES .. (selected and "tab_on.png" or "tab_off.png"), 0, 1)
            text(tab, "label", TAB_W / 2, TAB_H / 2, 20, selected and "#FFF3CE" or "#E9DAC2", page.label, true)
            GUI:setTouchEnabled(tab, true)
            GUI:addOnClickEvent(tab, function()
                if pageIndex ~= active then
                    selectPage(pageIndex)
                end
            end)
        end
        PAGES[active].render(body)
    end
    selectPage(1)
end

return npc
