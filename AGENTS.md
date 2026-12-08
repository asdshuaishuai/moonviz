# AGENTS.md — MoonViz 引擎仓库

MoonViz：纯 MoonBit 的 AI-Native 原型设计引擎。`.mbt.md` 是设计项目唯一事实源，
人类画布与 Agent 修改都回写同一份源码；每次预览从源码重建。纯 MoonBit（核心库 +
链 libc）；周边（Node SDK、DDP 加解密）按职能分别以薄 JS 层 / Rust 编解码器交付。

```
core/                引擎内核（组件目录、ops、令牌、谓词、门、渲染、agent_api 工具字典）
decl/                声明式 DSL：MBT 扫描 ⇄ 场景图 ⇄ .mbt.md 双向往返
wasm/                双 wasm 产物：wasm-gc（JS 宿主）+ classic 标准 MVP（wasmtime 等任意运行时）
cli/ mcp/            行协议 CLI + MCP Server（stdio，含 protest proto DSL）
desktop/             自渲染服务（客户端引导模型：引擎无 UI 不自取渲染面；客户端 webview 承载产物，无 webview 走系统层兜底；契约 desktop/shim/mv_shim.h）
site/                官网 + 文档 + playground（GitHub Pages 部署）
sdk/                 MoonBit SDK 门面包（mooncakes.io：moon add asdshuaishuai/moonviz
                     → @sdk.new/apply/validate/render_svg/canonical——宿主一站式内嵌）
npm/                 npm 分发（mcp / skill / moonviz-bin-*）；engine-sdk / engine-wasm 包源在 sdk/{node,wasm}
.github/workflows/   ci.yml（moonc 硬门 + native 全量测试 + 示例复现）· binaries.yml（全产物构建 + Release 归档）· pages.yml（官网部署）
docs/wasm-abi.md     classic ABI 契约（清单由脚本生成，勿手改）
```

## 元规则（最高优先级，覆盖一切局部习惯）

**每次同步构建产物时，文档、官网、全部产物与 playground 必须一起同步到同一版本基线。**
不存在"只推二进制"或"只改文档"的中间态——产物是基线的落地，文档与 playground 是基线的
声明面。任一侧落后，基线即视为未达成，不允许宣称"已发布"。

版本基线只有两处权威值，互相必须相等（CI smoke 以断言硬门校验，不一致直接 fail）：

- `core/version.mbt` 的 `ENGINE_VERSION`（wasm version_info / CLI banner / MCP serverInfo / artifact meta_version 的唯一来源）
- `.github/workflows/binaries.yml` 的 `MOONVIZ_VERSION`（全产物构建与资产命名基准）

`moon.mod` 的 version 随上述两处同步，**例外**：mooncakes 拒绝同版本
重发（409 duplicate）时的文档勘误重包，可在 moon.mod version 加打包后缀
（如 `0.1.9-fix-2`）而 ENGINE_VERSION/MOONVIZ_VERSION 不动——打包号是
注册表元数据，不是引擎版本（0.1.9-fix-2 先例，2026-10-13）。文档中引用版本示例时用 `<ver>` 占位或动态表述，
**不要写死版本数字**（历史教训：写死示例是计数/版本漂移的头号来源）。

### 同步产物时的检查单（每项都过，缺一项即未完成）

1. **计数类**：组件/变体/工具/测试数改动时，同步清扫 `README.md`、`README.zh-CN.md`、
   `site/docs.html`(`57 工具`/`65×118` 这类)、`site/index.html`(stat 行)、`ROADMAP.md`、`SKILL.md`，
   以及测试断言（如 `core/agent_test.mbt` 的 catalog 数量测试）。
2. **playground**：`COMP_ZH` / `COMP_ICON` 随组件目录补全（JS 语法自校验：两表 key 数
   必须与 `builtin_components()` 一致）；界面方法表与 wasm 导出面对齐。
   `site/assets/`（wasm、tools/ops json）由 pages.yml CI 重建，**不要手编**。
3. **ABI 契约**：`scripts/check-wasm-abi.mjs` 的 `required` 清单以
   `wasm/moon.pkg` 的 classic exports 段为单一事实源生成后烘焙——导出面变动时
   先从 moon.pkg 重新生成再跑脚本，任何手改清单都会漂移（issue #8 一类）。
4. **全量构建**：本地不单独构建产物。流程是 `git push tag engine-v*` →
   `gh workflow run binaries.yml --ref engine-v*` → 等 4 平台 matrix + release 归档 job
   全绿 → 校验 Release 资产（4 平台 bin tarball + 双 wasm 版本化命名 + npm 镜像，按
   release id 直查）→ pages.yml 部署后线上实测（playground 目录计数 / docs 计数）。
5. **下游版本锚定**：deepDesign Studio 的 `scripts/sync-engine.mjs` 按 sha512 锚定引擎
   classic wasm；本次基线含修复但下游未升级时，在汇报中明确标出该缺口（引擎信封修复
   必须先消费侧升级才对宿主可见）。

## 分支策略

**发布流程（版本归档分支，2026-10-13 起强制）**：

1. 发布时从 dev 检出归档分支：`git checkout -b release/v<版本> dev`
   （归档分支从 dev 出发，不从 main）；
2. 归档分支上完成发布专属提交：版本基线三处同步（ENGINE_VERSION /
   MOONVIZ_VERSION / moon.mod version）、发布文档节（README×2）；
3. 门禁：moon test 全量 + 双 wasm 构建 + ABI 断言全绿；
4. 打 tag `engine-v<版本>`（挂归档分支），推 tag 并触发 binaries
   workflow，等 4 平台 matrix + release 归档全绿；
5. mooncakes 打包发布（moon package + curl 直发，见下节）；
6. 归档分支合并回 main（--no-ff）；
7. 同步 dev：归档分支合并回 dev（或 dev 快进）——收敛保证 dev ⊇ main。

main 除合并节点与发布基线提交外，不直接承载开发/发布提交。

- `main` = 发布线（0.x 序列，Release 资产从 main 的 engine-v* tag 构建）
- `dev` = 0.x 主线开发分支（从 main 切出；issue 修复与新能力先进 dev，
  验证后合回 main 发布）。**dev 聚焦原型交互 UI 设计引擎**——不引入
  release/1.0 的 Smart UX 扩展（数据绑定/终端渲染/桌面壳等属 1.0 线），
  dev 的深化方向是 UI/UX 与规范优化、DSL 扩展
- `release/1.0` = 1.0 长期开发分支（**不发布、暂不并入 main**），
  分支特有能力的文档随分支走；多分支都成立的能力才双写

## 红线（不可回退）

- **classic wasm 保持标准 MVP、宿主中立、零 import**，不为任何宿主特殊编译；wasm-gc 走
  JS String Builtins。这是消费侧（wasmtime / Node / Rust）可复用的前提。
- **空集合 envelope 一律合法 JSON**：`detail`/`missing` 等键为空时必须输出 `[]`，裸 join
  是事故源（issue #10 一类）。新工具加 envelope 时同步写空集合路径的契约测试。
- 工具字典单一事实源在 `core/agent_api.mbt`（`list_tools_json()` / `list_ops_json()`），
  产物 `moonviz-tools.json` / `moonviz-ops.json` 由 CI 从 CLI 生成，改工具描述只改一处。
- `moon test` 全量绿是提交前提；组件目录扩充必须带"全变体放置 + 渲染"冒烟测试。

## MoonBit 原生包（mooncakes.io）

模块名固定为 `asdshuaishuai/moonviz`——**新建 moon 包时 import 必须用此前缀**
（`"asdshuaishuai/moonviz/core"` 等），改名需全仓同步并跑三目标验证。
发布：`moon login`（mooncakes.io 账号）→ `moon publish`，由仓库所有者执行；
版本取自 moon.mod，须与 `ENGINE_VERSION` 基线协调。
**已知坑与绕过**（2026-10-07 首次上架验证）：本地网络路径会掐断 mooncake 的
HTTP/2 上传（`receiver is gone`）。绕过 = 协议直发（FastAPI multipart）：
```
moon package    # 产出 _build/publish/<name>-<ver>.zip（尊重 .gitignore！）
curl -X POST https://mooncakes.io/api/v0/publish \
  -F "token=$(python3 -c "import json;print(json.load(open('$HOME/.moon/credentials.json'))['token'])")" \
  -F "file=@_build/publish/asdshuaishuai-moonviz-<ver>.zip;type=application/zip"
```
成功响应 `{"status":"ok"}`；语义化版本每次发布必须递增。
0.1.7 已于 2026-10-07 用此通道上架（[包页](https://mooncakes.io/asdshuaishuai/moonviz)），
「moon add → 编译 → 渲染」闭环实测通过。工具链底线 moonc ≥ 0.10.20（0.2.0 适配：弃用 API 迁移 + native runtime 需
moonbitlang/moonbit-native-runtime 装入 `~/.moon/lib/runtime`），ci.yml 有版本硬门。

## 本设备 Git 操作规定（强制）

- **优先使用 `gh`**：GitHub 交互（issue/PR/release/api/secret）一律走 gh CLI；
  git 的 HTTPS 推拉已配置 gh 凭据助手（`gh auth setup-git`，2026-10-08）。
- HTTPS 到 github.com 在本机会间歇性被掐（git push 报 couldn't connect/
  empty reply，实测多次）——此时依次降级：gh 凭据重试 → SSH URL
  （`git@github.com:`，密钥已认证，origin 已切 SSH）→ 稍后重试。
- 涉及外部可见动作（issue 评论/关闭、release 编辑）仍遵守既有纪律：只做
  用户明确要求或仓库惯例已有的事。

## 构建与测试

```bash
moon check                                              # 类型检查
moon test --target native                               # 全量测试（含 wasm 契约测试）
node scripts/check-wasm-abi.mjs                         # classic ABI 断言（本地）
node scripts/check-platform-profiles.mjs                # 平台档案 docs ↔ 引擎逐值一致
node scripts/visual-audit.mjs examples/login-demo.mbt.md # 无头截图 + 递归布局验收（CI 强制）
moon build --release --target native cli mcp            # 仅本地验证用；产物发布走 CI
# 发布渠道以 GitHub Releases 为准（npm 仓库暂不入驻，
# scripts/publish-all.sh 仅在用户显式要求发 npm 时使用，浏览器 passkey）
```

**布局硬门（0.3 起）**：`core/layout_audit.mbt` 递归检查文本溢出/图文碰撞/
部分重叠/越界；`generate_from_doc` 有 hard 即 `layout_audit_failed`，
`comply` 并入第 6 维，模板测试要求全部 hard=0；`scripts/visual-audit.mjs`
在无头 Chrome 中逐板截图 + DOM 几何复检（CI 强制，本地有基线时做像素回归）。
## 组件规范（norms，0.1.9 起随版生效）

`core/norms.mbt` 是组件质量规范的单一定义点，五类根因各有检测 + auto_fix 修复，
 critique 第 9 维（norms）给 Agent 反馈；**只走软路径**（critique/fix），不改双门：

1. 按钮不卡文案：宽 ≥ 文案宽+24（左右各留 12），高 ≥ 字号+20（chip/tag/fab 有独立档位）
2. 圆角档：按钮族 8、胶囊 高/2、avatar 999、全宽条/全宽行直角
3. 齐缝列表行（≥3 行 list_item 连排）行间必须有 1px divider 子节点或 Frame 分组；
   auto_fix 在行底插入（Rect 子节点不参与 v1 重叠/包含检查，零门风险）
4. 撞色零容忍：文字与**有效背景**（自身实底 → 最近实底祖先 → 白底）的 WCAG
   对比度 < 2.0 即同色系严禁；auto_fix 按背景亮度把文字翻转到黑/白；
   非 #RRGGBB 形态不判不报。品牌色正常设计（微信绿白字 ≈2.4）不误伤
5. 横平竖直：rotate 非 90° 倍数归零
6. 可读性硬标准（issue #23）：正文对比度 ≥4.5（≥24px 大字号 ≥3.0）、纯黑/近黑灰
   背景禁令、不可见叶子检测、选中态必须设置视觉字段；均为检测项（critique 第九维）。
7. 交互与内容 QA（issue #25/#26）：可交互组件必须有去向（flow/标记/返回兜底）、
   占位符残留与空壳容器报告、非组件库组件报告；同节点多 flow 与可点热区相交是
   AgentGate 硬错误。**mock 数据只规则化检测、不内置内容**：引擎用
   `mock_data_gaps`/`mock_missing` 报缺口（空壳容器 + 占位词表），真实样例由
   Agent（LLM）按语义填充——引擎不得自造**领域样例数据条目**（商品/消息/
   联系人等内容文案；autofill 的功能性微文案如「忘记密码？」不受限，
   2026-11-04 决策）。
   **生成必须带 design spec**（issue #24：缺省返回
   `design_spec_required` + 草案，不静默回退内置规范；spec 的 palette/字号阶/
   圆角档/rules 阈值参与生成与 norms 判定，白名单偏差随信封 `spec_violations` 上报）。
8. 原子快照（issue #28）：`session_snapshot` 返回 `{revision,seq,canonical,render,
   animations,delta}`；seq 随改文档路径严格递增，delta/渲染按板 content_seq 增量
  （未变板零成本，基准见 `scripts/bench-snapshot.mjs`）。
9. 视觉语言（critique 第 10 维 `visual`，检测项只报不修）：文字节点不带阴影
   （阴影只属于容器层次）、卡片与画布同色时必须有阴影或 hairline、嵌套圆角同心
   （子 ≤ 父，胶囊/正圆豁免）。组件默认 elevation 归组件层（`component_default_shadow`：
   内容卡 e1 / 临时浮层 e2 / 模态 e3），按钮族文字默认居中（`component_centers_text`）。
   **美学第一要素**：Apple HIG / HarmonyOS 是一等主题预设（apple/apple_dark/
   harmony/harmony_dark），色值是官方色板的 WCAG 校准翻译——新增或调整预设必须
   过 `visual_lang_wbtest` 的逐档对比度断言（主按钮字 + 三级文字 × 三层底 ≥4.5），
   不得照抄官方原值（#007AFF 白字仅 4.02）。三通道等价：意图美学词 / spec `style` 键（`apple|harmony|vivid|editorial|playful`）/
   `theme` 命令；导出 HTML 的 chrome 全部由主题令牌派生（画布 = background，
   卡面 = surface），不得硬编码颜色。
   **spec 是配色的第一权威（需求 → Agent 提取 spec → 引擎跟随）**：palette
   基础 7 键 + 扩展键（secondary/info/warning/surfaceVariant/*Container）；
   容器键缺席时从同名语义色对 background 推导 tint（`hex_mix(bg, base, 0.22)`，
   配色决策来自 spec 而非引擎预设）；generate 在模板实例化**前**落 spec 令牌
   （消除 theme→template 顺序依赖）；调色板外字面色随信封 `spec_violations`
   上报（`design_spec_color_violations`）。**强制规范流程（0.2）**：
   `generate_from_doc`（CLI `generate-doc`）从设计文档确定性提取 spec
   （配色/字号/圆角/间距/动效/触控章节），缺关键项返回
   `design_doc_spec_gaps` 拒绝生成；信封带 `spec_source:"design_doc"`。
   `design_compliance`（CLI `comply`）四项机械校验 UI 与交互的遵从性
   （color/type/radius/motion）——交互节拍必须等于 spec.motion 令牌。
   容器色角色：info/success_container/
   warning_container/info_container 已进全部预设（text_primary 压每只 ≥4.5）。

交互侧同批落地：runtime tap 解析链 **flow → marker → 内置返回兜底**——tap 命中
返回类节点（id 词边界 back/prev/return；文本 返回/后退/上一步/back/←/‹/«）
且无 flow/marker 时强制返回上一层（导航栈弹出，栈底原地不动）；
`list_interactions`/`interactions_json` 导出返回类节点（v1 `"builtin":"back"` /
v2 `"source":"builtin"` + `action.kind:"back"`），
宿主热区直接消费；`norm_back_issues` 校验非入口画板必须有出边 flow 或返回类
节点（卡死页判入 norms 维度）。测试锚点全在 `core/norms_wbtest.mbt`。

手势事件同链（0.2）：**long_press（带时长）/ focus / blur / scroll_end /
keyboard_enter / swipe 与 tap 一样派发标记与 flow**，标记按同族闸门执行
（tap 标记不吃 long_press）；flow trigger 走同一 spec（`swipe_left` /
`long_press:0.8` / `focus[:node]` / `scroll_end` / `keyboard_enter`，裸节点 id
兼容 `tap:<node>`，未知报错）；wasm 宿主经 `session_event` / classic
`session_event_in` 送手势。锚点：`core/runtime_wbtest.mbt`、`decl/mbt_wbtest.mbt`、
`wasm/contract_test.mbt`。
