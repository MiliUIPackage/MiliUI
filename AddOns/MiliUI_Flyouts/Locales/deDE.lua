------------------------------------------------------------
-- 德文
-- key＝英文原句；查不到就退回英文，不會空白。改 key 的時候這裡要一起改。
-- 譯文由英文原句翻譯，未經母語玩家校對；有更好的說法歡迎改。
------------------------------------------------------------
local _, ns = ...
if GetLocale() ~= "deDE" then return end
local L = ns.L

-- 共用層（MiliUIWidgets）的語系契約：只有這四個
L["Apply"] = "Übernehmen"
L["Okay"] = "OK"
L["Cancel"] = "Abbrechen"
L["Can't change settings during combat"] = "Im Kampf können keine Einstellungen geändert werden"

-- 插件名稱
L["MiliUI Flyouts"] = "MiliUI Ausklappleisten"
L["Default"] = "Standard"

-- 啟動
L["%s is also loaded. Both would take over the same action buttons, so this add-on is standing down. Disable one of them and reload."] = "%s ist ebenfalls geladen. Beide würden dieselben Aktionstasten übernehmen, daher bleibt dieses Addon inaktiv. Deaktiviere eines von beiden und lade neu."
L["Drag a spell onto the + beside an action button to start a flyout. Type /mfly for help."] = "Ziehe einen Zauber auf das + neben einer Aktionstaste, um eine Ausklappleiste anzulegen. Hilfe mit /mfly."
L["The settings window isn't available yet."] = "Das Einstellungsfenster ist noch nicht verfügbar."

-- 斜線指令
L["Commands:"] = "Befehle:"
L["open settings"] = "Einstellungen öffnen"
L["switch profile"] = "Profil wechseln"
L["status for bug reports"] = "Status für Fehlerberichte"
L["Profiles:"] = "Profile:"
L["Now using profile: %s"] = "Aktives Profil: %s"
L["No errors recorded"] = "Keine Fehler aufgezeichnet"

-- 設定檔
L["Profile names can be up to 32 characters."] = "Profilnamen dürfen höchstens 32 Zeichen lang sein."
L["A profile with that name already exists."] = "Ein Profil mit diesem Namen existiert bereits."
L["Built-in profiles can't be renamed."] = "Eingebaute Profile können nicht umbenannt werden."
L["Your character's own profile can't be deleted. Use Reset to clear it."] = "Das eigene Profil des Charakters kann nicht gelöscht werden. Leere es mit „Zurücksetzen“."
L["That profile doesn't exist."] = "Dieses Profil existiert nicht."
L["That's the profile you're already using."] = "Dieses Profil verwendest du bereits."
L["That isn't a valid profile name."] = "Das ist kein gültiger Profilname."

-- 動作種類（拒收的原因）
L["Flyouts take spells, items, toys, mounts, pets, equipment sets, outfits and macros."] = "Ausklappleisten nehmen Zauber, Gegenstände, Spielzeuge, Reittiere, Haustiere, Ausrüstungssets, Outfits und Makros auf."
L["Mounts, pets, equipment sets and outfits can only be added out of combat."] = "Reittiere, Haustiere, Ausrüstungssets und Outfits können nur außerhalb des Kampfes hinzugefügt werden."
L["This flyout is full."] = "Diese Ausklappleiste ist voll."
L["That's already in this flyout."] = "Das ist bereits in dieser Ausklappleiste."
L["This flyout fills itself."] = "Diese Ausklappleiste füllt sich selbst."
L["The game won't tell add-ons what that is right now. Try again out of combat."] = "Das Spiel verrät Addons gerade nicht, was das ist. Versuche es außerhalb des Kampfes erneut."
L["Clear outfit"] = "Outfit entfernen"

-- A3 編輯體驗：「+」放置格、拖曳、轉向、提示、快速鍵位綁定模式
L["That's already on this button."] = "Das liegt bereits auf diesem Button."
L["Drop here to start a flyout on this button."] = "Hier ablegen, um auf diesem Button eine Ausklappleiste zu erstellen."
L["Drop here to add it to the end."] = "Hier ablegen, um es ans Ende anzufügen."
L["Open the menu first to put it somewhere else."] = "Für eine andere Position zuerst das Menü öffnen."
L["Drag to turn the flyout."] = "Ziehen, um die Ausklappleiste zu drehen."
L["%s-drag to move it. Drag it off the menu to remove it."] = "%s-Ziehen verschiebt. Aus dem Menü ziehen entfernt."
L["Drag to move it. Drag it off the menu to remove it."] = "Ziehen verschiebt. Aus dem Menü ziehen entfernt."
L["Removing this one ends the flyout."] = "Ohne dieses Symbol löst sich die Ausklappleiste auf."
L["Right-click: icon, name and tooltip."] = "Rechtsklick: Symbol, Name und Tooltip."
L["Hints can be turned off in /mfly."] = "Hinweise lassen sich unter /mfly ausschalten."
L["Own key: %s"] = "Eigene Taste: %s"
L["Slot key: %s"] = "Platztaste: %s"
L["Keys in this flyout follow the slot."] = "Tasten dieser Ausklappleiste richten sich nach dem Platz."
L["Press a key to give this icon its own key."] = "Drücke eine Taste, um diesem Symbol eine eigene Taste zu geben."
L["Backspace or Delete goes back to the slot key."] = "Rücktaste oder Entf stellt die Platztaste wieder her."
