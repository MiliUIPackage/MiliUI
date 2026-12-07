------------------------------------------------------------
-- 法文
-- key＝英文原句；查不到就退回英文，不會空白。改 key 的時候這裡要一起改。
-- 譯文由英文原句翻譯，未經母語玩家校對；有更好的說法歡迎改。
------------------------------------------------------------
local _, ns = ...
if GetLocale() ~= "frFR" then return end
local L = ns.L

-- 共用層（MiliUIWidgets）的語系契約：只有這四個
L["Apply"] = "Appliquer"
L["Okay"] = "OK"
L["Cancel"] = "Annuler"
L["Can't change settings during combat"] = "Impossible de modifier les réglages en combat"

-- 插件名稱
L["MiliUI Flyouts"] = "MiliUI Menus déroulants"
L["Default"] = "Par défaut"

-- 啟動
L["%s is also loaded. Both would take over the same action buttons, so this add-on is standing down. Disable one of them and reload."] = "%s est aussi chargé. Les deux prendraient le contrôle des mêmes boutons d’action, donc cet addon se met en retrait. Désactivez l’un des deux et rechargez."
L["Drag a spell onto the + beside an action button to start a flyout. Type /mfly for help."] = "Faites glisser un sort sur le + à côté d’un bouton d’action pour créer un menu déroulant. Tapez /mfly pour l’aide."
L["The settings window isn't available yet."] = "La fenêtre de réglages n’est pas encore disponible."

-- 斜線指令
L["Commands:"] = "Commandes :"
L["open settings"] = "ouvrir les réglages"
L["switch profile"] = "changer de profil"
L["status for bug reports"] = "état pour les rapports de bug"
L["Profiles:"] = "Profils :"
L["Now using profile: %s"] = "Profil utilisé : %s"
L["No errors recorded"] = "Aucune erreur enregistrée"

-- 設定檔
L["Profile names can be up to 32 characters."] = "Les noms de profil font 32 caractères au maximum."
L["A profile with that name already exists."] = "Un profil porte déjà ce nom."
L["Built-in profiles can't be renamed."] = "Les profils intégrés ne peuvent pas être renommés."
L["Your character's own profile can't be deleted. Use Reset to clear it."] = "Le profil propre au personnage ne peut pas être supprimé. Utilisez Réinitialiser pour le vider."
L["That profile doesn't exist."] = "Ce profil n’existe pas."
L["That's the profile you're already using."] = "C’est déjà le profil utilisé."
L["That isn't a valid profile name."] = "Ce n’est pas un nom de profil valide."

-- 動作種類（拒收的原因）
L["Flyouts take spells, items, toys, mounts, pets, equipment sets, outfits and macros."] = "Les menus déroulants acceptent sorts, objets, jouets, montures, mascottes, ensembles d’équipement, tenues et macros."
L["Mounts, pets, equipment sets and outfits can only be added out of combat."] = "Les montures, mascottes, ensembles d’équipement et tenues ne peuvent être ajoutés qu’hors combat."
L["This flyout is full."] = "Ce menu déroulant est plein."
L["That's already in this flyout."] = "C’est déjà dans ce menu déroulant."
L["This flyout fills itself."] = "Ce menu déroulant se remplit tout seul."
L["The game won't tell add-ons what that is right now. Try again out of combat."] = "Le jeu ne permet pas aux addons de savoir ce que c’est pour le moment. Réessayez hors combat."
L["Clear outfit"] = "Retirer la tenue"

-- A3 編輯體驗：「+」放置格、拖曳、轉向、提示、快速鍵位綁定模式
L["That's already on this button."] = "C’est déjà sur ce bouton."
L["Drop here to start a flyout on this button."] = "Déposez ici pour créer un menu déroulant sur ce bouton."
L["Drop here to add it to the end."] = "Déposez ici pour l’ajouter à la fin."
L["Open the menu first to put it somewhere else."] = "Ouvrez d’abord le menu pour le placer ailleurs."
L["Drag to turn the flyout."] = "Faites glisser pour orienter le menu."
L["%s-drag to move it. Drag it off the menu to remove it."] = "%s-glisser pour déplacer. Glissez hors du menu pour retirer."
L["Drag to move it. Drag it off the menu to remove it."] = "Glissez pour déplacer. Glissez hors du menu pour retirer."
L["Removing this one ends the flyout."] = "Retirer celui-ci supprime le menu déroulant."
L["Right-click: icon, name and tooltip."] = "Clic droit : icône, nom et infobulle."
L["Hints can be turned off in /mfly."] = "Les astuces peuvent être désactivées dans /mfly."
L["Own key: %s"] = "Touche propre : %s"
L["Slot key: %s"] = "Touche d’emplacement : %s"
L["Keys in this flyout follow the slot."] = "Les touches de ce menu suivent l’emplacement."
L["Press a key to give this icon its own key."] = "Appuyez sur une touche pour donner à cette icône sa propre touche."
L["Backspace or Delete goes back to the slot key."] = "Retour arrière ou Suppr rétablit la touche d’emplacement."
