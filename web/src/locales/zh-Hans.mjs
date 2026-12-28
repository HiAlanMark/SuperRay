export default {
  "seo": {
    "title": "SuperRay 官网 — Apple 全平台原生协议连接与智能 IP 分流客户端工具 (iPhone · iPad · Mac)",
    "description": "SuperRay 是一款专为 iPhone、iPhone Duo、iPad 与 Mac 打造的 iOS 27 / macOS 27 液态玻璃原生网络协议可视化与智能分流客户端工具。支持 19 种主流协议、全格式订阅一键自动配置（Base64、Clash YAML、sing-box JSON、.ovpn、.conf）、macOS 指定应用全局 VPN、四模式负载均衡及 Clash / Xray 分流规则导入。100% 本地运行，零日志。",
    "keywords": "SuperRay, Apple 网络客户端工具, 协议分流工具, macOS 指定应用全局 VPN, IP 分流, VLESS, WireGuard, Hysteria2, IKEv2, OpenVPN, Tor 洋葱路由, Clash 分流规则, Xray 分流, iOS 27 液态玻璃",
    "orgDescription": "Dcom Group Limited 是 SuperRay 客户端软件的技术提供方与研发团队，专注于 Apple 生态原生网络协议可视化与分流工具工程实现。",
    "featureList": [
      "纯粹的本地网络协议可视化与分流管理客户端工具（用户自行配置节点，不提供任何线路与中转服务）",
      "原生 iOS 27 与 macOS 27 Liquid Glass 液态玻璃设计，全面适配 iPhone、iPhone Duo 折叠屏、iPad 与 Mac",
      "完整支持 19 种协议：VLESS、VMess、Trojan、Shadowsocks、Hysteria2、MASQUE、TUIC v5、WireGuard、IKEv2、IPsec、OpenVPN、SSH 与 Tor 洋葱路由",
      "全格式订阅与配置一键自动解析（URI / Base64、Clash / Mihomo YAML、sing-box JSON、OpenVPN .ovpn、WireGuard .conf、.superray），自动提取订阅名称并同步流量配额与到期时间",
      "macOS 独享指定应用全局 VPN（精确接管选定 App 及其子进程流量，其余应用保持原生直连）",
      "多国家/地区 IP 智能分流（本地 IP 自动识别推荐、240+ 标准矢量国旗，兼容 Xray JSON、Clash YAML 与 .list 规则集）",
      "四策略扁平化专业负载均衡器（轮询、Google 204 最低延迟、实时轻载、多节点并发带宽叠加）",
      "AES-256-GCM 零知识端到端加密 iCloud 同步、Face ID / Touch ID 密钥锁，100% 本地运行零数据收集",
      "App Store 一次性付费买断工具，单笔购买最多支持绑定 10 台个人设备"
    ]
  },
  "nav": {
    "architecture": "协议与原理",
    "features": "核心能力",
    "protocols": "19 种协议",
    "macosPro": "macOS",
    "faq": "常见问题",
    "toggleTheme": "切换浅色或深色主题"
  },
  "pages": {
    "navHome": "首页",
    "navRouting": "智能分流",
    "navPrivacy": "隐私与开源",
    "navDownload": "下载与授权",
    "devicesStatLabel": "个人设备授权",
    "zeroLogsStatLabel": "用户流量日志",
    "transparencyCardTitle": "隐私、系统权限与开源公开",
    "transparencyCardBody": "100% 本地运行，免注册账号，完整公开每一项系统权限用途与底层开源组件许可证。",
    "routePreviewHeading": "实时路由预览",
    "macToolCaptureDesc": "在本地实时查看 HTTP/HTTPS 连接元数据与握手耗时。",
    "macToolSandboxDesc": "输入任意域名、IP 网段或应用，即时测试分流命中结果。",
    "macToolDnsDesc": "横向对比 DoH、DoT 与系统 DNS 响应，快速排查解析污染。",
    "macToolQrTitle": "屏幕二维码识取",
    "macToolQrDesc": "无需打开摄像头，直接一键识别 Mac 屏幕上的节点二维码。",
    "permissionsHeading": "系统权限透明清单",
    "permissionsSub": "SuperRay 申请的每一项系统权限均仅用于明确的本地网络工具功能，绝不后台越权采集。",
    "permissionsList": [
      {
        "name": "NetworkExtension（虚拟网卡 utun）",
        "scope": "核心隧道",
        "desc": "仅用于在设备本地建立虚拟网卡接口，按您配置的协议与分流规则接管转发网络数据包。"
      },
      {
        "name": "进程套接字识别（macOS）",
        "scope": "macOS 按需",
        "desc": "通过系统 Darwin libproc 接口识别本地套接字所属应用进程，实现「指定应用全局 VPN」，不解析业务内容。"
      },
      {
        "name": "相机与 Mac 屏幕扫码",
        "scope": "仅主动触发",
        "desc": "仅在您手动点击「扫描二维码」导入节点时单次调用，绝不后台运行，不保存或上传任何图像。"
      },
      {
        "name": "个人 iCloud 容器",
        "scope": "可选加密同步",
        "desc": "仅在您主动开启多设备同步时使用；配置在本地经 AES-256-GCM 加密后直接存入您的私人 Apple iCloud。"
      },
      {
        "name": "Face ID / Touch ID",
        "scope": "安全隔区",
        "desc": "由苹果系统安全隔区在本地完成核验，用于解锁隐藏的节点密码与二维码，应用无法读取任何生物特征。"
      },
      {
        "name": "Wi-Fi 名称（SSID）读取",
        "scope": "场景自动化",
        "desc": "仅在您开启「按不同 Wi-Fi 自动切换节点」功能时在本地匹配网络名称。"
      }
    ],
    "uiConnected": "已连接",
    "uiDisconnected": "未连接",
    "uiTapHint": "轻触水晶圆盘切换本地隧道",
    "uiByRegion": "区域分流",
    "uiRegionSub": "按目标 IP 所属国家或地区自动分流",
    "uiGlobalProxy": "全局代理",
    "uiDirect": "全局直连",
    "uiDownlink": "下行速率",
    "uiUplink": "上行速率",
    "uiLiveWaveform": "实时流量",
    "uiLanDirect": "局域网设备互通",
    "uiAdBlock": "广告与追踪拦截",
    "uiBypassSelected": "所选地区直连",
    "uiProxySelected": "仅代理所选地区",
    "uiAutoIpRecommend": "本机 IP 归属建议（不强制默认勾选）",
    "uiClickFlagsHint": "点击左侧地区旗帜，实时查看示例 IP 走向：",
    "exploreRoutingCta": "了解智能分流",
    "exploreMacCta": "了解 macOS 专业版",
    "uiControlCenterTitle": "控制中心快捷开关",
    "uiControlCenterSub": "免打开 App 一键秒连",
    "uiTunnelVerdict": "加密隧道 (utun)",
    "uiBlockedVerdict": "已拦截"
  },
  "hero": {
    "badge": "SuperRay v1.0.0",
    "platformsPill": "iPhone · iPad · Mac",
    "titleLead": "原生协议连接，",
    "titleHighlight": "精准分流。",
    "lead": "专为 iPhone、iPad 与 Mac 打造的本地网络连接工具。自带节点，100% 本地运行，零日志。",
    "toolNoticeTitle": "纯粹工具定位：",
    "toolNoticeBody": "SuperRay 仅提供本地协议连接与分流管理，从不售卖或提供任何节点、线路或数据中转服务。",
    "primaryCta": "前往 App Store 下载",
    "secondaryCta": "工作原理",
    "trust1": "自带节点",
    "trust2": "本地运行 · 零日志",
    "trust3": "最多 10 台设备"
  },
  "stage": {
    "interactiveHint": "点击玻璃球体验连接动效",
    "connectedStatus": "隧道已激活 · 测速完毕 38 ms",
    "idleStatus": "蓄势待发 · 点击图标连接",
    "tabConnect": "连接",
    "tabNodes": "节点",
    "tabRouting": "分流",
    "tabToolbox": "工具箱",
    "tabSettings": "设置",
    "menuBarTitle": "状态栏看板",
    "quotaSample": "套餐余量：128.4 GB / 500 GB",
    "endpointLabel": "用户自配节点",
    "perAppLabel": "macOS 指定应用全局 VPN",
    "toolCapture": "抓包诊断",
    "toolSandbox": "路由沙盒",
    "toolDns": "DNS 检测",
    "toolBalancer": "负载均衡",
    "iconStripLabel": "内置 iOS 27 & macOS 27 标准图标：",
    "iconAutoLight": "自动 / 浅色",
    "iconDark": "深色模式",
    "iconBlue": "星耀蓝"
  },
  "arch": {
    "eyebrow": "清晰透明的工具架构",
    "title": "纯粹工具，不经手任何流量",
    "subtitle": "理解 SuperRay 只需五秒：它就像现代网络协议领域的终端或浏览器工具——所有配置解析、加密封装与分流决策均在您的 Apple 设备本地独立完成。",
    "step1Title": "SuperRay 客户端（您的本地设备）",
    "step1Body": "在设备本地完成协议参数可视化编译、Apple NetworkExtension (utun) 虚拟网卡与系统代理接管、离线 GeoIP 分流匹配以及 macOS 指定应用进程级路由。",
    "step2Title": "您自行配置的服务器或网关",
    "step2Body": "加密数据包由您的 iPhone、iPad 或 Mac 直接发往您自建的云服务器、企业网关或自行获取的第三方兼容节点。",
    "step3Title": "目标网络与应用服务",
    "step3Body": "命中分流规则的国家/地区或指定应用走加密通道，其余常规流量保持原生物理带宽直连，互不干扰。",
    "zeroTitle": "零中转 · 免注册账号 · 零数据留存：",
    "zeroBody": "技术提供方 Dcom Group Limited 不运营任何代理服务器，无需注册登录，绝不触碰、记录、分析或交易任何用户网络数据。",
    "tableHeaders": [
      "对比维度",
      "SuperRay（原生客户端工具）",
      "传统商业 VPN 服务商"
    ],
    "tableRows": [
      [
        "核心定位",
        "纯粹的本地协议可视化连接与智能分流客户端工具",
        "捆绑服务器租用与流量中转的订阅服务"
      ],
      [
        "节点与线路来源",
        "100% 由用户自行搭建、企业提供或一键导入自有全格式订阅链接 / 二维码",
        "仅限使用服务商封闭提供的自有线路"
      ],
      [
        "协议兼容广度",
        "一套界面完整融合 19 种协议、四策略负载均衡与多跳链式代理",
        "通常仅锁定 1–2 种私有协议"
      ],
      [
        "分流与应用控制精度",
        "多国 IP 分流、Xray/Clash 规则导入 + macOS 指定应用全局 VPN",
        "粗放的全局开关，缺乏细粒度规则生态"
      ],
      [
        "隐私与数据路径",
        "100% 本地运行，开发者与用户流量完全物理隔离，零日志",
        "全部用户流量均流经服务商服务器"
      ],
      [
        "付费模式",
        "App Store 一次性付费工具技术服务费（最多绑定 10 台设备）",
        "按月或按年持续收取的线路租用费"
      ]
    ],
    "workflow": {
      "heading": "从节点创建、负载均衡到故障诊断，直观清晰",
      "sub": "点击下方步骤卡片，查看 SuperRay 如何将复杂的协议参数配置与排障流程转化为简洁的原生可视化交互。",
      "cards": [
        {
          "key": "create",
          "title": "全格式订阅自动配置与可视化手动创建",
          "desc": "粘贴任意格式订阅链接（Base64、Clash / Mihomo YAML、sing-box JSON、.ovpn、.conf）即可一键自动解析节点并同步流量配额；同时支持相机与 Mac 屏幕扫码，以及 19 种协议的基础、高级与 JSON 手动表单创建。",
          "tags": "全格式订阅 (Clash · sing-box · Base64) · 扫码 · 基础 / 高级 / JSON"
        },
        {
          "key": "nodes",
          "title": "四模式扁平化负载均衡",
          "desc": "将多个直连节点组合为单层高可用虚拟节点，支持多节点轮询、Google 204 最低延迟优选、实时轻载分配以及并发带宽叠加。",
          "tags": "轮询 · 204 最低延迟 · 实时轻载 · 并发叠加"
        },
        {
          "key": "diagnosis",
          "title": "四阶段连接故障精准诊断",
          "desc": "优先采用 HTTP 204 真实端到端测速；当连接异常时，按「本机网络 → 域名 DNS 解析 → 端口连通 → 协议认证握手」逐级定位具体原因。",
          "tags": "本机网络 → DNS 解析 → 端口连通 → 协议握手"
        }
      ]
    },
    "compareHeading": "纯客户端工具与传统商业 VPN 的区别"
  },
  "bento": {
    "eyebrow": "工程级深度与原生美学",
    "title": "桌面级的专业掌控，直觉化的 Apple 简约交互",
    "subtitle": "全面贯彻 iOS 27 与 macOS 27 液态玻璃设计规范，既让新手通过参数提示轻松上手，也为专业开发者提供精细到进程与报文级的操控面板。",
    "cards": [
      {
        "title": "macOS 指定应用全局 VPN",
        "body": "可单独指定某几个 Mac 应用（含辅助子进程）走全局 VPN，其余应用保持本地直连。内置状态栏网速与流量看板、抓包诊断、路由沙盒、DNS 检测与屏幕扫码。",
        "tags": [
          "指定应用全局 VPN",
          "utun / 系统代理",
          "抓包与沙盒",
          "状态栏看板",
          "屏幕扫码"
        ]
      },
      {
        "title": "按国家与地区智能分流",
        "body": "自动识别本机 IP 归属作为快捷建议（不强制默认勾选），配备 240+ 标准 3:2 旗帜，原生兼容导入 Xray JSON、Clash YAML 与 .list 分流规则。",
        "tags": [
          "本机 IP 建议",
          "Xray JSON",
          "Clash YAML",
          ".list 规则集",
          "GeoIP 更新"
        ]
      },
      {
        "title": "四模式专业负载均衡",
        "body": "将多个直连节点组合为单层高可用节点，支持轮询、Google 204 最低延迟、实时轻载及多节点并发带宽叠加。",
        "tags": [
          "多节点轮询",
          "204 延迟优选",
          "实时轻载",
          "并发带宽叠加"
        ]
      },
      {
        "title": "网络场景自动连接",
        "body": "按 Wi-Fi 名称（SSID）、蜂窝网与有线网络自动切换指定节点或直连，下拉控制中心即可免开 App 秒连。",
        "tags": [
          "按 SSID 绑定",
          "蜂窝 / 有线网",
          "控制中心秒连",
          "灵动岛状态"
        ]
      },
      {
        "title": "端到端加密同步与流量统计",
        "body": "配置经本地 AES-256-GCM 加密后通过私人 iCloud 同步，支持 Face ID 密钥保护与自定义周期流量池统计。",
        "tags": [
          "AES-256-GCM iCloud",
          "Face ID 保护",
          "superray:// 分享",
          "套餐流量池"
        ]
      },
      {
        "title": "全端原生适配",
        "body": "全面适配 iPhone、iPhone Duo、iPad 与 Apple Silicon Mac，默认英语并按设备语言自动匹配 8 国界面语言。",
        "tags": [
          "iPhone & Duo",
          "iPad 自适应",
          "macOS 原生",
          "8 国语言"
        ]
      }
    ]
  },
  "protocols": {
    "eyebrow": "全栈多协议兼容矩阵",
    "title": "支持 19 种协议与负载均衡",
    "subtitle": "支持粘贴全格式订阅链接（Base64、Clash / Mihomo YAML、sing-box JSON、.ovpn、WireGuard .conf）一键自动配置并同步套餐流量，支持手机相机与 Mac 屏幕直接识码，亦提供带参数说明的基础与高级手动创建表单。",
    "groups": [
      {
        "title": "现代 TLS 与高抗干扰传输",
        "desc": "完整支持 XTLS-Vision、REALITY、WebSocket、gRPC、HTTPUpgrade 与 XHTTP 参数调优。",
        "items": [
          "VLESS (REALITY / Vision)",
          "VMess",
          "Trojan",
          "AnyTLS",
          "ShadowTLS v3"
        ]
      },
      {
        "title": "QUIC 与高速低延迟 UDP 协议",
        "desc": "针对弱网与跨洋高丢包环境优化的 HTTP/3 及现代内核态设计传输协议。",
        "items": [
          "Hysteria2",
          "MASQUE (HTTP/3)",
          "TUIC v5",
          "WireGuard"
        ]
      },
      {
        "title": "经典加密与标准开发隧道",
        "desc": "涵盖 AEAD 与 SS-2022 全系加密算法，以及工程师常用的远程连接代理协议。",
        "items": [
          "Shadowsocks (AEAD / 2022)",
          "SSH 隧道",
          "SOCKS5",
          "HTTP / HTTPS"
        ]
      },
      {
        "title": "企业级与 Apple 原生标准 VPN",
        "desc": "手机端、iPad 端与 Mac 端全平台打通传统企业办公与标准网关协议。",
        "items": [
          "IKEv2",
          "Cisco IPsec",
          "L2TP / IPsec",
          "OpenVPN (UDP / TCP)"
        ]
      },
      {
        "title": "洋葱匿名路由与高阶拓扑组合",
        "desc": "内置三跳洋葱匿名链路以及多节点前置/落地链式组合能力。",
        "items": [
          "Tor 洋葱路由 (.onion)",
          "Multi-Hop 多跳链式代理",
          "四模式负载均衡节点"
        ]
      }
    ]
  },
  "licensing": {
    "eyebrow": "透明买断制正版授权",
    "title": "一次买断，十台设备通用",
    "body": "SuperRay 在 Apple App Store 收取的软件费用仅为客户端工具技术服务费，无任何订阅套路，无内购线路推销，无需注册第三方账号。",
    "bullets": [
      "同一购买 Apple ID 下支持在 iPhone、iPad 与 Mac 间跨端激活（单笔购买最多绑定 10 台设备）",
      "基于 Apple StoreKit 2 硬件级加密租约定时静默复核，日常使用无任何打扰",
      "贴心的软件版本更新识别机制，支持用户自由选择「立即更新」、「跳过此版本」或「永不提示」",
      "内置协议组件随大版本统一验证发布以保障极致稳定，同时支持离线 GeoIP 数据库独立一键更新"
    ]
  },
  "specs": {
    "heading": "软件规格与官方信息",
    "appNameLabel": "应用名称",
    "versionLabel": "当前版本",
    "platformsLabel": "支持设备平台",
    "languagesLabel": "多语言支持",
    "languagesValue": "8 国语言（自动匹配系统，默认英语）",
    "techProviderLabel": "技术提供方",
    "supportLabel": "用户反馈邮箱",
    "routingFormatsLabel": "兼容分流规则格式",
    "dataPolicyLabel": "数据与隐私机制",
    "dataPolicyValue": "100% 本地运行 · 零存储 · 绝不交易数据",
    "subFormatsLabel": "兼容订阅与配置格式"
  },
  "oss": {
    "outerCaption": "底层协议兼容实现中集成了部分经过稳定性验证的开源项目。",
    "buttonLabel": "开源说明",
    "modalTitle": "开源组件与内核致谢说明",
    "modalIntro": "SuperRay 在客户端交互界面、全平台自适应体验与系统网络扩展层独立研发的同时，在底层协议兼容实现中使用了以下优秀开源项目与内核，特此说明并致谢：",
    "modalFooter": "以上开源组件均作为内置本地模块随 SuperRay 整体版本统一联调与稳定性验证，避免因组件版本不匹配导致无法正常使用。",
    "items": {
      "xray": "用于处理 VLESS、VMess、Trojan、Shadowsocks、Hysteria2、MASQUE、WireGuard 等协议连接与流量路由分流。",
      "quicgo": "为自研 TUIC v5 原生扩展传输引擎提供 RFC 9000 QUIC 1.3、0-RTT 握手与 BBR 拥塞控制底层传输支持。",
      "utls": "为自研 AnyTLS、ShadowTLS v3、SSH 隧道与 OpenVPN 原生引擎提供 TLS 指纹拟态及 AEAD 密码学原语支持。",
      "tor": "用于提供三跳洋葱路由匿名链路与 .onion 网络连接能力。",
      "geodata": "提供全球国家与地区 IP 网段 (GeoIP) 及域名分类 (GeoSite) 离线匹配数据。"
    }
  },
  "faq": {
    "eyebrow": "常见问题解答",
    "title": "在使用前，让您清晰了解每一个细节",
    "subtitle": "关于 SuperRay 的客户端工具属性、支持协议范围、macOS 指定应用全局 VPN 以及隐私保护机制的权威解答。",
    "items": [
      {
        "q": "SuperRay 会提供 VPN 节点、服务器或代理线路服务吗？",
        "a": "绝不提供。SuperRay 只是一款纯粹的网络协议可视化操作与分流管理客户端工具，从不售卖、租用或提供任何节点、服务器或数据中转服务，也不对用户外部线路与 IP 提供 SLA 可用性保障。连接所需的服务器均由用户自行搭建或向第三方获取。"
      },
      {
        "q": "SuperRay 会收集、存储或分析我的上网数据吗？",
        "a": "绝不会。SuperRay 一次性付费下载后全部运行在您的本地设备上，没有账号注册体系，绝不收集、存储、分析，也绝不买卖或交易任何用户数据。可选的跨设备同步通过客户端本地 AES-256-GCM 加密后直接存入您个人的 Apple iCloud 容器。"
      },
      {
        "q": "Mac 端的「指定应用全局 VPN」是如何工作的？",
        "a": "在 macOS 上，您可以单独勾选某几个需要走代理通道的应用程序（例如开发终端、IDE 或特定浏览器），SuperRay 会自动追踪并接管所选应用及其子进程的网络连接，而电脑上的其余所有应用继续保持原生直连。"
      },
      {
        "q": "分流功能支持导入 Clash 或 Xray 的第三方分流规则吗？",
        "a": "完全支持。除了直观的多国家/地区 IP 分流与本机 IP 归属地智能推荐外，SuperRay 原生支持通过文件或快捷链接导入 Xray 分流 JSON、Clash YAML 规则与 rule-providers、Surge .list / .conf 规则集以及 superray://routing 协议链接。"
      },
      {
        "q": "用户提交第三方订阅链接时，SuperRay 可以直接一键自动配置好吗？",
        "a": "完全可以。无论是 Base64 混合多协议链接、Clash / Mihomo YAML、sing-box JSON，还是 OpenVPN (.ovpn)、WireGuard (.conf) 与 .superray 格式，只需粘贴订阅 URL 或导入文件，SuperRay 即可在本地一键自动解析生成节点、提取订阅分组名称（Profile-Title）、同步流量配额与到期日（Subscription-Userinfo），并按更新周期自动刷新。"
      },
      {
        "q": "连接失败或测速不可达时，软件会给出明确原因吗？",
        "a": "会的。SuperRay 优先采用 Google generate_204 真实端到端响应测速（自动回退 TCP 握手测速），并在连接遇到异常时详细诊断提示具体原因（如服务器不可达、端口不通、TLS 握手失败、UUID/认证参数有误或未配置节点等），方便快速排查。"
      },
      {
        "q": "单次购买可以在多少台苹果设备上使用？",
        "a": "在 App Store 完成一次性购买后，同一 Apple ID 最多可绑定并激活 10 台个人设备（涵盖 iPhone、iPhone Duo、iPad 与 Mac），后台自动静默完成正版授权复核。"
      },
      {
        "q": "为什么不开放手动单独升级底层协议内核？",
        "a": "为了保障极致的可用性与稳定性。单独替换未经适配的新版底层内核极易引发配置字段不兼容或系统网络扩展崩溃；因此所有底层组件均由研发团队完成全量兼容测试后随 SuperRay 版本统一发布，而无兼容风险的 GeoIP 地址库则支持您在设置中随时一键更新。"
      },
      {
        "q": "遇到技术问题或建议该如何联系？",
        "a": "您可随时发送邮件至官方用户反馈邮箱 service@superray.net 与技术提供方 Dcom Group Limited 取得联系。"
      }
    ]
  },
  "compliance": {
    "title": "客户端定位与数据隐私说明",
    "body": "本软件仅提供网络连接与协议分流管理能力，不提供任何节点、线路或数据中转服务。连接所需的服务器与传输过程均由您自行配置或向第三方获取，我们不对外部线路与 IP 提供可用性保障。收取的软件费用为客户端工具技术服务费；软件在本地运行，绝不收集、存储、分析，也绝不买卖或交易任何用户数据。任何使用行为须遵守所在地法律法规，违法违规行为由用户自行承担。"
  },
  "footer": {
    "tagline": "专为 iPhone、iPad 与 Mac 打造的原生协议连接与精准分流客户端工具。",
    "colProduct": "产品能力",
    "colCompliance": "合规与隐私",
    "colContact": "官方支持与信息",
    "licensingLink": "授权与技术规格",
    "privacyLink": "隐私政策与使用须知",
    "shortNotice": "纯本地协议连接与分流客户端工具，自带节点使用，不提供任何线路或中转服务，零数据留存。"
  },
  "privacy": {
    "title": "隐私政策与客户端使用须知",
    "metaDescription": "SuperRay 官方隐私政策与客户端工具使用须知（技术提供方：Dcom Group Limited）。100% 本地运行，不提供任何节点服务，零日志不存储任何用户数据。",
    "updatedLabel": "生效日期：2026 年 12 月",
    "sections": [
      {
        "h": "一、软件工具定位说明",
        "p": "SuperRay 由技术提供方 Dcom Group Limited 研发，是一款面向 iPhone、iPad 与 Mac 设备的本地网络协议可视化操作与分流管理客户端工具。SuperRay 从不提供任何节点、代理线路或数据中转服务，亦不对用户自行配置或向第三方获取的传输通道及 IP 提供任何 SLA 保障。"
      },
      {
        "h": "二、本地运行与零数据收集承诺",
        "p": "SuperRay 在您的设备本地独立运行，不设用户账号体系。我们绝不收集、存储、记录、分析，也绝不买卖或交易您的任何访问记录、DNS 请求、目标 IP、传输内容或您导入的节点配置凭据。"
      },
      {
        "h": "三、可选端到端加密 iCloud 同步与本机 IP 归属识别",
        "p": "当您主动开启 iCloud 多设备同步时，配置数据会在本地使用 AES-256-GCM 密钥完成端到端加密后直接存入您个人的 Apple iCloud 空间，技术提供方无法读取或解密。当您使用分流页本机 IP 国家智能推荐或手动更新 GeoIP 数据库时，仅由您的设备直接请求公开端点，不会向我们上传任何个人可识别遥测信息。"
      },
      {
        "h": "四、App Store 正版授权与设备席位校验",
        "p": "SuperRay 通过 Apple StoreKit 2 加密交易凭证校验一次性买断授权（单笔购买最多支持绑定 10 台个人设备），后台静默复核仅使用不可逆匿名硬件摘要与交易标识用于防止账号滥用共享与盗版篡改。"
      },
      {
        "h": "五、合法合规使用责任",
        "p": "您在 App Store 支付的一次性费用仅为客户端工具技术服务费。用户应严格遵守所在国家或地区的法律法规配置与使用本工具，因用户自身配置或违法违规行为产生的一切责任由用户自行承担。"
      }
    ]
  },
  "dl": {
    "title": "下载与正版授权",
    "subtitle": "通过 Apple 官方 App Store 获取 SuperRay。一次买断即可在同一 Apple ID 下跨端解锁 iPhone、iPad 与 Mac（最多绑定 10 台个人设备），无任何订阅续费，无需注册账号。",
    "storeBtn": "前往 App Store 获取",
    "platforms": [
      {
        "icon": "iphone",
        "name": "iPhone 与 iPhone Duo",
        "req": "iOS 17.0+ · 原生适配 iOS 27",
        "desc": "支持全部 19 种协议、多国 IP 智能分流、控制中心免开 App 一键秒连、相机扫码导入及 Wi-Fi / 蜂窝网络自动连接规则。"
      },
      {
        "icon": "ipad",
        "name": "iPad",
        "req": "iPadOS 17.0+ · 原生适配 iPadOS 27",
        "desc": "自适应横竖屏双栏工作台，支持台前调度与分屏多任务，轻松管理大型第三方分流规则集与负载均衡池。"
      },
      {
        "icon": "mac",
        "name": "Mac",
        "req": "macOS 14.0+ · Apple Silicon 原生",
        "desc": "独享「指定应用全局 VPN」、菜单栏常驻实时网速与流量看板，内置抓包诊断、路由沙盒、DNS 检测与屏幕二维码直接识取。"
      }
    ],
    "rules": [
      {
        "title": "一次性买断，无任何订阅套路",
        "desc": "App Store 支付的费用仅为客户端工具技术服务费，无按月或按年自动续费，无隐藏功能分级，更无任何内购线路推销。"
      },
      {
        "title": "同一 Apple ID 最多绑定 10 台设备",
        "desc": "单笔正版购买支持在您个人名下的 iPhone、iPhone Duo、iPad 与 Mac 之间同时激活使用，最多可绑定 10 台硬件设备。"
      },
      {
        "title": "StoreKit 2 后台静默正版复核",
        "desc": "基于 Apple StoreKit 2 硬件级加密凭证在后台定时静默完成授权校验，无需注册第三方账号，日常离线或在线使用零弹窗打扰。"
      },
      {
        "title": "跨设备恢复购买与自主更新控制",
        "desc": "更换或新增苹果设备时，使用原购买 Apple ID 点击「恢复购买」即可激活。版本更新支持选择「立即更新」、「跳过此版本」或「永不提示」，离线 GeoIP 库可随时独立更新。"
      }
    ],
    "stepsHeading": "三步快速开始使用",
    "steps": [
      {
        "title": "从 Apple App Store 下载安装",
        "desc": "在您的 iPhone、iPad 或 Mac 上使用同一购买 Apple ID 下载安装 SuperRay。"
      },
      {
        "title": "自动完成正版激活（可选开启加密同步）",
        "desc": "启动后通过 StoreKit 2 自动核验设备席位；如需多端共享配置，可开启本地 AES-256-GCM 端到端加密 iCloud 同步。"
      },
      {
        "title": "一键导入订阅或创建自有节点",
        "desc": "粘贴订阅或节点链接（自动识别 Base64、Clash YAML、sing-box JSON、.ovpn、.conf）、扫码或手动填写服务器参数，勾选分流国家/地区即可在本地建立连接。"
      }
    ]
  }
};
