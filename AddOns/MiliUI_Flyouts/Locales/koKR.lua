------------------------------------------------------------
-- 韓文
-- key＝英文原句；查不到就退回英文，不會空白。改 key 的時候這裡要一起改。
-- 譯文由英文原句翻譯，未經母語玩家校對；有更好的說法歡迎改。
------------------------------------------------------------
local _, ns = ...
if GetLocale() ~= "koKR" then return end
local L = ns.L

-- 共用層（MiliUIWidgets）的語系契約：只有這四個
L["Apply"] = "적용"
L["Okay"] = "확인"
L["Cancel"] = "취소"
L["Can't change settings during combat"] = "전투 중에는 설정을 바꿀 수 없습니다"

-- 插件名稱
L["MiliUI Flyouts"] = "MiliUI 펼침 단축바"
L["Default"] = "기본값"

-- 啟動
L["%s is also loaded. Both would take over the same action buttons, so this add-on is standing down. Disable one of them and reload."] = "%s 애드온도 불러와져 있습니다. 둘 다 같은 행동 단축 버튼을 차지하므로 이 애드온은 작동을 멈춥니다. 하나를 끄고 다시 불러오세요."
L["Drag a spell onto the + beside an action button to start a flyout. Type /mfly for help."] = "주문을 행동 단축 버튼 옆의 +에 끌어다 놓으면 펼침 목록이 만들어집니다. 도움말은 /mfly 를 입력하세요."
L["The settings window isn't available yet."] = "설정 창은 아직 준비되지 않았습니다."

-- 斜線指令
L["Commands:"] = "명령어:"
L["open settings"] = "설정 열기"
L["switch profile"] = "프로필 전환"
L["status for bug reports"] = "버그 제보용 상태"
L["Profiles:"] = "프로필:"
L["Now using profile: %s"] = "현재 프로필: %s"
L["No errors recorded"] = "기록된 오류가 없습니다"

-- 設定檔
L["Profile names can be up to 32 characters."] = "프로필 이름은 최대 32자입니다."
L["A profile with that name already exists."] = "같은 이름의 프로필이 이미 있습니다."
L["Built-in profiles can't be renamed."] = "기본 프로필은 이름을 바꿀 수 없습니다."
L["Your character's own profile can't be deleted. Use Reset to clear it."] = "캐릭터 전용 프로필은 삭제할 수 없습니다. 초기화로 비우세요."
L["That profile doesn't exist."] = "그런 프로필이 없습니다."
L["That's the profile you're already using."] = "이미 사용 중인 프로필입니다."
L["That isn't a valid profile name."] = "올바른 프로필 이름이 아닙니다."

-- 動作種類（拒收的原因）
L["Flyouts take spells, items, toys, mounts, pets, equipment sets, outfits and macros."] = "펼침 목록에는 주문, 아이템, 장난감, 탈것, 애완동물, 장비 구성, 형상 세트, 매크로를 넣을 수 있습니다."
L["Mounts, pets, equipment sets and outfits can only be added out of combat."] = "탈것, 애완동물, 장비 구성, 형상 세트는 전투 중이 아닐 때만 넣을 수 있습니다."
L["This flyout is full."] = "이 펼침 목록은 가득 찼습니다."
L["That's already in this flyout."] = "이미 이 펼침 목록에 있습니다."
L["This flyout fills itself."] = "이 펼침 목록은 자동으로 채워집니다."
L["The game won't tell add-ons what that is right now. Try again out of combat."] = "지금은 게임이 애드온에 그 정보를 알려 주지 않습니다. 전투가 끝난 뒤 다시 시도하세요."
L["Clear outfit"] = "형상 해제"

-- A3 編輯體驗：「+」放置格、拖曳、轉向、提示、快速鍵位綁定模式
L["That's already on this button."] = "이미 이 버튼에 있습니다."
L["Drop here to start a flyout on this button."] = "여기에 놓으면 이 버튼에 펼침 목록을 만듭니다."
L["Drop here to add it to the end."] = "여기에 놓으면 맨 끝에 추가합니다."
L["Open the menu first to put it somewhere else."] = "다른 위치에 넣으려면 먼저 메뉴를 여세요."
L["Drag to turn the flyout."] = "끌어서 방향을 바꿉니다."
L["%s-drag to move it. Drag it off the menu to remove it."] = "%s-끌기로 이동, 메뉴 밖으로 끌면 제거합니다."
L["Drag to move it. Drag it off the menu to remove it."] = "끌어서 이동, 메뉴 밖으로 끌면 제거합니다."
L["Removing this one ends the flyout."] = "이것을 빼면 펼침 목록이 해체됩니다."
L["Right-click: icon, name and tooltip."] = "오른쪽 클릭: 아이콘, 이름, 툴팁."
L["Hints can be turned off in /mfly."] = "도움말은 /mfly에서 끌 수 있습니다."
L["Own key: %s"] = "고유 키: %s"
L["Slot key: %s"] = "칸 키: %s"
L["Keys in this flyout follow the slot."] = "이 펼침 목록의 키는 칸을 따라갑니다."
L["Press a key to give this icon its own key."] = "키를 누르면 이 아이콘의 고유 키가 됩니다."
L["Backspace or Delete goes back to the slot key."] = "Backspace 또는 Delete로 칸 키로 되돌립니다."
