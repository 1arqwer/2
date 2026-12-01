# 备考计时 iOS（原生 SwiftUI）

这是 Windows 版「备考计时」的 iPhone 原生版本，使用 SwiftUI 重写，数据格式与电脑版 `records.json` 兼容。

- 免费 Apple ID 个人签名，**不需要 Mac、不需要 $99 开发者账号**
- 用 GitHub Actions 的 macOS 机器编译，产出**未签名 IPA**
- 在 iPhone 上用 AltStore / SideStore 签名安装
- 7 天有效，到期续签一次

> 代码已经写好，但 Windows 上无法编译 iOS；第一次云端构建会验证语法。如果构建失败，把 Actions 日志发我，我继续修。

---

## 你必须要做的 5 件事

| # | 事情 | 难度 | 大约时间 |
|---|---|---|---|
| 1 | 注册 GitHub，把项目上传成仓库 | ★☆☆ | 10–20 分钟 |
| 2 | 在 Actions 里点一次构建，下载 IPA | ★☆☆ | 5 分钟 |
| 3 | 在 iPhone 装 AltStore 或 SideStore | ★★☆ | 15–30 分钟 |
| 4 | 安装 IPA、信任证书、打开开发者模式 | ★★☆ | 5–10 分钟 |
| 5 | 每 7 天续签一次 | ★☆☆ | 1–2 分钟 |

代码、工程配置、自动构建、图标、数据导入都已经做好，不需要你写代码。

---

## 第一步：上传到 GitHub

最简单的方式是 **GitHub Desktop**：

1. 安装 GitHub Desktop，登录你的 GitHub 账号。
2. 菜单 `File → Add Local Repository`。
3. 选择这个文件夹：`exam-timer-ios`
4. 点 `Publish repository`，仓库名可以叫 `exam-timer-ios`。
5. 建议选 **Private**（私有），代码不公开也能用免费 Actions。

也可以网页上传：新建仓库 → `uploading an existing file` → 把 `exam-timer-ios` 里的**所有内容**（包括 `.github` 文件夹）拖进去。

> `.github/workflows/build-ipa.yml` 必须一起上传，自动构建靠它。

---

## 第二步：云端构建 IPA

1. 打开 GitHub 仓库页面 → **Actions**。
2. 左侧选 **Build unsigned IPA**。
3. 右边点 **Run workflow** → **Run workflow**。
4. 等 3–8 分钟，状态变绿。
5. 点进这次运行，页面底部 **Artifacts** → 下载 `ExamTimer-unsigned-ipa`。
6. 解压后得到 `ExamTimer-unsigned.ipa`。

构建做了什么：

- 安装 XcodeGen，生成 `ExamTimer.xcodeproj`
- 用 `xcodebuild` 编译 Release 版 iPhone App
- 关闭代码签名（`CODE_SIGNING_ALLOWED=NO`）
- 打包成 `Payload/ExamTimer.app` 的 IPA

---

## 第三步：在 iPhone 安装签名工具

### iOS 27 优先：AltStore Classic 2.3+

新版 AltStore 支持 **Remote AltServer**，在 iOS 27 上可以完全在 iPhone 本机完成安装和续签，不需要电脑常开。

1. 用 Safari 打开 [altstore.io](https://altstore.io)，按官网指引安装 **AltStore Classic**（需要 2.3 或更新）。
2. 打开 AltStore → `Settings` → 登录你的 Apple ID（免费账号即可）。
3. iOS 27 会引导你完成本机配对/Remote AltServer 设置。
4. 如果官网版本暂时不支持 iOS 27，改用下面的 SideStore。

### 备选：SideStore / SideInstaller（iOS 27 支持本机配对）

- [SideStore 文档](https://docs.sidestore.io/)
- [SideInstaller（iOS 27 本机安装 SideStore）](https://github.com/FrizzleM/SideInstaller)
- [AltLoad（本机安装 AltStore/SideStore， 无需电脑）](https://github.com/mirazbakis/AltLoad)

### 备选：Windows + AltServer

如果你更习惯电脑：

1. Windows 安装 **iTunes**（Apple 官网版，不要 Microsoft Store 版）和 **AltServer**。
2. iPhone 和电脑连同一个 Wi-Fi，或 USB 连接。
3. AltServer 托盘菜单 → `Install AltStore` → 选你的 iPhone。
4. iPhone 上信任 AltStore，登录 Apple ID。

> iOS 27 很新，如果官方 Windows AltServer 连不上，用 SideStore 的本机方案更稳。
> 如果 AltStore/SideStore 都装不上，还可以用 Windows 上的 **Sideloadly**（免费 Apple ID，7 天）把 IPA 装到 iPhone。
> 免费签名同时最多约 3 个自签 App，装之前先删掉不用的。

---

## 第四步：安装 IPA

1. 把 `ExamTimer-unsigned.ipa` 放到 iPhone 的「文件」App（AirDrop / iCloud Drive / 微信文件传输都可以）。
2. 打开 AltStore → `My Apps` → 左上角 `+` → 选择这个 IPA。
3. AltStore 会用你的免费 Apple ID 签名并安装。
4. iPhone 设置 → 通用 → **VPN 与设备管理** → 信任你的开发者证书。
5. iOS 16 及以上：设置 → 隐私与安全性 → **开发者模式** → 打开 → 重启手机。
6. 回到桌面打开「备考计时」。

如果安装时报 `bundle identifier` 冲突，把 `project.yml` 里的
`PRODUCT_BUNDLE_IDENTIFIER: com.kaoshi.examtimer` 改成一个你自己独有的，比如
`com.你的名字.examtimer`，重新跑一次 Actions。

---

## 第五步：每 7 天续签

免费签名有效期 7 天，到期 App 会打不开，但数据通常还在。

- AltStore：`My Apps` → `Refresh All`；Remote AltServer 可在本机续签，不需要电脑。
- SideStore：打开后会自动续签。
- 超过 7 天没续：重新安装一次 IPA，数据一般保留。

想彻底不用续签，只能交 $99/年加入 Apple Developer Program；免费路线没有永久签名。

---

## 导入电脑上的记录

1. 把电脑的 `D:\ExamTimer\records.json` 传到 iPhone（AirDrop、iCloud Drive、微信文件传输都行）。
2. iPhone 打开「文件」App，确认能看到 `records.json`。
3. 打开 App → 右上角齿轮 → 数据 → **导入 records.json**。
4. 选择文件，提示「已导入 N 条记录」即成功。
5. 也可以在设置里「导出记录备份」，保存到「文件」。

数据只保存在本机，不会上传服务器。

---

## 当前版本包含什么

- 计时：开始 / 暂停 / 继续 / 记一段 / 撤销 / 结束
- 分段：自动编号「第 N 题」，结束时可改名、合并、删除
- 记录：累计时长、次数、段数、平均、14 天柱状图
- 详情：每次练习的分段明细
- 设置：浅色/深色/跟随系统、提示音、触感、导入/导出、清空
- 本地通知：设定 30 分钟/1 小时/2 小时/自定义，到点提醒
- 数据文件：`records.json`，与电脑版格式一致

不包含（免费签名/手机环境限制）：

- F8 全局热键（iOS 不允许）
- 置顶小窗、迷你条、跨应用悬浮
- iCloud 同步、远程推送（需要付费账号）
- App Store 上架

---

## 常见问题

**Actions 构建失败**
把失败步骤的日志发我。常见原因是 XcodeGen 配置或 Swift 语法，我会改。

**AltStore 提示无法验证**
设置 → 通用 → VPN 与设备管理 → 信任证书；再确认开发者模式已打开。

**安装后 7 天打不开**
正常，续签即可；数据通常保留。

**导入失败**
确认文件是电脑版 `records.json`（JSON 数组），不是 CSV。

**没有声音**
iOS 静音键会静音提示音；设置里确认提示音已开。

---

## 参考

- [AltStore Classic 2.3 支持无电脑侧载（Remote AltServer）](https://onejailbreak.com/blog/altstore-classic-2-3-adds-sideloading-without-a-computer/)
- [AltStore 官方](https://altstore.io/)
- [SideStore 文档](https://docs.sidestore.io/)
- [SideInstaller（iOS 27 本机安装）](https://github.com/FrizzleM/SideInstaller)
- [AltLoad（本机安装 AltStore/SideStore）](https://github.com/mirazbakis/AltLoad)

---

## 文件结构

```
exam-timer-ios/
├─ project.yml                     # XcodeGen 工程配置
├─ .github/workflows/build-ipa.yml # 云端构建
├─ ExamTimer/
│  ├─ ExamTimerApp.swift
│  ├─ Models.swift
│  ├─ Store.swift
│  ├─ Theme.swift
│  ├─ ContentView.swift
│  ├─ TimerScreen.swift
│  ├─ ReviewScreen.swift
│  ├─ HistoryScreen.swift
│  ├─ SettingsScreen.swift
│  ├─ Notifier.swift
│  └─ Assets.xcassets/AppIcon.appiconset/AppIcon.png
└─ README.md
```
