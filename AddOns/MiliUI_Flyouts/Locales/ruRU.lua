------------------------------------------------------------
-- 俄文
-- key＝英文原句；查不到就退回英文，不會空白。改 key 的時候這裡要一起改。
-- 譯文由英文原句翻譯，未經母語玩家校對；有更好的說法歡迎改。
------------------------------------------------------------
local _, ns = ...
if GetLocale() ~= "ruRU" then return end
local L = ns.L

-- 共用層（MiliUIWidgets）的語系契約：只有這四個
L["Apply"] = "Применить"
L["Okay"] = "ОК"
L["Cancel"] = "Отмена"
L["Can't change settings during combat"] = "Нельзя менять настройки в бою"

-- 插件名稱
L["MiliUI Flyouts"] = "MiliUI Выпадающие панели"
L["Default"] = "По умолчанию"

-- 啟動
L["%s is also loaded. Both would take over the same action buttons, so this add-on is standing down. Disable one of them and reload."] = "%s тоже загружен. Оба аддона захватили бы одни и те же кнопки действий, поэтому этот аддон отключается. Отключите один из них и перезагрузите интерфейс."
L["Drag a spell onto the + beside an action button to start a flyout. Type /mfly for help."] = "Перетащите заклинание на «+» рядом с кнопкой действия, чтобы создать выпадающую панель. Справка: /mfly."
L["The settings window isn't available yet."] = "Окно настроек пока недоступно."

-- 斜線指令
L["Commands:"] = "Команды:"
L["open settings"] = "открыть настройки"
L["switch profile"] = "сменить профиль"
L["status for bug reports"] = "состояние для отчёта об ошибке"
L["Profiles:"] = "Профили:"
L["Now using profile: %s"] = "Текущий профиль: %s"
L["No errors recorded"] = "Ошибок не зарегистрировано"

-- 設定檔
L["Profile names can be up to 32 characters."] = "Название профиля — не более 32 символов."
L["A profile with that name already exists."] = "Профиль с таким названием уже есть."
L["Built-in profiles can't be renamed."] = "Встроенные профили нельзя переименовать."
L["Your character's own profile can't be deleted. Use Reset to clear it."] = "Собственный профиль персонажа нельзя удалить. Очистите его кнопкой «Сброс»."
L["That profile doesn't exist."] = "Такого профиля нет."
L["That's the profile you're already using."] = "Этот профиль уже используется."
L["That isn't a valid profile name."] = "Недопустимое название профиля."

-- 動作種類（拒收的原因）
L["Flyouts take spells, items, toys, mounts, pets, equipment sets, outfits and macros."] = "В выпадающую панель можно поместить заклинания, предметы, игрушки, транспорт, питомцев, комплекты экипировки, образы и макросы."
L["Mounts, pets, equipment sets and outfits can only be added out of combat."] = "Транспорт, питомцев, комплекты экипировки и образы можно добавлять только вне боя."
L["This flyout is full."] = "Эта выпадающая панель заполнена."
L["That's already in this flyout."] = "Это уже есть в выпадающей панели."
L["This flyout fills itself."] = "Эта выпадающая панель заполняется сама."
L["The game won't tell add-ons what that is right now. Try again out of combat."] = "Сейчас игра не сообщает аддонам, что это. Попробуйте ещё раз вне боя."
L["Clear outfit"] = "Снять образ"

-- A3 編輯體驗：「+」放置格、拖曳、轉向、提示、快速鍵位綁定模式
L["That's already on this button."] = "Это уже на этой кнопке."
L["Drop here to start a flyout on this button."] = "Отпустите здесь, чтобы создать выпадающую панель на этой кнопке."
L["Drop here to add it to the end."] = "Отпустите здесь, чтобы добавить в конец."
L["Open the menu first to put it somewhere else."] = "Чтобы поставить в другое место, сначала откройте меню."
L["Drag to turn the flyout."] = "Перетащите, чтобы повернуть панель."
L["%s-drag to move it. Drag it off the menu to remove it."] = "%s+перетаскивание — переместить. Вытащите из меню, чтобы убрать."
L["Drag to move it. Drag it off the menu to remove it."] = "Перетащите, чтобы переместить. Вытащите из меню, чтобы убрать."
L["Removing this one ends the flyout."] = "Если убрать этот значок, панель исчезнет."
L["Right-click: icon, name and tooltip."] = "Правый клик: значок, название и подсказка."
L["Hints can be turned off in /mfly."] = "Подсказки отключаются в /mfly."
L["Own key: %s"] = "Своя клавиша: %s"
L["Slot key: %s"] = "Клавиша ячейки: %s"
L["Keys in this flyout follow the slot."] = "Клавиши этой панели привязаны к ячейкам."
L["Press a key to give this icon its own key."] = "Нажмите клавишу, чтобы назначить её этому значку."
L["Backspace or Delete goes back to the slot key."] = "Backspace или Delete — вернуть клавишу ячейки."
