------------------------------------------------------------
-- 西班牙文（esES／esMX 共用）
-- key＝英文原句；查不到就退回英文，不會空白。改 key 的時候這裡要一起改。
-- 譯文由英文原句翻譯，未經母語玩家校對；有更好的說法歡迎改。
------------------------------------------------------------
local _, ns = ...
if GetLocale() ~= "esES" and GetLocale() ~= "esMX" then return end
local L = ns.L

-- 共用層（MiliUIWidgets）的語系契約：只有這四個
L["Apply"] = "Aplicar"
L["Okay"] = "Aceptar"
L["Cancel"] = "Cancelar"
L["Can't change settings during combat"] = "No se pueden cambiar los ajustes en combate"

-- 插件名稱
L["MiliUI Flyouts"] = "MiliUI Menús desplegables"
L["Default"] = "Predeterminado"

-- 啟動
L["%s is also loaded. Both would take over the same action buttons, so this add-on is standing down. Disable one of them and reload."] = "%s también está cargado. Ambos tomarían el control de los mismos botones de acción, así que este addon se queda en pausa. Desactiva uno de los dos y recarga."
L["Drag a spell onto the + beside an action button to start a flyout. Type /mfly for help."] = "Arrastra un hechizo al + junto a un botón de acción para crear un menú desplegable. Escribe /mfly para ver la ayuda."
L["The settings window isn't available yet."] = "La ventana de ajustes aún no está disponible."

-- 斜線指令
L["Commands:"] = "Comandos:"
L["open settings"] = "abrir los ajustes"
L["switch profile"] = "cambiar de perfil"
L["status for bug reports"] = "estado para informes de errores"
L["Profiles:"] = "Perfiles:"
L["Now using profile: %s"] = "Perfil en uso: %s"
L["No errors recorded"] = "No hay errores registrados"

-- 設定檔
L["Profile names can be up to 32 characters."] = "Los nombres de perfil pueden tener hasta 32 caracteres."
L["A profile with that name already exists."] = "Ya existe un perfil con ese nombre."
L["Built-in profiles can't be renamed."] = "Los perfiles integrados no se pueden renombrar."
L["Your character's own profile can't be deleted. Use Reset to clear it."] = "El perfil propio del personaje no se puede borrar. Usa Restablecer para vaciarlo."
L["That profile doesn't exist."] = "Ese perfil no existe."
L["That's the profile you're already using."] = "Ya estás usando ese perfil."
L["That isn't a valid profile name."] = "Ese no es un nombre de perfil válido."

-- 動作種類（拒收的原因）
L["Flyouts take spells, items, toys, mounts, pets, equipment sets, outfits and macros."] = "Los menús desplegables aceptan hechizos, objetos, juguetes, monturas, mascotas, equipamientos, atuendos y macros."
L["Mounts, pets, equipment sets and outfits can only be added out of combat."] = "Las monturas, mascotas, equipamientos y atuendos solo se pueden añadir fuera de combate."
L["This flyout is full."] = "Este menú desplegable está lleno."
L["That's already in this flyout."] = "Eso ya está en este menú desplegable."
L["This flyout fills itself."] = "Este menú desplegable se llena solo."
L["The game won't tell add-ons what that is right now. Try again out of combat."] = "Ahora mismo el juego no deja que los addons sepan qué es eso. Vuelve a intentarlo fuera de combate."
L["Clear outfit"] = "Quitar atuendo"

-- A3 編輯體驗：「+」放置格、拖曳、轉向、提示、快速鍵位綁定模式
L["That's already on this button."] = "Eso ya está en este botón."
L["Drop here to start a flyout on this button."] = "Suelta aquí para crear un menú desplegable en este botón."
L["Drop here to add it to the end."] = "Suelta aquí para añadirlo al final."
L["Open the menu first to put it somewhere else."] = "Para ponerlo en otro lugar, abre primero el menú."
L["Drag to turn the flyout."] = "Arrastra para girar el menú desplegable."
L["%s-drag to move it. Drag it off the menu to remove it."] = "%s-arrastrar para mover. Arrástralo fuera del menú para quitarlo."
L["Drag to move it. Drag it off the menu to remove it."] = "Arrastra para mover. Arrástralo fuera del menú para quitarlo."
L["Removing this one ends the flyout."] = "Si quitas este, el menú desplegable desaparece."
L["Right-click: icon, name and tooltip."] = "Clic derecho: icono, nombre y descripción."
L["Hints can be turned off in /mfly."] = "Las ayudas se pueden desactivar en /mfly."
L["Own key: %s"] = "Tecla propia: %s"
L["Slot key: %s"] = "Tecla de casilla: %s"
L["Keys in this flyout follow the slot."] = "Las teclas de este menú siguen a la casilla."
L["Press a key to give this icon its own key."] = "Pulsa una tecla para darle a este icono su propia tecla."
L["Backspace or Delete goes back to the slot key."] = "Retroceso o Supr vuelve a la tecla de casilla."
