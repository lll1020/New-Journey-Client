local npc = {}

npc._config = teshudata["npc_14"]



local WINDOW_OPTS = {
    background = {skin = "res/custom/one_city/14_bg.png"},
    closeButton = {x = 920, y = 460},

}


function npc.main(npcid, p2, p3, msgData)


    local function ensureWindow(npcid)
    local opts = {}
    for k, v in pairs(WINDOW_OPTS) do
        opts[k] = v
    end
    opts.titleText = NPC_UI_HELPER.formatNpcTitle(npcid, npc._config)
    opts.subTitle = npc._config and npc._config.title
    npc._window = NPC_UI_HELPER.ensureWindow(npc._window, npcid, opts)
    npc.bg = npc._window.bg
    npc.node = npc._window.node
    return npc.node
end

    local function updateRowMaxState(row, idx, cfg)
        if (tonumber(npc.data.dj_data[tostring(idx)]) or 0) < cfg.max_level then
            return false
        end
        local button = GUI:getChildByName(row, "Button")
        if button then
            button._clicking = false
            GUI:unSchedule(button)
            GUI:removeFromParent(button)
        end
        if not GUI:getChildByName(row, "tip_max") then
            local tip = GUI:Text_Create(row, "tip_max", 106, 50, 30, "#FF0000", "已满级")
            GUI:Text_setFontName(tip, "fonts/500.ttf")
            GUI:setAnchorPoint(tip, 0.5, 0.5)
        end
        return true
    end

    local function updateAllDrinkState(node)
        local isAllMax = true
        for idx, cfg in ipairs(npc._config.config) do
            if (tonumber(npc.data.dj_data[tostring(idx)]) or 0) < cfg.max_level then
                isAllMax = false
                break
            end
        end
        local button = GUI:getChildByName(node, "Button")
        if isAllMax then
            if button then
                GUI:removeFromParent(button)
            end
            GUI:removeChildByName(node, "all_max")
            if not GUI:getChildByName(node, "all_max_icon") then
                local icon = GUI:Image_Create(node, "all_max_icon", 310 + 557 - 60, 40, "res/wy/public/6_1.png")
                GUI:setAnchorPoint(icon, 0.5, 0.5)
            end
        elseif not button then
            GUI:removeChildByName(node, "all_max")
            GUI:removeChildByName(node, "all_max_icon")
            button = GUI:Button_Create(node, "Button", 310 + 557 - 60, 40, 'res/custom/one_city/btn_4.png')
            GUI:setAnchorPoint(button, 0.5, 0.5)
            GUI:addOnClickEvent(button, function()
                SL:SendLuaNetMsg(100, npcid, 2, 0, "")
            end)
        end
    end

    local function UI_updata(node) --界面渲染
        if not node then
            return
        end

        GUI:removeAllChildren(node)

        local cllist = GUI:ListView_Create(node, "cllist", 280, 70,645, 380, 2)
        GUI:ListView_setItemsMargin(cllist, 3)
        for v,k in ipairs(npc._config.config) do
            local l = GUI:Image_Create(cllist, "img_bj_l_"..v, 0, 0, 'res/custom/one_city/14_itme_'..v..'.png')
           
            GUI:setAnchorPoint(GUI:RichText_Create(l, "text_attr", 106, 160,
                            "<font color='#EF6B00' size='20' >"..k.attr_desc.." + "..(v == 5 and (k.ratio/100 .. "%") or k.ratio).."</font>"
            , 500, 30, "#f7f7de", 3,nil,nil,{outlineSize = 2,outlineColor = SL:ConvertColorFromHexString("#100808")})
            , 0.5, 0.5)
            
            GUI:setAnchorPoint(GUI:RichText_Create(l, "text_cs", 106, 20 + 68,
                            SetCompletionProgress((npc.data.dj_data[""..v] or 0), k.max_level)
            , 500, 30, "#f7f7de", 3,nil,nil,{outlineSize = 2,outlineColor = SL:ConvertColorFromHexString("#100808")})
            , 0.5, 0.5)

            local itemShow = GUI:ItemShow_Create(l, "item", 106, 270, { index = SL:GetMetaValue("ITEM_INDEX_BY_NAME",k.cost[1][1]), look = true, bgVisible = false })
            itemShow:setAnchorPoint(cc.p(0.5, 0.5))

            if not updateRowMaxState(l, v, k) then
                local Button= GUI:Button_Create(l, "Button", 106, 40, 'res/custom/one_city/btn_2.png')
                GUI:setAnchorPoint(Button, 0.5, 0.5)
                GUI:addOnTouchEvent(Button, function(sender, type)
                    -- 触发控件（sender）：控件本身
                    -- 事件类型（type）：触摸阶段 0-3
                    if type == SLDefine.TouchEventType.began then           -- 0 触摸开始
                        if not sender._clicking then
                            sender._clicking = true
                            SL:scheduleOnce(sender, function()
                                GUI:schedule(Button, function()
                                    if sender._clicking then
                                        SL:SendLuaNetMsg(100, npcid, 1, 0, '{"idx":'..v..'}')
                                    else
                                        GUI:unSchedule(Button)
                                    end
                                end,0.1)
                            end, 0.5)
                        end
                    elseif type == SLDefine.TouchEventType.moved then       -- 1 触摸移动


                    elseif type == SLDefine.TouchEventType.ended or type == SLDefine.TouchEventType.canceled then       -- 2 触摸结束 3 触摸取消
                        if sender._clicking then
                            sender._clicking = false
                            SL:SendLuaNetMsg(100, npcid, 1, 0, '{"idx":'..v..'}')
                        end
                    end
                end)

            end

            
        end

        local EquipShow_16 = GUI:EquipShow_Create(
            node
        , "EquipShow_16", 180, 90, 16, false, {look = true, movable = false, bgVisible = false, doubleTakeOff = false})
        GUI:EquipShow_setAutoUpdate(EquipShow_16)
        GUI:setAnchorPoint(EquipShow_16, 0.5, 0.5)


        updateAllDrinkState(node)



        local kuang = GUI:Image_Create(node, "kuang2", 720 - 130, 10, "res/wy/public/58_58_kuang.png")
        UiTools.showItemData(kuang, SL:GetMetaValue("ITEM_DATA",SL:GetMetaValue("ITEM_INDEX_BY_NAME",npc._config.title.."[称号]")))
    end


    if p2 == 0 then--界面
        npc.data = SL:JsonDecode(msgData,false)
        ensureWindow(npcid)
        UI_updata(npc.node)
    elseif p2 == 1 then
        local previous = npc.data and npc.data.dj_data or {}
        npc.data = SL:JsonDecode(msgData,false)
        local cllist = GUI:ui_delegate(npc.node).cllist
        for idx, cfg in ipairs(npc._config.config) do
            if previous[tostring(idx)] ~= npc.data.dj_data[tostring(idx)] then
                local row = GUI:ui_delegate(cllist)["img_bj_l_"..idx]
                GUI:removeChildByName(row, "text_cs")
                local progress = GUI:RichText_Create(row, "text_cs", 106, 20 + 68,
                    SetCompletionProgress((npc.data.dj_data[tostring(idx)] or 0), cfg.max_level),
                    500, 30, "#f7f7de", 3, nil, nil,
                    {outlineSize = 2, outlineColor = SL:ConvertColorFromHexString("#100808")})
                GUI:setAnchorPoint(progress, 0.5, 0.5)
            end
            updateRowMaxState(GUI:ui_delegate(cllist)["img_bj_l_"..idx], idx, cfg)
        end
        updateAllDrinkState(npc.node)

    end
end

return npc
