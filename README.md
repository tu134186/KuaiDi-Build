# 取件 KuaiDi · 源码与开发手册

> **适用版本**：v3.4（build 24）
> **文档版本**：2026-12-28 第 3 版
> **文档维护约定**：本文件与源码**同版本更新**。每次改代码，必须同步更新本文档的
> 「版本历史」「目录结构」「关键设计」「排障手册」四节，并在顶部更新「适用版本」。

一个 iOS 快递取件码助手：自动读取短信库里的取件短信 → 解析出取件码/驿站/快递公司 →
在 App、桌面小组件里展示 → 新件到达和长时间未取时发系统通知。

**只能在 roothide / rootless 越狱 + TrollStore（巨魔）设备上运行**（iOS 15–16）。
原因见「为什么必须越狱/巨魔」一节：它要读 `/var/mobile/Library/SMS/sms.db`。

---

## 一、功能清单

| 功能 | 说明 |
|---|---|
| 自动解析 | 从短信库识别取件码、驿站、快递公司、到达时间 |
| 待取列表 | 按驿站分组，每组默认折叠（前 2 件 + 展开其余）；顶部筛选「全部 / 滞留 / 各驿站」；搜索 |
| 码墙 | 3 列网格一屏看十几件，点格子直接开大字取件卡；件数 > 12 时自动提示切换 |
| 灵动岛 / 锁屏 | 实时活动常驻：待取件数 + 最近一件取件码；长按展开看驿站与滞留 |
| 语音播报 | 新快递到达念出「菜鸟驿站，取件码 6 7 9 4 8 6」，可在设置关闭 |
| 代取清单 | 生成按驿站分组的清单，一键复制/发给家人代取 |
| 通知直达 | 点通知直接打开那件快递详情（带「查看取件码」动作） |
| 主屏快捷菜单 | 长按 App 图标：复制全部取件码 / 念一下有几件 / 同步短信 |
| Siri | 对 Siri 说「用取件查有几个快递」，直接播报件数和最近取件码 |
| 拨号 / 导航 | 详情页从短信里识别驿站电话，一键拨打；一键在 Apple 地图搜驿站 |
| 清单图片 | 代取清单可导成图片，直接发微信给家人 |
| 删除 | 详情页底部「删除这条」、列表长按「删除」、已取/已忽略左滑删除；删过的件不会再被短信导入 |
| 取件报告 | 累计/本月已取、平均存放、最长滞留、最近 6 个月柱状图、常去驿站与承运商排行 |
| 已取/忽略 | 右滑标记；底部弹「撤销」条 6 秒内可一键撤回；已取/已忽略各有独立列表，随时点「撤销/恢复」放回待取 |
| 不复活 | 已取 / 已忽略的件记进归档 `resolved.json`，即使列表被清理、短信重扫也不会再变回待取 |
| 一键复制 | 左滑复制单个取件码；菜单里复制全部 |
| 手动添加 | 手动输入，或从剪贴板解析 |
| 统计 | 待取数、站点数、最早一件、本月已取、平均存放时长、按承运商统计 |
| 诊断 | 读了多少短信、解析出多少、原始短信原文 dump、共享文件自查 |
| 桌面小组件 | 中号一种，左边总件数、右边最近取件码/驿站/滞留数 |
| 图标角标 | 待取几件，桌面图标右上角就显示几 |
| 新件通知 | 检测到新取件短信时推送（横幅/声音/震动跟随系统通知设置） |
| 滞留提醒 | 24 / 36 / 48 / 72 小时递进提醒，每档只响一次，App 关着也提醒 |
| 验证码 | 识别短信验证码发通知，一键复制（设置可关，只留最近一条） |
| 隐私 | 全程无网络请求，数据只存本机；扫描副本用完即删，共享文件 600 权限 |

---

## 二、为什么必须越狱/巨魔

普通 App Store 应用被沙盒限制，无法读取短信数据库。本项目的 App、小组件、守护进程
都签了以下私有 entitlement：

```
platform-application                      ← 关键！缺了会被内核直接 SIGKILL
com.apple.private.security.no-sandbox     ← 解除沙盒
com.apple.private.security.storage.SMS    ← 短信库访问
com.apple.private.security.storage.MobileSMS / Messages
com.apple.security.application-groups     ← App Group 共享容器（三端共享数据）
```

TrollStore 通过 CoreTrust 漏洞信任这些签名，所以能装上并运行。

---

## 三、目录结构（逐文件说明）

```
kuaidi/
├─ project.yml                 XcodeGen 工程定义：三个 target（App/Widget/Daemon）
├─ build.sh                    一键构建脚本（macOS）：编译 + 签名 + 打 IPA/deb
├─ release.sh                  发布脚本：校验版本 + 打「三件套」总包
├─ Info.plist                  App 的 Info.plist
├─ KuaiDi.entitlements         App 签名权限（platform-application 等）
├─ Assets.xcassets/            图标（9 个尺寸 + Contents.json）
│
├─ Shared/
│  ├─ Settings.swift           轻量设置（语音 / 灵动岛 / 震动，走 App Group）
│  ├─ LiveAttributes.swift     实时活动数据结构
│  └─ Shared.swift             ★ 三端共用核心
│                               · Package 数据模型（含 reminded 提醒档位）
│                               · SharedStore 共享文件读写（App Group 多路径）
│                               · mergePackages 合并去重
│                               · 滞留提醒计算 collectDueReminders
│
├─ Sources/                    App 主体（只进 App target）
│  ├─ App.swift                UIKit AppDelegate + 主界面（汇总卡/筛选/折叠分组/码墙）
│  ├─ Theme.swift              配色、卡片、触觉、时间文案、语音播报、分享面板
│  ├─ Live.swift               灵动岛 / 锁屏实时活动控制（iOS 16.1+，失败静默）
│  ├─ Models.swift             Store：ObservableObject，读写、角标、刷新小组件
│  ├─ Views.swift              列表行、详情页、已取页、手动添加页
│  ├─ Stats.swift              统计页
│  ├─ Diagnostics.swift        诊断页
│  ├─ Parser.swift             取件码/驿站/承运商 解析规则
│  ├─ SMSReader.swift          读 sms.db（含 attributedBody 文本提取）
│  ├─ Notifier.swift           本地通知封装
│  ├─ Breadcrumb.c             C 构造器面包屑（dyld 加载即写日志，排障用）
│  └─ Breadcrumb.swift         Swift 侧面包屑
│
├─ Widget/
│  ├─ Widget.swift             小组件三种尺寸
│  ├─ Info.plist               NSExtension: com.apple.widgetkit-extension
│  └─ Widget.entitlements      小组件权限（需 platform-application）
│
└─ deb/                        守护进程 deb 素材
   ├─ control                  deb 元信息（Version 必须与 App 版本同步）
   ├─ postinst                 安装后：建目录、清旧日志归属、加载 launchd
   ├─ postrm                   卸载：卸载 launchd、删文件
   ├─ com.minis.kuaidi.daemon.plist  launchd 配置（WatchPaths 监听短信库 + 300 秒兜底、UserName mobile）
   └─ DaemonBundle-Info.plist  让守护进程以 .app 形式运行（才有 bundle id）
```

「三端」= App、小组件扩展、守护进程。它们编译自同一份 `Shared/Shared.swift`，
保证数据结构一致。

---

## 四、架构与数据流

```
                 ┌─────────────────────────────────────────┐
                 │        短信库 (系统)                     │
                 │  /var/mobile/Library/SMS/sms.db (+wal)   │
                 └───────────────┬─────────────────────────┘
                                 │ 读取（no-sandbox）
          ┌──────────────────────┴───────────────────────┐
          │                                              │
   ┌──────▼──────┐                                ┌──────▼───────┐
   │   App       │ 打开/前台/下拉时全量扫描        │  守护进程    │ WatchPaths 监听
   │  (SwiftUI)  │                                │  (CLI)       │ 短信库变才扫描
   └──────┬──────┘                                └──────┬───────┘
          │ 解析(Parser) → 合并(mergePackages)             │ 同一套解析+合并
          └───────────────┬───────────────────────────────┘
                          │ 写入
                 ┌────────▼─────────────────────────┐
                 │  共享数据 packages.json           │
                 │  ① App Group 容器（优先）         │
                 │  ② 各自容器 Documents             │
                 │  ③ /var/mobile/Library/KuaiDi/    │
                 └────────┬─────────────────────────┘
                          │ 读取
          ┌───────────────┼─────────────────┐
   ┌──────▼──────┐ ┌──────▼──────┐  ┌───────▼────────┐
   │  App 列表   │ │  小组件      │  │ WidgetCenter   │
   │             │ │  (WidgetKit) │  │ 刷新时间线     │
   └─────────────┘ └──────────────┘  └────────────────┘
                          │
                    ┌─────▼──────┐
                    │ 本地通知    │ 新件 / 24·36·48·72h
                    └────────────┘
```

### 为什么数据要写多份（重点）

TrollStore 重签名后，**小组件扩展的 `no-sandbox` 不生效**，它被关在自己的沙盒里，
读不到 `/var/mobile/Library/KuaiDi/`。所以：

- **App Group 容器**是主通道（App 和小组件都被系统允许访问同一个 group 容器）。
- **小组件自己的容器**是备份通道（插件读自己的容器一定成功）。
- `/var/mobile/Library/KuaiDi/` 给守护进程和终端排查用。

`SharedStore.read()` 按「App Group → 自己容器 → 共享目录」顺序找第一个能解码的文件；
`write()` 会把同一份数据写到所有能写的位置。

---

## 五、关键设计决策（为什么这么做）

| 决策 | 原因 | 踩过的坑 |
|---|---|---|
| UIKit `@main AppDelegate` + `UIHostingController` 启动 | 手写 Info.plist 时最稳 | 用 SwiftUI `@main App` + 手写 plist 会因 `UIApplicationSceneManifest` 缺 `UISceneConfigurations` 启动崩溃 |
| Info.plist 不写 `UIApplicationSceneManifest` | 避免上面的崩溃 | 写了就闪退 |
| 必须签 `platform-application` | 私有 entitlement 需要这个才放行 | 缺了表现为「点开闪退、无崩溃日志、`zsh: killed`」 |
| 守护进程装成 `.app` 包 | 纯命令行没有 bundle id | 没有 bundle id 时 `UNUserNotificationCenter` / `WidgetCenter` 都不工作 |
| 守护进程以 `mobile` 身份运行 | 和 App 同一身份读写文件 | 以 root 跑会留下 root 归属文件，App/mobile 读不了 |
| 脚本文件 / data 文件权限 666 / 777 | 跨身份读写 | 旧 root 日志会导致 `cat: Permission denied` |
| 编译后必须 `ldid` 重新签名 | 未签名二进制无法执行 | 只编译不签名 = 闪退 |
| `deb/control` 末尾必须有换行 | dpkg 解析要求 | 少了报 `EOF during value of field` |
| 扫描 30 天、只推 15 分钟内的新件 | 避免首次安装把历史短信全推一遍 | 否则一次弹十几条通知 |
| 每档滞留提醒只记一次（`reminded` 字段） | 避免重复提醒 | 不记录会疯狂轰炸 |
| 已取/已忽略写归档 `resolved.json`（v2.2） | 主列表会定期清理旧件，清理后再扫短信会把它们当新件导入 | 以前忽略的件「过一段时间又跑出来」就是这么来的 |
| 列表默认折叠、件多提示切「码墙」（v3.0） | 20 件时一屏只能看 4 件，翻找很慢 | 折叠按驿站分组，码墙 3 列一屏十几个 |
| 灵动岛用 Live Activity 本地更新（v3.0） | 不依赖推送、不联网；App 一改状态就同步 | 系统关闭实时活动时静默跳过，不影响主功能 |

---

## 六、数据格式 packages.json

```json
[
  {
    "id": "3-6-8800|西乡菜鸟驿站",   // code|site，大写，用于去重
    "code": "3-6-8800",             // 取件码
    "carrier": "中通",               // 快递公司
    "site": "西乡菜鸟驿站",           // 驿站/柜子
    "arrivedAt": 773000000.0,       // 到达时间（Date，JSON 数字）
    "done": false,                  // 是否已取
    "doneAt": null,                 // 取件时间
    "ignored": false,               // 是否忽略
    "source": "sms",                // sms / manual
    "raw": "【菜鸟驿站】您的...",     // 原始短信
    "reminded": [24, 36]            // 已提醒过的滞留档位（可选，旧数据没有此字段）
  }
]
```

**兼容性注意**：新增字段必须设为可选（`Optional` 或带默认值），否则旧数据解码失败，
整个列表会变空。`reminded` 就是这么加的。

---

### 归档文件 resolved.json（v2.2 新增，重点）

已取 / 已忽略的件，除了留在 `packages.json` 里，还会在同一批目录下写一份 `resolved.json`
（以 id 为键的字典）。作用有两个：

1. **不再复活**：`mergePackages(…, resolved:)` 遇到归档里已有的 id 直接跳过，短信重扫也不会把它变回待取。
2. **状态对齐**：App 和守护进程都会 `applyResolved()`，把主列表里被别的进程写回去的旧状态纠正回来。

```json
{
  "3-6-8800|西乡菜鸟驿站": {
    "id": "3-6-8800|西乡菜鸟驿站",
    "code": "3-6-8800",
    "site": "西乡菜鸟驿站",
    "carrier": "中通",
    "arrivedAt": 773000000.0,
    "done": true,          // true=已取，false+ignored=true=已忽略
    "ignored": false,
    "resolvedAt": 773100000.0
  }
}
```

只有用户点「撤销 / 恢复」或「手动添加」同一个取件码时，才会把这条从归档里删掉。

---

## 七、解析规则（Parser.swift）

按顺序尝试三种取件码形态，命中即用：

1. `取件码/取货码/提货码/提取码/领取码/取件号/取货号/提货号` + 分隔符 + 取件码
2. `凭` / `用` + 取件码
3. 兜底：任何 `1~2位数字(-数字){1,3}` 形态（如 `11-2-6218`）

取件码校验：长度 3–12、必须含数字、只允许字母数字和 `-`、排除 11 位纯数字（手机号）。

驿站提取：`请到/已到/送到/到` + `…店` 或 `…驿站/快递柜/代收点/便利店/超市…`，
失败则退回 `【】` 里的品牌名。

**已知无法解析**：只给短链（`u.cainiao.com/xxx`）而正文没有数字取件码的短信。
这类需要打开链接才知道码，本项目不联网，直接跳过。

**要加新格式**：改 `Parser.swift` 的 `codeRes` / `siteRes` 正则数组，
再把真实短信样本加进 `README` 的测试样例里（见附录），确保不破坏旧格式。

---

## 八、构建

### 前置条件

- **必须 macOS + Xcode**（iOS SDK）。Linux/Windows 无法编译 iOS App。
- 工具：`xcodegen`、`ldid`、`dpkg`：`brew install xcodegen ldid dpkg`
- 没有 Mac：推到 GitHub 仓库，`.github/workflows/build-ipa.yml` 会在 `macos-15` 上自动构建并上传 IPA + deb。

### 一键构建（推荐）

```bash
chmod +x build.sh
./build.sh
```

产物：
- `kuaidi/out/KuaiDi.ipa`
- `kuaidi/out/kuaidi-daemon.deb`

脚本内部顺序：`xcodegen` → 编译 App/小组件 → 编译守护进程 → `ldid` 签名并校验
`platform-application` → 打 IPA → 打 deb。

### 手动构建

```bash
cd kuaidi
xcodegen generate --spec project.yml

# App + 小组件
xcodebuild -project KuaiDi.xcodeproj -target KuaiDi \
  -configuration Release -sdk iphoneos CONFIGURATION_BUILD_DIR="$PWD/prod" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  ONLY_ACTIVE_ARCH=NO ARCHS=arm64 build

# 守护进程
xcodebuild -project KuaiDi.xcodeproj -target KuaiDiDaemon \
  -configuration Release -sdk iphoneos CONFIGURATION_BUILD_DIR="$PWD/prod" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  ONLY_ACTIVE_ARCH=NO ARCHS=arm64 build

# 签名（不能省）
ldid -SKuaiDi.entitlements prod/KuaiDi.app/KuaiDi
ldid -SWidget/Widget.entitlements prod/KuaiDi.app/PlugIns/KuaiDiWidget.appex/KuaiDiWidget
ldid -SDaemon/Daemon.entitlements prod/KuaiDiDaemon

# IPA
mkdir -p out/Payload && cp -R prod/KuaiDi.app out/Payload/
(cd out && zip -qry KuaiDi.ipa Payload)
```

### 打 deb（rootless）

设备是 roothide，根分区只读，**必须装到 `/var/jb`**，否则报
`Read-only file system`。

```bash
ROOT=debroot; rm -rf $ROOT
mkdir -p $ROOT/DEBIAN $ROOT/var/jb/usr/libexec/KuaiDiDaemon.app $ROOT/var/jb/Library/LaunchDaemons
cp deb/control $ROOT/DEBIAN/
cp deb/postinst deb/postrm $ROOT/DEBIAN/; chmod 755 $ROOT/DEBIAN/post*
cp prod/KuaiDiDaemon $ROOT/var/jb/usr/libexec/KuaiDiDaemon.app/
cp deb/DaemonBundle-Info.plist $ROOT/var/jb/usr/libexec/KuaiDiDaemon.app/Info.plist
cp deb/com.minis.kuaidi.daemon.plist $ROOT/var/jb/Library/LaunchDaemons/
dpkg-deb -b $ROOT kuaidi-daemon.deb
```

> `deb/control` 的 `Version:` 要和 App 的 `MARKETING_VERSION` 保持一致，
> 否则 Sileo 会显示「重新安装」而不是「升级」。

---

## 九、安装步骤

1. **装 IPA**：文件里点 `KuaiDi.ipa` → 共享 → TrollStore → Install（先卸载旧版再装）。
2. **装 deb**：Sileo / Filza 安装 `kuaidi-daemon.deb`。
3. **刷新图标缓存**（否则桌面图标空白、多任务卡片空白）：`killall SpringBoard` 或 TrollStore respring。
4. **打开 App**，允许通知；下拉刷新一次。
5. **加小组件**：长按桌面 → 「+」→ 搜索「取件」。

> 更新 App 后，**小组件必须删掉重加 + respring**，否则可能还在跑旧扩展代码。

---

## 十、排障手册

| 症状 | 原因 | 解决 |
|---|---|---|
| 点开就闪退，无崩溃日志 | 缺 `platform-application` 或被系统 SIGKILL | 确认签名：`ldid -e <app二进制> \| grep platform-application`；重装 |
| 闪退且 `launch.log` 一行没有 | 进程没到 dyld 就死了（签名问题） | 同上 |
| 界面白屏/黑屏但没崩 | SwiftUI/布局问题 | 查 `launch.log` 里有到第几步面包屑 |
| `创建临时目录失败` | `NSTemporaryDirectory` 在 platform-application 下不可写 | 已改用 `/var/mobile/Library/KuaiDi/work` + `/var/tmp` 兜底 |
| 诊断显示「读到短信 N 条，解析 0 条」 | 近 30 天确实没有快递短信 | 正常；诊断页扫 365 天可验证解析器 |
| 小组件显示「小组件未同步」 | 小组件读不到数据 | 打开 App 刷新一次；仍不行则删小组件重加 + respring |
| 小组件文字被圆角裁掉 | 扩展还在跑旧版本 | 删小组件、respring、重加 |
| `cat daemon.log` 报 Permission denied | 旧版 root 留下的日志文件 | 安装新版 deb（postinst 会删）或 `rm -f` 后重载 |
| daemon 退出码 `1` | 扫描失败（旧版 root 权限问题） | 升级到以 mobile 运行的版本 |
| deb 装不上，`Read-only file system` | 装到了根路径 | 必须用 rootless 布局（`/var/jb`） |
| Sileo 只显示「重新安装」 | control 版本号没改 | 提升 `deb/control` 的 Version |
| `dpkg-deb: EOF during value of field` | control 文件末尾缺换行 | 补一个换行 |
| 通知不弹 | 未授权 / 守护进程没运行 / App 在后台 | 设置→通知→取件；看 `launchctl list \| grep kuaidi` |
| 角标不显示 | 未授予「标记」权限或 count 为 0 | 设置→通知→取件→标记 |
| 灵动岛出现好几个小岛 / 内容不显示 | 旧版每次保存都新开一个实时活动，系统把它们分成多个岛 | v3.1 已修：先接管已有活动、启动清理；设置里可点「重新挂到灵动岛」 |
| 灵动岛不显示 | 系统「设置 → 灵动岛 → 实时活动」被关，或 App 未授权通知 | 打开系统实时活动开关；App 内设置里确认「灵动岛 / 锁屏常驻」是开的 |
| 语音不播 | 设置里关了，或系统静音 | App → 设置 → 语音播报新快递 |
| 忽略 / 已取的件过几天又冒出来 | v2.1 及更早的 bug：清理列表后没留记号，短信重扫又导入 | 升到 v2.2；升级后旧件再手动忽略一次即可（之后永久不会复活） |
| 点错「已取」想撤回 | — | 待取列表右滑后底部有「撤销」条；也可进「已取」页点右边「撤销」，或详情页按钮 |

常用排查命令：

```sh
launchctl list | grep kuaidi
cat /var/mobile/Library/KuaiDi/daemon.log
cat /var/mobile/Library/KuaiDi/packages.json
/var/jb/usr/libexec/KuaiDiDaemon.app/KuaiDiDaemon --force
ls -l /var/mobile/Library/KuaiDi/
```

App 内「… → 诊断」能看到：短信总数、解析数、原始短信 dump、共享文件路径与大小。
这是最快的自查入口。

---

## 十一、已知限制

1. 只支持**越狱/TrollStore** 设备（读到短信库的前提）。
2. 只给短链、正文无数字取件码的短信无法解析（需要联网打开链接，本项目不联网）。
3. 守护进程监听短信库文件变化，收到短信秒级触发；300 秒兜底轮询防漏；iOS 在极端省电/深度睡眠下可能更久。
4. 通知与震动完全跟随系统「设置 → 通知 → 取件」，App 不能强制震动。
5. 小组件刷新受 WidgetKit 节流，数据更新有延迟（App 主动 `reloadAllTimelines` 可提前）。

---

## 十二、二次开发指南

### 改包名 / Bundle ID

需要同步改 4 处，漏一处就会数据串不到一起：

1. `project.yml`：`PRODUCT_BUNDLE_IDENTIFIER`（App / Widget 两个 target）
2. `Shared/Shared.swift` 里的 `groupID = "group.xxx"`、`dirPath`
3. 三份 entitlements 里的 `application-groups`、`usernotifications.bundle-identifiers`
4. `deb/control` 的 `Package:` 字段

### 加一种取件码格式

改 `Sources/Parser.swift`：

- `codeRes`：加正则，捕获组必须是取件码本身
- `siteRes`：加驿站提取规则
- `carrierTable`：加快递公司关键词

改完用附录的样例跑一遍，确保旧格式不回归。

### 改提醒档位

改 `Shared/Shared.swift` 里的 `reminderStages = [24, 36, 48, 72]`，
并同步 `reminderBody` 里的文案。旧数据的 `reminded` 数组仍然兼容。

### 加数据字段

1. 在 `Package` 里加**可选**字段（`var xxx: T?`），并在 `init` 里赋默认值
2. 旧数据解码时缺失该字段会自动为 nil，不会崩
3. 如果必须迁移，在 `SharedStore.read()` 里做一次兼容

### 改 UI

- 列表行：`Sources/Views.swift` 的 `PackageRow`
- 主界面卡片/分组：`Sources/App.swift` 的 `header` / `groupSection`
- 小组件：`Widget/Widget.swift`
- 注意 iOS 16 的 Widget 背景用 `.background`，iOS 17 用 `containerBackground`（项目已封装 `widgetBackground`）

### 改守护进程行为

- 监听配置：`deb/com.minis.kuaidi.daemon.plist` 的 `WatchPaths`（短信库路径）+ `StartInterval` 兜底秒数
- 扫描天数：`Daemon/main.swift` 的 `SMSReader.read(days: 30)`
- 运行身份：plist 的 `UserName`（当前 `mobile`）

---

## 十三、发布检查清单（每次更新必做）

- [ ] App 的 `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` 提升
- [ ] `deb/control` 的 `Version` 同步提升（例如 2.1.0 → 2.2.0）
- [ ] 三处 entitlements 都含 `platform-application`
- [ ] 构建后 `ldid -e` 校验通过
- [ ] 真实短信格式回归测试（见附录）
- [ ] 更新本 README 的「版本历史」
- [ ] 更新顶部「适用版本」
- [ ] 打 zip 源码包，与 IPA/deb 同版本发布

---

## 十四、版本历史

| 版本 | 日期 | 主要变化 |
|---|---|---|
| v1.0 | 2026-11-30 | 首版：读取 sms.db、解析取件码、列表展示 |
| v1.1 | 2026-11-30 | 修复启动闪退（去掉 UIApplicationSceneManifest，改 UIKit AppDelegate） |
| v1.3 | 2026-11-30 | 补 `platform-application` 权限，解决内核 SIGKILL |
| v1.4 | 2026-11-30 | 修复临时目录写入失败；小组件回归；分组/搜索/统计 |
| v1.5 | 2026-11-30 | 解析规则按真实短信重写；诊断页扫 365 天 |
| v1.6 | 2026-12-01 | 小组件视觉重做；守护进程改 mobile 身份；日志权限修复 |
| v1.7 | 2026-12-01 | 图标角标；小组件圆角；共享路径多点写入 |
| v1.8 | 2026-12-01 | 写入小组件容器；诊断页显示共享文件状态 |
| v1.9 | 2026-12-01 | App Group 共享容器打通（小组件同步成功） |
| v2.0 | 2026-12-01 | 视觉精修：渐变头部卡片、彩色列表条、详情页重做、左滑复制 |
| v2.1 | 2026-12-01 | 24/36/48/72 小时递进提醒；新件通知；移除示例数据里的真实驿站名 |
| v2.2 | 2026-12-28 | ① 归档 `resolved.json`：已取/已忽略永久不复活 ② 误点可撤销：滑动后底部「撤销」条、已取页/已忽略页的撤销按钮、详情页状态化按钮 ③ 新增「已忽略」入口 ④ 清理窗口 7 天 → 30 天 ⑤ 修小组件扩展版本号为 null（Market 版本提到工程级） |
| v3.4 | 2026-12-31 | ① 守护进程改 WatchPaths 监听短信库变化 + 300 秒兜底（替代 8 秒轮询，秒级响应更省电）② 修取件码复用被吞/测试短信复活：归档 90 天过期、同码新短信晚 48h+ 正常导入 ③ 纯数字/字母数字取件码解析（丰巢/京东柜/顺丰柜），兜底正则防日期误报 ④ 取件报告与统计去重计数一致 ⑤ 守护进程后台更新角标/灵动岛，通知带 pid 直达详情，App 启动不再杀灵动岛 ⑥ 隐私：扫描后删 sms.db 副本、文件权限 600/700、原文只存 300 字 ⑦ 验证码识别通知一键复制（设置可关）⑧ UI：承运商品牌色胶囊、渐变汇总卡、停留进度条、组件左栏渐变+品牌色条（灵动岛结构不变，组件仍只有中号） |
| v3.3 | 2026-12-29 | ① 新增删除（详情页 / 长按 / 左滑 / 设置里一键清空待取）② 修分享面板崩溃：越狱下生成 AirDrop 图标时 CoreImage 崩溃，已排除 AirDrop ③ 删掉的件不进统计、不会被短信重新导入 |
| v3.2 | 2026-12-29 | ① 灵动岛紧凑态改回「图标 + 件数」 ② 主屏长按快捷菜单（复制全部/语音报数/同步）③ Siri 查询（App Intents）④ 驿站一键拨号 + 地图导航 ⑤ 代取清单导出成图片 ⑥ 取件报告（累计/月度/驿站排行） |
| v3.1 | 2026-12-28 | ① 修灵动岛重复挂载（先接管已有活动，启动清历史；避免被系统分成多个独立岛）② 紧凑态直接显示取件码 ③ 设置里加「灵动岛状态 + 重新挂到灵动岛」 |
| v3.0 | 2026-12-28 | ① 全新极简界面（浅色/深色自适应）：汇总卡、筛选 chips、按驿站折叠 ② 码墙网格（3 列），件多自动提示 ③ 全屏大字取件卡（自动调最亮、防息屏）④ 灵动岛 / 锁屏实时活动 ⑤ 新件语音播报 ⑥ 代取清单分享 ⑦ 点通知直达详情 ⑧ 中号小组件重做 ⑨ 设置页 |

---

## 十五、附录：解析回归测试样例

改解析规则后，用这些真实格式验证（前六条应解析成功，最后一条预期失败）：

```
【菜鸟驿站】您的包裹已到站，凭11-2-6218到XX路33栋店取件。
    → 11-2-6218 / 菜鸟 / …33栋店

【拼多多】您的邮政快递包裹快件已到菜鸟驿站XX店，取件码7-7-8860
    → 7-7-8860 / 邮政 / 菜鸟驿站XX店

【菜鸟驿站】凭10-7-6568到XX路33栋店取件。查看全部取件码 p.tb.cn/…
    → 10-7-6568 / 菜鸟 / …33栋店

【菜鸟驿站】您的中通快递已到，请到XX菜鸟驿站领取，取件码：3-6-8800
    → 3-6-8800 / 中通 / XX菜鸟驿站

【菜鸟驿站】您的快递已到，请到XX菜鸟驿站取件，取件码 5-2-1234
    → 5-2-1234 / 菜鸟 / XX菜鸟驿站

【菜鸟驿站】请到XX店取圆通包裹，查取件码点 u.cainiao.com/…
    → 无法解析（无数字码，预期）
```

---

## 十六、文档维护约定（给以后维护的 AI / 自己）

1. 本文档与源码**放在同一个压缩包**，同版本发布。
2. 每次改代码后，必须更新：
   - 顶部「适用版本」「文档版本」
   - 第十节排障（新踩的坑补进去）
   - 第十四节版本历史（加一行）
3. 新增文件要在「目录结构」里补一行说明。
4. 新增或修改 entitlement 要在「第二节」补说明。
5. 改了数据格式要在「第六节」更新字段表和兼容性说明。
6. **每次交付必须打成一个总包：`KuaiDi-v{版本}-三件套.zip`，内含源码 zip + IPA + deb 三个文件，版本号一致（详见第十七节）。**

---

## 十七、发布打包：三件套总包（重要，交付必须这样做）

### 规则

1. **一次交付 = 一个 zip 总包**，不要分散发三个文件。
2. 总包解压后是**一个以版本命名的文件夹**，里面正好 3 个文件。
3. 三个文件的命名必须与版本一一对应。

### 目录结构（解压总包后）

```
KuaiDi-v2.1/                            ← 以版本命名的文件夹
├─ KuaiDi-v2.1-源码.zip                  ← 源码 + 本手册 + build.sh + release.sh
├─ KuaiDi-v2.1.ipa                      ← App + 小组件
└─ kuaidi-daemon-v2.1.deb               ← 守护进程
```

总包文件名：`KuaiDi-v2.1-三件套.zip`

### 命名对照表

| 文件 | 命名规则 | 版本来源 |
|---|---|---|
| 源码包 | `KuaiDi-v{版本}-源码.zip` | `project.yml` 的 `MARKETING_VERSION` |
| App | `KuaiDi-v{版本}.ipa` | 同上 |
| 守护进程 | `kuaidi-daemon-v{版本}.deb` | `deb/control` 的 `Version`（去掉末尾 `.0` 对齐） |
| 总包 | `KuaiDi-v{版本}-三件套.zip` | 同上 |

### 一键生成

```bash
chmod +x build.sh release.sh
./release.sh          # 编译 + 打源码包 + 打总包，产物在 release/
./release.sh --skip-build   # 已编译过时，只重新打包
```

`release.sh` 会自动：
- 读取并校验 App 与 deb 版本是否一致（不一致直接报错退出）
- 调用 `build.sh` 编译并签名
- 打 `KuaiDi-v{版本}-源码.zip`（自动排除 `prod/ out/ debroot/ *.xcodeproj release/`）
- 生成 `KuaiDi-v{版本}/` 文件夹，放入 3 个文件
- 打成 `KuaiDi-v{版本}-三件套.zip`
- 打印文件列表与 md5

### 交付时必须做的检查

- [ ] 三个文件版本号一致
- [ ] 源码 zip 里包含 README.md（本文件）与 build.sh、release.sh
- [ ] 总包解压后只有 3 个文件 + 1 个文件夹层
- [ ] 附上总包 md5，方便用户核对
