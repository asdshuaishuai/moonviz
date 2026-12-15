# 15 — 矢量路径（`style.path`）规范（v1）

> 本文是 MoonViz 自由路径（`NodeStyle.path`）的**唯一规范声明面**：术语、语法子集、
> 数值文法、坐标/尺寸、规范化、错误码、几何判定、填充与绕向、跨后端保证、Sketch
> 映射与 lossy、测试锚点。实现入口：`core/vector.mbt`（解析/规范化/判定）、
> `core/edit.mbt`（hard write）、`core/constraints.mbt`（resize）、`core/svg.mbt` /
> `core/export.mbt`（渲染）、`core/norms.mbt`（诊断）、`core/sketch_{import,export,patch}.mbt`
> （互操作）。
>
> **状态约定**：`已落地` = 本仓库有代码与测试；`边界` = 本轮**未实现**，只有接口
> 形状或明确缺口，**不得依赖**；`outOfScope` = v1 明确不做。计划不写成既成事实。

## 0. 能力状态（先读这一节）

| 编号 | 主题 | v1 状态 | 证据 / 缺口 |
|---|---|---|---|
| R1 | 写面校验、lenient 载入、render 回退 | **部分已落地** | `vec_path_validate`（`core/vector.mbt:928`）与 `edit_node` 前置校验（`core/edit.mbt:311-330`）；render 回退见 `core/svg.mbt:891-900`。**边界**：`place` 事务、`from_json_strict`、`Document::path_debts()`、commit_and_render 的 `path_debt` 均未实现 |
| R2 | 严格十进制、坐标范围、A 参数、序列化 | **路径面已落地；通用数值面部分** | 路径/`vec_number_parse`/`update` 数值已严格（`core/vector.mbt:95-228`、`core/edit.mbt:336-349`）；`vec_scale_path_strict` 缩放后坐标越界返回 `path_numeric_range:0`，`edit`/`resize_canvas` 原子失败；A 的 `rot` 只要求有限（不再套用 ±1e6）；序列化 4 位小数裁尾零正确（`vec_fmt_num`）。`create/template/place/move/resize-canvas/collab` 仍走 `parse_op_double` 前缀解析（`core/ops.mbt:126`、`core/collab.mbt:474`）——**边界**，`12x` 仍可能落 12 |
| R3 | Z 后新子路径、canonical 闭合语义、字节稳定 | **已落地** | `core/vector.mbt:689-704`（Z 后开新子路径）、`:1057-1117`（闭合末段省略）；测试 `vector: Z 后绘制命令开启新子路径…`、`vector: canonical 二次解析字节稳定` |
| R4 | 仅 Rect 宿主、写事务、JSON 兼容 | **仅 update 面已落地** | `path_requires_rect:<kind>`、同批 w/h+path 原子（`core/edit.mbt:317-329`；测试 `core/vector_wbtest.mbt:608`）。docs/02 节点属性表已补（`docs/02-mbtmd-format.md`，provenance 字段标注为边界）。**边界**：canonical/`query_nodes`/`to_json` 的非 Rect 抑制、`from_json_strict`、`path_error`、`place` 事务、`Document::update_node` 的 internal-only 标注 |
| R5 | 退化/越界/同向判定与诊断载体 | **判定、报告与 lint/critique 接线已落地** | `vec_path_control_length` / `vec_path_out_of_frame` / `vec_path_compound_same_winding`、`VectorIssue` + `vector_issues`/`vector_issues_json`（`core/norms.mbt:1515`）；`Project::lint` 追加 vector 规则（不截断），`Project::critique` 输出独立 `vector_issues` 数组（`core/project.mbt`、`core/critique.mbt`；测试 `R5: lint/critique 接线 vector_issues 且不截断`） |
| R6 | provenance 与解析式缩放 | **仅纯函数与同批语义** | `vec_path_in_frame`（`core/vector.mbt:1337`，**无消费者**）、Hug 硬写拒绝、同批 w/h+path 不二次放大。**边界**：`NodeStyle.path_frame_w/h`/`sketch_oid`/`source_class` 字段不存在；读时 resolver、query 输出 resolved path 未实现；resize/改宽仍是**破坏性缩放** `style.path` |
| R7 | `resize_canvas` 原子校验 | **已落地** | `core/constraints.mbt:211-320`；错误 `invalid_resize_size:<w>x<h>` / `:<node_id>`；测试 `R7 constraints: …` |
| R8 | nonzero、React 内联 SVG、Sketch 复合路径 | **已落地** | SVG `fill-rule/clip-rule=nonzero`（`core/svg.mbt:964`、`:1065`）；React 内联 `<svg viewBox>`（`core/export.mbt:1108-1160`）；Sketch 复合路径保留绕向（`sk_shape_group_path`）。**边界**：`sketch_oval_as_shape_path`（无 provenance，见 R11/R12） |
| R9 | path 作为所有 paint 层同一 `d` | **已落地** | `core/svg.mbt:975-1040`、`core/export.mbt:1080-1160`；path 渐变 `userSpaceOnUse`（`collect_paint_defs` 的 `path_space`）；`corner_radius` 不参与 path |
| R10 | RenderPlan / PNG / 终端 | **未落地（边界）** | `RenderPlanReport` 与 `render_plan_unsupported` 在 `core/runtime.mbt` 中**不存在**；legacy `render_plan()` 仍对 path 节点发 bbox `CmdRect`；PNG/终端按矩形降级 |
| R11 | Sketch 导入：oval/蒙版/零维 frame/点级圆角 | **大部分已落地** | `sk_ellipse_subpath`（`core/sketch_import.mbt:856-922`）、`hasClippingMask` 整组占位（`:839-851`、`:1105-1108`）、零维 frame 重建（`:1218-1246`，节点原点随 bbox min 平移）、正 frame path 几何校验（`:1211-1226`）、复合路径单点子路径不静默丢弃（`:791-797`）、点级圆角上报（`:1272`、`:1433`）。**边界**：`source_class` 缺失（无法标记 oval 来源，见 R12） |
| R12 | Sketch 导出/补丁/幂等 | **部分已落地** | 退化判据改 R5（`core/sketch_export.mbt:556-586`）、w==h 导出 `_class=oval`（`:826-827`）、shapeGroup 半径写子层（`core/sketch_patch.mbt:1303-1338`）、点级半径保留/lost（`:1263-1295`）、baseline/current 双侧 canonicalize（`:1247-1275`）、shapeGroup 非 curvePoint 子层不重建只上报（`:1594-1600`）、顶层 oval 非隐式半径上报（`:1305-1338`）、混合绕向 `sketch_path_compound_union`（`core/sketch_export.mbt:865`）。**边界**：raw `sketch_oid` 持久化、两轮 oid 幂等、`sketch_duplicate_oid`、`sketch_oval_as_shape_path` 未实现 |

---

## 1. 术语

| 术语 | 定义 |
|---|---|
| **authored path** | 写入并保存在 `NodeStyle.path` 的原始 SVG path data 字符串；坐标是**节点局部像素**（原点在节点左上，y 向下）。 |
| **frame** | 节点的 authored 尺寸（写入 path 时假定的 `w × h`）。v1 **没有**持久化 frame 字段；实现把节点当前 `Fixed` 尺寸当 frame（见 §4 边界）。 |
| **solved rect** | `solve()` 后节点的画布绝对矩形（`Rect{x,y,width,height}`）。 |
| **子路径（subpath）** | 一个 `M` 起点 + 若干段 + 可选 `Z`。 |
| **控制多边形** | 直线段取两端点；三次曲线取 `P0→C1→C2→P1` 折线。退化判定用它而非端点距离（§7）。 |
| **canonical d** | 只含 `M/L/C/Z`、坐标 4 位小数裁尾零的确定性序列化（§5）。 |
| **hard write** | 用户/Agent 直接写入 path 的入口（本仓：`update` 的 `path=`）。必须先校验，失败文档零变更。 |
| **lenient ingest** | 载入既有文档（`.mbt.md` / `.mvz.json` / history）时不因 path 失败而拒绝；保留原串，由诊断面报告。**v1 仅声明，未实现 `path_debts`**（§6.2）。 |
| **path debt** | 载入面保留的非法/退化 path 的待偿还记录。**边界**：无 `Document::path_debts()`。 |
| **compound path** | 一条 `d` 内多条子路径；v1 用 nonzero 填充，不做布尔运算。 |
| **可绘制段** | 至少一段直线或三次曲线。只有 `M` 或 `M…Z` 不算。 |

---

## 2. 语法子集

### 2.1 命令表

合法命令集固定为：

```
M/m  L/l  H/h  V/v  C/c  S/s  Q/q  T/t  A/a  Z/z
```

| 命令 | 参数 | canonical 映射 |
|---|---|---|
| `M x y` | 1 对坐标；后续裸坐标对 = 隐式 `L` | 绝对 `M` |
| `L x y` | 1 对 | 绝对 `L` |
| `H x` | 1 个数 | 绝对 `L`（`y` 不变） |
| `V y` | 1 个数 | 绝对 `L`（`x` 不变） |
| `C x1 y1 x2 y2 x y` | 3 对 | 绝对 `C` |
| `S x2 y2 x y` | 2 对 | 绝对 `C`；第一控制点 = 上一段三次曲线第二控制点关于当前点的反射；上一段不是三次曲线时取当前点 |
| `Q qx qy x y` | 2 对 | 绝对 `C`（二次转三次：`C1=P0+2/3(Q-P0)`，`C2=P1+2/3(Q-P1)`） |
| `T x y` | 1 对 | 绝对 `C`；二次控制点按上一段二次曲线反射，否则当前点 |
| `A rx ry rot large-arc sweep x y` | 7 个 | 绝对 `C`，按 ≤90° 分段转三次贝塞尔 |
| `Z/z` | 无 | `Z` |

规则：

1. **大小写**：小写 = 相对当前点；大写 = 绝对。相对坐标累加后仍须通过绝对范围检查。
2. **隐式重复**：裸数字沿用当前命令（`M` 后的裸坐标对按 `L` 处理，见 SVG 语义）。
3. **`Z` 后**：出现 `L/H/V/C/S/Q/T/A`（含隐式重复坐标）时，从**上一子路径起点**开一条新子路径；`Z` 后的裸数字仍是 `path_invalid`。
4. **首个命令必须是 `M/m`**；否则 `path_invalid`。
5. **未知命令 / 参数不足 / 无法消费的 token**：`path_invalid:<offset>`（`M` 后的额外坐标对按隐式 `L`，不算多余参数）。
6. **A 的半径**：`rx/ry` 为负 → `path_invalid`（**不得取绝对值**）；`rx=0` 或 `ry=0` → 退化为到终点的直线；起点与终点重合 → 不产生段。
7. **A 的 flag**：`large-arc` / `sweep` 只接受 `0` / `1`。允许紧凑写法：`0 1` 与 `01`、`0110`（= large 0、sweep 1，随后 `x=10`）等价。
8. **`A` 的旋转角** 是度数，可为任意有限数。
9. 路径串是 ASCII 子集；空白（空格/Tab/LF/CR）与逗号都是分隔符。

### 2.2 数值文法（所有路径坐标与用户面数值 op 共用）

```
number := sign? ( digits ('.' digits?)? | '.' digits ) exponent?
sign     := '+' | '-'
exponent := ('e' | 'E') sign? digits
```

- 整串消费：允许首尾空白；内部任何多余字符都是错误（`12x` 不再被前缀解析成 `12`）。
- 指数绝对值 ≤ **308**，且结果必须有限（`is_nan`/`is_inf` 拒绝）。
- 路径坐标（含相对累加后的绝对坐标）必须满足 `|v| ≤ 1e6`（`SIZE_SANITY_LIMIT`，`core/geom.mbt:7`）。
- 路径数值错误：`path_numeric_range:<offset>`；用户面数值 op 错误：`invalid_number:<field>`。
- **offset 语义**：0 基字符下标；路径语法为 ASCII，字符下标即字节下标。

### 2.3 严格数值面的当前覆盖（重要边界）

| 入口 | v1 行为 |
|---|---|
| `update` 的数值键（含 `w/h`） | **严格整串**（`vec_number_parse`）；`w/h` 还须 `0 ≤ v ≤ 1e6` |
| `path=` | **严格**（`vec_path_validate`） |
| `vec_scale_path_strict` | **严格**；失败 `Err`，禁止 `None ⇒ 原串` |
| `create` / `template` 的 `width/height` | **未严格**：仍走 `parse_op_double`（前缀解析）——边界 |
| `place` 的 `x/y/w/h` | **未严格**：仍走 `parse_op_double` / 位置参数——边界 |
| `move` / `resize-canvas` / `collab` 对应臂 | **未严格**——边界 |

> 规范要求（目标态）与现状的差距按上表如实标注：**不得**在文档或工具描述中承诺
> `place 12x`、`create abc` 已返回 `invalid_number`。

---

## 3. 坐标与尺寸

1. `style.path` 的坐标系是**节点局部像素**；节点自身的 `x/y`、rotate/flip/blur/shadow
   由渲染层施加，不写进 path。
2. `style.path` 的唯一合法宿主是 **`kind=Rect`**。非 Rect 写入返回
   `path_requires_rect:<kind>`，`<kind>` ∈ `frame/group/rect/text/image`，字段不落。
3. 路径节点的尺寸约束：
   - hard write 时 `path=` 与非零 `Hug` 同时成立 → `path_size_unsupported:hug`；
     判定按**最终有效状态**（与 k=v 顺序无关）：最终的 path 状态由最后一个
     `path` kv 决定，最终的 width/height 模式由最后一个 `w`/`width_mode`
     （`h`/`height_mode`）决定；`w=hug` / `h=hug` 简写与
     `width_mode=hug` / `height_mode=hug` 同权；
   - `legacy` 文档里已存在的 `Hug + path` 可载入，诊断面报
     `vector_path_size_unsupported`（severity `debt`）；对这类节点写入新 path
     仍返回 `path_size_unsupported:hug`（最终状态仍是 Hug+path）；
   - **边界（R6）**：无 `path_frame_w/h` 持久化，无读时 resolver。当前实现把
     `style.path` 当作已按节点当前 `w/h` authored 的数据：
     - `update w=`（未同批写 path，且原宽为**正 Fixed**）按 `d/ow` **就地缩放 x**；
     - `update h=`（未同批写 path，且原高为正 Fixed）按 `d/oh` **就地缩放 y**；
     - 同批 `w/h + path`：先落尺寸，path 按最终 frame 解释，**不做二次放大**；
     - `resize_canvas` 按约束重排后就地双轴缩放 path（`core/constraints.mbt:190-198`）。
   - 这些就地缩放是**破坏性**的（authored 数据被改写）；R6 的“authored + 读时解析”
     未落地，见 §11 边界清单。
4. `stroke_width` / `stroke_dash` 是**节点像素**，不随 path 缩放重算。
5. 路径退化/越界判定以 solved rect 为参照；v1 无 `path_frame`，只用 solved rect。

---

## 4. 规范化（canonical）

`vec_subpaths_to_d` 的输出是唯一 canonical 形式：

1. 只产出 `M / L / C / Z`；`H/V/S/Q/T/A` 全部归一为 `L/C`。
2. 坐标统一 **4 位小数**、裁掉尾零；整数不带小数点；`-0` 输出为 `0`；
   序列化用 **Int64 定点**（`vec_fmt_num`），**不得**复用 `paint_num` 的 32 位
   `Double::to_int`（1e6 域会溢出到 `214748.3647`）。裁尾零必须同步减少小数位
   （`0.34` → `3400` → 裁两个零后小数位为 2 → `0.34`，不是 `0.0034`）；
   前导零按剩余小数位补足（`0.0068` → `0068`）。
3. 数值 token 之间用单个空格；子路径之间用单个空格。
4. **闭合语义**：
   - closed 子路径若最后一段是**直线**且终点距起点 ≤ `1e-6`，序列化时省略该段
     （仍输出 `Z`）；
   - 末段是三次曲线时**即使终点回到起点也保留**；
   - 若省略后子路径没有任何段（`M 0 0 L 0 0 Z`），该子路径不输出；
   - 空子路径（只有 `M`）不输出。
5. **字节稳定**：同一 `VecSubpath` 集合必得同一字符串；`canonical = d(parse(d))`
   满足 `d(parse(canonical)) == canonical`（测试
   `vector: canonical 二次解析字节稳定`）。
6. canonical 是确定性文本，可作为 `.mbt.md` / `.mvz.json` / Sketch 补丁的稳定比较基准。

---

## 5. 写面：hard write 与错误码

### 5.1 hard write 流程

`update <ab> <node> path=<d>`（`core/edit.mbt:311-330`）：

1. `trim` 后为空串或小写 `none` → **清除**（写 `""`），不做语法校验，也不做
   kind 检查（清空在任意 kind 上都允许）。
2. 非 Rect → `path_requires_rect:<kind>`。
3. `vec_path_validate(d)`：
   - 语法/命令/参数错误 → `path_invalid:<offset>`；
   - 坐标越界/指数越界/非有限 → `path_numeric_range:<offset>`；
   - 无段 → `path_degenerate:no_drawable_segment`；
   - 所有子路径控制多边形总长 ≤ `1e-6` → `path_degenerate:zero_length`。
4. `path=` 与 `Hug` 同时成立 → `path_size_unsupported:hug`（按最终有效状态判定：
   最后一个 `path` kv 决定是否有 path，最后一个 `w`/`width_mode`（`h`/`height_mode`）
   决定模式；`w=hug`/`h=hug` 与 `width_mode`/`height_mode=hug` 同权，与 k=v 顺序无关；
   同批 `path=none` 清空后允许 Hug）。
5. 全部校验在 `update_node` 之前完成；任一失败**文档零变更**（同批其它 k=v 也不落）。
6. 校验通过后：同批 `w/h + path` 时 `w/h` 分支不预缩放 path；path 按最终 frame
   落值（与 k=v 书写顺序无关）。

**错误码总表（写面）**

| 错误码 | 触发 | 文档状态 |
|---|---|---|
| `path_invalid:<offset>` | 语法/命令/参数/flags/负半径 | 零变更 |
| `path_numeric_range:<offset>` | 坐标 >1e6、指数 >308、非有限 | 零变更 |
| `path_numeric_range:0` | `vec_scale_path_strict` 缩放后坐标越界/非有限（无输入偏移可归因） | 内部错误；`update w/h` 与 `resize_canvas` 整批原子失败 |
| `path_degenerate:no_drawable_segment` | 只有 `M`/`M…Z`（含 `vec_scale_path_strict` 的可缩放子路径为 0） | 零变更 |
| `path_degenerate:zero_length` | 控制多边形总长 ≤1e-6 | 零变更 |
| `path_requires_rect:<kind>` | 非 Rect 写 path | 零变更 |
| `path_size_unsupported:hug` | path + Hug | 零变更 |
| `invalid_number:<field>` | 数值字段非严格十进制 / `w/h` 越界 | 零变更 |
| `invalid_scale_factor` | 缩放比例非有限或 ≤0 | 内部错误（strict 缩放） |
| `invalid_resize_size:<w>x<h>` | `resize_canvas` 新尺寸非有限/≤0/>1e6 | 整次失败，原文档不变 |
| `invalid_resize_size:<node_id>` | 重排后节点尺寸非法、路径缩放越界，或 path 节点 solved 尺寸 ≤0 | 整次失败，原文档不变 |
| `invalid_old_size` | `resize_canvas` 时原画板尺寸已非法 | 整次失败，原文档不变 |

### 5.2 已落地 / 未落地的写面

| 写面 | v1 状态 |
|---|---|
| `update path=` | **已落地**（含非 Rect、退化、越界、Hug、同批原子） |
| `place … path=…` | **未事务化（边界）**：`place` 先 `insert_node` + 应用 w/h，再 `edit_node`；path 校验失败会留下已插入节点（含已应用尺寸）。不得宣称“place 失败不插入” |
| `Document::from_json_strict` | **不存在（边界）**；`.mvz.json` / history 载入是 lenient，不校验 path |
| `Document::update_node` | 低层写面，无校验；用户面必须走 `Project::edit_node`（v1 文档标注，代码注释未加） |
| canonical / `query_nodes` / `Document::to_json` 的非 Rect 抑制 | **未实现（边界）**：`decl/decltext.mbt:380`、`core/project.mbt:752`、`core/json.mbt:116` 仍无条件输出非空 path |
| `path_error` / `path_debts` / `path_debt` 计数 | **未实现（边界）**：无字段、无 `Document::path_debts()`、`validate_for`/`project_gate_check` 未并入 debt_count |

> **载入面（lenient）**：`.mbt.md` canonical、`.mvz.json`、history 与 Sketch 导入
> 都允许带着非法 path 载入；渲染回退矩形，诊断由 `vector_issues` 报告。v1 **不会**
> 自动清洗或迁移 legacy path；只有用户/Agent 显式清空（`path=none`）或改写才消除。

---

## 6. 几何判定与诊断

### 6.1 判据（`core/vector.mbt`）

| 判据 | 定义 |
|---|---|
| **退化** | 所有子路径的控制多边形长度之和 ≤ `1e-6`。单点、零长直线、`M 0 0 Z` 退化；端点相同但控制点不同的三次曲线**不**退化。 |
| **越界** | 控制点包围盒（端点 + 两个控制点）与 `[0,w]×[0,h]` 比较，容差 `stroke_width/2 + 1px`；只报不裁剪。 |
| **同向复合** | 多子路径面积同号，且一个 bbox 包含另一个；只报，不修。 |
| **frame 未知** | path 节点在 `solve()` 中无 rect（solved rect 缺失）。 |
| **paint 非法** | path 节点（Rect + 非空 path）的可见 paint 的 `alpha/angle/cx/cy/radius/stop.offset/stop.alpha` 任一非有限。 |

### 6.2 诊断载体与 rule 集合

`VectorIssue{rule, severity, node_id, detail}` + `vector_issues(doc, layout)` /
`vector_issues_json(...)`（`core/norms.mbt:1477-1640`）。空集输出 `[]`。

| rule | severity | 含义 |
|---|---|---|
| `vector_path_invalid` | `error` | 语法/命令/参数或数值范围错误（detail = offset） |
| `vector_path_degenerate` | `debt` | 无可绘制几何（detail = reason） |
| `vector_path_out_of_frame` | `warning` | 控制点 bbox 越出节点框（detail `control_bbox`） |
| `vector_path_compound_same_winding` | `info` | 多子路径同向嵌套 |
| `vector_path_frame_unknown` | `warning` | solved rect 缺失 |
| `vector_path_paint_invalid` | `error` | path 节点的可见 paint 含非有限值 |
| `vector_path_size_unsupported` | `debt` | legacy `Hug + path` |

边界与纪律：

- **诊断 rule 与写错误前缀刻意不同**：`path_invalid:` 是 hard write 返回串，
  `vector_path_invalid` 是 lint rule。
- `vector_issues` **不并入** `norm_issues`，不受其 8 条上限。`Project::lint`
  把 vector 规则追加到返回数组末尾（完整、不截断）；`Project::critique` 输出
  独立的 `vector_issues` 字段（与 `lint_json` 同构），不占用 10 维结果。
- `render_svg` **不接收也不返回**诊断；只回退矩形。
- `vector_path_paint_invalid` 已实现，但当前文本 DSL 的 paint 解析会拒绝指数/非有限
  输入，**暂无正例测试**；该 rule 是为未来宽松载入（JSON/宿主直接构造）预留的检测面。

---

## 7. 闭合、winding 与填充

1. **v1 唯一填充语义是 `nonzero`**。不支持 `evenodd`，也不接受 `fill-rule` 用户输入。
2. SVG / HTML：
   - 填充 path 显式写 `fill-rule="nonzero"`；
   - `clipPath` 内的 path 显式写 `clip-rule="nonzero"`（`fill-rule` 对裁剪不生效）。
3. React：
   - **禁止** `clip-path: path(...)` CSS；
   - path 节点用内联 `<svg viewBox="0 0 w h" preserveAspectRatio="none">` 承载
     `fill`/`stroke`/渐变/图片/pattern/clipPath；
   - `clipPathUnits="userSpaceOnUse"`；填充 path 写 `fillRule="nonzero"`，裁剪 path
     写 `clipRule="nonzero"`；
   - 不得给 path 元素加 `borderRadius` / `rx` / `ry`。
4. HTML 导出继承 SVG 输出（不另写一套 path 逻辑）。
5. **复合路径**：多子路径按原顺序/绕向输出；v1 不做 union/差集/交集，不做绕向归一化。
   同向嵌套只由 `vector_path_compound_same_winding` 报告（不修）。
6. `path` 忽略 `corner_radius`：三端都不得把节点圆角施加到 path。

---

## 8. 渲染保证（跨后端）

| 后端 | path 几何 | 说明 |
|---|---|---|
| SVG（`render_svg`） | **完整** | 同一 `d` 服务 solid/linear/radial/image/tile；描边单独 path；渐变 `gradientUnits="userSpaceOnUse"`（局部 `0..w/0..h`，取自 solved rect）；返回类型仍是 `String`（无诊断通道） |
| HTML | **完整** | 由 SVG 继承 |
| React（`export_react`） | **完整** | 内联 `<svg>`；`viewBox` + 100% 尺寸；`fillRule/clipRule=nonzero` |
| PNG（`playground/render2.mbt`） | **bbox 降级** | 只画节点矩形；**仍应用节点 `corner_radius`**，`stroke=none` 仍补 `#C8CDD6` 边框（R10 目标未实现） |
| 终端 ANSI（`playground/canvas.mbt`） | **bbox 降级** | 只画节点矩形，平面代表色 |
| `RenderPlan` | **bbox 降级** | 仍发 `CmdRect`；`CmdPath` 不存在 |

纪律：

- **v1 矢量一致性只承诺 SVG / HTML / React**；PNG/terminal 不承诺矢量几何。
- `RenderPlan` 结构（`pub(all) RenderPlan`）与 `RenderCommand` 枚举**本轮不修改**。
  `render_plan_report()` / `RenderPlanReport` / `render_plan_unsupported` 是**边界**：
  代码中不存在，legacy `render_plan()` 对 path 文档仍静默发 bbox rect。
- PNG/terminal 的目标行为（**未实现，边界**）：path 直角 bbox、不应用
  `corner_radius`、`stroke=none` 不补边；当前实现仍沿用节点圆角并补边，不得
  按目标行为描述现状。
- path 节点的文本标签仍发 `CmdText`；命中仍用 bbox。
- **已知后端差异（边界）**：当节点 solved 尺寸 ≠ authored frame（Fill/Hug/
  响应式/父容器拉伸）时，SVG 直接按 authored 局部坐标绘制，React 的 `viewBox`
  会把 path 缩放到 solved 尺寸；v1 没有 resolver 消除该差异。

---

## 9. Sketch 映射

### 9.1 导入（`core/sketch_import.mbt`）

| Sketch 图层 | v1 落点 | lossy |
|---|---|---|
| `oval`，`w == h`（±0.01） | `Rect` + `corner_radius = w/2` | 无 |
| `oval`，`w ≠ h` | `Rect` + 四段三次闭合 path（`kappa = 0.5522847498`，frame 即外接框，误差 <0.03%）；**禁止** `min(w,h)/2` 胶囊近似 | 无（v1 无 provenance，导出无法识别来源，见 9.2） |
| 方形圆角矩形 | `Rect` + `fixedRadius`；**不得**误判 `oval` | 无 |
| `shapePath` / `line` / `triangle` / `polygon` / `star` | `Rect` + `style.path`（curvePoint → M/L/C/Z；A 转三次） | 点级 `cornerRadius>0` → `sketch_path_corner_radius` |
| `shapeGroup` 单 rectangle/oval 子层 | 按原生 `rectangle`/`oval` 语义落 `Rect`（对齐组 frame）；w≠h oval 同上转 path | 无 |
| `shapeGroup` 多子层（全部可轮廓化：curvePoint，或 radius=0 的 rectangle/oval） | **保留 compound path**（子路径顺序/绕向，不拆节点、不做布尔 union） | 点级圆角 → `sketch_path_corner_radius` |
| `shapeGroup` 含圆角 rectangle / 不可轮廓化子层、差集/交集 | bbox `Rect` 占位 | `sketch_shape_unsupported` |
| 组 / `shapeGroup` 带 `hasClippingMask`/`clippingMaskMode` | **整组降级为 bbox `Rect`**：`children=[]`、不导入任何子层（含蒙版层）、无 path/圆角 | `sketch_clipping_mask_unsupported: <组名>`（用组名，不是蒙版层名） |
| path 类图层 frame 任一维为 0 | 按 curvePoint 真实 bbox 建 frame：节点原点 = 原 frame 原点 + bbox min（保持绝对位置），尺寸 = bbox；某维 bbox 为 0 但有可绘制段 → 该维置 `1 × scale`（顶层通常 1px）、坐标映射到 0.5；无段 → 丢 path 落 `Rect` | `sketch_path_degenerate_frame: <name>` |
| path 类图层 frame 为正但轮廓退化（单点/零长） | 丢 path 落 `Rect` 占位（render 只会回退矩形） | `sketch_path_degenerate_frame: <name>` |

### 9.2 导出 / 补丁（`core/sketch_export.mbt`、`core/sketch_patch.mbt`）

| MoonViz | Sketch | 规则 |
|---|---|---|
| `Rect` + `path=""` | `rectangle` | frame、`fixedRadius`、style |
| `Rect` + 单轮廓 path | `shapePath` | frame、points、`isClosed`、`pointRadiusBehaviour=1` |
| `Rect` + 多子路径 | `shapeGroup` | 每子路径一个 `shapePath`；`booleanOperation=0`；组承载 style |
| 非法 / 退化 path | `rectangle` 占位 | `sketch_path_export_unsupported` |
| 正圆（`path` 为空 + `w==h` + 满半径） | `_class=oval` | 不写 `fixedRadius` |
| 混合绕向复合路径 | `shapeGroup` union | `sketch_path_compound_union`（洞可能被填实，**不**归一化） |

补丁规则：

1. **shapeGroup / oval 半径**：单 rectangle 子层写子层 `fixedRadius`，组层删除
   `fixedRadius`；单 oval 的隐式半径 `= min(w,h)/2`，`corner_radius` 与之在 `1e-6`
   内为 no-op；顶层 `oval` 图层同理（隐式半径 `min(w,h)/2` 为 no-op，其它半径
   无法在 oval 上表达）；非隐式半径、多子层、无唯一目标 →
   `sketch_patch_radius_unsupported:<name>`，不写组层。
2. **点级 `cornerRadius`**：仅在与 baseline 不同时重写 points。baseline = 由原稿
   points + 原稿 frame 重算 **并按 R3 canonicalize** 后的 d；current =
   `canonicalize(style.path)`；两侧 canonicalize 后按 1e-3 几何容差比较（闭合
   子路径末点重复起点时 canonical 省略回到起点的直线段，未编辑不得误判 changed）。
   点数不变按索引保留未编辑点半径；点数变化/无法映射写 0 并报
   `sketch_patch_point_radius_lost`；baseline 不可判定报
   `sketch_patch_baseline_unknown` 且不重写。**禁止**无条件写 0。
3. **shapeGroup 子层形状**：子层不是 curvePoint（rectangle/oval）或子路径数与
   子层数不等时**不得重建** shapePath 子层（会改写子层类型/oid/未知字段，并覆盖
   半径补丁刚写入的子层 `fixedRadius`）；保留原稿 layers/points，只报
   `sketch_patch_path_unsupported:<name>`。
4. **oid 映射**：v1 仍用 `sanitize_id("sk_" + do_objectID)` 反查，**没有** raw
   `sketch_oid` 持久化；重复 oid 没有 `sketch_duplicate_oid` 报告（导入只沿用既有
   node-id 冲突后缀 `_1`/`_2`，导出按 Project node id 重新派生 UUID）。两轮
   E1/E3 oid 多重集相等**未验证**（边界）。
5. **两轮幂等（E1/E3 oid 多重集相等）**：**未实现/未验证**（边界）。补丁只保证
   单次回写保留原稿 oid；跨导出/重导入的 oid 稳定性不在 v1 承诺内。

### 9.3 v1 明确不支持

- 布尔差集/交集/精确 union；shapeGroup 只做 compound path / union 近似。
- 剪切蒙版的真实裁剪（只识别并 bbox 占位）。
- 逐点/逐角圆角建模；只报 `sketch_path_corner_radius` / `sketch_patch_point_radius_lost`。
- `evenodd` / 任意 windingRule（固定 nonzero）。
- `source_class` / `path_frame_*` / raw `sketch_oid` 字段（R6 未落地），因此
  **`sketch_oval_as_shape_path` 不会发射**：w≠h oval 导入后就是普通 path，导出按
  `shapePath`，不报“oval 被降级”。

---

## 10. 测试锚点

全部为结构断言；**不做像素比对**。

| 主题 | 文件 : 测试名 |
|---|---|
| 语法/规范化/弧 | `core/vector_wbtest.mbt`：`vector: SVG path 相对/平滑/二次命令归一到 MLCZ 且可再解析`、`vector: 椭圆弧 A 转三次贝塞尔并可结构化导出`、`vector: 隐式重复命令（裸坐标对）按上一命令解析`、`R1 vector: canonical 小数位不被尾零裁剪缩小（0.5/12.34/0.0068）`、`R1/R2 vector: 首个命令必须是 M（Z 开头报 path_invalid）；A 的 rot 不受坐标上限限制` |
| hard write / 非 Rect / 原子 | `core/vector_wbtest.mbt`：`R1/R4 vector: hard write 拒绝非法/退化/越界 path 且文档零变更`、`R4 vector: 非 Rect path 写入返回 path_requires_rect 且不落字段`、`R1/R6 vector: 同批 w/h + path 按最终 frame 解释且失败全回滚` |
| 数值严格性 | `core/vector_wbtest.mbt`：`R2 vector: 1e300/1e400/1e800000000 拒绝且不输出 214748.3647`、`R2 vector: 紧凑 flag 0110、rx/ry=0 退化直线、负半径报错`、`R2 vector: vec_scale_path strict 解析失败返回 Err 而非原串`、`R2 vector: update 数值 12x/abc 报 invalid_number 且不落值` |
| Z / canonical | `core/vector_wbtest.mbt`：`R3 vector: Z 后绘制命令开启新子路径（2 子路径、缩放不丢段）`、`R3 vector: 闭合末段直线省 Z、末段三次曲线保留、M 0 0 Z 判退化`、`R3 vector: canonical 二次解析字节稳定` |
| 几何判定 | `core/vector_wbtest.mbt`：`R5 vector: 退化判据（单点/零长/端点同控制点异）`、`R5 vector: path_out_of_frame 控制点 bbox 容差`、`R5 vector: compound_same_winding 同向嵌套只报不修` |
| frame / Hug / resize | `core/vector_wbtest.mbt`：`R6 vector: unknown path_frame 不缩放、双轴映射语义`、`R6 vector: path 节点 hard write 禁止 Hug（清空同批可改 Hug）`（含 `w=hug`/顺序无关/legacy）、`R2 vector: 缩放后越界必须 Err 且 update/resize 原子失败`、`R7 constraints: resize_canvas 0/负/非有限整次失败且原文档不变`、`R7 constraints: __free__ Fixed(0) 与非 path 0 合法、path 0 报 invalid_resize_size`；`core/project_wbtest.mbt:593` `resize_canvas：stretch 约束同步缩放矢量 path` |
| 渲染 | `core/export_wbtest.mbt`：`R1: 非法/退化 path 渲染回退矩形且 render_svg 不新增返回通道`、`R8/R9: svg path 各 paint 层同一 d、fill-rule/clip-rule=nonzero`（solid/渐变/图片/tile pattern）、`R9: path 渐变 userSpaceOnUse，rect 渐变保持 objectBoundingBox`、`R8/R9: react path 走内联 svg、fillRule/clipRule=nonzero、无 CSS path()`（含 tile pattern）、`R9: path 混合模式 isolation 与描边默认宽度一致` |
| 诊断 | `core/norms_wbtest.mbt`：`R5: vector_issues 规则/严重度独立于 norm_issues`、`R5: vector_issues 不截断到 8 条`；`core/vector_wbtest.mbt`：`R5: lint/critique 接线 vector_issues 且不截断` |
| Sketch | `core/sketch_json_wbtest.mbt`：`R11/R12: oval 导入 path 语义与导出 class`、`R11: hasClippingMask 整组降级为 Rect 占位`、`R11: shapeGroup 蒙版子层降级、key 用组名`、`R11: 零维 frame 的 path 按 bbox 重建`、`R11: 零维 frame 的 bbox 原点保留（非零 bbox min 不平移）`、`R8/R11: shapeGroup 复合路径保留绕向与点级圆角上报`、`R12: shapeGroup 半径补丁写子层且组层无 fixedRadius`、`R12: 未改 path 保留点级圆角、改 path 无法映射报 lost`、`R12: 闭合重复起点 baseline 不误判 changed`、`R12: shapeGroup 非 curvePoint 子层不重建、保留原稿并上报`、`R12: 顶层 oval 非隐式半径上报 sketch_patch_radius_unsupported`、`R12: 退化 path 导出矩形占位并上报`、`R12: 单 oval shapeGroup 隐式半径 no-op` |

---

## 11. 边界与 outOfScope（不得写成既成事实）

### 11.1 本轮未实现（边界）

1. **lenient 载入的债务面**：`Document::path_debts()`、`commit_and_render` 的
   `path_debt` 数组/计数、`project_gate_check` 的 debt_count 合并。
2. **JSON 兼容面**：`from_json_strict`、`path_error`、`.mvz.json` 的
   `path_error/source_class/sketch_oid/path_frame_*` 可选字段。
3. **非 Rect 抑制**：canonical / `query_nodes` / `to_json` 对非 Rect 不输出 path。
4. **place 事务**：先插入后校验；path 失败会留下半写入节点。
5. **通用数值严格化**：`create/template/place/move/resize/collab` 的
   `invalid_number` / `place_invalid_arg` 语义。
6. **provenance / 读时 resolver**：`NodeStyle.path_frame_w/h`、`sketch_oid`、
   `source_class` 字段不存在；`vec_path_in_frame` 目前**无消费者**；query/导出
   不区分 authored 与 resolved path。`docs/02-mbtmd-format.md` 节点属性表与
   npm skill 已按边界声明/同步。
7. **RenderPlan**：`RenderPlanReport`、`render_plan_unsupported`、`CmdPath`；
   PNG/终端仍 bbox。
8. **Sketch 幂等/oid**：raw `sketch_oid` 持久化、`sketch_duplicate_oid`、两轮
   E1/E3 oid 多重集相等、`sketch_oval_as_shape_path`。
9. **parity 脚本**：`scripts/check-vector-doc-parity.mjs` 已创建并接入
   `.github/workflows/ci.yml`（文本锚点断言 docs/15 ↔ docs/10/14/02 ↔
   `core/agent_api.mbt` ↔ 根/npm SKILL ↔ README/site）。

### 11.2 outOfScope（v1 不做）

- 任意布尔运算（精确 union/差集/交集）与布尔求解。
- 逐点/逐角圆角建模。
- 剪切蒙版真实裁剪。
- `evenodd` / 任意 fill-rule / windingRule。
- `RenderPlan` 结构修改、PNG/terminal 路径光栅化/抗锯齿/虚线渲染。
- 相对渐变/图案沿轮廓变形（v1 仅 `userSpaceOnUse` 锚定 solved frame）。
- 精确 path 命中、文本沿 path、路径布尔/偏移/裁剪、SVG `A` 命令保留、滤镜/3D。
- 浏览器像素级/截图/多浏览器/wasm-native 差异。
- `path_frame` 批量迁移工具与历史文档自动推断。
- 非 path 节点的 legacy 非有限 paint 0/1 行为（本轮只约束 path paint；诊断的
  `vector_path_paint_invalid` 也只覆盖 path 节点）。
- 自动修复/迁移 legacy path（只报告，不代改）。

### 11.3 改动检查表（新增 path 写面/渲染面时必须过）

1. **写面**：先 `kind=Rect` + `vec_path_validate` + Hug 检查，再在 staged 状态上
   一次提交；失败返回 §5 的错误码，文档零变更。
2. **载入面**：非法 path 不得 panic、不得拒绝整份文档；保留原串，交给
   `vector_issues`。不得静默清洗。
3. **渲染面**：所有可见 paint 层复用同一 `d`；填充/裁剪显式 `nonzero`；path 不吃
   `corner_radius`；非法/退化回退矩形且不新增返回通道。
4. **诊断面**：用 `vector_path_*` rule，不并入 `norm_issues`；写错误串保持
   `path_invalid:<offset>` 前缀。
5. **Sketch**：compound path 保留子路径顺序/绕向；任何降级必须进 `lossy`（空集 `[]`），
   不得静默 union 或归一化绕向。

---

## 12. 相关文档

- [10-render-pipeline.md](10-render-pipeline.md) 渲染后端与 RenderPlan
- [14-sketch-interop.md](14-sketch-interop.md) Sketch 导入/导出/补丁
- [02-mbtmd-format.md](02-mbtmd-format.md) `.mbt.md` 文法（节点属性表待补）
- [03-scene-graph.md](03-scene-graph.md) 场景图与 `NodeStyle`
