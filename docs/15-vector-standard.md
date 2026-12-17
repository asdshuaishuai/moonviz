# 15 — 矢量路径（`style.path`）规范（v1）

> 本文是 MoonViz 自由路径（`NodeStyle.path`）的**唯一规范声明面**：术语、语法子集、
> 数值文法、坐标/尺寸、规范化、错误码、几何判定、填充与绕向、跨后端保证、Sketch
> 映射与 lossy、测试锚点。实现入口：`core/vector.mbt`（解析/规范化/判定）、
> `core/edit.mbt`（hard write / 共享校验器）、`core/constraints.mbt`（resize）、
> `core/svg.mbt` / `core/export.mbt`（渲染）、`core/norms.mbt`（诊断）、
> `core/runtime.mbt`（RenderPlan 报告面）、`core/sketch_{json,import,export,patch}.mbt`
> （互操作）。
>
> **状态约定**：`已落地` = 本仓库有代码与测试；`边界` = 本轮**未实现**，只有接口
> 形状或明确缺口，**不得依赖**；`outOfScope` = v1 明确不做。计划不写成既成事实。

## 0. 能力状态（先读这一节）

| 编号 | 主题 | v1 状态 | 证据 / 缺口 |
|---|---|---|---|
| R1 | 写面校验、lenient 载入、render 回退 | **已落地** | `vec_path_validate`（`core/vector.mbt:947`）与共享校验器 `validate_edit_kvs`（`core/edit.mbt:381`）；render 回退 `path_geometry_ok`（`core/svg.mbt:891`）；`place` 事务化：先 `validate_edit_kvs`（`core/project.mbt:396`）再 `insert_node`（`:434`）一次提交；`from_json_strict`（`core/doc_load.mbt:21`）；`Document::path_debts`（`core/vector.mbt:1692`）；`project_gate_check`（`decl/mbt.mbt:725`）与 `validate_for`（`:772`）合并 path 债务；`commit_and_render` 信封 `path_debt`/`path_debt_count`（`:1066-1093`）。测试：`R1: Document::path_debts 逐节点返回错误码且合法路径为空`、`R1: commit_and_render 信封带 path_debt 数组且空集为 []`、`R1: validate_for/project_gate_check debt_count 合并 path 债务且不重复计数`、`R1: path_debt 多画板顺序确定且 JSON 转义`、`R1: path 修复/清空后 path_debt 归零且 path_error 清空`、`R1: 非法/退化 path 渲染回退矩形且 render_svg 不新增返回通道`、`R4: place path 校验失败文档零变更（root 与 parent）`、`R4: place 合法 path 一次提交并记录 path_frame` |
| R2 | 严格十进制、坐标范围、A 参数、序列化 | **已落地** | `vec_number_parse`（`core/vector.mbt:245`）整串严格；路径扫描 `vec_read_number_strict`（`core/vector.mbt:95`）；`vec_scale_path_strict`（`core/vector.mbt:1301`）越界返回 `path_numeric_range:0`；用户面数值 op 走 `op_num_strict`（`core/ops.mbt:163`），`place` 位置槽 `parse_place_args`（`core/ops.mbt:198`）报 `place_invalid_arg:<token>`；collab `from_text_strict`（`core/collab.mbt:415`）；CLI `cli_num`（`cli/main.mbt:1601`）；MCP `extract_arg_num`（`mcp/main.mbt:1436`）；wasm `viz_num`（`wasm/main.mbt:1492`）；`edit_is_numeric_key`（`core/edit.mbt:428`）覆盖的 `update` 数值键严格；`edit_node` 遵循同一校验。A 的 `rot` 只要求有限（不再套用 ±1e6）；序列化 4 位小数裁尾零正确（`vec_fmt_num`，`core/vector.mbt:972`）。旧前缀解析 `parse_op_double`（`core/ops.mbt:126`）已无调用点。`core/interaction.mbt` 的 `spec_to_patch`（`core/interaction.mbt:663`）是受控内部格式（与 `patch_to_spec` 对称），非用户面数值入口。测试：`R2 vector: update 数值 12x/abc 报 invalid_number 且不落值`、`R2: create/template/move/copy/resize-canvas 12x/abc 报 invalid_number 且文档零变更`、`R2: parse_place_args 12x/abc 报 place_invalid_arg:<token>`、`R2: CLI create/move/copy/resize-canvas 数值 12x 返回 invalid_number`、`R2: MCP extract_arg_num/define_state 拒绝 12x 并返回 invalid_number`、`R2: DesignOp::from_text_strict 数值 12x 返回 invalid_number:<field>`、`R2: session_apply_agent op 数值 12x 走 invalid_number` |
| R3 | Z 后新子路径、canonical 闭合语义、字节稳定 | **已落地** | `vec_path_scan`（`core/vector.mbt:621-715`）含 Z 后开新子路径；`vec_subpaths_to_d`（`core/vector.mbt:1080-1145`）闭合末段省略；测试 `R3 vector: Z 后绘制命令开启新子路径（2 子路径、缩放不丢段）`、`R3 vector: canonical 二次解析字节稳定` |
| R4 | 仅 Rect 宿主、写事务、JSON 兼容 | **已落地** | `path_requires_rect:<kind>`、同批 w/h+path 原子与共享校验器 `validate_edit_kvs`（`core/edit.mbt:381`）；非 Rect 抑制：`node_call`（`decl/decltext.mbt:334`）、`query_node_json`（`core/project.mbt:664`）、`write_node_json`（`core/json.mbt:55`）；`path_error`（`core/node.mbt:105`）由 lenient 载入的 `vec_path_validate`（`core/doc_load.mbt:365-372`）写入并仅 Rect 输出（`path_error_out`，`core/json.mbt:111`）；`from_json_strict`（`core/doc_load.mbt:21`）；`place` 事务（`validate_edit_kvs`，`core/project.mbt:396`）。`Document::update_node`（`core/doc.mbt:106`）已标注 internal-only 低层写面（无校验）；用户面必须走 `edit_node` / `place_component` / `validate_edit_kvs` |
| R5 | 退化/越界/同向判定与诊断载体 | **已落地** | `vec_path_control_length`（`core/vector.mbt:1054`）/ `vec_path_out_of_frame`（`core/vector.mbt:1567`）/ `vec_path_compound_same_winding`（`core/vector.mbt:1601`）、`VectorIssue`（`core/norms.mbt:1477`）+ `vector_issues`（`core/norms.mbt:1515`）/`vector_issues_json`（`core/norms.mbt:1645`）；`Project::lint` 追加 `vector_issues`（`core/project.mbt:1001`，不截断），`Project::critique` 输出独立 `vector_issues` 数组（`core/critique.mbt:520`）；越界判定参照 authored frame（`path_frame_w`，`core/norms.mbt:1570`），缺失回退 solved rect。测试：`R5 vector: 退化判据（单点/零长/端点同控制点异）`、`R5 vector: path_out_of_frame 控制点 bbox 容差`、`R5: lint/critique 接线 vector_issues 且不截断` |
| R6 | provenance 与解析式缩放 | **已落地** | `NodeStyle` 字段 `path_frame_w`（`core/node.mbt:98`）/`path_frame_h`（`core/node.mbt:99`）/`sketch_oid`（`core/node.mbt:101`）/`source_class`（`core/node.mbt:103`）/`path_error`（`core/node.mbt:105`）；解析内核 `vec_path_in_frame`（`core/vector.mbt:1388`）、`node_effective_path`（`core/vector.mbt:1422`）、`vec_node_resolved_path`（`core/vector.mbt:1443`）；消费者：SVG `render_path_shape`（`core/svg.mbt:901`）、React `write_react_svg_path`（`core/export.mbt:1109`）、query `query_node_json`（`core/project.mbt:664`）、Sketch 导出 `vec_node_resolved_path`（`core/sketch_export.mbt:871`）与补丁 `vec_node_resolved_path`（`core/sketch_patch.mbt:1156`）；authored 不改写：`validate_edit_kvs`（`core/edit.mbt:381`）只按 frame 做越界校验，`resize_node`（`core/constraints.mbt:105`）不改 `style.path`；零尺寸写入拒绝 `invalid_number:w`（`core/edit.mbt:485`）；`.mbt.md` 往返 `generic_node`（`decl/decl.mbt:111`）与 `node_call`（`decl/decltext.mbt:334`）；非 path `provenance` 保留（`core/doc_load.mbt:375`）。测试：`R6: update/resize_canvas 不改写 authored path 仅 resolved 缩放`、`R6: query 输出 resolved path 与 path_frame`、`R6: .mvz.json 往返保留 path_frame/sketch_oid/source_class/path_error`、`R6: path provenance 字段 .mbt.md 往返`、`R6: SVG/React 使用 resolved path 且零尺寸 viewBox 可渲染`、`R6 vector: path 节点 w=0/h=0 写入被拒且文档零变更`、`R6 vector: 非 path 节点改宽不写 path_frame 且 canonical 字节不变` |
| R7 | `resize_canvas` 原子校验 | **已落地** | `resize_canvas`（`core/constraints.mbt:238-374`）；错误 `invalid_resize_size:<w>x<h>` / `invalid_resize_size:<node_id>`；测试 `R7 constraints: resize_canvas 0/负/非有限整次失败且原文档不变`、`R7 constraints: __free__ Fixed(0) 与非 path 0 合法、path 0 报 invalid_resize_size` |
| R8 | nonzero、React 内联 SVG、Sketch 复合路径 | **已落地** | SVG `fill-rule`/`clip-rule` nonzero（`render_path_shape`，`core/svg.mbt:901-984`；`write_paint_layer`，`core/svg.mbt:988-1195`）；React 内联 `<svg viewBox>`（`write_react_svg_path`，`core/export.mbt:1109-1156`）；Sketch 复合路径保留绕向（`sk_shape_group_path`，`core/sketch_import.mbt:775-830`）；w≠h oval 导出按 shapePath 上报 `sketch_oval_as_shape_path`（`core/sketch_export.mbt:591-603`）。测试 `R8/R9: svg path 各 paint 层同一 d、fill-rule/clip-rule=nonzero`、`R8/R9: react path 走内联 svg、fillRule/clipRule=nonzero、无 CSS path()`、`R8/R11: shapeGroup 复合路径保留绕向与点级圆角上报`、`R12: w≠h oval（含 shapeGroup 单 oval）导出 shapePath 上报 sketch_oval_as_shape_path` |
| R9 | path 作为所有 paint 层同一 `d` | **已落地** | `render_path_shape`（`core/svg.mbt:901-984`）、`write_react_svg_paint`（`core/export.mbt:916-1000`）；path 渐变 `userSpaceOnUse`（`collect_paint_defs` 的 `path_space`，`core/svg.mbt:617-695`）；`corner_radius` 不参与 path。测试 `R8/R9: svg path 各 paint 层同一 d、fill-rule/clip-rule=nonzero`、`R9: path 渐变 userSpaceOnUse，rect 渐变保持 objectBoundingBox`、`R9: path 混合模式 isolation 与描边默认宽度一致` |
| R10 | RenderPlan / PNG / 终端 | **已落地** | `RenderPlanReport`（`core/runtime.mbt:95`）、`render_plan_report`（`core/runtime.mbt:554`）、`rt_build_plan`（`core/runtime.mbt:571`）共用计划构建、`rt_walk`（`:625-682`）对 path 节点发直角 bbox `CmdRect`（radius=0.0）并登记 `render_plan_unsupported:<node_id>`；`RenderPlanReport::to_json`（`:766`），protocol 固定 `render_plan_report:v1`（`:102`）；`RenderPlan`（`core/runtime.mbt:81`）/`RenderCommand`（`core/runtime.mbt:72`）结构不变，无 `CmdPath`。PNG（`render_node_hires`）与终端（`draw_tree`）同样按 `vec_path_drawable` 判定 path 节点：直角 bbox、不应用 `corner_radius`、`stroke=none` 不补边（非 path 节点行为不变）。测试：`R10: render_plan_report 无 path 画板 unsupported 为 [] 且 to_json 结构稳定`、`R10: path 节点报告 render_plan_unsupported 清单且 CmdRect radius=0`、`R10: RenderPlanReport::to_json 各命令编码`、`R10: PNG path 节点直角 bbox、不吃 corner_radius、stroke=none 不补边`、`R10: 终端 path 节点直角 bbox 且 stroke=none 不补边` |
| R11 | Sketch 导入：oval/蒙版/零维 frame/点级圆角 | **已落地** | `sk_ellipse_subpath`（`core/sketch_import.mbt:861-920`）、`sk_has_clipping_mask`（`core/sketch_import.mbt:844-857`）与整组占位（`core/sketch_import.mbt:1112-1116`）、零维 frame 重建 `sk_points_bbox`（`core/sketch_import.mbt:944`）/`sk_layer_points_mapped_d`（`:1025`）、映射分支（`sk_layer_points_mapped_d`，`:1272-1312`）、正 frame 几何校验 `path_geometry_ok`（`core/sketch_import.mbt:1261`）、复合路径单点子路径不静默丢弃 `sk_shape_group_path`（`core/sketch_import.mbt:775-830`）、点级圆角检测 `sk_points_have_corner_radius`（`core/sketch_import.mbt:832`）、`source_class`（`core/sketch_import.mbt:1227`）与原稿层写回（`core/sketch_import.mbt:1741`）、重复 oid 上报 `sketch_duplicate_oid`（`core/sketch_import.mbt:1134`）。测试 `R11/R12: oval 导入 path 语义与导出 class`、`R11: hasClippingMask 整组降级为 Rect 占位`、`R11: shapeGroup 蒙版子层降级、key 用组名`、`R11: 零维 frame 的 path 按 bbox 重建`、`R11: 零维 frame 的 bbox 原点保留（非零 bbox min 不平移）`、`R11/TEST: 正 frame 退化 shapePath 丢 path 且只报 sketch_path_degenerate_frame`、`R12: 重复 do_objectID 上报 sketch_duplicate_oid 且节点 id 带 _1` |
| R12 | Sketch 导出/补丁/幂等 | **已落地** | 退化判据 `sk_subpath_drawable`（`core/sketch_export.mbt:558-564`）；`w==h` 正圆导出 `_class=oval`（`sk_export_node`，`core/sketch_export.mbt:721-982`）；shapeGroup 半径写子层（`sk_patch_apply_radius`，`core/sketch_patch.mbt:1415-1462`）；点级半径保留/lost（`sk_patch_apply_points`，`core/sketch_patch.mbt:1375-1410`）；baseline/current 比较（`sk_patch_path_changed`，`core/sketch_patch.mbt:1350-1374`）；`sketch_patch_path_unsupported`（`core/sketch_patch.mbt:1709-1716`）不重建 shapeGroup 非 curvePoint 子层；混合绕向 `sketch_path_compound_union`（`core/sketch_export.mbt:907`）；oid 账本 `SkOidLedger`（`core/sketch_json.mbt:856`）/`sk_ledger_derive_uuid`（`core/sketch_json.mbt:908`）；导出 raw `sketch_oid`（`core/sketch_export.mbt:759`）与全画板 `oid_ledger`（`core/sketch_export.mbt:1141`）；补丁 raw oid 匹配 `sk_patch_resolve_id`（`core/sketch_patch.mbt:1175-1247`）；原稿 oid 预登记 `sk_seed_archive_oids`（`core/sketch_patch.mbt:2138`）；`sketch_oval_as_shape_path`（`sk_note_oval_as_shape_path`，`core/sketch_export.mbt:591-603`）；resolved path `vec_node_resolved_path` 消费（`core/sketch_export.mbt:871`、`core/sketch_patch.mbt:1156`）。测试 `R12: 导出重复 oid 仅首个用 raw oid 其余回落派生 UUID`、`R12: 两轮导出/重导入 do_objectID 多重集相等`、`R12: sketch_patch 按 raw sketch_oid 匹配且重复 oid 保持 sk_dup1/sk_dup1_1 分配顺序`、`R12: 补丁物化复制节点复用 raw oid 回落派生 UUID`、`R12: shapeGroup 复合路径改宽后导出与补丁随 resolved 缩放`、`R12: 导入 shapePath 改宽后导出 points 随 resolved 缩放且未改节点 patch 不误判 changed`、`R12: symbol 展开克隆无 sketch_oid、不参与 duplicate 且 lossy 仅 1 条`、`R12: 原稿层 provenance source_class 语义与匿名层 sketch_oid 为空` |

---

## 1. 术语

| 术语 | 定义 |
|---|---|
| **authored path** | 写入并保存在 `NodeStyle.path` 的原始 SVG path data 字符串；坐标是**节点局部像素**（原点在节点左上，y 向下）。 |
| **frame** | 节点的 authored 尺寸（写入 path 时假定的 `w × h`），持久化为 `path_frame_w` / `path_frame_h`（`core/node.mbt:98`）。`0/0` = 未知（legacy），resolver 此时按 target 不缩放原样返回 authored。 |
| **resolved path** | `vec_node_resolved_path`（`core/vector.mbt:1443`）把 authored path 从 frame 解析到目标尺寸（solved rect 宽高）；SVG/React/query/Sketch 导出/补丁消费它。 |
| **solved rect** | `solve()` 后节点的画布绝对矩形（`Rect{x,y,width,height}`）。 |
| **子路径（subpath）** | 一个 `M` 起点 + 若干段 + 可选 `Z`。 |
| **控制多边形** | 直线段取两端点；三次曲线取 `P0→C1→C2→P1` 折线。退化判定用它而非端点距离（§7）。 |
| **canonical d** | 只含 `M/L/C/Z`、坐标 4 位小数裁尾零的确定性序列化（§5）。 |
| **hard write** | 用户/Agent 直接写入 path 的入口（本仓：`update` 与 `place` 的 `path=`，共走 `validate_edit_kvs`）。必须先校验，失败文档零变更。 |
| **lenient ingest** | 载入既有文档（`.mbt.md` / `.mvz.json` / history）时不因 path 失败而拒绝；保留原串，由 `Document::path_debts`（`core/vector.mbt:1692`）与 `path_error`（仅 Rect）报告。 |
| **path debt** | 载入面保留的非法/退化 path 的待偿还记录；`Document::path_debts()` 实时重算并返回 `PathDebt{node_id,error}` 数组（空 `[]`）。 |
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

### 2.3 严格数值面的当前覆盖

所有用户面数值入口均已改为整串严格解析（失败返回 `invalid_number:<field>` / `place_invalid_arg:<token>`，文档零变更）：

| 入口 | v1 行为 |
|---|---|
| `update` 的数值键（含 `w/h`） | **严格整串**（`edit_is_numeric_key`，`core/edit.mbt:428`；`vec_number_parse`）；`w/h` 还须 `0 ≤ v ≤ 1e6` |
| `path=` | **严格**（`vec_path_validate`） |
| `vec_scale_path_strict` | **严格**；失败 `Err`，禁止 `None ⇒ 原串` |
| `create` / `template` 的 `width/height` | **严格**：op 面 `op_num_strict`（`core/ops.mbt:163`）；CLI `cli_num`（`cli/main.mbt:1601`）；MCP `extract_arg_num`（`mcp/main.mbt:1436`） |
| `place` 的 `x/y/w/h` 位置槽 | **严格**：`parse_place_args`（`core/ops.mbt:198`）失败返回 `place_invalid_arg:<token>`；CLI/MCP 同源 |
| `place` 的 k=v `w/h`（`args`） | **严格**：`validate_edit_kvs` → `invalid_number:<field>`（path 节点拒绝 `0` 尺寸） |
| `move` / `copy` / `resize-canvas` / `state` | **严格**：`op_num_strict` → `invalid_number:<field>`（state 仅 `radius`/`font_size` 数值，非数值键不受影响） |
| `collab` op 规格 | **严格**：`DesignOp::from_text_strict`（`core/collab.mbt:415`）→ `invalid_number:<field>`；`merge_sessions_from_spec` 返回 error 信封 |
| MCP `place_component` / `resize_canvas` 数值参数 | **严格**：`extract_arg_num`（`mcp/main.mbt:1436`）→ `invalid_number:<key>` |
| wasm `session_event` / `session_apply_agent` | **严格**：`viz_num`（`wasm/main.mbt:1492`）；非法事件 spec 返回 `unknown_event`，op 数值走 `invalid_number:<field>` |
| `core/interaction.mbt` 的 `spec_to_patch`（`core/interaction.mbt:663`） | 内部受控格式（与 `patch_to_spec` 对称），数值键同样走 `vec_number_parse` 严格整串解析；非法 token 忽略该字段 |

> 不得在文档或工具描述中承诺未验证的错误串；`parse_op_double`（`core/ops.mbt:126`）已无调用点，仅作为遗留导出保留。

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
   - path 节点最终 Fixed 宽或高为 0 → `invalid_number:w` / `invalid_number:h`
     （判定顺序 w 先于 h；同批 `path=none` 清空后允许 0）；
   - `legacy` 文档里已存在的 `Hug + path` 可载入，诊断面报
     `vector_path_size_unsupported`（severity `debt`）；对这类节点写入新 path
     仍返回 `path_size_unsupported:hug`（最终状态仍是 Hug+path）；
   - **persisted frame（R6）**：同批 `w/h + path` 写 `path_frame_w/h` = 最终 Fixed
     尺寸（`final_w_spec` 选 final Fixed 尺寸，`core/edit.mbt:672`；非 Fixed 写 `0/0`）；
     清空 path 时 frame 归零、`path_error=""`（`edit_normalize_path` 清空分支，`core/edit.mbt:659`）。
   - **非同批尺寸变更**：`update w/h` 与 `resize_canvas` **不改写** authored
     `style.path` / `path_frame_*`；仅以 authored frame（缺失时旧 Fixed 宽高）做
     `vec_scale_path_strict` 越界校验（`size_mode_write` 分支，`core/edit.mbt:794-821`；
     `vec_scale_path_strict`（`core/constraints.mbt:217-225`）），越界返回
     `path_numeric_range:0`（`resize_canvas` 折算 `invalid_resize_size:<node_id>`）。
     resolved 由 `vec_node_resolved_path`（`core/vector.mbt:1443`）读时计算。
   - legacy `path_frame=0`：尺寸变更前 `path_frame_w`（`core/edit.mbt:495-510`）
     以旧 Fixed 宽高捕获为 frame；`path_frame_w`（`core/constraints.mbt:193-204`）按
     旧 Fixed 宽高作为 frame；resolver 在 frame 未知时原样返回 authored。
4. `stroke_width` / `stroke_dash` 是**节点像素**，不随 path 缩放重算。
5. 路径退化/越界判定以 authored frame（`path_frame_w`，`core/norms.mbt:1570`）为参照，
   缺失（≤0/非有限）时回退 solved rect；`vec_path_out_of_frame`（`core/vector.mbt:1567`）
   对 frame≤0 返回 true。

---

## 4. 规范化（canonical）

`vec_subpaths_to_d`（`core/vector.mbt:1080-1145`）的输出是唯一 canonical 形式：

1. 只产出 `M / L / C / Z`；`H/V/S/Q/T/A` 全部归一为 `L/C`。
2. 坐标统一 **4 位小数**、裁掉尾零；整数不带小数点；`-0` 输出为 `0`；
   序列化用 **Int64 定点**（`vec_fmt_num`，`core/vector.mbt:972`），**不得**复用 `paint_num` 的 32 位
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
   `R3 vector: canonical 二次解析字节稳定`）。
6. canonical 是确定性文本，可作为 `.mbt.md` / `.mvz.json` / Sketch 补丁的稳定比较基准。

---

## 5. 写面：hard write 与错误码

### 5.1 hard write 流程

`update <ab> <node> path=<d>` 与 `place ... path=<d>` 共用 `validate_edit_kvs`（`core/edit.mbt:381`）：

1. `trim` 后为空串或小写 `none` → **清除**（写 `""`），不做语法校验，也不做
   kind 检查（清空在任意 kind 上都允许）；同时 `path_frame_w/h=0`、`path_error=""`。
2. 非 Rect → `path_requires_rect:<kind>`。
3. `vec_path_validate(d)`（`core/vector.mbt:947`）：
   - 语法/命令/参数错误 → `path_invalid:<offset>`；
   - 坐标越界/指数越界/非有限 → `path_numeric_range:<offset>`；
   - 无段 → `path_degenerate:no_drawable_segment`；
   - 所有子路径控制多边形总长 ≤ `1e-6` → `path_degenerate:zero_length`。
4. `path=` 与 `Hug` 同时成立 → `path_size_unsupported:hug`（按最终有效状态判定：
   最后一个 `path` kv 决定是否有 path，最后一个 `w`/`width_mode`（`h`/`height_mode`）
   决定模式；`w=hug`/`h=hug` 与 `width_mode`/`height_mode=hug` 同权，与 k=v 顺序无关；
   同批 `path=none` 清空后允许 Hug）。
5. 路径节点最终 Fixed `w`/`h` 为 0 → `invalid_number:w` / `invalid_number:h`
   （`final_w_spec`，`core/edit.mbt:483-492`；w 先于 h）；同批 `path=none` 清空后允许 0。
6. 全部校验在 `update_node` / `insert_node` 之前完成；任一失败**文档零变更**（同批其它 k=v 也不落）。
7. 校验通过后：同批 `w/h + path` 时 `w/h` 分支不预缩放 path；path 按最终 frame
   落值（与 k=v 书写顺序无关），并写 `path_frame_w/h`、清空 `path_error`。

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
| `invalid_number:<field>` | 数值字段非严格十进制 / `w/h` 越界 / path 节点 0 尺寸（`w` 先于 `h`） | 零变更 |
| `invalid_scale_factor` | 缩放比例非有限或 ≤0 | 内部错误（strict 缩放） |
| `invalid_resize_size:<w>x<h>` | `resize_canvas` 新尺寸非有限/≤0/>1e6 | 整次失败，原文档不变 |
| `invalid_resize_size:<node_id>` | 重排后节点尺寸非法、路径缩放越界，或 path 节点 solved 尺寸 ≤0 | 整次失败，原文档不变 |
| `invalid_old_size` | `resize_canvas` 时原画板尺寸已非法 | 整次失败，原文档不变 |
| `place_unknown_key:<key>` | `place` k=v 未知键（`validate_edit_kvs` 的 `unknown_prefix`） | 零变更（不插入节点） |
| `place_invalid_arg:<token>` | `place` 位置参数/尾部 token 非严格十进制或语法错误（`parse_place_args`） | 零变更（不插入节点） |

### 5.2 已落地 / 未落地的写面

| 写面 | v1 状态 |
|---|---|
| `update path=` | **已落地**（含非 Rect、退化、越界、Hug、零尺寸、同批原子、`path_error` 清空） |
| `place … path=…` | **已落地（事务化）**：`validate_edit_kvs`（`core/project.mbt:396`）先在节点副本校验全部 k=v（`place_unknown_key:` 前缀），通过后才 `insert_node`（`core/project.mbt:434`）一次提交；path 校验失败不插入节点、文档零变更；同批写 path 记录 `path_frame_w/h` |
| `Document::from_json_strict` | **已落地**（`core/doc_load.mbt:21`）：非 Rect 带 path → `path_requires_rect:<kind>`；Rect 非空 path 经 `vec_path_validate` 失败 → 原错误码；合法 Ok 且所有节点 `path_error=""`。lenient `Document::from_json`（`core/doc_load.mbt:12`）保留非法 Rect 原串并写 `path_error`（`vec_path_validate`，`core/doc_load.mbt:365-372`） |
| `Document::update_node` | **已标注 internal-only**：低层写面无校验（`core/doc.mbt:106` 注释明示只供引擎内部构造/克隆）；用户面必须走 `Project::edit_node`（`core/edit.mbt:832`）/`Project::place_component`（`core/project.mbt:280`）/`validate_edit_kvs`（`core/edit.mbt:381`） |
| canonical / `query_nodes` / `Document::to_json` 的非 Rect 抑制 | **已落地**：`node_call`（`decl/decltext.mbt:334`）非 Rect 不发 path、`none` 归一为空；`query_node_json`（`core/project.mbt:664`）非 Rect 输出 `""` 且输出 resolved path；`write_node_json`（`core/json.mbt:55`）非 Rect 输出 `""` |
| `path_error` / `path_debts` / `path_debt` 计数 | **已落地**：`path_error` 字段仅 Rect 持久化/输出（`core/json.mbt:111`、`core/project.mbt:759`），编辑清空或合法写入重置为 `""`（`core/edit.mbt:668`）；`Document::path_debts`（`core/vector.mbt:1692`）实时重算；`project_gate_check`（`decl/mbt.mbt:725`）与 `validate_for`（`decl/mbt.mbt:772`）合并债务；`commit_and_render` 信封新增 `path_debt`（`[{node,error}]`，空 `[]`）与 `path_debt_count`（= 数组长度），`debt` = 基础 gate debt + `path_debt_count`（`decl/mbt.mbt:1066-1093`） |

> **载入面（lenient）**：`.mbt.md` canonical、`.mvz.json`、history 与 Sketch 导入
> 都允许带着非法 path 载入；渲染回退矩形，诊断由 `vector_issues` 报告，债务由
> `path_debts`/`path_debt` 暴露。v1 **不会**自动清洗或迁移 legacy path；只有
> 用户/Agent 显式清空（`path=none`）或改写才消除（同时清空 `path_error`）。

---

## 6. 几何判定与诊断

### 6.1 判据（`core/vector.mbt`）

| 判据 | 定义 |
|---|---|
| **退化** | 所有子路径的控制多边形长度之和 ≤ `1e-6`。单点、零长直线、`M 0 0 Z` 退化；端点相同但控制点不同的三次曲线**不**退化。 |
| **越界** | 控制点包围盒（端点 + 两个控制点）与 `[0,w]×[0,h]` 比较，容差 `stroke_width/2 + 1px`；只报不裁剪。参照 frame = `path_frame_w/h`（有限且 >0），缺失回退 solved rect；frame≤0 直接判越界（`vec_path_out_of_frame`，`core/vector.mbt:1567`）。 |
| **同向复合** | 多子路径面积同号，且一个 bbox 包含另一个；只报，不修。 |
| **frame 未知** | path 节点在 `solve()` 中无 rect（solved rect 缺失）。 |
| **paint 非法** | path 节点（Rect + 非空 path）的可见 paint 的 `alpha/angle/cx/cy/radius/stop.offset/stop.alpha` 任一非有限。 |

### 6.2 诊断载体与 rule 集合

`VectorIssue`（`core/norms.mbt:1477`）与
`vector_issues`（`core/norms.mbt:1515`）/`vector_issues_json`（`core/norms.mbt:1645`）。
空集输出 `[]`。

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
  把 vector 规则追加到返回数组末尾（`vector_issues`，`core/project.mbt:1001`，完整、不截断）；
  `Project::critique` 输出独立的 `vector_issues` 字段（`vector_issues`，`core/critique.mbt:520`，与 `lint_json` 同构），
  不占用 10 维结果。
- `render_svg` **不接收也不返回**诊断；只回退矩形。
- `vector_path_paint_invalid` 正例：宽松载入的 JSON/宿主直接构造可携带非有限 paint
  （如超长指数 angle 溢出为 inf），由 `R6: vector_path_paint_invalid 正例（非有限 angle）`
  锚定；文本 DSL 写面仍拒绝此类输入。

---

## 7. 闭合、winding 与填充

1. **v1 唯一填充语义是 `nonzero`**。不支持 `evenodd`，也不接受 `fill-rule` 用户输入。
2. SVG / HTML：
   - 填充 path 显式写 `fill-rule="nonzero"`；
   - `clipPath` 内的 path 显式写 `clip-rule="nonzero"`（`fill-rule` 对裁剪不生效）。
3. React：
   - **禁止** `clip-path: path(...)` CSS；
   - path 节点用内联 `<svg viewBox="0 0 w h" preserveAspectRatio="none">` 承载
     `fill`/`stroke`/渐变/图片/pattern/clipPath（`write_react_svg_path`，`core/export.mbt:1109-1156`）；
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
| SVG（`render_svg`） | **完整** | 同一 `d` 服务 solid/linear/radial/image/tile；描边单独 path；渐变 `gradientUnits="userSpaceOnUse"`（局部 `0..w/0..h`，取自 solved rect）；消费 resolved path（`render_path_shape`，`core/svg.mbt:901`）；返回类型仍是 `String`（无诊断通道） |
| HTML | **完整** | 由 SVG 继承 |
| React（`export_react`） | **完整** | 内联 `<svg>`；`viewBox` + 100% 尺寸；`fillRule/clipRule=nonzero`；消费 resolved path（`write_react_svg_path`，`core/export.mbt:1109`） |
| PNG（`playground/render2.mbt`） | **bbox 降级** | 只画节点 bbox：path 节点**直角 bbox、不应用 `corner_radius`、`stroke=none` 不补边**（`render_node_hires`，`playground/render2.mbt:482-545`）；非 path 节点保持圆角与默认描边 |
| 终端 ANSI（`playground/canvas.mbt`） | **bbox 降级** | 只画节点 bbox（`draw_document`，`playground/canvas.mbt:294`），path 节点无边框（`stroke=none` 不补边），平面代表色 |
| `RenderPlan` | **bbox 降级** | path 节点发**直角 bbox `CmdRect`（radius=0.0）**（`rt_walk`，`core/runtime.mbt:625-682`）；`CmdPath` 不存在 |

纪律：

- **v1 矢量一致性只承诺 SVG / HTML / React**；PNG/terminal 不承诺矢量几何。
- `RenderPlan` 结构（`pub(all) RenderPlan`，`core/runtime.mbt:81`）与
  `RenderCommand` 枚举（`core/runtime.mbt:72`）**不修改**。报告面已落地：
  `render_plan_report()`（`core/runtime.mbt:554`）返回 `RenderPlanReport`（`core/runtime.mbt:95`），
  `plan` 与 `render_plan()` 同源（`rt_build_plan`，`core/runtime.mbt:571`），
  `unsupported` 按树遍历序列入 `render_plan_unsupported:<node_id>`（无 path 节点为 `[]`），
  `protocol` 固定 `render_plan_report:v1`（`core/runtime.mbt:102`）；`RenderPlanReport::to_json`（`core/runtime.mbt:766`）输出规范 JSON（空集合 `[]`、命令编码固定）。
- **PNG/terminal 的 path 行为（已落地）**：path 直角 bbox、不应用
  `corner_radius`、`stroke=none` 不补边；非 path 节点保持既有圆角/默认描边。
  与 SVG/HTML/React 的区别仅是 path 几何降级为 bbox（不做矢量光栅化）。
- path 节点的文本标签仍发 `CmdText`；命中仍用 bbox。
- **legacy `path_frame=0`**：resolver 原样返回 authored；SVG 与 React 都按 authored
  坐标输出同一 `d`（React `viewBox` 为 solved 尺寸，仍会按外框缩放空间坐标，但
  不再出现解析器层面的额外缩放）。带已知 `path_frame` 的节点由
  `vec_node_resolved_path` 统一解析。

---

## 9. Sketch 映射

### 9.1 导入（`core/sketch_import.mbt`）

| Sketch 图层 | v1 落点 | lossy |
|---|---|---|
| `oval`，`w == h`（±0.01） | `Rect` + `corner_radius = w/2`；`source_class="oval"`、`sketch_oid=原 do_objectID` | 无 |
| `oval`，`w ≠ h` | `Rect` + 四段三次闭合 path（`kappa = 0.5522847498`，frame 即外接框，误差 <0.03%）；**禁止** `min(w,h)/2` 胶囊近似；`source_class="oval"`、`path_frame_w/h`=导入后尺寸 | 无（导出按 shapePath 时上报 `sketch_oval_as_shape_path`，见 9.2） |
| 方形圆角矩形 | `Rect` + `fixedRadius`；**不得**误判 `oval` | 无 |
| `shapePath` / `line` / `triangle` / `polygon` / `star` | `Rect` + `style.path`（curvePoint → M/L/C/Z；A 转三次）；`source_class="shapePath"` | 点级 `cornerRadius>0` → `sketch_path_corner_radius` |
| `shapeGroup` 单 rectangle/oval 子层 | 按原生 `rectangle`/`oval` 语义落 `Rect`（对齐组 frame）；w≠h oval 同上转 path；`source_class` 取子层类（oval/rectangle） | 无 |
| `shapeGroup` 多子层（全部可轮廓化：curvePoint，或 radius=0 的 rectangle/oval） | **保留 compound path**（子路径顺序/绕向，不拆节点、不做布尔 union）；`source_class="shapeGroup"` | 点级圆角 → `sketch_path_corner_radius` |
| `shapeGroup` 含圆角 rectangle / 不可轮廓化子层、差集/交集 | bbox `Rect` 占位 | `sketch_shape_unsupported` |
| 组 / `shapeGroup` 带 `hasClippingMask`/`clippingMaskMode` | **整组降级为 bbox `Rect`**：`children=[]`、不导入任何子层（含蒙版层）、无 path/圆角 | `sketch_clipping_mask_unsupported: <组名>`（用组名，不是蒙版层名） |
| path 类图层 frame 任一维为 0 | 按 curvePoint 真实 bbox 建 frame：节点原点 = 原 frame 原点 + bbox min（保持绝对位置），尺寸 = bbox；某维 bbox 为 0 但有可绘制段 → 该维置 `1 × scale`（顶层通常 1px）、坐标映射到 0.5；无段 → 丢 path 落 `Rect` | `sketch_path_degenerate_frame: <name>`（单键） |
| path 类图层 frame 为正但轮廓退化（单点/零长） | 丢 path 落 `Rect` 占位（render 只会回退矩形） | `sketch_path_degenerate_frame: <name>`（单键，不再追加 `sketch_shape_unsupported`） |
| 原稿层重复 `do_objectID` | 节点 id 仍按 `_1`/`_2` 后缀去重；原始 oid 写入 `sketch_oid` | 重复第 2 次恰好上报一条 `sketch_duplicate_oid: <oid>`（第 3+ 次不重复；克隆不参与） |

provenance 规则：

- **原稿层**（`sym.ns==""`）写 `sketch_oid = 原始 do_objectID`、`source_class = 有效来源类`
  （`source_class`，`core/sketch_import.mbt:1227-1246`；`sketch_oid` 写回，`core/sketch_import.mbt:1737-1754`）。
- **克隆节点**（symbol 展开）`sketch_oid=""`、`source_class=""`（不参与 duplicate / 导出 raw oid /
  补丁匹配；测试 `R12: symbol 展开克隆无 sketch_oid、不参与 duplicate 且 lossy 仅 1 条`）。
- **path 节点**（含克隆）写 `path_frame_w/h` = 导入后最终节点尺寸（零维 frame 用 bbox 重建后的
  w/h）；非 path 节点保持 `0/0`。

### 9.2 导出 / 补丁（`core/sketch_export.mbt`、`core/sketch_patch.mbt`）

| MoonViz | Sketch | 规则 |
|---|---|---|
| `Rect` + `path=""` | `rectangle` | frame、`fixedRadius`、style |
| `Rect` + 单轮廓 path | `shapePath` | frame、points、`isClosed`、`pointRadiusBehaviour=1`；points 由 resolved path（`vec_node_resolved_path`，`core/sketch_export.mbt:871`）按目标 frame 归一化 |
| `Rect` + 多子路径 | `shapeGroup` | 每子路径一个 `shapePath`；`booleanOperation=0`；组承载 style |
| 非法 / 退化 path | `rectangle` 占位 | `sketch_path_export_unsupported` |
| 正圆（`path` 为空 + `w==h` + 满半径） | `_class=oval` | 不写 `fixedRadius` |
| 混合绕向复合路径 | `shapeGroup` union | `sketch_path_compound_union`（洞可能被填实，**不**归一化） |
| `source_class=="oval"` 且 `w≠h` 的 path 节点导出 shapePath | `shapePath` | 追加 `sketch_oval_as_shape_path: <name>`（`sk_note_oval_as_shape_path`，`core/sketch_export.mbt:591-603`）；`w==h` 正圆导出 oval 不报；shapeGroup 单 rectangle 不报 |

补丁规则：

1. **shapeGroup / oval 半径**：单 rectangle 子层写子层 `fixedRadius`，组层删除
   `fixedRadius`；单 oval 的隐式半径 `= min(w,h)/2`，`corner_radius` 与之在 `1e-6`
   内为 no-op；顶层 `oval` 图层同理（隐式半径 `min(w,h)/2` 为 no-op，其它半径
   无法在 oval 上表达）；非隐式半径、多子层、无唯一目标 →
   `sketch_patch_radius_unsupported:<name>`，不写组层（`sk_patch_apply_radius`，
   `sk_patch_apply_radius`，`core/sketch_patch.mbt:1415-1462`）。
2. **点级 `cornerRadius`**：仅在与 baseline 不同时重写 points。baseline = 由原稿
   points + 原稿 frame 按 `rw/lfw`、`rh/lfh` 重算并 canonicalize 后的子路径；
   current = resolved path（authored 按 `path_frame` 解析到 rw/rh）经 canonicalize；
   两侧按 1e-3 几何容差比较（`sk_patch_path_changed`，`core/sketch_patch.mbt:1350-1374`；
   闭合子路径末点重复起点时 canonical 省略回到起点的直线段，未编辑不得误判 changed）。
   点数不变按索引保留未编辑点半径；点数变化/无法映射写 0 并报
   `sketch_patch_point_radius_lost`（`sk_patch_apply_points`，`core/sketch_patch.mbt:1375-1410`）；
   baseline 不可判定报 `sketch_patch_baseline_unknown` 且不重写。**禁止**无条件写 0。
3. **shapeGroup 子层形状**：子层不是 curvePoint（rectangle/oval）或子路径数与
   子层数不等时**不得重建** shapePath 子层（会改写子层类型/oid/未知字段，并覆盖
   半径补丁刚写入的子层 `fixedRadius`）；保留原稿 layers/points，只报
   `sketch_patch_path_unsupported`（`core/sketch_patch.mbt:1709-1716`）。
   shapeGroup 复合路径的 resolved path 消费见 `sk_patch_points_json`（`core/sketch_patch.mbt:1144`）
   与 `vec_node_resolved_path`（`core/sketch_patch.mbt:1156`）及 shapeGroup 分支
   （`vec_node_resolved_path`，`core/sketch_patch.mbt:1613`）。
4. **oid 映射**：原稿层持久化 raw `sketch_oid`（`core/node.mbt:101`）。导出用
   `SkOidLedger`（`core/sketch_json.mbt:856`）/`sk_ledger_derive_uuid`（`core/sketch_json.mbt:908`）保证归档内 `do_objectID` 唯一：raw `sketch_oid` 仅首个
   持有者使用（`sketch_oid`，`core/sketch_export.mbt:759`），缺失或冲突回落派生 UUID；
   全画板与 page/document 共享同一账本（`oid_ledger`，`core/sketch_export.mbt:1141`）。
   导入重复 `do_objectID` 上报 `sketch_duplicate_oid`（`core/sketch_import.mbt:1134`）；
   补丁按 raw oid 回写匹配（`sk_patch_resolve_id`，`core/sketch_patch.mbt:1175-1247`），
   并先登记原稿归档全部 oid（`sk_seed_archive_oids`，`core/sketch_patch.mbt:2138`）
   避免物化节点复用原稿 oid。
5. **两轮幂等（E1/E3 oid 多重集相等）**：**已落地并验证**（测试
   `R12: 两轮导出/重导入 do_objectID 多重集相等`、`R12: 导出重复 oid 仅首个用 raw oid 其余回落派生 UUID`、
   `R12: 补丁物化复制节点复用 raw oid 回落派生 UUID`）。

### 9.3 v1 明确不支持

- 布尔差集/交集/精确 union；shapeGroup 只做 compound path / union 近似。
- 剪切蒙版的真实裁剪（只识别并 bbox 占位）。
- 逐点/逐角圆角建模；只报 `sketch_path_corner_radius` / `sketch_patch_point_radius_lost`。
- `evenodd` / 任意 windingRule（固定 nonzero）。

---

## 10. 测试锚点

全部为结构断言；**不做像素差异对比**（PNG 像素/终端字符断言为采样点断言，不是全图 diff）。

| 主题 | 文件 : 测试名 |
|---|---|
| 语法/规范化/弧 | `core/vector_wbtest.mbt`：`vector: SVG path 相对/平滑/二次命令归一到 MLCZ 且可再解析`、`vector: 椭圆弧 A 转三次贝塞尔并可结构化导出`、`vector: 隐式重复命令（裸坐标对）按上一命令解析`、`vector: path 点集互转保持端点与控制柄`、`vector: 闭合路径末点回起点不产生重复点`、`vector: 缩放路径保持轮廓语义`、`R6/R1 vector: canonical 小数位不被尾零裁剪缩小（0.5/12.34/0.0068）`、`R1/R2 vector: 首个命令必须是 M（Z 开头报 path_invalid）；A 的 rot 不受坐标上限限制` |
| hard write / 非 Rect / 原子 | `core/vector_wbtest.mbt`：`R1/R4 vector: hard write 拒绝非法/退化/越界 path 且文档零变更`、`R4 vector: 非 Rect path 写入返回 path_requires_rect 且不落字段`、`R1/R6 vector: 同批 w/h + path 按最终 frame 解释且失败全回滚`、`R6 vector: path 节点 hard write 禁止 Hug（清空同批可改 Hug）`、`R6 vector: path 节点 w=0/h=0 写入被拒且文档零变更`、`R6 vector: 非 path 节点改宽不写 path_frame 且 canonical 字节不变` |
| 数值严格性 | `core/vector_wbtest.mbt`：`R2 vector: 1e300/1e400/1e800000000 拒绝且不输出 214748.3647`、`R2 vector: 紧凑 flag 0110、rx/ry=0 退化直线、负半径报错`、`R2 vector: vec_scale_path strict 解析失败返回 Err 而非原串`、`R2 vector: update 数值 12x/abc 报 invalid_number 且不落值`；`core/ops_registry_wbtest.mbt`：`R2: create/template/move/copy/resize-canvas 12x/abc 报 invalid_number 且文档零变更`、`R2: parse_place_args 12x/abc 报 place_invalid_arg:<token>`、`R2: state 非数值键不受严格解析影响`；`cli/main_test.mbt`：`R2: CLI create/move/copy/resize-canvas 数值 12x 返回 invalid_number`、`R2: CLI state gap=12x 报 invalid_number:gap 且非数值键保留`；`mcp/main_wbtest.mbt`：`R2: MCP extract_arg_num/define_state 拒绝 12x 并返回 invalid_number`；`core/collab_wbtest.mbt`：`R2: DesignOp::from_text_strict 数值 12x 返回 invalid_number:<field>`、`R2: merge_sessions_from_spec 数值非法返回 error 信封`；`wasm/contract_test.mbt`：`R2: session_event 非法数值 spec 返回 unknown_event 且会话不变`、`R2: session_apply_agent op 数值 12x 走 invalid_number` |
| Z / canonical | `core/vector_wbtest.mbt`：`R3 vector: Z 后绘制命令开启新子路径（2 子路径、缩放不丢段）`、`R3 vector: 闭合末段直线省 Z、末段三次曲线保留、M 0 0 Z 判退化`、`R3 vector: canonical 二次解析字节稳定` |
| 几何判定 | `core/vector_wbtest.mbt`：`R5 vector: 退化判据（单点/零长/端点同控制点异）`、`R5 vector: path_out_of_frame 控制点 bbox 容差`、`R5 vector: compound_same_winding 同向嵌套只报不修`、`R6 vector: frame<=0 的 out_of_frame 返回 true` |
| frame / provenance / Hug / resize | `core/vector_wbtest.mbt`：`R6 vector: unknown path_frame 不缩放、双轴映射语义`、`R2 vector: 缩放后越界必须 Err 且 update/resize 原子失败`、`R7 constraints: resize_canvas 0/负/非有限整次失败且原文档不变`、`R7 constraints: __free__ Fixed(0) 与非 path 0 合法、path 0 报 invalid_resize_size`；`core/project_wbtest.mbt`：`resize_canvas：stretch 约束同步缩放矢量 path（R6 resolved 缩放）`、`R4: from_json_strict 拒绝非法/非 Rect path 且 lenient 记录 path_error`、`R4: query_nodes/to_json 对非 Rect 抑制 path 且 none 归一为空`、`R4: place path 校验失败文档零变更（root 与 parent）`、`R4: place 合法 path 一次提交并记录 path_frame`、`R4: place 与 update 共享 tokens 解析 fill/text_color 一致`、`R6: update/resize_canvas 不改写 authored path 仅 resolved 缩放`、`R6: query 输出 resolved path 与 path_frame`、`R6: path 节点 update w=0/h=0 返回 invalid_number 且文档零变更`、`R6: 修复/清空 path 后 path_error 清空`、`R6: .mvz.json 往返保留 path_frame/sketch_oid/source_class/path_error`；`decl/mbt_wbtest.mbt`：`R6: path provenance 字段 .mbt.md 往返`、`R6: generated generic_node 形状静态调用编译`、`R1: commit_and_render 信封带 path_debt 数组且空集为 []`、`R1: validate_for/project_gate_check debt_count 合并 path 债务且不重复计数`、`R1: path_debt 多画板顺序确定且 JSON 转义`、`R1: path 修复/清空后 path_debt 归零且 path_error 清空`；`decl/decl_wbtest.mbt`：`R4: 非 Rect 节点 canonical 抑制 path 且 none 归一为空`、`R6: generated generic_node 形状静态调用编译（白盒）` |
| 渲染 | `core/export_wbtest.mbt`：`R1: 非法/退化 path 渲染回退矩形且 render_svg 不新增返回通道`、`R8/R9: svg path 各 paint 层同一 d、fill-rule/clip-rule=nonzero`（solid/渐变/图片/tile pattern）、`R9: path 渐变 userSpaceOnUse，rect 渐变保持 objectBoundingBox`、`R8/R9: react path 走内联 svg、fillRule/clipRule=nonzero、无 CSS path()`（含 tile pattern）、`R9: path 混合模式 isolation 与描边默认宽度一致`、`R6: SVG/React 使用 resolved path 且零尺寸 viewBox 可渲染` |
| RenderPlan（R10） | `core/runtime_wbtest.mbt`：`R10: render_plan_report 无 path 画板 unsupported 为 [] 且 to_json 结构稳定`、`R10: path 节点报告 render_plan_unsupported 清单且 CmdRect radius=0`、`R10: RenderPlanReport::to_json 各命令编码` |
| 诊断 | `core/norms_wbtest.mbt`：`R5: vector_issues 规则/严重度独立于 norm_issues`、`R5: vector_issues 不截断到 8 条`、`R6: 零尺寸 legacy path 由 vector_issues 报 out_of_frame`、`R1: Document::path_debts 逐节点返回错误码且合法路径为空`；`core/vector_wbtest.mbt`：`R5: lint/critique 接线 vector_issues 且不截断` |
| Sketch | `core/sketch_json_wbtest.mbt`：`R11/R12: oval 导入 path 语义与导出 class`、`R11: hasClippingMask 整组降级为 Rect 占位`、`R11: shapeGroup 蒙版子层降级、key 用组名`、`R11: 零维 frame 的 path 按 bbox 重建`、`R11: 零维 frame 的 bbox 原点保留（非零 bbox min 不平移）`、`R8/R11: shapeGroup 复合路径保留绕向与点级圆角上报`、`R12: shapeGroup 半径补丁写子层且组层无 fixedRadius`、`R12: 未改 path 保留点级圆角、改 path 无法映射报 lost`、`R12: 闭合重复起点 baseline 不误判 changed`、`R12: shapeGroup 非 curvePoint 子层不重建、保留原稿并上报`、`R12: 顶层 oval 非隐式半径上报 sketch_patch_radius_unsupported`、`R12: 退化 path 导出矩形占位并上报`、`R12: 单 oval shapeGroup 隐式半径 no-op`、`R12: 重复 do_objectID 上报 sketch_duplicate_oid 且节点 id 带 _1`、`R12: 导出重复 oid 仅首个用 raw oid 其余回落派生 UUID`、`R12: 两轮导出/重导入 do_objectID 多重集相等`、`R12: w≠h oval（含 shapeGroup 单 oval）导出 shapePath 上报 sketch_oval_as_shape_path`、`R12: symbol 展开克隆无 sketch_oid、不参与 duplicate 且 lossy 仅 1 条`、`R12: sketch_patch 按 raw sketch_oid 匹配且重复 oid 保持 sk_dup1/sk_dup1_1 分配顺序`、`R12: 导入 shapePath 改宽后导出 points 随 resolved 缩放且未改节点 patch 不误判 changed`、`R12: shapeGroup 复合退化只报 sketch_path_degenerate_frame 单键`、`R11/TEST: 正 frame 退化 shapePath 丢 path 且只报 sketch_path_degenerate_frame`、`R11/TEST: 正 frame 复合 shapeGroup 退化只报单键`、`R12: 原稿层 provenance source_class 语义与匿名层 sketch_oid 为空`、`R12: 补丁物化复制节点复用 raw oid 回落派生 UUID`、`R12: shapeGroup 复合路径改宽后导出与补丁随 resolved 缩放`、`sketch: 补丁按导入规则反查重复 do_objectID 的 _1 后缀`、`sketch: shapePath 自由路径导入、渲染与导出往返`、`sketch: shapeGroup 多路径并集导入为复合路径且导出可回读`、`sketch: 补丁按 style.path 回写 shapePath 点集`、`sketch: 节点改宽时路径按比例缩放`、`sketch: 复合路径 shapeGroup 补丁逐子路径回写`、`sketch: 页面根自由图层（无 artboard）补丁原地回写` |

---

## 11. 边界与 outOfScope（不得写成既成事实）

### 11.1 本轮未实现（边界）

无。上一轮遗留四项已全部关闭（证据见 §0/§8/§10 与下列测试）：

1. `Document::update_node` 已标注 internal-only 低层写面（`core/doc.mbt:106`）。
2. R10 PNG/终端 path 降级：路径直角 bbox、不应用 `corner_radius`、`stroke=none` 不补边，并有采样点断言（`R10: PNG path 节点直角 bbox…`、`R10: 终端 path 节点直角 bbox…`）。
3. legacy `path_frame=0`：resolver 原样返回 authored，SVG/React 输出同一 `d`（`R6: legacy path_frame=0 时 SVG/React 输出同一 authored d`）。
4. `vector_path_paint_invalid` 正例测试已落地（`R6: vector_path_paint_invalid 正例（非有限 angle）`）。

已关闭项（不再是边界，证据见 §0 与 §10）：R1 的 `place` 事务 / `from_json_strict` / `Document::path_debts` / `path_debt` 信封；R2 通用数值严格化；R4 非 Rect 抑制 / `path_error`；R6 provenance 字段与读时 resolver；R10 `RenderPlanReport` / `render_plan_report`（`core/runtime.mbt:554`） / `render_plan_unsupported` / `RenderPlanReport::to_json`（`core/runtime.mbt:766`）；R12 raw `sketch_oid` 持久化、两轮 oid 幂等、`sketch_duplicate_oid`、`sketch_oval_as_shape_path`；`scripts/check-vector-doc-parity.mjs` 已作为 CI 门（`.github/workflows/ci.yml:94`）锁定声明面。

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

1. **写面**：走 `validate_edit_kvs`（`kind=Rect` + `vec_path_validate` + Hug + 零尺寸 + frame 捕获），
   在副本上完成全部校验后再一次提交（`edit_node`/`place_component`）；失败返回 §5 的
   错误码，文档零变更；`place` 保留 `place_unknown_key:` 前缀。
2. **载入面**：非法 path 不得 panic、不得拒绝整份文档；lenient `from_json` 保留原串并写
   `path_error`（仅 Rect），债务由 `Document::path_debts()` / `path_debt` 暴露；
   `from_json_strict` 直接拒绝非法/非 Rect path。不得静默清洗。
3. **渲染面**：所有可见 paint 层复用同一 `d`；填充/裁剪显式 `nonzero`；path 不吃
   `corner_radius`；消费 `vec_node_resolved_path`；非法/退化回退矩形且不新增返回通道；
   PNG/终端按 `vec_path_drawable` 判定 path 节点：直角 bbox、不应用 `corner_radius`、
   `stroke=none` 不补边。
4. **诊断面**：用 `vector_path_*` rule，不并入 `norm_issues`；写错误串保持
   `path_invalid:<offset>` 前缀；越界参照 authored frame。
5. **Sketch**：compound path 保留子路径顺序/绕向；任何降级必须进 `lossy`（空集 `[]`），
   不得静默 union 或归一化绕向；provenance（`sketch_oid`/`source_class`/`path_frame_w/h`）
   持久化且克隆节点不携带；导出/补丁经 `SkOidLedger` 保持 oid 唯一，新 lossy 键
   `sketch_duplicate_oid`、`sketch_oval_as_shape_path` 保持上报。

---

## 12. 相关文档

- [10-render-pipeline.md](10-render-pipeline.md) 渲染后端与 RenderPlan
- [14-sketch-interop.md](14-sketch-interop.md) Sketch 导入/导出/补丁
- [02-mbtmd-format.md](02-mbtmd-format.md) `.mbt.md` 文法与节点属性表
- [03-scene-graph.md](03-scene-graph.md) 场景图与 `NodeStyle`
