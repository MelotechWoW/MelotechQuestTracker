local name = "MelotechQuestTracker"
local toc = assert(io.open(name..".toc"))
local manifest = toc:read("*a")
toc:close()
assert(manifest:match("## Version: 0%.1%.0") and manifest:match("## SavedVariables: "..name.."DB"))
local _, entries = manifest:gsub("%.lua", "")
assert(entries == 1 and manifest:find(name..".lua",1,true))

local function boot(saved, fault)
    local function reject(_,key) error("unexpected "..key) end
    local strict = {__index=reject,__newindex=reject}
    local category, frame, ns = {}, {}, {}
    local registered, checkbox, handler, created, get, set
    function frame:RegisterEvent(e) assert(e=="ADDON_LOADED" and not registered); registered=true end
    function frame:UnregisterEvent(e) assert(e=="ADDON_LOADED" and registered); registered=false end
    function frame:SetScript(k,v) assert(k=="OnEvent" and not handler); handler=v end
    setmetatable(frame,strict)
    local env = {
        type=type, MelotechQuestTrackerDB=saved,
        C_AddOns={GetAddOnMetadata=function(n,k) assert(n==name and k=="Version"); return "0.1.0" end},
        CreateFrame=function(kind,...)
            assert(kind=="Frame" and not created and select("#",...)==0)
            created=true
            return frame
        end,
        SmartNavigation=setmetatable({},strict),
        Settings=setmetatable({
            VarType={Boolean="boolean"},
            RegisterVerticalLayoutCategory=function(t) assert(t=="Melotech Quest Tracker"); return category end,
            RegisterProxySetting=function(c,k,t,label,default,g,s)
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
    assert(not registered and checkbox and ns.version=="0.1.0")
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
local previous={enabled=false,autoUntrack=true}
assert(boot(previous)==previous and previous.enabled==false and previous.autoUntrack)
for _,key in ipairs({"SetFocus","GetBindingAction","SetOverrideBinding","QuestObjectiveTracker","Menu"}) do
    local ok,err=pcall(boot,nil,function(env,frame)
        local value
        if key=="SetFocus" then value=frame[key] else value=env[key] end
    end)
    assert(not ok and err:find("unexpected "..key,1,true))
end
print("Options only, saved states and non-interference passed")
