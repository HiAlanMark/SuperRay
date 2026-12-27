# SuperRay (iOS / iPadOS / macOS Client)

基于纯原生 Apple **Swift 6 / SwiftUI / AppKit / Metal / NetworkExtension** 结合 `Xray-core (MPL-2.0)`、`Tor (BSD-3-Clause)` 与全自研 `0-GPL` 原生协议栈 `NativeProtocolCore` 打造的 **iOS 27 & macOS 27 液态玻璃（Liquid Glass）全平台协议连接与 IP 分流客户端**，完整适配 **iPhone**、**iPhone Duo**、**iPad** 与 **macOS**。

- **官方网站**：https://superray.net
- **软件开发单位 / 技术提供方**：Dcom Group Limited
- **用户反馈邮箱**：service@superray.net

## 核心特性

- **19 种全协议标准支持与 0-GPL 纯净架构**
  - **主流代理协议**：`VLESS`（`REALITY` / `XTLS-Vision` / `XHTTP` / `HTTPUpgrade` / `WS` / `gRPC`）、`VMess`（含 `mKCP` / `TCP-HTTP`）、`Trojan`、`Shadowsocks`（Classic AEAD & `SIP022 2022-blake3` & `UoT`）、`Hysteria2`（`Brutal` / `Salamander` / `udphop`）、`MASQUE`（标准 HTTP/3 & Cloudflare `WARP`）、`WireGuard`（`URI` & `.conf`）、`SOCKS5`、`HTTP / HTTPS`。
  - **全自研 0-GPL 扩展与隧道引擎（`NativeProtocolCore`）**：`TUIC v5`、`AnyTLS v2`、`ShadowTLS v3`、`SSH Tunnel (RFC 4254)`、`OpenVPN 2.6`（`UDP/TCP` + `tls-auth` / `tls-crypt` / `tls-crypt-v2` + `AES-GCM` / `ChaCha20-Poly1305` / `AES-CBC`）。
  - **洋葱路由与企业级系统 VPN**：内置 `Tor 0.4.9.18` 多跳洋葱网络（支持前置代理跳板）及 Apple 原生 `IKEv2`、`Cisco IPsec`、`L2TP over IPsec`。
- **全生态订阅一键自动配置**
  - 支持标准 Base64 / 明文混合协议订阅、`Clash / Mihomo` YAML (`proxies:`) 订阅、`sing-box` JSON (`outbounds` / `endpoints`) 订阅、`.ovpn`、`.conf` 与 `.superray` 专属分享包，自动提取套餐标题（`Profile-Title`）、已用/总流量配额（`Subscription-Userinfo`）、到期时间与自动更新周期。
- **4 种专业负载均衡与全场景自动网络切换**
  - 支持跨协议单节点组建负载均衡器（多路并发竞速、最低延迟优选、最低负载动态均衡、顺序轮询），严格防套娃。
  - 支持按 Wi-Fi / 指定 SSID / 蜂窝移动网 / Mac 有线网络自动连接、直连或自动切换至指定单节点/负载均衡组。
- **精准多国 IP 分流与 Mac 按应用全局 VPN**
  - 支持公网 IP 所在地自动识别推荐、多国多地区自由勾选（内置非 GPL `v2fly` `geoip.dat` / `geosite.dat` 并支持在线更新）、第三方 `Xray` / `Clash` 分流规则导入，以及 macOS 按指定 App 独立全局 VPN（`Per-App VPN`）。
- **多设备端到端加密 iCloud 同步与精细化流量套餐计费**
  - 支持 AES-GCM 256-bit 端到端加密同步，支持单节点、按订阅包或自定义多节点共享流量池计费统计，以及 8 国语言（英、简中、繁中、日、韩、俄、西、法）自适应与实时切换。

## 目录结构

- `SuperRay.xcodeproj`：原生多平台工程（`SuperRay`、`SuperRayTunnel`、`SuperRayWidget`）
- `App/`：主应用界面、状态引擎、协议配置编译器、全格式订阅解析器、流量计费与 Mac 工程工具箱
- `NativeProtocolCore/`：全自研 `0-GPL` Go 多协议与 OpenVPN L3 隧道核心源码及单测套件
- `CoreEngine/` & `Shared/`：`LibXray` / `SuperExtraCore` / `Tor` 运行时桥接与共享容器管理
- `Tunnel/`：`NEPacketTunnelProvider` 系统虚拟网卡（`utun`）隧道扩展
- `Widget/`：桌面、锁屏与控制中心快捷开关小组件（`WidgetKit` + `ControlWidget` + `AppIntents`）
- `Resources/`：官方品牌图标集与内置 `geoip.dat` / `geosite.dat`
- `scripts/build_ipa.sh`：一键编译打包 `SuperRay-macOS.app`、`SuperRay-Universal-iOS27.ipa` 与权限配置包

## 打包命令

```bash
# 生成本地通用包与 macOS 客户端：
./scripts/build_ipa.sh unsigned

# 使用 Apple Developer Team 签名打包（启用完整 utun 虚拟网卡与 iCloud 容器权限）：
DEVELOPMENT_TEAM=6VPX28436N ./scripts/build_ipa.sh signed-utun
```
