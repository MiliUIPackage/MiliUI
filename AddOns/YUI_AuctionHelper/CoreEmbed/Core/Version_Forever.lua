do
    local addonName = ...
    local state = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[addonName]
    if state and not state.loadCore then
        return
    end
end
local _, YUI = ...

YUI.GameVersion = "Forever"
YUI.IsForever = true
YUI.IsRetail = false
YUI.IsMists = false
YUI.IsWrath = false
