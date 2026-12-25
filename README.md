# Komari6 — iOS 6 原生拟物化服务器监控客户端

[![Release](https://img.shields.io/github/v/release/tookdes/Komari6?label=Release)](https://github.com/tookdes/Komari6/releases)
![Language](https://img.shields.io/badge/Objective--C-ARC-orange)
![Platform](https://img.shields.io/badge/iOS-6.0%2B%20(ARMv7)-blue?logo=apple)
![TLS](https://img.shields.io/badge/OpenSSL%201.1.1w-TLS%201.3%20%2F%201.2-success)
![Package](https://img.shields.io/badge/Format-DEB%20(%2FApplications)-lightgrey)

基于 [Fourgetu/komari-app](https://github.com/Fourgetu/komari-app)（对标 `v1.3.3` 与 `origin/ios` 全量特性）使用 **纯原生 Objective-C（ARC）+ CoreGraphics + Theos** 面向 **iOS 6.0+（ARMv7）** 设备完整重写的 [komari-monitor/komari](https://github.com/komari-monitor/komari) 拟物化监控与运维客户端。

拒绝套壳与扁平大留白，全面采用 **Apple HIG + Apple 股市 / iStat 精密仪器风** 拟物界面，并内置静态 OpenSSL 1.1.1w 网络栈，让十余年前的 iPhone 4 / 4S / 5 在 2026 年依然能顺畅直连 Cloudflare / Let's Encrypt 现代 HTTPS 面板或放在桌面底座作为 24 小时常亮机柜副屏使用。

---

## 下载与安装（越狱 iOS 6.0+ / ARMv7）

前往本仓库 [**Releases**](https://github.com/tookdes/Komari6/releases) 下载最新 `.deb` 安装包（已于 `iPhone 5 / iOS 6.1.4` 实机验证安装与运行）：

```sh
# 1. 从 macOS 传输安装包到 iOS 6 设备（注意旧版 OpenSSH 参数与 -O）
scp -O -oHostKeyAlgorithms=+ssh-rsa -oPubkeyAcceptedAlgorithms=+ssh-rsa \
  com.komari.monitor6_1.3.3_iphoneos-arm.deb root@<设备IP>:/tmp/komari6.deb

# 2. SSH 登录并安装，以 mobile 用户刷新主屏图标缓存
ssh -oHostKeyAlgorithms=+ssh-rsa -oPubkeyAcceptedAlgorithms=+ssh-rsa root@<设备IP> \
  "dpkg -i /tmp/komari6.deb && rm -f /tmp/komari6.deb && su mobile -c /usr/bin/uicache"
```

> 首次打开后可在「总览」或「设置」添加自建 Komari 站点，支持 **访客免登**、**管理员账密（含 2FA 两步验证）** 与 **`Bearer API Key`**，并支持跳过自签 HTTPS 证书校验（适合 Homelab 内网面板）。

---

## 核心特性与 iOS 6 专项适配

### 1. 现代 HTTPS / WebSocket 原生通信引擎
- **绕过 iOS 6 过时 `SecureTransport`**：静态链接 `ARMv7` OpenSSL 1.1.1w（`Vendor/openssl`）并内置 Mozilla `cacert.pem`，原生支持 **TLS 1.3 / TLS 1.2**、**SNI**、现代 AEAD 套件、HTTP/1.1 Keep-Alive 连接池、`chunked` + `gzip` 解压与 **RFC 6455 WebSocket**。
- **双协议与离线容错**：兼容 `POST /api/rpc2`（JSON-RPC 2.0）、`/api/*` REST 自动降级与 `GET /api/rpc2` 实时推送；遇到 `429` 自动按 `Retry-After` 退避；冷启动秒开本地快照缓存，退后台自动暂停实时流。
- **双重安全凭据存储**：`KMVault` 优先写入系统 Keychain，针对部分老旧越狱环境钥匙串权限异常（如 `-25300`），自动回退到 `0600` 权限沙盒私有文件。

### 2. 原生 iOS 6 拟物化视觉体验
- **三套纹理化皮肤**：内置 **经典拉丝银蓝**、**翡翠机房亚麻** 与 **深邃机架（底座暗色）**，全界面遵循 iOS 6 压花浮雕面板、内凹液晶槽、Aqua 玻璃进度条、原生 `79×27` 开关与水滴下拉 `UIRefreshControl`。
- **30+ 地区矢量高光小国旗**：由于 iOS 6 尚未内置现代多国国旗 Emoji（`HK` / `SG` / `TW` 等会显示为方框），改用 CoreGraphics 绘制带高光玻璃层与金属边框的 `20×14pt` 拟物国旗徽章，长尾地区自动回退为金属代码铭牌。
- **原生应用图标与 4 寸全屏启动图**：使用 iOS 6 官方 `118×120` 遮罩/高光/阴影合成全套 `Icon*.png`，并完整提供 `Default.png`、`Default@2x.png` 与 iPhone 5 专用 `Default-568h@2x.png`（`640×1136`）。

### 3. 全量监控与管理员运维功能
- **监控总览**：`2×3` 自绘微缩仪表盘（访客「在线节点」/ 管理员「资产月支出」+ 多币种汇率折算、三网丢包液柱、6 段 CPU EQ、双通道实时带宽示波器、今日流量、稳定度 `SSS..C` 等级章）+ **12 列可交互机柜 3D LED 矩阵** + 临期主机列表与稳定度排行榜。
- **节点列表**：原生 `UISearchBar` 搜索、8 维度排序菜单、横向国旗地区/离线胶囊筛选、全功能 Aqua 卡片（14 灯珠吞吐指示、22 格流量管、三网延迟与今日峰值弹窗）与紧凑机架单行视图。
- **节点详情 & 股市风触控图表**：3 联环形仪表盘、离线 CPU 算力评级（`S..D` + PassMark 跳转）、商家/ASN/多源 IPGeo 归属识别；经典 iOS 6 Stocks.app 风格触控十字游标图表，支持 **实时（4s 自动轮询）/ 1h / 4h / 1d / 7d**、6 组负载趋势图及多线 Ping 曲线（MAD 削峰平滑 / 断点连线 / `Min / Avg / P99 / Max` 统计）。
- **管理员运维中心（6 大工具）**：节点增删改 + 离线 Agent 安装脚本二维码（纯 C `qrcodegen`）、**Komari v1.6+ 流量账期配置/手动校准/重置**、Ping 探测任务管理、批量远程命令（自动捕获并弹窗校验 2FA 动态码）、离线通知开关与宽限期、审计日志筛选与活跃会话踢除。
- **桌面底座常亮与本地告警**：支持 **桌面底座常亮监控模式（`idleTimerDisabled`）**、前台顶部预警横幅、后台及节点到期日 `UILocalNotification` 本地提醒。

---

## 目录说明

```text
Komari6/
├── Makefile                  # Theos 编译配置 (iphone:clang:10.3:6.0, armv7, ARC)
├── control                   # DEB 包信息 (Package: com.komari.monitor6)
├── PLAN-iOS6.md              # iOS 6 移植架构与分阶段规划文档
├── Tools/
│   ├── generate_ios6_assets.py   # 应用图标 / 启动图 / TabBar 模板图标生成脚本
│   └── ios6_icon_kit/            # iOS 6 官方 118x120 Mask / Overlay / Shadow 套件
├── Vendor/
│   ├── openssl/              # armv7 min-ios 6.0 静态 libssl.a / libcrypto.a 与头文件
│   └── qrcodegen/            # 纯 C ISO 18004 二维码编码器
├── Resources/                # Info.plist, cacert.pem, Icon*.png, Default*.png, tab_*.png
└── Sources/
    ├── App/                  # 入口、AppDelegate、KMTheme 拟物视觉引擎
    ├── Core/                 # KMCompat, OpenSSL TLS/WS 传输, RPC2/REST, Vault, Cache, Ping/CPU/Geo 服务
    ├── Models/               # ServerProfile, AppSettings, KomariModels, ClusterStore
    └── UI/                   # Overview, Nodes, NodeDetail, Sites, Admin, Settings, Common
```

*(注：Fork 仓库中同时保留了上游 Flutter 源码目录 `lib/`、`ios/`、`android/` 作为业务与接口对照基线；`Makefile` 仅编译打包原生 `Sources/`、`Vendor/` 与 `Resources/`。)*

---

## 本地从源码构建（macOS + Theos）

需要 Theos 环境与 `iPhoneOS10.3.sdk`（位于 `$THEOS/sdks/iPhoneOS10.3.sdk`）：

```sh
export THEOS="/Volumes/Optane/theos"
export PATH="$THEOS/bin:$PATH"
export COPYFILE_DISABLE=1

# 清理可能产生的 AppleDouble 文件并打包正式 Release .deb
find . -name '._*' -delete
make clean && make package FINALPACKAGE=1
```

构建产物位于 `./packages/com.komari.monitor6_1.3.3_iphoneos-arm.deb`，可通过 `file`、`xcrun vtool -show-build`、`otool -L` 与 `ar t` 验证 `arm_v7`、`LC_VERSION_MIN_IPHONEOS 6.0` 及目录结构（`/Applications/Komari6.app/`）。

---

## 致谢

- 感谢后端服务端项目：[komari-monitor/komari](https://github.com/komari-monitor/komari)
- 感谢上游跨平台客户端基线：[Fourgetu/komari-app](https://github.com/Fourgetu/komari-app)
- 感谢二维码轻量编码库作者 [nayuki/QR-Code-generator](https://github.com/nayuki/QR-Code-generator) 与开源社区的支持。
