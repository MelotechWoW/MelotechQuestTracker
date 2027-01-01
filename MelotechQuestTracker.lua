local name, ns = ...
ns.version = C_AddOns.GetAddOnMetadata(name, "Version")

local loader = CreateFrame("Frame")
local tracker, db
local rows = {}

-- Keep the native font and title width.
-- A second pass adds weight without resizing the block or its buttons.
local function style(block)
    local text = block.HeaderText
    if not text or not block.id then return end
    local current = text:GetText()
    if not current or current == "" then return end
    local state = rows[text]
    local font,size,flags = text:GetFont()
    local spacing = text:GetSpacing()
    local h,v = text:GetJustifyH(),text:GetJustifyV()
    if state and state.applied and (current==state.applied or current==state.original)
        and state.id==block.id and state.colors==db.useTitleColors
        and state.font==font and state.size==size and state.flags==flags
        and state.spacing==spacing and state.h==h and state.v==v then
        if current~=state.applied then text:SetText(state.applied) end
        return state
    end
    local raw = state and current == state.applied and state.original or current
    local plain = raw:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]+:", ""):gsub("|r", "")
    local level, title = plain:match("^(%[%d+[^%]]*%])%s*(.+)$")
    if not level then return end
    local color = raw:match("|c%x%x%x%x%x%x%x%x") or raw:match("|cn[^:]+:")
    if not color then
        local c = GetQuestDifficultyColor(tonumber(level:match("%d+")))
        color = ("|cff%02x%02x%02x"):format(math.floor(c.r*255+.5),math.floor(c.g*255+.5),math.floor(c.b*255+.5))
    end
    -- Lift only the red difficulty tier against dark or translucent backgrounds.
    if color:lower():match("^|cffff[01]%x[01]%x$") or color=="|cnRED_FONT_COLOR:" then
        color="|cffd53838"
    end
    local tint = "|cffffffff"
    if db.useTitleColors then
        local base,tag = title:match("^(.+)%s+%(([^()]+)%)%s*$")
        if tag and (tag=="Dungeon" or tag==DUNGEON) then
            title,tint = base,"|cffa6deff"
        elseif tag and (tag=="Elite" or tag==ELITE) then
            title,tint = base,"|cffffdf55"
        end
    end
    if not state then
        local layer = block:CreateFontString(nil,"OVERLAY")
        layer:SetPoint("TOPLEFT",text,"TOPLEFT",.55,0)
        layer:SetPoint("BOTTOMRIGHT",text,"BOTTOMRIGHT",.55,0)
        layer:SetMaxLines(2)
        layer:SetTextColor(1,1,1)
        state = {layer=layer}
        rows[text] = state
    end
    -- Apply leading to both passes before WoW measures a wrapped title.
    if spacing~=state.spacing then state.nativeSpacing=spacing end
    local leading = math.max(state.nativeSpacing,math.floor(size*.22+.5))
    if spacing~=leading then text:SetSpacing(leading) end
    local layer = state.layer
    layer:SetFont(font,size,flags)
    layer:SetJustifyH(h)
    layer:SetJustifyV(v)
    layer:SetSpacing(leading)
    layer:Show()
    local applied = color..level.."|r "..tint..title.."|r"
    layer:SetText(applied)
    state.id,state.colors = block.id,db.useTitleColors
    state.font,state.size,state.flags = font,size,flags
    state.spacing,state.h,state.v = leading,h,v
    state.original, state.applied = raw, applied
    if current ~= applied then text:SetText(applied) end
    return state
end

-- WoW anchors each pooled block before SetStringText calls SetText then
-- GetHeight. Finish formatting inside that window, including on first use.
local watched = {}
local function watchTitle(_,block)
    local text = block.HeaderText
    if not db.enabled or not text or watched[text] then return end
    watched[text] = true
    hooksecurefunc(text,"SetText",function(_,value)
        if not db.enabled or not value or value=="" then return end
        local state = rows[text]
        if state and (state.restoring or value==state.applied) then return end
        style(block)
    end)
end

-- Keep the native hover highlight, outer glow and hit area at full size.
local markerParts = {"Display","NormalTexture","PushedTexture"}
local markers = {}
-- Move the complete marker one UI unit down from WoW's title anchor.
local function alignMarker(button, text, restore)
    if button:GetNumPoints() ~= 1 then return end
    local point, relative, edge, x, y = button:GetPoint(1)
    if point=="TOPRIGHT" and relative==text and edge=="TOPLEFT" and y==(restore and 4 or 5) then
        button:SetPoint(point, relative, edge, x, restore and 5 or 4)
        return true
    end
end

local function activeRow(block)
    local button = block.poiButton
    if button then
        if alignMarker(button, block.HeaderText) then
            markers[button] = {text=block.HeaderText}
        end
        if markers[button] then markers[button].used = true end
        for _,key in ipairs(markerParts) do
            local part = button[key]
            if part then
                local scale = part:GetScale()
                local saved = markers[part]
                if not saved then
                    saved = {original=scale}
                    markers[part] = saved
                end
                if scale==saved.original then
                    part:SetScale(scale * .75)
                    saved.applied = part:GetScale()
                end
                saved.used = true
            end
        end
    end
    local state = style(block)
    if state then state.used = true end
end

local function refresh()
    if ns.IsEnabled() then tracker:EnumerateActiveBlocks(activeRow) end
    for part,saved in pairs(markers) do
        if saved.used then
            saved.used = nil
        else
            if saved.text then
                alignMarker(part, saved.text, true)
            elseif part:GetScale()==saved.applied then
                part:SetScale(saved.original)
            end
            markers[part] = nil
        end
    end
    for text,state in pairs(rows) do
        if state.used then
            state.used = nil
        elseif state.applied then
            if text:GetSpacing()==state.spacing then text:SetSpacing(state.nativeSpacing) end
            state.spacing=nil
            state.layer:Hide()
            if text:GetText()==state.applied then
                state.restoring=true
                text:SetText(state.original)
                state.restoring=nil
            end
            state.original,state.applied=nil,nil
        end
    end
end

-- Preserve Blizzard's bottom anchor, opacity and gamepad footer attachment.
local offsets = { TOPLEFT=-19, TOPRIGHT=14 }
local original = {}
local border
local strip,scroll,divider,originalAlpha,labelX,labelY
local function updateHeading(header)
    local art = header and header.Background
    if not art then return end
    local label = header.Text
    if not db.enabled then
        if not strip then return end
        strip:Hide()
        scroll:Hide()
        divider:Hide()
        if originalAlpha and art:GetAlpha()==0 then art:SetAlpha(originalAlpha) end
        if labelX then
            local _,_,_,x,y=label:GetPoint(1)
            if x==offsets.TOPLEFT+10 and y==-1 then label:SetPoint("LEFT",header,"LEFT",labelX,labelY) end
        end
        originalAlpha,labelX,labelY=nil,nil,nil
        return
    end
    if not strip then
        -- Use the native image between the rods. Stretch only the plain left
        -- portion, keeping the right scrollwork at a constant width.
        local atlas = art:GetAtlas()
        local info = atlas and C_Texture.GetAtlasInfo(atlas)
        local l,t,_,b,r=art:GetTexCoord()
        if info then
            l,r,t,b=info.leftTexCoord,info.rightTexCoord,info.topTexCoord,info.bottomTexCoord
        end
        local file = art:GetTexture() or (info and info.file)
        if not file or art:GetHeight()<=0 then return end
        local mid,dy=(t+b)/2,(b-t)*11/art:GetHeight()
        local function slice(a,z)
            local part=header:CreateTexture(nil,"BACKGROUND",nil,-1)
            part:SetTexture(file)
            part:SetTexCoord(l+(r-l)*a,l+(r-l)*z,mid-dy,mid+dy)
            return part
        end
        scroll=slice(.56,.95)
        scroll:SetWidth(art:GetWidth()*.39)
        scroll:SetPoint("TOPRIGHT",header,"TOPRIGHT",offsets.TOPRIGHT-2,-2)
        scroll:SetPoint("BOTTOMRIGHT",header,"BOTTOMRIGHT",offsets.TOPRIGHT-2,0)
        strip=slice(.05,.56)
        strip:SetPoint("TOPLEFT",header,"TOPLEFT",offsets.TOPLEFT+2,-2)
        strip:SetPoint("BOTTOMRIGHT",scroll,"BOTTOMLEFT")
        divider=header:CreateTexture(nil,"BACKGROUND")
        divider:SetColorTexture(.55,.48,.36,.55)
        divider:SetHeight(1)
        divider:SetPoint("BOTTOMLEFT",strip,"BOTTOMLEFT")
        divider:SetPoint("BOTTOMRIGHT",scroll,"BOTTOMRIGHT")
    end
    local point,parent,edge,x,y=label:GetPoint(1)
    if not labelX and point=="LEFT" and parent==header and edge=="LEFT" then
        labelX,labelY=x,y
        label:SetPoint("LEFT",header,"LEFT",offsets.TOPLEFT+10,-1)
    end
    originalAlpha=originalAlpha or art:GetAlpha()
    art:SetAlpha(0)
    strip:Show()
    scroll:Show()
    divider:Show()
end

-- WoW draws the blue selection rim three units outside its anchors.
-- Keep both points on the tracker itself and preserve its full edit height.
local selectionAdjusted=false
local function alignSelection(panel)
    local box=panel.Selection
    if not box or InCombatLockdown() or (not db.enabled and not selectionAdjusted) then return end
    if box:GetNumPoints()~=2 then return end
    local a,parent,edge,x,y=box:GetPoint(1)
    local b,other,corner,r,bottom=box:GetPoint(2)
    if a~="TOPLEFT" or b~="BOTTOMRIGHT" or parent~=panel or other~=panel
        or edge~=a or corner~=b or bottom~=0 then return end
    local rim=3
    local left,right=offsets.TOPLEFT+rim,offsets.TOPRIGHT-rim
    if db.enabled and x==-30 and y==0 and r==0 then
        box:SetPoint(a,panel,a,left,-rim)
        box:SetPoint(b,panel,b,right,0)
        selectionAdjusted=true
    elseif not db.enabled and x==left and y==-rim and r==right then
        box:SetPoint(a,panel,a,-30,0)
        box:SetPoint(b,panel,b,0,0)
        selectionAdjusted=false
    end
end

local function updateBackground()
    local panel = ObjectiveTrackerFrame
    local art = panel and panel.NineSlice
    if not art then return end
    if InCombatLockdown() then
        loader:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    alignSelection(panel)
    updateHeading(panel.Header)
    for i=1,art:GetNumPoints() do
        local point,relative,edge,x,y = art:GetPoint(i)
        local offset = offsets[point]
        if offset and relative==panel and edge==point then
            if db.enabled and x~=offset then
                original[point] = x
                art:SetPoint(point,relative,edge,offset,y)
            elseif not db.enabled and original[point] and x==offset then
                art:SetPoint(point,relative,edge,original[point],y)
            end
        end
    end
    -- Inherit the native background's visibility, dimensions and opacity.
    if db.enabled then
        if not border then
            border = CreateFrame("Frame",nil,art,"BackdropTemplate")
            border:SetAllPoints(art)
            border:SetBackdrop({edgeFile=[[Interface\Tooltips\UI-Tooltip-Border]],edgeSize=9})
            border:SetBackdropBorderColor(.55,.48,.36,1)
        end
        border:Show()
    else
        if border then border:Hide() end
        original = {}
    end
end

-- The native container, modules and header artwork have independent widths.
-- Keep their original differences and leave every row anchored by WoW.
local widths = {}
local function resize(region,delta)
    if not region then return end
    local current = region:GetWidth()
    if current<=0 then return end
    local state = widths[region] or {base=current}
    widths[region] = state
    local target = state.base+delta
    if current~=target then region:SetWidth(target) end
    state.applied = region:GetWidth()
end

local function resizeSection(section,delta)
    resize(section,delta)
    local header = section.Header
    if header then
        resize(header,delta)
        -- About 10/11 of the header texture is visible between the gold tips.
        -- Scale the width change only, preserving the native side margins.
        if section~=ObjectiveTrackerFrame then resize(header.Background,delta*1.1) end
        resize(header.Text,delta)
    end
end

local function updateWidth()
    local panel = ObjectiveTrackerFrame
    if not panel or not panel.modules then return end
    local delta = db.enabled and db.width-260 or 0
    if delta==0 and not widths[panel] then return end
    if InCombatLockdown() then
        loader:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    if delta==0 then
        for region,state in pairs(widths) do
            if region:GetWidth()==state.applied then region:SetWidth(state.base) end
        end
        widths={}
    else
        resizeSection(panel,delta)
    end
    for _,module in ipairs(panel.modules) do
        if delta~=0 then resizeSection(module,delta) end
        module:MarkDirty()
    end
end

-- The native search predicate is private. Filter the rows it produced just
-- before WoW's vertical layout, leaving search, tracking and map pins alone.
local readyOnly, filterHooked, emptyLabel, readyButton
local suppressed = {}
local function hideEntry(frame)
    if frame and frame:IsShown() then
        suppressed[frame] = true
        frame:Hide()
    end
end

local function filterLog(log)
    -- A native rebuild has already recycled the previous pool entries.
    wipe(suppressed)
    if emptyLabel then emptyLabel:Hide() end
    if not readyOnly then return end
    local hidden, headers = {}, {}
    local any = false
    for row in log.titleFramePool:EnumerateActive() do
        local id = row.questID
        if C_QuestLog.ReadyForTurnIn(id) then
            any = true
            local header = row.info.header
            if header then headers[header.questLogIndex] = true end
        else
            hidden[id] = true
            hideEntry(row)
            hideEntry(log.Contents:FindButtonByQuestID(id))
        end
    end
    for line in log.objectiveFramePool:EnumerateActive() do
        if hidden[line.questID] then hideEntry(line) end
    end
    -- Collapsed groups have no rows. Keep them expandable if they match.
    for group in log.headerFramePool:EnumerateActive() do
        local index = group.questLogIndex
        local info = C_QuestLog.GetInfo(index)
        if info and info.isCollapsed then
            for i=index+1,C_QuestLog.GetNumQuestLogEntries() do
                local quest = C_QuestLog.GetInfo(i)
                if not quest or quest.isHeader then break end
                if not quest.isHidden and not quest.isTask and C_QuestLog.ReadyForTurnIn(quest.questID) then
                    headers[index],any = true,true
                    break
                end
            end
        end
        if not headers[index] then hideEntry(group) end
    end
    if not any then
        if not emptyLabel then
            emptyLabel = log:CreateFontString(nil,"OVERLAY","GameFontHighlight")
            emptyLabel:SetPoint("TOP",log,"TOP",0,-24)
            emptyLabel:SetText("No matching quests ready for turn-in.")
        end
        emptyLabel:Show()
    end
end

-- Reuse the current rows. Rebuilding the quest log here would run Blizzard's
-- pooled button and gamepad setup from the addon.
local function setReady(value)
    readyOnly = value
    if readyButton then
        readyButton.circle:SetAtlas(value and "UI-QuestPoi-QuestNumber-SuperTracked" or "UI-QuestPoi-QuestNumber",true)
        readyButton.glow:SetShown(value)
    end
    if value then
        filterLog(QuestScrollFrame)
    else
        for frame in pairs(suppressed) do frame:Show() end
        wipe(suppressed)
        if emptyLabel then emptyLabel:Hide() end
    end
    QuestScrollFrame.Contents:Layout()
    QuestScrollFrame:SetVerticalScroll(0)
end

function ns.SetReadyOnly(value)
    if not db.enabled or type(value)~="boolean" or value==(readyOnly==true) then return end
    if not QuestScrollFrame then return end
    if not filterHooked then
        hooksecurefunc(QuestScrollFrame,"UpdateBackground",filterLog)
        filterHooked = true
    end
    setReady(value)
end

-- Use the free space before the right-aligned quest count. No menu changes.
local function updateReadyButton()
    if not readyButton and db.enabled and QuestLogCount then
        local button = CreateFrame("Button",nil,QuestLogCount)
        button:SetSize(20,20)
        button:SetPoint("LEFT",QuestLogCount,"LEFT",-2,0)
        local function artwork(layer,atlas)
            local texture = button:CreateTexture(nil,layer)
            texture:SetAtlas(atlas,true)
            texture:SetScale(.625)
            texture:SetPoint("CENTER")
            return texture
        end
        button.glow = artwork("BACKGROUND","UI-QuestPoi-OuterGlow")
        button.glow:Hide()
        button.circle = artwork("ARTWORK","UI-QuestPoi-QuestNumber")
        artwork("OVERLAY","UI-QuestIcon-TurnIn-Normal")
        button:SetScript("OnClick",function() ns.SetReadyOnly(not readyOnly) end)
        button:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_NONE")
            GameTooltip:SetPoint("TOPRIGHT",self,"BOTTOMRIGHT",0,-4)
            GameTooltip_SetTitle(GameTooltip,"Ready for turn-in")
            GameTooltip_AddNormalLine(GameTooltip,"Show only quests you can turn in. Click again to clear the filter.")
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave",function(self)
            if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
        end)
        readyButton = button
    end
    if readyButton then readyButton:SetShown(db.enabled) end
end

local function apply()
    if not db.enabled and readyOnly then setReady(false) end
    updateReadyButton()
    if db.enabled and (not QuestObjectiveTracker or not readyButton) then loader:RegisterEvent("ADDON_LOADED") end
    if not tracker and ns.IsEnabled() then
        tracker = QuestObjectiveTracker
        if not tracker then return end
        hooksecurefunc(tracker,"AnchorBlock",watchTitle)
        if ObjectiveTrackerFrame and ObjectiveTrackerFrame.AddModule then
            hooksecurefunc(ObjectiveTrackerFrame,"AddModule",updateWidth)
        end
        if ObjectiveTrackerFrame and ObjectiveTrackerFrame.AnchorSelectionFrame then
            hooksecurefunc(ObjectiveTrackerFrame,"AnchorSelectionFrame",alignSelection)
        end
        hooksecurefunc(tracker,"EndLayout",function()
            if not ns.IsEnabled() then return end
            refresh()
        end)
    end
    if tracker then
        updateWidth()
        updateBackground()
        refresh()
        tracker:MarkDirty()
    end
end

-- Only remove watches observed changing from unfinished to ready.
local unfinished = {}
local function checkCompletions()
    local log = C_QuestLog
    for index=log.GetNumQuestWatches(),1,-1 do
        local id = log.GetQuestIDForQuestWatchIndex(index)
        if id then
            local ready = log.ReadyForTurnIn(id)
            if ready == false then
                unfinished[id] = true
            elseif ready and unfinished[id] then
                if InCombatLockdown() then
                    loader:RegisterEvent("PLAYER_REGEN_ENABLED")
                else
                    unfinished[id] = nil
                    log.RemoveQuestWatch(id)
                end
            end
        end
    end
end

local function updateCompletionTracking()
    wipe(unfinished)
    if db.enabled and db.untrackOnCompletion then
        loader:RegisterEvent("QUEST_WATCH_LIST_CHANGED")
        loader:RegisterEvent("QUEST_LOG_UPDATE")
        checkCompletions()
    else
        loader:UnregisterEvent("QUEST_WATCH_LIST_CHANGED")
        loader:UnregisterEvent("QUEST_LOG_UPDATE")
    end
end

local function registerPage(category,label)
    local page = Settings.RegisterVerticalLayoutSubcategory(category,label)
    local button = CreateSecureDelegate and CreateSecureDelegate(CreateSettingsButtonInitializer)
        or CreateSettingsButtonInitializer
    local function open()
        if InCombatLockdown() then return end
        if C_SettingsUtil and C_SettingsUtil.OpenSettingsPanel and securecallfunction then
            securecallfunction(C_SettingsUtil.OpenSettingsPanel,page:GetID())
        else
            Settings.OpenToCategory(page:GetID())
        end
    end
    Settings.RegisterInitializer(category,button(label,OPEN or "Open",open,nil,false))

    return page
end

local function registerPanel(category)
    local page = registerPage(category,"Panel")
    local function validWidth(v)
        return type(v)=="number" and v>=220 and v<=600 and v%1==0
    end
    if not validWidth(db.width) then db.width=260 end
    local function setWidth(v)
        if not validWidth(v) or v==db.width then return end
        db.width=v
        if tracker and db.enabled then updateWidth() end
    end
    local width = Settings.RegisterProxySetting(page,name.."_width",Settings.VarType.Number,
        "Panel Width",260,function() return db.width end,setWidth)
    local range = Settings.CreateSliderOptions(220,600,1)
    range:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right,tostring)
    Settings.CreateSlider(page,width,range)
end

local function registerTrackedQuests(category)
    local page = registerPage(category,"Tracked Quests")
    local untrack = Settings.RegisterProxySetting(page,name.."_untrackOnCompletion",
        Settings.VarType.Boolean,"Untrack quests when completed",false,
        function() return db.untrackOnCompletion end,function(value)
            if type(value)~="boolean" or value==db.untrackOnCompletion then return end
            db.untrackOnCompletion = value
            updateCompletionTracking()
        end)
    Settings.CreateCheckbox(page,untrack)

    db.iconPosition=nil
    if type(db.useTitleColors)~="boolean" then db.useTitleColors=db.useIcons==true end
    db.useIcons=nil
    local function setTitleColors(v)
        if type(v)~="boolean" or v==db.useTitleColors then return end
        db.useTitleColors=v
        if tracker and db.enabled then refresh(); tracker:MarkDirty() end
    end
    local titleColors = Settings.RegisterProxySetting(page,name.."_useTitleColors",
        Settings.VarType.Boolean,"Use dungeon/elite title colors",false,function() return db.useTitleColors end,setTitleColors)
    Settings.CreateCheckbox(page,titleColors)
end

loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, event, addon)
    if event=="QUEST_LOG_UPDATE" then
        checkCompletions()
        return
    end
    if event=="QUEST_WATCH_LIST_CHANGED" then
        local id = addon
        if id then
            unfinished[id] = nil
            if C_QuestLog.GetQuestWatchType(id) and C_QuestLog.ReadyForTurnIn(id)==false then
                unfinished[id] = true
            end
        else
            wipe(unfinished)
            checkCompletions()
        end
        return
    end
    if event=="PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent(event)
        if db.enabled and db.untrackOnCompletion then checkCompletions() end
        updateWidth()
        updateBackground()
        return
    end
    if ns.IsEnabled then
        if (not tracker and QuestObjectiveTracker) or (not readyButton and QuestLogCount) then
            self:UnregisterEvent(event)
            apply()
        end
        return
    end
    if addon ~= name then return end
    self:UnregisterEvent(event)

    if type(MelotechQuestTrackerDB) ~= "table" then MelotechQuestTrackerDB = {} end
    db = MelotechQuestTrackerDB
    db.transparency = nil -- Retire the pre-0.1.15 setting.
    if type(db.enabled) ~= "boolean" then db.enabled = true end
    db.untrackOnCompletion = db.untrackOnCompletion == true

    function ns.IsEnabled()
        return db.enabled
    end

    local function setEnabled(value)
        if type(value) ~= "boolean" or value == db.enabled then return end
        db.enabled = value
        updateCompletionTracking()
        if not value and (not tracker or not readyButton) then loader:UnregisterEvent("ADDON_LOADED") end
        apply()
    end

    local category = Settings.RegisterVerticalLayoutCategory("Melotech Quest Tracker")
    local setting = Settings.RegisterProxySetting(category, name .. "_enabled",
        Settings.VarType.Boolean, "Enabled", true, ns.IsEnabled, setEnabled)
    Settings.CreateCheckbox(category, setting)
    registerPanel(category)
    registerTrackedQuests(category)
    Settings.RegisterAddOnCategory(category)
    updateCompletionTracking()
    apply()
end)
