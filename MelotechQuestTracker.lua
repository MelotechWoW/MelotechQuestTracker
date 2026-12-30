local name, ns = ...
ns.version = C_AddOns.GetAddOnMetadata(name, "Version")

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(self, event, addon)
    if addon ~= name then return end
    self:UnregisterEvent(event)

    if type(MelotechQuestTrackerDB) ~= "table" then MelotechQuestTrackerDB = {} end
    local db = MelotechQuestTrackerDB
    if type(db.enabled) ~= "boolean" then db.enabled = true end

    function ns.IsEnabled()
        return db.enabled
    end

    local function setEnabled(value)
        if type(value) == "boolean" and value ~= db.enabled then db.enabled = value end
    end

    local category = Settings.RegisterVerticalLayoutCategory("Melotech Quest Tracker")
    local setting = Settings.RegisterProxySetting(category, name .. "_enabled",
        Settings.VarType.Boolean, "Enabled", true, ns.IsEnabled, setEnabled)
    Settings.CreateCheckbox(category, setting)
    Settings.RegisterAddOnCategory(category)
end)
