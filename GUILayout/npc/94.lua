local npc = {}

local RES = "res/wy/public/npc94/"
local CX = 580

local WINDOW_OPTS = {
    windowName = "npc_94",
    background = {skin = RES .. "bg.png"},
    closeButton = {x = 500 + 142, y = 300 + 80, skin = "res/wy/public/close_red_big.png"},
    titleText = "灵根使者",
}

local function createText(parent, name, x, y, size, color, value)
    local label = GUI:Text_Create(parent, name, x, y, size, color, tostring(value or ""))
    GUI:setAnchorPoint(label, 0.5, 0.5)
    GUI:Text_setFontName(label, "fonts/502.ttf")
    GUI:Text_enableOutline(label, "#0E1210", 2)
    return label
end

local function createPic(parent, name, x, y, file)
    local img = GUI:Image_Create(parent, name, x, y, RES .. file)
    GUI:setAnchorPoint(img, 0.5, 0.5)
    return img
end

local function render()
    if not npc.node or tolua.isnull(npc.node) then
        return
    end
    GUI:removeAllChildren(npc.node)
    local data = npc.data or {}
    local repaired = tonumber(data.repaired or 0) == 1

    createPic(npc.node, "title", CX, 294, "title.png")
    createPic(npc.node, "line1", CX, 228, "t1.png")
    createPic(npc.node, "line2", CX, 194, "t2.png")
    createPic(npc.node, "line3", CX, 163, "t3.png")

    GUI:Image_Create(npc.node, "lbl_req", 100, 200 + 80, "res/wy/public/npc_part/lbl_req.png")
    GUI:Image_Create(npc.node, "lbl_rwd", 100, 100 + 50, "res/wy/public/npc_part/lbl_rwd.png")

    local cost = checkItemNumByTable_img_kuang({{"灵根核心[破碎]", 1},{"灵根之心", 1},{"金币", 100000}}, nil, GUI:Node_Create(npc.node, "cost", 0, 0))
    GUI:setPosition(cost, 330 - 90 - 121, 220)
    local rewards = ItemNumByTable_img_new({{"灵根核心[完整]", 1}}, nil, GUI:Node_Create(npc.node, "rewards", 0, 0))
    GUI:setPosition(rewards, 330 - 186, 128 - 37)

    -- createText(npc.node, "broken_count", CX - 100, 128, 17, "#FFFFFF",
    --     "灵根核心[破碎] × " .. tostring(data.broken_count or 0))
    -- createText(npc.node, "heart_count", CX + 100, 128, 17, "#FFFFFF",
    --     "灵根之心 × " .. tostring(data.heart_count or 0))

    if repaired then
        createPic(npc.node, "done", CX, 77, "done.png")
    else
        local button = GUI:Button_Create(npc.node, "repair", CX, 77, RES .. "btn.png")
        GUI:setAnchorPoint(button, 0.5, 0.5)
        GUI:Button_setTitleText(button, "")
        GUI:addOnClickEvent(button, function()
            SL:SendLuaNetMsg(100, npc.currentNpcid or 94, 1, 0, "")
        end)
        local label = GUI:Image_Create(button, "label", 100, 43, RES .. "btn_label.png")
        GUI:setAnchorPoint(label, 0.5, 0.5)
    end
end

function npc.main(npcid, p2, p3, msgData)
    npc.currentNpcid = tonumber(npcid) or 94
    if p2 == 0 then
        npc.data = SL:JsonDecode(msgData, false) or {}
        npc._window = NPC_UI_HELPER.ensureWindow(npc._window, npc.currentNpcid, WINDOW_OPTS)
        npc.bg = npc._window.bg
        npc.node = npc._window.node
        render()
    elseif p2 == 1 then
        npc.data = SL:JsonDecode(msgData, false) or npc.data or {}
        if npc.node and not tolua.isnull(npc.node) then
            render()
        end
    end
end

return npc
