# Komari6 — iOS 6 (ARMv7) 原生精工拟物化客户端移植规划

> **给执行模型的最高优先级说明**
> 1. 动手写代码前，**必须完整阅读** `/Volumes/Optane/theos/AGENTS-iOS-SKILL.md`，并按下方「阶段 0」只读调研 `/Volumes/256G/Applications/` 下的成熟 iOS 6 工程与当前仓库的 `origin/ios` 分支最新特性。
> 2. **只读保护规则**：读取 `/Volumes/256G/Applications/` 前先读 `/Volumes/256G/Applications/AGENTS.md`；对该目录下的所有既有项目**仅作只读参考与静态库/脚本提取，严禁在 `/Volumes/256G/Applications/` 下执行任何修改、清理或 Debug 编译**。所有新代码与构建产物均落在当前工作区 `/Volumes/128G/Projects/Komari6`。
> 3. 本项目目标是把当前仓库中的 **Komari Monitor Flutter 客户端（对标 `origin/ios` v1.3.3 全量功能）**，用 **Theos + 纯原生 Objective-C (ARC) + CoreGraphics** 完整重写并打包为运行于 **iOS 6.0+ (ARMv7)** 的 `.app` / `.deb` 客户端 `Komari6`，实现**纯正 iOS 6 原生拟物化（Apple HIG + Panic Status Board / iStat / 经典股市 App 质感）且精致耐看**的视觉体验。

---

## 一、现状盘点与架构总览

### 1.1 当前仓库代码基线
当前 `/Volumes/128G/Projects/Komari6` 是一套基于 Flutter 3 的 Komari 服务器监控与运维客户端：
- **`main` 分支（v1.3.3 文档基线）**：包含完整的双协议客户端（`POST /api/rpc2` JSON-RPC 2.0 + `/api/*` REST 自动降级 + `GET /api/rpc2` WebSocket 实时流）、三种鉴权（访客免登 / 管理员账密+2FA / Bearer API Key）、多站点切换、冷启动本地快照、外汇折算、监控总览（6 张 KPI 卡 + 机架热力矩阵 + 到期提醒）、服务器卡片与紧凑列表、节点详情（6 类负载曲线 + 多线路 Ping 削峰平滑/断点连线曲线）、管理员运维中心（节点 CRUD / 安装脚本 / v1.6+ 流量账期与校准 / Ping 任务 / 批量远程命令执行含二次 2FA / 离线通知 / 审计日志 / 会话管理）。
- **`origin/ios` 分支（`v1.3.3-ios`，比 `main` 多约 6,200 行增量）**：新增了多项实用特性，移植时**必须一并纳入**：
  - 离线 CPU 型号代数分级估算器（`S / A / B / C / D` 档位进度条，见 `git show origin/ios:lib/core/utils/cpu_benchmark.dart`）。
  - 节点服务商 / 机房城市 / ASN 识别与详情弹窗（本地关键字+ASN 映射+在线 GeoIP 缓存，见 `git show origin/ios:lib/core/utils/node_provider_service.dart`）。
  - 访客模式下总览首张 KPI 卡自动切换为「**在线节点** (`online / total`)」，管理员模式下显示「**资产总值**」（或支持点击切换）。
  - 节点详情顶部 Hero 仪表盘（CPU / 内存 / 磁盘三联圆环表盘 + 状态胶囊）及更完善的今日流量/峰值交互。

### 1.2 iOS 6 原生架构总览

```mermaid
flowchart TD
    subgraph UI["UIKit + CoreGraphics 精工拟物界面层 (纯代码 Frame 布局 · 兼容 3.5/4.0 寸)"]
        Tab["UITabBarController (经典黑灰高光底栏)"]
        Tab --> Nav1["总览 KMOverviewVC<br/>UIRefreshControl 水滴下拉<br/>2x3 金属仪表盘 + 凹陷机架 LED 矩阵"]
        Tab --> Nav2["节点 KMNodesVC<br/>原生 UISearchBar + 地区国旗胶囊<br/>精工拟物卡片 / 紧凑列表双视图"]
        Tab --> Nav3["运维 KMAdminHubVC<br/>节点 CRUD + 离线二维码 + 流量校准<br/>Ping任务 / 批量命令(2FA) / 通知 / 日志 / 会话"]
        Tab --> Nav4["设置 KMSettingsVC<br/>多站点管理 / 3套拟物质感皮肤<br/>底座常亮监控模式 / 本地告警通知"]
        Nav1 --> Detail["节点详情 KMNodeDetailVC<br/>三联圆环表盘 + CPU分级 + ASN归属<br/>经典股市风触控十字线图表 (负载 & Ping)"]
        Nav2 --> Detail
    end

    subgraph Core["核心业务与状态层 (Objective-C ARC)"]
        Store["KMClusterStore (当前站点实时状态机 / 轮询与退避调度)"]
        PingProc["KMPingProcessor (MAD 滑动中位数削峰 + 三点平滑 + 断点连线)"]
        CpuBench["KMCpuBenchmark & KMProviderResolver (离线 CPU 分级 + ASN/商家识别)"]
        Fmt["KMFormatters & KMExRateService (IEC 字节/速率/账期计算 + 汇率缓存)"]
    end

    subgraph Infra["iOS 6 网络与安全存储底座"]
        Rpc["KMRpcClient (JSON-RPC 2.0 优先 + REST 自动回退 + 401/429 队列保护)"]
        TLS["KMTlsTransport (静态 OpenSSL armv7 TLS 1.2/1.3 + HTTP/1.1 + RFC6455 WS)"]
        Vault["KMVault (Keychain 优先 + 0600 沙盒加密文件自动降级)"]
        Cache["KMSnapshotCache (站点秒开快照 + 20s 节流落盘)"]
    end

    UI --> Core
    Core --> Infra
```

---

## 二、阶段 0：执行模型前置只读调研清单（开工第一步）

执行模型在创建任何源文件前，必须先批量完成以下只读调研：

1. **阅读构建规范**：
   - `/Volumes/Optane/theos/AGENTS-iOS-SKILL.md`（逐条对照 Makefile、排障 Q1–Q24、产物验证、图标高光遮罩规范）。
   - `/Volumes/256G/Applications/AGENTS.md`（遵守外置盘只读与不编 Debug 规则）。
2. **参考 `/Volumes/256G/Applications/` 下的成熟 iOS 6 项目**（如 `SEVPN`、`PocketCasts6`、`MacroHardTodo`、`mijia`、`NavTunes-Native-Lab`、`AirSIM`、`Iriun6`）：
   - **重点复用 1 — 现代 TLS / HTTPS 静态库与传输层**：检查 `SEVPN`、`PocketCasts6`、`MacroHardTodo`、`mijia` 中已针对 `armv7` + `-miphoneos-version-min=6.0` 静态编译好的 `libssl.a` / `libcrypto.a`（或 `libcurl.a` + OpenSSL 头文件与 `cacert.pem`）以及封装好的 HTTPS / WebSocket 请求工具类。用 `file`、`otool -lv` / `xcrun vtool -show-build` 核对最低版本确为 `6.0` 后，复制到本项目的 `Vendor/` 下复用，避免重复踩现代 HTTPS 握手失败的坑。
   - **重点复用 2 — iOS 6 官方图标遮罩与生成脚本**：查找这些项目中的图标生成脚本及官方提取的 `mask.png` / `overlay.png`（`118x120` 比例与 `--gloss-opacity` 参数实现），用于生成本项目全套拟物图标。
   - **重点复用 3 — Keychain + `0600` 文件回退凭据存储与 UI 拟物组件实践**：参考 `MacroHardTodo` / `PocketCasts6` / `mijia` 中经过真机检验的凭据持久化、`UITableView` 自定义拟物 Cell 和 Makefile 写法。
3. **检视当前仓库 `origin/ios` 分支增量逻辑**（无需切换分支破坏引用，直接用 `git show` 读取）：
   - `git show origin/ios:lib/core/utils/cpu_benchmark.dart`
   - `git show origin/ios:lib/core/utils/node_provider_service.dart`
   - `git show origin/ios:lib/features/overview/overview_page.dart`
   - `git show origin/ios:lib/features/node_detail/node_detail_page.dart`

---

## 三、环境约束与 iOS 6 运行时红线（必防崩溃清单）

### 3.1 外置盘 AppleDouble (`._*`) 污染防护（当前卷 `/Volumes/128G` 实测存在 `._*` 文件！）
当前工作区所在卷会自动生成 macOS AppleDouble `._*` 资源分叉文件。若不拦截，`$(wildcard Sources/*.m)` 会把二进制 `._*.m` 喂给 Clang 导致编译报错，`Resources/._*.png` 也会打进 `.deb`：
- 在 `Makefile` 顶部声明 `export COPYFILE_DISABLE = 1`。
- 源文件收集必须过滤：`Komari6_FILES = $(filter-out %/._%, $(wildcard Sources/*.m Sources/*/*.m Sources/*/*/*.c))`。
- 每次构建与打包前执行：`dot_clean -m /Volumes/128G/Projects/Komari6 || find /Volumes/128G/Projects/Komari6 -name '._*' -delete`。

### 3.2 `iPhoneOS10.3.sdk` 交叉编译 iOS 6.0 的「隐形高版本 API 崩溃陷阱」
用 `10.3` SDK 编译 `-miphoneos-version-min=6.0` 时，许多 iOS 7/8 才引入的 Foundation/UIKit 方法在编译期默认只报轻微警告甚至不报警，但**在 iOS 6 真机上一调用就 `unrecognized selector` 闪退**：
- **Makefile 强制开启可用性编译门禁**：
  `Komari6_CFLAGS = -fobjc-arc -fblocks -Wno-deprecated-declarations -Werror=partial-availability -Wno-unguarded-availability-new`（若老版本 Clang 不支持某个 warning flag，在阶段 1 先实测 Clang 支持的 `-Wpartial-availability` / `-Wunguarded-availability` 并设为 error）。
- **严禁使用的 API 与标准替代方案**：
  1. **严禁 `NSURLSession`**（iOS 7+）→ 统一走自建 `KMTlsTransport`（静态 OpenSSL）+ `CFNetwork`/`NSURLConnection` 兼容层。
  2. **严禁 `[NSString containsString:]`**（iOS 8+！）→ 统一写辅助内联函数 `KMStringContains(NSString *s, NSString *sub)`，内部用 `[s rangeOfString:sub].location != NSNotFound`。
  3. **严禁 `NSURLComponents` / `NSURLQueryItem`**（iOS 7+/8+！）→ 手写 URL 拼接与 `CFURLCreateStringByAddingPercentEscapes` 编码工具函数。
  4. **严禁 `[NSData base64EncodedStringWithOptions:]` / `initWithBase64EncodedString:`**（iOS 7+！）→ 内置 40 行纯 C Base64 编解码函数（WebSocket `Sec-WebSocket-Key` 握手也会用到）。
  5. **严禁 `UIAlertController`**（iOS 8+）→ 统一使用 `UIAlertView`（含 `UIAlertViewStylePlainTextInput` 输入 2FA 验证码、`UIAlertViewStyleLoginAndPasswordInput`）与 `UIActionSheet`。
  6. **严禁 `[UIView setTintColor:]` / `[UIImage imageWithRenderingMode:]`**（iOS 7+）→ 仅在 iOS 6 原生支持 `tintColor` 的控件（`UINavigationBar`、`UITabBar`、`UISegmentedControl`、`UISearchBar`、`UISwitch.onTintColor`、`UIProgressView.progressTintColor`）上设置颜色。
  7. **严禁 `CIQRCodeGenerator`**（iOS 7+，SKILL Q8）→ 随项目内置轻量纯 C `qrcodegen.c/.h`，用 CoreGraphics `CGContextFillRect` 渲染高清无锯齿二维码。
  8. **严禁 Auto Layout (`NSLayoutConstraint`)、Storyboard、XIB** → 全程纯代码 `frame` + `autoresizingMask` 布局，杜绝 iOS 6 约束引擎性能损耗与崩溃，在 iPhone 3GS/4/4S (`320x480`) 与 iPhone 5 (`320x568`) 上完美自适应。

### 3.3 2026 现代 HTTPS / TLS 握手兼容性（核心命脉）
- **问题**：2026 年几乎所有自建 Komari 面板均挂载于 Cloudflare、Caddy 或现代 Nginx 后，强制要求 TLS 1.2 AEAD（`ECDHE-*-AES*-GCM-SHA256` / `CHACHA20-POLY1305` + `X25519`）或 TLS 1.3，且使用 Let's Encrypt (`ISRG Root X1`) / Google Trust Services (`GTS Root R1`) 证书。iOS 6 系统自带的 `SecureTransport` (`NSURLConnection`) 既无 AEAD/X25519 算法套件，系统根证书库也缺失上述现代 CA，直连必报 `-9824 / -1200` SSL 错误。
- **方案**：
  - 从 `/Volumes/256G/Applications` 同盘项目复用（或静态构建）`armv7` + `min-ios 6.0` 的 **OpenSSL (`libssl.a` + `libcrypto.a`)**。
  - 在 `Resources/cacert.pem` 内置最新 Mozilla CA 根证书束。
  - 实现轻量异步 HTTP/1.1 + WebSocket (RFC 6455) 客户端 `KMTlsTransport`（基于 GCD 后台队列 + BSD Socket + OpenSSL `SSL_CTX`，支持 SNI `SSL_set_tlsext_host_name`、Chunked 解码、Gzip 解压 `libz`、连接池 Keep-Alive 复用，避免每 3 秒轮询重复握手耗电）。
  - 站点配置提供「**允许自签名 / 跳过证书校验**」开关（默认关闭），完美兼顾内网 IP 自签证书的 Homelab 用户。

### 3.4 iOS 6 国旗 Emoji 豆腐块陷阱（必避视觉大坑！）
- **问题**：原版 Flutter 客户端大量调用 `regionFlagEmoji` 将 `HK`、`SG`、`TW`、`CA`、`AU`、`NL` 等转为 Unicode 区域指示符 Emoji（`🇭🇰`、`🇸🇬` 等）。**iOS 6 的 `AppleColorEmoji.ttf` 尚不支持通用双字母组合国旗（iOS 8.3+ 才支持），除日美英法德中韩俄西意 10 国外，香港 `🇭🇰`、新加坡 `🇸🇬`、台湾 `🇹🇼`、加拿大 `🇨🇦` 等热门 VPS 地区在 iOS 6 真机上全部会显示为两个破损方框！**
- **方案**：编写 `KMFlagBadgeView` / `KMFlagIconCache`（CoreGraphics 矢量绘制 + 内存 `UIImage` 缓存）：
  - 为常见 30+ 个 VPS 国家/地区（`HK`, `JP`, `SG`, `US`, `DE`, `GB`, `NL`, `KR`, `TW`, `CN`, `FR`, `CA`, `AU`, `RU`, `MY`, `IN`, `IT`, `ES`, `SE`, `CH`, `FI`, `PL`, `TR`, `BR`, `VN`, `TH`, `ID`, `PH`, `AE`, `ZA` 等）绘制**带 1px 银色金属描边、顶部半透明弧形玻璃高光遮罩与柔和投影的 `20x14pt` 拟物小国旗徽章**！
  - 未收录的长尾地区代码自动渲染为**拉丝蓝钢金属铭牌**（如 `[LU]`、`[IS]`），彻底消灭乱码豆腐块，且拟物质感远超平面 Emoji。

---

## 四、拟物化视觉与交互设计规范（「原生拟物 + 精工好看」）

拒绝简陋粗糙的纯文字列表，也拒绝与 iOS 6 格格不入的扁平大留白卡片；整体视觉对标 **Apple iOS 6 官方股市/天气/设置 + Panic Status Board / iStat 精密仪器美学**：

### 4.1 控件与框架规范
1. **顶部导航栏 (`UINavigationBar`)**：
   - 使用原生默认高光凸面玻璃样式，设置 `navigationBar.tintColor` 为深邃优雅的**拉丝钢蓝灰**（`#3B4F66`），由 UIKit 自动生成 iOS 6 标志性的上下双层玻璃高光、顶部 1px 亮线与内凹圆角 `UIBarButtonItem`。
   - 首页/节点页顶部中央 `titleView` 采用可点击的双行金属压印标题按钮：主标题显示 `站点名称 ▾`（粗体白色 + `(0, -1)` 深色刻字阴影），副标题显示 `● RPC2 实时 · 24/24 在线`；点击弹出原生站点切换器。
2. **底部标签栏 (`UITabBarController`)**：
   - 原生 iOS 6 黑色玻璃渐变 `UITabBar`，配 4 枚精绘 `30x30pt` (`60x60px @2x`) 纯 Alpha 通道剪影图标（`总览` 仪表盘、`节点` 机柜服务器、`运维` 扳手盾牌、`设置` 齿轮拨盘），让系统自动赋予经典的蓝色立体光泽与按下发光效果。
   - 当存在离线服务器时，`节点` Tab 自动设置原生红色立体高光角标 `tabBarItem.badgeValue = @"N"`。
3. **背景与面板层次（严格落实 SKILL Q9）**：
   - `UIWindow` 及所有根视图、滚动容器**显式填充浅色**，绝不留透明露黑底，也不滥用深色竖条纹 `groupTableViewBackgroundColor` 铺满卡片页。
   - **主画布底纹 (`KMCanvasBackground`)**：CoreGraphics 绘制极细腻的**浅银亚麻/微拉丝铝底纹**（`#E3E7EE` 基底 + 极淡 1px 冷白竖向微纹理），清爽透气。
   - **凸起拟物白瓷/珠光面板 (`KMEmbossedPanel`)**：顶部 `#FFFFFF` → 底部 `#F1F4F8` 柔和线性渐变，外框 `1px #B8C1CE`，内侧顶部 `1px #FFFFFF` 高光倒角，底部 `0, 1px, 2px rgba(0,0,0,0.10)` 落座阴影，圆角 `8pt`（契合 iOS 6 黄金圆角比例 `8~10pt`，而非现代 iOS 浮夸的 `22pt` 大圆角）。
   - **内凹金属槽/液晶窗 (`KMRecessedWell`)**：用于机架矩阵、上下行网速窗与图表视口——顶部 `1px rgba(0,0,0,0.22)` 内阴影 + 底部 `1px rgba(255,255,255,0.85)` 反光唇边，营造真实嵌入面板内部的物理凹槽感。
4. **原生表单与开关（严格落实 SKILL Q10 / Q14）**：
   - 设置页、站点编辑页、管理后台表单全部采用纯正 `UITableViewStyleGrouped`，保留 iOS 6 标志性的白底浮雕分组圆角框与带白色下投影的铅灰分组标题（`#4C566C`，`shadowOffset = (0, 1)`）。
   - 所有 `UISwitch` 必须用 `[[UISwitch alloc] initWithFrame:CGRectZero]`（严格保持 iOS 6 原生 `79x27` 比例，绝不缩放变形）。
   - 所有支持侧滑删除的列表统一实现 `titleForDeleteConfirmationButtonForRowAtIndexPath:` 返回中文 `@"删除"`（会话列表返回 `@"注销"`）。
   - 所有监控列表接入 iOS 6.0 原生橡皮筋水滴下拉刷新 **`UIRefreshControl`**（`tintColor = #5C6B7E`）。

### 4.2 四大标志性拟物自绘组件（全部单视图 `drawRect:` 零子视图堆叠，60fps 顺滑滚动）

1. **总览 2×3 精密仪表磁贴 (`KMKpiGridCell`)**：
   - 在 `320pt` 宽度下精准排布为 2 列 × 3 行（每格约 `146x74pt`），左侧为带刻字高光的 `HelveticaNeue-Bold` 数字与单位，右侧用 CoreGraphics 绘制微缩拟物仪器：
     - **在线节点 (访客) / 资产总值 (管理员)**：内凹金属刻度圆环表盘（点击可查看资产账单明细，或管理员可切换显示在线数/资产）。
     - **三网丢包**：3 根竖向玻璃液柱槽（`CT / CU / CM` 绿/橙/红液位灯）。
     - **平均 CPU**：6 联段式 LED 频谱柱。
     - **实时带宽**：深色微缩示波器小窗 + 双通道荧光绿/青波形曲线。
     - **今日流量**：阶梯式立体流量柱状图。
     - **稳定评分**：冲压金属等级铭牌（`S+ / A / B / C`，点击弹出节点稳定性排行榜）。
2. **凹陷枪灰机架 LED 热力矩阵 (`KMClusterRackCell`)**：
   - 外层珠光面板包裹**深枪灰阳极氧化铝内凹机架槽 (`#1C222B` → `#28303C`)**。
   - 顶部左列大号白色荧光在线率 `100%`、右侧离线报警计数与带宽强度金属灯牌（`IDLE / LIGHT / MODERATE / HEAVY / PEAK`）。
   - 中部按 `12 列` 排布立体圆角方形 **3D 玻璃指示灯珠**：空槽为暗灰凹孔，在线机器按 CPU/吞吐强度点亮深翠绿 → 亮荧光绿 → 琥珀黄立体球面高光 LED，离线机器点亮**宝石红警报 LED**！支持手指直接点击任意一颗 LED 灯珠跳转到对应服务器详情页。
3. **精工服务器监控卡片 (`KMServerCardCell`)**：
   - **头部**：拟物立体小国旗 + 粗体节点名 + 3D 绿/红呼吸状态灯珠 + 今日流量柱状图按钮 + 金属冲压系统圆章（`UB / DB / AL / EL / WN / LX`）。
   - **2×2 玻璃液柱进度槽 (`CPU / 内存 / 磁盘 / 负载`)**：内凹银灰导轨 + 经典 iOS 6 Aqua 凸面玻璃高光进度条（`<70%` 翡翠绿/钢蓝渐变，`70%~88%` 琥珀金渐变，`>=88%` 宝石红渐变），右侧精确显示百分比与核数/容量副标。
   - **内凹双通道网速窗**：左右分栏 `↑ 上行` / `↓ 下行` 实时速率、累计进出站流量与 8 段式动态点阵指示灯。
   - **剩余流量分段灯条**：20 段凹槽式 LED 进度块 + `已用 / 限额`。
   - **三网延迟与丢包条**：逐行展示各探测线路名称、延迟 `ms`、丢包率 `%` 与彩色质量分段条。
   - **底栏**：蚀刻分隔线 + `在线时长` + `到期天数`（临近到期或过期自动切换琥珀/红底警示胶囊）。
4. **经典 iOS 6「股市 (Stocks.app)」风触控图表 (`KMMetricChartView` & `KMPingChartView`)**：
   - 致敬 iOS 6 内置股市 App 的经典质感：深蓝灰拉丝玻璃视口（或随浅色银蓝图纸切换），细密虚线网格、抗锯齿平滑曲线、曲线下方半透明渐变荧光填充、顶部内阴影玻璃罩。
   - **手指按住滑动交互**：在图表上按下或水平拖动时，实时绘制一根**金属垂直游标线 + 发光采样圆点 + 顶部浮雕数据气泡**（精确显示该时刻的 `MM-dd HH:mm:ss` 及各序列数值；Ping 图若触发了 MAD 削峰，同步提示 `原 XXX ms`）。

### 4.3 三套 iOS 6 专属质感皮肤 +「底座常亮机房钟模式」
在「设置」中提供 3 套纯正拟物配色（均遵循 Q9 显式不透明绘制）：
1. **经典拉丝银蓝 (Classic Brushed Silver)**（默认）：iOS 6 标准银灰亚麻底 + 钢蓝高光导航栏 + 珠光白面板。
2. **翡翠机房 (Komari Emerald Linen)**：暖白珠光面板 + 墨绿拉丝导航栏 (`#214D3F`) + 经典 Komari 翠绿液柱。
3. **深邃机架底座模式 (Anodized Dark Rack)**：深色拉丝金属底板 (`#181D24`) + 炭黑金属卡片 (`#232A34`，带 1px 亮银高光边)，搭配设置中的**「底座常亮监控模式 (`idleTimerDisabled`)」开关**，让插在桌面底座上的老 iPhone 4 / 4S / 5 秒变 24 小时常亮的实体复古服务器监控副屏！

### 4.4 拟物图标与启动图设计方案（严格落实 SKILL Q12 & 第 5 节 Q17–Q19）
- **App Icon 处理（关键细节！）**：
  - 现有源图 `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png` 是一枚**四角留白的圆形卡通贴纸头像**。若直接裁切圆角遮罩，四角会露出突兀的白边！
  - **正确工序**：用 Python (Pillow) 编写 `Tools/generate_ios6_assets.py`：
    1. 先构建一张 100% 铺满 `1024x1024` 无透明边距（防 Q19 偏高）的**深炭灰/暗酒红拉丝金属机柜纹理底板**（与吉祥物外圈 `#2D3335` 及暗红发色自然融合，角落点缀微弱翠绿状态指示灯细节），将吉祥物主体居中合成。
    2. 套用 `/Volumes/256G/Applications` 同盘项目验证过的 iOS 6 官方 `118x120` 比例 `mask.png` 圆角遮罩与底部原生落座阴影 `overlay.png`（防 Q17 按压亮边/双下巴）。
    3. 因图标含浓郁暗红发色，严格按 **SKILL 第 5 节 Q18 方案 B** 将拟物弧形玻璃高光不透明度控制在 **`0.32 ~ 0.35`**（保留浓郁发色不发粉，同时呈现晶莹玻璃弧线），并在 `Info.plist` 设置 `UIPrerenderedIcon = YES`。
    4. 输出全尺寸：`Icon.png` (`57x57`)、`Icon@2x.png` (`114x114`)、`Icon-Small.png` (`29x29`)、`Icon-Small@2x.png` (`58x58`)、`Icon-72.png` (`72x72`)、`Icon-72@2x.png` (`144x144`)。
- **Launch Images（彻底激活 iPhone 5 4 寸全屏，防 Q12）**：
  - 由同一脚本精确生成三张标准分辨率骨架启动图（顶部状态栏留位 + `#3B4F66` 高光导航栏空壳 + 浅银拉丝背景 + 底部黑灰高光 TabBar 空壳，**绝不用方形图标拉伸充当启动图**）：
    - `Resources/Default.png` (`320x480`)
    - `Resources/Default@2x.png` (`640x960`)
    - `Resources/Default-568h@2x.png` (`640x1136`)

---

## 五、工程目录结构设计

保持原仓库 Flutter 目录（`lib/`、`ios/`、`android/`）不动以便随时对照业务逻辑；Theos 原生工程直接落于仓库根目录 `/Volumes/128G/Projects/Komari6/`，`Makefile` 仅编译 `Sources/` 并打包 `Resources/`：

```text
/Volumes/128G/Projects/Komari6/
├── Makefile                        # Theos 构建配置 (iphone:clang:10.3:6.0, armv7, ARC)
├── control                         # DEB 包元数据 (Package: com.komari.monitor6)
├── PLAN-iOS6.md                    # 本规划文档
├── Tools/
│   └── generate_ios6_assets.py     # 自动生成全套拟物图标、3张启动图及4枚TabBar模板图标
├── Vendor/
│   ├── openssl/                    # 从同盘 iOS 6 项目复用的 armv7 min-ios 6.0 静态 libssl.a / libcrypto.a 与头文件
│   └── qrcodegen/                  # 轻量纯 C 二维码编码库 (qrcodegen.h / qrcodegen.c, 解决 Q8)
├── Resources/
│   ├── Info.plist                  # Bundle 元数据 (MinimumOSVersion 6.0, UIPrerenderedIcon YES)
│   ├── cacert.pem                  # Mozilla 现代根证书束 (供静态 OpenSSL 校验 Cloudflare/LE)
│   ├── Icon.png / Icon@2x.png / Icon-Small*.png / Icon-72*.png
│   ├── Default.png / Default@2x.png / Default-568h@2x.png
│   └── tab_overview*.png / tab_nodes*.png / tab_admin*.png / tab_settings*.png
└── Sources/
    ├── App/
    │   ├── main.m                  # @autoreleasepool 入口 (遵守 Q3)
    │   ├── KMAppDelegate.h/.m      # UIWindow(显式背景色防Q9)、4-Tab组装、前后台生命周期与本地巡检
    │   └── KMTheme.h/.m            # 3套拟物配色、CoreGraphics渐变/内凹槽/高光玻璃绘制工具集
    ├── Core/
    │   ├── KMCompat.h/.m           # iOS 6 安全兼容层 (KMStringContains, URL编码, 纯C Base64, JSON安全取值)
    │   ├── KMTlsTransport.h/.m     # 基于静态 OpenSSL 的异步 HTTP/1.1 Keep-Alive + RFC6455 WebSocket 引擎
    │   ├── KMRpcClient.h/.m        # Komari JSON-RPC 2.0 + REST 自动降级全接口客户端 (含 401/429 退避 Q15)
    │   ├── KMRealtimeStream.h/.m   # WS 实时流与 RPC2 轮询自动切换/指数退避控制器
    │   ├── KMVault.h/.m            # Keychain 优先 + 0600 沙盒隐藏文件双保险凭据库 (遵守 Q11)
    │   ├── KMSnapshotCache.h/.m    # 站点快照与 GeoIP/汇率磁盘缓存
    │   ├── KMFormatters.h/.m       # 字节/网速/账期流量/稳定评分/RFC3339 时间解析
    │   ├── KMPingProcessor.h/.m    # MAD 滑动窗口削峰平滑 + 断点连线处理器
    │   ├── KMCpuBenchmark.h/.m     # 离线 CPU 梯队分级器 (移植自 origin/ios)
    │   ├── KMProviderService.h/.m  # 商家关键字 + ASN + 在线 IP 归属识别器 (移植自 origin/ios)
    │   └── KMExRateService.h/.m    # USD 基准汇率同步与离线兜底换算
    ├── Models/
    │   ├── KMServerProfile.h/.m    # 站点配置模型 (含 allowInsecureTLS / authMode / transportMode)
    │   ├── KMKomariModels.h/.m     # PublicInfo / UserMe / NodeInfo / NodeStatus / LoadRecord / PingRecord / AdminModels
    │   ├── KMAppSettings.h/.m      # 偏好设置模型 (皮肤 / 紧凑模式 / 底座常亮 / 刷新间隔 / 币种 / 告警阈值)
    │   └── KMClusterStore.h/.m     # 全局响应式数据中心 (NSNotification 广播 + 多站点秒切)
    └── UI/
        ├── Common/
        │   ├── KMChromeViews.h/.m      # KMEmbossedPanel / KMRecessedWell / KMNavTitleButton / KMGlossyButton / KMPillBar
        │   ├── KMFlagBadge.h/.m        # 30+ 国家/地区矢量高光小国旗渲染与缓存 (替代破损 Emoji)
        │   └── KMQRCodeView.h/.m       # CoreGraphics 二维码渲染视图 (用于 Agent 安装令牌/地址)
        ├── Overview/
        │   ├── KMOverviewViewController.h/.m
        │   ├── KMKpiGridCell.h/.m      # 2x3 拟物微缩仪器仪表盘
        │   ├── KMClusterRackCell.h/.m  # 凹陷枪灰机架 3D LED 热力矩阵 (支持点击单灯跳转)
        │   └── KMOverviewSheets.h/.m   # 到期节点列表 / 资产账单明细 / 稳定性排行榜页面
        ├── Nodes/
        │   ├── KMNodesViewController.h/.m
        │   ├── KMServerCardCell.h/.m   # 完整拟物服务器监控卡片 + 今日流量弹窗
        │   └── KMCompactServerCell.h/.m# 高密度紧凑机架行
        ├── NodeDetail/
        │   ├── KMNodeDetailViewController.h/.m
        │   ├── KMNodeHeroCell.h/.m     # 三联圆环模拟表盘 + CPU 分级条 + ASN 详情入口
        │   └── KMStocksChartView.h/.m  # 经典股市风多序列负载图 & 多线路 Ping 图 (支持按住十字游标检视)
        ├── Sites/
        │   ├── KMSiteSwitcherViewController.h/.m # 支持侧滑「删除」的多站点切换列表
        │   └── KMSiteEditorViewController.h/.m   # 添加/编辑站点 + 测试连接 + 访客/账密(2FA)/API Key 登录
        ├── Admin/
        │   ├── KMAdminHubViewController.h/.m
        │   ├── KMAdminNodesViewController.h/.m   # 节点增删改 + 一键复制安装命令/二维码 + v1.6 流量账期校准
        │   ├── KMAdminPingViewController.h/.m    # Ping 任务增删改与节点分配
        │   ├── KMAdminExecViewController.h/.m    # 批量远程命令终端 + 二次 2FA 弹窗验证 + 输出历史
        │   └── KMAdminOpsViewControllers.h/.m    # 离线通知开关与宽限期 / 审计日志检索 / 活跃会话注销
        └── Settings/
            └── KMSettingsViewController.h/.m     # 站点入口 / 3套拟物皮肤 / 底座常亮模式 / 前台与到期本地通知 / 缓存清理
```

---

## 六、原版功能 1:1 映射与 iOS 6 专项适配表

| 模块 | Flutter 原版 (`origin/ios` v1.3.3) | iOS 6 (`Komari6`) 原生拟物实现方案 |
| :--- | :--- | :--- |
| **多站点与鉴权** | 访客 / 账密+2FA / API Key，多站点切换 | `KMSiteSwitcherVC` + `KMSiteEditorVC`；`POST /api/login` 同时兼容 `Set-Cookie` 响应头与 JSON `data.set-cookie.session_token` 提取；私有站点未登录显示金属锁屏引导卡 |
| **安全凭据存储** | `flutter_secure_storage` (Keychain) | `KMVault`：优先写 `Security.framework`，遇越狱环境 `OSStatus != errSecSuccess`（如 `-25300`）自动降级到 `Library/Application Support/Komari6/.vault.dat` (`chmod 0600` + 本地混淆加密，落实 SKILL Q11) |
| **网络与实时流** | `Dio` + `IOWebSocketChannel` | `KMTlsTransport` (静态 OpenSSL `armv7` + `cacert.pem` + Keep-Alive) 驱动 `POST /api/rpc2`、`/api/*` REST 回退及 `GET /api/rpc2` WebSocket；退避系数 `1x/2x/4x/6x` (`2..60s`)；退后台自动暂停流省电 |
| **监控总览** | 问候语 + 6 KPI 卡 + 机架热力矩阵 + 预览列表 | 水滴 `UIRefreshControl` + 压印问候语 + `2x3` 金属仪器磁贴（访客首卡为「在线节点」，管理员为「资产总值」）+ 凹陷枪灰 3D LED 机架矩阵 + 拟物小国旗地区筛选条 |
| **节点卡片与列表** | 搜索 + 8 维排序 + 地区/离线筛选 + 详/简卡片 | 原生 `UISearchBar` + `UIActionSheet` 8 维升降序菜单 + 高光小国旗胶囊 + `KMServerCardCell`（2×2 Aqua 玻璃液柱、内凹网速槽、20 段流量条、三网延迟条、今日流量弹窗）与 `KMCompactServerCell` |
| **节点详情与图表** | 三联圆环 + 系统/资源/网络 + CPU 分级 + 商家 ASN + 6 负载图 + Ping 图 | `KMNodeHeroCell` 三联表盘 + `KMCpuBenchmark` (`S~D` 金属铭牌) + 点击 IPv4 查看 `KMProviderService` ASN/城市归属；原生 `UISegmentedControl` 切换 `负载 | Ping` 与 `实时/1h/4h/1d/7d`；股市风触控十字线图表 + `UISwitch(79x27)` 控制「削峰平滑」「断点连线」 |
| **管理员运维中心** | 6 大运维子页面 | 完整保留全部 6 大子模块：节点 CRUD + Agent 安装脚本复制与离线二维码（纯 C `qrcodegen`）、v1.6+ 流量账期配置/手动校准/清零、Ping 任务管理、批量命令执行（自动捕获 `needs2FA` 弹出 `UIAlertView` 输入 6 位动态码重放）、离线通知（`79x27` 开关+宽限期+测试推送）、审计日志（字符串 `page`/`limit` 兼容 Go 后端）、活跃会话注销 |
| **系统级特性替代** | iOS 15+ `WidgetKit` 小组件 + `BGAppRefreshTask` | 替换为更契合 iOS 6 老设备的两大实用特性：<br/>1. **底座常亮机房监控模式**（防锁屏常亮 + 深邃机架皮肤，适合老 iPhone 插底座当桌面监控屏）；<br/>2. **本地巡检与到期通知 (`UILocalNotification`)**：前台/常亮巡检离线、高 CPU/内存/流量告警（带冷却去重），并按服务器 `expiredAt` 自动注册系统本地到期提醒日历通知 |

---

## 七、分阶段执行步骤与验收门禁（供执行模型逐步推进）

执行模型请按以下 7 个阶段顺序推进，每完成一个阶段先通过编译检查再进入下一阶段：

### 阶段 1：工程骨架、静态 OpenSSL 接入与资源生成
1. 完成「阶段 0」只读调研，将复用的 `armv7` 静态 `libssl.a`、`libcrypto.a` 及头文件放入 `Vendor/openssl/`，并用 `file` 和 `xcrun vtool -show-build`（或 `otool -lv`）确认架构含 `armv7` 且 `LC_VERSION_MIN_IPHONEOS` 为 `6.0`（SKILL Q22）。
2. 放入轻量 `Vendor/qrcodegen/qrcodegen.c/.h` 与 `Resources/cacert.pem`。
3. 编写并运行 `Tools/generate_ios6_assets.py`：
   - 从 `ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png` 合成满画幅深色金属底板拟物图标（套用官方 `118x120` 遮罩阴影 + `0.35` 玻璃高光，解决四角留白与发色发粉问题）。
   - 生成 `Default.png` (`320x480`)、`Default@2x.png` (`640x960`)、`Default-568h@2x.png` (`640x1136`) 拟物骨架启动图。
   - 生成 4 枚 TabBar `@1x` / `@2x` Alpha 模板图标。
4. 编写 `Makefile`、`control`、`Resources/Info.plist` 及最小可启动的 `main.m` + `KMAppDelegate.m`（4 个占位 Tab，显式浅色窗口背景）。
5. **门禁验证**：清理 `._*` 后执行 `make package`，确认零错误编译出首个 `armv7` + `min-ios 6.0` 基础包，无 `_objc_msgSend_stret` 或 module 报错。

### 阶段 2：网络底座 (`KMTlsTransport` + `KMRpcClient`)、安全存储与核心模型
1. 实现 `KMCompat`（iOS 6 安全字符串查找、URL 编码、纯 C Base64、RFC3339 时间解析、JSON 类型安全读取）。
2. 实现 `KMVault`（Keychain + `0600` 沙盒文件自动回退，SKILL Q11）与 `KMSnapshotCache`。
3. 实现 `KMTlsTransport`：支持 HTTP/HTTPS (`GET`/`POST`，Keep-Alive 连接复用、Chunked、Gzip、SNI、`cacert.pem` 校验与 `allowInsecureTLS` 开关) 及 RFC 6455 WebSocket（帧分片拼装、Ping/Pong 心跳、携带 `Authorization` 或 `Cookie` 请求头）。
4. 完整移植 `KMKomariModels`、`KMServerProfile`、`KMAppSettings`、`KMFormatters`、`KMExRateService`、`KMPingProcessor`、`KMCpuBenchmark`、`KMProviderService`。
5. 实现 `KMRpcClient`（覆盖原版 `komari_client.dart` 全部公共接口与全部 Admin 接口，严格保留 RPC2 优先 + REST 降级逻辑、登录双途径提取 `session_token`、401/429 保护）与 `KMRealtimeStream`、`KMClusterStore`（冷启动秒读快照 -> 并发拉取 `publicInfo/me/version/nodes/latestStatus/todayTraffic` -> 启动实时流，切后台自动 `pause`、回前台自动 `resume`）。
6. **门禁验证**：`make` 编译零警告通过。

### 阶段 3：拟物视觉引擎与多站点接入流程
1. 实现 `KMTheme`（3 套拟物皮肤调色板、CoreGraphics 玻璃高光渐变、珠光浮雕面板、内凹金属槽、刻字阴影样式）与 `KMFlagBadge`（30+ 地区拟物高光国旗徽章 + 金属代码牌兜底）。
2. 实现 `KMChromeViews`（顶部导航双行站点切换按钮、实时状态灯胶囊、高光拟物按钮、水平地区筛选胶囊栏）。
3. 实现 `KMSiteSwitcherViewController`（多站点列表、当前激活标识、侧滑 `@"删除"`、新增/编辑入口）与 `KMSiteEditorViewController`（`UITableViewStyleGrouped` 拟物表单、三种鉴权切换、2FA 动态码输入、自签证书开关、「测试连接」即时探测反馈、「登录并保存」）。

### 阶段 4：监控总览 (`KMOverviewVC`) 与节点列表 (`KMNodesVC`)
1. 实现 `KMOverviewViewController`：
   - 未配站点欢迎引导面板 / 私有站点锁屏面板 / `UIRefreshControl` 水滴下拉刷新。
   - 压印问候语 + 实时通道状态灯 + 临近到期服务器横幅（点击推入到期清单）。
   - `KMKpiGridCell`（2×3 金属微缩仪表盘，支持点击查看资产账单折算明细与稳定性排行榜）。
   - `KMClusterRackCell`（深枪灰内凹机架 3D 玻璃 LED 热力矩阵，支持点击任意灯珠直达对应节点详情）。
   - 底部集群预览区（地区国旗胶囊筛选 + 前 6 台卡片 + 展开全部跳转）。
2. 实现 `KMNodesViewController`：
   - 原生 `UISearchBar` + 详/简视图切换按钮 + 8 维排序 `UIActionSheet` + 地区/离线水平胶囊条。
   - 单画布高性能 `KMServerCardCell`（严格落实 `prepareForReuse` 与全分支状态重置，SKILL Q13）+ 今日流量与峰值详情弹窗 + `KMCompactServerCell` 紧凑视图。

### 阶段 5：节点详情与经典股市风触控图表 (`KMNodeDetailVC`)
1. 实现顶部快速切节点菜单、刷新按钮及 `KMNodeHeroCell`（在线状态灯 + CPU/内存/磁盘三联圆环表盘）。
2. 实现系统 / 资源 / 网络三组浮雕信息面板，集成 `KMCpuBenchmark` (`S~D` 档位金属条)、IPv4 一键复制及 `KMProviderService` 服务商/ASN/机房城市详情弹窗、分段流量账期进度条。
3. 实现 `KMStocksChartView`：
   - `负载` 模式：按时间窗口（`实时 / 1h / 4h / 1天 / 7天`，其中 `实时` 每 4 秒静默刷新 `getNodeRecentStatus` 并在离开页面时立即销毁定时器）渲染 `CPU`、`内存 & Swap`、`磁盘`、`网络速率`、`连接数`、`进程数` 6 张拟物图表，支持按住拖动十字游标查看精确采样值。
   - `Ping` 模式：原生 `79x27` `UISwitch` 控制「削峰平滑」与「断点连线」，支持点击线路胶囊显隐单条曲线，底部附各线路 `Min / Avg / P99 / Max / 丢包率` 明细表。

### 阶段 6：管理员运维中心（6 大工具）与设置页
1. 实现 `KMAdminHubViewController`（访客态登录引导 / 管理员身份卡 + 「切回访客」 + 6 大运维工具分组入口）：
   - `KMAdminNodesViewController`：节点增删改（侧滑 `@"删除"`）、`UIDatePicker` 到期日选择、一键复制 Linux Agent 安装命令 + `KMQRCodeView` 二维码弹窗、Komari v1.6+ 流量账期配置/手动校准/周期清零。
   - `KMAdminPingViewController`：ICMP/TCP/HTTP 探测任务增删改与目标节点多选。
   - `KMAdminExecViewController`：在线节点多选、深色等宽字体命令框、捕获 `twoFactorRequired` 自动弹出 `UIAlertView` 输入 2FA 码重放、可展开节点退出码与终端输出历史。
   - `KMAdminOpsViewControllers`：离线通知开关（`79x27` `UISwitch` + 宽限期修改 + 测试推送）、审计日志搜索与分类筛选、活跃会话管理（当前设备高亮 + 单个/全部注销）。
2. 实现 `KMSettingsViewController`：站点管理、3 套拟物质感皮肤实时切换、**底座常亮监控模式 (`idleTimerDisabled`)**、紧凑卡片开关、刷新间隔、折算币种、到期预警天数、前台告警阈值与到期 `UILocalNotification` 提醒、手动刷新汇率、清理快照缓存与版本信息。

### 阶段 7：构建打包、产物静态核验与真机部署验收（严格执行 SKILL 第 4 节）
1. **清理与正式打包**：
   ```sh
   export THEOS="/Volumes/Optane/theos"
   export PATH="$THEOS/bin:$PATH"
   export COPYFILE_DISABLE=1
   cd /Volumes/128G/Projects/Komari6
   dot_clean -m . || find . -name '._*' -delete
   make clean
   make package FINALPACKAGE=1
   ```
2. **五大静态硬指标核验（缺一不可）**：
   - **架构核验**：`APP=$(find .theos/obj -path '*/Komari6.app/Komari6' -type f | head -1)` -> `file "$APP"` 必须输出 `arm_v7`。
   - **最低系统版本核验**：`xcrun vtool -show-build "$APP"` 或 `otool -lv "$APP" | grep -A4 LC_VERSION_MIN_IPHONEOS` 必须显示 `version 6.0`。
   - **动态依赖与未定义符号核验**：`otool -L "$APP"` 仅链接 iOS 6 系统自带 Framework（`UIKit`, `Foundation`, `CoreGraphics`, `QuartzCore`, `Security`, `CFNetwork`, `SystemConfiguration`）及 `libz` / `libsqlite3` / `libobjc` / `libSystem`，绝无 iOS 7+ 私有或高版本动态库；`nm -u "$APP"` 检查无 iOS 7+ 专属类/选择器符号（如 `_OBJC_CLASS_$_NSURLSession`、`_OBJC_CLASS_$_UIAlertController`、`_OBJC_CLASS_$_NSURLComponents`）。
   - **资源完整性核验**：检查 `.app` 内含 `Default.png` (`320x480`)、`Default@2x.png` (`640x960`)、`Default-568h@2x.png` (`640x1136`)、全套拟物 `Icon*.png`、`cacert.pem`，且**不含任何 `._*` 文件**。
   - **DEB 解包路径核验（SKILL Q17 / Q19）**：先用 `ar t packages/*.deb` 动态识别 `data.tar.lzma` 或 `data.tar.gz`（切勿硬编码 `.xz`），解压列出目录确认安装路径为 `/Applications/Komari6.app/...`（绝非嵌套 `/Applications/Komari6.app/Komari6.app`）。
3. **真机部署与运行验证（若用户提供或环境已连接 iOS 6 测试机）**：
   - 按 SKILL Q16 使用旧版算法与 `-O` 参数传输安装，并以 `mobile` 用户刷新图标缓存（SKILL Q20 & 第 5 节 Q22）：
     ```sh
     scp -O -oHostKeyAlgorithms=+ssh-rsa -oPubkeyAcceptedAlgorithms=+ssh-rsa -oStrictHostKeyChecking=no packages/*.deb root@<DEVICE_IP>:/tmp/komari6.deb
     ssh -oHostKeyAlgorithms=+ssh-rsa -oPubkeyAcceptedAlgorithms=+ssh-rsa -oStrictHostKeyChecking=no root@<DEVICE_IP> \
       "dpkg -i /tmp/komari6.deb && rm -rf /var/mobile/Library/Caches/com.apple.IconsCache/* && su mobile -c /usr/bin/uicache"
     ```
   - 在真机上逐项验证：桌面拟物图标圆角阴影与按压遮罩贴合无白边、4 寸屏上下铺满无黑边、现代 HTTPS (Cloudflare/Let's Encrypt) Komari 站点连接与登录成功、总览机架 LED 与卡片液柱实时跳动、节点详情负载与 Ping 十字游标顺滑跟手、管理后台各项操作与侧滑「删除」正常、无闪退与黑底现象。
