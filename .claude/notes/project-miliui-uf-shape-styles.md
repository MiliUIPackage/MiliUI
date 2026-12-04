---
name: project-miliui-uf-shape-styles
description: MUF 形狀樣式（2026-12-01 使用者從八款草稿裡全選）：分三批做；1a 共用地基 Core/Shapes.lua（端蓋遮罩、襯底、三段陰影、frame.decor、斜切底板）＋斜切 slant、膠囊 pill；後續批次與未實機的地方
metadata:
  node_type: memory
  type: project
  originSessionId: 85efe53f-c3d0-4584-ad7d-a4ee2700ea06
  modified: 2026-12-02T02:44:19.740Z
---

2026-12-01 使用者看了八款新樣式草稿（斜切、膠囊、霓虹、朱印、紋章、水彩、像素、新粗獷），回「八款都做」。分三批：
1a 地基＋斜切／膠囊（已合 master）→ 1b 像素／新粗獷（已合 master）→ 2 霓虹／紋章（已合 master）→ 3 朱印／水彩（已合 master，素材技能 `miliui-uf-craft-textures`，貼圖 256 寬，見 [[feedback-texture-size-256]]）。八款全部完成。

**1a 的地基（`Core/Shapes.lua`）**：
- **端蓋遮罩**：條／頭像／文字底板的兩端各掛一張（`shape-slant-end.png`、`shape-pill-end.png`，CLAMPTOWHITE），取交集＝形狀，長度怎麼變都不變形。
  遮罩建在每張貼圖自己的框上（`tex:GetParent()`），錨在元件矩形。斜切 K＝0.36、端蓋寬 K·h；膠囊端蓋寬 h/2。圖由技能 `miliui-uf-shape-textures` 產生。
- 血條要掛遮罩的貼圖：兩種底色、填充（含漸染四層，第一次上色後 Extend 補掛）、缺血暗化、吸收盾兩條、治療吸收、治療預估、溢盾光暈兩張、最大生命值損失段、刻度線。超出距離的暗色遮罩（Core/Visibility.lua）也裁。
- **襯底**（形狀的邊框）：邊框色純色貼圖、同形狀、外擴 `Media.BorderInset()`；**斜切左右外擴 t(√(1＋K²)＋K)≈1.42t**，斜邊才跟上下一樣粗。
- **柔和陰影**：`shape-shadow-soft.png`（正圓）三段拼，PAD 0.5、往下 2、alpha 0.5。
- **frame.decor**：樣式的幾何小塊（斜切的速度線），color "unit" 跟著血條填充色（Health 的 ApplyColors 呼叫 `Shapes.TintUnitDecor`，秘密值只傳不讀）。速度線層級 3（在驅散光暈 2 之上）。
- **文字底板 boxStyle "slant"**：斜切底板＋強調色斜條、不畫邊框。頭像 shape "slant"（強制 2D）、ring "white"、shadow "soft"。
- 非方形頭像一律走 2D、不進 BodyBounds。MiniBuild 照抄主框條的形狀與名字底板樣式，斜切時兩條左斜邊接成同一條線。

**數字**：斜切大框 220×46（頭像矩形 58、名牌 110、百分比 17 號）、窄框 150×32、隊伍 160×30（隊長 x12、團標 x8 收進斜切頭像）。膠囊大框 220×46：**血條不伸進頭像底下**（2026-12-01 實機回饋：原本 x 28、前 9% 填充藏在頭像後面殘血看起來是空的，滑鼠框也從頭像上劃過）⇒ 條的左緣＝頭像＋白圈＋2（大框 50、窄框／隊伍 36），兩條左緣對齊、頭像層級回 3。

**實機回報（2026-12-01）**：斜切／膠囊只有**左端**蓋生效，右端與鏡像都沒切到。翻過座標的遮罩全滅 ⇒ 改成每個方向一張預翻的圖（`shape-*-end-r/-ml/-mr.png`、`CAP_FILE[形狀][鏡像]`，texcoord 一律不翻），**實機確認兩端都正常**（見 [[wow-masktexture-texcoord-flip]]；中間一度以為沒修好，是使用者的永恆版那份沒拉最新檔）。探針已刪。

**1b**：分格 segments（一張 REPEAT 遮罩 shape-segmask-8，節距 p＝W÷(n−1/8)）、panelStyle "pixel"（純色拼缺角框＋斜面）、粗外框 outline（矩形也走襯底，BodyBounds 外擴 outline）、硬陰影 hard、頭像 inset／ring "pixel"、文字底板 brutal／brutalDark。`L["Segments"]` 早就是刻度線的 key ⇒ 分格用 `L["Segmented"]`。新粗獷的讓位：某某的目標往右推 8、寵物的目標抬 3。暗色背景上新粗獷的黑框黑影看不見（外框色跟邊框色、影子固定黑）。

**第二批**：霓虹 panelStyle "neon"（切角遮罩 tl/br、鏡像 tr/bl；掃描線平鋪；外框只畫外圈不墊整塊——內填半透明；光暈 BuildOuterGlow 加 anchor）、
血條 spark（錨在填充貼圖上）、頭像 shape "shield"、outlineColor（"unit" 或色）、文字底板 ribbon（燕尾端蓋、單位色＋黑 0.45、襯底左右外擴 t(√(1＋k²)＋k)、k 0.8）、decor diamond。
`Shapes.RegisterUnitTint` 統一單位色。**（歷史）Styles.lua 主 chunk 曾撞到 Lua 200 個 local 上限**，所以 `Neon`／`Herald`／`Craft`／`Ow` 是收進表的寫法；2026-12-04 已拆成 `Core/Styles/` 多檔（見 [[project-miliui-uf-party-styles]]），上限不再是問題，但那些表別的檔也在用，別改回 local。

**實機回饋後的修正（DB v33）**：非方形頭像（圓／斜切／盾）層級墊到細線之上（`ns.HIGHLIGHT_LEVEL ＋ 1`），滑鼠框／選取框不會從頭像上劃過；
像素頭像 `inset ＝ p`（像素框的斜面亮線畫在框內那一圈，不縮會被頭像蓋掉）；膠囊與像素的已套用存檔由 v33 值閘遷移補上（離線驗過：舊版存檔遷移後跟新版 Build 一致）。
像素框的光影是「左上亮」、目標框不鏡像——草稿就是這樣，使用者 2026-12-01 決定**維持左上亮**（不鏡像）。

**像素頭像對齊（2026-12-01 實機「沒對上」）**：頭像原本在 (4, 4)、像素框外擴 p 壓在面板斜面（p..2p）上 ⇒ 改 PX ＝ 3p、邊長 H − 6p（大框 6／36、窄框與隊伍 4.5／23），頭像框從斜面內緣起；大框施法條仍照面板內緣 2p。**沒做遷移**（使用者：沒發佈、遷移先問，見 [[feedback-ask-before-migration]]）⇒ 舊存檔要重新套用一次。

**兩個實機才炸的 bug（2026-12-01 修）**：
- 像素／霓虹／紋章的血條 `bgLevel = nil` 想拿掉獨立底色框，但預設值（玩家／目標／寵物／隊伍）有 bgLevel 2，**重載時 MergeDefaults 補回來**⇒ 底色框跟填充同層 2，隊伍框整條看不到填充。改寫 `false`（nil-merge 不補 false；讀的地方都是 `if`／tonumber）。
- MiniBuild `DeepCopy(hhp.outlineColor)`：大部分樣式外框色是 nil，共用層 DeepCopy(nil) 報錯 ⇒ 「全部套用」建迷你框時中斷、整批沒套（霓虹實機回報）。離線工具的假 DeepCopy 吃得下 nil 所以沒抓到；muf_dump 現在載真的 MiliUIDB，並印「存檔來回」警告。

**第三批（2026-12-01）**：
- 朱印 seal：方形頭像＋印章框（ring "seal"，邊長 ＝ 頭像 ÷ (inner ＋ SEAL_OVERLAP)，兩者的和維持 ≈ 0.848 讓 39 的頭像配 46 的印章貼滿框高；2026-12-01 換斑駁版 0.7574 ＋ 0.09，舊圖 0.7982 ＋ 0.05；色 frame.inkAccent，可 3D）、宣紙名條（boxStyle "paper"，保留紙色、新鍵 boxPadR 讓出同一行的百分比）、毛筆條（shape "brush"，整張遮罩 craft-brush.png，從 ink-stroke.png 衍生、濃墨主幹 88%、不補 1px 襯底 `Shapes.AutoBacking`）。目標側名字用不上難度色的 `[level][classification] [name]`（米色紙上黃字看不見）。
- **毛筆的起筆一律在填充的起點**（`Shapes.BarFlip`：shape brush 時看 fillDirection、不看 shapeFlip）。計畫與草稿原本是起筆在頭像側，但目標框預設從左往右填 ⇒ 填充從飛白長起、殘血只剩幾絲有色。
- 水彩 watercolor：走 Core/Ink.lua（frame.ink "watercolor"、`M.INK.watercolor` 寫在 Media.lua 的 CRAFT 段，不能寫進 ink build.py 整段照貼的 M.INK）；color "unit"（RegisterUnitTint key "ink"）、alphaScale 0.78、沒圓形頭像換 small（翻過來貼、bleed 8）。頭像側用 INK_RIGHT（寵物在右、pet anchor x −20），「某某的目標」走 InkAnchor，但**不進 INK_STYLE**（那張表還管 InkBossFix）。
- Styles.lua 新常數與函式全收進 `Craft` 表（main chunk local 211 → 212）。

**第三批實機（2026-12-01）**：使用者全部確認「很 ok」（毛筆遮罩拉伸、印章壓 3D 模型、宣紙小字、樣式庫示意圖），毛筆條粗細維持現狀（主幹約條高七成五）。

**膠囊／水彩的圓頭施法條（2026-12-01 使用者指定位置：名字那一行正上方、跟條那一欄等寬、左右圓頭、光環要讓）**：
施法條支援形狀了（Elements/Castbar.lua：`edb.shape` 走 `Shapes.ApplyBar(f, edb, targets, f, nil, 0)`，第六個參數 baseLevel 0 ⇒ 襯底畫在施法條自己的 BACKGROUND −7，
照 edb.level 會建到覆蓋層底下；火花不掛遮罩）、圖示可以是圓形（`icon.shape "circle"`＋`ringWidth`，白圈＝套圓形遮罩的白色貼圖、圖示內縮套圓形遮罩）。
排法 `Styles.RoundCastbar`（掛在 Styles 上：main chunk local 上限）：圖示就是頭像那一側的圓頭（直徑＝條高）、填充不透明（barAlpha 1）、showSpark 寫 false（不寫 nil）。
大框高 13、下緣離框頂 3（y 16）⇒ 減益列 y 20（水彩目標的減益列左緣對齊施法條 6）；膠囊團標 31 → 28 讓開施法條左緣 50；專注高 11、y 13；
寵物（上方是寵物的目標）與隊伍（上方是減益列）只蓋名字那一行、隊伍讓開職責圖示；首領照 BossFix 在框下方、秒數讓開圓頭。
膠囊帶柔和陰影（只蓋名字行的不帶）、水彩帶白色外框 1。**DB v34 遷移**（使用者要求：套用中的是這兩款就要遷移）：只動 udb.style 是這兩款的單位，
值閘＝施法條矩形還是 v33 樣式給的（表 OLD）、減益列還在 (0, 4)、膠囊團標 x 還是 31／169；新值一律從 `Styles.Build` 拿（＝重新套用），保留清單的鍵與文字顏色不碰。
離線驗過（舊版 Build → 遷移 → 等於新版 Build、拖過的不動，45 項）。未實機。

**鬥陣特攻 `ow`（2026-12-01，未實機）**：使用者要「OW2 介面、精心雕琢」，看草稿後「A／B 都要」→ 改成**一個樣式、套用彈窗挑變體**
（`Styles.OPTIONS.ow` 的 `variant`：float 浮空／panel 底板；builder 讀 `choices.variant`）。配色不破例（照玩家的職業色）、點綴固定 OW 橘、名稱用「鬥陣特攻」。
- 全部斜邊同一斜率 K、一律「/」不鏡像（目標側只搬頭像）；內容夾在兩條 K 斜線之間（條 x ＝ L(條底)、w ＝ R(條頂) − L(條底)）。浮空款遠端線玩家側過 (W, H − mb)、
  目標側過 (0, mb)，對框中心點對稱 ⇒ 兩框的條等長。B 款底板是 frame.decor（不是 frame.panel ⇒ 不進視覺框體）＋上緣 decor `hairline`（P.Pixel(1)）。
- 新共用能力：條形狀 `pips`（整張遮罩，預產 12 種寬高比 `shape-pips-*.png`、`Shapes.PipsFile` 挑最近；**不用 REPEAT＋端蓋，因為一張貼圖會掛到三張遮罩**）、
  `shadowAlpha`（硬陰影透明度，魔力小條的 look 也要抄）、boxStyle `chip`（等級白籤）、`pipRim`（空格上緣亮線，clip 的 ARTWORK 1，扣血暗化在 ARTWORK 0）、
  `edgeCut`（斜的前緣，只對 pips）。「某某的目標」走 MiniBuild 最後的 `Ow.MiniFix`（主框血條帶 edgeCut 才進；A／B 看主框 decor 有沒有 hairline）。
- **斜的前緣要「補」不能「切」**：子代理第一版在填充前緣掛端蓋把三角切掉 ⇒ 斜邊頂點永遠比血量少 K·h（大框約 3%），殘血 3% 以下整條看起來是空的（驗收出圖抓到）。
  改成 StatusBar 在長過去那端讓出 K·h（FitBar）、前緣外接一塊同色楔形（EdgeWedge）只留斜邊內側的三角 ⇒ 0／1 剛好疊在條兩端的斜邊上、比例正確；
  吸收盾兩條與治療吸收同一套，治療預估只在近端掛反向端蓋，扣血暗化在 f.bar 底下不用動。
- **第二版（同日，使用者給了三張 OW 截圖；做完後使用者要「第二版獨立一個樣式」⇒ 第一版留在 `ow`（表 Ow）、六角版是 `ow2`（表 OwHex）；使用者定名「鬥陣特攻（矩形頭像）」「鬥陣特攻（六角頭像）」，共用 Styles.OPTIONS 的變體、MiniBuild 看主框頭像是不是 hex 分流）**：頭像改**尖頂六角**（`shape "hex"` 整張遮罩）＋`ring "hex"`（灰階環圖 × 單位色＝職業色框，內 ÷ 外 0.8384）＋框外柔光（子框層級 1、單位色 0.55，凸出 0.1 × 外框高）；
  等級照 OW1 做成六角底部尖角上的深色小牌（boxStyle `badge`、文字 level 22 壓過頭像）；名牌＝白底「/」斜牌只放名字（boxStyle chip）；大框數字「[curhp] / [maxhp]」兩個字串、接縫固定；
  能量條前緣亮點（`mpbar.spark`，Power.lua，子框＝能量條 ＋ 1；OW 的能量條層級 2，亮點才墊在血條 4 底下）。使用者挑過、**不要**的：數字直線分隔、直的方格、透明名牌；框色選職業色。
  六角光暈凸出 ⇒ `SHAPE_ANCHOR.ow` push 6（首領的目標原本只隔 2）。
- **第三版（同日，使用者：六角頭像太小、撐不起框）**：ow2 頭像改 **3D**＋新鍵 `popout`（Portrait.lua 的 `UsesModel`：非方形一律 2D 的唯一例外）——PlayerModel 不能掛遮罩 ⇒ 模型框左右貼內六角垂直邊、
  上緣凸出 popout、下緣切在 0.75 高；六角環移到模型 ＋ 1 的子框才壓得住模型。六角撐滿框高（54／40／36）、凸出 16／12／11（實際凸出框頂少環粗約 3.8）。
  讓位：首領減益列改右緣對齊內容區、專注施法條只到內容區、寵物／隊伍減益列往上、寵物的目標 lift 11、目標減益圖示 24→20、團標改六角外側下角；隊伍自動步距算進凸出的頭。
  兩款施法條改「/」斜切（`Styles.SlantCastbar`，矩形 ＝ 內容那塊的平行四邊形；BossFix 遇到 slant 重排）。未實機：環壓不壓得住模型、鏡頭構圖。
- **第四版（同日，實機截圖：帽子被模型框上緣切平、整圈環壓在模型上；使用者要「框有一部分在頭後面」、六角再大）**：
  2D 三明治做不到（2D 頭像的背景畫在圖裡，會連背景一起蓋掉框）⇒ 3D：環拆上下兩半（同一張圖 texcoord 切半），**上半在頭像框自己的 OVERLAY（模型底下）、下半在 ＋1 子框（模型上面）**，
  靠「同層時子框畫在父框貼圖之上」（方形 3D 頭像本來就靠這條蓋住 f.bg）。popout 0.45 × 外框高（31／22／19）免得頭頂被切平；六角 68／48／42（OW 截圖量：六角高 ≈ 資訊塊 1.2～1.5 倍）、內容垂直置中。
  未實機：層級是否如預期、上下兩半接縫、鏡頭構圖（使用者調好縮放／位移再寫回樣式）。
- **第五版（同日，實機：模型太大塞滿六角、肩膀蓋框、帽子切平、六角下半黑）**：參考 OwD／Quafe UI（Raimirow，**All Rights Reserved：只參考做法，程式、圖、種族表數字都不能拿**）——
  它的 3D 也沒切形狀，是框分前後：只有頂端「∧」在模型後面，兩側＋底部 V 在前面；模型框窄（約半個六角）、下緣被 V 與徽章蓋住；底色單位色 0.2；鏡頭照種族×性別調。
  我們照做：環 texcoord 0..0.25 在後、其餘在前（`HEX_RING_BACK`）；模型框寬 0.7（`HEX_MODEL_W`）、下緣算到下角落在環帶中線（`Shapes.HexModelBox`）；等級牌頂 ＝ 模型下緣 − 2；
  頭像 `bgColor "unit"`＋`bgAlpha 0.25`；`raceCam`：種族×性別鏡頭表（內建 RACE_CAM 先空、帳號層 `MiliUI_UnitFrames_DB.raceCam` 蓋過），**數字用 `/muf cam` 在遊戲裡校正、`/muf cam dump` 給我再寫回內建**；
  秘密值（單位 token、UnitIsPlayer、UnitRace、UnitSex）任何一個是秘密就退回頭像設定。未實機：層級、刀口、鏡頭構圖、/muf cam 流程。
- **第五版之後的實機修正（12/02）**：(1) 實機三輪「∧」都畫在頭上——模型跟頭像框同層。改成 頭像框 L（底色、「∧」）＜ 模型 L＋1 ＜ 前框 L＋2（見 [[wow-3d-model-ignores-strata]]）。
  (2) 使用者看 OwD 截圖「下半部真的有形狀」：其實是前面蓋一塊**不透明的 V 形底板**（跟六角下緣平行的帶），模型還是長方形。加 `portrait-hexplate.png`（shapes.py hexplate、
  `Shapes.HEX_PLATE_TOP` 0.793 ＞ 模型下緣 0.813 的那條算式、跟環同畫布），前框那一層 sublevel 6，只在頭頂凸出時顯示。未實機。
- **種族鏡頭表編輯介面（12/02，未實機）**：`Options/RaceCam.lua`，`/muf cam` 開窗（`/muf cam info` 印資訊、zoom/x/y/dist/reset/dump 照留）、設定頁頭像那一節一顆按鈕。
  28 列：25 個玩家種族＋龍希爾龍形（Dracthyr）＋龍希爾人形（DracthyrVisage）＋狼人人形（WorgenHuman）；每列體型 1／2 各一顆 **1:1 迷你單位框**（真實 BuildElements→Refresh，
  `uf.camSample = { display, key, sex }` 走 SetDisplayInfo，縮放 ＝ 玩家框有效縮放）＋四條滑桿＋還原＋「產生鏡頭表」（整段 `local RACE_CAM = {…}`）。
  種族資料（displayID／模型檔編號）從 wago.tools 的 ChrRaces／ChrRaceXChrModel／ChrModel／CreatureDisplayInfo／CreatureModelData 查的；哈拉尼爾的 token 是 `Harronir`。
  形態：Dracthyr／Worgen 讀 `GetModelFileID`（4395382／4220448 ⇒ 人形、1011653／1000764 ⇒ 狼人人形），模型載完 `OnModelLoaded`（HookScript）再套一次。拖滑桿只重套鏡頭不重載模型。
  **等使用者校正完貼 dump 給我，寫回內建 RACE_CAM。**
  12/02 第二輪（使用者看了視窗：「模型的寬度也給我設定，然後上個色」）：範例的 ChrModel displayID 是**白色剪影**、`SetCustomRace` 已不存在 ⇒
  改每種族每體型挑四個同種族 NPC 的 displayID（「換範例」輪流；挑法見 [[wow-playermodel-race-sample-textures]]）。
  鏡頭表多一欄 `width`（模型框寬 ÷ 頭像寬，預設 `Shapes.HEX_MODEL_W` 0.7，滑桿 0.4–1）：`Shapes.HexModelBox(w, h, ratio)` 下緣照預設寬那列不動、
  只在下角會跑出環帶外側 1/4 時往上收（寬 1 ⇒ 下緣比 V 線中心高 1.8，被等級牌蓋住）；`AnchorImages` 是 Build 與 ApplyCamera 共用的錨點函式。未實機。
  12/02 第四輪：使用者定案**種族鏡頭表是給玩家用的功能**（「改動要及時 apply 到實際頭像上，玩家可以自行調整所有種族的 cam 位置」）——帳號層存檔就是玩家的設定、
  不再是「調完貼給我寫回 RACE_CAM」的開發流程。管線本來就會即時套（Set → CamRepaint 重套畫面上同種族體型的真實框），實際卡住的是**開窗一律選清單第一個（人類）**：
  改成開在目標（玩家角色）／自己的種族並捲到那一列、清單與欄標題標「畫面上」（`ns.RaceCamData.Identity／OnScreen`）、換目標重標；「產生鏡頭表」改「匯出鏡頭表」（normal）。
  使用者存檔裡已有 BloodElf width 1、Orc 體型 1 zoom 0。未實機。
  12/02 第三輪（使用者：「模型寬度先統一改成 1」）：`HEX_MODEL_W` 0.7 ⇒ **1**，滑桿 0.4–1.1；`HexModelBox` 改成下角永遠在環帶外側 1/4（比預設窄的仍照預設那列）⇒
  等級牌跟著上移（大框 3、窄框 2.1）；底板貼圖沒重產（shapes.py 留 0.7 當 HEX_PLATE_TOP 的依據）。
  同輪：施法條改**斜線格**（`Styles.FLOAT_CB_LATTICE`，只有 ow2；`Styles.LatticeSpan(hp, 底, 頂, K)` 一支算）：整條沿斜邊平移、**左右兩端都接在血條斜邊延長線上**
  （使用者：「施法的左右都要切齊，在六角形模式下」——不要為了讓鄰居收短某一端）。不重疊：玩家 x 66.69 ⇒ **87.75**（使用者估 86）、右端凸出框 8.8；目標 22.86；
  寵物、隊伍右端凸出 7.6／6.8；專注（本來就浮空，OwHex.Big）15.12..111.71；首領（框下方，`Styles.BossLattice`）−8.82..132.61；重疊款的專注（OverlapCastbar）不再退回整框寬。
  驗法：dump 每個單位 × 三種施法條 × 兩個變體，比 castbar 兩端與 LatticeSpan 的差（36 組全 0）。
  同日矩形那款（ow）照同一套（使用者：「按照一樣的邏輯改位置」，未發佈不遷移）：FLOAT_CB_LATTICE／STYLE_POS 都加 ow；兩端不能縮 ⇒ 撞到角落圖示改**推圖示**
  （`Styles.PushCorners`：目標的隊長／狀態整組往左 5.15）、撞到**鄰框**的圖示就**推框**（`Styles.PetCornerPush`：矩形的玩家狀態圖示跨出框頂，寵物選不重疊時貼法 10 ⇒ 17；
  走 CastbarAnchor，StyleAnchor 也認 pet）。兩款 × 6 單位 × 三種施法條 × 兩變體 72 組全在線上。
  條往中間多伸 21.78 會被冷卻管理器蓋 ⇒ **`Styles.STYLE_POS`**：ow2 玩家框 x −25、目標框 +25（不分施法條選項）；只蓋沒動過的位置
  （`Styles.PosUntouched`：point／relPoint／y 是預設、x 是預設或上一個樣式帶的），CopyPreserved 走 restore 那條。要重新套用 ow2 才生效。未實機。
- 驗收時另外改：master 的 `Styles.OPTIONS = {…}` 寫在後面會蓋掉先填的格子 ⇒ 選項要寫進那張表；底板款隊伍的目標（90 寬）名字讓完百分比不到 40 就不放百分比。
- 未實機：基線對齊（`Ow.DESC` 0.2，照 em 縮放的話改 0.262）、遮罩拉伸後的格縫、楔形接縫、等級籤可讀性、能量條影子子框與驅散光暈同層（level 2）。施法條仍是矩形（另一邊剛做完施法條形狀，可以跟上）。

**未實機**：漸染補掛、0 層條的襯底前後、秘密值下的單位色（含水彩暈染）。相關：[[project-miliui-uf-ink-styles]]、[[feedback-uf-offline-preview]]。
- **樣式用到的下拉值一定要列進設定頁的選單**（Options/Tab_Unit.lua 的頭像形狀／外框、BAR_SHAPE_ITEMS）：不在清單裡的值，下拉顯示成第一項（「方形」），玩家換掉之後就選不回來。2026-12-02 六角頭像的 shape／ring "hex" 漏列被使用者抓到（外框還顯示原始值「hex」），補上 L["Hexagon"]＝六角形。新樣式加新形狀時順手 grep 一遍 `shape = "`／`ring = "`。
