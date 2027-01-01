local name = "MelotechQuestTracker"
local toc = assert(io.open(name..".toc"))
local manifest = toc:read("*a")
toc:close()
assert(manifest:match("## Version: 1%.3%.0%s") and manifest:match("## SavedVariables: "..name.."DB"))
local _, entries = manifest:gsub("%.lua", "")
assert(entries == 1 and manifest:find(name..".lua",1,true))
local function read(path)
    local f=assert(io.open(path,"rb"))
    local data=f:read("*a")
    f:close()
    return data
end
local function normalized(path)
    return (read(path):gsub("\r",""):gsub("%s+$",""))
end
local release=normalized("RELEASE.md")
local version=assert(manifest:match("## Version: ([%d%.]+)"))
assert(release:match("^## ([%d%.]+)\n")==version)
assert(normalized("CHANGELOG.md"):find("# Changelog\n\n"..release.."\n\n## ",1,true)==1)
assert(manifest:find("## Interface: 16001",1,true))
local expected={name..".toc",name..".lua","MelotechSmall.tga","LICENSE","BRANDING.md"}
assert(normalized(".tools/runtime.txt")==table.concat(expected,"\n"))
for _,file in ipairs(expected) do assert(#read(file)>0) end
assert(not read(name..".lua"):find("debugstack",1,true))

local function boot(saved, fault, workload, late)
    local function reject(_,key) error("unexpected "..key) end
    local strict = {__index=reject,__newindex=reject}
    local category, frame, ns = {}, {}, {}
    local registered, checkbox, handler, created, get, set

    local combat,waiting=false,false
    local events,completion={}
    function frame:RegisterEvent(e)
        if e=="QUEST_LOG_UPDATE" or e=="QUEST_WATCH_LIST_CHANGED" then events[e]=true; return end
        if e=="PLAYER_REGEN_ENABLED" then waiting=true; return end
        assert(e=="ADDON_LOADED" and not registered); registered=true
    end
    function frame:UnregisterEvent(e)
        if e=="QUEST_LOG_UPDATE" or e=="QUEST_WATCH_LIST_CHANGED" then events[e]=nil; return end
        if e=="PLAYER_REGEN_ENABLED" then waiting=false; return end
        assert(e=="ADDON_LOADED" and registered); registered=false
    end
    function frame:SetScript(k,v) assert(k=="OnEvent" and not handler); handler=v end
    setmetatable(frame,strict)
    local function noop() end
    local writes=0
    local text={value="|cff40ff40[50] A New Quest|r",GetFont=function(s) return "native",s.size or 12,"" end,
        GetSpacing=function(s) return s.spacing or 1 end,SetSpacing=function(s,v) s.spacing=v end,GetJustifyH=function() return "LEFT" end,GetJustifyV=function() return "TOP" end}
    function text:GetText() return self.value end
    function text:GetWidth() return self.width or 240 end
    function text:SetText(v) writes=writes+1; self.value=v end
    local block={HeaderText=text,id=42}
    function block:CreateTexture() error("Title preview must not create icons") end
    function block:CreateFontString(_,kind)
        assert(not self.layer and kind=="OVERLAY")
        self.layer={SetPoint=noop,SetMaxLines=noop,SetTextColor=noop,SetText=text.SetText,
            SetFont=function(s,_,size,flags) s.size,s.flags=size,flags end,SetJustifyH=noop,SetJustifyV=noop,SetSpacing=text.SetSpacing,
            Show=function(s) s.shown=true end,Hide=function(s) s.shown=false end}
        return self.layer
    end
    local tracker={active=true}
    local panel,art={},{}
    local box={points={}}
    panel.Selection=box
    function box:GetNumPoints() return #self.points end
    function box:GetPoint(i) return unpack(self.points[i]) end
    function box:SetPoint(p,parent,edge,x,y)
        assert(not combat and parent==panel and edge==p)
        self.points[p=="TOPLEFT" and 1 or 2]={p,parent,edge,x,y}
    end
    function panel:AnchorSelectionFrame()
        box:SetPoint("TOPLEFT",self,"TOPLEFT",-30,0)
        box:SetPoint("BOTTOMRIGHT",self,"BOTTOMRIGHT",0,0)
    end
    local function sized(r,w)
        r.width=w
        function r:GetWidth() return self.width end
        function r:SetWidth(v) assert(not combat); self.width=v end
        return r
    end
    local function section(r)
        r.Header=sized({Background=sized({},300),Text=sized({},200)},260)
        return sized(r,260)
    end
    section(panel)
    local heading=panel.Header
    local label=heading.Text
    label.x,label.y=7,0
    function label:GetPoint() return "LEFT",heading,"LEFT",self.x,self.y end
    function label:SetPoint(p,target,edge,x,y)
        assert(not combat and p=="LEFT" and target==heading and edge=="LEFT")
        self.x,self.y=x,y
    end
    local rods=heading.Background
    rods.alpha=.9
    function rods:GetAlpha() return self.alpha end
    function rods:SetAlpha(a) assert(not combat); self.alpha=a end
    function rods:GetAtlas() return "ui-questtracker-primary-objective-header" end
    function rods:GetTexture() return 42 end
    function rods:GetTexCoord() return .2,.1,.2,.5,.8,.1,.8,.5 end
    function rods:GetHeight() return 40 end
    local pieces={}
    function heading:CreateTexture(_,layer)
        assert(layer=="BACKGROUND" and #pieces<3)
        local piece={Show=function(s) s.visible=true end,Hide=function(s) s.visible=false end,
            SetColorTexture=function(s) assert(s==pieces[3]) end,SetHeight=noop,
            SetTexture=function(_,id) assert(id==42) end,
            SetTexCoord=function(s,l,r,t,b) s.l,s.r=l,r; assert(l>.2 and r<.8 and t>.1 and b<.5) end,
            SetWidth=function(s,w) s.w=w end,
            SetPoint=function(s,p,target) s[p]=target end}
        pieces[#pieces+1]=piece
        return piece
    end
    panel.modules={section(tracker)}
    function panel:AddModule(m) table.insert(self.modules,m) end
    panel.NineSlice=art
    local anchors={"TOPLEFT","BOTTOM","TOPRIGHT"}
    local offsets={TOPLEFT=-30,TOPRIGHT=5}
    local moves=0
    function art:GetNumPoints() return #anchors end
    function art:GetPoint(i)
        local p=anchors[i]
        if p=="BOTTOM" then return p,tracker,p,0,-6 end
        return p,panel,p,offsets[p],2
    end
    function art:SetPoint(p,r,e,x,y)
        assert(not combat and offsets[p] and r==panel and e==p and y==2)
        offsets[p]=x
        moves=moves+1
    end
    setmetatable(art,strict)
    local function rejectLayout() error("Quest padding must not change native row geometry") end
    block.SetPoint,block.ClearAllPoints,block.SetWidth,block.SetSize=rejectLayout,rejectLayout,rejectLayout,rejectLayout
    local page, tracked, sliders = {}, {}, {}
    function tracker:CreateTexture() error("WoW owns the tracker background") end
    function tracker:EnumerateActiveBlocks(fn) if self.active then fn(block) end end
    function tracker:MarkDirty() self.dirty=true end
    function tracker:AnchorBlock(b) assert(b==block or workload) end
    local titleHooks=0
    local log={UpdateBackground=noop}
    local count={}
    local function hook(t,k,fn)
        if t==tracker and k=="EndLayout" then
            assert(not tracker.refresh)
            tracker.refresh=fn
            return
        end
        if t==log then
            assert(k=="UpdateBackground" and t[k]==noop)
        elseif k=="SetText" and (t==text or workload) then
            titleHooks=titleHooks+1
            assert(titleHooks==1 or workload)
        else
            assert(t==tracker and k=="AnchorBlock" or t==panel and (k=="AddModule" or k=="AnchorSelectionFrame"))
        end
        local original=t[k]
        t[k]=function(...) original(...); fn(...) end
    end
    local border,openPanel,opens,openTracked
    opens=0
    function tracked:GetID() return 124 end
    function page:GetID() return 123 end
    local env = {
        wipe=function(t) for key in pairs(t) do t[key]=nil end end,
        ipairs=ipairs, tostring=tostring,

        type=type, pairs=pairs, math=math, tonumber=tonumber, MelotechQuestTrackerDB=saved,
        QuestObjectiveTracker=tracker, ObjectiveTrackerFrame=panel,
        C_Texture={GetAtlasInfo=function() return {leftTexCoord=.2,rightTexCoord=.8,topTexCoord=.1,bottomTexCoord=.5} end},
        InCombatLockdown=function() return combat end,
        hooksecurefunc=hook,
        GetQuestDifficultyColor=function(n) assert(n==30 or n==58); return {r=1,g=1,b=0} end,
        DUNGEON="Donjon",
        ELITE="Élite",
        C_AddOns={GetAddOnMetadata=function(n,k) assert(n==name and k=="Version"); return "1.3.0" end},
        CreateFrame=function(kind,...)
            local id,parent,template=...
            if parent==count then
                assert(kind=="Button" and not count.button)
                local function shown(s,v) s.visible=v end
                count.button={SetSize=function(_,w,h) assert(w==20 and h==20) end,SetShown=shown,
                    SetPoint=function(_,p,target,r,x,y) assert(p=="LEFT" and target==count and r==p and x==-2 and y==0) end,
                    SetScript=function(s,event,fn)
                        assert(event=="OnClick" or event=="OnEnter" or event=="OnLeave")
                        s[event]=fn
                    end,
                    CreateTexture=function(s,_,layer)
                        local part={SetPoint=noop,SetScale=function(_,v) assert(v==.625) end,SetShown=shown,Hide=function(t) shown(t,false) end,
                            SetAtlas=function(t,atlas) t.atlas=atlas end}
                        s[layer]=part
                        return part
                    end}
                return count.button
            end
            if parent==art then
                assert(not border and kind=="Frame" and not id and template=="BackdropTemplate")
                border={
                    SetAllPoints=function(_,target) assert(target==art) end,
                    SetBackdrop=function(_,b)
                        assert(not b.bgFile and b.edgeSize==9 and b.edgeFile==[[Interface\Tooltips\UI-Tooltip-Border]])
                    end,
                    SetBackdropBorderColor=function(_,r,g,b,a) assert(r==.55 and g==.48 and b==.36 and a==1) end,
                    Show=function(s) s.shown=true end,Hide=function(s) s.shown=false end,
                }
                return border
            end
            assert(kind=="Frame" and not created and select("#",...)==0)
            created=true
            return frame
        end,
        SmartNavigation=setmetatable({},strict),
        C_QuestLog=setmetatable({},strict),
        QuestScrollFrame=log,QuestLogCount=count,
        CreateSecureDelegate=false, OPEN="Open", MinimalSliderWithSteppersMixin={Label={Right=1}},
        C_SettingsUtil=false,
        CreateSettingsButtonInitializer=function(label,_,open)
            if label=="Tracked Quests" then openTracked=open; return tracked end
            assert(label=="Panel"); openPanel=open; return page end,
        Settings=setmetatable({
            OpenToCategory=function(id) assert(id==123+opens and not combat); opens=opens+1 end,
            VarType={Boolean="boolean",Number="number"},
            RegisterVerticalLayoutSubcategory=function(c,t) assert(c==category and (t=="Panel" or t=="Tracked Quests")); return t=="Panel" and page or tracked end,
            RegisterInitializer=function(c,p) assert(c==category and (p==page or p==tracked)) end,
            CreateSliderOptions=function(l,h,step)
                assert(step==1)
                return {SetLabelFormatter=function(s,_,f) s.format=f end}
            end,
            CreateSlider=function(c,s,o) assert(c==page); s.format=o.format end,
            RegisterVerticalLayoutCategory=function(t) assert(t=="Melotech Quest Tracker"); return category end,
            RegisterProxySetting=function(c,k,t,label,default,g,s)
                if k==name.."_untrackOnCompletion" then
                    assert(c==tracked and t=="boolean" and default==false and label=="Untrack quests when completed")
                    completion={get=g,set=s}
                    return completion
                end
                if c==page or c==tracked then
                    if label=="Use dungeon/elite title colors" then
                        assert(c==tracked and t=="boolean" and default==false and k==name.."_useTitleColors")
                    else
                        assert(c==page and t=="number" and label=="Panel Width")
                    end
                    sliders[label]={get=g,set=s}
                    return sliders[label]
                end
                assert(not get and c==category and k==name.."_enabled" and t=="boolean")
                assert(label=="Enabled" and default==true)
                get,set=g,s
                return g
            end,
            CreateCheckbox=function(c,b)
                if c==tracked and b==completion then completion.registered=true; return end
                if c==tracked then assert(b==sliders["Use dungeon/elite title colors"]); return end
                assert(c==category and b==get and not checkbox); checkbox=true end,
            RegisterAddOnCategory=function(c) assert(c==category and checkbox and not registered) end
        },strict)
    }
    setmetatable(env,{
        __index=function(t,k) if k~=name.."DB" then reject(t,k) end end,
        __newindex=function(t,k,v) if k~=name.."DB" then reject(t,k) end; rawset(t,k,v) end
    })
    setfenv(assert(loadfile(name..".lua")),env)(name,ns)
    handler(frame,"ADDON_LOADED","Other")
    assert(registered and not get)
    if late then env.QuestObjectiveTracker=false; env.QuestLogCount=false end
    handler(frame,"ADDON_LOADED",name)
    if late then
        assert(registered and checkbox and not tracker.refresh)
        set(false)
        assert(not registered)
        set(true)
        assert(registered)
        env.QuestObjectiveTracker=tracker
        handler(frame,"ADDON_LOADED","Blizzard_ObjectiveTracker")
        assert(registered and not count.button)
        env.QuestLogCount=count
        handler(frame,"ADDON_LOADED","Blizzard_UIPanels_Game")
        assert(not registered and tracker.refresh and ns.SetReadyOnly)
    end
    assert(not registered and checkbox and ns.version=="1.3.0")
    if workload then return workload(tracker,block,text,set) end
    assert(opens==0)
    combat=true
    openPanel()
    openTracked()
    combat=false
    assert(opens==0)
    openPanel()
    openTracked()
    assert(opens==2)
    local colors=sliders["Use dungeon/elite title colors"]
    assert(colors and not sliders["Icon Position"] and env.MelotechQuestTrackerDB.iconPosition==nil)
    assert(not sliders["Background Transparency"] and env.MelotechQuestTrackerDB.transparency==nil)
    if get() then
        local width=sliders["Panel Width"]
        panel:AnchorSelectionFrame()
        panel:AnchorSelectionFrame()
        assert(width.get()==panel.width)
        local function checkWidth(w)
            local _,_,_,x,y=box:GetPoint(1)
            local _,_,_,r,b=box:GetPoint(2)
            if get() then
                assert(x-3==offsets.TOPLEFT and y+3==0)
                assert(w+r+3==w+offsets.TOPRIGHT and b==0)
            else
                assert(x==-30 and y==0 and r==0 and b==0)
            end
            assert(rods.alpha==(get() and 0 or .9) and rods.width==300)
            assert(pieces[1].TOPRIGHT==heading and pieces[1].BOTTOMRIGHT==heading)
            assert(pieces[2].TOPLEFT==heading and pieces[2].BOTTOMRIGHT==pieces[1])
            assert(pieces[1].w==117 and pieces[2].r==pieces[1].l)
            assert(label.x==(get() and -9 or 7) and label.y==(get() and -1 or 0))
            for _,piece in ipairs(pieces) do assert(piece.visible==get()) end
            for _,r in ipairs({panel,tracker,panel.modules[2]}) do
                assert(r.width==w and r.Header.width==w)
                assert(r.Header.Text.width==w-60)
                -- Visible spans estimated from the narrow and wide screenshots.
                local visible=r.Header.Background.width*.91
                local margin=(w+33-visible)/2
                if r~=panel then assert(math.abs(margin-10)<.5) end
            end
        end
        checkWidth(width.get())
        width.set(320)
        panel:AddModule(section({MarkDirty=tracker.MarkDirty}))
        checkWidth(320)
        tracker.dirty=false
        width.set(320); width.set(219); width.set(601); width.set(250.5)
        assert(not tracker.dirty)
        combat=true
        width.set(600)
        checkWidth(320)
        combat=false
        handler(frame,"PLAYER_REGEN_ENABLED")
        checkWidth(600)
        width.set(420)
        checkWidth(420)
        width.set(260)
        checkWidth(260)
        width.set(220)
        checkWidth(220)
        assert(offsets.TOPLEFT==-19 and offsets.TOPRIGHT==14)
        assert(border.shown)
        tracker.refresh()
        assert(moves==2)
        combat=true
        set(false); set(true)
        assert(waiting and moves==2)
        combat=false
        handler(frame,"PLAYER_REGEN_ENABLED")
        assert(not waiting and moves==2)
        assert(text.value=="|cff40ff40[50]|r |cffffffffA New Quest|r")
        tracker.refresh()
        assert(block.layer.shown and block.layer.value==text.value)
        -- Passive layout and preview reads must not open a page or commit an option.
        local w,c=width.get(),colors.get()
        tracker.refresh()
        assert(width.get()==w and colors.get()==c and opens==2)
        set(false)
        assert(offsets.TOPLEFT==-30 and offsets.TOPRIGHT==5)
        checkWidth(260)
        assert(not border.shown)
        tracker.refresh()
        panel:AnchorSelectionFrame()
        assert(not block.layer.shown and not border.shown and opens==2,"incomplete cleanup")
        assert(rods.alpha==.9)
        for _,piece in ipairs(pieces) do assert(not piece.visible) end
        set(true)
        assert(border.shown)
        checkWidth(220)
        width.set(260)
        checkWidth(260)
        offsets.TOPRIGHT=8
        set(false)
        assert(offsets.TOPLEFT==-30 and offsets.TOPRIGHT==8)
        offsets.TOPRIGHT=5
        assert(text.value=="|cff40ff40[50] A New Quest|r" and not block.layer.shown)
        -- Simulate Blizzard's SetStringText measurement before EndLayout.
        local function measure(raw)
            tracker:AnchorBlock(block)
            text:SetText(raw)
            local visible=text:GetText():gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r","")
            return #visible>35 and 24+text:GetSpacing() or 12
        end
        local rise="[58] The Rise of the Machines (Dungeon)"
        assert(measure(rise)==25)
        text:SetText("")
        set(true)
        measure("|cFFFF0000[60] Special Deliveries|r")
        assert(text.value=="|cffd53838[60]|r |cffffffffSpecial Deliveries|r")
        measure("|cffff8000[59] Orange|r")
        assert(text.value=="|cffff8000[59]|r |cffffffffOrange|r")
        colors.set(true)
        assert(tracker.dirty)
        tracker.dirty=false
        assert(measure(rise)==12 and text.value:find("|cffa6deff",1,true))
        assert(measure(rise)==12 and titleHooks==1 and not tracker.dirty)
        tracker.refresh()
        assert(measure("|cffffff00[55] The Heart of the Mountain (Dungeon)|r")==12)
        assert(measure("[58] A long quest title that really needs two lines (Dungeon)")==27)
        set(false)
        assert(tracker.dirty and measure(rise)==25 and text.value==rise)
        for _,tag in ipairs({"Dungeon","Elite","Donjon","Élite"}) do
            local elite=tag=="Elite" or tag=="Élite"
            local original="|cffffff00[51] Secret of the Circle ("..tag..")|r"
            text.value=original
            set(true)
            tracker.refresh()
            local tint=elite and "|cffffdf55" or "|cffa6deff"
            local label="|cffffff00[51]|r "..tint.."Secret of the Circle|r"
            assert(text.value==label and block.layer.value==label)
            assert(block.layer.flags=="")
            assert(text:GetSpacing()==3 and block.layer.spacing==3)
            writes=0
            for i=1,100 do tracker.refresh() end
            assert(writes==0)
            colors.set(false)
            assert(text.value=="|cffffff00[51]|r |cffffffffSecret of the Circle ("..tag..")|r")
            assert(block.layer.flags=="")
            colors.set(true)
            assert(text.value==label)
            text.size=16
            tracker.refresh()
            assert(block.layer.size==16 and text.value==label)
            text.size=nil
            set(false)
            assert(text.value==original and not block.layer.shown)
        end
        set(true)
        text.value="[30+] Elite Quest (Elite)"
        tracker.refresh()
        assert(text.value=="|cffffff00[30+]|r |cffffdf55Elite Quest|r" and block.layer.flags=="")
        colors.set(false)
        assert(text.value=="|cffffff00[30+]|r |cffffffffElite Quest (Elite)|r")
        colors.set(true)
        tracker.active=false
        tracker.refresh()
        assert(not block.layer.shown and text.value=="[30+] Elite Quest (Elite)")
        assert(text:GetSpacing()==1)
        tracker.active=true
        local function art()
            return {scale=1,GetScale=function(s) return s.scale end,
                SetScale=function(s,v) s.scale=v; writes=writes+1 end}
        end
        local marker={Display=art(),Glow=art(),NormalTexture=art(),PushedTexture=art(),HighlightTexture=art()}
        marker.y=5
        function marker:GetNumPoints() return 1 end
        function marker:GetPoint() return "TOPRIGHT",text,"TOPLEFT",-7,self.y end
        function marker:SetPoint(p,t,e,x,y)
            assert(p=="TOPRIGHT" and t==text and e=="TOPLEFT" and x==-7)
            self.y=y
            writes=writes+1
        end
        block.poiButton=marker
        tracker.refresh()
        assert(marker.y==4)
        assert(marker.Display.scale==.75 and marker.NormalTexture.scale==.75 and marker.PushedTexture.scale==.75)
        assert(marker.Glow.scale==1 and marker.HighlightTexture.scale==1)
        writes=0
        tracker.refresh()
        assert(writes==0)
        marker.NormalTexture.scale=1
        tracker.refresh()
        assert(marker.NormalTexture.scale==.75)
        marker.Glow.scale=.9
        tracker.refresh()
        assert(marker.Glow.scale==.9 and marker.HighlightTexture.scale==1)
        set(false)
        assert(marker.Display.scale==1 and marker.Glow.scale==.9)
        assert(marker.y==5)
        set(true)
        tracker.refresh()
        assert(marker.y==4)
        marker.y=2
        -- Blizzard clears the title on release and can reuse the same row.
        text:SetText("")
        tracker.active=false
        tracker.refresh()
        assert(text.value=="" and not block.layer.shown and text:GetSpacing()==1)
        assert(marker.Display.scale==1 and marker.Glow.scale==.9)
        assert(marker.y==2)
        block.poiButton=nil
        block.id=43
        tracker.active=true
        text:SetText("|cff40ff40[50] Other Quest|r")
        tracker.refresh()
        assert(block.id==43 and titleHooks==1 and block.layer.shown)
        assert(text.value=="|cff40ff40[50]|r |cffffffffOther Quest|r" and block.layer.value==text.value)
        text.value="Other owner"
        set(false); set(true)
        assert(text.value=="Other owner" and not block.layer.shown)
    else
        assert(not tracker.refresh and not block.layer)
        assert(moves==0 and not border)
    end
    assert(completion.registered)
    if fault then fault(env,frame,ns.SetReadyOnly,set,completion,handler,events,function(v) combat=v end) end
    return env.MelotechQuestTrackerDB,get,set
end

if ...=="benchmark" then return boot end
boot(nil,function(env,frame,_,enable,option,send,events,setCombat)
    assert(not option.get() and not next(events))
    local watched,ready={1,2,3},{true,false,false}
    env.C_QuestLog={
        GetNumQuestWatches=function() return #watched end,
        GetQuestIDForQuestWatchIndex=function(i) return watched[i] end,
        ReadyForTurnIn=function(id) return ready[id] end,
        GetQuestWatchType=function(id) if watched[2]==id then return 0 end end,
        RemoveQuestWatch=function(id)
            assert(table.remove(watched)==id)
            send(frame,"QUEST_WATCH_LIST_CHANGED",id,false)
            return true
        end,
    }
    option.set(true)
    assert(events.QUEST_LOG_UPDATE and events.QUEST_WATCH_LIST_CHANGED)
    ready[2],ready[3]=true,true
    send(frame,"QUEST_LOG_UPDATE")
    assert(#watched==1 and watched[1]==1)
    watched[2]=2
    send(frame,"QUEST_WATCH_LIST_CHANGED",2,true)
    send(frame,"QUEST_LOG_UPDATE")
    assert(#watched==2)
    ready[2]=false
    send(frame,"QUEST_LOG_UPDATE")
    setCombat(true)
    ready[2]=true
    send(frame,"QUEST_LOG_UPDATE")
    assert(#watched==2)
    setCombat(false)
    send(frame,"PLAYER_REGEN_ENABLED")
    assert(#watched==1)
    enable(false)
    assert(not next(events) and option.get())
    enable(true)
    option.set(false)
    assert(not next(events))
end)
boot(nil,function(env,_,filter,enable)
    local function noop() end
    local log=env.QuestScrollFrame
    local function item(id,index)
        return {questID=id,questLogIndex=index,info={header={questLogIndex=index}},
            IsShown=function(s) return not s.hidden end,
            Hide=function(s) s.hidden=true end,Show=function(s) s.hidden=false end}
    end
    local function pool(items)
        return {EnumerateActive=function()
            local i=0
            return function() i=i+1; return items[i] end
        end}
    end
    local a,b,line,pin,h,g,empty=item(2,1),item(4,3),item(4),item(4),item(nil,1),item(nil,3),item()
    local list={a,b}
    log.titleFramePool,log.objectiveFramePool,log.headerFramePool=pool(list),pool({line}),pool({h,g})
    local layouts=0
    log.Contents={FindButtonByQuestID=function(_,id) if id==4 then return pin end end,
        Layout=function() layouts=layouts+1 end}
    function log:SetVerticalScroll(y) assert(y==0) end
    function log:CreateFontString() empty.SetPoint=noop; empty.SetText=noop; return empty end
    local ready,collapsed=2,false
    env.C_QuestLog=setmetatable({
        ReadyForTurnIn=function(id) return id==ready end,
        GetNumQuestLogEntries=function() return 4 end,
        GetInfo=function(i) return {isCollapsed=i==3 and collapsed,questID=i} end
    },strict)
    -- Only the game may rebuild the native pools. The strict environment
    -- rejects any addon call to the global quest list update function.
    local function nativeRefresh()
        for _,v in ipairs({a,b,line,pin,h,g}) do v:Show() end
        log:UpdateBackground()
    end
    filter(false); filter("invalid")
    assert(layouts==0)
    local button=env.QuestLogCount.button
    assert(button.visible and not button.glow.visible and button.circle.atlas=="UI-QuestPoi-QuestNumber")
    assert(button.OVERLAY.atlas=="UI-QuestIcon-TurnIn-Normal")
    local tip={
        SetOwner=function(t,b,a) assert(b==button and a=="ANCHOR_NONE"); t.owner=b end,
        SetPoint=function(_,p,b,r,x,y) assert(p=="TOPRIGHT" and b==button and r=="BOTTOMRIGHT" and x==0 and y<0) end,
        IsOwned=function(t,b) return t.owner==b end,
        Show=function(t) t.visible=true end,Hide=function(t) t.visible=false end,
    }
    rawset(env,"GameTooltip",tip)
    rawset(env,"GameTooltip_SetTitle",function(t,v) assert(t==tip and v=="Ready for turn-in") end)
    rawset(env,"GameTooltip_AddNormalLine",function(t,v) assert(t==tip and #v>0) end)
    button:OnEnter()
    assert(tip.visible and layouts==0)
    button:OnLeave()
    assert(not tip.visible)
    button:OnClick(); filter(true)
    assert(button.glow.visible and button.circle.atlas=="UI-QuestPoi-QuestNumber-SuperTracked")
    assert(layouts==1 and not a.hidden and b.hidden and line.hidden and pin.hidden and g.hidden)
    ready=4
    nativeRefresh()
    assert(a.hidden and not b.hidden and not g.hidden)
    list[2]=nil
    nativeRefresh()
    assert(not empty.hidden and g.hidden)
    collapsed=true
    nativeRefresh()
    assert(empty.hidden and not g.hidden)
    button:OnClick(); filter(false)
    assert(not button.glow.visible and button.circle.atlas=="UI-QuestPoi-QuestNumber")
    assert(not a.hidden and layouts==2)
    filter(true)
    enable(false)
    assert(not a.hidden and layouts==4)
    assert(not button.visible and not button.glow.visible)
    filter(true)
    assert(layouts==4)
end)
boot(nil,nil,nil,true)
assert(boot({enabled=false}).useTitleColors==false)
for _,value in ipairs({true,false}) do
    local migrated=boot({enabled=false,useIcons=value,iconPosition=2})
    assert(migrated.useTitleColors==value and migrated.useIcons==nil)
    assert(boot(migrated).useTitleColors==value)
end
local db,get,set=boot()
assert(get()==true)
set(false); set(false); set("true")
assert(get()==false and db.enabled==false)
db,get,set=boot(db)
assert(get()==false)
set(true); set(true)
db,get,set=boot(db)
assert(get()==true)
assert(boot({enabled="bad"}).enabled==true)
boot({enabled=true,width=380})
assert(boot({enabled=false,width=900}).width==260)
local persisted,_,enable=boot({enabled=false,width=360})
enable(true)
assert(persisted.width==360)
local previous={enabled=false,transparency=35,autoUntrack=true}
assert(boot(previous)==previous and previous.enabled==false and previous.autoUntrack)
assert(previous.untrackOnCompletion==false)
for _,key in ipairs({"SetFocus","GetBindingAction","SetOverrideBinding","ClearOverrideBindings","Menu","GetCurrentButton"}) do
    local ok,err=pcall(boot,nil,function(env,frame)
        local value
        if key=="SetFocus" then value=frame[key]
        elseif key=="Menu" then value=env.Menu
        elseif key=="GetCurrentButton" then value=env.SmartNavigation[key]
        else value=env[key] end
    end)
    assert(not ok and err:find("unexpected "..key,1,true))
end
print("Title colors, font layer, pooled rows, saved states and input guards passed")
