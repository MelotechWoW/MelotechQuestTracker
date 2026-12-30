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
    local width,spacing = text:GetWidth(),text:GetSpacing()
    local h,v = text:GetJustifyH(),text:GetJustifyV()
    if state and state.applied and (current==state.applied or current==state.original)
        and state.id==block.id and state.position==db.iconPosition and state.width==width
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
    local name, tag = title:match("^(.+)%s+%(([^()]+)%)%s*$")
    local atlas
    if tag and (tag == "Dungeon" or tag == DUNGEON) then
        atlas = "Dungeon"
    elseif tag and (tag == "Elite" or tag == ELITE) then
        atlas = "nameplates-icon-elite-gold"
    end
    if atlas and not C_Texture.GetAtlasInfo(atlas) then atlas = nil end
    if atlas then title = name end
    local prefix,body = color..level.."|r","|cffffffff"..title.."|r"
    if not state then
        local layer = block:CreateFontString(nil,"OVERLAY")
        layer:SetPoint("TOPLEFT",text,"TOPLEFT",.55,0)
        layer:SetPoint("BOTTOMRIGHT",text,"BOTTOMRIGHT",.55,0)
        layer:SetMaxLines(2)
        layer:SetTextColor(1,1,1)
        state = {layer=layer}
        rows[text] = state
    end
    local layer = state.layer
    layer:SetFont(font,size,flags)
    layer:SetJustifyH(h)
    layer:SetJustifyV(v)
    layer:SetSpacing(spacing)
    layer:Show()
    local applied = prefix.." "..body
    if atlas then
        local side = math.floor(size*(atlas=="Dungeon" and 1.5 or 1.25)+.5)
        -- Measure only what precedes the marker. Keep oversized artwork out
        -- of the line box so it cannot move the objectives below the title.
        local first = db.iconPosition==1
        layer:SetText(first and level or applied)
        local x = layer:GetUnboundedStringWidth()
        local y = first and -layer:GetStringHeight()/2 or 0
        if first then
            layer:SetText(level.."    "..level)
            local space = math.max(1,(layer:GetUnboundedStringWidth()-2*x)/4)
            local count = math.ceil((side+size*.6)/space)
            x = x+(count*space-side)/2
            applied = prefix..(" "):rep(count)..body
            layer:SetText(applied)
        else
            x = x+size*.3
        end
        if first or x+side<=width then
            local marker = state.marker or block:CreateTexture(nil,"OVERLAY")
            state.marker = marker
            marker:SetAtlas(atlas)
            marker:SetSize(side,side)
            marker:SetPoint("LEFT",text,first and "TOPLEFT" or "LEFT",x,y)
            marker:Show()
        else
            applied = applied.." "..CreateAtlasMarkup(atlas,side,side,0,math.floor((side-size)/2+.5))
            if state.marker then state.marker:Hide() end
        end
    else
        layer:SetText(applied)
        if state.marker then state.marker:Hide() end
    end
    state.id,state.position,state.width = block.id,db.iconPosition,width
    state.font,state.size,state.flags = font,size,flags
    state.spacing,state.h,state.v = spacing,h,v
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

local function activeRow(block)
    local state = style(block)
    if state then state.used = true end
end

local function refresh()
    if ns.IsEnabled() then tracker:EnumerateActiveBlocks(activeRow) end
    for text,state in pairs(rows) do
        if state.used then
            state.used = nil
        elseif state.applied then
            state.layer:Hide()
            if state.marker then state.marker:Hide() end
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
local function updateBackground()
    local panel = ObjectiveTrackerFrame
    local art = panel and panel.NineSlice
    if not art then return end
    if InCombatLockdown() then
        loader:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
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
        resize(header.Background,delta)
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

local function apply()
    if not tracker and ns.IsEnabled() then
        tracker = QuestObjectiveTracker
        if not tracker then loader:RegisterEvent("ADDON_LOADED"); return end
        hooksecurefunc(tracker,"AnchorBlock",watchTitle)
        if ObjectiveTrackerFrame and ObjectiveTrackerFrame.AddModule then
            hooksecurefunc(ObjectiveTrackerFrame,"AddModule",updateWidth)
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

local function registerPanel(category)
    local page = Settings.RegisterVerticalLayoutSubcategory(category,"Panel")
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
    Settings.RegisterInitializer(category,button("Panel",OPEN or "Open",open,nil,false))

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

    if db.iconPosition~=1 then db.iconPosition=2 end
    local function get() return db.iconPosition end
    local function set(v)
        if (v~=1 and v~=2) or v==db.iconPosition then return end
        db.iconPosition=v
        if tracker and db.enabled then refresh(); tracker:MarkDirty() end
    end
    local setting = Settings.RegisterProxySetting(page,name.."_iconPosition",
        Settings.VarType.Number,"Icon Position",2,get,set)
    local options = Settings.CreateSliderOptions(1,2,1)
    options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right,
        function(v) return v==1 and "After Level" or "After Title" end)
    Settings.CreateSlider(page,setting,options)
end

loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, event, addon)
    if event=="PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent(event)
        updateWidth()
        updateBackground()
        return
    end
    if ns.IsEnabled then
        if QuestObjectiveTracker then self:UnregisterEvent(event); apply() end
        return
    end
    if addon ~= name then return end
    self:UnregisterEvent(event)

    if type(MelotechQuestTrackerDB) ~= "table" then MelotechQuestTrackerDB = {} end
    db = MelotechQuestTrackerDB
    db.transparency = nil -- Retire the pre-0.1.15 setting.
    if type(db.enabled) ~= "boolean" then db.enabled = true end

    function ns.IsEnabled()
        return db.enabled
    end

    local function setEnabled(value)
        if type(value) ~= "boolean" or value == db.enabled then return end
        db.enabled = value
        if not value and not tracker then loader:UnregisterEvent("ADDON_LOADED") end
        apply()
    end

    local category = Settings.RegisterVerticalLayoutCategory("Melotech Quest Tracker")
    local setting = Settings.RegisterProxySetting(category, name .. "_enabled",
        Settings.VarType.Boolean, "Enabled", true, ns.IsEnabled, setEnabled)
    Settings.CreateCheckbox(category, setting)
    registerPanel(category)
    Settings.RegisterAddOnCategory(category)
    apply()
end)
