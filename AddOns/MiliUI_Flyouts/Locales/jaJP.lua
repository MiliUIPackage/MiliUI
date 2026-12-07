------------------------------------------------------------
-- 日文
-- key＝英文原句；查不到就退回英文，不會空白。改 key 的時候這裡要一起改。
-- 譯文由英文原句翻譯，未經母語玩家校對；有更好的說法歡迎改。
------------------------------------------------------------
local _, ns = ...
if GetLocale() ~= "jaJP" then return end
local L = ns.L

-- 共用層（MiliUIWidgets）的語系契約：只有這四個
L["Apply"] = "適用"
L["Okay"] = "OK"
L["Cancel"] = "キャンセル"
L["Can't change settings during combat"] = "戦闘中は設定を変更できません"

-- 插件名稱
L["MiliUI Flyouts"] = "MiliUI フライアウト"
L["Default"] = "デフォルト"

-- 啟動
L["%s is also loaded. Both would take over the same action buttons, so this add-on is standing down. Disable one of them and reload."] = "%s も読み込まれています。どちらも同じアクションボタンを使うため、このアドオンは停止します。どちらかを無効にしてリロードしてください。"
L["Drag a spell onto the + beside an action button to start a flyout. Type /mfly for help."] = "呪文をアクションボタン横の「+」にドラッグするとフライアウトを作れます。ヘルプは /mfly と入力してください。"
L["The settings window isn't available yet."] = "設定ウィンドウはまだ用意されていません。"

-- 斜線指令
L["Commands:"] = "コマンド:"
L["open settings"] = "設定を開く"
L["switch profile"] = "プロファイルを切り替える"
L["status for bug reports"] = "不具合報告用の状態"
L["Profiles:"] = "プロファイル:"
L["Now using profile: %s"] = "使用中のプロファイル: %s"
L["No errors recorded"] = "エラーは記録されていません"

-- 設定檔
L["Profile names can be up to 32 characters."] = "プロファイル名は32文字までです。"
L["A profile with that name already exists."] = "同じ名前のプロファイルがすでにあります。"
L["Built-in profiles can't be renamed."] = "組み込みのプロファイルは名前を変更できません。"
L["Your character's own profile can't be deleted. Use Reset to clear it."] = "キャラクター専用のプロファイルは削除できません。リセットで空にしてください。"
L["That profile doesn't exist."] = "そのプロファイルはありません。"
L["That's the profile you're already using."] = "すでに使用中のプロファイルです。"
L["That isn't a valid profile name."] = "有効なプロファイル名ではありません。"

-- 動作種類（拒收的原因）
L["Flyouts take spells, items, toys, mounts, pets, equipment sets, outfits and macros."] = "フライアウトには呪文、アイテム、おもちゃ、マウント、ペット、装備セット、アウトフィット、マクロを入れられます。"
L["Mounts, pets, equipment sets and outfits can only be added out of combat."] = "マウント、ペット、装備セット、アウトフィットは戦闘中以外でのみ追加できます。"
L["This flyout is full."] = "このフライアウトはいっぱいです。"
L["That's already in this flyout."] = "すでにこのフライアウトに入っています。"
L["This flyout fills itself."] = "このフライアウトは自動で中身が入ります。"
L["The game won't tell add-ons what that is right now. Try again out of combat."] = "今はゲームがアドオンにその情報を教えてくれません。戦闘外でもう一度試してください。"
L["Clear outfit"] = "アウトフィットを解除"

-- A3 編輯體驗：「+」放置格、拖曳、轉向、提示、快速鍵位綁定模式
L["That's already on this button."] = "それはすでにこのボタンにあります。"
L["Drop here to start a flyout on this button."] = "ここにドロップすると、このボタンにフライアウトを作ります。"
L["Drop here to add it to the end."] = "ここにドロップすると、最後に追加します。"
L["Open the menu first to put it somewhere else."] = "別の位置に入れるには、先にメニューを開いてください。"
L["Drag to turn the flyout."] = "ドラッグで向きを変えます。"
L["%s-drag to move it. Drag it off the menu to remove it."] = "%s+ドラッグで移動、メニューの外へドラッグで削除。"
L["Drag to move it. Drag it off the menu to remove it."] = "ドラッグで移動、メニューの外へドラッグで削除。"
L["Removing this one ends the flyout."] = "これを外すとフライアウトは解散します。"
L["Right-click: icon, name and tooltip."] = "右クリック：アイコン、名前、ツールチップ。"
L["Hints can be turned off in /mfly."] = "ヒントは /mfly でオフにできます。"
L["Own key: %s"] = "固有キー：%s"
L["Slot key: %s"] = "スロットキー：%s"
L["Keys in this flyout follow the slot."] = "このフライアウトのキーはスロットに従います。"
L["Press a key to give this icon its own key."] = "キーを押すと、このアイコン固有のキーになります。"
L["Backspace or Delete goes back to the slot key."] = "Backspace か Delete でスロットキーに戻します。"
