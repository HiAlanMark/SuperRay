export default {
  "seo": {
    "title": "SuperRay 官網 — Apple 全平台原生協議連線與智慧 IP 分流用戶端工具 (iPhone · iPad · Mac)",
    "description": "SuperRay 是一款專為 iPhone、iPhone Duo、iPad 與 Mac 打造的 iOS 27 / macOS 27 液態玻璃原生網路協議視覺化與智慧分流用戶端工具。支援 19 種主流協議、全格式訂閱一鍵自動設定（Base64、Clash YAML、sing-box JSON、.ovpn、.conf）、macOS 指定應用全域 VPN、四模式負載均衡及 Clash / Xray 分流規則匯入。100% 本機運行，零日誌。",
    "keywords": "SuperRay, Apple 網路工具, 協議分流用戶端, macOS 指定應用全域 VPN, IP 分流, VLESS, WireGuard, Hysteria2, IKEv2, OpenVPN, Tor 洋蔥路由, Clash 規則, Xray 分流, iOS 27 液態玻璃",
    "orgDescription": "Dcom Group Limited 是 SuperRay 用戶端軟體的技術提供方與研發團隊，專注於 Apple 生態原生網路協議視覺化與分流工具研發。",
    "featureList": [
      "純粹的本機網路協議視覺化與分流管理用戶端工具（使用者自行設定節點，不提供任何線路與中轉服務）",
      "原生 iOS 27 與 macOS 27 Liquid Glass 液態玻璃設計，完整適配 iPhone、iPhone Duo、iPad 與 Mac",
      "支援 19 種協議：VLESS、VMess、Trojan、Shadowsocks、Hysteria2、MASQUE、TUIC v5、WireGuard、IKEv2、IPsec、OpenVPN、SSH 與 Tor 洋蔥路由",
      "全格式訂閱與設定一鍵自動解析（URI / Base64、Clash / Mihomo YAML、sing-box JSON、OpenVPN .ovpn、WireGuard .conf、.superray），自動提取訂閱名稱並同步流量配額與到期時間",
      "macOS 指定應用全域 VPN（精準接管選定 App 及其子行程流量，其餘應用保持原生直連）",
      "多國家/地區 IP 智慧分流（本機 IP 自動識別推薦、240+ 標準向量國旗，相容 Xray JSON、Clash YAML 與 .list 規則集）",
      "四策略扁平化專業負載均衡器（輪詢、Google 204 最低延遲、即時輕載、多節點並行頻寬疊加）",
      "AES-256-GCM 零知識端對端加密 iCloud 同步、Face ID / Touch ID 憑證鎖，100% 本機運行零資料收集",
      "App Store 一次性付費買斷工具，單筆購買最多支援綁定 10 台個人裝置"
    ]
  },
  "nav": {
    "architecture": "協議與原理",
    "features": "核心能力",
    "protocols": "19 種協議",
    "macosPro": "macOS",
    "faq": "常見問題",
    "toggleTheme": "切換淺色或深色主題"
  },
  "pages": {
    "navHome": "首頁",
    "navRouting": "智慧分流",
    "navPrivacy": "隱私與開源",
    "navDownload": "下載與授權",
    "devicesStatLabel": "個人裝置授權",
    "zeroLogsStatLabel": "流量日誌留存",
    "transparencyCardTitle": "隱私、系統權限與開源公開",
    "transparencyCardBody": "100% 本機運行，免註冊帳號，完整公開每一項系統權限用途與底層開源組件授權條款。",
    "routePreviewHeading": "即時路由預覽",
    "macToolCaptureDesc": "在本機即時檢視 HTTP/HTTPS 連線元資料與握手耗時。",
    "macToolSandboxDesc": "輸入任意網域、IP 網段或應用，即時測試分流命中結果。",
    "macToolDnsDesc": "橫向對比 DoH、DoT 與系統 DNS 回應，快速排查解析污染。",
    "macToolQrTitle": "螢幕 QR Code 識取",
    "macToolQrDesc": "無需開啟相機，直接一鍵辨識 Mac 螢幕上的節點 QR Code。",
    "permissionsHeading": "系統權限透明清單",
    "permissionsSub": "SuperRay 申請的每一項系統權限均僅用於明確的本機網路工具功能，絕不背景越權收集。",
    "permissionsList": [
      {
        "name": "NetworkExtension（虛擬網卡 utun）",
        "scope": "核心隧道",
        "desc": "僅用於在裝置本機建立虛擬網卡介面，依您設定的協議與分流規則轉發網路封包。"
      },
      {
        "name": "行程通訊端識別（macOS）",
        "scope": "macOS 按需",
        "desc": "透過系統 Darwin libproc 介面識別本機通訊端所屬應用行程，實現「指定應用全域 VPN」，不解析業務內容。"
      },
      {
        "name": "相機與 Mac 螢幕掃碼",
        "scope": "僅主動觸發",
        "desc": "僅在您手動點擊「掃描 QR Code」匯入節點時單次呼叫，絕不背景運行，不儲存或上傳任何影像。"
      },
      {
        "name": "個人 iCloud 容器",
        "scope": "可選加密同步",
        "desc": "僅在您主動開啟多裝置同步時使用；設定在本機經 AES-256-GCM 加密後直接存入您的私人 Apple iCloud。"
      },
      {
        "name": "Face ID / Touch ID",
        "scope": "安全隔區",
        "desc": "由 Apple 安全隔區在本機完成核驗，用於解鎖隱藏的節點密碼與 QR Code，應用無法讀取任何生物特徵。"
      },
      {
        "name": "Wi-Fi 名稱（SSID）讀取",
        "scope": "場景自動化",
        "desc": "僅在您開啟「依不同 Wi-Fi 自動切換節點」功能時在本機比對網路名稱。"
      }
    ],
    "uiConnected": "已連線",
    "uiDisconnected": "未連線",
    "uiTapHint": "輕觸水晶圓盤切換本機隧道",
    "uiByRegion": "區域分流",
    "uiRegionSub": "依目標 IP 所屬國家或地區自動分流",
    "uiGlobalProxy": "全域代理",
    "uiDirect": "全域直連",
    "uiDownlink": "下行速率",
    "uiUplink": "上行速率",
    "uiLiveWaveform": "即時流量",
    "uiLanDirect": "區域網路裝置互通",
    "uiAdBlock": "廣告與追蹤攔截",
    "uiBypassSelected": "所選地區直連",
    "uiProxySelected": "僅代理所選地區",
    "uiAutoIpRecommend": "本機 IP 歸屬建議（不強制預設勾選）",
    "uiClickFlagsHint": "點擊左側地區旗幟，即時查看範例 IP 走向：",
    "exploreRoutingCta": "了解智慧分流",
    "exploreMacCta": "了解 macOS 專業版",
    "uiControlCenterTitle": "控制中心快捷開關",
    "uiControlCenterSub": "免開啟 App 一鍵秒連",
    "uiTunnelVerdict": "加密隧道 (utun)",
    "uiBlockedVerdict": "已攔截"
  },
  "hero": {
    "badge": "SuperRay v1.0.0",
    "platformsPill": "iPhone · iPad · Mac",
    "titleLead": "原生協議連線，",
    "titleHighlight": "精準分流。",
    "lead": "專為 iPhone、iPad 與 Mac 打造的本機網路連線工具。自備節點，100% 本機運行，零日誌。",
    "toolNoticeTitle": "純粹工具定位：",
    "toolNoticeBody": "SuperRay 僅提供本機協議連線與分流管理，從不販售或提供任何節點、線路或資料中轉服務。",
    "primaryCta": "前往 App Store 下載",
    "secondaryCta": "運作原理",
    "trust1": "自備節點",
    "trust2": "本機運行 · 零日誌",
    "trust3": "最多 10 台裝置"
  },
  "stage": {
    "interactiveHint": "點擊玻璃球體驗連線動效",
    "connectedStatus": "隧道已啟用 · 測速完畢 38 ms",
    "idleStatus": "蓄勢待發 · 點擊圖示連線",
    "tabConnect": "連線",
    "tabNodes": "節點",
    "tabRouting": "分流",
    "tabToolbox": "工具箱",
    "tabSettings": "設定",
    "menuBarTitle": "選單列看板",
    "quotaSample": "流量池餘額：128.4 GB / 500 GB",
    "endpointLabel": "使用者自設節點",
    "perAppLabel": "macOS 指定應用全域 VPN",
    "toolCapture": "封包診斷",
    "toolSandbox": "路由沙盒",
    "toolDns": "DNS 檢測",
    "toolBalancer": "負載均衡",
    "iconStripLabel": "內建 iOS 27 & macOS 27 標準圖示：",
    "iconAutoLight": "自動 / 淺色",
    "iconDark": "深色模式",
    "iconBlue": "星耀藍"
  },
  "arch": {
    "eyebrow": "清晰透明的工具架構",
    "title": "純粹工具，不經手任何流量",
    "subtitle": "理解 SuperRay 只需五秒：它就像現代網路協議領域的終端機或瀏覽器工具——所有設定解析、加密封裝與分流決策均在您的 Apple 裝置本機獨立完成。",
    "step1Title": "SuperRay 用戶端（您的本機裝置）",
    "step1Body": "在裝置本機完成協議參數視覺化編譯、Apple NetworkExtension (utun) 虛擬網卡與系統代理接管、離線 GeoIP 分流比對以及 macOS 指定應用行程級路由。",
    "step2Title": "您自行設定的伺服器或閘道",
    "step2Body": "加密封包由您的 iPhone、iPad 或 Mac 直接發往您自建的雲端主機、企業閘道或自行取得的第三方相容節點。",
    "step3Title": "目標網路與應用服務",
    "step3Body": "命中分流規則的國家/地區或指定應用走加密通道，其餘常規流量保持原生物理頻寬直連。",
    "zeroTitle": "零中轉 · 免註冊帳號 · 零資料留存：",
    "zeroBody": "技術提供方 Dcom Group Limited 不營運任何代理伺服器，無需註冊登入，絕不觸碰、記錄、分析或交易任何使用者網路資料。",
    "tableHeaders": [
      "對比維度",
      "SuperRay（原生用戶端工具）",
      "傳統商業 VPN 服務商"
    ],
    "tableRows": [
      [
        "核心定位",
        "純粹的本機協議視覺化連線與智慧分流用戶端工具",
        "捆綁伺服器租用與流量中轉的訂閱服務"
      ],
      [
        "節點與線路來源",
        "100% 由使用者自行架設、企業提供或一鍵匯入自有全格式訂閱連結 / QR Code",
        "僅限使用服務商封閉提供的自有線路"
      ],
      [
        "協議相容廣度",
        "一套介面完整整合 19 種協議、四策略負載均衡與多跳鏈式代理",
        "通常僅鎖定 1–2 種私有協議"
      ],
      [
        "分流與應用控制精度",
        "多國 IP 分流、Xray/Clash 規則匯入 + macOS 指定應用全域 VPN",
        "粗放的全域開關，缺乏細粒度規則生態"
      ],
      [
        "隱私與資料路徑",
        "100% 本機運行，開發者與使用者流量完全物理隔離，零日誌",
        "全部使用者流量均流經服務商伺服器"
      ],
      [
        "付費模式",
        "App Store 一次性付費工具技術服務費（最多綁定 10 台裝置）",
        "按月或按年持續收取的線路租用費"
      ]
    ],
    "workflow": {
      "heading": "從節點建立、負載均衡到故障診斷，直覺清晰",
      "sub": "點擊下方步驟卡片，查看 SuperRay 如何將複雜的協議參數設定與排障流程轉化為簡潔的原生視覺化操作。",
      "cards": [
        {
          "key": "create",
          "title": "全格式訂閱自動設定與視覺化手動建立",
          "desc": "貼上任意格式訂閱連結（Base64、Clash / Mihomo YAML、sing-box JSON、.ovpn、.conf）即可一鍵自動解析節點並同步流量配額；同時支援相機與 Mac 螢幕掃碼，以及 19 種協議的基礎、進階與 JSON 手動表單建立。",
          "tags": "全格式訂閱 (Clash · sing-box · Base64) · 掃碼 · 基礎 / 進階 / JSON"
        },
        {
          "key": "nodes",
          "title": "四模式扁平化負載均衡",
          "desc": "將多個直連節點組合為單層高可用虛擬節點，支援多節點輪詢、Google 204 最低延遲優選、即時輕載分配以及並行頻寬疊加。",
          "tags": "輪詢 · 204 最低延遲 · 即時輕載 · 並行疊加"
        },
        {
          "key": "diagnosis",
          "title": "四階段連線故障精準診斷",
          "desc": "優先採用 HTTP 204 真實端對端測速；當連線異常時，依「本機網路 → 網域 DNS 解析 → 連接埠連通 → 協議驗證握手」逐級定位原因。",
          "tags": "本機網路 → DNS 解析 → 連接埠連通 → 協議握手"
        }
      ]
    },
    "compareHeading": "純用戶端工具與傳統商業 VPN 的區別"
  },
  "bento": {
    "eyebrow": "工程級深度與原生美學",
    "title": "桌面級的專業掌控，直覺化的 Apple 簡約互動",
    "subtitle": "全面貫徹 iOS 27 與 macOS 27 液態玻璃設計規範，既讓新手透過參數提示輕鬆上手，也為專業開發者提供精細到行程與封包級的操控面板。",
    "cards": [
      {
        "title": "macOS 指定應用全域 VPN",
        "body": "可單獨指定某幾個 Mac 應用（含輔助子行程）走全域 VPN，其餘應用保持本機直連。內建選單列網速與流量看板、封包診斷、路由沙盒、DNS 檢測與螢幕掃碼。",
        "tags": [
          "指定應用全域 VPN",
          "utun / 系統代理",
          "封包與沙盒",
          "選單列看板",
          "螢幕掃碼"
        ]
      },
      {
        "title": "依國家與地區智慧分流",
        "body": "自動識別本機 IP 歸屬作為快捷建議（不強制預設勾選），配備 240+ 標準 3:2 旗幟，原生相容匯入 Xray JSON、Clash YAML 與 .list 分流規則。",
        "tags": [
          "本機 IP 建議",
          "Xray JSON",
          "Clash YAML",
          ".list 規則集",
          "GeoIP 更新"
        ]
      },
      {
        "title": "四模式專業負載均衡",
        "body": "將多個直連節點組合為單層高可用節點，支援輪詢、Google 204 最低延遲、即時輕載及多節點並行頻寬疊加。",
        "tags": [
          "多節點輪詢",
          "204 延遲優選",
          "即時輕載",
          "並行頻寬疊加"
        ]
      },
      {
        "title": "網路場景自動連線",
        "body": "依 Wi-Fi 名稱（SSID）、行動網路與有線網路自動切換指定節點或直連，下拉控制中心即可免開 App 秒連。",
        "tags": [
          "依 SSID 綁定",
          "行動 / 有線網路",
          "控制中心秒連",
          "動態島狀態"
        ]
      },
      {
        "title": "端對端加密同步與流量統計",
        "body": "設定經本機 AES-256-GCM 加密後透過私人 iCloud 同步，支援 Face ID 保護與自訂週期流量池統計。",
        "tags": [
          "AES-256-GCM iCloud",
          "Face ID 保護",
          "superray:// 分享",
          "流量池統計"
        ]
      },
      {
        "title": "全端原生適配",
        "body": "完整適配 iPhone、iPhone Duo、iPad 與 Apple Silicon Mac，預設英語並依裝置語言自動匹配 8 國介面語言。",
        "tags": [
          "iPhone & Duo",
          "iPad 自適應",
          "macOS 原生",
          "8 國語言"
        ]
      }
    ]
  },
  "protocols": {
    "eyebrow": "全棧多協議相容矩陣",
    "title": "支援 19 種協議與負載均衡",
    "subtitle": "支援貼上全格式訂閱連結（Base64、Clash / Mihomo YAML、sing-box JSON、.ovpn、WireGuard .conf）一鍵自動設定並同步流量額度，支援手機相機與 Mac 螢幕直接識碼，亦提供帶參數說明的基礎與進階手動建立表單。",
    "groups": [
      {
        "title": "現代 TLS 與高抗干擾傳輸",
        "desc": "完整支援 XTLS-Vision、REALITY、WebSocket、gRPC、HTTPUpgrade 與 XHTTP 參數調優。",
        "items": [
          "VLESS (REALITY / Vision)",
          "VMess",
          "Trojan",
          "AnyTLS",
          "ShadowTLS v3"
        ]
      },
      {
        "title": "QUIC 與高速低延遲 UDP 協議",
        "desc": "針對弱網與跨洋高掉包環境最佳化的 HTTP/3 及現代傳輸協議。",
        "items": [
          "Hysteria2",
          "MASQUE (HTTP/3)",
          "TUIC v5",
          "WireGuard"
        ]
      },
      {
        "title": "經典加密與標準開發隧道",
        "desc": "涵蓋 AEAD 與 SS-2022 全系加密演算法，以及工程師常用的遠端連線代理協議。",
        "items": [
          "Shadowsocks (AEAD / 2022)",
          "SSH 隧道",
          "SOCKS5",
          "HTTP / HTTPS"
        ]
      },
      {
        "title": "企業級與 Apple 原生標準 VPN",
        "desc": "手機端、iPad 端與 Mac 端全平台打通傳統企業辦公與標準閘道協議。",
        "items": [
          "IKEv2",
          "Cisco IPsec",
          "L2TP / IPsec",
          "OpenVPN (UDP / TCP)"
        ]
      },
      {
        "title": "洋蔥匿名路由與高階拓撲組合",
        "desc": "內建三跳洋蔥匿名鏈路以及多節點前置/落地鏈式組合能力。",
        "items": [
          "Tor 洋蔥路由 (.onion)",
          "Multi-Hop 多跳鏈式代理",
          "四模式負載均衡節點"
        ]
      }
    ]
  },
  "licensing": {
    "eyebrow": "透明買斷制正版授權",
    "title": "一次買斷，十台裝置通用",
    "body": "SuperRay 在 Apple App Store 收取的軟體費用僅為用戶端工具技術服務費，無任何訂閱套路，無內購線路推銷，無需註冊第三方帳號。",
    "bullets": [
      "同一購買 Apple ID 下支援在 iPhone、iPad 與 Mac 間跨端啟用（單筆購買最多綁定 10 台裝置）",
      "基於 Apple StoreKit 2 硬體級加密租約定時靜默複核，日常使用無任何打擾",
      "貼心的軟體版本更新辨識機制，支援自由選擇「立即更新」、「略過此版本」或「永不提示」",
      "內建協議組件隨大版本統一驗證發佈以保障極致穩定，同時支援離線 GeoIP 資料庫獨立一鍵更新"
    ]
  },
  "specs": {
    "heading": "軟體規格與官方資訊",
    "appNameLabel": "應用名稱",
    "versionLabel": "目前版本",
    "platformsLabel": "支援裝置平台",
    "languagesLabel": "多語言支援",
    "languagesValue": "8 國語言（自動匹配系統，預設英語）",
    "techProviderLabel": "技術提供方",
    "supportLabel": "使用者回饋信箱",
    "routingFormatsLabel": "相容分流規則格式",
    "dataPolicyLabel": "資料與隱私機制",
    "dataPolicyValue": "100% 本機運行 · 零儲存 · 絕不交易資料",
    "subFormatsLabel": "相容訂閱與設定格式"
  },
  "oss": {
    "outerCaption": "底層協議相容實作中整合了部分經過穩定性驗證的開源專案。",
    "buttonLabel": "開源說明",
    "modalTitle": "開源組件與核心致謝說明",
    "modalIntro": "SuperRay 在用戶端互動介面、全平台自適應體驗與系統網路延伸層獨立研發的同時，在底層協議相容實作中使用了以下優秀開源專案與核心，特此說明並致謝：",
    "modalFooter": "以上開源組件均作為內建本機模組隨 SuperRay 整體版本統一聯調與穩定性驗證。",
    "items": {
      "xray": "用於處理 VLESS、VMess、Trojan、Shadowsocks、Hysteria2、MASQUE、WireGuard 等協議連線與流量路由分流。",
      "quicgo": "為自研 TUIC v5 原生擴充傳輸引擎提供 RFC 9000 QUIC 1.3、0-RTT 交握與 BBR 壅塞控制底層傳輸支援。",
      "utls": "為自研 AnyTLS、ShadowTLS v3、SSH 隧道與 OpenVPN 原生引擎提供 TLS 指紋擬態及 AEAD 密碼學原語支援。",
      "tor": "用於提供三跳洋蔥路由匿名鏈路與 .onion 網路連線能力。",
      "geodata": "提供全球國家與地區 IP 網段 (GeoIP) 及網域分類 (GeoSite) 離線比對資料。"
    }
  },
  "faq": {
    "eyebrow": "常見問題解答",
    "title": "在下載使用前，讓您清晰了解每一個細節",
    "subtitle": "關於 SuperRay 的用戶端工具屬性、支援協議範圍、macOS 指定應用全域 VPN 以及隱私保護機制的權威解答。",
    "items": [
      {
        "q": "SuperRay 會提供 VPN 節點、伺服器或代理線路服務嗎？",
        "a": "絕不提供。SuperRay 只是一款純粹的網路協議視覺化操作與分流管理用戶端工具，從不販售、租用或提供任何節點、伺服器或資料中轉服務，也不對外部線路與 IP 提供 SLA 可用性保障。連線所需的伺服器均由使用者自行架設或向第三方取得。"
      },
      {
        "q": "SuperRay 會收集、儲存或分析我的上網資料嗎？",
        "a": "絕不會。SuperRay 一次性付費下載後全部運行在您的本機裝置上，沒有帳號註冊體系，絕不收集、儲存、分析，也絕不買賣或交易任何使用者資料。可選的跨裝置同步透過本機 AES-256-GCM 加密後直接存入您個人的 Apple iCloud 容器。"
      },
      {
        "q": "Mac 端的「指定應用全域 VPN」是如何運作的？",
        "a": "在 macOS 上，您可以單獨勾選某幾個需要走代理通道的應用程式（例如終端機、IDE 或特定瀏覽器），SuperRay 會自動追蹤並接管所選應用及其子行程的網路連線，而電腦上的其餘所有應用繼續保持原生直連。"
      },
      {
        "q": "分流功能支援匯入 Clash 或 Xray 的第三方分流規則嗎？",
        "a": "完全支援。除了直觀的多國家/地區 IP 分流與本機 IP 歸屬地智慧推薦外，SuperRay 原生支援透過檔案或快捷連結匯入 Xray 分流 JSON、Clash YAML 規則與 rule-providers、Surge .list / .conf 規則集以及 superray://routing 協議連結。"
      },
      {
        "q": "使用者提交第三方訂閱連結時，SuperRay 可以直接一鍵自動設定好嗎？",
        "a": "完全可以。無論是 Base64 混合多協議連結、Clash / Mihomo YAML、sing-box JSON，還是 OpenVPN (.ovpn)、WireGuard (.conf) 與 .superray 格式，只需貼上訂閱 URL 或匯入檔案，SuperRay 即可在本機一鍵自動解析節點、提取訂閱名稱（Profile-Title）、同步流量額度與到期日（Subscription-Userinfo），並依週期自動更新。"
      },
      {
        "q": "連線失敗或測速不可達時，軟體會給出明確原因嗎？",
        "a": "會的。SuperRay 優先採用 Google generate_204 真實端對端回應測速（自動回退 TCP 握手測速），並在連線遇到異常時詳細診斷提示具體原因（如伺服器不可達、連接埠不通、TLS 握手失敗或認證參數有誤等）。"
      },
      {
        "q": "單次購買可以在多少台 Apple 裝置上使用？",
        "a": "在 App Store 完成一次性購買後，同一 Apple ID 最多可綁定並啟用 10 台個人裝置（涵蓋 iPhone、iPhone Duo、iPad 與 Mac），背景自動靜默完成正版授權複核。"
      },
      {
        "q": "為什麼不開放手動單獨升級底層協議核心？",
        "a": "為了保障極致的穩定性。單獨替換未經適配的新版底層核心極易引發設定欄位不相容或系統網路延伸崩潰；因此所有底層組件均由研發團隊完成相容測試後隨 SuperRay 版本統一發佈，而 GeoIP 位址庫則支援隨時一鍵更新。"
      },
      {
        "q": "遇到技術問題或建議該如何聯繫？",
        "a": "您可隨時發送郵件至官方使用者回饋信箱 service@superray.net 與技術提供方 Dcom Group Limited 取得聯繫。"
      }
    ]
  },
  "compliance": {
    "title": "用戶端定位與資料隱私說明",
    "body": "本軟體僅提供網路連線與協議分流管理能力，不提供任何節點、線路或資料中轉服務。連線所需的伺服器與傳輸過程均由您自行設定或向第三方取得，我們不對外部線路與 IP 提供可用性保障。收取的軟體費用為用戶端工具技術服務費；軟體在本機運行，絕不收集、儲存、分析，也絕不買賣或交易任何使用者資料。任何使用行為須遵守所在地法律法規，違法違規行為由使用者自行承擔。"
  },
  "footer": {
    "tagline": "專為 iPhone、iPad 與 Mac 打造的原生協議連線與精準分流用戶端工具。",
    "colProduct": "產品能力",
    "colCompliance": "合規與隱私",
    "colContact": "官方支援與資訊",
    "licensingLink": "授權與技術規格",
    "privacyLink": "隱私權政策與使用須知",
    "shortNotice": "純本機協議連線與分流用戶端工具，自備節點使用，不提供任何線路或中轉服務，零資料留存。"
  },
  "privacy": {
    "title": "隱私權政策與用戶端使用須知",
    "metaDescription": "SuperRay 官方隱私權政策與用戶端工具使用須知（技術提供方：Dcom Group Limited）。100% 本機運行，不提供任何節點服務，零日誌不儲存任何使用者資料。",
    "updatedLabel": "生效日期：2026 年 12 月",
    "sections": [
      {
        "h": "一、軟體工具定位說明",
        "p": "SuperRay 由技術提供方 Dcom Group Limited 研發，是一款面向 iPhone、iPad 與 Mac 裝置的本機網路協議視覺化操作與分流管理用戶端工具。SuperRay 從不提供任何節點、代理線路或資料中轉服務，亦不對使用者自行設定或向第三方取得的傳輸通道及 IP 提供任何 SLA 保障。"
      },
      {
        "h": "二、本機運行與零資料收集承諾",
        "p": "SuperRay 在您的裝置本機獨立運行，不設使用者帳號體系。我們絕不收集、儲存、記錄、分析，也絕不買賣或交易您的任何瀏覽紀錄、DNS 請求、目標 IP、傳輸內容或您匯入的節點憑證。"
      },
      {
        "h": "三、可選端對端加密 iCloud 同步與本機 IP 歸屬識別",
        "p": "當您主動開啟 iCloud 多裝置同步時，設定資料會在本機使用 AES-256-GCM 金鑰完成端對端加密後直接存入您個人的 Apple iCloud 空間，技術提供方無法讀取或解密。當您使用本機 IP 國家智慧推薦或手動更新 GeoIP 資料庫時，僅由您的裝置直接請求公開端點，不會上傳任何個人遙測資訊。"
      },
      {
        "h": "四、App Store 正版授權與裝置席位校驗",
        "p": "SuperRay 透過 Apple StoreKit 2 加密交易憑證校驗一次性買斷授權（單筆購買最多支援綁定 10 台個人裝置），背景靜默複核僅使用不可逆匿名硬體摘要與交易識別碼用於防止盜版與濫用共用。"
      },
      {
        "h": "五、合法合規使用責任",
        "p": "您在 App Store 支付的一次性費用僅為用戶端工具技術服務費。使用者應嚴格遵守所在國家或地區的法律法規設定與使用本工具，一切使用責任由使用者自行承擔。"
      }
    ]
  },
  "dl": {
    "title": "下載與正版授權",
    "subtitle": "透過 Apple 官方 App Store 取得 SuperRay。一次買斷即可在同一 Apple ID 下跨端解鎖 iPhone、iPad 與 Mac（最多綁定 10 台個人裝置），無任何訂閱續費，無需註冊帳號。",
    "storeBtn": "前往 App Store 下載",
    "platforms": [
      {
        "icon": "iphone",
        "name": "iPhone 與 iPhone Duo",
        "req": "iOS 17.0+ · 原生適配 iOS 27",
        "desc": "支援全部 19 種協議、多國 IP 智慧分流、控制中心免開 App 一鍵秒連、相機掃碼匯入及 Wi-Fi / 行動網路自動連線規則。"
      },
      {
        "icon": "ipad",
        "name": "iPad",
        "req": "iPadOS 17.0+ · 原生適配 iPadOS 27",
        "desc": "自適應橫直向雙欄工作台，支援幕前調度與分割畫面多工，輕鬆管理第三方分流規則集與負載均衡池。"
      },
      {
        "icon": "mac",
        "name": "Mac",
        "req": "macOS 14.0+ · Apple Silicon 原生",
        "desc": "獨享「指定應用全域 VPN」、選單列常駐即時網速與流量看板，內建封包診斷、路由沙盒、DNS 檢測與螢幕 QR Code 直接識取。"
      }
    ],
    "rules": [
      {
        "title": "一次性買斷，無任何訂閱續費",
        "desc": "App Store 支付的費用僅為用戶端工具技術服務費，無按月或按年自動扣款，無隱藏分級，亦無任何內購線路推銷。"
      },
      {
        "title": "同一 Apple ID 最多綁定 10 台裝置",
        "desc": "單筆正版購買支援在您個人名下的 iPhone、iPhone Duo、iPad 與 Mac 之間同時啟用，最多可綁定 10 台硬體裝置。"
      },
      {
        "title": "StoreKit 2 背景靜默正版複核",
        "desc": "基於 Apple StoreKit 2 硬體級加密憑證於背景定時靜默完成授權核驗，免註冊帳號，日常使用零彈窗打擾。"
      },
      {
        "title": "跨裝置恢復購買與自主更新控制",
        "desc": "更換或新增裝置時，使用原購買 Apple ID 點擊「恢復購買」即可啟用。版本更新支援選擇「立即更新」、「略過此版本」或「永不提示」，離線 GeoIP 資料庫可隨時獨立更新。"
      }
    ],
    "stepsHeading": "三步快速開始使用",
    "steps": [
      {
        "title": "從 Apple App Store 下載安裝",
        "desc": "在您的 iPhone、iPad 或 Mac 上使用同一購買 Apple ID 下載安裝 SuperRay。"
      },
      {
        "title": "自動完成正版啟用（可選開啟加密同步）",
        "desc": "啟動後透過 StoreKit 2 自動核驗裝置席位；如需多端共享設定，可開啟本機 AES-256-GCM 端對端加密 iCloud 同步。"
      },
      {
        "title": "一鍵匯入訂閱或建立自有節點",
        "desc": "貼上訂閱或節點連結（自動辨識 Base64、Clash YAML、sing-box JSON、.ovpn、.conf）、掃碼或手動填寫伺服器參數，勾選分流國家/地區即可在本機建立連線。"
      }
    ]
  }
};
