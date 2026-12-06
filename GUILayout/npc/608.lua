local npc = {}
local NPC_ID = 608
local NPC_INDEX = 608
local TASK_ID = 23
local TASK_KEY = "npc_" .. NPC_ID
local TASK_ATTR = "打怪切割+1000"

local function getRewards(cfg)
    local rewards = {}
    for _, item in ipairs(cfg and cfg.rwjl or {}) do
        rewards[#rewards + 1] = {item[1], item[2]}
    end
    if cfg and cfg.ch then
        rewards[#rewards + 1] = {cfg.ch .. "[称号]", 1}
    end
    return rewards
end

local function createLabel(parent, name, x, y, value, size, color)
    local node = GUI:Text_Create(parent, name, x, y, size or 20, color or "#F4E7B5", value)
    GUI:Text_setFontName(node, "fonts/502.ttf")
    GUI:Text_enableOutline(node, "#110B05", 2)
    GUI:setAnchorPoint(node, 0.5, 0.5)
    return node
end

local function draw()
    local cfg = teshudata[TASK_KEY]
    if not cfg or not npc.window then return end
    local node = npc.window.node
    GUI:removeAllChildren(node)
    createLabel(node, "itme——wz", 390 - 210 + 12 - 22, 420 - 197 - 73, "提交物品:", 30)
    -- createLabel(node, "title", 390, 420, cfg.name, 27)
    -- createLabel(node, "requirement", 390, 360, cfg.desc, 21, "#FFFFFF")
    local data = npc.data or {}
    data.jq_data = type(data.jq_data) == "table" and data.jq_data or {}
    data.sg_data = type(data.sg_data) == "table" and data.sg_data or {}
    local status = tonumber(data.jq_data[TASK_KEY]) or 0
    if cfg.num then
        local count = tonumber(data.sg_data[TASK_KEY]) or 0
        createLabel(node, "progress", 390, 318, "击杀进度：" .. math.min(count, cfg.num) .. "/" .. cfg.num)
    elseif cfg.cost then
        local cost = checkItemNumByTable_img_kuang(cfg.cost, nil, GUI:Node_Create(node, "cost", 0, 0))
        GUI:setPosition(cost, 330 - 167 + 60, 300 - 171)
    end
    -- createLabel(node, "attributes", 390, 242, TASK_ATTR, 21, "#00FF66")
    -- createLabel(node, "rewards_title", 390, 200, "完成奖励", 19)
    local items = ItemNumByTable_img_new(getRewards(cfg), nil, GUI:Node_Create(node, "rewards", 0, 0))
    GUI:setPosition(items, 330 + 226, 128 + 80)
    if status >= 2 then
        local done = GUI:Image_Create(node, "completed", 390, 74, "res/wy/public/7_1.png")
        GUI:setAnchorPoint(done, 0.5, 0.5)
        return
    end
    local action = status == 0 and cfg.num and 1 or 2
    local btn = GUI:Button_Create(node, "submit", 390, 74,
        action == 1 and "res/custom/all_story_mission/2/btn_take.png" or "res/custom/all_story_mission/2/btn_give.png")
    GUI:setAnchorPoint(btn, 0.5, 0.5)
    GUI:addOnClickEvent(btn, function()
        SL:SendLuaNetMsg(100, NPC_INDEX, action, 0, "")
    end)
    NPC_UI_HELPER.tryStartMainlineUpgradeGuide(npc, btn, node, NPC_INDEX, "mainline2_story", {
        taskMap = {[NPC_INDEX] = TASK_ID},
        keyPrefix = "mainline2_story_" .. NPC_INDEX,
        dir = 5,
        desc = action == 1 and "领取任务" or "提交任务",
    })
end

function npc.main(npcid, p2, p3, msgData)
    NPC_INDEX = tonumber(npcid) or NPC_INDEX
    if tonumber(p2) == 0 then
        npc.data = SL:JsonDecode(msgData, false) or {}
        npc.data.jq_data = type(npc.data.jq_data) == "table" and npc.data.jq_data or {}
        npc.data.sg_data = type(npc.data.sg_data) == "table" and npc.data.sg_data or {}
        npc.window = NPC_UI_HELPER.ensureWindow(npc.window, NPC_INDEX, {
            background = {skin = "res/custom/all_story_mission/2/608_bg.png"},
        })
    elseif tonumber(p2) == 1 and npc.data then
        npc.data.jq_data = npc.data.jq_data or {}
        npc.data.jq_data[TASK_KEY] = tonumber(p3) or 0
    end
    draw()
end

return npc
