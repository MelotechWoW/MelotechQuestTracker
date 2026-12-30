local name = "MelotechQuestTracker"
local toc = assert(io.open(name..".toc"))
local manifest = toc:read("*a")
toc:close()
assert(manifest:match("## Version: 0%.2%.3") and manifest:match("## SavedVariables: "..name.."DB"))
local _, entries = manifest:gsub("%.lua", "")
assert(entries == 1 and manifest:find(name..".lua",1,true))

local function boot(saved, fault)
    local function reject(_,key) error("unexpected "..key) end
    local strict = {__index=reject,__newindex=reject}
    local category, frame, ns = {}, {}, {}
    local registered, checkbox, handler, created, get, set

    local combat,waiting=false,false
    function frame:RegisterEvent(e)
        if e=="PLAYER_REGEN_ENABLED" then waiting=true; return end
        assert(e=="ADDON_LOADED" and not registered); registered=true
    end
    function frame:UnregisterEvent(e)
        if e=="PLAYER_REGEN_ENABLED" then waiting=false; return end
        assert(e=="ADDON_LOADED" and registered); registered=false
    end
    function frame:SetScript(k,v) assert(k=="OnEvent" and not handler); handler=v end
    setmetatable(frame,strict)
    local function noop() end
    local writes,points,reads=0,0,0
    local text={value="|cff40ff40[50] A New Quest|r",GetFont=function(s) return "native",s.size or 12,"" end,
        GetSpacing=function() return 1 end,GetJustifyH=function() return "LEFT" end,GetJustifyV=function() return "TOP" end}
    function text:GetText() return self.value end
    function text:GetWidth() return self.width or 240 end
    function text:SetText(v) writes=writes+1; self.value=v end
    local block={HeaderText=text,id=42}
    function block:CreateTexture(_,kind)
        assert(kind=="OVERLAY" and not self.marker)
        self.marker={SetAtlas=function(s,atlas) s.atlas=atlas end,
            SetSize=function(s,w,h) assert(w==h); s.side=w end,
            ClearAllPoints=noop,
            SetPoint=function(s,p,t,e,x,y)
                assert(p=="LEFT" and t==text)
                points=points+1
                s.anchor,s.x,s.y=e,x,y
            end,
            Show=function(s) s.shown=true end,Hide=function(s) s.shown=false end}
        return self.marker
    end
    function block:CreateFontString(_,kind)
        assert(not self.layer and kind=="OVERLAY")
        self.layer={SetPoint=noop,SetMaxLines=noop,SetTextColor=noop,SetText=text.SetText,
            GetStringHeight=function() return 12 end,
            GetUnboundedStringWidth=function(s)
                reads=reads+1
                return s.value=="[51]" and 24 or s.value=="[51]    [51]" and 64 or 150
            end,
            SetFont=noop,SetJustifyH=noop,SetJustifyV=noop,SetSpacing=noop,
            Show=function(s) s.shown=true end,Hide=function(s) s.shown=false end}
        return self.layer
    end
    local tracker={active=true}
    local panel,art={},{}
    local function sized(r,w)
        r.width=w
        function r:GetWidth() return self.width end
        function r:SetWidth(v) assert(not combat); self.width=v end
        return r
    end
    local function section(r)
        r.Header=sized({Background=sized({},274),Text=sized({},200)},260)
        return sized(r,260)
    end
    section(panel)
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
    local page, sliders = {}, {}
    function tracker:CreateTexture() error("WoW owns the tracker background") end
    function tracker:EnumerateActiveBlocks(fn) if self.active then fn(block) end end
    function tracker:MarkDirty() self.dirty=true end
    function tracker:AnchorBlock(b) assert(b==block) end
    local titleHooks=0
    local function hook(t,k,fn)
        if t==tracker and k=="EndLayout" then
            assert(not tracker.refresh)
            tracker.refresh=fn
            return
        end
        if t==text and k=="SetText" then
            titleHooks=titleHooks+1
            assert(titleHooks==1)
        else
            assert(t==tracker and k=="AnchorBlock" or t==panel and k=="AddModule")
        end
        local original=t[k]
        t[k]=function(...) original(...); fn(...) end
    end
    local border
    local env = {
        ipairs=ipairs, tostring=tostring,

        type=type, pairs=pairs, math=math, tonumber=tonumber, MelotechQuestTrackerDB=saved,
        QuestObjectiveTracker=tracker, ObjectiveTrackerFrame=panel,
        InCombatLockdown=function() return combat end,
        hooksecurefunc=hook,
        GetQuestDifficultyColor=function(n) assert(n==30 or n==58); return {r=1,g=1,b=0} end,
        DUNGEON="Donjon",
        ELITE="Élite",
        C_Texture={GetAtlasInfo=function(atlas) assert(atlas=="Dungeon" or atlas=="nameplates-icon-elite-gold"); return {} end},
        CreateAtlasMarkup=function(atlas,w,h,x,y)
            assert(w==(atlas=="Dungeon" and 18 or 15) and h==w and x==0 and y==(atlas=="Dungeon" and 3 or 2))
            return "<"..atlas..">"
        end,
        C_AddOns={GetAddOnMetadata=function(n,k) assert(n==name and k=="Version"); return "0.2.3" end},
        CreateFrame=function(kind,...)
            local id,parent,template=...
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
        CreateSecureDelegate=false, OPEN="Open", MinimalSliderWithSteppersMixin={Label={Right=1}},
        CreateSettingsButtonInitializer=function(label) assert(label=="Panel"); return page end,
        Settings=setmetatable({
            VarType={Boolean="boolean",Number="number"},
            RegisterVerticalLayoutSubcategory=function(c,t) assert(c==category and t=="Panel"); return page end,
            RegisterInitializer=function(c,p) assert(c==category and p==page) end,
            CreateSliderOptions=function(l,h,step)
                assert(step==1)
                return {SetLabelFormatter=function(s,_,f) s.format=f end}
            end,
            CreateSlider=function(c,s,o) assert(c==page); s.format=o.format end,
            RegisterVerticalLayoutCategory=function(t) assert(t=="Melotech Quest Tracker"); return category end,
            RegisterProxySetting=function(c,k,t,label,default,g,s)
                if c==page then
                    assert(t=="number")
                    sliders[label]={get=g,set=s}
                    return sliders[label]
                end
                assert(not get and c==category and k==name.."_enabled" and t=="boolean")
                assert(label=="Enabled" and default==true)
                get,set=g,s
                return g
            end,
            CreateCheckbox=function(c,b) assert(c==category and b==get and not checkbox); checkbox=true end,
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
    handler(frame,"ADDON_LOADED",name)
    assert(not registered and checkbox and ns.version=="0.2.3")
    local pos=sliders["Icon Position"]
    assert(pos.format(1)=="After Level" and pos.format(2)=="After Title")
    assert(not sliders["Background Transparency"] and env.MelotechQuestTrackerDB.transparency==nil)
    if get() then
        local width=sliders["Panel Width"]
        assert(width.get()==panel.width)
        local function checkWidth(w)
            for _,r in ipairs({panel,tracker,panel.modules[2]}) do
                assert(r.width==w and r.Header.width==w)
                assert(r.Header.Background.width==w+14 and r.Header.Text.width==w-60)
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
        set(false)
        assert(offsets.TOPLEFT==-30 and offsets.TOPRIGHT==5)
        checkWidth(260)
        assert(not border.shown)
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
            return #visible>32 and 24 or 12
        end
        local rise="[58] The Rise of the Machines (Dungeon)"
        assert(measure(rise)==24)
        text:SetText("")
        set(true)
        assert(tracker.dirty)
        tracker.dirty=false
        assert(measure(rise)==12 and block.marker.shown)
        assert(measure(rise)==12 and titleHooks==1 and not tracker.dirty)
        tracker.refresh()
        assert(measure("|cffffff00[55] The Heart of the Mountain (Dungeon)|r")==12)
        assert(measure("[58] A long quest title that really needs two lines (Dungeon)")==24)
        set(false)
        assert(tracker.dirty and measure(rise)==24 and text.value==rise)
        for _,tag in ipairs({"Dungeon","Elite","Donjon","Élite"}) do
            local atlas=(tag=="Dungeon" or tag=="Donjon") and "Dungeon" or "nameplates-icon-elite-gold"
            local original="|cffffff00[51] Secret of the Circle ("..tag..")|r"
            text.value=original
            set(true)
            tracker.refresh()
            local label="|cffffff00[51]|r |cffffffffSecret of the Circle|r"
            assert(text.value==label and block.marker.shown and block.marker.atlas==atlas)
            assert(block.marker.anchor=="LEFT" and block.marker.x>150 and block.marker.y==0)
            local function unchanged()
                writes,points,reads=0,0,0
                for i=1,100 do tracker.refresh() end
                assert(writes==0 and points==0 and reads==0)
            end
            unchanged()
            text.value=original
            tracker.refresh()
            assert(text.value==label and writes==1 and points==0)
            text.width=160
            pos.set(1); pos.set(1.5)
            assert(block.marker.anchor=="TOPLEFT" and block.marker.shown and pos.get()==1)
            local gap=text.value:match("%[51%]|r( +)|cffffffffSecret of the Circle|r$")
            assert(gap and text.value==block.layer.value and block.marker.y==-6)
            local side=atlas=="Dungeon" and 18 or 15
            assert(block.marker.side==side)
            assert(block.marker.x>24 and block.marker.x+side<24+#gap*4)
            unchanged()
            pos.set(2)
            tracker.refresh()
            assert(not block.marker.shown)
            assert(text.value==label.." <"..atlas..">" and block.layer.value==label)
            text.width=nil
            tracker.refresh()
            assert(text.value==label and block.marker.shown and block.marker.anchor=="LEFT")
            text.size=16
            tracker.refresh()
            assert(block.marker.side==(atlas=="Dungeon" and 24 or 20))
            text.size=nil
            tracker.refresh()
            assert(block.marker.side==side)
            assert(not text.value:find("|ADungeon:",1,true))
            local lookup=env.C_Texture.GetAtlasInfo
            block.id=block.id+1
            text.value=original
            env.C_Texture.GetAtlasInfo=function() return nil end
            tracker.refresh()
            assert(text.value:find("("..tag..")",1,true))
            assert(not block.marker.shown)
            env.C_Texture.GetAtlasInfo=lookup
            set(false)
            assert(text.value==original and not block.layer.shown)
        end
        set(true)
        text.value="[30+] Elite Quest (Elite)"
        tracker.refresh()
        assert(text.value=="|cffffff00[30+]|r |cffffffffElite Quest|r")
        assert(block.marker.shown and block.marker.atlas=="nameplates-icon-elite-gold")
        tracker.active=false
        tracker.refresh()
        assert(not block.layer.shown and not block.marker.shown and text.value=="[30+] Elite Quest (Elite)")
        tracker.active=true
        tracker.refresh()
        text.value="Other owner"
        set(false); set(true)
        assert(text.value=="Other owner" and not block.layer.shown)
    else
        assert(not tracker.refresh and not block.layer)
        assert(moves==0 and not border)
    end
    if fault then fault(env,frame) end
    return env.MelotechQuestTrackerDB,get,set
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
for _,key in ipairs({"SetFocus","GetBindingAction","SetOverrideBinding","Menu"}) do
    local ok,err=pcall(boot,nil,function(env,frame)
        local value
        if key=="SetFocus" then value=frame[key] else value=env[key] end
    end)
    assert(not ok and err:find("unexpected "..key,1,true))
end
print("Title colors, font layer, pooled rows, saved states and input guards passed")
