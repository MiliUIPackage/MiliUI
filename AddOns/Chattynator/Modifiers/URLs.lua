-- Only the patterns (c) tannerng
local patterns = {
  -- X://Y most urls
  "%f[%S]([\"']?)(%a[%w+.-]+://[^%s\"']+)",
  -- www.X.Y domain and path
  "%f[%S]([\"']?)(www%.[-%w_%%]+%.(%a%a+)/[^%s\"']+)",
  -- www.X.Y domain
  "%f[%S]([\"']?)(www%.[-%w_%%]+%.(%a%a+))",
}

---@class addonTableChattynator
local addonTable = select(2, ...)

local substitution = "%1|cff149bfd|Haddon:chattynatorurllink:%2|h[%2]|h|r"
local function URLs(data)
  if data.text:find("%swww%.") or data.text:find("://") then
    data.text = data.text:gsub(patterns[1], substitution)
    data.text = data.text:gsub(patterns[2], substitution)
    data.text = data.text:gsub(patterns[3], substitution)
  end
end

function addonTable.Modifiers.InitializeURLs()
  if addonTable.Config.Get(addonTable.Config.Options.LINK_URLS) then
    addonTable.Messages:AddLiveModifier(URLs)
  end
  addonTable.CallbackRegistry:RegisterCallback("SettingChanged", function(_, settingName)
    if settingName == addonTable.Config.Options.LINK_URLS then
      if addonTable.Config.Get(addonTable.Config.Options.LINK_URLS) then
        addonTable.Messages:AddLiveModifier(URLs)
      else
        addonTable.Messages:RemoveLiveModifier(URLs)
      end
    end
  end)
end

EventRegistry:RegisterCallback("SetItemRef", function(_, link)
  local url = link:match("^addon:chattynatorurllink:(.*)")
  if url then
    addonTable.Dialogs.ShowCopy(url)
  end
end)
