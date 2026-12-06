local npc = {}
local NPC_ID = 611
local NPC_INDEX = 611
local TASK_ID = 21
local TASK_KEY = "npc_" .. NPC_ID
local TASK_ATTR = "打怪切割+888"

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
    local label = GUI:Text_Create(parent, name, x, y, size or 20, color or "#F4E7B5", value)
    GUI:Text_setFontName(label, "fonts/502.ttf")
    GUI:Text_enableOutline(label, "#110B05", 2)
    GUI:setAnchorPoint(label, 0.5, 0.5)
    return label
end

local function draw()
    local cfg = teshudata[TASK_KEY]
    if not cfg or not npc.window then return end

    local node = npc.window.node
    GUI:removeAllChildren(node)
    createLabel(node, "itme——wz", 390 - 210 + 12, 420 - 197, "提交物品:", 30)
    -- createLabel(node, "requirement", 390, 360, cfg.desc, 21, "#FFFFFF")
    GUI:Image_Create(node, "title", 390 - 150, 420, "res/wy/public/npc611/title.png")
    GUI:Image_Create(node, "p1", 0, 340, "res/wy/public/npc611/p1.png")
    GUI:Image_Create(node, "p2", 390, 300, "res/wy/public/npc611/p2.png")
    -- GUI:Image_Create(node, "lbl_plot", 100, 300, "res/wy/public/npc_part/lbl_plot.png")
    GUI:Image_Create(node, "lbl_req", 100, 200 + 50, "res/wy/public/npc_part/lbl_req.png")
    GUI:Image_Create(node, "lbl_rwd", 100, 100 + 50, "res/wy/public/npc_part/lbl_rwd.png")

    local data = npc.data or {}
    data.jq_data = type(data.jq_data) == "table" and data.jq_data or {}
    data.sg_data = type(data.sg_data) == "table" and data.sg_data or {}
    local status = tonumber(data.jq_data[TASK_KEY]) or 0
    if cfg.num then
        local count = tonumber(data.sg_data[TASK_KEY]) or 0
        createLabel(node, "progress", 390, 318,
            "击杀进度：" .. math.min(count, cfg.num) .. "/" .. cfg.num)
    elseif cfg.cost then
        local cost = checkItemNumByTable_img_kuang(cfg.cost, nil, GUI:Node_Create(node, "cost", 0, 0))
        GUI:setPosition(cost, 330 - 90, 200)
    end

    -- createLabel(node, "attributes", 390, 242, TASK_ATTR, 21, "#00FF66")
    -- createLabel(node, "rewards_title", 390, 200, "完成奖励", 19)
    local rewards = ItemNumByTable_img_new(getRewards(cfg), nil, GUI:Node_Create(node, "rewards", 0, 0))
    GUI:setPosition(rewards, 330 - 186, 128 - 37)

    if status >= 2 then
        local done = GUI:Image_Create(node, "completed", 390 + 158, 74 + 32, "res/wy/public/7_1.png")
        GUI:setAnchorPoint(done, 0.5, 0.5)
        return
    end

    local action = status == 0 and cfg.num and 1 or 2
    local button = GUI:Button_Create(node, "submit", 390 + 158, 74 + 32,
        action == 1 and "res/custom/all_story_mission/2/btn_take.png"
            or "res/custom/all_story_mission/2/btn_give.png")
    GUI:setAnchorPoint(button, 0.5, 0.5)
    GUI:addOnClickEvent(button, function()
        SL:SendLuaNetMsg(100, NPC_INDEX, action, 0, "")
    end)
    -- NPC_UI_HELPER.tryStartMainlineUpgradeGuide(npc, button, node, NPC_INDEX, "mainline2_story", {
    --     taskMap = {[NPC_INDEX] = TASK_ID},
    --     keyPrefix = "mainline2_story_" .. NPC_INDEX,
    --     dir = 5,
    --     desc = action == 1 and "领取任务" or "提交任务",
    -- })
end

function npc.main(npcid, p2, p3, msgData)
    NPC_INDEX = tonumber(npcid) or NPC_INDEX
    if tonumber(p2) == 0 then
        npc.data = SL:JsonDecode(msgData, false) or {}
        npc.data.jq_data = type(npc.data.jq_data) == "table" and npc.data.jq_data or {}
        npc.data.sg_data = type(npc.data.sg_data) == "table" and npc.data.sg_data or {}
        npc.window = NPC_UI_HELPER.ensureWindow(npc.window, NPC_INDEX, {
            background = {skin = "res/wy/public/npc611/bg_scene.png"},
        })
    elseif tonumber(p2) == 1 and npc.data then
        npc.data.jq_data = npc.data.jq_data or {}
        npc.data.jq_data[TASK_KEY] = tonumber(p3) or 0
    end
    draw()
end

return npc
