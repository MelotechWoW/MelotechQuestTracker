-- Optional host simulation. No timing threshold in the correctness suite.
if jit then jit.off() end
local boot=assert(loadfile(".tools/tests.lua"))("benchmark")
local function report(label,fn)
    for i=1,50 do fn() end
    collectgarbage("collect")
    collectgarbage("stop")
    local start=collectgarbage("count")
    for i=1,100 do fn() end
    local heap=(collectgarbage("count")-start)/100
    collectgarbage("restart")
    local samples={}
    for i=1,21 do
        local t=os.clock()
        for j=1,1000 do fn() end
        samples[i]=(os.clock()-t)*1000
    end
    table.sort(samples)
    print(("%s median %.2f us, p95 %.2f us, %.3f KiB/cycle"):format(label,samples[11],samples[20],heap))
end

local function run(tracker,block,text,set)
    local rows={}
    for i=1,12 do
        local title={}
        for k,v in pairs(text) do title[k]=v end
        rows[i]={id=i,HeaderText=title,CreateFontString=block.CreateFontString,
            raw="|cffffff00[51] Quest "..i.." (Dungeon)|r"}
    end
    function tracker:EnumerateActiveBlocks(fn)
        for i=1,#rows do fn(rows[i]) end
    end
    local function cycle()
        for i=1,#rows do
            local row=rows[i]
            tracker:AnchorBlock(row)
            row.HeaderText:SetText(row.raw)
        end
        tracker.refresh()
    end
    cycle()
    for _,r in ipairs(rows) do assert(r.HeaderText.value:find("|cffa6deff",1,true)) end
    report("Unchanged layout",tracker.refresh)
    report("12 titles",cycle)
    report("8 x 12 titles",function() for i=1,8 do cycle() end end)
    set(false)
    for _,r in ipairs(rows) do assert(r.HeaderText.value==r.raw and not r.layer.shown) end
    report("Disabled 12 titles",cycle)
end
report("Empty harness",function() end)
boot({useTitleColors=true},nil,run)
