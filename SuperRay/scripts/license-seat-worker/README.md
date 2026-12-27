# SuperRay — 防共享账号（单笔购买最多绑定 10 台设备）部署说明

客户端已内置 **4 小时后台静默心跳复核 + 单笔购买订单设备数上限协议**（`MAX_DEVICES_PER_PURCHASE = 10`，即单笔 Apple ID 购买最多同时激活 10 台设备，30 天不活跃旧设备自动释放席位）。

服务端校验内置了 **Apple Root CA - G3 官方根证书 SHA-256 指纹锁定与完整 `x5c` 证书链 ECDSA 验签**，杜绝伪造自签 JWS 票据，并自动拦截已退款（`revocationDate`）订单。

## 一键部署到 Cloudflare Workers（零服务器成本）

1. 在 Cloudflare 创建 KV Namespace，命名为 `LICENSE_SEATS`。
2. 创建 Worker 并将路由绑定到 `https://superray.net/api/v1/license/heartbeat`，粘贴 `worker.js` 代码，绑定 KV 变量名 `LICENSE_SEATS`。
3. 部署生效后：
   - 正常正版用户（1~10 台设备）：后台每 4 小时全静默校验通过，支持 72 小时离线宽限缓存，**零密码弹窗打扰**。
   - 共享账号滥用（第 11 台及之后的设备）：静默心跳立即收到 `403 seat_limit_exceeded`，自动断开隧道并弹出正版购买拦截提示。
