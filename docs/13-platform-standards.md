# 13 · 平台设计标准（Platform Standards v2）

> 本文是「平台适配标准层」的唯一事实源。**标准先于具体设计方案的生成**：
> 引擎先按 §3 的设备类询问决策树确认范围，再按 §4 的平台档案裁断美学与交互，
> 最后产出 §5 要求的逐平台设计说明。
>
> **版本**：v2.1（2026-12-07），在 v2 基础上追加 §7「Sketch 文件格式互操作」，
> 原「来源与置信度」顺延为 §8。v1→v2 的 8 处口径校正见附录 A。
> **本轮边界**：只落标准（本文 + `docs/platform-profiles.json`）；引擎代码在标准
> 确认后按 §6 契约实现。

**置信度标记**（全文档逐表标注）：

| 标记 | 含义 |
|---|---|
| **[官方原文]** | 官方文档正文可直接引用 |
| **[官方 token]** | 官方开源仓库 token 逐值核对 |
| **[官方镜像]** | 官方 HIG 内容的 GitHub Markdown 转写（apple.com 原页为 SPA，正文不可直抓） |
| **[社区整理]** | 设计社区/技术博客的数值整理，未获官方原文 |
| **[派生]** | 由官方语义/设备规格/跨体系校准推导，官方未给固定值——**引擎默认值，可被实测覆盖** |

---

## 0. 为什么需要这一层

0.2 的 spec 是「一份设计规范 → 一套 UI」。真实项目的第一句追问永远是
「这是给哪个**设备类**的」——全平台、Web、移动、穿戴、PC。设备类决定：

1. **范围**：哪些平台进入规范面（§3）；
2. **美学**：统一美学，还是平台独立标准（§4）；
3. **判据**：字号阶、触控闸、圆角、栅格、断点、安全区、导航、动效（§4/§5）。

**规范不先定设备类，UI 就没有判据。**

---

## 1. 五体系抽取

### 1.1 Apple HIG（iPhone / iPad / Mac / watchOS / iPhone Duo）

#### 1.1.1 设计原则（8 条） **[官方镜像]**

| 原则 | 语义 |
|---|---|
| Purpose | 有意图地设计，做有意义的产品 |
| Agency | 帮用户完成目标；界面不喧宾夺主；允许退出引导；错误可恢复 |
| Responsibility | 对数据收集透明；安全与隐私优先 |
| Familiarity | 建立在用户已知的物理/数字模式上；一致的行为与外观建立信任 |
| Flexibility | 适配不同输入方式、能力与情境 |
| Simplicity | 清晰直接（不是极简主义，而是只保留必要内容） |
| Craft | 关注细节、原型迭代、发布后保持质量 |
| Delight | 愉悦服务于核心任务，不是装饰 |

**平台立场（官方原文关键句）**：
- “Approach every platform with intention” —— 每个平台都要 polished and at home；
- “Preserve a person's context” —— 跨平台/跨配置保持内容与控件位置一致；
- 折叠设备**不为每种姿态设计独立布局**，依赖 size class 自然扩展。

#### 1.1.2 字号阶 **[官方镜像]**

**iOS / iPadOS 默认 Dynamic Type（Large）**

| 档 | 字号/行高 (pt) | 字重 | AX1 | AX5 |
|---|---:|---|---:|---:|
| Large Title | 34 / 41 | Regular（强调 Bold） | 44 / 52 | 60 / 70 |
| Title 1 | 28 / 34 | Regular（强调 Bold） | 38 / 46 | 58 / 68 |
| Title 2 | 22 / 28 | Regular（强调 Bold） | 34 / 41 | 56 / 66 |
| Title 3 | 20 / 25 | Regular（强调 Semibold） | 31 / 38 | 55 / 65 |
| Headline | 17 / 22 | Semibold | 28 / 34 | 53 / 62 |
| Body | 17 / 22 | Regular | 28 / 34 | 53 / 62 |
| Callout | 16 / 21 | Regular | 26 / 32 | 51 / 60 |
| Subhead | 15 / 20 | Regular | 25 / 31 | 49 / 58 |
| Footnote | 13 / 18 | Regular | 23 / 29 | 44 / 52 |
| Caption 1 | 12 / 16 | Regular | 22 / 28 | 43 / 51 |
| Caption 2 | 11 / 13 | Regular | 20 / 25 | 40 / 48 |

- 正文 17pt；最小系统字号 11pt；Dynamic Type 可放大至约 200%。
- 完整档位：xSmall–xxxLarge + AX1–AX5 共 12 档（上表只列默认与两端）。

**macOS 内置文字样式（无 Dynamic Type）** **[官方镜像]**

| 档 | 字号/行高 (pt) | 字重 | 强调字重 |
|---|---:|---|---|
| Large Title | 26 / 32 | Regular | Bold |
| Title 1 | 22 / 26 | Regular | Bold |
| Title 2 | 17 / 22 | Regular | Bold |
| Title 3 | 15 / 20 | Regular | Semibold |
| Headline | 13 / 16 | Bold | Heavy |
| Body | 13 / 16 | Regular | Semibold |
| Callout | 12 / 15 | Regular | Semibold |
| Subheadline | 11 / 14 | Regular | Semibold |
| Footnote | 10 / 13 | Regular | Semibold |
| Caption 1 | 10 / 13 | Regular | Medium |
| Caption 2 | 10 / 13 | Medium | Semibold |

- macOS 正文 13pt、最小 10pt；**无 Dynamic Type**（系统级字号偏好走其他机制）。

**watchOS 默认 Dynamic Type（40/41/42mm）** **[官方镜像]**

| 档 | 字号/行高 (pt) | 字重 | AX3 |
|---|---:|---|---:|
| Large Title | 36 / 38.5 | Regular | 46 / 48.5 |
| Title 1 | 34 / 36.5 | Regular | 44 / 47 |
| Title 2 | 28 / 30.5 | Regular | 36 / 38.5 |
| Title 3 | 19 / 21.5 | Regular | 26 / 28.5 |
| Headline | 16 / 18.5 | Semibold | 23 / 25.5 |
| Body | 16 / 18.5 | Regular | 23 / 25.5 |
| Caption 1 | 15 / 17.5 | Regular | 20 / 22.5 |
| Caption 2 | 14 / 16.5 | Regular | 19 / 21.5 |
| Footnote 1 | 13 / 15.5 | Regular | 18 / 20.5 |
| Footnote 2 | 12 / 14.5 | Regular | 17 / 19.5 |

- watchOS 正文 16pt、最小 12pt；Dynamic Type 至少 140%（其他平台 200%）。
- 字号随表壳尺寸变化（38mm→49mm 递增）。

**tvOS（补充）** **[官方镜像]**：Title1 76/96、Title2 57/66、Title3 48/56、Headline 38/46、Subtitle1 38/46、Callout 31/38、Body 29/36、Caption1 25/32、Caption2 23/30；正文 29pt、最小 23pt。

#### 1.1.3 触控/可点最小尺寸 **[官方原文]**

| 平台 | 默认可点 | 最小可点 |
|---|---:|---:|
| iOS / iPadOS | 44×44 pt | 28×28 pt |
| macOS | 28×28 pt | 20×20 pt |
| tvOS | 66×66 pt | 56×56 pt |
| visionOS | 60×60 pt | 28×28 pt |
| watchOS | 44×44 pt | 28×28 pt |

- 对比度：≤17pt 文本 4.5:1；≥18pt 文本 3:1；粗体 3:1。

#### 1.1.4 圆角 **[官方镜像/派生]**

HIG 只给「连续圆角 / concentric / capsule」语义，不给固定档位。
**引擎派生档**（标注为派生，可覆盖）：控件 8–10 / 卡片 12–16 / Sheet 16–24 /
胶囊 高÷2 / 正圆 999。

#### 1.1.5 栅格与间距 **[社区整理/派生]**

| 项 | 值 |
|---|---|
| 基础网格 | 8pt，4pt 细调 |
| iPhone 页边距 | 16pt（compact） |
| iPad 页边距 | 20pt（regular） |
| macOS 页边距 | 20pt |
| 栅格 | iOS compact 4 列 / regular 8 列；macOS 12 列 |
| 列表行最小高度 | 44pt |

#### 1.1.6 断点/尺寸类 **[官方镜像/派生]**

- compact / regular（水平、垂直各自）；HIG 不给固定 pt，UIKit 约 600pt 为分界（派生）。
- iPad 多任务宽度：1/4≈320pt、1/3≈375/507pt、1/2≈678pt（12.9"）。
- 设备点尺寸 **[官方镜像]**：
  - iPhone 17 Pro Max 440×956 / 17 Pro 402×874 / 17 402×874 / 16 Pro Max 440×956 /
    16 Pro 402×874 / 16 Plus 430×932 / 16 393×852 / 16e 390×844 / SE 320×568
  - iPad Pro 12.9/13" 1024×1366 / Pro·Air 11" 834×1194 / iPad 11" 820×1180 /
    mini 8.3" 744×1133 / 10.2" 810×1080

#### 1.1.7 安全区 **[派生]**

| 设备 | 顶部 | 底部 |
|---|---:|---:|
| iPhone 动态岛 | 59pt | 34pt |
| iPhone 刘海 | 47pt | 34pt |
| iPhone SE | 20pt | 0pt |
| iPad | 24pt | 20pt |
| macOS | 标题栏 28pt（unified 38pt） | — |
| watchOS | 内容 edge-to-edge，无固定 inset | — |

> HIG 只要求尊重 safe area；**运行时读取，不可写死**。

#### 1.1.8 导航与动效

| 平台 | 主范式 |
|---|---|
| iOS | Tab Bar（3–5 项）+ 导航栈 push/pop + 返回手势 |
| iPadOS | 侧边栏 / Split View / 多窗口；减少全屏模态 |
| macOS | 菜单栏 + 侧边栏 + 工具栏 + 多窗口 |
| watchOS | 垂直分页 / Digital Crown；层级浅；每屏 1 个主任务 |

- 动效 **无官方固定时长**；要求 brief and precise；尊重 Reduce Motion **[官方镜像]**。
- 社区常用 0.3–0.5s 主转场、spring 默认 **[社区整理]**。

#### 1.1.9 iPhone Duo（折叠） **[官方镜像 + apple.com 规格]**

| 项 | 值 |
|---|---|
| 形态 | 书本式内折，双屏 + 中心铰链 |
| 内屏 | 7.6" 1878×2670 px（≈626×890pt 派生） |
| 外屏 | 5.4" 1398×2034 px（≈466×678pt 派生） |
| 姿态 | 闭合 / 竖屏 / 横屏 / 坐姿 / 站姿 / 部分折叠 |
| 布局策略 | **不按姿态写布局**：外屏 compact、内屏 regular，按 size class 扩展 |
| 保留区 | 外屏摄像头 / 内屏摄像头 / 折叠区；自定义组件用 `ReservedRegion` |
| 网格 | 优先偶数栏；重要元素避开展开态中心折痕 |
| 分栏 | Split View 内屏扩展、闭合收单栏；Arrangement View 支持 split/overlay |
| 连续性 | 折叠/展开保持功能与元素状态；控件相对位置一致 |

---

### 1.2 HarmonyOS / OpenHarmony

#### 1.2.1 设计原则 **[官方原文/官方镜像]**

| 原则 | 语义 |
|---|---|
| 一套 OS，全场景 | 一套操作系统满足所有设备；不同设备用同一语言无缝沟通 |
| 超级终端 | 多终端在系统层合并，能力互助共享 |
| 一次开发，多端部署 | 分布式应用框架，逻辑写一次、多端部署 |
| 原子化服务 | 可分可合、可流转、免安装 |
| 一致性 | 相似情境使用熟悉布局/控件；跨设备结构与返回行为一致 |
| 清晰 | 路径明确、当前位置明确、下一步可预期 |
| 层级克制 | 导航层级建议 ≤3 层；更深用面包屑或一键回首页 |
| 避免混杂 | 同一导航不要混用底部 Tab 与侧边导航 |

**官方立场**：统一美学 + **一多自适应布局**（断点/栅格驱动），设备分档而非一套放大。

#### 1.2.2 字号阶（fp）

**可验证的官方锚点**：

| 项 | 值 | 来源 |
|---|---:|---|
| Text 默认字号 | **16fp** | ArkUI Text 文档 [官方原文] |
| 穿戴 Text 默认 | **15fp** | ArkUI Text 文档 [官方原文] |
| Button 默认字体 | **16fp / Medium(500)** | ArkUI Button 文档 [官方原文] |
| 1fp 与 vp | 默认 1fp=1vp；大字体时 1fp=1vp×scale | OpenHarmony UX visual-basis [官方原文] |
| 最小字号 | 8fp（lint 硬规则，广泛引用） | [社区整理/待核实] |

**完整字号阶（官方未公开统一表，下表为派生）** **[派生]**：

| 档 | 手机 (fp) | 平板/PC (fp) |
|---|---:|---:|
| Display | 40 | 48 |
| Title | 30 | 36 |
| Subtitle | 22 | 24 |
| Body Large | 18 | 20 |
| Body | **16（官方锚点）** | 16 |
| Caption | 12 | 12 |
| Overline | 10 | 10 |

**HarmonyOS 穿戴** **[社区整理]**：HarmonyOS Sans Wearable；字重 Regular/Medium；
字号四档 **12 / 14 / 16 / 18pt**；ArkUI 穿戴 Text 默认 15fp（官方锚点）。
常见屏幕 466×466（华为 Watch 4/5/GT 系列，以机型为准）。

#### 1.2.3 圆角 **[官方原文/社区整理]**

| 项 | 值 |
|---|---:|
| Button NORMAL | **20vp** [官方原文] |
| Button SMALL | **14vp** [官方原文] |
| Capsule | 高÷2 [官方原文] |
| 卡片 | 16–24vp [社区整理] |
| 通用档 | 8 / 16 / 24vp [派生] |
| 风格 | 连续平滑圆角（continuous smooth corners） [社区整理] |

#### 1.2.4 栅格与断点 **[官方原文]**

**ArkUI 默认断点**：

| 断点 | 范围 (vp) | 默认列数 |
|---|---|---:|
| xs | [0, 320) | 2 |
| sm | [320, 600) | 4 |
| md | [600, 840) | 8 |
| lg | [840, +∞) | 12 |
| xl（可选） | [840, 1440) | 12 |
| xxl（可选） | [1440/1600, +∞) | 12 |

- 最多 6 档，5 个单调递增阈值；默认阈值 `["320vp","600vp","840vp"]`。
- 列数默认（API 20+）：2/4/8/12/12/12；API 20 前默认 12 列。
- 栅格可基于窗口或容器宽度；非全屏建议窗口宽度。
- 基础网格 **8vp**，小控件/图标可对齐 **4vp** [官方原文]。

**页边距 / gutter** **[社区整理]**：

| 断点 | 列数 | 页边距 | Gutter |
|---|---:|---:|---:|
| sm | 4 | 16vp | 12–16vp |
| md | 8 | 24vp | 12vp |
| lg | 12 | 32vp | 16vp |

**PC / 2in1 尺寸** **[社区整理]**：窗口约 700vp 起，全屏可到 2000vp+；
xl 内容最大宽度约 1280vp；三栏 240 / flex / ≤720vp；折叠展开常见 740–750vp。

#### 1.2.5 触控 **[社区整理/待核实]**

- 最小热区 **40×40vp**；组件实操推荐 **48×48vp**。
- 图标：24vp 画板；主图标 48vp、次图标 32vp；热区间隔 ≥16px（推荐 ≥3mm）。
- 官方 ArkUI 文档未给最小热区硬值；40vp 标社区实测下限、48vp 标推荐。

#### 1.2.6 安全区 **[派生]**

| 项 | 值 |
|---|---:|
| 顶部状态栏 | 36–44vp（社区常见）；引擎默认 32vp [派生] |
| 底部手势条 | 28vp（社区）；引擎默认 24vp [派生] |
| 折叠折痕避让 | ±20vp [社区整理] |

> 官方未公开固定值；**运行时读取，不可写死**。

#### 1.2.7 导航 **[官方原文]**

| 场景 | 范式 |
|---|---|
| 层级深度 | ≤3 层 |
| 平级导航 | 手机底部 Tab（2–5）；平板/PC 侧边 Tab；智慧屏顶部 Tab |
| 层级导航 | 手机上级页面；平板/PC 分栏（双栏同时展示父子） |
| 大屏 | 侧边栏 + 分栏 + 多窗口；效率型用 SideBarContainer |
| 穿戴 | 单列、少层级、表冠/手势；底部 Tab 2–5（设计规范建议） |
| 2in1 | 侧边栏 + 多窗口 + 键鼠；窗口化布局 |

**ArkUI Navigation 官方数值**：Mini 标题栏 56vp；Full 仅主标题 112vp /
主+副标题 138vp；`navBarWidth` 默认 240vp（最小 240、最大组件宽度 40% 且 ≤432vp）；
`minContentWidth` 默认 360vp；自动断点 600vp（API 9 前 520vp）；
分割线 1px、拖拽热区左右各 2vp（避让 ≥4vp）；不可交互动画超时 1000ms；
滚动模糊 0→8vp。

**Dialog 官方数值**：无标题内容区上下 24vp；竖屏最大高度 = 0.8×(屏高−状态栏−导航栏)；
横屏 = 0.9×(屏高−状态栏)；标题最小 15fp；按钮文字最小 9fp。

#### 1.2.8 动效 **[官方原文]**

| 场景 | 时长 |
|---|---:|
| 简单颜色 | 100ms |
| 小范围（开关图标） | 150ms |
| 局部（删除列表项） | 200ms |
| 复杂旋转 | 300ms |
| 全屏（打开图片） | 350ms |

- Standard：`cubic-bezier(0.40, 0.00, 0.20, 1.00)`
- Deceleration：`cubic-bezier(0.00, 0.00, 0.40, 1.00)`
- 弹簧：`interpolatingSpring` Stiffness 128 / Damping 12 / Mass 1 / Velocity 0
  （等价 `springMotion` Response 0.555 / DampingFraction 0.53）
- 设计原则：长距离 ≤350ms、短距离 ≤250ms、更短 ≤150ms；交互 60fps。

#### 1.2.9 2in1 官方口径（重点） **[官方原文]**

OpenHarmony `app.json5` 模块配置：`deviceTypes` 取值
`tablet`、`tv`、`wearable`、`car`、`2in1`、`default`。

> **2in1 原文定义**：“即 PC 设备，主要交互方式以多窗口、多任务及键盘鼠标操作为主，
> 充分发挥设备的生产力属性。”

结论：
- **2in1 是设备类型标识，= PC 档**；不是「平板+PC 二合一硬件」的泛称；
- `tablet` 是平板；手机由 `default`/`phone` 承载；`wearable` 是穿戴；
- 设计标准分档：手机 → 平板 → PC（2in1）→ 穿戴，2in1 采用大屏/窗口化/键鼠标准；
- **2in1 设计要点**：多窗口、多任务、可调窗口；侧边栏/分栏/三栏；键鼠 hover/focus；
  最小窗口约 700vp；内容最大宽度约 1280vp；断点落 lg/xl；12 列；页边距 32vp；
  gutter 16vp。

#### 1.2.10 折叠与平板 **[官方原文/社区整理]**

- 折叠：断点/栅格「一多」适配；展开态 md/lg；折痕 ±20vp 避让；分栏/列表-详情；
  状态连续；**不要求为姿态单独写规范**。
- 平板：`tablet` 设备类型；md/lg；侧边 Tab、分栏、双栏父子同屏；页边距 24vp、
  gutter 12vp。
- 穿戴：`wearable`；15fp 正文锚点；单列、少层级；纯黑背景优先（OLED，社区）。

---

### 1.3 Fluent 2 + Windows app design

#### 1.3.1 设计原则 **[官方原文]**

**Windows 11**：Effortless（快、直观）、Calm（柔和、去 clutter）、
Personal（适应个体）、Familiar（熟悉感、无学习曲线）、Complete + Coherent
（跨平台一致的 Windows 体验）。

**Windows 动效**：Connected、Consistent、Responsive、Delightful、Resourceful。

**平台立场（重要）**：Fluent 2 是**跨平台**设计系统（Web/iOS/Android/Windows），
但 **Windows app design + WinUI 是 Windows 专用**；各平台用原生字体 ramp
（Windows Segoe UI Variable / Apple SF Pro / Android Roboto）。

#### 1.3.2 字号阶

**Fluent 2 共享 ramp** **[官方原文]**：

| 档 | 字号/行高 (px) | 字重 |
|---|---:|---|
| Caption 2 | 10 / 14 | Regular |
| Caption 1 | 12 / 16 | Regular |
| Body 1 | 14 / 20 | Regular |
| Body 2 | 16 / 22 | Regular |
| Subtitle 2 | 16 / 22 | Semibold |
| Subtitle 1 | 20 / 26 | Semibold |
| Title 3 | 24 / 32 | Semibold |
| Title 2 | 28 / 36 | Semibold |
| Title 1 | 32 / 40 | Semibold |
| Large Title | 40 / 52 | Semibold |
| Display | 68 / 92 | Semibold |

**Windows 11 官方 ramp** **[官方原文]**：

| 档 | 字号/行高 (px) | 字重 |
|---|---:|---|
| Caption | 12 / 16 | Regular |
| Body | 14 / 20 | Regular |
| Body Strong | 14 / 20 | Semibold |
| Body Large | 18 / 24 | Regular |
| Subtitle | 20 / 28 | Semibold |
| Title | 28 / 36 | Semibold |
| Title Large | 40 / 52 | Semibold |
| Display | 68 / 92 | Semibold |

- Windows 最小字号：14px Semibold / 12px Regular。
- 字体 Segoe UI Variable（optical size 8–36pt 自动；Thin 100–Bold 700）。
- 不用 Bold/Italic 作 ramp 成员；强调用 Semibold。
- 每行 50–60 字母；避免 <20 或 >60 字符/行。

**Fluent 2 各平台 ramp（摘录）** **[官方原文]**：

| 平台 | Display | Large Title | Body |
|---|---:|---:|---:|
| Windows | 68/92 | 40/52 | 14/20 |
| macOS | 30/40 | 26/32 | 13/16 |
| iOS | 60/70 | 34/41 | 17/22 |
| Android | 60/72 | 34/44 | 16/24 |

#### 1.3.3 圆角 **[官方 token/官方原文]**

| 来源 | 值 |
|---|---|
| Fluent 2 global tokens | `0 / 2 / 4 / 6 / 8 / 12 / 16 / 24 / 32 / 40 / 10000(circular)` |
| Windows 11 geometry | 顶层窗口/Flyout/Dialog **8px**；页内控件/列表背板 **4px**；直边相交 **0**；ToolTip **4px**；Snap/Maximize **0** |
| WinUI 资源 | `ControlCornerRadius = 4px`；`OverlayCornerRadius = 8px` |

#### 1.3.4 间距 **[官方原文/官方 token]**

- 基础单位 **4px**（epx）网格；文本不受限。
- spacing tokens：0, 2, 4, 6, 8, 10, 12, 16, 20, 24, 32。
- 按钮之间 8epx；按钮与 Flyout 8epx；控件与标题 8epx；控件与标签 12epx；
  两个内容区 12epx；表面与边缘文字 16epx；Expander 子控件缩进 48epx。
- 栅格 12 列 / gutter 24（Fluent 2 常用） **[社区整理]**。

#### 1.3.5 触控 **[官方原文]**

- Windows 通用触控目标：**7.5mm 见方 ≈ 40×40px @135PPI、1.0x 缩放**。
- 触控优化默认密度；桌面键鼠可用 compact density（只降高度/padding，不改最小触控目标）。
- WinUI 只有两档密度：**default / compact**。

#### 1.3.6 断点 **[官方原文]**

| 尺寸类 | 断点 (px) | 典型设备 |
|---|---|---|
| Small | < 640 | TV、窄窗口 |
| Medium | 641–1007 | 平板 |
| Large | ≥ 1008 | PC、笔记本、Surface Hub |

- 设计对象是**窗口可用空间**，不是物理屏幕。
- 所有尺寸/边距/位置用 **4 的倍数**；缩放平台 100%–400%。
- NavigationView：`CompactModeThresholdWidth` 641px；`CompactPaneLength` 48 DIP。
- **官方只有 3 档**，没有 xlarge。

#### 1.3.7 标题栏 **[官方原文]**

| 项 | 值 |
|---|---:|
| 标准标题栏 | **32px** |
| 带搜索框/头像 | **48px** |
| 窗口图标 | 16×16px，距边界 16px |
| 标题距图标/返回 | 16px |
| 返回按钮 | 16×16px，距边界 16px |
| 图标上下留白（32px 高） | 8px |
| 标题文字 | Caption 样式 |

#### 1.3.8 导航 **[官方原文]**

| 结构 | 规则 |
|---|---|
| Frame | 多页面 App 基础导航容器 |
| 左 NavigationView | 顶级页面、导航项 >5、不频繁切换 |
| 顶 NavigationView | 想同时展示所有选项、内容空间优先 |
| TabView | 可动态开关/重排、大量标签、跨窗口移动 |
| BreadcrumbBar | 层级深、需显示路径 |
| List/Details | 频繁在子项间切换、需列表级操作 + 详情 |
| 扁平结构 | 页面可任意顺序访问、彼此独立、<8 页 |
| 层级结构 | 需特定顺序、明确父子、>7 页 |
| 返回行为 | 跨 peer group 入历史；临时 UI 不入历史；枚举项不入历史 |

#### 1.3.9 动效

**Windows 官方** **[官方原文]**：

| 目的 | 缓动 | 时长 |
|---|---|---:|
| Direct Entrance | `cubic-bezier(0,0,0,1)` | 167/250/333ms |
| Existing Elements | `cubic-bezier(0.55,0.55,0,1)` | 167/250/333ms |
| Direct Exit | `cubic-bezier(0,0,0,1)` | 167ms（配合 fade out） |
| Gentle Exit | `cubic-bezier(1,0,1,1)` | 167ms |
| Bare Minimum | Linear | 83ms |
| Strong Entrance | `cubic-bezier(0.85,0,0,1)` 等 | 167–333ms |

**Fluent 2 token** **[官方 token]**：
Short 50/100/150/200；Medium 250/300/350/400；Long 450/500/550/600；
Extra Long 700/800/900/1000。Emphasized `cubic-bezier(0.2,0,0,1)`；
Emphasized Accelerate `cubic-bezier(0.3,0,0.8,0.15)`；
Emphasized Decelerate `cubic-bezier(0.05,0.7,0.1,1)`；
Standard Accelerate `cubic-bezier(0.3,0,1,1)`；
Standard Decelerate `cubic-bezier(0,0,0,1)`。

#### 1.3.10 设备适配

- 桌面/平板/2in1：窗口可缩放；3 档断点；compact density 用于表格/表单/设置。
- 触摸+键鼠+笔：默认 7.5mm；键鼠可 compact；focus 2px stroke。
- 折叠/双屏：**Windows 官方无统一新规范**；按窗口尺寸 + 平板/桌面姿态 + 输入方式处理
  （TwoPaneView 等控件）**[待核实]**。

---

### 1.4 Material Design 3（含 window size classes / foldables）

#### 1.4.1 设计原则

Personal（动态色/品牌表达）、Adaptive（同一 token 体系按窗口尺寸类适配）、
Expressive（情感/层级/形状与动效表达）、Accessible by default（48dp 触控、对比度、
状态层）、Platform-agnostic（token 跨平台；Android 叠加系统窗口类与 Roboto）。

#### 1.4.2 字号阶（官方 token） **[官方 token]**

1rem = 16px：

| 档 | 字号/行高 (px) | 字重 | Tracking (rem) |
|---|---:|---|---:|
| Display Large | 57 / 64 | Regular | -0.015625 |
| Display Medium | 45 / 52 | Regular | 0 |
| Display Small | 36 / 44 | Regular | 0 |
| Headline Large | 32 / 40 | Regular | 0 |
| Headline Medium | 28 / 36 | Regular | 0 |
| Headline Small | 24 / 32 | Regular | 0 |
| Title Large | 22 / 28 | Regular | 0 |
| Title Medium | 16 / 24 | Medium | 0.009375 |
| Title Small | 14 / 20 | Medium | 0.00625 |
| Body Large | 16 / 24 | Regular | 0.03125 |
| Body Medium | 14 / 20 | Regular | 0.015625 |
| Body Small | 12 / 16 | Regular | 0.025 |
| Label Large | 14 / 20 | Medium | 0.00625 |
| Label Medium | 12 / 16 | Medium | 0.03125 |
| Label Small | 11 / 16 | Medium | 0.03125 |

#### 1.4.3 圆角 **[官方 token]**

| Token | 值 |
|---|---:|
| none | 0 |
| extra-small | 4px |
| small | 8px |
| medium | 12px |
| large | 16px |
| extra-large | **28px** |
| full | 9999px |
| large-top | 16 16 0 0 |
| extra-small-top | 4 4 0 0 |
| extra-large-top | 28 28 0 0 |

> Compose 旧示例曾用 `extraLarge = 24.dp`；以官方 token **28px** 为准。

#### 1.4.4 间距/栅格 **[派生]**

| 项 | 值 |
|---|---|
| 基础网格 | 4dp；8dp 节奏 |
| 页边距 | 16dp compact；24dp medium/expanded |
| 栅格 | 4 列 compact / 8 列 medium / 12 列 expanded |
| Gutter | 16dp compact；24dp expanded |
| 内容最大宽度 | 约 1200dp（阅读区约 700dp） |
| 组件视觉高度 | Button 40dp；FAB 56dp；Nav Bar 80dp；Nav Rail 80dp；Drawer 360dp；Top App Bar 64/112dp [官方 token] |

#### 1.4.5 触控 **[官方原文]**

- 每个可交互元素 **至少 48×48dp**；精确输入（鼠标/触控板）可小于 48。
- 组件视觉尺寸可小于 48（Button 40dp、Icon Button 40dp），但热区应扩到 48。

#### 1.4.6 窗口尺寸类 **[官方原文]**

**宽度**：

| 类 | 范围 (dp) |
|---|---|
| Compact | < 600 |
| Medium | 600–839 |
| Expanded | 840–1199 |
| Large | 1200–1599 |
| Extra-large | ≥ 1600 |

**高度**：

| 类 | 范围 (dp) |
|---|---|
| Compact | < 480 |
| Medium | 480–899 |
| Expanded | ≥ 900 |

- 尺寸类由 **App 可用窗口**决定，不是设备类型；不要做 `isTablet` 逻辑。
- 折叠展开/旋转/多任务都会改变尺寸类；宽度 medium + 高度 compact 不适合双栏。
- 设备覆盖：Compact 99.96% 手机竖屏；Medium 93.73% 平板竖屏、多数大折叠内屏竖屏；
  Expanded 97.22% 平板横屏、多数大折叠内屏横屏。

#### 1.4.7 安全区 **[派生]**

Android 状态栏 24dp；导航栏 48dp（三键）/手势条 24dp；Edge-to-edge 推荐用
WindowInsets；刘海/挖孔用 `displayCutout` insets。**M3 本身不规定状态栏高度**。

#### 1.4.8 导航

| 场景 | 范式 |
|---|---|
| Compact | Navigation Bar（3–5 destinations，80dp） |
| Medium | Navigation Rail（80dp 宽） |
| Expanded | Rail / Drawer（360dp）+ 双栏 |
| 列表-详情 | expanded 双栏；compact/medium 单栏 + 返回 |
| Supporting pane | compact 下方/bottom sheet；medium 50/50；expanded 70/30 |
| Feed | 自适应列，`minSize=180dp`；compact 单列 |
| FAB | 56×56dp，corner-large，elevation level3（hover level4） |

#### 1.4.9 动效 **[官方 token]**

Short 50/100/150/200；Medium 250/300/350/400；Long 450/500/550/600；
Extra Long 700/800/900/1000。
Emphasized `cubic-bezier(0.2,0,0,1)`；Emphasized Accelerate
`cubic-bezier(0.3,0,0.8,0.15)`；Emphasized Decelerate `cubic-bezier(0.05,0.7,0.1,1)`；
Standard Accelerate `cubic-bezier(0.3,0,1,1)`；Standard Decelerate
`cubic-bezier(0,0,0,1)`；Linear `cubic-bezier(0,0,1,1)`。

#### 1.4.10 折叠 **[官方原文]**

| 项 | 内容 |
|---|---|
| 内屏比例 | 1:1 方形；4:3（竖 3:4）宽屏 |
| 尺寸类 | 1:1 通常 medium 或 expanded；4:3 横屏通常 expanded |
| 折叠状态 | `FLAT`、`HALF_OPENED` |
| 姿态 | 水平折 = tabletop（上下分）；垂直折 = book（左右分） |
| 铰链 | `DisplayFeature` 有尺寸与 `occlusionType`；`FULL` 表示铰链区不渲染 |
| 布局 | 避开拓痕放控件/文字；对话框不盖折痕；关键内容半折叠仍可见 |
| 连续性 | 折叠/展开会停止并重启 Activity；用 `onSaveInstanceState()`/`ViewModel` 保存状态 |
| 多任务 | Android 12+ 大屏默认多窗口；Android 7+ 必须可 resize |

#### 1.4.11 平板/桌面

- medium/expanded 用 rail/双栏；compact 单栏；大屏不应显示更少信息。
- 桌面/Chromebook：large/xlarge；多窗口、键鼠、触控板、笔；
  `NavigationSuiteScaffold` 自动切换 bar/rail。

---

### 1.5 穿戴

#### 1.5.1 watchOS

**设计原则** **[官方镜像]**：小屏腕上近距离（≤1 英尺）；抬腕即看；单屏 1–2 个手势
完成主任务；Always-On 是核心场景；每次 glance <1 分钟；复杂功能/通知使用频率高于
App 本体；层级尽量浅；Digital Crown 是主要纵向导航/检视工具。

**字号阶**：见 §1.1.2 watchOS 表（正文 16pt、最小 12pt、Dynamic Type ≥140%）。
**圆角**：不公布数值档；容器随屏幕圆角，以胶囊/正圆/连续圆角为主 **[官方语义/待核实]**。
**间距**：单列；内容可延伸至屏幕边缘；无固定 page margin **[官方镜像]**。
**触控**：默认 44×44pt；最小 28×28pt **[官方原文]**。
**屏幕/断点**：40/41/42/44/45/46/49mm；无窗口尺寸类；按表壳与 Dynamic Type 适配。
**安全区**：edge-to-edge；无固定 inset；系统处理圆角与表冠区域 **[官方镜像/待核实]**。
**导航**：垂直分页 / Digital Crown；层级浅；每屏 1 个主任务；复杂功能/通知为入口 **[官方镜像]**。
**动效**：布局/外观动画自带固定 easing，不可关闭/自定义；保持短暂；尊重 Reduce Motion；
不要用运动作为唯一信息通道 **[官方镜像]**。
**适配**：40–49mm 多尺寸；字号随表壳变化；Always-On 降亮度/刷新；纯黑背景优先（OLED，社区）。

**屏幕分辨率（px）** **[官方镜像]**：
Ultra 3 49mm 422×514；Series 10/11 42mm 374×446、46mm 416×496；
Ultra 1/2 49mm 410×502；Series 7–9 41mm 352×430、45mm 396×484；
Series 4–6/SE 40mm 324×394、44mm 368×448；Series 1–3 38mm 272×340、42mm 312×390。

#### 1.5.2 Wear OS

**设计原则**：圆屏优先；单列/单任务；glanceable；Tiles 提供不可滚动的快速信息/操作；
Material 3 Expressive；纯黑背景省电；大屏必须展示更多价值 **[官方语义/官方原文]**。

**字号阶（Wear M3 TypeScaleTokens）** **[官方 token]**：

| 档 | 字号/行高 (sp) | 字重 | Tracking |
|---|---:|---|---:|
| Display Large | 40 / 44 | 500 | 0.2 |
| Display Medium | 30 / 34 | 520 | 0.2 |
| Display Small | 24 / 26 | 550 | 0.2 |
| Title Large | 18 / 20 | 500 | 0.2 |
| Title Medium | 16 / 18 | 550 | 0.4 |
| Title Small | 14 / 16 | 550 | 0.4 |
| Body Large | 16 / 18 | 450 | 0.4 |
| Body Medium | 14 / 16 | 450 | 0.4 |
| Body Small | 12 / 14 | 500 | 0.4 |
| Body Extra Small | 10 / 12 | 500 | 0.2 |
| Label Large | 20 / 22 | 500 | 0.4 |
| Label Medium | 15 / 18 | 500 | 0.4 |
| Label Small | 13 / 16 | 500 | 0.4 |
| Arc Large | 18 / 22 | 599 | 0.4–1.6 |
| Arc Medium | 15 / 18 | 599 | 0.6–1.4 |
| Arc Small | 14 / 16 | 560 | 0.6–1.4 |
| Numeral XL–XS | 60/50/40/30/24 | 550–580 | 0 |

- 默认正文 `bodyLarge` 16/18；字体 Brand typeface，宽度 100–110。

**圆角（Wear M3 Shapes）** **[官方 token]**：
Extra Small 4dp / Small 8dp / Medium 18dp / Large 26dp（Card 使用）/
Extra Large 36dp / Full 9999 / None 0。

**间距**：单列；边缘留白用百分比（滚动视图）或百分比+垂直约束（非滚动） **[官方原文]**；
圆屏用 `BoxInsetLayout` 内切安全方形（官方示例外层 15dp、内层 5dp）；
底部弧形避让约 24dp **[社区整理]**；4dp 网格（派生）。

**触控**：最小 48×48dp **[官方原文]**；圆屏边缘目标内缩避免裁切。
**屏幕/断点**：官方只给 quality tiers，不给具体 px **[官方原文]**；常见
Pixel Watch 3 45mm 456×456 / 41mm 408×408；Galaxy Watch 7 44mm 480×480 /
40mm 396×396；模拟器常见 454/384/320。圆屏与方屏都要支持。
**安全区**：圆屏内切安全方形（inset）而非固定 top/bottom；Tiles 有系统固定高度/边距。
**导航**：Tiles（不可滚动、固定高度）；App 垂直滚动列表 / 非滚动页 / Swipe-to-dismiss；
无底部导航栏；用滚动/滑动/表冠；每屏 1 个主任务。
**动效（Wear M3 MotionScheme）** **[官方 token]**：以弹簧为主：
Standard/Effects stiffness 500（fast 1400 / slow 260）、damping 1.0（NoBouncy）；
Expressive stiffness 350（fast 800 / slow 200）、damping 0.75/0.7/0.8。
设计上 ≤200ms、避免持续动画（省电建议，不是 token）**[社区整理]**。

#### 1.5.3 HarmonyOS 穿戴

| 项 | 值 | 置信度 |
|---|---:|---|
| 正文锚点 | 15fp（ArkUI 穿戴 Text 默认） | [官方原文] |
| 字号档 | 12 / 14 / 16 / 18pt | [社区整理] |
| 字体 | HarmonyOS Sans Wearable；Regular/Medium | [社区整理] |
| 圆角 | 跟随圆屏胶囊/正圆；卡片 16 | [派生] |
| 触控 | 40vp 下限 / 48vp 推荐（同手机口径） | [社区整理] |
| 屏幕 | 常见 466×466（Watch 4/5/GT） | [社区整理] |
| 导航 | 单列、少层级、表冠/手势、底部 Tab 2–5 | [官方镜像] |

---

### 1.6 横向对比：统一美学 vs 平台独立标准

| 体系 | 官方立场 | 对本引擎的含义 |
|---|---|---|
| Apple | 统一语言 + 平台自适应；每个平台像原生；折叠用 size class 不写 per-posture | 折叠是「断点扩展」不是「第二套规范」 |
| HarmonyOS | 统一美学 + 一多适配；设备分档（手机/平板/2in1/穿戴） | 2in1=PC 档；穿戴单独档 |
| Fluent 2 | 跨平台设计系统；Windows 标准 Windows 专用 | Windows 独立标准用 Win11 ramp/geometry，不套 Fluent Web ramp |
| Material 3 | 平台无关 token + 自适应布局 | 折叠/平板按 window size class |
| watchOS | Apple 生态内独立穿戴标准 | 穿戴独立，不复用 iOS 字号阶 |
| Wear OS | M3 生态内独立穿戴标准 | 穿戴独立，用 Wear M3 token |

**折叠语义对比**：

| 体系 | 折叠设备 | 官方适配语义 |
|---|---|---|
| Apple iPhone Duo | 书本式内折双屏 | 外屏 compact / 内屏 regular；不按姿态写布局；保留区；Split View；状态连续 |
| Android foldable | 1:1 / 4:3 内屏 | window size class；FLAT/HALF_OPENED；tabletop/book；避开拓痕；状态保存；多窗口 |
| HarmonyOS | 展开落 md/lg | 断点/栅格一多；折痕 ±20vp；分栏；状态连续 |
| Windows | 无统一新规范 | 按窗口尺寸/平板姿态；TwoPaneView 等控件；待核实 |

**2in1 对比**：HarmonyOS `2in1`=PC 设备类型（多窗口/多任务/键鼠/生产力）；
Windows 2in1=PC 硬件形态（按窗口尺寸+姿态+输入方式）；Apple 无 2in1 类型；
Material 无 2in1 类型（按 window size class）。

---

## 2. 页面级规范（逐设备类）

> 页面标准 = 导航骨架 + 内容组织 + 状态表达。下列为**设计产出的页面级检查项**，
> 不是组件清单。每个平台节（§5）必须覆盖本表对应行。

### 2.1 移动（iOS / Android / HarmonyOS Phone）

| 页面类型 | 规范 |
|---|---|
| 首页/信息流 | 单列；首屏 ≤2 个主要动作；滚动位置在导航返回时保持 |
| 列表 | 行高 ≥44/48/40pt（按平台）；≥3 行连排必须有分隔线或分组；行尾控件对齐 |
| 列表-详情 | compact 单栏 push；详情返回保留列表滚动位 |
| 表单 | 标签在输入框上方或行内；错误就地提示；提交按钮全宽或底部固定 |
| 弹窗 | 模态 sheet / dialog；iOS 16–24 圆角、Android 28、Harmony 16–24；遮罩可点关闭（非破坏性） |
| 空态/加载 | 空态=一句说明+一个主操作；加载用骨架屏/进度，不用无限 spinner |
| 错误态 | 可恢复错误给重试；不可恢复给返回/联系支持 |
| 状态连续 | 折叠/展开、旋转、前后台切换不重置表单与滚动位 |

### 2.2 PC（macOS / Windows / HarmonyOS PC）

| 页面类型 | 规范 |
|---|---|
| 主窗口 | 侧边栏 + 内容区（mac 侧栏 200–280pt；Win NavigationView 48/320px；Harmony 240vp） |
| 多窗口 | 核心对象可独立开窗；窗口尺寸/位置记忆 |
| 工具栏 | mac 工具栏 28/38pt；Win 标题栏 32/48px + 命令栏；Harmony 56/112/138vp |
| 列表-详情 | 双/三栏；键盘上下键切换；选中态可辨 |
| 表单 | 标签左对齐或右对齐（Win）；控件高度 22/28/32pt（mac）、32px（Win）、40vp（Harmony） |
| 弹窗 | 模态对话框/Sheet；焦点陷阱；ESC 关闭；回车确认 |
| 空态/加载 | 空态给引导动作；长任务给进度+可取消 |
| 键盘可达 | 所有可交互元素可 Tab 到达；focus ring 2px；快捷键不冲突 |

### 2.3 Web（显式声明才进入）

| 页面类型 | 规范 |
|---|---|
| 落地页/官网 | 顶部导航 + Hero + 内容最大宽度 1200（阅读区 700）；断点 <640/641–1008/1008–1366/>1366 |
| 后台/管理台 | 侧边栏 + 内容区 + 数据表；表格支持排序/筛选/分页 |
| 表单 | 标签在上或行内；错误就地；回车提交 |
| 弹窗 | Dialog/Sheet；焦点陷阱；ESC 关闭 |
| 空态/加载 | 空态给主操作；骨架屏优先 |
| 无障碍 | 键盘可达；focus ring 2px；对比度 4.5:1；语义化标签 |

### 2.4 穿戴（watchOS / Wear OS / HarmonyOS Watch）

| 页面类型 | 规范 |
|---|---|
| 表盘/复杂功能 | 只读；≤3 个信息块；高对比 |
| Tiles/快捷卡 | 不可滚动、固定高度、1 个主操作 |
| 列表 | 单列 4–5 行封顶；每行 ≥44/48pt |
| 主任务页 | 每屏 1 个主任务；1–2 个手势完成；≤200ms 反馈 |
| 通知 | 一句话 + 最多 2 个动作 |
| 空态/加载 | 极简；避免长动画；离线优先 |

### 2.5 折叠（仅在声明后产出）

| 项 | 规范 |
|---|---|
| 折叠态 | 单栏（compact） |
| 展开态 | 双栏/列表-详情（≥600dp/vp/pt） |
| 铰链/折痕 | 控件与文字避让；对话框不盖折痕 |
| 姿态 | tabletop：上半展示/下半操作；book：左右分栏 |
| 连续性 | 折叠/展开不重置状态；滚动位与表单保持 |
| 保留区 | 摄像头/折痕/圆角内切 | 

### 2.6 宽屏 Pad/平板（仅在声明后产出）

| 项 | 规范 |
|---|---|
| 尺寸 | 768–1366pt/dp；断点 regular/medium+ |
| 布局 | 侧边栏 + 内容区；≥840 三栏；分屏 1/2、1/3、2/3 |
| 边距 | 24；内容最大宽度 1200（阅读区 700） |
| 输入 | 触控 + 键盘 + 笔；控件密度按观看距离调整 |
| 状态 | 分屏/旋转不重置 |

---

## 3. 设备类询问决策树（强制）

### 3.1 询问层级

```
Q1 设备类（多选）：[全平台 | Web | 移动 | 穿戴 | PC]

  全平台 = 移动 + PC + 穿戴（不含 web）

  ├─ 含「移动」→ Q2a：是否包含折叠和 pad 类设备？
  │     ├─ 包含折叠 → 产出折叠态/展开态双画板 + 双栏规则
  │     ├─ 包含 pad  → 产出平板断点/分栏规则
  │     └─ 都不含   → 只产出手机断点
  │
  ├─ 选中「全平台」 或（同时选中「移动」和「PC」）
  │     → Q2b：鸿蒙是否遵循 2in1 标准？
  │           ├─ 是 → harmony 手机+pad+PC 共用一套 2in1 标准
  │           └─ 否 → harmony 手机、pad、PC 分别按各自平台标准
  │
  ├─ 仅「PC」→ 不再追问，直接产出 mac / win / harmony_pc 三套独立设计
  ├─ 仅「穿戴」→ 不再追问，产出 watchOS / Wear OS / HarmonyOS Watch 三套独立设计
  └─ 仅「Web」→ 不再追问，按 Web 标准产出
```

### 3.2 设计标准询问（Q3）

| 情况 | 询问 | 默认 |
|---|---|---|
| 移动（含折叠/pad） | 统一美学（apple 基线 + 逐平台交互档案）还是独立标准？ | **统一** |
| PC | 不询问——固定三套独立设计 | — |
| 穿戴 | 不询问——固定三套独立设计 | — |
| Web | 不询问——单套 Web 标准 | — |
| 全平台 | 移动部分问统一/独立；PC/穿戴固定独立 | 移动统一 |

### 3.3 未声明时的主动追问（引擎姿态）

未声明设备类 → 引擎**主动追问**，同时给推荐（推荐只是建议，必须显式回答）：

| 意图信号（中/英） | 推荐设备类 | 依据 |
|---|---|---|
| 手表/表盘/watch/wearable/手环 | 穿戴 | 穿戴语义明确 |
| 折叠/fold/展开屏 | 移动（含折叠） | 折叠语义明确 |
| 平板/pad/tablet/绘图板/iPad | 移动（含 pad） | 平板语义明确 |
| 落地页/官网/landing/marketing/博客 | Web | Web 内容形态 |
| 后台/管理台/dashboard/admin/SaaS | PC（另可含 Web） | 浏览器+桌面形态 |
| 鸿蒙/harmony/HarmonyOS | 移动 + PC | 鸿蒙生态语义 |
| 桌面/desktop/客户端/IDE/工具 | PC | 桌面客户端形态 |
| 移动 App/APP/手机应用/安卓/iOS/小程序 | 移动 | 移动双端 |
| 其余（无信号） | 移动 | 原型设计最常见起点 |

### 3.4 信封字段（下一阶段实现）

```json
{
  "ok": false,
  "error": "platform_class_ask",
  "question": "该设计应适配哪些设备类？",
  "options": ["all", "web", "mobile", "wear", "pc"],
  "multi_select": true,
  "recommended": ["mobile"],
  "reason": "意图未命中特定设备类信号，原型设计默认移动",
  "next": "platform_class=<csv>&include_fold_pad=<none|fold|pad|both>&harmony_2in1=<true|false>&standard=<unified|independent>"
}
```

追问顺序固定：**设备类 →（移动时）折叠/pad →（全平台或移动+PC 时）鸿蒙 2in1 → 设计标准 → 输出文档**。

---

## 4. 平台矩阵与默认规则

### 4.1 平台档案（12 个）

| key | 平台 | 设备类 | 独立美学族 | 触控闸（默认/最小） | 正文锚点 |
|---|---|---|---:|---:|---:|
| `ios` | iPhone | 移动 | apple | 44 / 28 pt | 17pt |
| `android` | Android 手机 | 移动 | material | 48 / 48 dp | 14px |
| `harmony_phone` | HarmonyOS 手机 | 移动 | harmony | 48 / 40 vp | 16fp |
| `mac` | macOS | PC | apple | 28 / 20 pt | 13pt |
| `win` | Windows 11 | PC | fluent | 40（7.5mm）/ 32 px | 14px |
| `harmony_pc` | HarmonyOS PC（2in1） | PC | harmony | 48 / 40 vp | 16fp |
| `web` | Web 浏览器 | Web | apple | 44 / 44 px | 16px |
| `watch_apple` | Apple Watch | 穿戴 | apple | 44 / 28 pt | 16pt |
| `watch_android` | Wear OS | 穿戴 | material | 48 / 48 dp | 16sp |
| `harmony_watch` | HarmonyOS Watch | 穿戴 | harmony | 48 / 40 vp | 15fp |
| `foldable` | 折叠屏 | 移动（声明后） | 随宿主 | 44 / 28–48 | 16–17pt |
| `tablet` | 平板/宽屏 Pad | 移动（声明后） | apple | 44 / 28 pt | 17pt |

> 完整字号阶/圆角/栅格/断点/安全区/导航/动效逐平台数值见
> `docs/platform-profiles.json`（机器可读，逐值带 confidence 字段）。

### 4.2 美学族解析规则

```
aesthetic(platform, independent) =
    independent ? platform.independent_aesthetic : "apple"
```

| 平台 | 未声明独立（默认） | 声明独立 |
|---|---|---|
| ios / mac / web / watch_apple / foldable / tablet | apple | apple |
| android | apple | **material** |
| harmony_phone / harmony_pc / harmony_watch | apple | **harmony** |
| win | apple | **fluent** |
| watch_android | apple | **material** |

**交互标准永远按平台档案**（触控闸/字号下限/安全区/导航），与美学无关。

### 4.3 三条硬规则

1. **PC = 三套独立设计**：`mac` / `win` / `harmony_pc` 各自独立字号阶、控件高度、
   圆角、断点、导航；选定 PC 后不再追问，直接产出三套。
2. **移动 = 统一美学 + 逐平台交互档案**：默认 apple 美学；`ios`/`android`/
   `harmony_phone` 各自交互档案（触控/导航/安全区/断点）；强制声明才独立美学。
3. **折叠/pad/穿戴 = 不声明不做独立适配**：折叠与 pad 只有 Q2a 声明才产出独立
   适配（双画板/双栏）；穿戴是独立设备类（Q1 选中即产出三套），但**不并入移动或
   PC 的全平台默认范围之外**——全平台包含穿戴。

### 4.4 全平台组合表

| Q1 选择 | 产出平台 | 追加问题 |
|---|---|---|
| 全平台 | ios/android/harmony_phone + mac/win/harmony_pc + watch_apple/watch_android/harmony_watch | Q2a（移动折叠/pad）+ Q2b（鸿蒙 2in1） |
| Web | web | — |
| 移动 | ios/android/harmony_phone（+foldable/tablet 若 Q2a） | Q2a |
| 穿戴 | watch_apple/watch_android/harmony_watch | — |
| PC | mac/win/harmony_pc | — |
| 移动+PC | 移动三平台 + PC 三平台 | Q2a + Q2b |

### 4.5 鸿蒙 2in1 规则

- **2in1 是 HarmonyOS 的 PC 设备类型**（官方定义：多窗口、多任务、键鼠、生产力）。
- 本引擎的 2in1 问题口径（按需求方定义）：**移动（pad+手机）+ PC 统一**。
  - 回答「是」→ `harmony_phone` / `tablet` / `harmony_pc` 共用一个 2in1 标准
    （窗口化/分栏/键鼠 + 手机交互档案），不再分别产出三套鸿蒙标准；
  - 回答「否」→ 鸿蒙手机、平板、PC 分别按各自档案。
- 只在「全平台」或「同时选中移动+PC」时询问。

---

## 5. 逐平台设计说明模板（文档强制）

生成的设计文档必须包含 `## 平台适配`，且**每个声明平台一节**。缺节 → 拒绝生成。

```markdown
## 平台适配

### iOS（移动 · 统一美学 apple）
- 字号阶：Large Title 34 / Title1 28 / Title2 22 / Body 17 / Caption1 12
- 触控闸：44×44pt（最小 28）
- 圆角：控件 8–10 / 卡片 12–16 / 胶囊 高÷2
- 栅格：4 列 compact / 8 列 regular；页边距 16–20
- 断点：compact <600 / regular ≥600 pt
- 安全区：顶部 59 / 底部 34（运行时读取）
- 导航：Tab Bar（≤5）+ 导航栈
- 动效：系统转场；尊重 Reduce Motion

### Android（移动 · 统一美学 apple，交互 material 档案）
- 字号阶：Display 57 / Headline 32 / Title 22 / Body 14 / Label 14
- 触控闸：48×48dp
- 圆角：0/4/8/12/16/28/9999
- 栅格：4/8/12 列；页边距 16/24；gutter 16/24
- 断点：<600 / 600–839 / 840–1199 / 1200–1599 / ≥1600 dp
- 安全区：顶部 24 / 底部 48（手势 24）
- 导航：Navigation Bar（3–5）+ 系统返回
- 动效：Short/Medium/Long token；emphasized 曲线

### macOS（PC · 独立标准 apple）
- 字号阶：Large Title 26 / Title1 22 / Body 13 / Caption1 10
- 触控/可点：28×28pt（最小 20）
- 圆角：控件 6–8 / 卡片 12–16 / Sheet 16–24
- 栅格：12 列；页边距 20
- 断点：窗口自由缩放；分栏 600/840pt
- 安全区：标题栏 28pt（unified 38）
- 导航：菜单栏 + 侧边栏 + 工具栏 + 多窗口
- 动效：系统转场；尊重 Reduce Motion

### Windows 11（PC · 独立标准 fluent）
- 字号阶：Display 68 / Title 28 / Subtitle 20 / Body 14 / Caption 12
- 触控：40×40px（7.5mm）；键鼠 compact 密度
- 圆角：控件 4 / 浮层 8 / 窗口 8
- 栅格：12 列；4px 网格；页边距 24
- 断点：<640 / 641–1007 / ≥1008 px
- 安全区：标题栏 32px（带搜索 48）
- 导航：NavigationView 左栏 + 命令栏 + 多窗口
- 动效：167/250/333ms；标准曲线

### HarmonyOS PC（PC · 独立标准 harmony）
- 字号阶：Display 48 / Title 36 / Body 16 / Caption 12
- 触控：40vp（推荐 48）
- 圆角：8/16/24vp；Button 20/14vp
- 栅格：12 列；8vp 网格；页边距 32；gutter 16
- 断点：sm 320–599 / md 600–839 / lg ≥840 vp
- 安全区：顶部 32 / 底部 0（运行时读取）
- 导航：侧边栏 + 分栏 + 多窗口
- 动效：100–350ms；标准/减速曲线

（穿戴/折叠/平板/Web 同构，逐平台一节）
```

**模板检查项**（每节必须齐全）：字号阶 / 触控闸 / 圆角 / 栅格 / 断点 / 安全区 /
导航 / 动效。缺一项判文档不完整。

---

## 6. 引擎接入契约（下一阶段，本轮不实现）

### 6.1 输入参数（CLI / MCP / 会话面）

```
generate-doc <意图> doc=<b64> [as <name>]
  platform_class=<all|web|mobile|wear|pc>[,<...>]
  include_fold_pad=<none|fold|pad|both>
  harmony_2in1=<true|false>
  standard=<unified|independent|[platform:independent,...]>

platform-variants <source_ab> platform_class=… [include_fold_pad=…]
  [harmony_2in1=…] [standard=…]   # 同族平台变体（三套画布 + [平台] 标签）
layout-audit [ab]                  # 递归布局审计 JSON
```

### 6.2 追问信封

| error | 触发 | 载荷 |
|---|---|---|
| `platform_class_ask` | 未传 `platform_class` | options/recommended/reason/next |
| `fold_pad_ask` | 含移动、未传 `include_fold_pad` | options=[none,fold,pad,both]/recommended |
| `harmony_2in1_ask` | 全平台或移动+PC、未传 `harmony_2in1` | question/recommended/note |
| `standard_ask` | 移动已声明、未传 `standard` | options=[unified,independent]/recommended |
| `design_doc_platform_gaps` | 文档缺逐平台节 | gaps 数组 |

### 6.3 平台与布局遵从维度（design_compliance 第 5/6 项）

已于 0.3 引擎层落地（`core/platform.mbt` + `core/layout_audit.mbt`）：

- 触控闸：可交互组件 Fixed 尺寸 < 平台 `touch_min` → 违规；
- 字号下限：正文节点字号 < 平台 `text_floor` → 违规（caption/footnote 例外）；
- 安全区：整宽 `app_bar` 落在顶部安全区 → 违规；
- 导航一致性：带 `[平台]` 标签的画板，声明 Tab Bar 的平台必须存在
  `tab_bar`/`bottom_nav`，声明侧边栏的必须有侧栏容器；
- **递归布局（第 6 项）**：`core/layout_audit.mbt` 对每块画板深度遍历，
  hard 问题（文本溢出、图文部分相交/贴合 <2px、关键节点部分重叠、子节点越界）
  并入 `design_compliance` 违规；soft 问题（错位、边缘 <8px、空壳、
  图文完全覆盖）在 `layout-audit` 完整清单里。

`generate_from_doc` 生成后自动跑递归审计；有 hard 问题返回
`layout_audit_failed`（生成物随信封带回，Agent 可修）。CLI 另有
`layout-audit [ab]`；无头截图回归见 `scripts/visual-audit.mjs`（CI 强制跑
login-demo 的逐板截图 + DOM 几何审计）。

### 6.4 复用与边界

- **复用** `core/responsive.mbt` 的 `Breakpoint` / `generate_responsive`，
  不另造变体系统；平台 family → 现有 `mobile/tablet/desktop` 断点映射；
- **复用** `core/theme.mbt` 13 套主题；`material`/`fluent` 无主题预设时，
  美学族只作判据元数据，不调用 `apply_theme`；
- **复用** `design_spec.mbt` 的 `norms_profile` / `design_spec_touch_min`，
  平台档案作为可覆盖的上层判据；
- 新平台档案从 `docs/platform-profiles.json` 转写，`scripts/check-platform-profiles.mjs`
  逐值校验 docs ↔ `platform-standards` 输出（CI 硬门）；
- 工具数不变：不给 `generate_from_doc` 新增工具，只加可选参数（58 保持）。

### 6.5 实现状态与剩余缺口（2026-12-09）

已落地：

1. `core/platform.mbt` 已按**设备类询问模型**重写（all/web/mobile/wear/pc）；
2. CLI `generate-doc` 已解析 `platform_class=` / `include_fold_pad=` /
   `harmony_2in1=` / `standard=`，ask 信封直出 JSON；
3. MCP `generate_from_doc` 已透传四项参数，ask/layout 失败信封不包 `err_json`；
4. `design_compliance` 已扩到六项（含 platform + layout）；
5. 5 处旧测试已补平台参数，全部 440 测试绿；
6. `design_doc_extract` 已剥离 `## 平台适配` 伞节（平台数值不污染全局 spec）；
7. spec 键别名已统一：`apply_spec_tokens` 同时接受 `text`/`text_primary`、
   `muted`/`text_secondary`、`surfaceVariant`/`surface_variant`（测试锚点
   `design_spec：text_primary/...`）；
8. `platform_spec` 随**项目 JSON** 往返（宿主保存/恢复）；canonical MBT 仍不
   承载（文档自身带逐平台节，平台态是会话/工程元数据）；
9. HarmonyPC 别名已补 `harmonyos pc`；
10. 多平台遵从按画板名 `[平台]` 标签选择档案；无标签回退第一个移动平台；
11. `platform-variants <ab>` 已能同族生成平台变体：正确画布尺寸 +
    `[平台]` 板名 + 几何/字号等比适配 + 逐板布局审计（移动三套、PC 三套、
    穿戴三套）；跨族（手机→PC）不自动克隆；
12. 2in1 已作用于档案选择/美学标签/逐平台节；鸿蒙手机/pad/PC 标 `2in1`。

仍待办：

- **跨族重设计**：手机内容不会自动变成 PC/穿戴设计；`platform-variants`
  只做同族画布适配，跨族由 Agent 按 §5 逐平台节重设计；
- **2in1 窗口化/分栏变体**：当前只有统一标准标签与美学，不自动生成
  多窗口/分栏布局；
- **平台专属内容语义**：变体继承源板文案/结构，平台差异化文案与信息架构
  仍需 Agent 填写；
- **像素基线**：CI 只跑几何审计；本地有基线时做像素回归，规避跨平台字体差异。

---

## 7. Sketch 文件格式互操作（导入 / 修改 / 识别 / 导出）

> **定位**：`.sketch` 是存量 UI 稿最常用的交换格式。本节把「Sketch 资产 →
> MoonViz 唯一事实源 → 按平台标准再设计 → 回写 .sketch」的契约固定下来。
> **Sketch 是适配器，不是第二事实源**；`.mbt.md` 仍是唯一事实源（AGENTS.md）。
>
> **基线**：格式代际 `version: 123`（Sketch 62 代际；官方 fixtures 由 63.1 保存），
> 官方 fixtures 的 `compatibilityVersion` 为 99；`version > 123` 只读尽力解析并告警。
> **运行时不依赖 Sketch.app / sketchtool**，纯 MoonBit 完成解析与生成（见 §7.8.1）。

### 7.0 结论摘要

1. `.sketch` 自 Sketch 43 起是 **ZIP + JSON + 二进制图片**，格式公开、可程序化读写；
2. 官方基线是 **version 123**（fixtures 归档于 2021/2025，只读但稳定），
   新版本向前兼容读取；
3. MoonBit core 已内置 **`archive/zip` + `compress/flate` + `json`**，
   纯 MoonBit、零宿主 import，classic wasm 红线不受影响；
4. 导入落点是 **Project（多板）+ MBT**，不是单 Document；页面→板命名空间；
5. 识别产出四类结果：**平台候选 / 组件语义 / design spec 草案 / 结构流**，
   全部随信封上报，不静默改设计；
6. 导出默认「再生成」，可选「补丁回写」（保留未改图层的未知字段）；
   有损项一律进 `lossy` 数组，空集输出 `[]`。

### 7.1 归档解剖（.sketch = ZIP）

`.sketch` 是 ZIP 归档 **[官方原文]**：

| 条目 | 必须 | 作用 | 引擎用法 |
|---|---|---|---|
| `document.json` | 是 | 文档级共享数据；`pages` 引用 | 页面表、共享样式/符号容器 |
| `meta.json` | 是 | `version`/`compatibilityVersion`/`appVersion`/`pagesAndArtboards` | 版本闸、板索引、回写比对 |
| `user.json` | 是 | 当前页、视口、面板宽度等用户态 | 忽略；回写模式原字节保留 |
| `pages/<uuid>.json` | 是（≥1） | 每页一棵图层树 | 画板/图层/流的主输入 |
| `images/<hash>.<ext>` | 否 | 位图资源，原尺度 | 解包到项目资产；`Image.text` 存相对路径 |
| `previews/preview.png` | 否 | 最后编辑页预览 | 忽略；导出可不写（Sketch 可重生成，**[派生]** 待实测） |
| `fonts/` | 否 | 嵌入字体 | v1 忽略，`sketch_font_embedded` 上报 |

**引用约定** **[官方镜像]**：

- 对象 ID：`do_objectID` = 大写 UUID；符号另有 `symbolID`（与对象 ID 不同）；
- 页面引用：`MSJSONFileReference { _ref_class: "MSImmutablePage", _ref: "pages/<uuid>" }`；
- 图片引用：`_ref_class: "MSImageData", _ref: "images/<sha1>.png"`（扩展名随资源）；
- 形状点：`points[].point/curveFrom/curveTo` 是 **frame 归一化 0..1**，不是画布坐标
  **[官方原文]**——改 frame 不必改点。

**版本字段** **[官方原文]**：

- `version`：格式代际，只在格式变化时递增（123 = Sketch 62 代际；fixtures 由 63.1 保存）；
- `compatibilityVersion`：当前 Sketch 可打开的最低代际（fixtures 为 99）；
- `appVersion` / `build`：保存它的应用版本，**不是**格式判据。
- 读到 `version > 123`：默认只读尽力解析 + `sketch_version_newer` 警告，不静默降级；
  `strict_version=true` 时直接拒读。回写时保留 `meta.json` 的未知字段。

### 7.2 图层模型与双向映射

#### 7.2.1 图层类映射 **[官方镜像 + 派生]**

| Sketch `_class` | MoonViz 落点 | 保真度 | 说明 |
|---|---|---|---|
| `page` | 画板命名空间 | 结构 | 页面不是图层；板名 `<Page>/<Artboard>` |
| `artboard` | `ArtboardMeta`（一板一 `Document`） | 高 | frame→宽高；背景色→板底；`isFlowHome`→入口板 |
| `group` | `Group` | 高 | `layers` 递归；智能布局见 7.2.6 |
| `rectangle` / `oval` / `polygon` / `star` | `Rect` | 中 | 矩形+圆角精确；多边形/星形取外接框 |
| `shapeGroup` / `shapePath` | `Rect` | 中 | 自由路径/布尔运算降级外接框 + 上报 |
| `text` | `Text` | 高 | 见 7.2.3 |
| `bitmap` | `Image` | 中 | 解包位图；`Image.text` = 项目内相对路径 |
| `symbolMaster` | `ComponentDef` / 私有组件 | 中 | 名称+结构识别；未命中目录时保留私有组件 |
| `symbolInstance` | 组件实例节点 | 中 | `symbolID`→组件；`overrideValues` 应用文本/可见性 |
| `slice` | 画板导出预设 | 低 | 记录 `exportOptions`；不生成节点 |
| `hotspot` | 热区（不可见 Rect） | 低 | 原型点击区；有 `flow` 时优先按 flow 处理 |
| `MSImmutableFreeformGroupLayout` | 绝对定位 | 高 | 默认 |
| `MSImmutableStackGroupLayout`（Smart Layout） | `StackLayout`（v2）/ 绝对定位（v1） | 低→中 | v1 摊平并上报 |

#### 7.2.2 样式映射

Sketch `style` → `NodeStyle`：

| Sketch 字段 | MoonViz | 规则 / 损失 |
|---|---|---|
| `fills[0]`（`fillType=0`，`isEnabled`） | `fill` | RGBA 0..1 → `#RRGGBB`；`color.alpha × contextSettings.opacity` 合入 `opacity` |
| 多填充 / `fillType=1`（Gradient）/ `=4`（Pattern） | 仅首色 | `sketch_gradient` 上报 |
| `borders[0]` | `stroke` + `stroke_width` | `thickness`→宽度；`dashPattern`→`stroke_dash`（dashed/dotted 粗映射） |
| `border.position`（0 Center / 1 Inside / 2 Outside） | — | 无对应，丢弃并上报 |
| `shadows[0]` | `shadow` = `e1/e2/e3` | 按 blur/offset 分档（派生）；原始参数不保留 |
| `innerShadows` | — | 无对应，上报 |
| `blur.isEnabled/radius` | `blur` | 直传 |
| `contextSettings.opacity` | `opacity` | 0..1 |
| `contextSettings.blendMode` | `blend` | 仅 0 Normal / 2 Multiply / 5 Screen / 7 Overlay 可映射，其余 normal + 上报 |
| `rotation` | `rotate` | 数值直传；方向以 fixture 实测校准（§7.8.5） |
| `isVisible=false` | `visible=false` | 保留节点，不渲染 |
| `windingRule` / `booleanOperation` / `clippingMask` | — | 无对应，上报 |

颜色统一走 `#RRGGBB`；带 alpha 的颜色把 alpha 合入节点 `opacity`，不写 8 位 hex
（norms 与 spec 只认 `#RRGGBB`）。Sketch `blendMode` 枚举 0–17，MoonViz 仅四档，
其余按 normal 处理并上报。

#### 7.2.3 文本映射

| Sketch | MoonViz | 规则 |
|---|---|---|
| `attributedString.string` | `text` | 多 run 取首 run，其余 `sketch_text_runs` 上报 |
| `MSAttributedStringFontAttribute.attributes.size` | `font_size` | 直传 |
| 同上的 `name`（如 `Arial-BoldMT`） | `font_weight` | 后缀 Bold/Semibold/Medium/Light → bold/600/500/300；字族丢弃 |
| `MSAttributedStringColorAttribute` | `text_color` | RGBA→hex；alpha 合入节点 opacity |
| `paragraphStyle.alignment` | `text_align` | 枚举 0–3；具体序号以实测样例校准，未识别值降级 left + 上报 |
| `paragraphStyle.maximumLineHeight` / `minimumLineHeight` | `line_height` | 行高 ÷ 字号 → 倍数 |
| `kerning` | `tracking` | em 直传 |
| `textBehaviour` | `width/height` | 0 Flexible→宽 Hug/高 Fixed；1 Fixed→宽 Fixed/高 Hug；2 FixedWidthAndHeight→双 Fixed **[官方镜像枚举]** |
| `lineSpacingBehaviour` | — | 0 None / 1 Legacy / 2 Consistent baseline；仅影响行高取整，上报原文 |
| `style.textStyle.encodedAttributes` | 同上 | 无 `attributedString` 时的兜底 |

#### 7.2.4 坐标、尺寸与约束

- `frame.x/y` 是**父级相对**：artboard 子层相对板、板相对画布 **[官方原文]**。
  MoonViz 节点同样父相对，直接迁移，不写绝对坐标。
- `frame.width/height` → `Fixed`；文本按 `textBehaviour` 转 `Hug/Fixed`。
- `resizingConstraint` 位掩码 → `constraint` 字符串（`lt/ct/rt/stretch/hscale` 组合）。
  v1 **只读不写**：导出统一 `lt`，需要弹性约束的节点上报 `sketch_constraint_lost`
  **[派生]**。
- 栈布局推断（v2）：同组子层等间距/同轴且无重叠 → `StackLayout`；不满足则绝对定位。
  推断失败不影响导入。

#### 7.2.5 符号与原型流

| Sketch | MoonViz | 规则 |
|---|---|---|
| `symbolMaster.symbolID` | 组件 ID | 与 `do_objectID` 分开保存；实例按 `symbolID` 解析 |
| `symbolMaster.name` | 组件名 | 命中 `builtin_components()` 名称/别名 → 内置；否则私有组件 |
| `symbolInstance.overrideValues[]` | 实例覆盖 | 文本覆盖→文本；布尔覆盖→可见性；其余上报 |
| `flow.destinationArtboardID` | `FlowEdge{from,to,trigger}` | 触发统一 `tap:<node>`（v1）；`animationType` 不映射，上报 |
| `artboard.isFlowHome` | 入口板 | 多入口取第一个并上报 |
| `maintainScrollPosition` | — | 无对应，上报 |

#### 7.2.6 有损项清单（必须随信封上报，空集输出 `[]`）

| key | 触发 | v1 处理 |
|---|---|---|
| `sketch_shape_unsupported` | 自由路径/布尔/剪切蒙版 | 外接框 Rect |
| `sketch_gradient` | 渐变/图案/多填充 | 首色实底 |
| `sketch_shadow_params` | 阴影超出 e1–e3 档 | 最近档位 |
| `sketch_text_runs` | 多 run 文本 | 首 run |
| `sketch_smart_layout_flattened` | `MSImmutableStackGroupLayout` | 绝对定位 |
| `sketch_constraint_lost` | `resizingConstraint≠0` | `lt` |
| `sketch_unknown_layer` | 未识别 `_class` | 跳过 + 计数 |
| `sketch_image_missing` | 图片条目缺失/损坏 | 占位 Rect |
| `sketch_font_embedded` | `fonts/` 有内容 | 忽略 |
| `sketch_version_newer` | `meta.version > 123` | 尽力解析 |

### 7.3 导入管道

#### 7.3.1 流程（确定性）

```
detect(ZIP magic PK\x03\x04)
 → open archive（限额）
 → parse meta.json（版本闸）
 → parse document.json（页面/共享样式/符号）
 → 逐页 parse JSON → 递归图层
 → 解包 images/ 到 assets/sketch/<hash>.<ext>
 → 建 Project：ArtboardMeta / FlowEdge / DesignTokens / components
 → 识别（§7.4）：平台 / 组件 / 令牌 / 结构
 → apply_design_spec（spec_source:"sketch"）
 → project_to_mbt（canonical .mbt.md）
 → 双门校验（视觉债按现有 HumanGate/AgentGate）
```

- **页面→板**：每页每 artboard 一块；板名 `<Page>/<Artboard>`；页序与层序决定板序
  （写进 sketch-map，§7.5.3）。
- **多板导入**：一次导入产出**一个 Project**，不是多个文档；共享样式进
  `tokens`/`design_spec`。
- **无 artboard 的页**：整页作为一块「页面画布」导入，`sketch_page_without_artboard` 上报。
- **幂等**：同文件重复导入 → 同 node id 集合、同板序、同 spec（哈希稳定，测试可断言）。

#### 7.3.2 安全限额（派生；不可放宽，除非显式参数）

| 项 | 上限 | 依据 |
|---|---|---|
| 归档字节 | 512 MiB | 派生 |
| 条目数 | 20,000 | 派生 |
| 单条目解压后 | 256 MiB | 派生 |
| 总解压后 | 1 GiB | 派生 |
| 压缩比 | 200:1（超过即拒） | ZIP bomb |
| JSON 嵌套深度 | 128 | `json.parse(max_nesting_depth)` |
| 单图字节 | 64 MiB | 派生 |
| 路径 | 拒绝绝对路径、`..`、盘符、重复名、目录项伪装 | ZIP slip |

- 只读：**绝不执行** Sketch 插件、脚本、`sketchtool`；不解析字体二进制；不跟随外部引用。
- 所有超限错误进 `sketch_limit_exceeded`，信封带 `limit`/`observed`，不 panic。

#### 7.3.3 错误与信封

成功：

```json
{"ok":true,"format":"sketch","version":123,"artboards":3,"nodes":128,
 "components":2,"flows":4,"images":6,
 "lossy":[],"recognized":{"platform":["ios"],"confidence":"high",
 "spec_source":"sketch"},"spec_draft":{},"warnings":[]}
```

失败（`error` 单键 + 可选 `detail`/`missing`，空集一律 `[]`）：

| error | 触发 |
|---|---|
| `sketch_invalid_zip` | 非 ZIP / 中央目录损坏 |
| `sketch_missing_document` | 缺 `document.json`/`meta.json`/`pages` |
| `sketch_json_invalid` | JSON 解析失败（带路径） |
| `sketch_unsupported_version` | `meta.version` 缺失/非整数，或落在支持区间外（`123 < version ≤ 200` 走 `sketch_version_newer` 警告，不拒读） |
| `sketch_limit_exceeded` | 任一限额 |
| `sketch_path_traversal` | 非法条目路径 |
| `sketch_empty_document` | 无页面或无图层 |

#### 7.3.4 确定性 ID

- node id = `sk_` + `do_objectID` 去连字符的前 12 位小写；冲突追加 `_2`、`_3`。
- 无 `do_objectID` 的生成节点按「页序/层序」派生 `sk_p<page>_l<index>`。
- 组件 id = `symbol_` + `symbolID` 前 12 位；与内置组件重名时加 `_user` 后缀。
- id 一旦导入即写进 canonical MBT；后续导出按 sketch-map 反查原 `do_objectID`。

### 7.4 识别（语义还原）

#### 7.4.1 平台识别 **[派生]**

按 artboard 尺寸（pt/dp/vp 同数）与名称双通道打分：

| 尺寸（宽×高） | 候选 | 备注 |
|---|---|---|
| 390×844 / 393×852 / 402×874 / 430×932 / 440×956 | `ios` | iPhone 16e/16/16 Pro/16 Plus/Pro Max |
| 320×568 | `ios`（SE） | 小屏基线 |
| 360×800 / 412×915 | `android` / `harmony_phone` | 二义，看名称/状态栏 |
| 360×780 | `harmony_phone` | 鸿蒙常见 |
| 768×1024 / 820×1180 / 834×1194 / 1024×1366 | `tablet`（iPad） | 未声明折叠/pad 时不独立适配 |
| 1440×900 / 1512×982 / 1728×1117 | `mac` | Mac 窗口/全屏 |
| 1280×800 / 1366×768 / 1920×1080 | `win` | Windows 窗口 |
| 1280×800 且名称含 Harmony/鸿蒙 | `harmony_pc` | 2in1 |
| 396×484 / 416×496 / 466×466 | `watch_*` | 圆屏再分 watchOS/Wear/Harmony |
| 884×1104 / 673×841 / 626×890 | `foldable` | 展开内屏；需 `include_fold_pad` 声明 |

- 名称关键词优先：`iPhone/iOS`、`Android`、`Harmony/鸿蒙`、`iPad/Tablet/Pad`、
  `Mac/Desktop`、`Win`、`Watch`、`Fold`。
- 置信度：尺寸唯一命中 + 名称一致 = high；尺寸二义或名称冲突 = low。
- **不静默定平台**：high 且用户未声明 → 仍按 §3 追问但给 `recommended`；
  low → `platform_class_ask` 必答。
- 一文件多设备类（如 iPhone + Watch）→ 分别聚合，按 §4.4 组合表进询问树。

#### 7.4.2 组件识别 **[派生]**

| 证据 | 判据 | 目标 |
|---|---|---|
| `symbolMaster` 名称 | 与 `builtin_components()` 名称/别名精确或包含匹配 | 对应组件 |
| 文本 + 圆角矩形 + 高 ≥ 触控闸 | 文本居中、单行、宽度 Hug | `button` |
| 输入框底 + 占位文本 | 高 ≥ 40、有边框/底、文本灰 | `text_input` |
| 卡片容器 | 圆角 ≥ 8、有阴影/描边、含标题+正文 | `card` |
| 底部 2–5 等分 | 宽度均分、贴底、图标+文字 | `tab_bar` |
| 顶部整宽条 | 高 44–56、含返回/标题 | `app_bar` |
| ≥3 行同构 + 分隔线 | 行高一致、左图标右文字 | `list_item` |
| 未命中 | — | 保留原结构 + `sketch_component_unmatched`（数组，空集 `[]`） |

- **不内置领域样例数据**（AGENTS 红线）：识别只给组件类型与结构，不填商品/消息/
  联系人内容。
- 组件识别置信度写入 `recognized.components[]`，低于阈值的只报不换。

#### 7.4.3 设计令牌 / spec 识别

- **颜色**：统计启用实色填充/描边/文本色，按面积加权聚类；主色→`primary`，
  画布→`background`，卡面→`surface`，正文→`text_primary`，次要→`text_secondary`，
  错误→`error`，其余进扩展键。
- **字号阶**：按 `(size, weight)` 聚类，频次 ≥2 的档位进 `typography`；
  正文锚点 = 面积最大的文本档。
- **圆角/间距**：圆角聚类进 `radius`；同组子层 gap 众数进 `spacing`。
- **阴影**：映射到 e1/e2/e3 后写 `elevation` 提示，不写原始参数。
- 输出 `design_spec` 草案（`v:1`，`source:"sketch"`），键名遵循 spec 契约：
  `primary/secondary/info/warning/error/success/background/surface/surface_variant/
  text_primary/text_secondary`（与 `design_doc_extract` 同口径；`text`/`muted`/`danger`
  别名在 §6.5 #7 统一前先归一化）。
- spec 与平台档案冲突（如正文 < 平台 `text_floor`）→ 不改 spec，进
  `design_compliance` 平台维与 `spec_violations`。

#### 7.4.4 结构与流程识别

- 板序、入口板（`isFlowHome`）、`flow.destinationArtboardID` → `FlowEdge`；
- 导航范式：底部 tab / 侧栏 / 顶栏 → `nav` 提示，供 §5 文档生成；
- 非入口板无出边 flow 且无返回类节点 → 按 norms `norm_back_issues` 判卡死页；
- 列表行 ≥3 连排无分隔 → 按 norms 第 3 条提示，不自动插节点（识别阶段只报）。

#### 7.4.5 状态与交互识别

- 同名组件多实例 + 文本/可见性差异 → 候选 `ComponentStateDef`（default/pressed/
  disabled），置信度 low；
- 图层名含 `pressed/disabled/hover/active` → 直接映射状态；
- Sketch 不编码手势/长按/滚动终点：识别不到就报 `sketch_interaction_gaps`，
  由 Agent 按 §3/§5 补，不臆造。

### 7.5 修改与回写

#### 7.5.1 单事实源原则

- 导入后 **Sketch 文件不再是事实源**；所有修改走 MoonViz 的 ops / patch / MBT /
  画布，经双门。
- 引擎**不原地修改** `.sketch`；导出是新文件（可覆盖同名，但写前校验 sha256）。
- sketch-map 是**派生的回写提示**，缺失/过期不阻塞导入导出，也不进 canonical MBT。

#### 7.5.2 两种导出语义

| 模式 | 输入 | 保真 | 适用 |
|---|---|---|---|
| **再生成**（默认） | 当前 Project | 仅 §7.2 可映射项 | 设计已重构、跨平台重排 |
| **补丁回写**（可选） | 原 `.sketch` + sketch-map + 当前 Project | 未改图层逐字节保留；改动层覆盖已知字段 | 原稿小改、保留未支持特性 |

- 补丁回写判定：node id 在 map 中且 `content_hash` 未变 → 原 JSON 原样写回；
  变了 → 用当前节点重建该层；新增 → 追加；删除 → 移除。
- 未知字段（`userInfo`、第三方插件数据、未来字段）在「原样写回」分支保留；
  重建分支丢弃并上报 `sketch_unknown_field_dropped`。

#### 7.5.3 sketch-map（派生 sidecar）

路径：项目旁 `.moonviz/sketch-map.json`（可 gitignore；不含设计语义）。

```json
{"v":1,"source":{"file":"in.sketch","sha256":"…","format_version":123},
 "pages":[{"id":"p1","name":"Page 1","index":0}],
 "nodes":{"sk_1a2b3c4d5e6f":{"object_id":"1A2B…","class":"text","page":"p1",
 "content_hash":"…"}}}
```

- `content_hash` = 节点几何+样式+文本的稳定哈希（FNV-1a 64），用于判定「未改」；
- 上限 4 MiB；超限只保留 object_id 映射并 `sketch_map_truncated`；
- 导出后更新 sha256，允许连续多轮回写。

#### 7.5.4 可回写 / 不可回写

| 可回写（高保真） | 可回写（降级） | 不可回写 |
|---|---|---|
| 位置/尺寸/层级/顺序 | 阴影参数（档位化） | 自由路径/布尔/蒙版 |
| 文本内容/字号/字重/颜色/对齐 | 渐变（首色） | Smart Layout 精确约束 |
| 实底填充/描边/圆角/透明度 | 符号覆盖（文本/可见性） | 多 run 富文本 |
| 显隐/旋转/模糊 | 约束（统一 lt） | 原型动画类型 |
| 新增/删除节点、板、flow | 组件识别替换 | 插件/第三方 userInfo（重建分支） |

### 7.6 导出（.sketch 生成）

#### 7.6.1 归档生成 **[官方镜像 + 派生]**

- 目标 `version: 123`、`compatibilityVersion: 99`；`app: "com.bohemiancoding.sketch3"`、
  `variant: "NONAPPSTORE"`、`appVersion/build` 写基线值（不冒充当前 Sketch）。
- 必写条目：`document.json` / `meta.json` / `user.json` / `pages/<uuid>.json` /
  `images/*`（有图时）。
- `meta.pagesAndArtboards` 必须含每页每板 id/name；`document.pages` 引用与文件名一致。
- `meta.fonts` 写实际用到的字族/字重（v1 用通用名）。
- ZIP：`moonbitlang/core/archive/zip` 的 `Archive::add` + `write`，
  `Compression::Deflate` 或 `Store`；条目序固定（document→meta→user→pages 按板序→
  images 按 hash 序）保证字节稳定。
- 预览图：v1 不写；Sketch 打开后自行生成（**[派生]**，以实测为准）。

#### 7.6.2 图层发射

| MoonViz | Sketch `_class` | 关键字段 |
|---|---|---|
| `ArtboardMeta` | `artboard` | frame、hasBackgroundColor/backgroundColor、isFlowHome、layers |
| `Frame`（非板根） | `group` | frame、layers、hasClickThrough=false |
| `Group` | `group` | 同上 |
| `Rect` | `rectangle`（或 `shapeGroup`+`rectangle`） | frame、fixedRadius、style |
| `Text` | `text` | attributedString + style.textStyle + textBehaviour |
| `Image` | `bitmap` | image ref、fillReplacesImage=false |
| 组件实例 | `symbolInstance`（内置组件）或 group（无 master） | symbolID/overrideValues |
| `FlowEdge` | 源节点 `flow` | destinationArtboardID、animationType=0 |

- 栈布局：v1 先按求解后的绝对 frame 发射（自由布局），v2 发
  `MSImmutableStackGroupLayout`；不把 MoonViz 内部 id 写进 Sketch。
- 文本：`attributedString.attributes` 至少 1 个 run；`style.textStyle.
  encodedAttributes` 与 run 属性一致。
- 样式：实色→`fillType=0`；描边→`borders[0]`；阴影 e1/e2/e3→固定参数表
  （与 norms 的组件层默认阴影一致）；opacity→contextSettings。
- 图片：`Image.text` 读项目相对路径 → 字节写 `images/<hash>.<ext>` → `_ref`
  同路径；缺失则占位 + `sketch_image_missing`。

#### 7.6.3 导出预设

- 板级 `exportOptions.exportFormats` 支持 `png/jpg/svg/pdf/webp/tiff/eps`
  （Sketch 原生枚举 **[官方镜像]**）；MoonViz 只写预设，不负责用 Sketch 渲染。
- 引擎自身资产导出仍走既有 `export_svg` / `export_html` / `export_react`，
  与 `.sketch` 导出互不替代。
- 命名：`<板名>@<scale>x.<ext>` 由 Sketch 生成，引擎只写 scale/format。

#### 7.6.4 保真矩阵

| 能力 | 导入 | 导出 | 回写 |
|---|---|---|---|
| 几何/层级/文本/实色 | ✅ | ✅ | ✅ |
| 圆角/描边/透明度/显隐 | ✅ | ✅ | ✅ |
| 阴影 | 档位化 | 档位参数 | 降级 |
| 渐变/多填充 | 首色 | 首色 | 降级 |
| 自由路径 | 外接框 | Rect | ❌ |
| Smart Layout | 摊平/推断 | v1 摊平 | 降级 |
| 符号 | 组件/覆盖 | 内置组件实例 | 降级 |
| 位图 | 解包 | 打包 | ✅（文件在时） |
| 原型 flow | ✅（tap） | ✅（tap） | ✅ |
| 插件数据 | 保留原文 | 仅回写模式保留 | 部分 |

#### 7.6.5 校验与测试

- **Schema 校验（开发期）**：官方 `@sketch-hq/sketch-file-format` JSON Schema
  （Node，devDependency，不进运行时）；`scripts/check-sketch.mjs` 对导出文件跑
  schema + 引用完整性（pages/images 存在、id 唯一）。
- **Golden fixtures**：官方 `sketch-hq/sketch-reference-files` v123 的
  empty/text/shapes/symbols/prototypes/images/export-formats 作为只读测试素材
  （固定 commit）。
- **往返测试**：import → export → import，断言板数/节点数/文本/几何/flow 不变；
  有损项集合与首次导入一致。
- **字节稳定**：同 Project 两次导出 sha256 相等（固定条目序、固定 UUID 由
  node id 派生）。
- **限额测试**：zip bomb/路径穿越/超大 JSON 各一条，断言错误码不 panic。
- **Sketch.app 冒烟（可选，人工）**：macOS 上打开导出文件，检查图层树、文本、
  符号、flow；CI 不依赖。

### 7.7 与设备类询问 / 平台标准的关系

- **先识别、后追问**：导入产出 `platform_recommend`，但 §3 询问仍是强制流程——
  用户未声明设备类时不给最终设计，只给推荐与草案。
- **导入稿跨类**：一文件含手机+手表 → 按 §4.4 组合表拆板聚合；折叠/pad 未声明 →
  不独立适配，只保留原板尺寸。
- **spec 第一权威**：导入识别出的 palette/字号/圆角进 `design_spec`；平台档案只
  裁断触控闸/字号下限/安全区/导航，不覆盖配色。
- **逐平台文档**：导出前若声明了多平台，`## 平台适配` 每平台一节（§5），板名带
  `[ios]`/`[android]`/`[mac]`/`[win]`/`[harmony_pc]` 后缀作为识别锚。
- **回写不豁免双门**：补丁回写同样走 canonical MBT 与门禁；Sketch 原稿的视觉债
  不会被「原样保留」洗白。

### 7.8 引擎接入契约（下一阶段实现）

#### 7.8.1 代码落点与复用

| 新文件 | 职责 |
|---|---|
| `core/sketch_json.mbt` | Sketch JSON ⇄ `Document`/`Project` 映射、识别、补丁回写 |
| `core/sketch_archive.mbt` | ZIP 读写、限额、图片解包/打包、内容哈希 |
| `decl/sketch.mbt`（可选） | `.sketch` ⇄ canonical MBT 的工程级入口（页面/板命名） |

复用（不另造）：

- `core/project.mbt` 的 `Project/ArtboardMeta/FlowEdge`；
- `core/component.mbt` 的 `ComponentDef/builtin_components/instantiate_component`；
- `core/design_spec.mbt` 的 `apply_design_spec/apply_spec_tokens/norms_profile/
  design_spec_touch_min`；
- `decl/mbt.mbt` 的 `project_to_mbt/load_mbt_project`；
- `core/agent_api.mbt` 的工具字典（新增工具只改这一处，JSON 由 CI 生成）；
- **ZIP/flate 直接复用 MoonBit core**：`moonbitlang/core/archive/zip`
  （`read_all`/`Archive::add`/`write`/`Compression::{Store,Deflate}`）与
  `moonbitlang/core/compress/flate`（`inflate_exact`/`deflate_all`）；
  JSON 用 `moonbitlang/core/json` 的 `parse(max_nesting_depth)`/`stringify`。
  均为纯 MoonBit、零宿主 import，保住 classic wasm 红线（双目标可用性纳入
  实现阶段的构建门验证）。

#### 7.8.2 CLI / MCP / SDK

```
sketch-import <file.sketch> [as <project>] [platform_class=…] [strict_version=true]
sketch-export [project] out=<file.sketch> [mode=regenerate|patch]
sketch-inspect <file.sketch>        # 只识别，不落项目
```

- v1 先落 CLI + SDK（`@sdk.import_sketch/export_sketch`），MCP 后置；
- 若 MCP 同时落：新增 `import_sketch` / `export_sketch` 两工具，**工具数 58→60**，
  按 AGENTS 检查单同步 `README×2`、`site/docs.html`、`site/index.html`、
  `ROADMAP.md`、`SKILL.md`、`core/agent_test.mbt` 目录数量断言；
- 不新增 ops（导入/导出不是文档 op，不入 journal）。

#### 7.8.3 信封与空集合

- 所有数组键（`lossy/warnings/unmatched/gaps`）空集必须 `[]`，不得裸 join/`null`
  （AGENTS 红线）；
- 错误信封单 `error` 键 + 可选 `detail`/`missing`；成功信封带 `ok:true`；
- 与 §3 的 `platform_class_ask` 组合：`sketch-import` 可带 `platform_class=` 跳过
  追问；不带则先返回 `platform_class_ask` + `recognized` 草案（写文件前不落盘）。

#### 7.8.4 计数器与版本基线

- 本次只加文档，不动 `ENGINE_VERSION`/`MOONVIZ_VERSION`/`moon.mod`；
- 引擎实现落地时按发布流程升版本，三处同步，文档/官网/playground 同批
  （AGENTS 元规则）；
- 若 MCP 工具数变化，按 §7.8.2 清单全量清扫计数。

#### 7.8.5 已知缺口（实现阶段待办）

1. 旋转方向 / `resizingConstraint` 位掩码语义需用 Sketch 实测样例校准；
2. `paragraphStyle.alignment` 枚举序号需双样例复核（v1 容错降级）；
3. 渐变/多填充/图案填充只取首色，尚无多 paint 模型；
4. 自由路径/布尔/蒙版无矢量模型，只能外接框；
5. Smart Layout 双向映射（读 `MSImmutableStackGroupLayout` / 写回）未实现；
6. 符号覆盖仅文本/可见性，嵌套覆盖与 swap 未支持；
7. 图片资产依赖项目文件存在，纯 MBT 迁移会丢图（需资产清单）；
8. `meta.version > 123` 的新字段只保留不解释；
9. sketch-map 的 `content_hash` 稳定性依赖节点序列化顺序，需固定；
10. Sketch 原型 `animationType` 与 MoonViz `Transition` 无映射表。

### 7.9 Sketch 来源与置信度

| 来源 | 用途 | 置信度 |
|---|---|---|
| developer.sketch.com/file-format（归档解剖/坐标/版本） | 格式语义 | 官方原文 |
| github.com/sketch-hq/sketch-document（JSON Schema / TS 类型 / `sketch-file`，2025-04 归档） | 字段校验 | 官方镜像 |
| github.com/sketch-hq/sketch-reference-files（v123 fixtures，2021 归档） | 具体序列化/测试素材 | 官方镜像（实测样本） |
| developer.sketch.com/cli（sketchtool：dump/metadata/export，macOS） | 只读/导出对照，运行时不用 | 官方原文 |
| MoonBit core `archive/zip`、`compress/flate`、`json`（本地 mbti） | 纯 MoonBit 能力证据 | 工具链官方 |
| 本节映射表/阈值/限额 | 引擎契约 | 派生 |

---

## 8. 来源与置信度

| 体系 | 主要来源 | 置信度 |
|---|---|---|
| Apple | HIG Markdown 镜像（Typo/Layout/Accessibility/Motion/Design principles/iPhone Duo/watchOS）+ apple.com 规格 | 官方镜像 + 派生数值 |
| HarmonyOS | OpenHarmony 官方仓库（module-configuration-file / GridRow / visual-basis / animation / navigation / Text / Button）+ harmonyos.com | 官方原文/官方 token；字号阶与安全区为派生 |
| Fluent 2 | microsoft/fluentui 官方 token（borderRadius/typographyStyles/fonts/spacings/durations/curves/strokeWidths）+ learn.microsoft.com Windows design | 官方 token + 官方原文 |
| Material 3 | material-components/material-web v0_192 token（typescale/shape/elevation/motion/component）+ developer.android.com（window size classes/foldables/accessibility） | 官方 token + 官方原文 |
| Wear OS | androidx Wear Material3 TypeScaleTokens/Shapes/MotionScheme + developer.android.com/design/ui/wear | 官方 token + 官方原文 |
| 折叠/宽屏 | Apple iPhone Duo 页、Android foldables 文档、Harmony 一多、M3 window size classes 交叉 | 官方语义 + 派生档位 |
| Sketch 格式 | developer.sketch.com/file-format + sketch-hq schema/reference fixtures v123 + MoonBit core zip/flate | 官方原文 / 官方镜像；映射与限额为派生 |

**原始链接清单**（节选，完整见探查记录）：

- Apple HIG 镜像：`raw.githubusercontent.com/realmaitreal/Human-Interface-Guidelines/main/...`
- Harmony：`raw.githubusercontent.com/openharmony/docs/master/zh-cn/design/ux-design/...`
- Fluent：`raw.githubusercontent.com/microsoft/fluentui/master/packages/tokens/src/global/...`
- M3：`raw.githubusercontent.com/material-components/material-web/main/tokens/versions/v0_192/...`
- Wear：`raw.githubusercontent.com/androidx/androidx/androidx-main/wear/compose/compose-material3/src/main/java/androidx/wear/compose/material3/...`

---

## 附录 A：v1 → v2 校正记录

| # | v1 口径 | v2 校正 |
|---|---|---|
| 1 | Fluent 断点 4 档（含 xlarge >1366） | Windows 官方只有 **3 档**：<640 / 641–1007 / ≥1008；xlarge 属 Web 派生，删除 |
| 2 | Windows 触控闸 32×32（触摸 44） | 官方 **7.5mm ≈ 40×40px @135PPI**；compact density 只降控件高度，不改最小触控目标 |
| 3 | macOS 触控闸 28×28（推荐 44） | 官方 **默认 28×28 / 最小 20×20**；44 是 iOS/watchOS 口径 |
| 4 | Apple 安全区写成固定值 | HIG 只要求尊重 safe area；数值标 **派生，运行时读取** |
| 5 | Harmony 字号阶标为官方 | 官方只公开 **正文 16fp / 穿戴 15fp / Button 16fp / 最小 8fp**；完整字号阶标 **派生** |
| 6 | Harmony 触控 40vp 写成硬值 | 官方未给硬值；标 **社区实测下限 40vp / 推荐 48vp** |
| 7 | Wear 字号 Title 20–24 / Body 16 / Caption 12–14 | 改用 **Wear M3 TypeScaleTokens**（Body L 16/18、Title L 18/20、Label L 20/22 等） |
| 8 | Wear 圆角未列；动效写 ≤200ms | 补 **Shapes 4/8/18/26/36**；动效改为 **spring 为主**（stiffness 500/1400/260 等），≤200ms 标省电建议 |
| 9 | 2in1 未定义 | 补 **官方定义：2in1 = PC 设备类型**（多窗口/多任务/键鼠）；引擎口径 = 移动（pad+手机）+ PC 统一 |
| 10 | iPhone Duo 未覆盖 | 新增外屏 compact / 内屏 regular、保留区、不按姿态写布局、Split View、连续性 |
