export default {
  "seo": {
    "title": "SuperRay — Native Protocol & IP Split-Routing Client Tool for iPhone, iPad & Mac",
    "description": "SuperRay is a native Apple network visualization, multi-protocol connection, and IP split-routing client tool for iPhone, iPhone Duo, iPad, and macOS. Supports 19 protocols, one-step subscription auto-setup (Base64, Clash YAML, sing-box JSON, .ovpn, .conf), macOS Per-App Global VPN, 4-mode Load Balancer, and Clash/Xray routing rules. 100% local execution, zero logs.",
    "keywords": "SuperRay, Apple network client, protocol routing tool, macOS Per-App VPN, IP split routing, VLESS, WireGuard, Hysteria2, IKEv2, OpenVPN, Tor client, Clash rules, Xray routing, iOS 27 Liquid Glass",
    "orgDescription": "Dcom Group Limited is the Technology Provider and software engineering team behind SuperRay, a native network protocol visualization and routing client tool for Apple platforms.",
    "featureList": [
      "Pure local protocol visualization and routing client tool (bring your own endpoints)",
      "Native iOS 27 & macOS 27 Liquid Glass UI for iPhone, iPhone Duo, iPad, and Mac",
      "Supports 19 protocols including VLESS, VMess, Trojan, Shadowsocks, Hysteria2, MASQUE, TUIC v5, WireGuard, IKEv2, IPsec, OpenVPN, SSH, and Tor (.onion)",
      "One-step universal subscription & config auto-setup (URI / Base64, Clash & Mihomo YAML, sing-box JSON, OpenVPN .ovpn, WireGuard .conf, .superray) with automatic Profile-Title & Subscription-Userinfo traffic quota sync",
      "macOS Per-App Global VPN targeting specific desktop applications and child processes",
      "Multi-country IP split-routing with automatic local IP detection and Xray JSON / Clash YAML / .list rule-set imports",
      "4-strategy flat Load Balancer (Round-Robin, Least-Ping, Least-Load, Concurrent Bandwidth Aggregation)",
      "Zero-knowledge AES-256-GCM iCloud sync, Face ID / Touch ID credential lock, and zero user data collection",
      "One-time App Store purchase valid on up to 10 personal Apple devices"
    ]
  },
  "nav": {
    "architecture": "Protocols",
    "features": "Capabilities",
    "protocols": "19 Protocols",
    "macosPro": "macOS",
    "faq": "FAQ",
    "toggleTheme": "Switch light or dark theme"
  },
  "pages": {
    "navHome": "Overview",
    "navRouting": "Routing",
    "navPrivacy": "Privacy & Open Source",
    "navDownload": "Download",
    "devicesStatLabel": "Personal Devices",
    "zeroLogsStatLabel": "Traffic Logs Stored",
    "transparencyCardTitle": "Privacy, Permissions & Open Source",
    "transparencyCardBody": "100% local execution, zero user accounts, full disclosure of every Apple system permission and integrated open-source engine.",
    "routePreviewHeading": "Live Route Verdict",
    "macToolCaptureDesc": "Inspect HTTP/HTTPS metadata and connection timing locally.",
    "macToolSandboxDesc": "Test any domain, CIDR, or app against active GeoIP & Clash/Xray rules.",
    "macToolDnsDesc": "Compare DoH, DoT, and UDP resolvers side by side.",
    "macToolQrTitle": "Screen QR Scan",
    "macToolQrDesc": "Import QR codes directly from your Mac display without a camera.",
    "permissionsHeading": "System Permissions Disclosure",
    "permissionsSub": "Every permission requested by SuperRay operates strictly on your device for explicit networking functions.",
    "permissionsList": [
      {
        "name": "NetworkExtension (Packet Tunnel / utun)",
        "scope": "Core Tunnel",
        "desc": "Creates the local virtual network interface to route packets according to your configured protocol and split-routing rules."
      },
      {
        "name": "Process Socket Routing (macOS)",
        "scope": "macOS Optional",
        "desc": "Identifies local socket PIDs via Darwin libproc so Per-App Global VPN routes only your chosen apps without inspecting traffic content."
      },
      {
        "name": "Camera & Mac Screen QR Scan",
        "scope": "On-Demand Only",
        "desc": "Triggered solely when you tap Scan QR Code to import an endpoint. Never runs in the background; zero images are saved or uploaded."
      },
      {
        "name": "Private iCloud Container",
        "scope": "Optional E2EE",
        "desc": "Used only when you enable multi-device sync. Configurations are encrypted locally with AES-256-GCM before reaching your personal Apple iCloud."
      },
      {
        "name": "Face ID / Touch ID",
        "scope": "Secure Enclave",
        "desc": "Evaluated strictly by Apple LocalAuthentication to unlock masked node credentials and QR codes. Biometric data never reaches the app."
      },
      {
        "name": "Wi-Fi SSID Observation",
        "scope": "Scene Automation",
        "desc": "Read locally only if you configure automatic per-SSID connection rules."
      }
    ],
    "uiConnected": "Connected",
    "uiDisconnected": "Disconnected",
    "uiTapHint": "Click crystal disc to toggle local tunnel",
    "uiByRegion": "By Region",
    "uiRegionSub": "Route automatically by destination IP country",
    "uiGlobalProxy": "Global",
    "uiDirect": "Direct",
    "uiDownlink": "Download",
    "uiUplink": "Upload",
    "uiLiveWaveform": "Live Traffic",
    "uiLanDirect": "Local LAN Direct",
    "uiAdBlock": "Ad & Tracker Block",
    "uiBypassSelected": "Selected Direct",
    "uiProxySelected": "Selected Tunnel",
    "uiAutoIpRecommend": "Detected IP region (Suggested, never forced)",
    "uiClickFlagsHint": "Click flags on the left to preview live routing:",
    "exploreRoutingCta": "Explore Smart Routing",
    "exploreMacCta": "Explore macOS Pro",
    "uiControlCenterTitle": "Control Center",
    "uiControlCenterSub": "1-Tap Silent Connect",
    "uiTunnelVerdict": "Tunnel (utun)",
    "uiBlockedVerdict": "Blocked"
  },
  "hero": {
    "badge": "SuperRay v1.0.0",
    "platformsPill": "iPhone · iPad · Mac",
    "titleLead": "Native Protocol Client ",
    "titleHighlight": "for Apple Devices.",
    "lead": "Connect and split-route your own endpoints across iPhone, iPad, and Mac. Pure client tool, 100% local execution, zero logs.",
    "toolNoticeTitle": "Pure Client Tool: ",
    "toolNoticeBody": "SuperRay manages local protocol connections and split-routing only. It never sells or provides VPN nodes, lines, or traffic relay services.",
    "primaryCta": "Download on the App Store",
    "secondaryCta": "How It Works",
    "trust1": "Bring Your Own Nodes",
    "trust2": "100% Local · Zero Logs",
    "trust3": "Up to 10 Devices"
  },
  "stage": {
    "interactiveHint": "Click the glass orb to preview live connection",
    "connectedStatus": "Tunnel Active · 38 ms",
    "idleStatus": "Ready · Click Orb to Connect",
    "tabConnect": "Connect",
    "tabNodes": "Endpoints",
    "tabRouting": "Routing",
    "tabToolbox": "Toolbox",
    "tabSettings": "Settings",
    "menuBarTitle": "Menu Bar Monitor",
    "quotaSample": "Pool: 128.4 GB / 500 GB",
    "endpointLabel": "User-Configured Endpoint",
    "perAppLabel": "macOS Per-App Global VPN",
    "toolCapture": "Packet Capture",
    "toolSandbox": "Route Sandbox",
    "toolDns": "DNS Check",
    "toolBalancer": "Load Balancer",
    "iconStripLabel": "Built-in iOS 27 & macOS 27 App Icons:",
    "iconAutoLight": "Auto / Light",
    "iconDark": "Dark",
    "iconBlue": "Star Blue"
  },
  "arch": {
    "eyebrow": "Transparent Tool Architecture",
    "title": "A Pure Local Tool. Zero Relay.",
    "subtitle": "Understanding SuperRay takes five seconds: think of it like an SSH client or web browser for modern network protocols. Everything executes directly on your Apple Silicon & iOS hardware.",
    "step1Title": "SuperRay Client (On Your Device)",
    "step1Body": "Compiles your protocol parameters, manages Apple NetworkExtension (utun) & system proxy tunnels, matches offline GeoIP/rule-sets, and isolates macOS per-app sockets locally.",
    "step2Title": "Your Self-Hosted or 3rd-Party Endpoint",
    "step2Body": "Encrypted packets travel straight from your Apple device to the server, enterprise gateway, or subscription node you configure yourself.",
    "step3Title": "Destination Networks & Apps",
    "step3Body": "Selected regions or designated apps route through your tunnel, while local domestic traffic connects directly at full native line speed.",
    "zeroTitle": "Zero Relay · Zero Account · Zero Telemetry:",
    "zeroBody": "Dcom Group Limited operates no proxy servers, requires no account sign-up, and never touches, logs, or trades your network data.",
    "tableHeaders": [
      "Dimension",
      "SuperRay (Native Client Tool)",
      "Traditional Commercial VPN Services"
    ],
    "tableRows": [
      [
        "Core Role",
        "Pure local protocol visualization, connection & split-routing software tool",
        "Bundled server rental & traffic relay subscription"
      ],
      [
        "Server / Node Source",
        "100% user-configured (self-hosted VPS, corporate gateway, universal subscription URL, or URI/QR)",
        "Closed vendor-operated server pool only"
      ],
      [
        "Protocol Coverage",
        "19 protocols + 4-mode Load Balancer + Multi-Hop chains in one unified UI",
        "Typically locked to 1–2 proprietary protocols"
      ],
      [
        "Routing & App Precision",
        "Multi-country IP split, Clash/Xray rule-sets, and macOS Per-App Global VPN",
        "Coarse all-or-nothing tunnel switching"
      ],
      [
        "Privacy & Data Path",
        "100% local execution; zero user traffic or logs ever reach the developer",
        "All traffic transits vendor-owned infrastructure"
      ],
      [
        "Payment Model",
        "One-time App Store tool purchase (up to 10 personal devices)",
        "Recurring monthly or annual service fees"
      ]
    ],
    "workflow": {
      "heading": "Configure, Balance, and Diagnose Visually",
      "sub": "Click each step below to preview how SuperRay turns complex protocol parameters and fault isolation into clean native controls.",
      "cards": [
        {
          "key": "create",
          "title": "One-Step Subscriptions & Guided Manual Creation",
          "desc": "Paste any subscription URL (Base64, Clash / Mihomo YAML, sing-box JSON, .ovpn, .conf) to auto-configure nodes and sync traffic quotas, scan QR codes, or build any of the 19 protocols via Basic, Advanced, and JSON forms.",
          "tags": "Subscriptions (Clash · sing-box · Base64) · URI / QR · Basic / Advanced / JSON"
        },
        {
          "key": "nodes",
          "title": "4-Mode Flat Load Balancer",
          "desc": "Group multiple direct endpoints into one virtual high-availability node using Round-Robin, Google 204 Least-Ping, Least-Load, or Concurrent Bandwidth Aggregation.",
          "tags": "Round-Robin · 204 Least-Ping · Least-Load · Race"
        },
        {
          "key": "diagnosis",
          "title": "4-Stage Connection Fault Diagnosis",
          "desc": "End-to-end HTTP 204 latency probing isolates failures across Local Network, Server DNS Lookup, Port Reachability, and Protocol Handshake.",
          "tags": "Local Network → DNS → Port → Handshake"
        }
      ]
    },
    "compareHeading": "Client Tool vs. Commercial VPN Services"
  },
  "bento": {
    "eyebrow": "Engineered for Power & Clarity",
    "title": "Desktop-Class Depth. Effortless Apple Simplicity.",
    "subtitle": "Every control is crafted with iOS 27 and macOS 27 Liquid Glass precision — giving beginners intuitive visual guidance and network engineers surgical control.",
    "cards": [
      {
        "title": "Per-App Global VPN on Mac",
        "body": "Route only chosen macOS apps (and their helper sub-processes) through your tunnel while all other apps stay direct. Includes Menu Bar speed monitor, packet capture, route sandbox, DNS check, and screen QR scan.",
        "tags": [
          "Per-App Global VPN",
          "utun / System Proxy",
          "Packet Capture",
          "Menu Bar Monitor",
          "Screen QR Scan"
        ]
      },
      {
        "title": "Smart IP Split-Routing",
        "body": "Recommends your local IP country automatically (never force-selected) with 240+ crisp 3:2 flags. Supports one-tap import of Xray JSON, Clash YAML, Surge .list, and superray://routing links.",
        "tags": [
          "Auto IP Recommendation",
          "Xray JSON",
          "Clash YAML",
          ".list Rule-Sets",
          "Offline GeoIP"
        ]
      },
      {
        "title": "4-Mode Load Balancer",
        "body": "Combine multiple direct nodes into one flat virtual endpoint using Round-Robin, Google 204 Least-Ping, Least-Load, or Concurrent Bandwidth Aggregation.",
        "tags": [
          "Round-Robin",
          "Least-Ping (204)",
          "Least-Load",
          "Bandwidth Aggregation"
        ]
      },
      {
        "title": "Scene Automation & Quick Toggle",
        "body": "Auto-switch endpoints by Wi-Fi SSID, Cellular, or Wired Ethernet, and toggle silently from iOS Control Center without opening the app.",
        "tags": [
          "Per-SSID Policy",
          "Cellular & Ethernet",
          "Control Center ✦ Toggle",
          "Dynamic Island"
        ]
      },
      {
        "title": "E2EE Sync & Traffic Quotas",
        "body": "Sync configs via client-side AES-256-GCM encrypted iCloud, lock credentials with Face ID / Touch ID, and track custom monthly traffic pools.",
        "tags": [
          "AES-256-GCM iCloud",
          "Face ID / Touch ID",
          "superray:// Share",
          "Custom Quota Pools"
        ]
      },
      {
        "title": "Native Across Every Apple Screen",
        "body": "Designed natively for iPhone, iPhone Duo, iPad, and Apple Silicon Mac with < 0.5% idle CPU and 8 auto-matched interface languages (English default).",
        "tags": [
          "iPhone & iPhone Duo",
          "iPad Spatial UI",
          "macOS Native",
          "8 Languages"
        ]
      }
    ]
  },
  "protocols": {
    "eyebrow": "Universal Protocol Compatibility",
    "title": "19 Protocols & Load Balancing",
    "subtitle": "Auto-configure entire subscriptions in one tap (Base64, Clash / Mihomo YAML, sing-box JSON, .ovpn, WireGuard .conf with automatic quota & expiry sync), scan QR codes via camera or Mac screen, or build manually with inline parameter hints.",
    "groups": [
      {
        "title": "Modern TLS & Stealth Transports",
        "desc": "Full visual configuration for XTLS-Vision, REALITY, WebSocket, gRPC, HTTPUpgrade, and XHTTP.",
        "items": [
          "VLESS (REALITY / Vision)",
          "VMess",
          "Trojan",
          "AnyTLS",
          "ShadowTLS v3"
        ]
      },
      {
        "title": "QUIC & High-Throughput UDP",
        "desc": "Congestion-optimized UDP & HTTP/3 tunneling for high-loss or long-haul links.",
        "items": [
          "Hysteria2",
          "MASQUE (HTTP/3)",
          "TUIC v5",
          "WireGuard"
        ]
      },
      {
        "title": "Classic Ciphers & Standard Proxies",
        "desc": "Complete AEAD & 2022 cipher suites plus standard developer workstation tunnels.",
        "items": [
          "Shadowsocks (AEAD / 2022)",
          "SSH Tunnel",
          "SOCKS5",
          "HTTP / HTTPS"
        ]
      },
      {
        "title": "Enterprise & Native System VPN",
        "desc": "Standards-compliant corporate and remote-gateway VPN protocols across iOS, iPadOS & macOS.",
        "items": [
          "IKEv2",
          "Cisco IPsec",
          "L2TP / IPsec",
          "OpenVPN (UDP / TCP)"
        ]
      },
      {
        "title": "Onion Anonymity & Advanced Topologies",
        "desc": "Multi-hop relay chaining and decentralized 3-hop onion routing support.",
        "items": [
          "Tor Onion Routing (.onion)",
          "Multi-Hop Relay Chain",
          "4-Mode Load Balancer"
        ]
      }
    ]
  },
  "licensing": {
    "eyebrow": "Fair One-Time Tool Licensing",
    "title": "Pay Once. Use on 10 Devices.",
    "body": "SuperRay charges a transparent one-time software tool fee via the official Apple App Store — no hidden subscriptions, no upsells, and no account registration.",
    "bullets": [
      "Unlocks iPhone, iPad, and Mac under your purchasing Apple ID (up to 10 personal devices)",
      "Silent StoreKit 2 cryptographic verification — zero disruptive popups during daily use",
      "Respectful version update notifications with Update Now, Skip This Version, or Never Remind",
      "100% offline-capable local operation with updatable GeoIP & GeoSite databases"
    ]
  },
  "specs": {
    "heading": "Technical Specifications",
    "appNameLabel": "Application Name",
    "versionLabel": "Current Release",
    "platformsLabel": "Supported Platforms",
    "languagesLabel": "Interface Languages",
    "languagesValue": "8 Languages (Auto-Matched, English Default)",
    "techProviderLabel": "Technology Provider",
    "supportLabel": "User Feedback & Support",
    "routingFormatsLabel": "Compatible Rule Formats",
    "dataPolicyLabel": "Privacy & Data Architecture",
    "dataPolicyValue": "100% Local · Zero Logs · Zero Data Trading",
    "subFormatsLabel": "Subscription & Config Formats"
  },
  "oss": {
    "outerCaption": "Integrates verified open-source protocol components locally.",
    "buttonLabel": "Open-Source Acknowledgements",
    "modalTitle": "Open-Source Components & Acknowledgements",
    "modalIntro": "While SuperRay’s client interface, multi-platform experience, and Apple NetworkExtension architecture are independently engineered, underlying protocol compatibility incorporates and acknowledges the following open-source projects:",
    "modalFooter": "All open-source components are bundled locally and validated uniformly with each SuperRay release for stability and security.",
    "items": {
      "xray": "Protocol transport and routing engine for VLESS, VMess, Trojan, Shadowsocks, Hysteria2, MASQUE, and WireGuard.",
      "quicgo": "Provides RFC 9000 QUIC 1.3, 0-RTT handshake, and BBR congestion control transport primitives for SuperRay’s native TUIC v5 engine.",
      "utls": "Provides TLS ClientHello fingerprint mimicry and SSH/AEAD cryptographic primitives for SuperRay’s native AnyTLS, ShadowTLS v3, SSH, and OpenVPN engines.",
      "tor": "Three-hop onion routing circuit establishment and .onion connectivity.",
      "geodata": "Offline global country/region IP CIDR (GeoIP) and domain category (GeoSite) matching datasets."
    }
  },
  "faq": {
    "eyebrow": "Frequently Asked Questions",
    "title": "Clear Answers Before You Download",
    "subtitle": "Everything you need to know about SuperRay’s tool positioning, supported protocols, macOS Per-App VPN, and privacy guarantees.",
    "items": [
      {
        "q": "Does SuperRay provide VPN servers, nodes, or subscription lines?",
        "a": "No. SuperRay is strictly a pure client software tool for protocol visualization, connection management, and traffic split-routing. We never sell, rent, or provide any servers, nodes, or data relay services. You must configure your own self-hosted server, corporate gateway, or third-party compatible endpoint."
      },
      {
        "q": "Does SuperRay collect, log, or analyze my browsing data?",
        "a": "Never. SuperRay runs entirely locally on your iPhone, iPad, or Mac without any user account system. We do not collect, store, analyze, buy, or sell any user network traffic or personal data. Optional multi-device sync uses end-to-end AES-256-GCM encryption directly inside your private Apple iCloud container."
      },
      {
        "q": "How does macOS Per-App Global VPN work?",
        "a": "On macOS, SuperRay can selectively route only the specific applications you choose (including their background helper processes) through your encrypted tunnel while all other macOS apps continue connecting directly without global interference."
      },
      {
        "q": "Which third-party split-routing rule formats can I import?",
        "a": "In addition to visual multi-country IP split-routing with automatic local IP country recommendation, SuperRay natively imports Xray Routing JSON objects, Clash YAML rules and rule-providers, Surge .list / .conf rule sets, and one-tap superray://routing quick links."
      },
      {
        "q": "Can SuperRay automatically configure third-party subscription links and formats?",
        "a": "Yes. Paste any compatible subscription URL or file — including Base64 / mixed multi-protocol links, Clash & Mihomo YAML, sing-box JSON, OpenVPN (.ovpn), WireGuard (.conf), or .superray — and SuperRay automatically parses all supported endpoints, extracts group names (Profile-Title), syncs traffic quotas and expiry dates (Subscription-Userinfo), and schedules periodic updates locally."
      },
      {
        "q": "Which network protocols are supported out of the box?",
        "a": "SuperRay supports 19 protocols: VLESS (XTLS-Vision & REALITY), VMess, Trojan, Shadowsocks (AEAD & 2022), Hysteria2, MASQUE (HTTP/3), TUIC v5, WireGuard, AnyTLS, ShadowTLS v3, SSH, SOCKS5, HTTP/HTTPS, IKEv2, Cisco IPsec, L2TP/IPsec, OpenVPN (UDP/TCP), Tor 3-hop Onion Routing (.onion), plus Multi-Hop chains and a 4-strategy Load Balancer."
      },
      {
        "q": "How are latency and speed measured in SuperRay?",
        "a": "SuperRay prioritizes real end-to-end HTTP 204 latency probing (using Google generate_204 URL tests through the live protocol stack by default, with automatic TCP handshake fallback) so displayed milliseconds reflect actual usability rather than misleading ICMP echoes."
      },
      {
        "q": "How many Apple devices can I use with one purchase?",
        "a": "A single one-time App Store purchase under your Apple ID authorizes SuperRay across up to 10 personal Apple devices (spanning iPhone, iPhone Duo, iPad, and Mac) with silent background StoreKit 2 seat verification."
      },
      {
        "q": "How do I contact support or submit feedback?",
        "a": "You can reach the technology provider Dcom Group Limited anytime at service@superray.net for software bug reports, protocol compatibility feedback, or licensing assistance."
      }
    ]
  },
  "compliance": {
    "title": "Client Positioning & Data Privacy Notice",
    "body": "SuperRay provides network connection and protocol split-routing management capabilities only; it does not provide any nodes, lines, or data relay services. Servers and transmission channels are configured or obtained independently by the user, and no availability or SLA guarantee is provided for external endpoints or IPs. The software runs locally on your device after a one-time purchase and never collects, stores, buys, sells, or trades any user data. Users are solely responsible for complying with applicable laws and regulations."
  },
  "footer": {
    "tagline": "Native Apple protocol visualization, connection, and precision split-routing client tool.",
    "colProduct": "Product",
    "colCompliance": "Privacy & Info",
    "colContact": "Support & Metadata",
    "licensingLink": "Licensing & Specs",
    "privacyLink": "Privacy Policy & Terms",
    "shortNotice": "Pure local client tool — bring your own endpoints, zero traffic relay, zero logs stored."
  },
  "privacy": {
    "title": "Privacy Policy & Client Tool Terms of Use",
    "metaDescription": "Official Privacy Policy and Client Tool Terms of Use for SuperRay by Dcom Group Limited. 100% local execution, zero traffic logging, zero data trading.",
    "updatedLabel": "Effective Date: December 2026",
    "sections": [
      {
        "h": "1. Software Positioning (Pure Local Client Tool)",
        "p": "SuperRay, developed by Technology Provider Dcom Group Limited, is a local network protocol visualization, connection, and split-routing client tool for iOS, iPadOS, and macOS. SuperRay does not operate, sell, or provide any VPN servers, proxy nodes, or data relay services, nor does it provide SLA guarantees for user-configured external servers or IPs."
      },
      {
        "h": "2. Zero Data Collection & Local-Only Execution",
        "p": "SuperRay executes locally on your Apple hardware. We do not require user registration, and we never collect, log, store, inspect, sell, or trade your browsing history, DNS queries, destination IPs, traffic payloads, or imported server credentials."
      },
      {
        "h": "3. Optional End-to-End Encrypted iCloud Sync & IP Region Detection",
        "p": "If you enable iCloud Sync, your configurations are encrypted locally on your device using AES-256-GCM before being stored in your personal Apple iCloud account; Dcom Group Limited cannot access or decrypt them. When you voluntarily trigger local IP region recommendation or GeoIP database updates, your device queries public GeoIP/GitHub endpoints directly without routing identifiable telemetry to us."
      },
      {
        "h": "4. App Store Licensing & Device Seat Verification",
        "p": "SuperRay validates your one-time purchase using Apple StoreKit 2 cryptographic JWS transactions and enforces up to 10 personal hardware devices per purchase using an anonymized, non-reversible hardware hash and transaction reference solely for anti-piracy seat enforcement."
      },
      {
        "h": "5. User Responsibility",
        "p": "The one-time fee paid on the App Store is strictly a software tool technical fee. Users must configure and use SuperRay in compliance with all applicable local laws and network regulations and bear sole responsibility for their self-configured connections."
      }
    ]
  },
  "dl": {
    "title": "Download & Licensing",
    "subtitle": "Get SuperRay from the official Apple App Store. One transparent purchase unlocks iPhone, iPad, and Mac under your Apple ID — zero subscriptions, zero account sign-up.",
    "storeBtn": "Download on the App Store",
    "platforms": [
      {
        "icon": "iphone",
        "name": "iPhone & iPhone Duo",
        "req": "iOS 17.0+ · iOS 27 Ready",
        "desc": "All 19 protocols, multi-country IP split-routing, Control Center 1-tap silent toggle, camera QR import, and Wi-Fi / Cellular automation."
      },
      {
        "icon": "ipad",
        "name": "iPad",
        "req": "iPadOS 17.0+ · iPadOS 27 Ready",
        "desc": "Adaptive portrait & landscape split cockpit, Stage Manager & Split View multitasking, 4-mode load balancers, and rule-set management."
      },
      {
        "icon": "mac",
        "name": "Mac",
        "req": "macOS 14.0+ · Apple Silicon",
        "desc": "Per-App Global VPN for chosen desktop apps, Menu Bar live speed & quota monitor, packet capture, route sandbox, DNS check, and screen QR scan."
      }
    ],
    "rules": [
      {
        "title": "One-Time Purchase, Zero Subscriptions",
        "desc": "The App Store fee is strictly a one-time client tool fee. There are no monthly or annual renewals, no hidden tiers, and no server upsells."
      },
      {
        "title": "1 Apple ID · Up to 10 Personal Devices",
        "desc": "Your single purchase authorizes up to 10 personal Apple devices simultaneously across iPhone, iPhone Duo, iPad, and Mac signed into your Apple ID."
      },
      {
        "title": "Silent StoreKit 2 Verification",
        "desc": "Entitlements are verified silently in the background via Apple StoreKit 2 cryptographic transactions — zero login walls or popups during daily work."
      },
      {
        "title": "Easy Restore & Respectful Updates",
        "desc": "Switching hardware? Tap Restore Purchase anytime. App update checks let you choose Update Now, Skip Version, or Never Remind, while GeoIP updates independently."
      }
    ],
    "stepsHeading": "Get Started in 3 Steps",
    "steps": [
      {
        "title": "Install from the Apple App Store",
        "desc": "Download SuperRay on your iPhone, iPad, or Mac using your purchasing Apple ID."
      },
      {
        "title": "Automatic Entitlement & Optional iCloud Sync",
        "desc": "StoreKit 2 activates your device seat automatically. Enable AES-256-GCM encrypted iCloud sync if you want configs shared across your devices."
      },
      {
        "title": "Import Subscription or Endpoint & Connect",
        "desc": "Paste a subscription URL (Base64, Clash YAML, sing-box JSON, .ovpn, .conf), scan a QR code, or create a node manually, choose your IP split-routing regions, and connect locally."
      }
    ]
  }
};
