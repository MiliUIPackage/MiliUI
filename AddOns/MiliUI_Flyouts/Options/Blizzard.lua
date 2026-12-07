------------------------------------------------------------
-- 暴雪「選項 > 插件」入口頁：名稱＋版本＋開啟設定按鈕（版面在共用層 BlizzOptions.lua）
-- ⚠ 字串一定要在這裡傳：共用層不查語系表（語系契約只有四個 key）
------------------------------------------------------------
local _, ns = ...

local L = ns.L

ns.BlizzCategory = ns.RegisterBlizzardCategory{
    title        = L["MiliUI Flyouts"],
    instructions = L["Use /mfly to open options"],
    versionText  = L["Version: %s"]:format(ns.VERSION),
    buttonText   = L["Open options"],
}
