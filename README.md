# SuperRay

原生 Apple 全平台网络协议可视化连接与精准 IP 分流客户端工具，支持 **iPhone**、**iPhone Duo（折叠双态）**、**iPad** 与 **macOS**，配套多语言官方网站源码。

- **官方网站**：https://superray.net
- **软件开发单位 / 技术提供方**：Dcom Group Limited
- **用户反馈邮箱**：service@superray.net

## 仓库目录结构

- [`SuperRay/`](./SuperRay)：原生 iOS 27 / iPadOS 27 / macOS 27 客户端工程（Swift 6 / SwiftUI / AppKit / Metal / NetworkExtension + 全自研 `0-GPL` `NativeProtocolCore` Go 扩展协议栈）
- [`web/`](./web)：`superray.net` 官方多语言（8 语种 SEO / GEO）静态站点源码

## 客户端定位与数据隐私声明

SuperRay 仅提供网络连接能力、协议可视化配置管理与精准分流工具，不提供任何节点、线路或数据中转服务，亦不对外部服务器或传输通道提供任何可用性或 SLA 保障。软件一次性付费后完全运行于用户本地设备，绝不收集、存储、买卖或分析任何用户数据。

## 快速构建

### 1. Apple 客户端（iOS / iPadOS / macOS）

```bash
cd SuperRay

# 编译自研 0-GPL 扩展协议框架（如需修改 NativeProtocolCore Go 源码）：
cd NativeProtocolCore && go test ./... && ./build_xcframework.sh && cd ..

# 一键构建 macOS 客户端与 iOS/iPadOS 通用包：
./scripts/build_ipa.sh unsigned

# 使用 Apple Developer Team 签名构建（启用完整 NetworkExtension utun 虚拟网卡与加密 iCloud 同步权限）：
DEVELOPMENT_TEAM=6VPX28436N ./scripts/build_ipa.sh signed-utun
```

### 2. 官方网站（`web/`）

```bash
cd web
npm run build
npm run verify
PORT=4321 npm run preview
```
