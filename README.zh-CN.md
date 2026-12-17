# MoonViz — AI 时代的 Agent 驱动原型设计基础引擎
## 下一版本（dev，未发布）

**dev（0.2.1-dev，未发布）——Sketch 互操作 v1 与统一设备类标准，以及 0.2.0 评审后的修复。**

- **统一设备类标准（v3.2）**——按设备能力而非具体平台统一：`wear` / `mobile` /
  `wide`（pad/折叠）/ `pc` / `web`；触控 44/48、指针 24/32、逐类正文/最小
  字号、圆角/断点/动效令牌统一。`mobile+wide+pc` 同时声明自动启用 2in1
  自适应标准（窗口尺寸类 600/840/1200/1600 + 分栏 + 输入切换）。
  `design_compliance` 六项校验（color/type/radius/motion/device/layout），
  含递归布局审计与 §1.11 画板尺寸一致性 hard 底线
  （`artboard_size_inconsistent`）：同设备类/同形态的独立页面画板必须同尺寸。
- **Sketch 互操作（v1）**——`sketch-import-b64` 导入 `.sketch`（v123 基线）
  到会话；`sketch-inspect-b64` 只识别不落项目；`sketch-export-b64` 重新生成
  确定性 ZIP（UUID/条目序稳定）；`sketch-patch-b64` 以原稿为底补丁回写
  （保留未知 JSON 字段，更新/新增/删除映射层）。v1 支持
  artboard/group/text/rect/oval/bitmap（data URL）/tap flow；
  `artboard.isFlowHome` 识别为 `entry_board`（导出可回写原型起点）；同时识别
  `design_spec` 草案（`source:"sketch"`）、`spec_gaps` 缺口数组（缺失键
  不臆造）与只读组件候选。Smart Layout/Flex 的 `groupLayout` 静态映射为
  `Frame`+`StackLayout`（可完整表达时回写 Smart Layout）；symbol 实例按
  跨页 master 索引展开（实例 `scale`、路径感知 override（文本/图片/显隐/
  颜色/文本样式/图层样式/嵌套 swap）、背景色、循环/深度/节点预算守卫），
  定义子树里的嵌套实例保持静态；自由路径（`shapePath` curvePoint / shapeGroup 并集）已按 SVG path 矢量往返，布尔差集/蒙版与约束仍按 `lossy` 上报并后置；fills[]（渐变/图片/多填充/每层 alpha·blend/disabled）已按 paint 栈完整往返。同时提供 MCP `import_sketch`/
  `export_sketch`/`patch_sketch` 与 SDK `@sdk.import_sketch`/`export_sketch`/
  `patch_sketch`。
- **矢量路径规范（v1）**——`NodeStyle.path` 的唯一声明面是
  [`docs/15-vector-standard.md`](docs/15-vector-standard.md)：SVG 子集
  （`M/L/H/V/C/S/Q/T/A/Z`）、严格十进制（`|v|<=1e6`）、canonical `M/L/C/Z`
  4 位小数（裁尾零不改变量级：`0.34` 仍是 `0.34`）、原子 hard write 错误码
  （`path_invalid` / `path_numeric_range` / `path_degenerate` /
  `path_requires_rect` / `path_size_unsupported:hug`，Hug 判定按最终状态、
  与 k=v 顺序无关）、唯一 nonzero 填充，以及 Sketch oval/复合路径映射。
  v1 只在 SVG/HTML/React 承诺矢量几何；PNG/终端/`RenderPlan` 按节点 bbox
  降级（PNG 仍沿用 `corner_radius` 并补 `#C8CDD6` 边——已声明，不是承诺）。
- **0.2.0 评审修复**——
  - Sketch 补丁回写：真正空白的页不再消耗导入画板序号（后续页保持
    `sk_board_<n>` 配对，不再被误判为删除）；新增组内/新增画板上的
    bitmap 字节写入归档（`images/` 条目，命名避开原稿重名）。
  - 响应式断点对齐统一设备基线：tablet 834×1194（`[wide]`）、desktop
    1440×900（`[pc]`），变体显示名打显式设备标签，§1.11 按声明设备类
    分组（834 < 840 否则会被判 mobile）。
  - `generate_from_doc` 按声明 `platform_class` 落画布尺寸与设备标签；
    `generate`/`generate_multi` 新增可选 `width`/`height`/`device_tag`，
    经 `resize_canvas` 强制对齐。
- 测试矩阵：默认目标 706 / `--target native` 736，全绿。

## 0.2.0 新特性

**0.2 是一次大范围升级：设计规范第一权威 + 精致化美学与呼吸感 + 完整的动画系统与交互系统。**

- **视觉语言（Apple HIG / 鸿蒙 / 风格画像一等预设）**——13 套预设：apple/
  apple_dark/harmony/harmony_dark 为官方色板的 WCAG 校准翻译，vivid/
  editorial/playful 三套风格画像（多彩紫玫 / 杂志纸感 / 青橙互补）同权；
  组件 elevation 三档、按钮居中、inverse chrome 从 spec 色相派生。
- **设计规范第一权威（强制遵从）**——palette 基础 7 键 + 扩展键
  （secondary/info/warning/surfaceVariant/*Container），容器色缺席时从
  spec 语义色对背景推导 tint；spec 令牌先于模板实例化；调色板外字面色随
  `spec_violations` 上报；17 模板 vivid spec 遵从零违规入测。
- **动画系统**——动效单一来源：`motion` 令牌进 spec/theme（fast/base/slow/
  tick/stagger/stagger_max），导出不再手写时长/贝塞尔；入场级联饱和到第 8
  级、按压/悬停/聚焦三态、`Spring(k)` 过冲随刚度调制（k=1 兼容旧导出）、
  关键帧 transform 合并与 SVG `fill` 语义修正；分板过渡
  （push/modal/fade 等 7 型）由 `FlowEdge.transition` 声明并进导出。
- **交互系统**——Action 词表闭环（SubmitForm 可往返、可导出执行）、长按/
  滑动/焦点/键盘事件进 runtime 与 wasm `session_event`、手势 trigger 归一、
  内置返回兜底与 ghost 导航守卫、导出 CSS.escape/DOM id 唯一/无障碍
  （tablist、焦点环、live region、aria-label、reduced-motion 全覆盖）+
  语法门回归测试（导出脚本括号平衡）。
- **精致化与呼吸感**——17 模板 × 5 面板审计 + 6 轮修复包：文字角色/主题
  往返/结构式模板令牌化清零；8pt 栅格/内容线/行尾控件/底部动作栏/两级
  字阶/分组留白系统化；组件目录 65×118。
- **Playground**——五套需求 spec 预设 + 同意图双规范并排对比（独立会话）。
- **强制规范流程（0.2 收束）**——设计规范从「建议」升级为「流程」：CLI
  `generate-doc <意图> doc=<b64(设计文档)> [as <name>]` 由引擎从设计文档
  **确定性提取** spec（配色/字号/圆角/间距/动效/触控六章节），缺关键项返回
  `design_doc_spec_gaps` **拒绝生成**（不静默回退内置规范），信封带
  `spec_source:"design_doc"`；`spec-extract doc=<b64>` 预览提取结果；
  `comply <ab>`（`design_compliance`）对生成 UI 做四项机械校验
  （color/type/radius/motion）——交互节拍必须等于 spec.motion 令牌，
  UI 的设计与交互**完全遵守**设计规范。
- 测试矩阵：默认目标 407 / `--target native` 426，全绿；双 wasm ABI 断言
  （classic 87 实导 / gc 86）+ 组件表一致性自校验通过。

## 0.1.11 新特性

- **规范驱动生成（issue #24）**——`generate` 必带 design spec（JSON：调色板/
  字号阶/圆角档/rules）。缺 spec 返回 `design_spec_required` + 可编辑草案；
  spec 调色板驱动重着色、字号阶与圆角档重映射、norms 档位按 spec 裁决
  （按钮圆角基准 = `radius.sm`）。新导出 `session_generate_spec`；CLI
  `generate <意图> spec=<base64>`。
  **spec 是配色的第一权威**（需求 → Agent 提取 spec → 引擎跟随）：palette
  基础 7 键 + 扩展键（`secondary/info/warning/surfaceVariant/*Container`），
  容器键缺席时从 spec 语义色对背景推导 tint（配色决策来自 spec 而非引擎
  预设）；spec 令牌在模板实例化**前**生效（无 theme→template 顺序依赖）；
  调色板外字面色随 `spec_violations` 上报。
- **交互与内容完整性 QA + 硬门（issue #25/#26）**——可交互组件无去向、占位
  残留、空壳容器、非组件库组件并入 norms 检测；同节点多 flow 与可点热区
  相交是 AgentGate 硬错误（带定位）。
- **可读性硬标准（issue #23）**——正文对比度 ≥4.5（≥24px 大字号 ≥3.0）、
  纯黑/近黑灰背景禁令、不可见叶子检测、选中态可辨识 + 纯黑选中色禁令。
- **原子快照契约（issue #28）**——`session_snapshot` 单调用返回
  `{revision, seq, canonical, render, animations, delta}`；seq 随改文档严格
  递增，delta/渲染按板 content_seq 增量（未变板 O(1)）。
- **九条 open issue 全清**——空文档/空画板合法初始态（#27）、SVG 圆角钳制
  （#22）、`session_constrain` 信封回传 canonical（#19）、frontmatter 未知键
  透传（#20）、mock 数据规则化检测——`mock_missing` 报缺口，内容由 Agent
  填充（#25）。
- **工具链迁移**——适配 moonc 20261023（`try?` 移除 ×4、`Result::is_ok` ×3）。
- 测试矩阵：默认目标 314 / `--target native` 330，全绿。

## 0.1.10 新特性

- **全域审查修复波**——83 项确认问题全部修复：数据保真（save/open 转义往返、
  Document JSON 补全节点样式字段）、信封 JSON 合法性（wasm/CLI/MCP 出口
  `json_escape` 清扫）、wasm 槽位契约与 `docs/wasm-abi.md` 对齐、健壮性修复
  （嵌套 snap_to_grid、响应式变体树合法性、SVG transform/filter 合并、
  export_react JSX）、出口面修复（CLI `unflow` 臂、set-state off-by-one、MCP
  JSON-RPC id/通知语义、缺参校验）、norms v2 触控规则与 v1 档位调和、SDK 修复
  （Project 六方法、sessionGenerate、DDP decrypt mode、npm 平台包版本对齐）。
- **文档与官网全量同步**——全部计数锚定引擎实测（62 工具 / 27 op / 86 wasm
  导出 / 10 维 critique / 52 核心模块），版本示例改 `<ver>` 占位。
- 测试矩阵增至 298（默认目标）/ 314（`--target native`），全绿。

## 0.1.9-fix 新特性

- **加固补丁**——组件规范 + 内置返回导航（dev 合入）、本设备 Git 操作规定
  入档（优先 gh / SSH 降级链）。全量测试绿（默认目标 + `--target native`）。

  （勘误：本节早先版本误列了 Smart UX 消费面条目——那些在 release/1.0
  分支上，不属于 0.1.9-fix。已发布的二进制与包不受影响。）



- **组件规范（norms）——按钮不卡文案。** 弱模型产出的「能用但不精致」文档有三类
  根因，norms 以同一判据集检测并修复（`core/norms.mbt`）：
  - **文案留白** — 操作组件（button/chip/tag/fab）：宽 ≥ 文案宽+24（左右各 12），
    高 ≥ 字号+20（chip 28 / tag 22 / fab 56 档位；多行文案按行数计高）。
  - **圆角档** — 方正圆润族（button/chip/tag/select/search_bar/fab）归 8px 档，
    超出 高/2 收敛（胶囊）；avatar 正圆 radius 999。
  - **全宽条/全宽行直角** — app_bar/tab_bar/list_item/divider 占满画板宽度时
    圆角归 0（圆角会顶出屏幕边缘）。
- **critique 第 9 维 `norms`** —— 偏差计分并自带换算好的建议尺寸；
  **auto_fix** 规范预修（只覆写真正变化的维度，`fill`/`hug` 尺寸策略不被
  圆角-only/高度-only 路径静默降级）；**`list_components`** 每条目新增
  `norm` 字段——Agent 选组件时即可见规范。审查与修复两端共享同一判据集。
- 定位是指导与规范、不做硬门：不改双门语义，存量文档不产生新视觉债。
  加固：norm 问题串与修复明细过 JSON 转义（文案里的裸反斜杠/引号曾打穿
  critique 响应信封）。

## 0.1.8 新特性

- **清单迁移到 `moon.mod`**——全仓 `moon fmt`（移除废弃的 `moon.mod.json`）。
  修复 mooncakes.io 文档构建失败的根因：`moon doc` 拒绝废弃清单格式，
  0.1.7 因此在注册表上「Documentation failed to generate」（安装不受影响）。
  全部包配置完成迁移；三目标回归 + ABI 断言全绿。
- `moon fmt` 代码格式化全仓过一遍——行为无变化，210 测试全绿。

## 0.1.7 新特性

- **正式 MoonBit 原生包——已上架 [mooncakes.io](https://mooncakes.io)**：
  [`moon add asdshuaishuai/moonviz`](https://mooncakes.io/asdshuaishuai/moonviz) 安装 0.1.7，
  经 `sdk/` 门面内嵌引擎：

  ```moonbit
  import {
    "asdshuaishuai/moonviz/sdk" @sdk
  }

  fn main {
    let p = @sdk.new()
    let r = @sdk.apply(p, "create home 390 844")
    let svg = @sdk.render_svg(p, artboard="home")   // → SVG 字符串
  }
  ```

  包元数据齐全（license=MIT / keywords / repository / homepage），
  「安装 → 编译 → 渲染」闭环已对发布的产物实测验证。
  发布绕过 moon CLI 的 HTTP/2 上传缺陷（直发 multipart），见 AGENTS.md。
- 构建工具链 moonc ≥ 0.10.14（CI 版本硬门）。

## 0.1.6-moon 新特性

- **place 一步最终尺寸** — `place <ab> <comp> <id> [variant|-] [x] [y] [w] [h]`：
  门在最终 bbox 上评估，消除「默认尺寸 place 被拒 → update 修正」的中间态
  （真实 LLM run 111 次拒绝的根因）。
- **产品内撤销/时间旅行** — wasm 面 `session_history`
  （init/commit/log/undo/redo/checkout/diff），响应回传 canonical MBT 供宿主持久化。
- **`unflow` op** — 单条删除交互流边，不再整板重建。
- **constrain 错误自描述** — cannot_parse 就地返回全部可用意图词表。
- **工具链** — moonc ≥ 0.10.14 构建；CI 覆盖检查 + 全量测试 + 示例复现，含 moonc 版本硬门。


> 🇬🇧 English: [README.md](./README.md)

**`.mbt.md` 是唯一事实源，MoonBit 是统一计算内核。Agent 通过工具 API 发现组件、放置元素、检查质量、修复违规——全部走结构化文本协议。本仓库 100% MoonBit，零手写 JS/Node。**

```
┌─────────────────────────────────────────────────────────────┐
│  Agent (任意 LLM)                                            │
│  发现组件 → 创建画板 → 放置元素 → lint → 修复 → 导出         │
└──────────────┬────────▲─────────────────────────────────────┘
               │ Agent Tools API (62 tools, JSON in/out)
┌──────────────▼────────┴─────────────────────────────────────┐
│  引擎 core/ + decl/（纯 MoonBit 库）                          │
│  ┌────────────┐ ┌────────────┐ ┌───────────┐ ┌───────────┐ │
│  │ DesignTokens│ │ Components │ │ Project   │ │ Agent API │ │
│  │ 17色/7距/  │ │ 65组件×118 │ │ 多画板/流  │ │ lint/diff │ │
│  │ 6角/8字号  │ │ 变体       │ │ /令牌/组件 │ │ /suggest  │ │
│  └────────────┘ └────────────┘ └───────────┘ └───────────┘ │
│  ┌────────────┐ ┌────────────┐ ┌───────────┐ ┌───────────┐ │
│  │ Scene Graph │ │ 布局求解    │ │ 不崩谓词   │ │ 声明往返   │ │
│  │ 节点树      │ │ Fixed/Fill │ │ P0–P4     │ │ .mbt.md   │ │
│  └────────────┘ └────────────┘ └───────────┘ └───────────┘ │
│  ┌────────────┐ ┌────────────┐ ┌───────────┐               │
│  │ SVG 输出    │ │ PNG 像素   │ │ 终端画布   │               │
│  │            │ │ DEFLATE+AA │ │ ANSI 真彩 │               │
│  └────────────┘ └────────────┘ └───────────┘               │
└──────────────┬────────▲─────────────────────────────────────┘
               │ .mbt.md 事实源
┌──────────────▼────────┴─────────────────────────────────────┐
│  decl/login.mbt.md 等（随 moon check/test 编译执行）           │
└─────────────────────────────────────────────────────────────┘
```

## Agent 工具清单（62 个，节选）

下表每个名字都与运行面字典逐字一致（CLI `list-tools` / MCP `tools/list`，62 个）——没有一个占位名。

| 工具 | 语义 |
| :--- | :--- |
| `list_components` | 列出所有 UI 组件（内置 + 用户）含变体/分类/描述 |
| `list_tokens` | 列出设计令牌（颜色/间距/圆角/字体） |
| `list_artboards` | 列出项目中的所有画板及元数据与节点数 |
| `apply_template` | 以模板实例化新画板（id 默认取 template_id） |
| `place_component` | 在画板上按最终尺寸放置组件实例（w/h 在 place 时落定，门在最终 bbox 上评估） |
| `update_node` | 以空格分隔的 k=v 对编辑节点属性 |
| `query_nodes` | 查询画板节点（id/类型/组件/矩形/样式/文字） |
| `lint_design` | 设计质量 lint（对比度/触控目标/间距/可读性），返回结构化建议 |
| `auto_fix` | 自动修复画板上可修复的违规 |
| `align_nodes` | 对齐 ≥2 个节点（模式：left / right / top / bottom / hcenter / vcenter） |
| `suggest_alignment` | 为画板建议对齐修复 |
| `export_html` | 导出整个项目为自包含可交互 HTML 原型（节点级导航流/状态 CSS/导航栈/toast） |
| `export_svg` | 导出单个画板为 SVG（主题化 surface/描边） |
| `export_design_system` | 设计系统导出：把画板反向提取的设计系统打包为交付物——tokens JSON + CSS 自定义属性 |
| `collab_merge` | 多 Agent 三方合并：提交 N 个 Agent 的操作序列，返回冲突与自动解决 |
| `history` | 设计版本控制：init/commit/log/undo/redo/checkout/diff（时间旅行 + 语义 diff） |
| `animation_presets` / `animation_css` | 动画预设清单 / 为节点生成 CSS @keyframes |
| `protest` | 运行原型测试脚本（断言式验证导航/输入/渲染/违规） |
| `variants` | 变体探索：fork 画板为具名变体（深拷贝 + 状态重建 + 原子预检）、score 全板评分（违规/lint/对齐/节点数）、merge 以源变体深拷贝替换目标（同板拒绝） |
| `read_mbt` | 从 base64 文档返回 canonical `.mbt.md` 源码 |
| `render_mbt` | 校验并渲染 canonical `.mbt.md`（完整画板 JSON） |
| `ddp_view` | 回报 DDP 编解码状态（只读视图） |
| `generate` | **生成式 UI 入口（执行策略第一级）**：一句话意图 → 引擎选语义模板 + 规范/谓词自愈 + 返回报告（autofix/missing/score）——优先于逐节点摆放 |
| `batch_apply` | **执行策略第二级**：多条会话 op 一次提交（换行分隔 base64，最多 64 条）；按序执行，遇错即停并回传断点索引 |

`create` / `fix` / `autofill` 等更底层原语是 **op** 而非工具——它们在 27 条 op 字典（`list_ops`）里，经 `batch_apply` 或 CLI 行协议触达。

## 生成式 UI：genUI 第一公民，工具模式兜底

双模一引擎——两者都完整保留：

- **genUI（主通道）**——`generate` 一句话意图 → 完整画板 + 报告
  （autofix/missing/score）；`autofill` 把报告缺失物化为真实节点；
  `batch_apply` 确定精修一次提交。
- **工具模式（兜底，以前的不抛弃）**——完整逐节点词汇表（62 工具 / 27 op）
  原样保留：自由形态画板、模板之外的布局、外科手术式修改、探查。阶梯按
  成本排通道、不设权限门槛——配方表达不了你的意图时，逐层下探用工具
  就是正确行为。

## 内置页面模板（17 个完整页面）

| 模板 | 内容 |
|:---|:---|
| `login` | Logo + 标题 + 邮箱 + 密码 + 登录按钮 + 注册链接 |
| `list` | App Bar + 搜索栏 + 分类标签 + 条目列表（行底分割线）+ 底部导航 |
| `detail` | 返回栏 + 大图区 + 标题 + 规格参数 + 描述 + 底部主按钮 |
| `checkout` | 返回栏 + 订单摘要 + 表单字段 + 费用明细（行底分割线）+ 提交按钮 |
| `signup` | 标题 + 姓名 + 邮箱 + 密码 × 2 + 注册按钮 |
| `dashboard` | App Bar + 统计卡片 2×2 + 图表 + 活动列表 |
| `profile` | 头像 + 姓名 + 简介 + 统计 + 操作 + 内容列表 |
| `settings` | 4 分组（通知/隐私/外观/关于）+ 退出按钮 |
| `list_detail` | 列表页 + 详情页 |
| `onboarding` | 三页引导 |
| `empty_state` | 插图 + 文案 + CTA 按钮 |
| `web_landing` | Web 落地页：Hero + 特性卡片 + CTA |
| `web_login` | Web 登录：分栏布局 + 品牌区 |
| `web_dashboard` | Web 仪表盘：侧栏 + 顶栏 + 统计卡 + 表格 |
| `pc_app` | 桌面应用框架：侧边导航 + 内容区 |
| `adaptive_landing` | 适配 Web 宽度的落地页 |
| `login_v2` | 登录页第二种风格 |

## 内置组件库（65 组件 × 118 变体）

| 组件 | 分类 | 变体 |
| :--- | :--- | :--- |
| `button` | actions | primary / secondary / danger |
| `text_input` | inputs | default / filled |
| `card` | layout | elevated |
| `app_bar` | layout | surface / primary |
| `divider` | layout | default |
| `heading` | display | h1 / h2 / h3 / h4 |
| `body_text` | display | body / caption |
| `badge` | display | primary / success |

## 设计 Lint

| 规则 | 严重级 | 检查 |
| :--- | :--- | :--- |
| `contrast` | error | 文字对比度 ≥ WCAG AA 4.5:1 |
| `touch_target` | warning | 交互元素 ≥ 44×44 |
| `spacing` | info | 容器内间距 ≥ 8 |
| `empty_container` | warning | Frame 无子元素 |

## 快速开始

### 环境搭建

```bash
# 1. 安装 MoonBit 工具链（需要 moon ≥ 最新稳定版）
curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash
moon version    # 验证：~/.moon/bin/moon 已在 PATH

# 2. clone 引擎仓库
git clone https://github.com/asdshuaishuai/moonviz && cd moonviz

# 3.（可选，DDP 加密分发需要）构建 Rust 编解码器
cd ddp && cargo build --release && cd ..
#    产物 ddp/target/release/ddp_codec（stdin JSON → stdout JSON）
#    可用 MOONVIZ_DDP_HELPER 指定路径；SDK 会自动在 ddp/target/{debug,release} 下查找

# 4. 全量测试（动态口径：`moon test --target native` 为全量，测试数随版本增长）
moon test
```

### 首次运行

```bash
# A. 有状态 CLI 会话：stdin 逐行命令 → stdout 逐行 JSON
moon run --target native cli
template login t_login 390 844     # 从模板建画板
create t_home 390 844              # 导航目标画板
update t_login welcome_title text="欢迎回来"
flow t_login t_home login_btn      # 登录按钮 → 跳转主页
export-mbt-human                    # HumanGate 校验 + 返回 canonical .mbt.md
exit

# B. 无会话单发：渲染 / 校验（base64 承载多行 MBT 源码）
moon run --target native cli <<< "render-mbt-b64 $(base64 <<< "$MBT")"

# C. MCP Server（stdio JSON-RPC，接入任意 MCP 客户端）
moon run --target native mcp

# D. 预编译二进制（无需工具链，毫秒级启动）
moon build --release --target native mcp
_build/native/release/build/mcp/mcp.exe   # 自包含可执行（仅链接 libc）

# E. 交互式画布 / 脚本演示
moon run --target native playground       # 交互式（png 命令出 PNG）
moon run playground                       # 脚本演示
```

## MoonBit 包（mooncakes.io）

引擎同时也是 [mooncakes.io](https://mooncakes.io) 上的原生 MoonBit 包——任何 MoonBit 工程可直接内嵌：

```bash
moon add asdshuaishuai/moonviz
```

```moonbit
// 使用 SDK 门面（sdk/）——与 CLI/MCP/WASM 同一 op 面
let p = @sdk.new()
let _ = @sdk.apply(p, "template login t_login 390 844")
let _ = @sdk.apply(p, "place t_login button btn - 20 20 120 44")
let svg = @sdk.render_svg(p, artboard="t_login")     // 引擎原始输出
let mbt = @sdk.canonical(p)                          // canonical .mbt.md 唯一事实源
```

发布由本仓库执行：`moon login` + `moon publish`（需要 mooncakes.io 账号）。

## 仓库导览

```
moonviz/
├── core/
│   ├── node.mbt       节点树（Scene Graph）
│   ├── layout.mbt     布局求解器
│   ├── predicates.mbt 不崩谓词 P0–P4
│   ├── policy.mbt     双路线策略（人类软/Agent 硬）
│   ├── patch.mbt      事务式补丁
│   ├── tokens.mbt     设计令牌（Material 3 风格）
│   ├── component.mbt  组件系统（65 组件×118 变体）
│   ├── project.mbt    多画板项目 + 导航流 + lint + 修复建议
│   ├── agent_api.mbt  Agent 工具 API（62 工具 + list-ops 字典）
│   ├── autofix.mbt    自动修复引擎（溢出缩放/重叠平移）
│   ├── templates.mbt  页面模板库（登录/仪表盘/设置/个人主页/空状态…）
│   ├── align.mbt      智能对齐（网格吸附/居中/等距/近似检测）
│   ├── variants.mbt   变体探索（fork/评分/合并）
│   ├── interaction.mbt 交互原型（Trigger/Action/Transition/导航栈）
│   ├── artifact.mbt   Agent 中间产物（.moonviz 跨 Agent 交接）
│   ├── runtime.mbt    嵌入式运行时 SDK（事件/渲染计划/热重载/输入）
│   ├── intelligence.mbt 设计智能（页面类型推断/缺失检测/建议/评分）
│   ├── lineage.mbt    血缘追踪（令牌/组件使用 + 变更影响分析 + 设计系统审计）
│   ├── prototest.mbt  原型测试（断言式验证导航/输入/渲染/违规）
│   ├── reasoning.mbt  布局推理（自然语言约束→StackLayout/对齐/缩放）
│   ├── responsive.mbt 响应式断点（手机/平板/桌面自动适配）
│   ├── collab.mbt     多Agent协作（操作变换OT/冲突检测/三方合并）
│   ├── history.mbt    设计版本控制（时间旅行/分支/变更回放/undo-redo）
│   ├── critique.mbt   AI设计批评（10项设计原则自动评审）
│   ├── annotate.mbt   设计标注（自动生成Spec文档/CSS变量/间距颜色字体标注）
│   ├── animation.mbt  属性动画（关键帧/缓动函数/时间线编排/CSS导出）
│   ├── extract.mbt    设计系统反向提取（从现有设计推推断牌+组件模式）
│   ├── theme.mbt      主题系统（6预定义主题/自动暗色/令牌级切换/注册表）
│   ├── slots.mbt      组件插槽系统（6组合式组件/嵌套内容分发/递归组合）
│   ├── benchmark.mbt  性能基准引擎（节点统计/复杂度分析/反模式检测/优化建议）
│   ├── diff.mbt       语义 diff（added/moved/resized/restyled）
│   ├── export.mbt     HTML 原型 + React TSX 导出
│   ├── svg.mbt        SVG 渲染
│   └── agent_test.mbt Agent 工作流端到端测试
├── decl/              声明 DSL + .mbt.md 往返
├── desktop/           自渲染服务（客户端引导：引擎无 UI，渲染面由客户端 webview 承载；无 webview 走系统层兜底返回结果）
├── mcp/               MCP Server（stdio JSON-RPC，62 工具，工具面同 CLI）
├── wasm/              WASM 边界——双构建：wasm-gc（JS 宿主，JS String Builtins）+ classic 标准 MVP；各 86 导出（gc/classic 清单逐字相等）：62 个 session_* API（36 个直传 i32 句柄 API，含 session_history 撤销/时间旅行、session_collab_merge、session_animation_presets/css、session_protest、session_variants + 26 个 session_*_in 槽位变体）+ 24 个无状态 API 与槽位辅助（classic 实导 87，含 memory）
├── ddp/               Rust ddp_codec：DDP1 加密（Argon2id+XChaCha20-Poly1305）/ DDP2 免密（zstd+CRC32）
├── sdk/               MoonBit SDK 门面（mooncakes.io：moon add asdshuaishuai/moonviz）
├── sdk/node/          Node SDK「moonviz-engine-sdk」：会话/Project 构建器/DDP 桥（纯传输层）
├── sdk/wasm/          WASM SDK「moonviz-engine-wasm」：进程内渲染/校验，零工具链（Node ≥22 / 现代浏览器）
├── npm/               npm 分发：moonviz-mcp（启动器）+ moonviz-skill + moonviz-bin-<platform>（预编译平台包）
├── playground/        终端画布 + PNG 渲染 + REPL
├── site/              官网（GitHub Pages：asdshuaishuai.github.io/moonviz/）
├── scripts/           publish-all.sh / backup-release.sh 等发布脚本 + check-wasm-abi.mjs
├── examples/          DDP2 解析/渲染复刻样例（CI 示例复现）
└── docs/              设计文档 01–12 + wasm-abi.md
```

## Webview 自渲染（desktop/，客户端引导模型）

引擎提供渲染能力，但**不能自己取用**：引擎无 UI、无窗口、不自行获取渲染面，
自渲染必须依托客户端的引导——客户端（Tauri / Electron / 任意原生壳）拉起
引擎、指定渲染源（`MOONVIZ_DOC=<path.mbt.md>`）、承接渲染结果：

1. **表面一 客户端 webview**：把渲染产物（`MOONVIZ_OUT`，缺省
   `moonviz-render.html`）载入客户端自己的 webview 即是活原型（交互运行时
   内嵌：画板切换/导航流/toast/状态多态）——Tauri/Electron 零渲染代码。
2. **表面二 系统兜底**：原生环境没有 webview 时，引擎直接调用系统层渲染并
   返回结果——产物落盘，连磁盘都不可用时把自包含 HTML 打到 stdout。

无引导（未设 `MOONVIZ_DOC`）引擎保持惰性——只回 usage 信封，不渲染、不写
文件（CI 硬门断言）。渲染链路 `.mbt.md → load_mbt_project → export_html`
全程进程内、纯 MoonBit——无 sidecar、无上层框架依赖。详见 `desktop/README.md`。

## 交互原型系统

原型不是静态图——MoonViz 有完整的交互运行时：

| 概念 | 说明 |
|:---|:---|
| **Trigger** | tap / long_press（保留时长）/ swipe / scroll_end / keyboard / focus / blur——全部由运行时派发 |
| **Action** | navigate_to / back / toggle_state / set_state / set_text / submit_form（`submit_form:email,pwd`，运行时产出带键值的 FormSubmitted）/ show_toast / haptic / play_sound |
| **Transition** | push / pop / modal / sheet / fade |
| **ComponentState** | 组件多态（default / pressed / disabled / loading） |
| **NavigationState** | 导航栈（push / pop / back） |
| **Motion** | 引擎动效令牌（120/180/240/360ms 刻度 + 缓动曲线含 spring）驱动导出原型：方向感知转场（navigate 前进 / back 反向 / tab 淡入）、按压 spring 反馈、入场阶梯（第 8 个起饱和）、`prefers-reduced-motion`、ESC = 返回 |

## Agent 中间产物（.moonviz）

Agent A 设计完 → 导出 `.moonviz` JSON 文件 → Agent B 读取继续工作。

```json
{
  "meta": { "version": "0.1.0", "created_by": "agent-abc", "context": "Food delivery app" },
  "artboards": { "login": { "name": "Login", "size": [390,844], "decl": "..." } },
  "flows": [{ "from": "login", "to": "home", "trigger": "tap:submit" }],
  "todo": ["Add form validation", "Create error state"],
  "notes": [{ "artboard": "login", "note": "Email needs regex", "priority": "high" }]
}
```

## 嵌入式运行时 SDK

其他项目嵌入 MoonViz 的方式：

```moonbit
let rt = MoonVizRT::create(project, initial_artboard="login")?
rt.set_input("email", "user@test.com")
let changes = rt.handle_event(TapEvent(160.0, 422.0))  // → 导航到 home
let plan = rt.render_plan()                               // → RenderPlan（后端无关显示列表）
rt.hot_reload(new_decl)                                   // → 热重载（保留导航栈和输入值）
```

RenderPlan 是**后端无关的显示列表**（CmdRect / CmdText / CmdLine / CmdClip），
任何渲染后端（Canvas / Skia / SVG / 终端 / OpenGL）都能消费。

## 设计智能

引擎不只是执行设计——它**理解**设计：

| 能力 | 说明 |
|:---|:---|
| `infer_page_type` | 从节点结构推断页面类型（auth/dashboard/list/profile/settings...） |
| `infer_missing` | 基于页面类型推断缺失元素（"登录页缺忘记密码链接"） |
| `suggest_improvements` | 基于设计原则建议改进（层次/间距/一致性/密度） |
| `design_quality_score` | 综合评分 A-D（层次/一致性/稳定性/丰富度） |

## 血缘追踪

改了一个令牌，哪些节点会受影响？

| 能力 | 说明 |
|:---|:---|
| `token_lineage("primary")` | 所有使用 primary 色的节点（含画板+字段） |
| `component_lineage("button")` | 所有 button 实例的位置和尺寸 |
| `impact_analysis(patch)` | 预览补丁影响（颜色对比度/尺寸溢出/位置） |
| `audit_design_system` | 审计硬编码颜色 → 建议替换为最近令牌 |

## 原型测试

原型不只是"看起来对"——它是**可测试的**：

```moonbit
let pt = ProtoTest::create(project, initial="login")?
pt.tap_and_expect_navigate(160, 422, "home")  // 点击登录→到首页
pt.back_and_expect("login")                    // 返回→回到登录
pt.set_input_and_expect("email", "a@b.com")    // 输入值正确存储
pt.expect_no_violations()                      // 无布局违规
pt.expect_renderable()                         // 渲染计划非空
pt.result() // → {"status":"PASS","passed":5,"failed":0}
```

## 布局推理引擎

Agent 说"居中对齐按钮"，引擎推断参数并执行——不需要 Agent 知道 StackLayout 的 API：

```moonbit
p.apply_constraint("居中对齐", artboard="login")       // → center_in_parent
p.apply_constraint("垂直排列", artboard="login")       // → StackLayout(Vertical)
p.apply_constraint("等宽", artboard="login")          // → 所有 width = Fill
p.apply_constraint("间距 16", artboard="login")       // → gap = 16
p.apply_constraint("放大 1.5", artboard="login")      // → 全部尺寸 × 1.5
p.apply_constraint("网格 8", artboard="login")        // → snap_to_grid(8)
```

支持中英文共 14 种布局意图，数字自动提取（"间距 16px" → gap=16.0）。

## 响应式断点

同一设计自动适配手机/平板/桌面三种尺寸：

```moonbit
p.generate_responsive(artboard="login")
// → 自动创建 login_tablet (834×1194) + login_desktop (1440×900)
//   布局自动适配：手机垂直→平板加宽→桌面水平多列

p.preview_breakpoint(artboard="login", breakpoint="tablet")
// → 预览平板效果

p.list_breakpoint_variants(artboard="login")
// → [{"breakpoint":"mobile","width":390}, {"breakpoint":"tablet","width":834}, ...]
```

| 断点 | 尺寸 | 适配策略 |
|:---|:---|:---|
| mobile | 390×844 | 垂直单列，紧凑间距 |
| tablet | 834×1194 | 垂直保持，卡片加宽×1.3，间距 16 |
| desktop | 1440×900 | 切换水平多列，间距 24，边距 48 |

## 多 Agent 协作

AI 时代的核心场景：**多个 Agent 同时在一个原型上工作**。

```moonbit
let cm = CollabManager::new(base_revision=1)
let agent_a = cm.join("designer_bot")     // Agent A：设计登录页
let agent_b = cm.join("ux_optimizer")     // Agent B：优化布局

agent_a.add_op(OpSetFill("login_btn", "#4B6BFB", "#FF0000"))
agent_b.add_op(OpSetPosition("login_btn", 24.0, 100.0, 400.0, 450.0))

let conflicts = cm.total_conflicts()  // → 0（不同字段，可并行）

// 如果冲突：
agent_b.add_op(OpSetFill("login_btn", "#4B6BFB", "#00FF00"))  // 同字段不同值
cm.total_conflicts()  // → 1（需要解决）
cm.status()           // → "Conflicts: 1 ⚠"
```

**冲突判定规则**：

| 情况 | 结果 |
|:---|:---|
| 不同节点 | ✅ 不冲突 |
| 同节点不同字段 | ✅ 不冲突（可并行） |
| 同节点同字段，值相同 | ✅ 幂等，自动解决 |
| 同节点同字段，值不同 | ⚠️ 冲突，需手动选择 |
| 一方删除 + 另一方修改 | ⚠️ 冲突，建议保留修改方 |
| 双方都删除 | ✅ 幂等 |

**操作变换（OT）**：同时插入同位置时，按时间戳排序确定先后。

## 设计版本控制

每次修改产生一个 commit，Agent 可以时间旅行、分叉分支、回放变更：

```moonbit
let h = DesignHistory::new(doc)
h.commit("agent_a", "改按钮颜色", ops, doc)   // rev 1
h.commit("agent_b", "增大间距", ops2, doc)     // rev 2

h.log()          // → "→ rev2 [agent_b] 增大间距
  rev1 [agent_a] 改按钮颜色
..."
h.checkout(1)    // → 时间旅行到 rev1 的文档快照
h.undo()         // → 回到 rev1
h.redo()         // → 恢复到 rev2
h.replay(0, 2)   // → 回放所有操作
h.branch(1, "experiment") // → 从 rev1 分叉新分支
h.diff(0, 2)     // → 两个版本间的语义差异
```

## AI 设计批评引擎

引擎像**资深设计师**一样评审原型——不是检查规则（那是 lint），而是基于 10 项设计原则给出整体评价（第 9 维 `norms` 对组件工艺偏差计分；第 10 维 `visual` 对视觉语言债计分——文字带阴影、卡片融进画布、嵌套圆角不同心）：

| 原则 | 检查什么 |
|:---|:---|
| 视觉层次 | 字号种类是否 ≥ 3（有明确的大小对比） |
| 亲密性 | 相关元素间距是否 ≥ 8px（格式塔原理） |
| 对齐 | 节点是否对齐到网格 |
| 一致性 | 颜色是否使用设计令牌 |
| 留白 | 密度是否合理（不过密不过稀） |
| 平衡 | 左右视觉重量是否均衡 |
| 焦点 | 是否有明确的主 CTA（primary 按钮） |
| 节奏 | 间距值是否统一到标准令牌 |
| 规范 | 组件规范：按钮不卡文案、撞色、齐缝分隔、触控目标（norms） |
| 视觉语言 | 阴影只属于容器层次、卡片与画布可辨、嵌套圆角同心（visual） |

```moonbit
p.critique(artboard="login")
// → {"principles":10,"results":[
//     {"principle":"visual_hierarchy","score":9,"verdict":"good",...},
//     {"principle":"visual","score":9,"verdict":"good",...},...]}

p.critique_summary(artboard="login")
// → "Design Critique: B (7/10)"
```

## 设计标注（Developer Handoff）

从原型自动生成开发者交接规范——Figma Dev Mode 的等价物：

```moonbit
p.generate_spec(artboard="login")
// → Markdown 文档包含：
//   ## Components（组件清单+变体+尺寸）
//   ## Colors（颜色+语义令牌映射）
//   ## Typography（字号+令牌）
//   ## Spacing（精确坐标）
//   ## Layout（flex-direction/gap/padding）
//   ## CSS Custom Properties（--color-* / --spacing-*）
```

## 属性动画系统

原型需要动效——属性插值 / 缓动函数 / 时间线编排：

```moonbit
let tl = Timeline::new()
tl.add(fade_in_animation("title"))         // 淡入
tl.add(slide_in_right("card"))             // 右滑入
tl.add(press_animation("submit_btn"))      // 按压弹性
tl.add_sequence([modal_present("modal"), shake_animation("error")]) // 顺序编排

tl.to_css() // → 生成完整 CSS @keyframes + animation
```

**6 种缓动函数**：Linear / EaseIn / EaseOut / EaseInOut / Spring / Bounce
**6 种动画预设**：press / fade_in / slide_in_right / modal_present / shake / pop
**编排模式**：并行（add）/ 顺序（add_sequence）/ 延迟

## 设计系统反向提取

Agent 拿到已有原型，引擎自动**反推**出设计系统：

```moonbit
let ds = p.extract_design_system(artboard="dashboard")
ds.summary()
// → Extracted Design System:
//     Colors: 6 tokens
//       primary = #4361EE (used 5x, confidence 0.9)
//       surface = #FFFFFF (used 12x, confidence 0.9)
//       error = #BA1A1A (used 1x, confidence 0.5)
//     Spacing: 3 values
//       md = 8px, xl = 16px, xxl = 24px
//     Typography: 4 sizes
//       h2 = 24px, h3 = 20px, body = 14px, caption = 12px
//     Components: 3 patterns
//       card (4 instances), button (2 instances), heading (3 instances)
```

**推断逻辑**：
- 颜色：按使用频率排序 → 亮度/饱和度分析 → 推断语义名（primary/surface/error）
- 间距：识别 gap/padding → 匹配标准令牌名（xs/sm/md/lg/xl）
- 字号：匹配标准阶（display/h1-h4/body/caption/overline）
- 组件：相同 (kind, fill, radius) 的节点 ≥2 个 → 推断为同一组件模式

**提取→再利用闭环**：Agent 从设计 A 提取设计系统 → 用这套令牌和组件创建设计 B → 视觉一致性自动保证。

## 主题系统

一键切换深色/浅色/自定义主题——**所有引用令牌的节点自动更新**：

```moonbit
p.apply_theme("dark")         // → surface 变 #1A1C1E，text 变 #E0E0E0
p.apply_theme("nord")         // → 极地配色
p.apply_theme("high_contrast") // → WCAG AAA 高对比度

p.set_token("primary", "#FF5722")  // 单令牌修改，全局生效
p.preview_themes("btn")            // 预览各主题下按钮的颜色

p.enable_auto_dark()          // 从当前主题自动推导暗色版本
```

**13 种预定义主题**（含 Apple HIG / HarmonyOS 两族一等美学预设各带暗色，以及 vivid/editorial/playful 三套风格画像）：

| 主题 | 风格 | primary | surface |
|:---|:---|:---|:---|
| light | 浅色（默认） | #4361EE | #FFFFFF |
| dark | 深色 | #A5B4FC | #1A1C1E |
| high_contrast | 高对比度 | #0000EE | #FFFFFF |
| sepia | 复古棕 | #8D6E63 | #FAF6F0 |
| nord | 极地 | #88C0D0 | #3B4252 |
| sunset | 落日暖 | #BF360C | #FFF8E1 |
| apple | Apple HIG（#F2F2F7 分组画布） | #0068D6 | #FFFFFF |
| apple_dark | Apple HIG 暗色 | #409CFF | #2C2C2E |
| harmony | HarmonyOS（#F1F3F5 分层画布） | #0A59F7 | #FFFFFF |
| harmony_dark | HarmonyOS 暗色 | #5291FF | #26292D |
| vivid | Vivid 多彩（tinted 画布） | #6D28D9 | #FFFFFF |
| editorial | Editorial 杂志（纸感暖底） | #111827 | #FFFFFF |
| playful | Playful 童趣（青橙互补） | #0F766E | #FFFFFF |

美学预设的色值是官方色板的**无障碍翻译**而非照抄：每档按 WCAG 校准（主按钮
文字/三级文字 × 三层底全部 ≥4.5:1，可读性硬标准对全部主题生效）。别名归一：
`ios`/`苹果`/`hig` → apple，`harmonyos`/`鸿蒙`/`华为` → harmony；`style: vivid|editorial|playful` 直接点名风格画像（三通道同权），同名带暗色词
（`苹果暗色`/`harmony dark`）直达暗色预设。生成时三条通道等价：意图句里的美学词
（`apple 风格登录页`、`暗色 鸿蒙 设置页`）、design spec 的 `"style":"apple"` 键
（palette 随后覆盖同名角色）、或 `theme apple`。

**自动暗色推导**：`Theme::auto_dark(light)` → RGB 通道逐位反转（色相旋转 180°）→ 自动生成暗色版本。

## 组件插槽系统

像 React/Vue 的 children/slots 一样，Agent 把内容放进组件的指定槽位：

```moonbit
p.place_slotted(artboard="page", component_id="modal", instance_id="dialog")
p.fill_slot(artboard="page", instance_id="dialog", slot_name="title", content="Confirm")
p.fill_slot(artboard="page", instance_id="dialog", slot_name="content", content="Are you sure?")
p.fill_slot_with_component(artboard="page", instance_id="dialog",
  slot_name="actions", child_component="button", child_id="ok_btn")  // 递归组合
```

**6 种组合式组件**：

| 组件 | 槽位 | 布局 |
|:---|:---|:---|
| `card` | header / content / footer | 垂直，gap=8，padding=16 |
| `list` | header / item_1..3 | 垂直，gap=4 |
| `form_field` | label / input / error | 垂直，gap=4 |
| `modal` | title / content / actions | 垂直，gap=16，padding=24 |
| `app_bar` | leading / title / trailing | 水平，gap=12 |
| `tab_bar` | tab_1..4 | 水平，gap=0 |

**关键能力**：
- **默认内容**：槽位为空时自动填入默认值（Card header → "Title"）
- **递归组合**：`fill_slot_with_component` 把 Button 放进 Modal 的 actions 槽
- **槽位查看**：`list_slots` 返回所有槽位及其当前内容

## 性能基准引擎

Agent 生成设计后，引擎分析"这个设计跑得动吗"：

```moonbit
let bench = p.benchmark_artboard(artboard="dashboard")
// → { nodes: 15, depth: 3, fill: 8, hug: 2, score: 85 }

let proj = p.benchmark()
proj.report()
// → Performance Benchmark Report
//   Overall: B (72/100)
//   Total nodes: 45
//   [dashboard] 15 nodes, depth 3, 8 Fill, 2 Hug, score 85/100
//   [login] 10 nodes, depth 2, 3 Fill, 1 Hug, score 90/100

p.suggest_optimizations(artboard="dashboard")
// → {"optimizations":1,"detail":[{"type":"reduce_fill","description":"8 个 Fill，固定尺寸可减少求解"}]}
```

**基准指标**：

| 指标 | 含义 | 反模式阈值 |
|:---|:---|:---|
| node_count | 节点总数 | > 100 |
| max_depth | 树最大深度 | > 8 |
| fill_node_count | Fill 节点数（布局求解开销） | > 30 |
| hug_node_count | Hug 节点数（最高开销） | > 20 |
| avg_children | 平均子节点数 | > 15 |
| layout_complexity | 布局求解操作计数 | - |
| svg_bytes | SVG 渲染输出字节数 | - |
| memory_estimate | 内存估算（节点数×200 + 文本×2） | - |

**评分体系**（0-100）：节点数(30) + 深度(25) + Fill(25) + Hug(20) → A/B/C/D

## 双 Gate 与视觉债

两条编辑路线对同一组不崩谓词（P0–P4）采用不同合并门槛（`core/policy.mbt`）：

| | HumanGate（`export-mbt-human` / `apply-human-mbt-op-b64`） | AgentGate（`export-mbt-agent` / `apply-agent-mbt-op-b64` / `render-mbt-b64`） |
|---|---|---|
| 结构谓词（节点丢失/画板空/流断裂） | **硬阻断**——补丁整体拒绝 | **硬阻断** |
| 视觉谓词（溢出/重叠/对比度） | 软提示——允许合并，违规记为**视觉债（debt）** | **硬阻断**——任何违规整体拒绝 |
| 典型形态 | 画布拖拽的中间态可以带债保存 | 程序化修改必须一次到位 |

- **debt 不是错误**：人类路线导出结果中 `debt` 字段携带当前视觉债清单，Studio 侧以角标提示，后续操作或 `auto_fix` 可清偿。
- **Agent 的责任边界**：Agent 路线零容忍——引擎以 Reject 返回阻断性违规清单（画板 + 谓词名 + 详情），Agent 修正后重放补丁；这保证了 Agent 写入永远不劣化文档质量。
- **渲染即验收**：`render-mbt-b64` 按 AgentGate 级标准从源完整重建，任何路线的产物都要过同一道渲染验收。

## 集成方式总览

七条集成路线，同一份 `.mbt.md` 事实源，同一套双 Gate：

| 路线 | 形态 | 适用 |
|---|---|---|
| **CLI 行协议** | `moon run --target native cli`（换行分帧 JSON，一个进程 = 一个有状态 Project 会话） | 脚本、CI、手动驱动 |
| **MCP** | `npx -y moonviz-mcp`（平台预编译二进制，stdio JSON-RPC）或 `moon run --target native mcp` | Claude Desktop / ZCode / Cursor 等 MCP 客户端 |
| **Node SDK** | npm `moonviz-engine-sdk`（spawn CLI：会话/Project 构建器/双 Gate 操作/DDP 桥） | Node 宿主的后端/工具链 |
| **WASM SDK** | npm `moonviz-engine-wasm`（wasm-gc 产物进程内渲染/校验，JS String 直通） | 浏览器、Edge Function、Node ≥22 零依赖渲染 |
| **SKILL** | 仓库根 `SKILL.md`（Agent 操作规范：事实源纪律/双 Gate 语义/红线） | 任意 coding agent 技能挂载 |
| **DDP 容器** | Rust `ddp_codec`（DDP1 加密 / DDP2 免密） | 设计文档加密分发、只读查看器 |
| **WASM（classic）** | `moon build --target wasm` —— 纯 WASM MVP（0 imports、线性内存），wasmtime/wasmi 等任意规范运行时可实例化 | Rust 宿主、服务端嵌入 |

每个 `engine-v*` tag 都会把**全量产物**发布到 GitHub Releases：4 平台二进制 tarball + 双 wasm 构建（版本化命名，如 `moonviz-wasm-gc-<ver>.wasm` / `moonviz-wasm-classic-<ver>.wasm`）+ npm 全家族当前版本 tarball。分发不单点依赖 npm。

MCP 客户端配置（npx 预编译路线）：

```json
{
  "mcpServers": {
    "moonviz": {
      "command": "npx",
      "args": ["-y", "moonviz-mcp"],
      "env": { "MOONVIZ_DIR": "/path/to/moonviz" }
    }
  }
}
```

环境变量速查：`MOONVIZ_DIR`（引擎根，须含 `cli/moon.pkg`）· `MOONVIZ_MOON`/`MOON`（moon 可执行目录）· `MOONVIZ_DDP_HELPER`（ddp_codec 完整路径）· `MOONVIZ_CLI_BIN`（预编译 CLI 二进制，优先于 moon run）。

## 技术栈与二进制分发

### 绘制方案一句话

一份 `.mbt.md` → 声明解析（literate 块扫描）→ 场景图（节点树 + Fixed/Fill/Hug 尺寸规格）→ **两遍法布局求解**（先尺寸后位置，失败≠崩溃）→ P0–P4 不崩谓词 + 双 Gate 验收 → 三个纯 MoonBit 渲染后端任意消费：**SVG**（矢量主路径：系统字体栈 + elevation 阴影令牌 + 渐变 paint）、**PNG**（自研软光栅：2x 超采样抗锯齿 + 圆角扫描 + 5×7 位图字体 + 纯 MoonBit DEFLATE，产物小 5–20 倍）、**终端 ANSI 真彩画布**（Camera 平移缩放 + pick 拖拽）。任意宿主后端（Canvas/Skia/OpenGL）经后端无关的 **RenderPlan 显示列表**接入。完整管线见 [docs/10-render-pipeline.md](docs/10-render-pipeline.md)。

### 技术栈构成

| 层 | 技术 | 外部依赖 |
|---|---|---|
| 引擎内核 + 三渲染后端 + CLI/MCP | **100% MoonBit** | 仅 `moonbitlang/core` 标准库 |
| WASM 边界 | MoonBit → wasm-gc | 无（JS String Builtins） |
| DDP 编解码 | Rust（独立进程 ddp_codec） | argon2 / chacha20poly1305 / zstd |
| npm 启动器 / Node SDK | 极薄 JS | 零依赖 |

### 二进制分发：moon 只在编译时存在

`moon build --release --target native` 产出**自包含二进制**（CLI 1.26MB / MCP 1.10MB，`otool -L` 验证仅链系统 libc），复制到无 moon、无源码的机器直接可用。分发矩阵：

| 消费者 | 依赖 moon？ | 依赖引擎源码？ |
|---|---|---|
| `npx moonviz-mcp`（MCP 客户端） | ✗ | ✗（源侧工具另配 MOONVIZ_DIR） |
| Node SDK + `moonviz-bin-<platform>` | ✗（自动发现预编译 CLI） | ✗ |
| 浏览器 / Edge（moonviz-engine-wasm） | ✗ | ✗ |
| 引擎开发者 | ✓ | ✓ |

二进制归档同时发布在 GitHub Releases（`engine-v*` tag）——分发不完全依赖 npm。

### MoonBit 工具链风险管理

MoonBit 快速演进，minor 版本存在行为差异的现实风险，对策分四层：

1. **产物冻结**（根本手段）：预编译二进制与 WASM 一经发布即快照——工具链后续破坏性变更不影响任何已分发产物，语言不确定性被隔离在构建时。
2. **构建工具链**：CI（`binaries.yml`）安装**最新** moon（历史锁定版本目录会从下载 CDN 下架），每次构建以 `moon test --target native` 全量测试 + CLI/MCP 冒烟挡板验证。
3. **协议稳定**：`SolvedLayout` / `GateDecision` / `RenderPlan` 等对外协议刻意稳定（求解器预留 Cassowary 替换接口），不随语言版本漂移。
4. **组件隔离兜底**：DDP 已示范非 MoonBit 组件独立进程化路线，极端情况下任何组件可按此模式替换而不动 `.mbt.md` 事实源格式。

## 架构红线

- **引擎不依赖任何客户端**：core/decl 是纯库
- **Agent 对引擎零依赖**：通过 JSON 文本协议交互
- **100% MoonBit**：零手写 JS/Node/前端代码

## 文档索引

- 官网与完整使用文档：https://asdshuaishuai.github.io/moonviz/ （使用说明 / CLI / Node SDK / WASM / MCP / SKILL / DDP）

1. [01-architecture.md](docs/01-architecture.md) — 分层架构
2. [02-mbtmd-format.md](docs/02-mbtmd-format.md) — `.mbt.md` 规范与声明 DSL
3. [03-scene-graph.md](docs/03-scene-graph.md) — 视觉文档模型
4. [04-layout-and-predicates.md](docs/04-layout-and-predicates.md) — 布局引擎与不崩谓词
5. [05-sync-pipeline.md](docs/05-sync-pipeline.md) — 双向增量同步管道
6. [06-render.md](docs/06-render.md) — 渲染后端
7. [07-agent-loop.md](docs/07-agent-loop.md) — Agent 工作流与错误修复循环
8. [08-roadmap-risks.md](docs/08-roadmap-risks.md) — 实现路径与风险
9. [09-rendering-ecosystem.md](docs/09-rendering-ecosystem.md) — MoonBit 绘制引擎生态调研
10. [10-render-pipeline.md](docs/10-render-pipeline.md) — **绘制方案与渲染管线完整技术说明**（声明解析 → 布局 → 谓词 → SVG/PNG/终端三后端 + 技术栈 + 二进制分发与工具链风险）
11. [11-user-components.md](docs/11-user-components.md) — 用户组件（component_compile / component_import / component_export）
12. [12-generative-ui.md](docs/12-generative-ui.md) — 生成式 UI 与 Agent 执行策略（管线 / 报告驱动闭环 / 组合意图 / 接入面矩阵 / 不变量）
