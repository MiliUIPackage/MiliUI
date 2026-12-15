do
    local addonName = ...
    local state = _G.YUI_CORE_EMBED_STATE and _G.YUI_CORE_EMBED_STATE[addonName]
    if state and not state.productEnabled then
        return
    end
end
-- Generated from Docs/Products/YUI_AuctionHelper/CHANGELOG.md; do not edit. Latest 10 versions per client.
local CL = _G.YUI.Changelog
CL:Register("auction_helper", {
-- YUI-Notes-Record: yah-138|forever|4c8a967fff937fafdbb8472f5146ea7a3b355de57eae7d0a8adacab48f00bb71
    {
        version = "yah-138",
        date = "2026-12-08",
        clients = { "Forever" },
        content = {
            zhCN = {
                "购物助手追踪配方材料，购买页可预填缺口数量。",
            },
            enUS = {
                "Track recipe materials and prefill missing quantities on the purchase page.",
            },
        },
    },
-- YUI-Notes-Record: yah-137|mainline|092e720e9c44e49b1993bc8d6dd31a644859c98e93b190f81c54645076d71f70
-- YUI-Notes-Record: yah-137|forever|6116def875197734b7563f549dfc6d7d306673f21a57156b80f149dbcb928487
    {
        version = "yah-137",
        date = "2026-12-04",
        clients = { "Retail", "Forever" },
        content = {
            zhCN = {
                "更新共享组件，改善与新版 YUI 和 Flare 的共存兼容性。",
            },
            enUS = {
                "Updated shared components for compatibility with the new YUI and Flare releases.",
            },
        },
    },
-- YUI-Notes-Record: yah-136|forever|3e620adf3efb8336d379bd6710f058ba511e54502c310142cf60e161cbbb4998
    {
        version = "yah-136",
        date = "2026-12-01",
        clients = { "Forever" },
        content = {
            zhCN = {
                "购物助手：检测到 Polestar 购物清单时自动隐藏，清单关闭后恢复。",
                "统一物品提示中的「拥有」数量文案。",
            },
            enUS = {
                "Auction Helper hides when it detects the Polestar shopping list and returns when the list closes.",
                "Standardized the owned quantity label in item tooltips.",
            },
        },
    },
-- YUI-Notes-Record: yah-136|mainline|aec1fdcefc1532752b3d865188fd3ff712be9ceeed426ffacda08c99fa54dfd6
    {
        version = "yah-136",
        date = "2026-12-01",
        clients = { "Retail" },
        content = {
            zhCN = {
                "统一物品提示中的「拥有」数量文案。",
                "更新共享组件，改善与新版 YUI 和 Halo 的共存兼容性。",
            },
            enUS = {
                "Standardized the owned quantity label in item tooltips.",
                "Updated shared components for compatibility with the new YUI and Halo releases.",
            },
        },
    },
-- YUI-Notes-Record: yah-135|mainline|84865f94b8f454e94108e54b43754fcbcb7cd97fbff54906fbe16805389ff1f4
-- YUI-Notes-Record: yah-135|forever|0aa92621c3ea2a7f8f222460111c431165f17a21295cc3a70dc629eca5e14767
    {
        version = "yah-135",
        date = "2026-11-29",
        clients = { "Retail", "Forever" },
        content = {
            zhCN = {
                "更新共享组件，兼容新版 YUI 和 Flare 动作条。",
            },
            enUS = {
                "Updated shared components for compatibility with the new YUI and Flare releases.",
            },
        },
    },
-- YUI-Notes-Record: yah-134|mainline|4123d3450b1cdbb4ea0da8f7ea6f67f6c0c42e0e81c54bb58a00aaa2dca0a105
    {
        version = "yah-134",
        date = "2026-11-24",
        clients = { "Retail" },
        content = {
            zhCN = {
                "适配新版 YUI 系列插件。",
            },
            enUS = {
                "Updated compatibility with newer YUI addons.",
            },
        },
    },
-- YUI-Notes-Record: yah-134|forever|4674397bcdcf35f804932c0cfe6e3ca6699ea270cf0a71319bfa6f410979c857
    {
        version = "yah-134",
        date = "2026-11-24",
        clients = { "Forever" },
        content = {
            zhCN = {
                "银锭归入「矿石与金属」。",
                "支持恢复符合条件的旧角色数据。",
            },
            enUS = {
                "Moved Silver Bars to Ores & Metals.",
                "Added recovery for eligible older character data.",
            },
        },
    },
-- YUI-Notes-Record: yah-133|mainline|ff2968f257eb0f7e1573578579f43216c0fdf4eec9d0db38f40d79adeb608d25
    {
        version = "yah-133",
        date = "2026-11-14",
        clients = { "Retail" },
        content = {
            zhCN = {
                "适配新版 YUI 系列插件。",
            },
            enUS = {
                "Updated compatibility with newer YUI addons.",
            },
        },
    },
-- YUI-Notes-Record: yah-133|forever|f2b0fba23414cfb19b03679216d04d45d674004a16b6d3e7b1dfcdc839619d3e
    {
        version = "yah-133",
        date = "2026-11-14",
        clients = { "Forever" },
        content = {
            zhCN = {
                "推荐清单调整为五页分类，新增药剂与防护页签。",
                "补充合剂、防护与功能药水，并细化绷带标签。",
            },
            enUS = {
                "Reorganized the recommended list into five tabs, including a new Elixirs and Protection tab.",
                "Added flasks, protection and utility potions, and more specific bandage labels.",
            },
        },
    },
-- YUI-Notes-Record: yah-132|mainline|b5461db827121e22be1d7587e6f47fb09dcc6f6159f007333ac36f888692526f
-- YUI-Notes-Record: yah-132|forever|df176f150d3c2f253a9b7f2eb7dda596639a82417b24e292ef60576f03839e40
    {
        version = "yah-132",
        date = "2026-11-13",
        clients = { "Retail", "Forever" },
        content = {
            zhCN = {
                "适配新版 YUI 系列插件。",
            },
            enUS = {
                "Updated compatibility with newer YUI addons.",
            },
        },
    },
-- YUI-Notes-Record: yah-131|mainline|aa3881a2d2fff7a75c1db92c8207da23fd7ab566c5386bc68c35d4baa67b3f3d
    {
        version = "yah-131",
        date = "2026-11-12",
        clients = { "Retail" },
        content = {
            zhCN = {
                "优化原生样式的边框和标题按钮位置。",
                "适配新版 YUI 系列插件。",
            },
            enUS = {
                "Improved native-style borders and header button placement.",
                "Updated compatibility with newer YUI addons.",
            },
        },
    },
-- YUI-Notes-Record: yah-131|forever|f2ec717f98e56075873771483f75b093900d23fa490de8e9ef87bdfa2cbfaf82
    {
        version = "yah-131",
        date = "2026-11-12",
        clients = { "Forever" },
        content = {
            zhCN = {
                "新增无限服支持。",
                "推荐清单按角色阵营筛选物品，食物分类优先显示。",
            },
            enUS = {
                "Added support for Forever.",
                "The recommended list filters items by character faction and puts food first.",
            },
        },
    },
-- YUI-Notes-Record: yah-130|mainline|0a090010c9abf5e8ad5eba15f7b4cdf4247537c49921ca9b1d145835ee6c787d
    {
        version = "yah-130",
        date = "2026-11-11",
        clients = { "Retail" },
        content = {
            zhCN = {
                "适配新版 YUI 系列插件。",
            },
            enUS = {
                "Updated compatibility with newer YUI addons.",
            },
        },
    },
-- YUI-Notes-Record: yah-129|mainline|eee93c34699d5e02243ae1fa3d3e6ea838b2b3df8a580a199404d26093dfea78
    {
        version = "yah-129",
        date = "2026-11-09",
        clients = { "Retail" },
        content = {
            zhCN = {
                "同步共享核心，兼容新版 YUI 系列插件。",
            },
            enUS = {
                "Updated the shared core for compatibility with newer YUI addons.",
            },
        },
    },
-- YUI-Notes-Record: yah-128|mainline|8c86238e1a3dbce7bdb3dbb9cc60c68cc254241bec5da514bf79aa7796b1cb6e
    {
        version = "yah-128",
        date = "2026-11-05",
        clients = { "Retail" },
        content = {
            zhCN = {
                "同步共享核心，兼容新版 YUI 系列插件。",
            },
            enUS = {
                "Updated the shared core for compatibility with newer YUI addons.",
            },
        },
    },
})
