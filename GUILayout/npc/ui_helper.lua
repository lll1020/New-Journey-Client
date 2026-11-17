-- 通用 NPC 窗口工具模块（兼容旧版界面）
-- 功能概述：
--   * 统一处理 Win_Create / 遮罩层 / 背景面板 / 关闭按钮等模板代码
--   * 支持通过 WINDOW_STYLE + ensureWindow 快速复用窗口
--   * 采用懒加载（NPC_UI_HELPER 全局单例），避免重复 require
local existingHelper = rawget(_G, "NPC_UI_HELPER")
local UIHelper = existingHelper or {}
local TalentTreeData = SL and SL.Require and SL:Require("GUILayout/Data/talent_tree_data", true) or {}
local TALENT_GEM_LEVEL_BY_INDEX = {
    [14249] = 1,
    [14250] = 2,
    [14251] = 3,
    [14252] = 3,
    [14253] = 3,
    [14254] = 3,
    [14255] = 3,
    [14256] = 4,
}
local TALENT_ALL_PERCENT_ATTRS = {280, 281, 282, 283, 284, 285, 286, 287, 288, 289, 290, 291, 300}

local function _linggen_gem_attrs(gemName)
    local itemIndex = tonumber(gemName) or 0
    if itemIndex <= 0 and SL and type(SL.GetMetaValue) == "function" then
        itemIndex = tonumber(SL:GetMetaValue("ITEM_INDEX_BY_NAME", tostring(gemName or "")) or 0) or 0
    end
    local level = TALENT_GEM_LEVEL_BY_INDEX[itemIndex]
    if not level then
        return {}
    end
    local hp = ({[1] = 2000, [2] = 5000, [3] = 20000, [4] = 20000})[level] or 0
    local cut = ({[1] = 50, [2] = 100, [3] = 400, [4] = 400})[level] or 0
    local defense = ({[1] = 25, [2] = 50, [3] = 200, [4] = 200})[level] or 0
    local allPercent = ({[1] = 1, [2] = 2, [3] = 3, [4] = 3})[level] or 0
    local attrs = {
        {id = 1, value = hp, text = "人物生命 +" .. tostring(hp)},
        {id = 2, value = hp, text = "人物魔法 +" .. tostring(hp)},
        {id = 244, value = cut, text = "人物切割 +" .. tostring(cut)},
        {id = 10, value = defense, text = "人物物防 +" .. tostring(defense)},
        {id = 12, value = defense, text = "人物魔防 +" .. tostring(defense)},
    }
    for _, attrId in ipairs(TALENT_ALL_PERCENT_ATTRS) do
        attrs[#attrs + 1] = {id = attrId, value = allPercent, text = "全属性 +" .. tostring(allPercent) .. "%"}
    end
    return attrs
end

local function _linggen_gem_display_name(gemName)
    local text = tostring(gemName or "")
    local itemIndex = tonumber(text) or 0
    if itemIndex > 0 and SL and type(SL.GetMetaValue) == "function" then
        local name = tostring(SL:GetMetaValue("ITEM_NAME", itemIndex) or "")
        if name ~= "" then
            return name
        end
    end
    return text
end
-- ===== 默认素材配置 =====
local DEFAULT_OVERLAY = 'res/wy/public/40-40.png'  -- 全屏遮罩：点击关闭窗口
local DEFAULT_BG = 'res/wy/public/tongyong_0.png'              -- 背景面板：承载 UI 内容
local DEFAULT_CLOSE = 'res/wy/public/close_red_big.png'        -- 默认关闭按钮
local DEFAULT_BUTTON = 'res/public/1900000660.png'     -- 默认主按钮皮肤
local DEFAULT_OUTLINE = SL and SL:ConvertColorFromHexString('#100808') or '#100808'
local GUIDE_DOMAIN_PRIORITY = {
    mainline = 300,
    xyl = 200,
    gray_world = 100,
    default = 0,
}
-- 主线引导映射：提升类 NPC 界面对应的主线任务号。
local MAINLINE_TASK_BY_UPGRADE_NPC = {
    [32] = 15,
}
local GRAY_WORLD_GUIDE_RWID = 38
local GRAY_WORLD_GUIDE_MAP_NAMES = {
    ["灰界"] = true,
    ["灰界南部"] = true,
    ["灰界北部"] = true,
    ["灰界东部"] = true,
    ["灰界西部"] = true,
    ["虚妄山脉"] = true,
    ["山脉入口"] = true,
    ["鬼嘲深渊"] = true,
    ["旷野之原"] = true,
    ["叹息旷野"] = true,
    ["恐怖裂隙"] = true,
    ["禁忌之海"] = true,
    ["海峰孤岛"] = true,
    ["讨伐嘲灾"] = true,
    ["讨伐忌灾"] = true,
    ["讨伐息灾"] = true,
    ["讨伐妄灾"] = true,
}
local GRAY_WORLD_GUIDE_MAP_IDS = {
    ["212"] = true,
    ["300"] = true,
    ["301"] = true,
    ["302"] = true,
    ["303"] = true,
}
local GRAY_WORLD_GUIDE_KEYWORDS = {"灰界", "虚妄山脉", "山脉入口", "鬼嘲深渊", "旷野之原", "叹息旷野", "恐怖裂隙", "禁忌之海", "海峰孤岛", "讨伐嘲灾", "讨伐忌灾", "讨伐息灾", "讨伐妄灾"}
local GRAY_WORLD_MAINLINE_NPC_GUIDES = {
    [46] = true,
    [625] = true,
    [626] = true,
    [627] = true,
    [628] = true,
    [1030] = true,
    [1031] = true,
}
-- ===== 基础工具函数 =====
-- 空函数：用于 overlay / closeBtn 的默认 onClick，避免频繁创建匿名函数
local function noop() end
local function safeGetMetaValue(key, ...)
    if not SL or type(SL.GetMetaValue) ~= "function" then
        return nil
    end
    local args = {...}
    local ok, value = pcall(function()
        return SL:GetMetaValue(key, unpack(args))
    end)
    if ok then
        return value
    end
    return nil
end
local function getMainlineRwidValue()
    local rwid = tonumber(cogin and cogin.sjtb and cogin.sjtb.rwid) or 0
    local zxrwid = tonumber(cogin and cogin.sjtb and cogin.sjtb.zxrwid) or 0
    rwid = math.max(rwid, zxrwid)
    if Player and type(Player.getServerVar) == "function" then
        rwid = math.max(rwid, tonumber(Player:getServerVar("U11") or 0) or 0)
        rwid = math.max(rwid, tonumber(Player:getServerVar("U_zxrw") or 0) or 0)
    end
    return rwid
end

function UIHelper.isMainlineTaskUnlocked(taskId)
    return getMainlineRwidValue() >= (tonumber(taskId) or 0)
end
local function isGrayWorldMapValue(value)
    local text = tostring(value or "")
    if text == "" then
        return false
    end
    if GRAY_WORLD_GUIDE_MAP_NAMES[text] or GRAY_WORLD_GUIDE_MAP_IDS[text] then
        return true
    end
    for _, keyword in ipairs(GRAY_WORLD_GUIDE_KEYWORDS) do
        if string.find(text, keyword, 1, true) then
            return true
        end
    end
    return false
end
function UIHelper.isGrayWorldMap()
    local actorId = safeGetMetaValue("MAIN_ACTOR_ID")
    if isGrayWorldMapValue(safeGetMetaValue("MAP_NAME")) then
        return true
    end
    if isGrayWorldMapValue(safeGetMetaValue("MAP_ID")) then
        return true
    end
    if isGrayWorldMapValue(safeGetMetaValue("MAPID")) then
        return true
    end
    if isGrayWorldMapValue(safeGetMetaValue("ACTOR_MAP", actorId)) then
        return true
    end
    if isGrayWorldMapValue(safeGetMetaValue("ACTOR_MAP_ID", actorId)) then
        return true
    end
    if isGrayWorldMapValue(safeGetMetaValue("ACTOR_MAP_X", actorId)) then
        return true
    end
    return false
end
function UIHelper.shouldSuppressGrayWorldGuide(rwid)
    local mainlineRwid = tonumber(rwid) or getMainlineRwidValue()
    -- 38-42 期间处于灰界主线，普通主线引导不能提前把玩家指向 1031。
    -- 灰界任务自己的 guide domain 由 requestGuide 单独放行。
    return mainlineRwid >= GRAY_WORLD_GUIDE_RWID and UIHelper.isGrayWorldMap()
end
function UIHelper.isGrayWorldMainlineNpcGuide(npcid, rwid)
    local mainlineRwid = tonumber(rwid) or getMainlineRwidValue()
    local targetNpcId = tonumber(npcid) or 0
    return mainlineRwid >= 38
        and mainlineRwid <= 42
        and GRAY_WORLD_MAINLINE_NPC_GUIDES[targetNpcId] == true
        and UIHelper.isGrayWorldMap()
end
-- 规范化描边配置：
--   opts = false -> 不启用描边
--   opts = nil   -> 使用默认描边
--   opts = table -> {outlineSize, outlineColor}
local function ensureOutline(opts)
    if opts == false then
        return nil
    end
    opts = opts or {}
    return { outlineSize = opts.outlineSize or 2, outlineColor = opts.outlineColor or DEFAULT_OUTLINE }
end
-- 为遮罩或关闭按钮注册点击事件（若未传 handler，回落到 noop）
local function addCloseHandler(widget, handler)
    if not widget then
        return
    end
    GUI:addOnClickEvent(widget, handler or noop)
end
local function isValidGuideNode(node)
    if not node then
        return false
    end
    if tolua and tolua.isnull then
        return not tolua.isnull(node)
    end
    return true
end
-- 统一引导入口：便于后续排查 guideWidget / guideParent / 旧引导残留问题。
function UIHelper.startGuide(opts)
    opts = opts or {}
    local guideWidget = opts.guideWidget
    if not isValidGuideNode(guideWidget) then
        return nil
    end
    local guideParent = isValidGuideNode(opts.guideParent) and opts.guideParent or guideWidget
    local guideArgs = {
        dir = opts.dir or 3,
        guideWidget = guideWidget,
        guideParent = guideParent,
        guideDesc = opts.guideDesc or "点击继续",
        isForce = opts.isForce == true,
        hideMask = opts.hideMask
    }
    if guideArgs.hideMask == nil then
        guideArgs.hideMask = true
    end
    return SL:StartGuide(guideArgs)
end
local function getGuidePriority(domain, opts)
    if opts and opts.priority ~= nil then
        return tonumber(opts.priority) or 0
    end
    return GUIDE_DOMAIN_PRIORITY[tostring(domain or "default")] or GUIDE_DOMAIN_PRIORITY.default
end
local function isSameGuideRequest(activeDomain, activeKey, domain, guideKey)
    return tostring(activeDomain or "") == tostring(domain or "")
        and tostring(activeKey or "") == tostring(guideKey or "")
end
local function closeActiveGuide()
    if UIHelper._guideActiveHandle then
        UIHelper.closeGuide(UIHelper._guideActiveHandle)
    end
    UIHelper._guideActiveHandle = nil
    UIHelper._guideActiveDomain = nil
    UIHelper._guideActiveKey = nil
    UIHelper._guideActivePriority = nil
    UIHelper._guideActiveWidget = nil
    UIHelper._guideActiveParent = nil
end
local function pickBestGuideRequest()
    local requestMap = UIHelper._guideRequestMap
    if type(requestMap) ~= "table" then
        return nil, nil
    end
    local bestDomain = nil
    local bestRequest = nil
    for domain, request in pairs(requestMap) do
        if type(request) == "table" then
            local opts = request.opts or {}
            if isValidGuideNode(opts.guideWidget) then
                if (not bestRequest) or (request.priority > bestRequest.priority) then
                    bestDomain = domain
                    bestRequest = request
                end
            end
        end
    end
    return bestDomain, bestRequest
end
local function activateGuideRequest(domain, request)
    if type(request) ~= "table" then
        return false
    end
    local opts = request.opts or {}
    if not isValidGuideNode(opts.guideWidget) then
        return false
    end
    local guideParent = isValidGuideNode(opts.guideParent) and opts.guideParent or opts.guideWidget
    if isSameGuideRequest(UIHelper._guideActiveDomain, UIHelper._guideActiveKey, domain, request.key)
        and UIHelper._guideActiveHandle then
        local sameWidget = UIHelper._guideActiveWidget == opts.guideWidget
        local sameParent = UIHelper._guideActiveParent == guideParent
        local activeWidgetValid = isValidGuideNode(UIHelper._guideActiveWidget)
        local activeParentValid = isValidGuideNode(UIHelper._guideActiveParent)
        if sameWidget and sameParent and activeWidgetValid and activeParentValid then
            return UIHelper._guideActiveHandle
        end
    end
    closeActiveGuide()
    local guideHandle = UIHelper.startGuide(opts)
    if not guideHandle then
        return false
    end
    UIHelper._guideActiveDomain = domain
    UIHelper._guideActiveKey = request.key
    UIHelper._guideActivePriority = request.priority
    UIHelper._guideActiveHandle = guideHandle
    UIHelper._guideActiveWidget = opts.guideWidget
    UIHelper._guideActiveParent = guideParent
    return guideHandle
end
local function refreshGuideArbitration()
    local bestDomain, bestRequest = pickBestGuideRequest()
    if not bestRequest then
        closeActiveGuide()
        return false
    end
    return activateGuideRequest(bestDomain, bestRequest)
end
function UIHelper.requestGuide(domain, guideKey, opts)
    domain = tostring(domain or "default")
    opts = opts or {}
    if (domain == "xyl" or domain == "mainline") and UIHelper.shouldSuppressGrayWorldGuide(opts.rwid) then
        UIHelper.closeGuideByDomain(domain)
        return false
    end
    if not isValidGuideNode(opts.guideWidget) then
        return false
    end
    UIHelper._guideRequestMap = UIHelper._guideRequestMap or {}
    UIHelper._guideRequestMap[domain] = {
        key = tostring(guideKey or ""),
        priority = getGuidePriority(domain, opts),
        opts = opts,
    }
    return refreshGuideArbitration()
end
function UIHelper.closeGuideByDomain(domain, guideKey)
    domain = tostring(domain or "default")
    local requestMap = UIHelper._guideRequestMap
    local request = type(requestMap) == "table" and requestMap[domain] or nil
    if request and guideKey ~= nil and tostring(request.key or "") ~= tostring(guideKey or "") then
        return false
    end
    if requestMap then
        requestMap[domain] = nil
    end
    if domain == UIHelper._guideActiveDomain and (guideKey == nil or tostring(UIHelper._guideActiveKey or "") == tostring(guideKey or "")) then
        closeActiveGuide()
        return refreshGuideArbitration()
    end
    return true
end
-- 统一关闭引导入口：避免各处直接 pcall + CloseGuide。
function UIHelper.closeGuide(guideHandle)
    if not guideHandle then
        return
    end
    pcall(function()
        SL:CloseGuide(guideHandle)
    end)
end
-- 登录期内第一次打开纯提交任务页时，若材料不足则先显示“领取任务”按钮。
-- repeatCount > 0 表示已提交过至少一次，此时不再走首次引导按钮逻辑。
function UIHelper.shouldShowFirstOpenTakeButton(taskKey, cost, repeatCount)
    if type(taskKey) ~= "string" or taskKey == "" then
        return false
    end
    if type(cost) ~= "table" or #cost <= 0 then
        return false
    end
    if (tonumber(repeatCount) or 0) > 0 then
        return false
    end
    UIHelper._firstOpenSubmitTaskMap = UIHelper._firstOpenSubmitTaskMap or {}
    local hasOpened = UIHelper._firstOpenSubmitTaskMap[taskKey] == true
    if not hasOpened then
        UIHelper._firstOpenSubmitTaskMap[taskKey] = true
    end
    if hasOpened then
        return false
    end
    local hasEnough = true
    if type(checkItemNum) == "function" then
        hasEnough = checkItemNum(cost) == true
    end
    return hasEnough ~= true
end
function UIHelper.handleFirstOpenTakeButton(windowCache)
    local parent = windowCache and windowCache.parent
    if parent then
        GUI:Win_Close(parent)
    end
    SL:SetMetaValue("BATTLE_AFK_BEGIN")
end
-- ===== 核心方法：窗口创建/复用 =====
-- cache  : windowCache[name]，复用时传入旧引用
-- npcid  : 当前 NPC ID，仅用于默认 windowName
-- opts   : 窗口配置
--          - windowName / position / zOrder
--          - overlay / background / closeButton（传 false 可关闭某一层）
--          - node（内容节点）
--          - titleText / subTitle / titleOptions（自动绘制标题）
function UIHelper.ensureWindow(cache, npcid, opts)
    cache = cache or {}
    opts = opts or {}
    local pos = opts.position or {}
    local overlayCfg = opts.overlay or {}
    local bgCfg = opts.background or {}
    local closeCfg = opts.closeButton
    local nodeCfg = opts.node or {}
    local title = opts.title or {}
    local name = opts.windowName or string.format('npc_%s', npcid or 'unknown')
    local x = pos.x or cogin.w / 2
    local y = pos.y or cogin.h / 2
    local parent = GUI:GetWindow(nil, name)
    if parent then
        GUI:removeAllChildren(parent)
        GUI:setPosition(parent, x, y)
    else
        parent = GUI:Win_Create(name, x, y, 0, 0, false, false, true, true, true, npcid or 0, opts.zOrder or 1)
    end
    local overlay = GUI:Image_Create(parent, overlayCfg.name or 'bjt', overlayCfg.x or 0, overlayCfg.y or 0, overlayCfg.skin or DEFAULT_OVERLAY)
    GUI:setAnchorPoint(overlay, overlayCfg.anchorX or 0.5, overlayCfg.anchorY or 0.5)
    GUI:setContentSize(overlay, overlayCfg.width or (cogin.w + 100), overlayCfg.height or (cogin.h + 100))
    GUI:setTouchEnabled(overlay, true)
    addCloseHandler(overlay, overlayCfg.onClick or function()
        GUI:Win_Close(parent)
    end)
    GUI:setOpacity(overlay, 0)
    -- GUI:Timeline_FadeIn(overlay, 0.3, nil)
    GUI:Timeline_FadeTo(overlay, 200, 0.5, nil)
    local bg = GUI:Image_Create(parent, bgCfg.name or 'img_bj', bgCfg.x or 0, bgCfg.y or 0, bgCfg.skin or DEFAULT_BG)
    GUI:setAnchorPoint(bg, bgCfg.anchorX or 0.5, bgCfg.anchorY or 0.5)
    GUI:setTouchEnabled(bg, true)
    if not opts.background or (bgCfg.skin == DEFAULT_BG) or bgCfg.eff then
        GUI:Frames_Create(bg, "eff1", 0, 0, "res/wy/eff/city/tongyong_0_dx_1_", ".png", 1, 45,
            { speed = 75, count = 45, loop = -1})
        GUI:Frames_Create(bg, "eff2", 0, 0, "res/wy/eff/city/tongyong_0_dx_2_", ".png", 1, 45,
            { speed = 75, count = 45, loop = -1})
    end
    if opts.title then
        cache.title = GUI:Image_Create(bg, title.name or 'title', title.x or 56, title.y or 464, title.skin)
        GUI:setAnchorPoint(cache.title, title.anchorX or 0, title.anchorY or 0)
    end
    if bgCfg.timeline == true then
        GUI:Timeline_Window1(bg)
    end
    --放置透传
    GUI:addMouseOverTips(overlay, "", {x = 0, y = 0}, {x = 0, y = 0})
    local node = GUI:Node_Create(bg, nodeCfg.name or 'node', nodeCfg.x or 0, nodeCfg.y or 0)
    GUI:setLocalZOrder(node, 99)

    local closeBtn = nil
    if closeCfg ~= false then
        closeCfg = closeCfg or {}
        closeBtn = GUI:Button_Create(bg, closeCfg.name or 'close', closeCfg.x or 740, closeCfg.y or 460, closeCfg.skin or DEFAULT_CLOSE)
        GUI:setTouchEnabled(closeBtn, true)
        GUI:setLocalZOrder(closeBtn, 100)
        addCloseHandler(closeBtn, closeCfg.onClick or function()
            GUI:Win_Close(parent)
        end)
    end
    cache.parent = parent
    cache.overlay = overlay
    cache.bg = bg
    cache.close = closeBtn
    cache.node = node
    cache.title = opts.title
    -- if opts.titleText then
    --     UIHelper.createTitle(bg, opts.titleText, opts.subTitle, opts.titleOptions,name)
    -- end
    return cache
end
-- ===== UI 构建工具 =====
-- 标题生成：支持主/副标题 + 描边效果
function UIHelper.createTitle(parent, text, subtitle, opts,name)
    if not parent or not text then
        return nil
    end
    opts = opts or {}
    local node = GUI:Node_Create(parent, opts.name or 'title_node', opts.x or 0, opts.y or 255)
    GUI:setAnchorPoint(node, 1, 0.5)
    local label = GUI:Text_Create(node, opts.labelName or 'title', 0, 0, opts.fontSize or 26, opts.color or '#ffe9c2', text)
    GUI:setAnchorPoint(label, 1, 0.5)
    local name = GUI:Text_Create(node, name or 'name', 0, -40, opts.fontSize or 26, opts.color or '#ffe9c2', name)
    GUI:setAnchorPoint(name, 1, 0.5)
    GUI:Text_enableOutline(label, opts.outlineColor or '#1d0f09', opts.outlineSize or 2)
    GUI:Text_enableOutline(name, opts.outlineColor or '#1d0f09', opts.outlineSize or 2)
    if subtitle then
        local sub = GUI:Text_Create(node, opts.subtitleName or 'subtitle', 0, -28, opts.subtitleFontSize or 20, opts.subtitleColor or '#a0d8ff', subtitle)
        GUI:setAnchorPoint(sub, 1, 0.5)
        GUI:Text_enableOutline(sub, opts.subtitleOutlineColor or '#0d1a24', opts.subtitleOutlineSize or 2)
        label._subtitle = sub
    end
    return label
end
-- 富文本封装：通过 opts 控制宽高 / 颜色 / 对齐 / 描边 / 锚点
function UIHelper.createRichText(parent, name, x, y, content, opts)
    opts = opts or {}
    local widget = GUI:RichText_Create(parent, name, x or 0, y or 0, content or '', opts.width or 500, opts.size or 20, opts.color or '#f7f7de', opts.align or 3, nil, nil, ensureOutline(opts.outline))
    if opts.anchor then
        GUI:setAnchorPoint(widget, opts.anchor.x or opts.anchor[1], opts.anchor.y or opts.anchor[2])
    end
    return widget
end
-- 主操作按钮：
--   * text 为空且 opts.icon=true 时只显示图片
--   * opts.sound=false 可禁用点击音效
function UIHelper.createPrimaryButton(parent, name, x, y, text, callback, opts)
    opts = opts or {}
    local btn = GUI:Button_Create(parent, name or 'btn', x or 0, y or 0, opts.skin or DEFAULT_BUTTON)
    if text then
        GUI:Button_setTitleText(btn, text or (opts.icon and '' or '确定'))
        GUI:Button_setTitleFontSize(btn, opts.fontSize or 18)
        if opts.color then
            GUI:Button_setTitleColor(btn, opts.color)
        end
    end
    if opts.Disabled_skin then
        -- SL:release_print('NPC_UI_HELPER: Button set disabled skin:', opts.Disabled_skin)
        GUI:Button_loadTextureDisabled(btn, opts.Disabled_skin)
    end
    GUI:addOnClickEvent(btn, function(widget)
        if opts.sound ~= false and SL and SL.PlaySound then
            SL:PlaySound(34)
        end
        if callback then
            callback(widget)
        end
    end)
    return btn
end
-- 分割线：常用于窗口内部分隔区块
function UIHelper.createDivider(parent, name, x, y, width, height, opts)
    opts = opts or {}
    local divider = GUI:Image_Create(parent, name or 'divider', x or 0, y or 0, opts.skin or 'res/wy/public/fgx.png')
    GUI:setAnchorPoint(divider, opts.anchorX or 0.5, opts.anchorY or 0.5)
    if width or height then
        GUI:setContentSize(divider, width or 400, height or 4)
    end
    GUI:setOpacity(divider, opts.opacity or 200)
    return divider
end
-- 当主线步骤匹配时，为提升按钮触发引导（同 key 只触发一次）。
-- guideCache 通常传 npc 表，用于缓存 `_guide_key` 防止重复弹窗。
local function _closeMainlineGuide()
    return UIHelper.closeGuideByDomain("mainline")
end
function UIHelper.tryStartMainlineUpgradeGuide(guideCache, button, guideParent, npcid, marker, opts)
    if not isValidGuideNode(button) then
        return false
    end
    opts = opts or {}
    local rwid = getMainlineRwidValue()
    local taskMap = opts.taskMap or MAINLINE_TASK_BY_UPGRADE_NPC
    local targetTask = taskMap[npcid]
    SL:release_print('NPC_UI_HELPER: tryStartMainlineUpgradeGuide', rwid, targetTask, npcid)
    if rwid ~= (tonumber(targetTask) or -1) then
        return false
    end
    local keyPrefix = opts.keyPrefix or "mainline_upgrade"
    local guideKey = string.format("%s_%s_%s_%s", keyPrefix, tostring(rwid), tostring(npcid), tostring(marker or 0))
    if guideCache then
        guideCache._guide_key = guideKey
    end
    SL:release_print('NPC_UI_HELPER: tryStartMainlineUpgradeGuide', guideKey)
    local guideResult = UIHelper.requestGuide("mainline", guideKey, {
        dir = opts.dir or 3,
        guideWidget = button,
        guideParent = guideParent,
        guideDesc = opts.desc or "点击提升",
        isForce = opts.isForce == true,
        hideMask = opts.hideMask,
        priority = opts.priority
    })
    if guideResult then
        return guideResult
    end
    SL:ScheduleOnce(function()
        if not isValidGuideNode(button) then
            return
        end
        local retryGuideResult = UIHelper.requestGuide("mainline", guideKey, {
            dir = opts.dir or 3,
            guideWidget = button,
            guideParent = guideParent,
            guideDesc = opts.desc or "点击提升",
            isForce = opts.isForce == true,
            hideMask = opts.hideMask,
            priority = opts.priority
        })
        SL:release_print('NPC_UI_HELPER: tryStartMainlineUpgradeGuide retry', guideKey, retryGuideResult and 1 or 0)
    end, tonumber(opts.delay) or 0)
    return false
end
local function _normalizeXylTaskName(name)
    local value = tostring(name or "")
    value = value:gsub("%s+", "")
    value = value:gsub("（.-）", "")
    value = value:gsub("%(.-%)", "")
    return value
end
local function _closeXylGuideList()
    return UIHelper.closeGuideByDomain("xyl")
end
-- 判断当前异闻录任务名是否匹配，支持单个任务或任务名列表。
function UIHelper.isCurrentXylTask(taskNameOrList)
    local currentTaskName = tostring(rawget(_G, "XYL_CURRENT_TASK_NAME") or "")
    if currentTaskName == "" then
        return false
    end
    local currentTaskNorm = _normalizeXylTaskName(currentTaskName)
    if type(taskNameOrList) == "table" then
        for _, taskName in ipairs(taskNameOrList) do
            if currentTaskNorm == _normalizeXylTaskName(taskName) then
                return true
            end
        end
        return false
    end
    return currentTaskNorm == _normalizeXylTaskName(taskNameOrList)
end
-- 统一关闭 NPC 弹窗，便于任务完成后自动收起界面。
function UIHelper.closeWindow(windowCache)
    local parent = windowCache and windowCache.parent or nil
    if parent and (not (tolua and tolua.isnull) or not tolua.isnull(parent)) then
        GUI:Win_Close(parent)
        return true
    end
    return false
end
-- 当 xyl 当前任务匹配时，为指定按钮触发引导。
-- opts:
--   taskName  = "查看仙法"
--   taskNames = {"查看仙法", "初识仙法"}
--   match     = function(currentTaskName) return true end
--   idx       = 1  -- 同任务下的引导步骤序号
--   once      = true -- 是否仅引导一次（按 task + idx 记录）
function UIHelper.tryStartXylGuide(guideCache, button, guideParent, marker, opts)
    if not isValidGuideNode(button) then
        return false
    end
    opts = opts or {}
    if UIHelper.shouldSuppressGrayWorldGuide(opts.rwid) then
        _closeXylGuideList()
        return false
    end
    local currentTaskName = tostring(opts.currentTaskName or rawget(_G, "XYL_CURRENT_TASK_NAME") or "")
    if currentTaskName == "" then
        return false
    end
    local currentTaskNorm = _normalizeXylTaskName(currentTaskName)
    local matched = false
    if type(opts.match) == "function" then
        local ok, result = pcall(opts.match, currentTaskName, currentTaskNorm)
        matched = ok and result == true
    elseif type(opts.taskNames) == "table" then
        for _, taskName in ipairs(opts.taskNames) do
            if currentTaskNorm == _normalizeXylTaskName(taskName) then
                matched = true
                break
            end
        end
    elseif opts.taskName then
        matched = currentTaskNorm == _normalizeXylTaskName(opts.taskName)
    end
    if not matched then
        return false
    end
    if opts.once == true then
        local idx = tonumber(opts.idx) or 0
        local onceKey = string.format("%s_%s", currentTaskNorm, tostring(idx))
        guideCache = guideCache or UIHelper
        guideCache._xylGuideOnceMap = guideCache._xylGuideOnceMap or {}
        if guideCache._xylGuideOnceMap[onceKey] then
            return false
        end
        guideCache._xylGuideOnceMap[onceKey] = true
    end
    local guideKey = string.format("xyl_%s_%s", currentTaskNorm, tostring(marker or opts.idx or 0))
    local guideResult = UIHelper.requestGuide("xyl", guideKey, {
        dir = opts.dir or 3,
        guideWidget = button,
        guideParent = guideParent,
        guideDesc = opts.desc or ("点击" .. currentTaskName),
        isForce = opts.isForce == true,
        hideMask = opts.hideMask,
        priority = opts.priority
    })
    if not guideResult then
        return false
    end
    return guideResult
end
-- 格式化 NPC 标题，例如：NPC 17 (兑换使者)
function UIHelper.formatNpcTitle(npcid, config)
    local parts = { 'NPC', tostring(npcid or '?') }
    if config and config.name then
        parts[#parts + 1] = string.format('(%s)', config.name)
    end
    return table.concat(parts, ' ')
end
-- 红点标识名称生成，例如：NPC 17 (兑换使者)--特效类
function UIHelper.redpoint_create_eff(parent, opts)
    if not parent then
        return nil
    end
    opts = opts or {}
    local size = (GUI and GUI.getContentSize and GUI:getContentSize(parent)) or parent:getContentSize() or { width = 0, height = 0 }
    local width = tonumber(size.width) or 0
    local height = tonumber(size.height) or 0
    local minSide = math.max(1, math.min(width > 0 and width or 64, height > 0 and height or 64))
    -- 统一规则：红点默认右对齐 + 垂直居中，且保持在按钮框内
    local inset = opts.inset
    if inset == nil then
        inset = math.max(4, math.floor(minSide * 0.08))
    end
    local autoScale = opts.autoScale
    if autoScale == nil then
        autoScale = math.max(0.55, math.min(0.95, minSide / 110))
    end
    local posX = opts.x
    if posX == nil then
        posX = width - inset
    end
    local posY = opts.y
    if posY == nil then
        posY = height * 0.5
    end
    posX = math.max(0, math.min(width, posX))
    posY = math.max(0, math.min(height, posY))
    local eff = GUI:Frames_Create(parent, opts.name or "redpoint", posX, posY, "res/wy/icon/hongdian/eff_", ".png", 1, 15,
        { speed = 75, count = 15, loop = -1})
    GUI:setScale(eff, opts.scale or autoScale)
    GUI:setAnchorPoint(eff, opts.anchorX or 1, opts.anchorY or 0.5)
    return eff
end
-- 红点标识名称生成，例如：NPC 17 (兑换使者)--无特效类
function UIHelper.redpoint_create(parent, opts)
    if not parent then
        return nil
    end
    opts = opts or {}
    local size = (GUI and GUI.getContentSize and GUI:getContentSize(parent)) or parent:getContentSize() or { width = 0, height = 0 }
    local width = tonumber(size.width) or 0
    local height = tonumber(size.height) or 0
    local minSide = math.max(1, math.min(width > 0 and width or 64, height > 0 and height or 64))
    -- 统一规则：红点默认右对齐 + 垂直居中，且保持在按钮框内
    local inset = opts.inset
    if inset == nil then
        inset = math.max(30, math.floor(minSide * 0.20))
    end
    local posX = opts.x
    if posX == nil then
        posX = width - inset
    end
    local posY = opts.y
    if posY == nil then
        posY = height - 27
    end
    posX = math.max(0, math.min(width, posX))
    posY = math.max(0, math.min(height, posY))
    local eff = GUI:Image_Create(parent, opts.name or "redpoint", posX, posY, "res/public/ists_red.png")
    GUI:setAnchorPoint(eff, opts.anchorX or 1, opts.anchorY or 0.5)
    return eff
end

local function _linggen_slot_toint(v, d)
    v = tonumber(v)
    if v == nil then
        return d or 0
    end
    return math.floor(v)
end

local function _linggen_slot_data_from_server()
    local raw = SL:GetMetaValue("SERVER_VALUE", "T41")
    if type(raw) == "table" then
        return raw
    end
    if type(raw) == "string" and raw ~= "" then
        return SL:JsonDecode(raw, false) or {}
    end
    return {}
end

local function _linggen_slot_current(data)
    if type(data) == "string" and data ~= "" then
        data = SL:JsonDecode(data, false) or {}
    end
    data = type(data) == "table" and data or {}
    local mainIdx = _linggen_slot_toint(data.main or data.main_idx or data.idx, 0)
    local formIdx = _linggen_slot_toint(data.form or data.form_idx, 0)
    local idx = formIdx > 0 and formIdx or mainIdx
    local rawLevel = data.level
    local levelMap = type(rawLevel) == "table" and rawLevel or {}
    local level = _linggen_slot_toint(levelMap[tostring(idx)] or levelMap[idx] or data.lv or data.root_level or rawLevel, 0)
    if idx <= 0 or level <= 0 then
        return 0, 0
    end
    return idx, level
end

local LINGGEN_M1_INDEX = {
    ["metal_M1"] = 1,
    ["wood_M1"] = 2,
    ["water_M1"] = 3,
    ["fire_M1"] = 4,
    ["earth_M1"] = 5,
}
local LINGGEN_M1_ORDER = {"metal_M1", "wood_M1", "water_M1", "fire_M1", "earth_M1"}

local _linggen_node_active

local function _linggen_current_m1_index(state)
    if type(state) ~= "table" or type(state.nodes) ~= "table" then
        return 0
    end
    for _, nodeId in ipairs(LINGGEN_M1_ORDER) do
        if _linggen_node_active(state.nodes, nodeId) then
            return LINGGEN_M1_INDEX[nodeId] or 0
        end
    end
    return 0
end

local function _linggen_current_by_talent(data, talentState)
    local idx = _linggen_current_m1_index(talentState)
    if idx <= 0 then
        return 0, 0
    end
    local level = 0
    if type(data) == "table" then
        local levelMap = type(data.level) == "table" and data.level or {}
        level = _linggen_slot_toint(levelMap[tostring(idx)] or levelMap[idx] or data.lv or data.root_level, 0)
    end
    return idx, level > 0 and level or 1
end

local function _linggen_root_cfg(idx)
    return teshudata
        and teshudata["npc_22"]
        and teshudata["npc_22"].main_r
        and teshudata["npc_22"].main_r[tonumber(idx) or 0]
        or nil
end

local function _linggen_talent_state_from_server()
    local currentName = tostring(SL:GetMetaValue("USER_NAME") or "")
    local cached = rawget(_G, "LINGGEN_TALENT_TREE_STATE")
    local cachedOwner = tostring(rawget(_G, "LINGGEN_TALENT_TREE_OWNER") or "")
    if currentName ~= "" and cachedOwner == currentName
        and type(cached) == "table" and type(cached.nodes) == "table" then
        return cached
    end
    local raw = ""
    if Player and type(Player.getServerVar) == "function" then
        raw = Player:getServerVar("T74") or ""
    end
    if (raw == nil or raw == "") and SL and type(SL.GetMetaValue) == "function" then
        raw = SL:GetMetaValue("SERVER_VALUE", "T74")
    end
    if type(raw) == "table" then
        rawset(_G, "LINGGEN_TALENT_TREE_STATE", raw)
        rawset(_G, "LINGGEN_TALENT_TREE_OWNER", currentName)
        return raw
    end
    if type(raw) ~= "string" or raw == "" then
        return {}
    end
    if Player and type(Player.JsonToTbl) == "function" then
        local ok, result = pcall(function()
            return Player:JsonToTbl(raw)
        end)
        if ok and type(result) == "table" then
            rawset(_G, "LINGGEN_TALENT_TREE_STATE", result)
            rawset(_G, "LINGGEN_TALENT_TREE_OWNER", currentName)
            return result
        end
    end
    if SL and type(SL.JsonDecode) == "function" then
        local result = SL:JsonDecode(raw, false) or {}
        if type(result) == "table" then
            rawset(_G, "LINGGEN_TALENT_TREE_STATE", result)
            rawset(_G, "LINGGEN_TALENT_TREE_OWNER", currentName)
        end
        return result
    end
    return {}
end

local function _linggen_request_talent_state_if_needed(state)
    if type(state) == "table" and type(state.nodes) == "table" then
        return
    end
    if UIHelper._linggenTalentStateRequested then
        return
    end
    UIHelper._linggenTalentStateRequested = true
    if SL and type(SL.SendLuaNetMsg) == "function" then
        SL:SendLuaNetMsg(100, 22, 8, 0, "")
    end
end

_linggen_node_active = function(nodes, id)
    nodes = type(nodes) == "table" and nodes or {}
    local value = nodes[tostring(id)]
    if value == nil then
        value = nodes[id]
    end
    if type(value) == "number" then
        return value > 0
    end
    if type(value) == "boolean" then
        return value
    end
    if type(value) == "table" then
        return _linggen_slot_toint(value.level or value.lv or value.active or value[1], 0) > 0
    end
    return tostring(value or "") ~= "" and tostring(value) ~= "0"
end

local function _linggen_clean_attr_line(value)
    value = tostring(value or "")
    value = value:gsub("^%s+", ""):gsub("%s+$", "")
    return value
end

local function _linggen_add_attr_summary(rowMap, rows, line, sourceSeen)
    line = _linggen_clean_attr_line(line)
    if line == "" or sourceSeen[line] then
        return
    end
    sourceSeen[line] = true

    local sign = 1
    local label, amount, unit = line:match("^(.-)%s*[+＋]%s*([%d%.]+)%s*(%%?)$")
    if not label or label == "" then
        label, amount, unit = line:match("^(.-)%s*%-%s*([%d%.]+)%s*(%%?)$")
        sign = -1
    end
    if not label or label == "" then
        label = line
        amount = 0
        unit = ""
    end
    label = label:gsub("%s+$", "")
    local key = label .. "|" .. tostring(unit or "")
    local row = rowMap[key]
    if not row then
        row = {label = label, unit = unit or "", value = 0}
        rowMap[key] = row
        rows[#rows + 1] = row
    end
    row.value = row.value + sign * (tonumber(amount) or 0)
end

local function _linggen_attr_line_from_attr(attr)
    if type(attr) ~= "table" then
        return ""
    end
    if attr.text and tostring(attr.text) ~= "" then
        return tostring(attr.text)
    end
    return "属性" .. tostring(attr.id or "") .. " +" .. tostring(attr.value or 0)
end

local function _linggen_talent_attr_summary(state)
    state = type(state) == "table" and state or {}
    local rowMap = {}
    local rows = {}
    local coreLevel = _linggen_slot_toint(state.core_level, 0)
    local groups = {"hp", "attack", "defense", "cut", "recovery", "percent"}

    for _, levelCfg in ipairs(TalentTreeData.core_levels or {}) do
        if _linggen_slot_toint(levelCfg.level, 0) == coreLevel then
            local seen = {}
            for _, group in ipairs(groups) do
                for _, attr in ipairs(((levelCfg or {}).attrs or {})[group] or {}) do
                    _linggen_add_attr_summary(rowMap, rows, _linggen_attr_line_from_attr(attr), seen)
                end
            end
        end
    end

    for _, node in ipairs(TalentTreeData.nodes or {}) do
        if _linggen_node_active(state.nodes, node.id) then
            local seen = {}
            for _, attr in ipairs(node.attrs or {}) do
                _linggen_add_attr_summary(rowMap, rows, _linggen_attr_line_from_attr(attr), seen)
            end
        end
    end

    for _, gemName in pairs(state.sockets or {}) do
        local seen = {}
        for _, attr in ipairs(_linggen_gem_attrs(gemName)) do
            _linggen_add_attr_summary(rowMap, rows, _linggen_attr_line_from_attr(attr), seen)
        end
    end

    local result = {}
    local function formatValue(value)
        if math.floor(value) == value then
            return tostring(math.floor(value))
        end
        return tostring(value):gsub("0+$", ""):gsub("%.$", "")
    end

    for _, row in ipairs(rows) do
        if row.value ~= 0 then
            local sign = row.value > 0 and "+" or "-"
            result[#result + 1] = string.format("%s %s%s%s",
                row.label, sign, formatValue(math.abs(row.value)), row.unit or "")
        end
    end
    if #result == 0 then
        result[#result + 1] = "暂无已生效属性"
    end
    return result
end

local function _linggen_socket_summary(state)
    local result = {}
    local sockets = type(state) == "table" and type(state.sockets) == "table" and state.sockets or {}
    for nodeId, gemName in pairs(sockets) do
        gemName = tostring(gemName or "")
        if gemName ~= "" then
            result[#result + 1] = _linggen_gem_display_name(gemName)
        end
    end
    table.sort(result)
    if #result == 0 then
        result[#result + 1] = "暂未镶嵌宝石"
    end
    return result
end

local function _linggen_join_limited(lines, limit, prefix)
    lines = type(lines) == "table" and lines or {}
    limit = tonumber(limit or 6) or 6
    prefix = tostring(prefix or "　　")
    local showAll = limit <= 0
    local result = {}
    for index, line in ipairs(lines) do
        if not showAll and index > limit then
            result[#result + 1] = prefix .. "还有" .. tostring(#lines - limit) .. "条..."
            break
        end
        result[#result + 1] = prefix .. tostring(line)
    end
    return table.concat(result, "\n")
end

local function _linggen_slot_tip(data, useTalentM1)
    local idx, level = _linggen_slot_current(data)
    local cfg = _linggen_root_cfg(idx)
    local talentState = _linggen_talent_state_from_server()
    if useTalentM1 then
        local talentIdx, talentLevel = _linggen_current_by_talent(data, talentState)
        if talentIdx > 0 then
            idx = talentIdx
            level = talentLevel
            cfg = _linggen_root_cfg(idx)
        end
    end
    local function cleanText(text)
        text = tostring(text or "")
        text = text:gsub("主动技能逻辑待接入。", "")
        text = text:gsub("主动技能逻辑待接入", "")
        text = text:gsub("。%s*$", "")
        if text == "" then
            text = "暂无"
        end
        return text
    end
    local function wrapText(text, limit, prefix)
        text = cleanText(text)
        limit = tonumber(limit or 24) or 24
        prefix = tostring(prefix or "")
        local lines = {}
        local current = ""
        local count = 0
        local i = 1
        while i <= #text do
            local token = text:sub(i):match("^%d+%.?%d*%%?")
            if not token or token == "" then
                local b = string.byte(text, i) or 0
                local len = 1
                if b >= 240 then
                    len = 4
                elseif b >= 224 then
                    len = 3
                elseif b >= 192 then
                    len = 2
                end
                token = text:sub(i, i + len - 1)
            end
            local tokenLen = token:match("^%d") and #token or 1
            if count > 0 and count + tokenLen > limit then
                lines[#lines + 1] = prefix .. current
                current = token
                count = tokenLen
            else
                current = current .. token
                count = count + tokenLen
            end
            i = i + #token
        end
        if current ~= "" then
            lines[#lines + 1] = prefix .. current
        end
        return table.concat(lines, "\n")
    end
    local function section(label, value, color)
        return string.format("<font color='#E8C879'>%s</font>\n<font color='%s'>%s</font>",
            tostring(label or ""), color or "#D9D2C2", wrapText(value or "暂无", 24, "　　"))
    end
    local rootColor = "#F4D179"
    if idx == 1 or idx == 6 then
        rootColor = "#FFD966"
    elseif idx == 2 or idx == 7 then
        rootColor = "#79FF79"
    elseif idx == 3 or idx == 8 then
        rootColor = "#8FD8FF"
    elseif idx == 4 or idx == 9 then
        rootColor = "#FF7666"
    elseif idx == 5 or idx == 10 then
        rootColor = "#D7B37A"
    end
    local rootName = cfg and tostring(cfg.name or "") or ""
    if rootName == "" then
        rootName = idx > 0 and "未知灵根" or "暂未装配本命灵根"
    else
        rootName = rootName .. "灵根"
    end
    local coreLevel = _linggen_slot_toint(talentState.core_level, 0)
    local attrSummary = _linggen_join_limited(_linggen_talent_attr_summary(talentState), 0, "　　")
    local socketSummary = _linggen_join_limited(_linggen_socket_summary(talentState), 0, "　　")
    local lines = {
        "<font color='#E8C879'>【灵根总览】</font>",
        string.format("<font color='%s'>%s</font> <font color='#CFC6B4'>Lv.%d</font>", rootColor, rootName, level),
        "<font color='#6B5630'>━━━━━━━━━━━━━━━━</font>",
        string.format("<font color='#E8C879'>灵根核心等级</font>\n<font color='#F2E7C8'>　　Lv.%d</font>", coreLevel),
        string.format("<font color='#E8C879'>天赋树属性合计</font>\n<font color='#B9F6C5'>%s</font>", attrSummary),
        string.format("<font color='#E8C879'>已镶嵌宝石</font>\n<font color='#9FE2FF'>%s</font>", socketSummary),
    }
    return table.concat(lines, "\n")
end

local function _linggen_slot_summary(data, useTalentM1)
    local talentState = _linggen_talent_state_from_server()
    local idx, level = _linggen_slot_current(data)
    if useTalentM1 then
        local talentIdx, talentLevel = _linggen_current_by_talent(data, talentState)
        if talentIdx > 0 then
            idx = talentIdx
            level = talentLevel
        end
    end
    local cfg = _linggen_root_cfg(idx)
    local rootName = cfg and tostring(cfg.name or "") or ""
    if rootName == "" then
        rootName = idx > 0 and "未知灵根" or "暂未选择本命灵根"
    else
        rootName = rootName .. "灵根"
    end
    local coreLevel = _linggen_slot_toint(talentState.core_level, 0)
    local sockets = _linggen_socket_summary(talentState)
    local socketText = tostring(sockets[1] or "暂未镶嵌宝石")
    if socketText == "暂未镶嵌宝石" then
        socketText = "宝石：暂无"
    else
        socketText = "宝石：" .. socketText
    end
    return string.format("%s Lv.%d　核心Lv.%d　%s", rootName, math.max(0, level), coreLevel, socketText)
end

local function _linggen_visible_desc(data, useTalentM1)
    local talentState = _linggen_talent_state_from_server()
    local idx, level = _linggen_slot_current(data)
    if useTalentM1 then
        local talentIdx, talentLevel = _linggen_current_by_talent(data, talentState)
        if talentIdx > 0 then
            idx = talentIdx
            level = talentLevel
        end
    end
    local cfg = _linggen_root_cfg(idx)
    local rootName = cfg and tostring(cfg.name or "") or ""
    if rootName == "" then
        rootName = idx > 0 and "未知灵根" or "暂未选择本命灵根"
    else
        rootName = rootName .. "灵根"
    end
    local coreLevel = _linggen_slot_toint(talentState.core_level, 0)
    local attrs = _linggen_join_limited(_linggen_talent_attr_summary(talentState), 2, "")
    local sockets = _linggen_join_limited(_linggen_socket_summary(talentState), 2, "")
    return table.concat({
        string.format("<font color='#F6D784'>本命灵根：%s Lv.%d　核心：Lv.%d</font>", rootName, math.max(0, level), coreLevel),
        string.format("<font color='#B9F6C5'>天赋属性：%s</font>", attrs),
        string.format("<font color='#9FE2FF'>已镶嵌：%s</font>", sockets),
    }, "\n")
end

local function _linggen_slot_open_tip(widget, data, useTalentM1)
    local pos = GUI:getWorldPosition(widget)
    SL:OpenCommonDescTipsPop({
        str = _linggen_slot_tip(data, useTalentM1),
        worldPos = {x = pos.x, y = pos.y},
        anchorPoint = {x = 0, y = 0},
        formatWay = 1
    })
end

function UIHelper.renderLinggenEquipSlot(owner, opts)
    opts = opts or {}
    local ui = owner and owner._ui
    local parent = opts.parent or (ui and ui.Panel_1)
    if not isValidGuideNode(parent) then
        return nil
    end
    if ui and isValidGuideNode(ui.Text_guildinfo) then
        pcall(GUI.setVisible, GUI, ui.Text_guildinfo, true)
    end
    pcall(GUI.removeChildByName, GUI, parent, "linggen_equip_slot")
    pcall(GUI.removeChildByName, GUI, parent, "linggen_equip_desc")
    local data = opts.data
    if data == nil and not opts.lookPlayer then
        data = _linggen_slot_data_from_server()
    end
    local useTalentM1 = not opts.lookPlayer
    local talentState = useTalentM1 and _linggen_talent_state_from_server() or {}
    if useTalentM1 then
        _linggen_request_talent_state_if_needed(talentState)
    end
    local idx, level = _linggen_slot_current(data)
    if useTalentM1 then
        local talentIdx, talentLevel = _linggen_current_by_talent(data, talentState)
        if talentIdx > 0 then
            idx = talentIdx
            level = talentLevel
        end
    end

    local iconAnchor
    if ui and isValidGuideNode(ui.Text_guildinfo) then
        local ok, value = pcall(GUI.getPosition, GUI, ui.Text_guildinfo)
        if ok then
            iconAnchor = value
        end
    end
    local pos = iconAnchor or {x = 171, y = 407}
    if idx <= 0 then
        return nil
    end

    local x = (opts.x ~= nil) and opts.x or pos.x
    local y = (opts.y ~= nil) and opts.y or pos.y
    local ok, slot = pcall(GUI.Layout_Create, GUI, parent, "linggen_equip_slot", x, y, 72, 82, false)
    if not ok or not isValidGuideNode(slot) then
        return nil
    end
    GUI:setAnchorPoint(slot, 0.5, 0.5)
    GUI:setLocalZOrder(slot, opts.zOrder or 20)
    GUI:setTouchEnabled(slot, true)

    local icon = GUI:Image_Create(slot, "icon", 36, 41, string.format("res/custom/linggen/icon/%d.png", idx))
    GUI:setAnchorPoint(icon, 0.5, 0.5)
    GUI:setScale(icon, opts.iconScale or 1.15)
    if SL:GetMetaValue("WINPLAYMODE") then
        GUI:addMouseMoveEvent(slot, {
            onEnterFunc = function()
                _linggen_slot_open_tip(slot, data, useTalentM1)
            end,
            onLeaveFunc = function()
                SL:CloseCommonDescTipsPop()
            end
        })
    else
        GUI:setTouchEnabled(slot, true)
        GUI:addOnTouchEvent(slot, function()
            _linggen_slot_open_tip(slot, data, useTalentM1)
        end)
    end
    return slot
end

function UIHelper.refreshLinggenEquipSlot()
    if PlayerEquip and PlayerEquip._ui
        and isValidGuideNode(PlayerEquip._ui.Panel_1)
    then
        UIHelper.renderLinggenEquipSlot(PlayerEquip)
    end
end
function UIHelper.setThreeCityIntroSeen(seen)
    UIHelper._threeCityIntroSeen = tonumber(seen or 0) == 1
end

function UIHelper.guochang_3(skipStateQuery)
    if not skipStateQuery and type(dl_sz) == "function" and dl_sz(3) ~= true then
        SL:ShowSystemTips("<font color='#FF0000'>还未达到进入三大陆条件，不能传送</font>")
        return
    end
    if UIHelper._threeCityIntroSeen == nil and not skipStateQuery then
        SL:SendLuaNetMsg(100, 46, 8, 0, "")
        return
    end
    local parent = GUI:GetWindow(nil, "guochang_3")
    if parent then
        GUI:removeAllChildren(parent)
    else
        parent = GUI:Win_Create("guochang_3", 0, 0, 0, 0, false, false, true, true, true, nil, 1)
    end
    local bjt = GUI:Image_Create(parent, "bjt", cogin.w / 2, cogin.h / 2, "res/wy/eff/3_guochang/bg_1/eff_1.png")
    GUI:setAnchorPoint(bjt, 0.5, 0.5)
    GUI:setContentSize(bjt, cogin.w, cogin.h)
    GUI:setTouchEnabled(bjt, true)
    GUI:addMouseOverTips(bjt, "", {x = 0, y = 0}, {x = 0, y = 0})
    local introSeen = UIHelper._threeCityIntroSeen == true
    local function markIntroSeen()
        if UIHelper._threeCityIntroSeen == true then
            return
        end
        UIHelper._threeCityIntroSeen = true
        SL:SendLuaNetMsg(100, 46, 9, 0, "")
    end
    local introClosed = false
    local function closeIntro(parentNode)
        if introClosed then
            return
        end
        introClosed = true
        GUI:Win_Close(parentNode)
    end
    local function enterThreeCityAfterIntro()
        SL:SendLuaNetMsg(100, 503, 1, 0, "")
        SL:ShowSystemTips("<font color='#FF0000'>灾厄还未消退，不能展开三大陆剧情任务</font>")
    end
    local function skipIntro()
        if introClosed then
            return
        end
        markIntroSeen()
        enterThreeCityAfterIntro()
        closeIntro(parent)
    end
    local skipPanel = nil
    local skipTouch = nil
    local skipBar = nil
    local skipPercentText = nil
    local skipHoldTimer = nil
    local skipHolding = false
    local skipProgress = 0
    local skipHoldDuration = 4
    local skipTick = 0.03
    local skipStep = 100 * skipTick / skipHoldDuration
    local animStageFinished = false
    local function updateSkipProgress(value)
        skipProgress = math.max(0, math.min(100, tonumber(value or 0) or 0))
        if isValidGuideNode(skipBar) then
            GUI:LoadingBar_setPercent(skipBar, skipProgress)
        end
        if isValidGuideNode(skipPercentText) then
            GUI:Text_setString(skipPercentText, string.format("%d%%", math.floor(skipProgress)))
        end
    end
    local function stopSkipHold(resetProgress)
        skipHolding = false
        if skipHoldTimer then
            SL:UnSchedule(skipHoldTimer)
            skipHoldTimer = nil
        end
        if resetProgress then
            updateSkipProgress(0)
        end
    end
    local function setSkipPanelVisible(visible)
        if isValidGuideNode(skipPanel) then
            GUI:setVisible(skipPanel, visible == true)
        end
        if isValidGuideNode(skipTouch) then
            GUI:setVisible(skipTouch, visible == true)
            GUI:setTouchEnabled(skipTouch, visible == true)
        end
        if not visible then
            stopSkipHold(true)
        end
    end
    local function finishThreeCityAnimStage()
        if introClosed or animStageFinished then
            return
        end
        animStageFinished = true
        setSkipPanelVisible(false)
        markIntroSeen()
        enterThreeCityAfterIntro()
        local xx_bjt = GUI:Image_Create(parent, "xx_bjt", cogin.w / 2, cogin.h / 2, "res/custom/three_city/zerq/xx_bg1.png")
        GUI:setAnchorPoint(xx_bjt, 0.5, 0.5)
        GUI:setContentSize(xx_bjt, cogin.w, cogin.h)
        GUI:setTouchEnabled(xx_bjt, true)
        local wz = GUI:Frames_Create(xx_bjt, "wz", cogin.w/2,  cogin.h/2 -300, "res/custom/three_city/zerq/eff/eff_", ".png", 1, 30,
            { speed = 100, count = 30, loop = -1})
        GUI:setAnchorPoint(wz, 0.5, 0.5)
        GUI:addOnClickEvent(xx_bjt, function(widget)
            closeIntro(parent)
        end)
    end
    local function startSkipHold()
        if introClosed or skipHolding or animStageFinished then
            return
        end
        stopSkipHold(false)
        skipHolding = true
        updateSkipProgress(0)
        skipHoldTimer = SL:Schedule(function()
            if introClosed or not skipHolding or animStageFinished then
                stopSkipHold(false)
                return
            end
            updateSkipProgress(skipProgress + skipStep)
            if skipProgress >= 100 then
                stopSkipHold(false)
                finishThreeCityAnimStage()
            end
        end, skipTick)
    end
    if not introSeen then
        local x_bjt = GUI:Image_Create(parent, "x_bjt", cogin.w / 2, cogin.h / 2, "res/custom/three_city/zerq/xx_bg2.png")
        GUI:setAnchorPoint(x_bjt, 0.5, 0.5)
        GUI:setContentSize(x_bjt, cogin.w, cogin.h)
        GUI:setTouchEnabled(x_bjt, true)
        local wz = GUI:Frames_Create(x_bjt, "wz", cogin.w/2,  cogin.h/2 -300, "res/custom/three_city/zerq/eff/eff_", ".png", 1, 30,
                { speed = 100, count = 30, loop = -1})
        GUI:setAnchorPoint(wz, 0.5, 0.5)
        GUI:addOnClickEvent(x_bjt, function(widget)
            local bg = GUI:Frames_Create(x_bjt, "bg", cogin.w/2,  cogin.h/2, "res/wy/eff/3_guochang/eff_", ".jpg", 0, 1091,
                { speed = 1, count = 1092, loop = 1,callback = function()
                    if introClosed or animStageFinished then
                        return
                    end
                    finishThreeCityAnimStage()
                end})
            GUI:setContentSize(bg, cogin.w, cogin.h)
            GUI:setAnchorPoint(bg, 0.5, 0.5)
            GUI:setTouchEnabled(x_bjt, false)
            animStageFinished = false
            updateSkipProgress(0)
            setSkipPanelVisible(true)
        end)
    else
        local x_bjt = GUI:Image_Create(parent, "x_bjt", cogin.w / 2, cogin.h / 2, "res/custom/three_city/zerq/xx_bg3.png")
        GUI:setAnchorPoint(x_bjt, 0.5, 0.5)
        GUI:setContentSize(x_bjt, cogin.w, cogin.h)
        GUI:setTouchEnabled(x_bjt, true)
        GUI:addOnClickEvent(x_bjt, function(widget)
            enterThreeCityAfterIntro()
            closeIntro(parent)
        end)
        local wz = GUI:Frames_Create(x_bjt, "wz", cogin.w/2,  cogin.h/2 -300, "res/custom/three_city/zerq/eff/eff_", ".png", 1, 30,
            { speed = 100, count = 30, loop = -1})
        GUI:setAnchorPoint(wz, 0.5, 0.5)
    end
    skipPanel = GUI:Image_Create(parent, "three_city_long_skip_panel", cogin.w - 126, 58, "res/wy/public/tycccc.png")
    GUI:setAnchorPoint(skipPanel, 0.5, 0.5)
    GUI:setContentSize(skipPanel, 176, 48)
    GUI:setLocalZOrder(skipPanel, 998)
    local skipLabel = GUI:Text_Create(skipPanel, "three_city_long_skip_label", 88, 33, 19, "#F5E1B2", "长按此处跳过")
    GUI:setAnchorPoint(skipLabel, 0.5, 0.5)
    GUI:Text_enableOutline(skipLabel, "#120805", 2)
    GUI:Text_setFontName(skipLabel, "fonts/502.ttf")
    local skipBarBg = GUI:Image_Create(skipPanel, "three_city_long_skip_bar_bg", 88, 14, "res/custom/fairyFate/1/progress_bg.png")
    GUI:setAnchorPoint(skipBarBg, 0.5, 0.5)
    GUI:setContentSize(skipBarBg, 146, 10)
    skipBar = GUI:LoadingBar_Create(skipPanel, "three_city_long_skip_bar", 88, 14, "res/custom/fairyFate/1/progress_fill.png", 0)
    GUI:setAnchorPoint(skipBar, 0.5, 0.5)
    GUI:setContentSize(skipBar, 146, 10)
    GUI:LoadingBar_setPercent(skipBar, 0)
    skipPercentText = GUI:Text_Create(skipPanel, "three_city_long_skip_percent", 88, 14, 13, "#FFFFFF", "0%")
    GUI:setAnchorPoint(skipPercentText, 0.5, 0.5)
    GUI:Text_enableOutline(skipPercentText, "#120805", 1)
    GUI:Text_setFontName(skipPercentText, "fonts/502.ttf")

    skipTouch = GUI:Layout_Create(parent, "three_city_long_skip_touch", cogin.w - 214, 30, 176, 48, false)
    GUI:setTouchEnabled(skipTouch, true)
    GUI:setLocalZOrder(skipTouch, 999)
    GUI:addOnTouchEvent(skipTouch, function(sender, touchType)
        if touchType == SLDefine.TouchEventType.began then
            startSkipHold()
        elseif touchType == SLDefine.TouchEventType.ended or touchType == SLDefine.TouchEventType.canceled then
            stopSkipHold(true)
        end
    end)
    setSkipPanelVisible(false)
end
_G.NPC_UI_HELPER = UIHelper
return UIHelper
