# Sketch 文件格式互操作（调研稿）

> 状态：**v1 已实现（2026-12-09）**。已按统一设备类模型落地：
> `core/sketch_archive.mbt`（ZIP/JSON/限额/路径校验）、`core/sketch_json.mbt`
> （字段/颜色/样式/UUID）、`core/sketch_import.mbt`（artboard/group/text/rect/
> oval/bitmap/flow → Project）、`core/sketch_override.mbt`（symbol override
> 路径解析/shared style/swap，导入侧）、`core/sketch_recognize.mbt`（组件/交互候选）、
> `core/sketch_export.mbt`（Project → v123 archive，确定性 UUID/条目序）、
> `core/sketch_patch.mbt`（原稿 JSON 合并回写，保留未知字段）；CLI
> `sketch-import-b64` / `sketch-inspect-b64` / `sketch-export-b64` /
> `sketch-patch-b64`；MCP `import_sketch` / `export_sketch` / `patch_sketch`；
> SDK `@sdk.import_sketch` / `export_sketch` / `inspect_sketch` / `patch_sketch`。
>
> v1 已支持：artboard、group、text、rectangle/oval、bitmap（data URL）、tap flow、
> 背景色、`fills[]` 全量 paint 栈（多填充、N-stop 线性/径向渐变、图案图片、
> 每层 alpha/blend、disabled）与描边/圆角/透明度/可见性、ZIP 限额与路径穿越拒绝、
> `design_spec` 识别与令牌落库、组件/状态识别、`isFlowHome` 入口板识别与导出回写、
> 原稿补丁回写（flow/未知字段/新增删除、既有 bitmap 换图、fill 栈按索引合并）、
> 确定性导出。
> symbol 实例（本轮）：跨页 master 索引、实例 `scale`、**路径感知
> `overrideValues`**（文本/图片/显隐/颜色/文本样式/图层样式/嵌套 symbol swap，
> 路径从 master 直接子层开始，单段隐式唯一匹配、多段连续祖先链）、实例背景色
>（`hasBackgroundColor` + `includeBackgroundColorInInstance`）、循环/深度/预算/
> 尺寸守卫；展开成功的实例节点带 `component="symbol_instance_<sig>"` 溯源标记
> （sig 为子层签名），克隆子层按原类型保留 Text/Rect/Image/Group（克隆 id 带
> 实例命名空间）；实例 wrapper 恒为 Group，不做栈投影（布局语义在 master，
> 克隆子树按静态坐标展开）。
> override 只在**导入侧**解析；导出仍按普通 Group 发射、不重建 symbol；补丁对
> 未展开实例保留原 `symbolInstance`；对已展开但子层签名未变的实例也保留原
> `symbolInstance`（保持 master 联动）；只有展开内容被编辑（含删光子层）才
> 扁平化为 `group`（`sketch_symbol_detached`）。补丁/导出不把 Project 的
> override 反向写回 `overrideValues`、不生成新 symbol。
> v1 仍未支持：库符号/`foreignSymbols`（无库文档本体；foreign shared
> styles 仅作样式镜像索引）、master 定义点嵌套实例
> 展开（静态保留）、Smart Layout/Flex 的**动态 resize 语义**（静态几何已映射为
> `Frame` + `StackLayout`，见 §7.2.4）、布尔差集/交集（外接框降级）与剪切蒙版的
> **真实裁剪**（v1 只识别并整组 bbox 占位，见 §7.2.6）、
> 角向/噪声渐变与图案平铺缩放（近似或跳过并上报）、约束迁移
> （`sketch_constraint_lost`）、官方 golden fixtures。
> 以下编号沿用原 v2 §7，作为字段参考。

## 7. Sketch 文件格式互操作（导入 / 修改 / 识别 / 导出）

> **定位**：`.sketch` 是存量 UI 稿最常用的交换格式。本节把「Sketch 资产 →
> MoonViz 唯一事实源 → 按设备类标准再设计 → 回写 .sketch」的契约固定下来。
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
| `images/<hash>.<ext>` | 否 | 位图资源，原尺度 | 解包后写成 `Image.text` 的 data URL（v1 不落项目相对路径） |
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
- 读到 `version > 123`：默认只读尽力解析 + `sketch_format_newer` 警告，不静默降级；
  v1 没有 `strict_version` 参数；回写时保留 `meta.json` 的未知字段。

### 7.2 图层模型与双向映射

#### 7.2.1 图层类映射 **[官方镜像 + 派生]**

| Sketch `_class` | MoonViz 落点 | 保真度 | 说明 |
|---|---|---|---|
| `page` | 画板命名空间 | 结构 | 页面不是图层；板名 `<Page>/<Artboard>` |
| `artboard` | `ArtboardMeta`（一板一 `Document`） | 高 | frame→宽高；背景色→板底；`isFlowHome`→`entry_board`（导出/补丁可回写） |
| `group` | `Group` / `Frame` | 高 | `layers` 递归；`groupLayout` 可表达时升为 `Frame` + `StackLayout`（静态），否则保持 `Group` 绝对定位 |
| `rectangle` / `oval` | `Rect` | 高 | 矩形+圆角精确；**`w==h` 的 oval 落 `corner_radius=w/2`（正圆）**；`w≠h` 的 oval 落四段三次贝塞尔闭合 `style.path`（kappa=0.5522847498，frame 即外接框，误差 <0.03%），**禁止** `min(w,h)/2` 胶囊近似；方形圆角矩形不得误判为 oval |
| `shapePath` / `line` / `triangle` / `polygon` / `star` | `Rect` + `style.path` | 高 | curvePoint（含进出控制柄）→ SVG path（M/L/C/Z，节点局部像素）；开放/闭合、直线/贝塞尔精确；点级圆角未建模（`sketch_path_corner_radius`）；SVG 圆弧 A 命令按规范转三次贝塞尔（≤90° 分段）；零维 frame 按 curvePoint bbox 重建（见 §7.2.6） |
| `shapeGroup` | `Rect` / `Rect` + `style.path` | 中 | 单 rectangle/oval 子图元且与组 frame 对齐（±0.5）→ 按该图元落 Rect（不报 lossy）；多子层且全部可轮廓化（curvePoint，或 radius=0 的 rectangle/oval）→ **保留 compound path**（子路径顺序/绕向，不拆节点、不做布尔 union）；含圆角 rectangle / 不可轮廓化子层 / 布尔差集·交集 → 外接框并上报 `sketch_shape_unsupported`；带剪切蒙版 → 整组 bbox 占位（见 §7.2.6） |
| `text` | `Text` | 高 | 见 7.2.3 |
| `bitmap` | `Image` | 中 | 解包位图；`Image.text` = base64 data URL |
| `symbolMaster` | `Group` / `Frame`（定义点摊平） | 低 | 定义点子层递归导入；仅定义点上报 `sketch_symbol_flattened`，不建组件；`symbolID` 同时进全局索引 |
| `symbolInstance` | `Group`（master 展开） | 中 | 按 `symbolID` 跨页查 master，子层以实例命名空间克隆；实例 `scale`、路径感知 `overrideValues`（文本/图片/显隐/颜色/文本样式/图层样式/嵌套 swap）、背景色生效；缺失/master 非法/尺寸不符/隐藏/循环/超深时保留空 Group 并按规定上报（见 §7.2.5/§7.2.6） |
| `slice` | `Group`（v1 占位） | 低 | 不解析 `exportOptions`；上报 `sketch_unknown_layer`，保留节点以便补丁原样回写 |
| `hotspot` | `Group`（v1 占位） | 低 | 原型点击区；上报 `sketch_unknown_layer`；`flow` 仍按源节点回写，节点类型不迁移 |
| `MSImmutableFreeformGroupLayout` | 绝对定位 | 高 | 默认；不误报 Smart Layout lossy |
| `MSImmutableInferredGroupLayout`（Smart Layout） | `Frame` + `StackLayout`（静态） | 中 | 轴决定 `dir`；`layoutAnchor` 是生长方向（Min=左→右/上→下、Middle=居中、Max=右→左/下→上），组框紧包时不影响静态几何，导入不保留；间距由子层 frame 推断；要求沿轴等距且落在组框内，否则回退 `Group` |
| `MSImmutableFlexGroupLayout`（Flex Layout） | `Frame` + `StackLayout`（静态） | 中 | `flexDirection` 定轴；gap/四向 padding 由子层 frame 反推（与显式字段一致时等价）；`wrappingEnabled=true` 或几何不规整回退 `Group` |

> `style.path` 的语法子集、严格数值、错误码、canonical 与渲染分派以
> [15-vector-standard.md](15-vector-standard.md) 为准；本节只描述 Sketch 侧映射。

#### 7.2.2 样式映射

Sketch `style` → `NodeStyle`：

| Sketch 字段 | MoonViz | 规则 / 损失 |
|---|---|---|
| `fills[]` 全量 | `fill`（canonical paint-list） | 顺序/disabled 保留；solid → `#RRGGBB`；gradient → N-stop `linear:/radial:`（from/to→angle·center·radius）；pattern → `image:fit:dataURL`；每层 `contextSettings.opacity` → paint `*alpha`（solid 再乘 `color.alpha`）、`blendMode` → `~blend`。节点 `opacity` 只来自 style.contextSettings，**不再乘 fill alpha** |
| `fillType=5`（noise）/ `gradientType=2,3`（angular）/ `patternTileScale≠1` | 跳过/近似 | 噪声填充整层跳过（`sketch_noise_fill`）；角向渐变按线性近似（`sketch_gradient_angular`）；图案平铺缩放忽略（`sketch_pattern_transform`） |
| 渐变缺结构 / 少 stop / solid 缺色 / 未知 `fillType` | 跳过该层 | `sketch_gradient_empty` / `sketch_gradient_single_stop` / `sketch_fill_unknown` |
| 单层 `contextSettings.blendMode` 不在 0–15 | `~blend=normal` | `sketch_blend_unsupported` |
| `borders[0]`（首个启用项） | `stroke` + `stroke_width` + `stroke_dash` | `thickness`→宽度；`dashPattern` 非空 → `dashed`（首段 ≤1.5 → `dotted`，具体间距不保留）；导出写规范 `[6,4]` / `[1.5,3]` |
| `border.position`（0 Center / 1 Inside / 2 Outside） | — | 无对应，丢弃（不单独上报） |
| `shadows[]` | — | 导入不映射，启用即上报 `sketch_shadow_not_imported`；导出通用样式节点也不写（`shadows:[]` + `sketch_shadow_lossy`；Text 静默）；补丁原样保留原稿 `shadows` |
| `innerShadows` | — | 无对应，忽略（不解析、不上报） |
| `blur.isEnabled/radius` | — | 无对应，忽略（不解析、不上报） |
| `contextSettings.opacity` | `opacity` | 0..1 |
| `contextSettings.blendMode`（节点级） | `blend` | 0–15 → `NodeStyle.blend`（normal/darken/multiply/…/luminosity）；超出范围保留 normal 并上报 `sketch_blend_not_imported`；fill 层 blend 仍按上一行映射 |
| `rotation` | `rotate` | 数值直传；方向以 fixture 实测校准（§7.8.5） |
| `isFlippedHorizontal` / `isFlippedVertical` | `flip` | 四态 h/v/both/none；导出与补丁写回 booleans；与 rotate 组合时 flip 左乘 rotate（与 SVG 渲染一致） |
| `isVisible=false` | `visible=false` | 保留节点，不渲染 |
| `windingRule` | — | v1 固定 nonzero：单轮廓无影响；复合路径按 nonzero 处理（Sketch 默认 windingRule=1），不读 evenodd |
| `booleanOperation` | `style.path` 复合路径 | union（-1/0）且全部子层可轮廓化 → 多子路径（compound path，保留原顺序/绕向，不做真正 union）；差集/交集或不可轮廓化子层 → `sketch_shape_unsupported` |
| `clippingMask` | — | 识别 `hasClippingMask`/`clippingMaskMode`，**不建模真实裁剪**：普通组/`shapeGroup` 整组降级为 bbox `Rect` 占位（`children=[]`，含蒙版层不导入）→ `sketch_clipping_mask_unsupported:<组名>` |

颜色统一走 `#RRGGBB`（实底、渐变 stop、文本色同理），不写 8 位 hex（norms 与
spec 只认 `#RRGGBB`）。填充层 alpha 留在 paint 栈内：solid 的 `color.alpha` ×
该层 `contextSettings.opacity` 记为 `*alpha`，节点 `opacity` 只来自
style.contextSettings；**文本色 alpha 仍合入节点 opacity**（文本没有 paint 栈）。
节点级 `blendMode`、flip 与 `dashPattern` 已映射；`shadows` 仍忽略（不改变
节点结构）并按 §7.2.6 上报 `sketch_shadow_not_imported`。line-height/kerning
导入仍未映射，`textBehaviour` 导入不解析（导出/补丁按 `SizeSpec` 写回，
见 §7.2.3）。

#### 7.2.3 文本映射

| Sketch | MoonViz | 规则 |
|---|---|---|
| `attributedString.string` | `text` | 多 run 取首 run，其余 `sketch_text_runs` 上报 |
| `MSAttributedStringFontAttribute.attributes.size` | `font_size` | 直传 |
| 同上的 `name`（如 `Arial-BoldMT` / `Inter-Italic`） | `font_weight` + `font_style` | 名称含 `bold` → `bold`（`semibold` 因含该子串也落 `bold`）；含 `medium` → `semibold`；其余 `normal`；含 `italic`/`oblique` → `italic`；字族丢弃。导出按同规则回写 `Inter` / `Inter-SemiBold` / `Inter-Italic` / `Inter-SemiBoldItalic` |
| `MSAttributedStringColorAttribute` | `text_color` | RGBA→hex；alpha 合入节点 opacity |
| `paragraphStyle.alignment` | `text_align` | 1→right、2→center；3/4（Justified/Natural）→left 并上报 `sketch_text_align_unsupported`，未知值→left |
| `paragraphStyle.maximumLineHeight` / `minimumLineHeight` / `lineSpacing` 等其余键 | — | 普通文本导入不解析（节点保持默认行高）；仅 shared text style override（`textStyle` / 指向文本容器的 `layerStyle`）中 alignment 之外的键记 `sketch_symbol_override_partial` |
| `kerning` | — | v1 未映射 |
| `textBehaviour` | — | 导入不解析（frame 宽高落 `Fixed`）；导出按 MoonViz `SizeSpec` 写：Hug/Hug→0、固定宽+Hug 高→1、其余→2 |
| `lineSpacingBehaviour` | — | v1 忽略 |
| `style.textStyle.encodedAttributes` | 同上 | 无 `attributedString` 时的兜底；补丁文本同步 `attributedString` 首个 run，并在 `style.textStyle` 存在时同步其 `encodedAttributes` |

**override 字段落位（符号实例）**：同一目标节点的字段写入按 claim 优先级判定——
外层实例 delegated（显式）整体高于本帧 own；同来源按 layerStyle → textStyle →
显式字段（tier 0/1/2）；同来源同 tier 按 `overrideValues` 顺序后写覆盖。
不同属性写同一目标字段（如 `textColor` 与 `fillColor`、`fillColor` 与
`color:fill-0`）也走同一槽；被外层 explicit 挡住记
`sketch_symbol_override_duplicate`（detail `higher-priority override`），
被同帧更高 tier 挡住静默（节点内声明优先级）。`color:border-0` 只占用颜色槽、
不占用边框存在性：边框由 layerStyle/显式字段先建立，再由 border-0 改色；
没有有效边框时记 `unsupported(no border to recolor)`。

**oid 字符集**：canonical path 段只接受 `[A-Za-z0-9_-]`（归一化后大写）。
含 `/`、内部空白等字符的 oid 与其子树不建 canonical path（导入侧也不分配
override 键），因此直系 `A/B` 不会与 group A 下的 B 共用路径。

**共享样式**：`layerStyles.value.fills` / `borders` 数组存在即整体替换
（空数组 = 无填充/无描边），键缺席才保留；Text 目标的空 fill no-op 并记
`unsupported(text fill none)`（绝不写 `text_color=none`）；fills 走与非共享
样式相同的 paint 栈映射（多填充/渐变/每层 alpha·blend 可映射；图案需要归档
图片，共享样式上下文缺失时跳过该层并记 partial）。`style_opacity` 取共享
样式自身的 `contextSettings.opacity`（fill alpha 留在 paint 栈，不再并入
节点 opacity）；共享样式 `contextSettings.blendMode` 与 `dashPattern` 分别落
`blend`/`stroke_dash`；阴影/模糊/边框 alpha 等无节点级对应项记 partial。
共享 text style 只映射字体/字号/颜色/alignment，paragraphStyle 其余键记 partial。
Bitmap 目标没有 fill/border：相关 override（含其颜色 alpha）记
`unsupported(bitmap has no fill/border)`；`style_opacity` 照常应用。

**显式颜色 alpha**：`textColor` / `fillColor` / `color:fill-0` 的 alpha 写入
`color_alpha`。Text 目标无边框，alpha 可完整落到节点 opacity（不透明 override
会清除基色 alpha）；非 Text 目标仅在 override alpha=1 时清除旧基色 alpha，
alpha≠1 无对应字段并记 partial；`color:border-0` 同样保留 alpha dropped partial。
基色 alpha=0 时 `style.opacity` 已归零、无法反推 context opacity，导入
按原稿 `contextSettings.opacity`（× Text 的基础 fill alpha）恢复，不再一律写 1.0。

#### 7.2.4 坐标、尺寸与约束

- `frame.x/y` 是**父级相对**：artboard 子层相对板、板相对画布 **[官方原文]**。
  MoonViz 节点同样父相对，直接迁移，不写绝对坐标。
- `frame.width/height` → `Fixed`（文本也不解析 `textBehaviour`，保留原稿尺寸；
  导出时再按 `SizeSpec` 写回行为位）。
- `resizingConstraint` 位掩码：v1 不迁移到 `Node.constraint`，非默认值上报
  `sketch_constraint_lost`，导出统一写 63（固定）**[派生]**。
- 群组布局静态投影：`MSImmutableInferredGroupLayout` / `MSImmutableFlexGroupLayout`
  在「直接子层沿轴严格等距、互不重叠、完全落在组框内」时投影为
  `Frame` + `StackLayout`：
  - `dir` 取 `axis` / `flexDirection`；`gap` 取子层 frame 的等间距；
  - 主轴 padding = 首子层起点 / 组框末端 - 末子层终点；交叉轴
    padding = 子层包围盒到组框的距离，子层交叉位置写成 `Fixed` 偏移，
    因此静态几何逐像素保持；
  - `justify` 固定 `Start`（左右/上下剩余空间已吸收进 padding）；
  - Flex 的 `justifyContent` / `alignItems` 不单独建模，静态结果由 frame 决定；
  - 导出/补丁时仅当 padding≈0、组框紧包内容才写回
    `MSImmutableInferredGroupLayout`；`layoutAnchor` 由 `justify` 映射
    （Start=0/Min、Center=1/Middle、End=2/Max）；补丁在 Project 为 Start
    时保留原稿同轴既有生长方向，Center/End 以 Project 为准；否则按自由布局
    发射子层 frame（视觉不变）。
  不满足条件（非等距 / 溢出 / 换行 / 零尺寸）时回退 `Group` 绝对定位，
  并上报 `sketch_smart_layout_flattened` / `sketch_flex_layout_flattened`
  及原因；成功映射上报 `sketch_smart_layout_static` / `sketch_flex_layout_static`
  （静态几何已保留，动态 resize 语义未迁移）。推断失败不影响导入。

#### 7.2.5 符号与原型流

导入先生成全局只读 master 索引：按 `document.pages` 顺序（`sk_page_files`）
DFS 全部后代，只索引 `symbolMaster`（`symbolInstance` 不下钻）；键统一大写，
优先 `symbolID`，缺失回退 `do_objectID`；重复键保留首个（页序 + DFS）并上报。
索引不建板、不写 `object_map`，因此实例可以引用任意页（含实例之后的
Symbols 页）的 master。

| Sketch | MoonViz | 规则 |
|---|---|---|
| `symbolMaster.symbolID` | 索引键 | 不建组件；定义点按 `_class`/`groupLayout` 摊平为 Group 或 Frame，并上报 `sketch_symbol_flattened`；定义里的嵌套实例不展开（`sketch_symbol_definition_instance_static`） |
| `symbolMaster.name` | Group/Frame 名 | 保留名称，子层递归 |
| `symbolMaster.hasBackgroundColor` + `includeBackgroundColorInInstance` + `backgroundColor` | 实例首个子层 Rect | 两开关未同时开启时不插背景、不报项；开启时以实例命名空间 id `sk_sym_<instance_nid>_bg` 插入，fill 取 master 背景色；开启但缺 `backgroundColor` 上报 `sketch_symbol_background_unsupported`；定义点自身 `hasBackgroundColor` 不物化，上报 `sketch_symbol_master_background_ignored` |
| `symbolInstance.symbolID` | master 查找 | 空 → `sketch_symbol_master_id_missing`；未命中 → `sketch_symbol_master_missing`（库符号 `foreignSymbols` 不索引） |
| `symbolInstance.scale` | 几何缩放 | 缺失按 1；非数字/NaN/Inf/<=0/>1e6 → `sketch_symbol_scale_invalid` 并重置 1；尺寸校验用 raw 实例 frame vs raw master × 实例 scale |
| `symbolInstance.overrideValues[]` | 路径感知 override | 见下方「路径语法与属性映射」；合法项应用，非法/不可映射项分类上报（unsupported/unresolved/duplicate/name_invalid/limit_exceeded/image_missing/style_missing/style_ambiguous/partial/swap_*） |
| `symbolInstance.layers` | — | 实例自带 layers 是展开结果，不读取；仅在实例成功解析时非空上报 `sketch_symbol_instance_layers_ignored`（缺失/master 非法/尺寸不符/隐藏/循环/超深分支提前结束，不报该键） |
| `flow.destinationArtboardID` | `FlowEdge{from,to,trigger}` | 触发统一 `tap:<node>`（v1）；`animationType` 不映射且不解析（v1 无对应上报键）；顶层实例自身 flow 照旧导入，克隆子层（含嵌套实例）flow 不复制（`sketch_symbol_flow_skipped`） |
| `artboard.isFlowHome` | 入口板 | 识别为 `entry_board`（多标记取首个并告警）；识别/缺口判定按真实入口，导出可回写 |
| `maintainScrollPosition` | — | 无对应，v1 忽略（不解析、不上报） |

**路径语法与属性映射**：

- `overrideName` = `<path>_<attr>[:part]`。从最后一个下划线切 path/attrTail，
  attrTail 再按第一个冒号切 attr/part；path 按 `/` 分段，attr/part 统一转
  小写（属性名大小写不敏感）。
- 每段与所有 ID 统一走 `sk_oid_norm`（trim + 大写），小写 `do_objectID`、
  小写路径、小写 shared style id 都能命中；段字符集 `[A-Za-z0-9_-]`，
  不强制 UUID（fixture/野生文件可能是短标识）。
- canonical path 从 master **直接子层**开始，不含 master 自身。单段路径是
  兼容扩展：在当前 master 自身后代索引里查该 oid（索引不下钻嵌套
  `symbolInstance` 的展开 layers），唯一命中即接受并规范化到祖先链；
  重复 oid → `unresolved(ambiguous)`。多段路径必须是从直接子层开始
  的连续祖先链，**每一段先查重复 oid**，命中即 `unresolved(ambiguous)`；
  中段遇 `symbolInstance` 即把余段交给该实例的新 master 命名空间
  （`delegated`），非容器且非末段 → `unresolved`。首段等于 master 自身
  `do_objectID`/`symbolID` → `unresolved(master root)`。实例 wrapper 自身不在
  其 master 的后代索引中，因此实例 `overrideValues` 不能命中自身；wrapper 的
  显隐/样式等字段由父帧路径 override 或实例自身字段决定。
- 属性映射：

| 属性 | 目标类 | 值 / 规则 |
|---|---|---|
| `stringValue` | `text` | 字符串；空串合法（清空文本） |
| `isVisible` | 任意 | boolean、字符串 `true/false/1/0`、数字 `0/1` → `style.visible`；实例上先作为有效可见性参与展开判定 |
| `image` | `bitmap` | file-ref `_ref`、data-ref `data._data`、归档条目名（自动尝试 `images/` 前缀）或 data URL；命中写 `Image.text`，缺条目 → `image_missing` 并回退 master 原图 |
| `textColor` | `text` | Sketch color 对象或 `#rrggbb`；alpha≠1 只应用颜色并记 `partial(alpha dropped)` |
| `fillColor` | 任意 | 非 Text → `style.fill`；Text → `style.text_color`（Text 不读 fill，避免静默无效） |
| `color:<part>` | 任意 | `fill-0`→`style.fill`，但目标为 `text` 时写 `style.text_color`（官方图稿用 `<textOID>_color:fill-0` 表达文本颜色）；`border-0`→`style.stroke`（应用期要求有效样式已有边框，否则 `unsupported(no border to recolor)`）；其它 part/下标 → `unsupported` |
| `textStyle` | `text` | shared text style UUID → `font_size` / `text_color` / `font_weight` / `font_style` / `text_align`；id 不在 shared text styles → `style_missing`，同 id 多处不同内容 → `style_ambiguous` |
| `layerStyle` | 任意 | shared layer style UUID → `fill` / `stroke` / `stroke_width` / `stroke_dash` / `blend` / `opacity`；Text 目标把 fill 落到 `text_color`、border 记 `unsupported(text has no border)`；id 仅在 text 容器命中且目标是 text 时按 textStyle 规则应用文本字段；可映射字段应用后，若同时存在图案填充（无归档上下文）、阴影/模糊或边框 alpha 等未映射字段记 `partial`（多填充/渐变/每层 blend/节点 blend/虚线已可映射），完全没有可应用字段记 `unsupported` |
| `symbolID` | `symbolInstance` | 非空字符串，经 `sk_oid_norm` 查本档 masters 换主；与自身 master 相同是合法 no-op；目标缺失 → `swap_master_missing`，实例仍按原 master 展开，但其下父帧 override 不套旧 master |
| `blendMode:<part>` / `opacity:<part>` / `imageResizeBehavior` | — | `unsupported`（NodeStyle 的 blend/opacity 是节点级） |
| 其它后缀 | — | `unsupported(unknown attribute)` |

- `textStyle`/`layerStyle` 的 id 在 `document.layerStyles` /
  `layerTextStyles` 以及 `foreignLayerStyles` / `foreignTextStyles` 的
  `localSharedStyle`（含 `remoteStyleID` 别名）中查找；内容相同的重复 id
  视为同一命中，内容不同才 `style_ambiguous`。
- `overrideValues` 只属于 `symbolInstance`；其它图层携带的条目逐条
  `unsupported(overrideValues outside symbolInstance)`，不解析。
- 优先级：同一节点先应用 `layerStyle` 的 `style_*`，再应用 `textStyle` 的
  文本字段，最后应用显式 `color`/`fillColor`/`textColor`；不同属性写同一
  **目标字段**时（如 `fillColor` 与 `color:fill-0`、`textColor` 与
  `style_fill`）由字段 claim 统一判定：外层 delegated（explicit）整体高于
  本帧 own，同来源按 tier（layerStyle 0 / textStyle 1 / 显式 2）再按
  `overrideValues` 顺序后写覆盖。被外层 explicit 挡住记 `duplicate`
  （detail `higher-priority override`）；被同帧更高 tier 挡住静默。
- 父子合并：外层实例传来的显式 override（delegated）**优先于** master 内
  嵌套实例自身的 `overrideValues`（后者是源默认值）；pending 先放 delegated
  再放本地默认，同 `(canonical path|attr|part)` keep-first + `duplicate`，
  因此外层显式值覆盖源默认值；不同属性写同一字段由上述 claim 规则裁决。
- 限额：单实例 override 1024 条、单 master 后代索引 20000 个节点；超限上报
  `sketch_symbol_override_limit_exceeded`，不静默截断。单路径 32 段是名称
  合法性上限，超限按 `sketch_symbol_override_name_invalid` 逐条上报
  （见 §7.2.6）。

**守卫与几何**：

- 循环：展开栈保存 `symbolID` 链，命中停止并上报 `sketch_symbol_cycle`；
- 深度：`SK_SYMBOL_MAX_DEPTH=16`，超限保留空 Group 并上报
  `sketch_symbol_depth_exceeded`；
- 预算：整次导入共享 `SK_SYMBOL_NODE_BUDGET=20000` 个克隆节点（含实例背景
  Rect），耗尽只报一次 `sketch_symbol_budget_exceeded` 并停止插入；
- 隐藏实例：`isVisible=false`（含 override 后的有效可见性）不展开，保留不可见
  空 Group 并上报 `sketch_symbol_hidden_flattened`；
- 尺寸：master raw 宽/高 <= 0 → `sketch_symbol_master_invalid`；实例 raw
  frame 与 `master_raw × instance_scale` 在 0.5px 内不符 →
  `sketch_symbol_size_mismatch`，保留空 Group、不克隆（不猜约束）；**swap
  后**尺寸不符不中止展开：上报 `sketch_symbol_override_swap_size_mismatch`
  后实例 wrapper 保留既有 frame，克隆子层按新 master 自身 raw 尺寸 × scale
  展开（不拟合实例 frame、不猜 Smart Layout、不改 frame）；
- swap 与循环/深度共用守卫：`effective_sid`（父帧 swap 命中值或自身
  `symbolID`）进入展开栈；命中祖先 → `sketch_symbol_cycle`；
- raw/scaled 分离：尺寸校验和样式派生（oval 半径、`fixedRadius`、字号、
  描边宽度）只用 raw，最后统一乘一次累计 `scale`；override 的
  `layerStyle`/`textStyle` 也在缩放块之前应用，保证字号/描边只被乘一次；
- 克隆子树禁用栈投影：克隆子树里的 Group 容器带 `groupLayout` 时按静态坐标
  展开并上报 `sketch_symbol_layout_static`（Text/Rect/Image 克隆不参与投影）；
- 背景尺寸 = 实例 raw 宽高 × 当前累计 `scale`（等于实例节点尺寸）。

**统一 abort 上报契约**：symbolInstance 除 `in_master_def` 外的所有未展开
路径——空 `symbolID`、master 缺失、隐藏（含 override 后仍隐藏）、循环、
深度、master 非法、非 swap 的尺寸不符——都执行：

1. 恰好一条实例级既有 lossy（`master_id_missing` / `master_missing` /
   `hidden_flattened` / `cycle` / `depth_exceeded` / `master_invalid` /
   `size_mismatch`）；
2. 该实例已解析的 own + 父帧 delegated override **每条恰好一条**
   `sketch_symbol_override_unresolved`，detail 固定 `instance not expanded`；
3. wrapper 自身被父帧 local 命中的字段（如 `N_isVisible`）已经应用到
   wrapper，不算未应用，不进第 2 条。

`in_master_def` 是唯一例外：定义源整体静态化，只发既有
`sketch_symbol_definition_instance_static`，不解析 overrideValues、不逐条上报。
预算耗尽（`budget_exceeded`）后跳过 `target not reached` 上报，避免刷屏；
此时确有 override 未应用，只由全局预算 lossy 提示（有意降噪）。

#### 7.2.6 有损项清单（必须随信封上报，空集输出 `[]`）

| key | 触发 | v1 处理 |
|---|---|---|
| `sketch_shape_unsupported` | 布尔差集/交集，或 shapeGroup 含无法轮廓化的子层（如圆角 rectangle、rect/oval 以外的未知类） | 外接框 Rect |
| `sketch_clipping_mask_unsupported` | 普通组 / `shapeGroup` 带 `hasClippingMask` 或 `clippingMaskMode` | 整组 bbox `Rect` 占位（`children=[]`，子层与蒙版层都不导入）；detail 用**组名**，不是蒙版层名 |
| `sketch_path_corner_radius` | curvePoint 带 `cornerRadius>0`（直连 path 与 shapeGroup 复合路径都查） | 轮廓按尖角导入（点级圆角未建模） |
| `sketch_path_degenerate_frame` | path 类图层 frame 任一维为 0，或 frame 为正但轮廓退化（单点/零长） | 零维：按 curvePoint 真实 bbox 重建 frame（节点原点 = 原 frame 原点 + bbox min，保持绝对位置）；某维 bbox 为 0 但有可绘制段 → 该维置 `1 × scale`（顶层通常 1px）、坐标映射 0.5；无段 → 丢 path 落 Rect。正 frame 退化：丢 path 落 Rect；单键上报（不再追加 `sketch_shape_unsupported`） |
| `sketch_duplicate_oid` | 原稿层（克隆不参与）出现重复 `do_objectID`；按 raw oid 计数，首次达到 2 时恰好上报一条 `sketch_duplicate_oid: <oid>`（第 3+ 次不重复上报） | 节点 id 仍按 `_1`/`_2` 后缀去重；原稿层保留 raw `sketch_oid`（导出仅首个持有者用 raw oid，其余回落派生 UUID） |
| `sketch_oval_as_shape_path` | 导出时 `source_class=="oval"` 且 `w≠h`（±0.01）的 path 节点按 shapePath 发射（含 shapeGroup 单 oval primitive）；`w==h` 正圆导出 `_class=oval` 不报，shapeGroup 单 rectangle 不报 | 仍按 shapePath 导出（原稿 oval 语义无法在 shapePath 表达）；导入时 w≠h oval 已记为 provenance 来源 |
| `sketch_path_export_unsupported` | `style.path` 不可解析，或控制多边形判据退化（R5，非“点数 <2”） | 导出回落 rectangle |
| `sketch_patch_path_unsupported` | 原稿图层不是 curvePoint/shapeGroup，或 shapeGroup 子层不是 curvePoint（rectangle/oval），或子路径数与子层数不匹配/无法逐子路径映射 | 保留原稿 layers/points，只回写其余字段（不重建 shapePath 子层） |
| `sketch_patch_radius_unsupported` | shapeGroup 半径无唯一目标（多子层/无目标）、单 oval（组内或顶层）半径非隐式 `min(w,h)/2` | 不写组层 `fixedRadius`；顶层 oval 保留原稿 |
| `sketch_patch_baseline_unknown` | 点级圆角 baseline 无法由原稿 points+frame 重算 | 不重写 points |
| `sketch_patch_point_radius_lost` | 当前 path 点数变化/无法按索引映射，点级 `cornerRadius` 丢失 | 写 0 并上报 |
| `sketch_path_compound_union` | 导出多子路径且正反 winding 混合（可能依赖 nonzero 挖洞） | shapeGroup 子层按 union 发射（洞被填实；不归一化绕向） |
| ~~`sketch_gradient`~~ / ~~`sketch_pattern_fill`~~ / ~~`sketch_multi_fill`~~ | 已支持（N-stop 渐变 / 图案 image / 多 paint 栈） | paint 栈落地后不再触发（旧 helper `sk_note_fill_lossy` 已无调用点）。等价降级改报 `sketch_gradient_empty` / `sketch_gradient_single_stop` / `sketch_pattern_image_missing` / `sketch_pattern_transform` / `sketch_noise_fill` / `sketch_fill_unknown` |
| `sketch_gradient_empty` | 渐变缺 `gradient` 结构或没有有效 stop | 跳过该层 |
| `sketch_gradient_single_stop` | 渐变只有 1 个 stop | 跳过该层（无法构成渐变） |
| `sketch_fill_unknown` | `fillType` 未知，或 solid 缺 `color` | 跳过该层 |
| `sketch_blend_unsupported` | 单层 fill 的 `contextSettings.blendMode` 不在 0–15 | 该层 blend 落 `normal` |
| `sketch_symbol_flattened` | `symbolMaster` 定义点 | 摊平 Group/Frame（实例不再报此项） |
| `sketch_symbol_master_background_ignored` | 定义点 `hasBackgroundColor=true` | 不物化定义点背景（实例背景另按 include 开关） |
| `sketch_symbol_master_id_missing` | master 无 `symbolID`/`do_objectID`，或实例无 `symbolID` | 不索引/不展开 |
| `sketch_symbol_master_duplicate` | 重复 master 键 | 保留首个（页序 + DFS） |
| `sketch_symbol_master_missing` | 实例引用的 master 不在索引（库符号） | 保留空 Group |
| `sketch_symbol_master_invalid` | master raw 宽/高 <= 0 | 保留空 Group，不克隆 |
| `sketch_symbol_scale_invalid` | 实例 `scale` 非数字/NaN/Inf/<=0/>1e6 | 重置 1 继续 |
| `sketch_symbol_size_mismatch` | raw 实例 frame ≠ master raw × 实例 scale（0.5px） | 保留空 Group，不克隆 |
| `sketch_symbol_cycle` | 展开链重复 `symbolID` | 截断，保留空 Group |
| `sketch_symbol_depth_exceeded` | 展开深度 ≥ 16 | 截断，保留空 Group |
| `sketch_symbol_budget_exceeded` | 克隆节点（含实例背景）超过 20000（整次导入一次） | 停止插入 |
| `sketch_symbol_hidden_flattened` | 实例 `isVisible=false` | 保留不可见空 Group |
| `sketch_symbol_layout_static` | 克隆子树 Group 容器带 `groupLayout` | 静态坐标展开，不投影栈 |
| `sketch_symbol_definition_instance_static` | master 定义子树里的嵌套实例 | 不展开、不解析 override |
| `sketch_symbol_override_unsupported` | 未知后缀、`blendMode`/`opacity`/`imageResizeBehavior`、渐变颜色、`color` 的非法 part（无 part/`fill-1` 等）、无边框可改色、Text 空 fill、Bitmap 的 fill/border（`bitmap has no fill/border`）、共享样式形态不可映射、共享样式无可应用字段、非 `symbolInstance` 图层携带 `overrideValues` | 不应用 |
| `sketch_symbol_override_unresolved` | 目标缺失/歧义（含 oid 含非法段字符导致不可寻址）、master root、类不符（含非容器）、值类型或取值非法（含空 style id）、实例未展开、target not reached、swap not applied | 不应用 |
| `sketch_symbol_override_duplicate` | 同 `(path + attr + part)` 重复 override，或不同属性/层级写同一目标字段且被外层 explicit 挡住（detail `higher-priority override`） | 保留首条/高优先级 |
| `sketch_symbol_override_name_invalid` | 空 key、无下划线、空 path/属性/段、非法字符、路径 > 32 段 | 不应用 |
| `sketch_symbol_override_limit_exceeded` | 单实例 > 1024 条或单 master 索引 > 20000 节点 | 停止继续解析/索引 |
| `sketch_symbol_override_image_missing` | image override 的归档条目缺失/解码失败 | 回退 master 原图 |
| `sketch_symbol_override_style_missing` | shared style id 不存在，或 `layerStyle` 命中 text 容器但目标非 text | 不应用 |
| `sketch_symbol_override_style_ambiguous` | 同 id 多处命中且内容不同 | 不应用（不猜） |
| `sketch_symbol_override_swap_master_missing` | swap 目标不在本档 masters | 实例仍按原 master 展开；父帧 delegated override 不套旧 master，本地 `overrideValues` 仍按原 master 生效 |
| `sketch_symbol_override_swap_size_mismatch` | swap 后 master 尺寸与实例 frame 不符 | 实例 frame 不变，克隆子层按新 master 尺寸 × scale 展开（不拟合实例 frame） |
| `sketch_symbol_override_partial` | 已应用但丢弃部分信息：未映射字体属性与 paragraphStyle 行高键、图案填充（共享样式无归档上下文）、阴影/模糊、`color:border-0` alpha≠1、基色 alpha=0 时的 opacity 推导 | 部分应用 |
| `sketch_symbol_instance_layers_ignored` | 实例自带非空 `layers` | 不导入 |
| `sketch_symbol_flow_skipped` | 克隆子层带 flow | 不复制热区 |
| `sketch_symbol_background_unsupported` | 实例背景启用但 master 缺 `backgroundColor` | 不插入背景 |
| `sketch_symbol_detached` | 补丁把展开后的实例扁平化为 group | 丢弃 symbol 元数据；detach 时 wrapper 自身 layout 可表达则回写 `groupLayout` |
| `sketch_color_unmapped` | 不可解析颜色（非 hex/长度非法）：导出与补丁的实底、渐变 stop、文本色、描边 | 导出实底/stop/文本色用中性灰 `#EEEEEE` 兜底；描边跳过；补丁保留旧 fill 原值（画板背景另报 `sketch_artboard_paint_unsupported`） |
| `sketch_text_color_gradient` | 导出文本色为多 paint 或渐变/图片 | `MSAttributedStringColorAttribute` 写 representative solid |
| `sketch_artboard_paint_unsupported` | 画板根填充不是单实色（多 paint/渐变/图片/不可解析色） | 导出写 `hasBackgroundColor=false`；补丁保留原稿背景并上报 |
| `sketch_shadow_lossy` | 导出图层节点（Rect/Group/Frame/Image）`shadow != none`（Text 与画板根静默不写） | 不写 `shadows`（输出 `[]`） |
| `sketch_blur_not_exported` | 导出图层节点（同上）`blur > 0`（Text 与画板根静默不写） | 不写 |
| `sketch_image_not_embedded` | 图片非 data URL 导出 | 占位/跳过 |
| `sketch_flow_trigger_unsupported` | 非 tap flow 回写/导出 | 不写 flow |
| `sketch_unknown_layer` | 未识别 `_class` | Group/Rect 降级 |
| `sketch_shadow_not_imported` | 导入遇到启用阴影 | 忽略阴影，只报字段 |
| `sketch_blend_not_imported` | 导入节点级 `blendMode` 超出 0–15 | 保留 normal（0–15 已映射，不再上报） |
| `sketch_image_missing` | 图片条目缺失/损坏（该键进 `warnings`，非 `lossy`） | `Image.text` 留空，渲染为占位图示 |
| `sketch_patch_fill_kept` | 补丁在 Project `fill=none` 时保留尚未建模的启用图案 fill，或归档缺图片条目的图片 fill；启用实底/渐变/有图片条目的图片均删除 | 原 fill 保留并上报 |
| `sketch_patch_fill_removed` | 补丁按索引合并后，原稿多出的启用 fill | 删除该层；旧 disabled 项原位保留 |
| ~~`sketch_patch_gradient_kept`~~ | 已由 paint 栈按索引合并取代 | paint 栈落地后不再触发；旧版本产物可能仍携带该键 |
| `sketch_patch_border_kept` | 补丁在首个启用 border 不可读（无 color）时前插实底并保留原 border；或 Project 无描边时禁用可读启用 border | 原 border 对象与未知字段保留 |
| `sketch_patch_image_no_data` | 补丁遇到无 data URL 的 bitmap（含 `text` 为空） | 保留原图引用 |
| `sketch_patch_page_without_artboard` | 整页导入板找不到配对板，或页面含 `symbolMaster`（定义点不能被扁平化；该键进 `warnings`，非 `lossy`） | 页面 layers 原样保留 |
| `sketch_smart_layout_static` | `MSImmutableInferredGroupLayout` 成功投影 | `Frame` + `StackLayout`；动态 resize 不迁移 |
| `sketch_flex_layout_static` | `MSImmutableFlexGroupLayout` 成功投影 | `Frame` + `StackLayout`；justify/align 只保留静态结果 |
| `sketch_smart_layout_flattened` | Inferred 布局无法表达（非等距/溢出/零尺寸） | 回退 `Group`，后缀带原因 |
| `sketch_flex_layout_flattened` | Flex 布局无法表达（换行/非等距/溢出） | 回退 `Group`，后缀带原因 |
| `sketch_text_runs` | 多 run 文本 | 取首 run |
| `sketch_text_align_unsupported` | `alignment=3/4`（Justified/Natural） | 按 left 落位 |
| `sketch_constraint_lost` | 非默认 `resizingConstraint` / `constrainProportions` | 不迁移约束，按绝对布局 |
| `sketch_font_embedded` | `fonts/` 有条目 | 忽略字体二进制 |
- 上表主体进 `lossy`；下列键实现上进 `warnings`（同样随信封上报，空集 `[]`）：
  `sketch_image_missing`、`sketch_image_ref_missing`、`sketch_node_insert_failed`、
  `sketch_page_missing`、`sketch_flow_dest_unknown`、`sketch_patch_meta_missing`、
  `sketch_patch_page_without_artboard`、`sketch_patch_document_pages`
  （Extras 页重建时 `document.json` 读取失败）、`sketch_multiple_flow_home`、
  `sketch_format_newer`、`sketch_format_missing`、`sketch_layout_hard`、
  `sketch_entry_board_unknown`。
- 所有数组空集输出 `[]`；错误信息不得裸拼接。

### 7.3 导入管道

#### 7.3.1 流程（确定性）

```
detect(ZIP magic PK\x03\x04)
 → open archive（限额）
 → parse meta.json（版本闸）
 → parse document.json（页面引用）
 → 逐页 parse JSON → 递归图层
 → images/ 字节读入内存 → Image.text = data URL（不落 assets 文件）
 → 建 Project：ArtboardMeta / FlowEdge / nodes
 → 识别（§7.4）：设备类 / 组件 / spec 令牌 / 结构
 → project.design_spec + apply_spec_tokens（spec_source:"sketch"）
 → project_to_mbt（canonical .mbt.md）
 → 双门校验（视觉债按现有 HumanGate/AgentGate）
```

- **页面→板**：每页每 artboard 一块；板名 `<Page>/<Artboard>`；页序与层序决定板序
  （node id 由 `do_objectID` 锚定，不依赖 sidecar）。
- **多板导入**：一次导入产出**一个 Project**，不是多个文档；共享样式不单独映射，
  spec 由实际填充/文本频次统计。
- **无 artboard 的页**：整页作为一块「页面画布」导入；补丁按同一板序配对，
  把根层原地写回页面 `layers`（页面未知字段保留；不进板 frame/背景）。
  symbols-only 页保持原稿；含 `symbolMaster` 的混合页不原地改写并报
  `sketch_patch_page_without_artboard`；仅配对失败（Project 中无该板）同样上报。
- **幂等**：同文件重复导入 → 同 node id 集合、同板序、同 spec（哈希稳定，测试可断言）。

#### 7.3.2 安全限额（v1 实现值）

| 项 | 上限 | 依据 |
|---|---|---|
| 归档字节 | 64 MiB（`SKETCH_MAX_PACKAGE_BYTES`） | 实现常量 |
| 条目数 | 2,048（`SKETCH_MAX_ENTRIES`） | 实现常量 |
| 单条目解压后 | 64 MiB（`SKETCH_MAX_ENTRY_BYTES`） | 实现常量 |
| 总解压后 | 256 MiB（`SKETCH_MAX_TOTAL_BYTES`） | 实现常量 |
| JSON 嵌套深度 | 64（`SKETCH_JSON_DEPTH`） | `json.parse(max_nesting_depth)` |
| 路径 | 拒绝首字符 `/`、反斜杠、`..` 段（空段不额外拒绝） | ZIP slip |
| 压缩比 | 不支持（不单独检查，由总解压上限兜底） | — |

- 只读：**绝不执行** Sketch 插件、脚本、`sketchtool`；不解析字体二进制；不跟随外部引用。
- 超限/非法 ZIP 返回 `sketch_zip_too_large` / `sketch_zip_too_many_entries` /
  `sketch_zip_entry_too_large` / `sketch_zip_total_too_large` /
  `sketch_zip_error: …` / `sketch_path_traversal: …`，不 panic。

#### 7.3.3 成功信封与实际字段

导入/识别摘要：

```json
{"ok":true,"boards":1,"nodes":12,"texts":4,"images":0,
 "device_classes":["mobile"],"warnings":[],"lossy":[],
 "design_spec":{"v":1,"source":"sketch","palette":{},"typography":{},"radius":{}},
 "spec_gaps":["palette.primary"],
 "entry_board":"sk_board_0","entry_source":"default",
 "recognized":{"v":1,"source":"sketch","components":[],"states":[],
 "unmatched":[],"interaction_gaps":[]}}
```

- `boards/nodes/texts/images` 为计数；`device_classes` 为 `wear|mobile|wide|pc` 候选
  （Sketch 导入不猜 `web`）；
- `entry_board` 为入口板（`artboard.isFlowHome`；无标记回退板序第一块），
  `entry_source` 为 `isFlowHome|default`；多标记取首个并告警
  `sketch_multiple_flow_home`；
- `warnings/lossy/spec_gaps` 与 `recognized` 内数组空集一律 `[]`；
- 导出摘要含 `boards/nodes/images/entry_board/warnings/lossy`（`entry_board` 为实际
  写入 `isFlowHome` 的板），补丁摘要含
  `boards/updated/added/removed/entry_board/warnings/lossy`（缺省保留时为原稿标记）。

失败错误码（实际实现）：

| error | 触发 |
|---|---|
| `sketch_zip_too_large` | 归档字节超限（`LimitKind.PackageBytes`） |
| `sketch_zip_too_many_entries` | 条目数超限（`LimitKind.Entries`） |
| `sketch_zip_entry_too_large` | 单条目解压后超限（`LimitKind.EntryUncompressedBytes`） |
| `sketch_zip_total_too_large` | 总解压后超限（`LimitKind.TotalUncompressedBytes`） |
| `sketch_zip_error: …` | ZIP 损坏或其他 ZIP 层错误 |
| `sketch_path_traversal: …` | 非法条目路径 |
| `sketch_missing_manifest` | 缺 `document.json`/`meta.json` |
| `sketch_missing_entry: …` | 读取不存在的 JSON 条目（内部 `text()` 路径） |
| `sketch_meta_invalid_utf8` / `sketch_meta_invalid_json` | meta 解析失败 |
| `sketch_invalid_utf8` / `sketch_invalid_json: …` | 页面 JSON 解析失败 |
| `sketch_no_pages` | document 无页面 |
| `sketch_no_artboards` | 无画板可导入/导出 |

`meta.version > 123` 是 warning `sketch_format_newer`，不是错误；v1 没有
`strict_version` 参数。ZIP 层的 `@zip.LimitExceeded` 按 `LimitKind` 映射为
上述 `sketch_zip_*` 错误码；中央目录声明的解压尺寸在读取条目之前就会拦截，
因此不再依赖读取后的累计字节分支。

#### 7.3.4 确定性 ID（v1）

- 有 `do_objectID`：node id = `sanitize_id("sk_" + objectID)`——小写、非字母数字
  转 `_`；同 id 冲突追加 `_1`、`_2`。补丁按同一规则反查原图层。
- 无 `do_objectID`：node id = `sanitize_id("sk_path_" + board_id + "/" + 层序路径)`；
  补丁按同一结构路径原地回写（未知字段保留，不再删除后重发）。
- 画板 id：`sk_board_<n>`，n = 页序 + 页内板序；补丁按 n 与原稿画板配对。
- 导出 UUID：`sketch_uuid(seed)` 由板/节点 id 派生，字节稳定；补丁保留映射层的
  原 `do_objectID`，新增层用导出同款确定性 UUID。
- symbol 克隆子层与定义点隔离：seed = `sk_sym_<instance_nid>_` + 子层
  `do_objectID`（无 objectID 用 `path_` + 结构路径）；背景 Rect 为
  `sk_sym_<instance_nid>_bg`（冲突时沿用 `_1` 后缀）。`instance_nid` 已含
  Document 内去重，因此同 master 多实例、同实例重复 objectID 均稳定区分；
  嵌套实例继续以当前实例 nid 为前缀。
- 克隆 id 只存在于 Project：补丁只分配原稿树 `sk_<oid>`/`sk_path_<path>`，
  克隆 id 不进入 `used_ids`，也不挤占定义点 id。
- symbol 不建组件，因此没有 `symbol_` 组件 id。
- **provenance 持久化（R12，已落地）**：原稿层节点写
  `NodeStyle.sketch_oid`（原始 `do_objectID`，未 sanitize）与
  `NodeStyle.source_class`（有效来源类：text/image/oval/rectangle/shapeGroup/
  shapePath/group）；symbol 展开的克隆节点两字段均为空串（不参与 duplicate、
  导出 raw oid 与补丁匹配）。path 节点（含克隆）另记 `path_frame_w/h` =
  导入后最终节点尺寸。
- **oid 唯一性/幂等（R12，已落地）**：导入侧重复 node id 沿用 `_1`/`_2` 后缀，
  第 2 次见同一 raw oid 恰好上报一条 `sketch_duplicate_oid: <oid>`（克隆不计数、
  第 3+ 次不重复上报）。导出经 `SkOidLedger` 共享账本：raw `sketch_oid` 仅首个
  持有者可用，缺失或冲突回落派生 UUID（`sketch_uuid(seed)`，冲突追加 `-<n>`），
  page/document/画板与全部节点共用同一账本，保证归档内 `do_objectID` 唯一。
  补丁先登记原稿归档全部 `do_objectID` 再物化新节点（复用 raw oid 时回落派生
  UUID），并按 `sketch_oid` 回写匹配（`sk_patch_resolve_id`：候选在文档且
  `style.sketch_oid == oid` 即命中；同 oid 多节点保持 `base`/`base_1` 分配顺序）。
  两轮导出/重导入 `do_objectID` 多重集相等已由测试锁定。

### 7.4 识别（语义还原）

#### 7.4.1 设备类识别（v1 已实现）**[派生]**

Sketch 板尺寸只映射到 **五类设备类**（不推断 iOS/Android/鸿蒙等具体平台）；
v1 按画板宽高等距归组：

| 条件 | 设备类 | 备注 |
|---|---|---|
| 宽 ≤ 500 且 高 ≤ 600 | `wear` | 表盘/穿戴画布 |
| 宽 < 600 | `mobile` | 手机竖屏 |
| 600 ≤ 宽 < 1200 | `wide` | pad / 折叠展开 / 横屏宽画布 |
| 宽 ≥ 1200 | `pc` | 桌面窗口与全屏 |

- 导入只产生 `wear/mobile/wide/pc` 四类候选；`web` 不在 Sketch 尺寸推断中猜测，
  只能由设计文档/generate 的 `platform_class=` 显式声明；
- 一文件多尺寸 → 分别聚合为多个设备类；生成前仍按 §3 询问树补齐；
- 同一设备类的板仍须通过 §1.11 画板尺寸一致性（导入阶段只报告
  `sketch_layout_hard`，不阻断）；
- 具体平台（apple/material/fluent/harmony 美学）由设备类 + spec 决定，
  Sketch 名称关键词只作为标签，不产生平台档案；
- **不静默定设备类**：导入结果只给 `device_classes` 候选；生成前仍按 §3 询问。

#### 7.4.2 组件识别 **[派生]**

| 证据 | 判据 | 目标 |
|---|---|---|
| `symbolMaster` 名称 | v1 不做组件匹配 | 定义点摊平 Group + `sketch_symbol_flattened`；实例按 master 展开为 Group，不产生组件候选 |
| 文本 + 圆角矩形 + 高 ≥ 触控闸 | 文本居中、单行、宽度 Hug | `button` |
| 输入框底 + 占位文本 | 高 ≥ 40、有边框/底、文本灰 | `text_input` |
| 卡片容器 | 圆角 ≥ 8、有阴影/描边、含标题+正文 | `card` |
| 底部 2–5 等分 | 宽度均分、贴底、图标+文字 | `tab_bar` |
| 顶部整宽条 | 高 44–72、含返回/标题 | `app_bar` |
| ≥3 行同构 + 分隔线 | 行高一致、左图标右文字 | `list_item` |
| 未命中 | — | 保留原结构；v1 `recognized.unmatched` 恒 `[]`（不产生 `sketch_component_unmatched`），组件替换未实现 |

- **不内置领域样例数据**（AGENTS 红线）：识别只给组件类型与结构，不填商品/消息/
  联系人内容。
- 组件识别置信度写入 `recognized.components[]`，低于阈值的只报不换。

**v1 已实现（只报告，不改节点/不改组件名）**：`recognized.components[]` 每项
`{board,node,kind,confidence}`，启发式如下（均基于求解后的绝对 frame）：

| kind | 判据 | 置信度 |
|---|---|---|
| `app_bar` | 根级子层、宽 ≥ 板宽 90%、高 44–72、y ≤ 8 | high |
| `tab_bar` | 根级子层、宽 ≥ 板宽 90%、高 44–96、贴板底 8 内 | high |
| `button` | 容器高 36–64、宽 72–400、有居中文本、背景子层有实底且圆角 ≥4 | 圆角 ≥8 且单文本 → high，否则 low |
| `text_input` | 容器高 40–64、宽 ≥160、背景有描边、文本非居中 | low |
| `card` | 容器 ≥200×90、有文本子层、背景子层圆角 ≥8 | 有描边或圆角 ≥12 → high（导入不落 `shadow`，Sketch 阴影不参与），否则 low |
| `list_item` | 同父 ≥3 个同宽同高的行（40–96 高） | low |

- `unmatched` v1 保持 `[]`（未识别的 symbol 定义点/实例按 §7.2.5 上报）；
  图层名状态候选见
  §7.4.5；组件替换未实现；
- 交互缺口：非入口板没有出边 flow **且没有返回类节点** → `interaction_gaps[]` 报
  `{"board":…,"missing":["outgoing_flow"]}`（只报告；返回类判定与 norms
  `is_back_like_node` 同口径，norms 仍独立判卡死页）。

#### 7.4.3 设计令牌 / spec 识别（v1 已实现）

**v1 输出**：`design_spec` 草案（`{"v":1,"source":"sketch",...}`）＋ `spec_gaps`
（缺口键数组，空集为 `[]`），随导入摘要信封返回。规则是确定性的频次统计，
不猜测缺失值：

- **background**：首块画板的根填充（`hasBackgroundColor` → 根节点 fill）；
- **primary**：填色中彩度（max−min）≥ 24 的最高频色；无则记 `palette.primary`
  缺口，**不臆造品牌色**；
- **surface**：非背景、平均亮度 > 200 的最高频填色；无则记缺口；
- **text_primary / text_secondary**：文本色频次第一 / 第二；缺失记缺口；
- **error**：红显著高于绿、蓝（r > g+40 且 r > b+40）的填色，可缺席；
- **typography.body**：字号众数；`h1` = 最大字号，`caption` = 最小字号；
- **radius.sm/md/lg**：圆角（0 < r < 999）排序后的 min / 中位 / max；
- **gaps**：`palette.*` / `typography.body` / `radius.sm` 等键名，供 Agent
  按语义补全；引擎不内置领域样例数据（AGENTS 红线）；
- 识别稿同时写入 `project.design_spec`，后续 critique / norms / 重生成按同一份
  spec 判定，不需要宿主手工转存。

**当前不支持（明确排除）**：按面积加权聚类、描边/阴影识别、
`(size,weight)` 联合字号阶、`spacing`/`elevation` 输出、多 run 文本；
spec 与设备类 `text_floor` 的冲突由 `design_compliance` 平台维裁断，不覆盖 spec。

#### 7.4.4 结构与流程识别

- 板序、`flow.destinationArtboardID` → `FlowEdge`；`artboard.isFlowHome` →
  `entry_board`（无标记回退第一块），非入口板才判 `interaction_gaps`；
- `entry_board` 同时写入 `Project.entry_board`：canonical MBT 以它为 `entry:`，
  runtime 默认起点与 norms `norm_back_issues` 入口豁免读取它；删除入口板时清空、
  回退首板；
- 导航范式：底部 tab / 侧栏 / 顶栏 → `nav` 提示，供 §5 文档生成；
- 非入口板无出边 flow 且无返回类节点 → 按 norms `norm_back_issues` 判卡死页；
  识别侧 `interaction_gaps` 采用同一返回类判定，有返回兜底不再报缺口；
- 列表行 ≥3 连排无分隔 → 按 norms 第 3 条提示，不自动插节点（识别阶段只报）。

#### 7.4.5 状态与交互识别

- 同名组件多实例 + 文本/可见性差异 → 候选 `ComponentStateDef`（default/pressed/
  disabled），置信度 low；
- 图层名含 `pressed/disabled/hover/active` → 直接映射状态；
- Sketch 不编码手势/长按/滚动终点：识别不到就报 `interaction_gaps`，
  由 Agent 按 §3/§5 补，不臆造；
- v1 实现两类：非入口板无出边 flow 且无返回类节点 → `interaction_gaps`；图层名含
  `pressed/disabled/hover/active` → `states[]`（`{board,node,state,base,
  confidence:"low"}`，只报告）。同名多实例文本/可见性差异推断状态不在支持范围。

### 7.5 修改与回写

#### 7.5.1 单事实源原则

- 导入后 **Sketch 文件不再是事实源**；所有修改走 MoonViz 的 ops / patch / MBT /
  画布，经双门。
- 引擎**不原地修改** `.sketch`；导出返回新字节（CLI/MCP 以 base64 传输），
  不做原文件 sha256 校验。
- sketch-map 属于**外部派生提示模型**，当前不生成也不读取；缺失/过期不影响
  导入导出，也不进 canonical MBT（node id 锚定已覆盖匹配需求）。

#### 7.5.2 两种导出语义

| 模式 | 输入 | 保真 | 适用 |
|---|---|---|---|
| **再生成**（默认） | 当前 Project | 仅 §7.2 可映射项 | 设计已重构、跨平台重排 |
| **补丁回写**（v1 已实现） | 原 `.sketch` + 当前 Project | 未知 JSON 字段保留；映射层覆盖已知字段 | 原稿小改、保留未支持特性 |

**v1 实现（`sketch-patch-b64` / MCP `patch_sketch` / SDK `patch_sketch`）**：

- 导入时 node id 锚定 `do_objectID`（`sanitize_id("sk_" + objectID)`），无需
  sidecar 即可反查；无 objectID 的图层按结构路径 `sk_path_<board>/<index>` 原地回写；
  重复 `do_objectID` 按导入顺序复用 `_1`/`_2` 后缀，补丁按同序消费；分配表
  **每板独立**，同一 oid 出现在两块板时各自命中自己的 `sk_<oid>`，不会被另一
  板的出现次序改写；
- 映射层：覆盖 frame（求解后相对坐标）/ 样式（实色填充、描边、透明度）/
  文本（字符串、字号、颜色、对齐、按 SizeSpec 修正 `textBehaviour`）/ 圆角 /
  显隐 / 旋转；文本无 `attributedString` 时写顶层 `text`，多 run 仅在文本
  内容变化时塌缩为单 run（`sketch_text_runs`），文本未变的多 run 保留；
  仅改字号/颜色等样式时只更新首个 run（逐 run 样式编辑不在 v1 范围）；
  `attributedString` 首个 run 与 `style.textStyle.encodedAttributes` 同源同步
  （`style.textStyle` 存在时）；
  Text 的 `style.fills` 只跟随 `NodeStyle.fill`（通常为 `none`），文字色不写入
  fills——否则再导入时会被当成实底 fill，spec 重着色在语义底上直派
  `on_primary`，文字被洗成白色；
  补丁字体名按 `font_style` 开关：目标字形与当前名一致时原样返回（
  `Helvetica-Oblique` 不会被追加 `-Italic`），斜体化区分 `MT` 后缀
  （`ArialMT→Arial-ItalicMT`、`Arial-BoldMT→Arial-BoldItalicMT`）与字重后缀
  （`Inter-SemiBold→Inter-SemiBoldItalic`），去斜体保留 `MT`
  （`Arial-ItalicMT→ArialMT`）；
- 原稿有、Project 无 → 移除（`removed` 递归计整棵子树）；Project 有、原稿无 →
  按 Project `children` 位置插入（新 UUID，`added` 递归计子树）；已有图层按
  `children` 顺序发射，`reorder` 的 z-order 变化会回写；
- 未知字段（`userInfo`、第三方插件数据、未来字段）通过原对象逐键合并保留；
- 原稿画板按 `sk_board_<n>`（导入序号 = 页序 + 页内板序）配对，尺寸以 Project
  为准；Agent 新建的非导入板追加到最后一个 safe 页（页内已有 artboard，或页
  为空），不会打乱原稿配对；所有页都是 symbols-only/整页导入时新建
  `MoonViz Extras` 页（`pages/<uuid>.json`），把新页 ref 追加到
  `document.json.pages` 并重建为「当前 page_files 全量 + 新页」，同时登记
  `meta.pagesAndArtboards`——原 `pages` 缺失/为空时再导入不会丢原有页；
- flow 以 `project.flows` 为唯一事实源回写：既有节点删旧边/改向/新增都落到
  原稿 `flow`，新增节点（含新增板内节点）同样写 flow；destination 优先原稿
  画板 `do_objectID`（`board_object_ids`），仅项目新板回退导出 UUID；
  实现上抽 `sk_patch_apply_flow` 单一 helper，通用路径与 symbolInstance 的
  保留/扁平化两条分支都调用它（detached 分支不得因 obj_copy 保留旧 flow 而跳过）；
- 非 tap trigger（`swipe_left` / `long_press` 等）不写入 Sketch flow，上报
  `sketch_flow_trigger_unsupported`；
- 既有 bitmap 换图：Project `Image.text` 的 data URL 变化后，按内容寻址重写
  `image._ref` 并把新字节追加进 `images/`；字节与旧 `_ref` 完全一致时不重写、
  不新增条目；`text` 为空/非 data URL 时保留原图并报
  `sketch_patch_image_no_data`；
- 入口板：缺省保留原稿 `isFlowHome`；`entry_board=<板 id>` 显式指定时目标板写
  `true`、其余板清 `false`，未知板告警 `sketch_entry_board_unknown` 并回退保留；
- 容器递归按 Project 节点类型（Group/Frame）判断：未知容器降级成的 Group，
  以及 Smart Layout/Flex 导入的 Frame 都会递归回写子层；symbolMaster 定义点
  仍是 Group 或 Frame，继续递归（含定义里的嵌套实例节点）；
- **symbolInstance 独占分支**（命中节点后、通用字段覆盖前分流，只计一次
  `updated`）：
  - 未展开（`component` 无 `symbol_instance` 前缀且 children=0：占位/master 缺失
    或非法/尺寸不符/隐藏/循环/定义点嵌套实例）：保留原 `symbolInstance`，
    `symbolID`/`overrideValues`/`scale`/`style` 原样，只写 name/frame/
    isVisible/rotation 与 flow；
  - 已展开且子层签名未变（`component="symbol_instance_<sig>"` 且当前签名
    相同）：保留原 `symbolInstance`，不写 `layers`，保持与 master 联动；
  - 已展开且子层签名已变（编辑/增删克隆子层，含 layout/flow 变化）：转普通 `group`，
    保留 `do_objectID`/name/frame/isVisible/rotation/原 style，删除
    `symbolID`/`overrideValues`/`scale`/`horizontalSpacing`/`verticalSpacing`/
    `preservesSpaceWhenHidden`（以及存在时的 `allowsOverrides`/
    `overrideProperties`/`resizesContent`），补 `hasClickThrough=false`，按
    Project `children` 顺序用 `sk_export_node` 物化子层（`added` 递归计），
    并上报 `sketch_symbol_detached`；wrapper 自身 layout 可表达时写回
    `MSImmutableInferredGroupLayout`，不可表达时删除原稿 inferred/flex；
    子层被全部删除时写空 `layers: []`，不会保留原实例让 master 内容在再导入时复活；
  - 补丁代码与判定：`sk_patch_layer` 仍按 `_class=symbolInstance`
    独占分支，`sk_patch_symbol_instance` 只写 name/frame/isVisible/rotation
    与 flow；保留分支原样保留 `symbolID`/`overrideValues`/`scale`/`style`，
    **不把 Project 的 override 反向写回 `overrideValues`**，也不生成新
    symbol；detach 判定是 `component="symbol_instance_<sig>"` 与
    `sk_symbol_children_signature` 比较，签名变化才转 group；签名覆盖子层
    通用投影（结构/几何/样式/文本）与 layout/flow，因此仅改 layout 或 flow
    也会触发 detach；签名在整次导入末尾、`apply_spec_tokens` 之后按
    **后序 DFS** 落定（内层实例先于外层），spec 重着色不会被误判为用户编辑；
    wrapper 自身 `layout` 仅在 `Some(_)` 时纳入签名（未设置时与旧算法字节
    一致），wrapper flow 不纳入（保留 symbolInstance 即可写回）；
  - 定义点安全：导入侧定义子树不展开，所以 master 定义里的嵌套实例在
    Project 中 component 保持普通 group/frame、children=0，走保留分支，
    不会被自动 detach 共享定义；用户手动给定义点实例加子层属显式编辑，
    允许扁平化；
  - 克隆子层 id 不进入 `used_ids`；`removed` 仍按原稿子树计
    （`symbolInstance` 恒 1，不把克隆子层算作删除）；
- 群组布局：Project Frame 的栈可无损表达为 Inferred 布局时写
  `groupLayout`（轴/锚点由 solve 结果推断）；Frame 不可表达时删除原稿的
  inferred/flex `groupLayout`，避免 Sketch 按旧布局重排（子层 frame 已按 solve
  落位）；仍是 `Group` 的节点保留原稿 `groupLayout`（可能是未能投影的
  Smart Layout，静默保留比销毁信息更安全）；detach 后的实例 wrapper 与
  通用 Frame 分支共用同一回写 helper；
- 填充：Project `fill` 的 paint 栈按**索引**与原稿 `fills[]` 合并——每个启用旧
  fill 原地合并对应目标 paint（先删除旧 kind 专属键再覆盖，`userInfo`/未知
  字段保留），目标多出的层追加到尾部，旧数组多出的启用层删除并上报
  `sketch_patch_fill_removed`；旧 disabled 项原位保留、不消耗目标层。每层
  `contextSettings.opacity`/`blendMode` 由 paint 的 alpha/blend 重写。
  Project `fill=none` 时删除启用实底/渐变/有图片条目的图片，保留禁用项、
  尚未建模图案与缺图片条目的图片（有保留项时上报
  `sketch_patch_fill_kept`）；节点 `contextSettings.opacity` 直接写节点
  opacity——fill alpha 已在 paint 栈内，不再乘/除（重复相乘会改变半透明层）；
- 描边：严格按 `sk_border` 的读取语义（首个启用 border 的 `color`/thickness，
  不检查 fillType）——首个启用 border 可读则原地更新；不可读时在**该位置
  之前**插入启用实底并保留原 border（`sketch_patch_border_kept`）；无启用
  border 或数组为空时前插实底；Project 无描边时把所有可读启用 border 置
  `isEnabled=false`（保留对象与未知字段），无 color 的非实底项保持启用
  （再导入 `sk_border` 仍返回 none）；
- 非法颜色（不可解析 hex）不写 `null`：填充/描边/文本色保留原值并上报
  `sketch_color_unmapped: <name> <color>`；画板背景不是单实色时报
  `sketch_artboard_paint_unsupported`；
- `__free__` 是运行时伪容器：补丁不发射该组，把其子层内联到画板根部的原
  位置；原稿图层复用已回写的 JSON 并重算 root 相对 frame（保留
  `do_objectID`/userInfo），新节点用 `sk_export_node(parent=root)` 导出；
- **缺口**：Smart Layout/Flex 的动态 resize 语义不迁移（静态几何可回写）；
  整页导入板已支持根层原地回写；配对失败才报 `sketch_patch_page_without_artboard`；
  `__free__` 内联只覆盖原稿树仍可达的节点——原父层已在 Project 删除的移动
  节点会按新节点导出（新 UUID，计入 `added`），不保留原 `do_objectID`；
  换图后旧图片条目保留为孤儿（不主动删除：可能被未建模图层/插件数据引用，
  保持原稿字节最小改动）；sidecar `sketch-map` / `content_hash` 未实现
  （node id 锚定已覆盖匹配需求）。

#### 7.5.3 sketch-map（派生 sidecar，不属于当前支持面）

当前 node id 已锚定 `do_objectID`，补丁回写不依赖 sidecar，也不读写
`content_hash`。下面只是该 sidecar 的格式参考（用于说明为什么不需要它），
**引擎当前不生成、不解析、不更新**：

路径：项目旁 `.moonviz/sketch-map.json`（可 gitignore；不含设计语义）。

```json
{"v":1,"source":{"file":"in.sketch","sha256":"…","format_version":123},
 "pages":[{"id":"p1","name":"Page 1","index":0}],
 "nodes":{"sk_1a2b3c4d5e6f":{"object_id":"1A2B…","class":"text","page":"p1",
 "content_hash":"…"}}}
```

参考行为（**当前均未实现**，仅记录格式边界）：

- `content_hash` = 节点几何+样式+文本的稳定哈希（FNV-1a 64），用于判定「未改」；
- 上限 4 MiB；超限只保留 object_id 映射并 `sketch_map_truncated`；
- 导出后更新 sha256，允许连续多轮回写。

#### 7.5.4 可回写 / 不可回写

| 可回写（高保真） | 可回写（降级） | 不可回写 |
|---|---|---|
| 位置/尺寸/层级/顺序；`style.path`（shapePath/curvePoint 图层点集；含圆弧转三次） | 阴影（保留原稿，Project 档位不回写）；复合路径导出为 shapeGroup union | 布尔差集/交集；剪切蒙版的真实裁剪（只做 bbox 占位） |
| 文本内容/字号/颜色/对齐（字重保留原稿；补丁、detach 与直接导出均按 `font_style` 回写斜体字体名） | 渐变/图案（按索引合并/追加；pattern image 需 data URL，disabled 原位保留） | Smart Layout/Flex 动态重排（静态几何可回写；detach 后 wrapper 自身 layout 可表达时回写 `groupLayout`） |
| 实底填充/描边/圆角/透明度 | 符号子层（master 定义递归；展开实例仅在 detach 后以 group 子层回写，未编辑时保留 `symbolInstance`） | 多 run 富文本；组件识别替换 |
| 显隐/旋转（模糊保留原稿）；既有 bitmap 换图（字节相同不重写、空 text 报 `sketch_patch_image_no_data`） | 约束（导出写 63，补丁保留原稿） | 实例展开内容的 symbol 元数据（未编辑时保留 `symbolInstance`；编辑（含 layout/flow）/增删子层后 detach 为 group） |
| 新增/删除节点、板、flow；实例 flow 两分支同一 helper | — | 库符号（`master_missing`）；实例级 style（补丁不改写） |
| — | — | 插件/第三方 userInfo（补丁分支保留，重建分支丢弃） |

symbol swap 与嵌套路径 override 是**仅导入侧支持**：导入时按路径解析并展开；
补丁/导出不重建 symbol、不反向写 `overrideValues`。`font_style=italic` 在
补丁（`sk_patch_text`）、detach 与直接导出三条路径都回写斜体字体名；补丁
保留原稿字族/字重：`ArialMT→Arial-ItalicMT`、`Arial-BoldMT→Arial-BoldItalicMT`、
`Inter-SemiBold→Inter-SemiBoldItalic`；改回常规时保留 `MT` 后缀并去除斜体
（`Arial-ItalicMT→ArialMT`、`Helvetica-Oblique→Helvetica`），目标字形与当前
名一致时不做任何改写。

### 7.6 导出（.sketch 生成）

#### 7.6.1 归档生成 **[官方镜像 + 派生]**

- 目标 `version: 123`、`compatibilityVersion: 99`；`app: "com.bohemiancoding.sketch3"`、
  `variant: "NONAPPSTORE"`、`appVersion/build` 写基线值（不冒充当前 Sketch）。
- 必写条目：`document.json` / `meta.json` / `user.json` / `pages/<uuid>.json` /
  `images/*`（有图时）。
- `meta.pagesAndArtboards` 必须含每页每板 id/name；`document.pages` 引用与文件名一致。
- `meta.fonts` v1 固定写 `["Inter"]`（不统计实际字族/字重；这是声明占位，
  不代表图层实际字体——italic 图层会写 `Inter-Italic` /
  `Inter-SemiBoldItalic`，见 §7.6.2）。
- ZIP：`moonbitlang/core/archive/zip` 的 `Archive::add` + `write`，
  `Compression::Deflate` 或 `Store`；条目序固定（document→meta→user→pages 按板序→
  images 按 hash 序）保证字节稳定。
- 预览图：v1 不写；Sketch 打开后自行生成（**[派生]**，以实测为准）。
- 入口板：`sketch_export(..., entry_board=…)` 指定写入 `isFlowHome` 的板；缺省取
  「无入边 flow 的第一块 → 字典序第一块」，与 runtime 默认起点一致；未知板回退
  推断并告警 `sketch_entry_board_unknown`。CLI `sketch-export-b64 [board]`、
  MCP `export_sketch.entry_board` 同参。补丁回写缺省保留原稿既有 `isFlowHome`，
  可用 `entry_board=…` 显式改写（目标 true、其余 false）；新增板写 `false`
  （被显式指定时写 `true`）。

#### 7.6.2 图层发射

| MoonViz | Sketch `_class` | 关键字段 |
|---|---|---|
| `ArtboardMeta` | `artboard` | frame、hasBackgroundColor/backgroundColor、isFlowHome（由 `entry_board` 决定）、layers |
| `Frame`（非板根） | `group` | frame、layers、hasClickThrough=false；可表达时附 `groupLayout`（Inferred） |
| `Group` | `group` | 同上 |
| `Rect`（`style.path=""`，非正圆） | `rectangle` | frame、fixedRadius、style |
| `Rect`（`style.path=""` 且 `w==h` + 满半径） | `oval` | `_class=oval`，**不写** `fixedRadius` |
| `Rect`（`style.path` 单轮廓） | `shapePath` | frame、points、isClosed、pointRadiusBehaviour=1、style；退化（R5 控制多边形判据）回落 rectangle 并报 `sketch_path_export_unsupported` |
| `Rect`（`style.path` 多子路径） | `shapeGroup` | 每子路径一个 `shapePath` 子层（booleanOperation=0 union）；组承载 style；点集按 frame 归一化；混合绕向报 `sketch_path_compound_union` |
| `Text` | `text` | attributedString + style.textStyle + textBehaviour |
| `Image` | `bitmap` | image ref、fillReplacesImage=false |
| 组件实例 / Sketch symbol 实例 | `group` | 导入后实例就是普通 Group（克隆子层已展开）；不写 symbolID/overrideValues/scale，子层按各自节点类型（Text/Rect/Image/Group）发射 |
| `FlowEdge` | 源节点 `flow` | destinationArtboardID、animationType=0 |

- 栈布局：所有节点先按 `solve()` 的绝对 rect 减去父 rect，发射父相对 frame；
  `Frame` 的栈若满足「padding≈0、组框紧包内容」则额外写
  `MSImmutableInferredGroupLayout`（`axis`；`layoutAnchor` 由 justify 映射，
  补丁在 Start 时保留原稿同轴值），Sketch 侧仍按 Smart Layout 处理；否则按自由布局
  发射。v123 不写 `MSImmutableFlexGroupLayout`（新格式类）；`AlignEnd`/`CenterInParent`/`Hug`/`Fill`
  均由求解值落 frame，不按原始 spec 猜 0/100；不把 MoonViz 内部 id 写进 Sketch。
- 文本：`attributedString.attributes` 至少 1 个 run；`style.textStyle.
  encodedAttributes` 与 run 属性一致；字体名由字重/斜体派生：
  `Inter` / `Inter-SemiBold` / `Inter-Italic` / `Inter-SemiBoldItalic`，
  导入侧同规则反解 `font_weight`/`font_style`（export→import 往返不丢斜体）；
  `textBehaviour` 由 `SizeSpec` 映射（Hug/Hug=0 Flexible、固定宽+Hug 高=1
  Fixed、其余=2 FixedWidthAndHeight），固定尺寸文本不会在 Sketch 打开时按
  字体实测重排。
- 样式：paint 栈逐层发射 `fills[]`——solid→`fillType=0`、线性/径向→
  `fillType=1` + N stop、图片→`fillType=4` + `patternFillType`；每层
  `isEnabled` 与 `contextSettings.opacity/blendMode` 写回 alpha/blend；
  描边→`borders[0]`；阴影不写（`shadows:[]`，通用节点上报
  `sketch_shadow_lossy`，Text 静默）；节点 opacity→
  `style.contextSettings.opacity`。
- 图片：`Image.text` 读 base64 data URL → 字节写 `images/<hash>.<ext>` → `_ref`
  同路径；无有效图数据时发同尺寸矩形占位，不产生悬空
  `images/missing.png`；非空但非 data URL 上报 `sketch_image_not_embedded`，
  空 `text` 只记 warning（`图片无数据`）。

#### 7.6.3 导出预设（不支持）

- 不写板级 `exportOptions.exportFormats`；Sketch 打开后使用默认导出设置。
  补丁回写按原对象逐键保留，原稿已有的 `exportOptions` 不会被解析或更新。
- `png/jpg/svg/pdf/webp/tiff/eps` 是 Sketch 原生枚举 **[官方镜像]**，属于
  **Sketch 侧导出模型**；MoonViz 当前没有对应的 format/scale 字段，不在支持面。
- 引擎自身资产导出仍走既有 `export_svg` / `export_html` / `export_react`，
  与 `.sketch` 导出互不替代。

#### 7.6.4 保真矩阵

| 能力 | 导入 | 导出 | 回写 |
|---|---|---|---|
| 几何/层级/文本/实色 | ✅ | ✅ | ✅ |
| 圆角/描边/透明度/显隐 | ✅ | ✅ | ✅ |
| 线型/翻转/节点 blend | ✅ dashPattern→dashed/dotted、flip、blendMode 0–15 | ✅ dashPattern 规范值、isFlipped*、contextSettings.blendMode | ✅ 三项均写回 |
| 容器/位图 opacity | ✅（节点 opacity 只取 `contextSettings.opacity`，fill alpha 留在 paint 栈） | ✅（`contextSettings.opacity`） | ✅（`contextSettings.opacity`） |
| 阴影 | 忽略（lossy） | 不写（通用节点上报 `sketch_shadow_lossy`；Text 静默） | 保留原稿 |
| 渐变/多填充/图片 | 完整 fills[]（N-stop、stop alpha、pattern image） | 完整 fills[]（solid/gradient/pattern、每层 alpha·blend、disabled；pattern image 需 data URL，否则跳过并报 `sketch_image_not_embedded`） | 按索引合并/追加；旧 disabled 原位保留，未知字段保留 |
| 自由路径 | ✅ curvePoint → `style.path`（开放/闭合、直线/贝塞尔/圆弧转三次；点级圆角 lossy）；`w≠h` oval 落四段三次 path | ✅ 单轮廓 `shapePath`；多子路径 `shapeGroup` union（差集不支持；混合绕向报 `sketch_path_compound_union`）；`w==h` 正圆写 `_class=oval` | ✅ 按 `style.path` 重算 points/isClosed（多子路径保留原稿）；点级 `cornerRadius` 仅在 path 实质变化时重写，点数变化报 `sketch_patch_point_radius_lost` |
| Smart Layout / Flex | 静态投影 `Frame`+`StackLayout`；不可表达回退 | 可表达时写 Inferred `groupLayout`，否则自由布局 | 布局可表达时回写（含 detach 后的实例 wrapper）；动态 resize 不迁移 |
| 符号 | master 定义摊平 Group；实例按 master 展开（scale/路径感知 override（文本/图片/显隐/颜色/文本样式/图层样式/嵌套 swap）/背景）；签名在 spec 重着色后按后序 DFS 落定 | 普通 Group（不重建 symbol；italic 字体名随图层发射） | 未展开（无子层）或展开后子层签名未变 → 保留 `symbolInstance`；签名变化（编辑/增删子层，含 wrapper layout/flow）→ 扁平化 group + `sketch_symbol_detached` |
| 位图 | 解包为 data URL；fill/border override 不支持（`unsupported`），opacity 生效 | 打包 data URL | ✅（含既有图换图；字节相同不重写） |
| 原型 flow | ✅（tap） | ✅（tap） | ✅（tap；非 tap 上报 `sketch_flow_trigger_unsupported`） |
| 插件数据 | 保留原文 | 仅回写模式保留 | 补丁保留 |

#### 7.6.5 校验与测试

- **Schema 校验（不支持）**：官方 `@sketch-hq/sketch-file-format` JSON Schema
  属于 Node 侧校验模型（devDependency，不进运行时）；当前仓库没有
  `scripts/check-sketch.mjs` 或该依赖，CI 不跑 schema，导出正确性由引擎单测
  与字节稳定断言保证。
- **Golden fixtures（未引入）**：官方 `sketch-hq/sketch-reference-files` v123
  的 empty/text/shapes/symbols/prototypes/images/export-formats 是外部素材
  模型，当前不在仓库；测试使用 `core/sketch_json_wbtest.mbt` 的内联 fixture。
- **往返测试**：import → export → import，断言板数/节点数/文本/几何/flow 不变；
  有损项集合与首次导入一致。**symbol 例外**：首次导入会报定义点
  `sketch_symbol_flattened` 与实例展开相关 lossy；导出后实例已是普通 Group，
  再导入不再产生这些项（一次性 lossy，不参与集合一致性断言）。
- **symbol 测试**（`core/sketch_json_wbtest.mbt`）：跨页索引 + 多实例 scale +
  路径感知文本/深层/空串 override；重复 `symbolID`；嵌套实例展开 vs 定义点
  静态；循环/深度截断；缺失/尺寸不符/隐藏的保守回退 + 统一 abort 契约
  （1 条实例级 lossy + 每条 override 1 条 `instance not expanded`，含父帧
  delegated）；大小写归一化（小写 oid/路径/shared style id）；重复 oid 多段
  路径歧义；嵌套 swap（成功/目标缺失/循环/尺寸不符仍展开）；图片 override
  与回退；显隐 override（含 hidden→visible）；textColor/textStyle/color/layerStyle
  （含 text 的 `_color:fill-0` 与 `fillColor` 别名、Group 目标导出往返）与
  style_missing/style_ambiguous；italic（常规/加粗）经 detach/导出/补丁后再导入；
  非法名称与单实例/索引限额；预算耗尽只报一次（helper 与导入插入路径）；
  override 后补丁保留与编辑后 detach；
  外层 override 覆盖嵌套默认（跨属性互不覆盖）；子层 layout/flow 编辑触发
  detach；未编辑展开实例补丁保留 `symbolInstance`；补丁扁平化与再导入/字节稳定；
  实例 flow 删/改/增（保留分支与扁平化分支）；实例背景合成与自带 layers 忽略；
  嵌套缩放 + oval 单次缩放；定义点嵌套实例不被自动 detach；空集合信封为 `[]`。
- **自由路径测试**（`core/vector_wbtest.mbt` + `decl/decl_wbtest.mbt` +
  `core/sketch_json_wbtest.mbt`）：
  curvePoint → `style.path` → SVG 渲染 → export → re-import 往返；闭合路径
  隐式闭合边、resize 缩放、补丁 points/isClosed 回写；shapeGroup 多 curvePoint
  子层并集转复合路径；非 union 布尔仍按 `sketch_shape_unsupported`。
  provenance/oid 测试（`core/sketch_json_wbtest.mbt`）：`R12: 重复 do_objectID 上报 sketch_duplicate_oid 且节点 id 带 _1`、
  `R12: 导出重复 oid 仅首个用 raw oid 其余回落派生 UUID`、`R12: 两轮导出/重导入 do_objectID 多重集相等`、
  `R12: w≠h oval（含 shapeGroup 单 oval）导出 shapePath 上报 sketch_oval_as_shape_path`、
  `R12: symbol 展开克隆无 sketch_oid、不参与 duplicate 且 lossy 仅 1 条`、
  `R12: sketch_patch 按 raw sketch_oid 匹配且重复 oid 保持 sk_dup1/sk_dup1_1 分配顺序`、
  `R12: 导入 shapePath 改宽后导出 points 随 resolved 缩放且未改节点 patch 不误判 changed`、
  `R12: shapeGroup 复合路径改宽后导出与补丁随 resolved 缩放`、
  `R12: 补丁物化复制节点复用 raw oid 回落派生 UUID`、
  `R11/TEST: 正 frame 退化 shapePath 丢 path 且只报 sketch_path_degenerate_frame`。
  官方 v123 `shapes` / `shape-paths` 样本已人工复验（单图元 shapeGroup 与
  三点开放贝塞尔路径，导入 lossy 为空；`shape-paths` 是页面根裸图层，
  补丁已能原地回写）。
- **字节稳定**：同 Project 两次导出字节相等（固定条目序、固定 UUID 由
  node id 派生；测试以 base64 逐字断言）。
- **限额测试**：路径穿越（读写两侧）/条目数上限/JSON 嵌套深度各一条，
  断言错误码不 panic；包字节与总解压上限暂无独立用例。
- **Sketch.app 冒烟（可选，人工）**：macOS 上打开导出文件，检查图层树、文本、
  符号、flow；CI 不依赖。

### 7.7 与设备类询问 / 平台标准的关系

- **先识别、后追问**：导入产出 `device_classes` 候选，但 §3 询问仍是强制流程——
  用户未声明设备类时不给最终设计，只给推荐与草案。
- **导入稿跨类**：一文件含手机+手表 → 按设备类拆板聚合；wide 板不自动视为
  pad/折叠，只按尺寸归组；`mobile+wide+pc` 同时出现时可建议 2in1，仍由用户确认。
- **spec 第一权威**：导入识别出的 palette/字号/圆角进 `design_spec`；设备档案只
  裁断触控闸/字号下限/安全区/导航，不覆盖配色。
- **逐设备类文档**：导出/生成前若声明了多设备类，`## 设备适配` 每类一节（§5），
  板名带 `[wear]`/`[mobile]`/`[wide]`/`[pc]`/`[web]` 或 `[2in1:NNN]` 后缀作为锚。
- **回写不豁免双门**：补丁回写同样走 canonical MBT 与门禁；Sketch 原稿的视觉债
  不会被「原样保留」洗白。

### 7.8 引擎接入契约（v1 已落地）

#### 7.8.1 代码落点与复用

| 文件 | 职责 |
|---|---|
| `core/sketch_json.mbt` | Sketch JSON 字段/颜色/样式/UUID 基础映射 |
| `core/sketch_archive.mbt` | ZIP 读写、限额、图片解包/打包 |
| `core/sketch_import.mbt` | artboard/group/text/rect/oval/bitmap/flow → Project；symbol 索引与实例展开 |
| `core/sketch_override.mbt` | symbol override 路径解析、shared style 查找与 swap 决策（导入侧） |
| `core/sketch_recognize.mbt` | 组件/状态/交互候选识别 |
| `core/sketch_export.mbt` | Project → v123 archive（确定性 UUID/条目序） |
| `core/sketch_patch.mbt` | 原稿 JSON 合并回写（未知字段保留） |
| `decl/sketch.mbt`（可选，未落） | `.sketch` ⇄ canonical MBT 的工程级入口（页面/板命名） |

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
sketch-import-b64 <base64(.sketch)>         # 导入进会话 Project
sketch-inspect-b64 <base64(.sketch)>        # 只识别，不落项目
sketch-export-b64 [board]                   # 当前 Project 导出为 base64(.sketch)；可选 board 写 isFlowHome
sketch-patch-b64 <base64(.sketch)> [board]  # 原稿 + 会话 Project 补丁回写；可选 board 写 isFlowHome
```

- v1 已落 CLI（行协议用 `*_b64` 命令，见 docs/13 §7）+ SDK
  （`@sdk.import_sketch/export_sketch/inspect_sketch/patch_sketch`）+ MCP
  `import_sketch` / `export_sketch` / `patch_sketch`（工具数 62，
  README×2 / site / ROADMAP / SKILL 计数同批清扫）；
- 补丁模式的行协议为 `sketch-patch-b64 <原稿 base64> [entry_board]`（会话 Project
  为改动侧；可选板 id 显式改写 `isFlowHome`）；
- 不新增 ops（导入/导出/回写不是文档 op，不入 journal）。

#### 7.8.3 信封与空集合

- 所有数组键（`lossy/warnings/unmatched/gaps`）空集必须 `[]`，不得裸 join/`null`
  （AGENTS 红线）；
- 错误信封单 `error` 键 + 可选 `detail`/`missing`；成功信封带 `ok:true`；
- 与 §3 的 `platform_class_ask` 的关系：Sketch 导入只返回 `device_classes`
  候选，不接收 `platform_class=`；追问发生在 generate / generate-doc，
  导入阶段不落最终设计。

#### 7.8.4 计数器与版本基线

- 引擎实现已随 dev 基线落地，`ENGINE_VERSION`/`MOONVIZ_VERSION`/`moon.mod`
  三处保持相等；发布时按 AGENTS 流程升版本，文档/官网/playground 同批；
- 若 MCP 工具数变化，按 §7.8.2 清单全量清扫计数。

#### 7.8.5 v1 剩余缺口

1. 旋转方向 / `resizingConstraint` 位掩码语义需用 Sketch 实测样例校准
   （非默认约束已上报 `sketch_constraint_lost`）；
2. `paragraphStyle.alignment` 枚举序号需双样例复核（v1 容错降级）；
3. paint 栈已建模（多填充/渐变/图片/每层 alpha·blend/disabled 全量往返）；
   补丁按索引合并/追加并保留 disabled/未知字段；节点级 blend、dashPattern、
   flip 已映射并写回；阴影/模糊导入忽略或导出不写；角向/噪声/pattern
   transform 仍是 lossy；文本色渐变导出与画板根非单实色分别报
   `sketch_text_color_gradient` / `sketch_artboard_paint_unsupported`；
4. 自由路径已建模为 `style.path`（curvePoint 互转；渲染/DSL/导出/补丁全链路，
   规范见 [15-vector-standard.md](15-vector-standard.md)）；`w≠h` oval 以四段三次
   path 导入、`w==h` 保留正圆、剪切蒙版整组 bbox 占位、零维 frame 按 bbox 重建。
   provenance（raw `sketch_oid`/`source_class`/`path_frame_w/h`）与 oid 幂等已落地：
   原稿层持久化 provenance（克隆节点为空串），重复 `do_objectID` 报
   `sketch_duplicate_oid`，导出/补丁经共享 `SkOidLedger` 保持归档内 `do_objectID`
   唯一且两轮导出/重导入 oid 多重集相等；`w≠h` oval 导出 shapePath 时上报
   `sketch_oval_as_shape_path`（`w==h` 与 shapeGroup 单 rectangle 不报）；导出/补丁
   消费 `vec_node_resolved_path`（authored 按 `path_frame` 解析到目标尺寸）。
   剩余缺口：布尔差集/交集（只报 `sketch_shape_unsupported`）、剪切蒙版真实裁剪、
   curvePoint 点级圆角渲染；
5. Smart Layout（`MSImmutableInferredGroupLayout`）/ Flex（`MSImmutableFlexGroupLayout`）
   已做静态投影与可表达时的 Inferred 回写；动态 resize、Flex 换行与
   space-* 分布语义未映射；
6. symbol 实例已展开（跨页索引/scale/路径感知 override（文本/图片/显隐/
   颜色/文本样式/图层样式/嵌套 swap）/背景），但**仅导入侧**：补丁/导出
   不重建 symbol；库符号（`foreignSymbols`）与 master 定义点嵌套实例展开
   仍未实现；已展开但子层签名未变的实例补丁时保留 `symbolInstance`，只有
   编辑/增删克隆子层（含 layout/flow 等签名变化）后才会扁平化为普通
   Group（`sketch_symbol_detached`）；未展开实例（缺失/master 非法/尺寸
   不符/隐藏/循环/定义点嵌套实例）同样保留原 `symbolInstance`；
7. 非 data URL 的图片（外部 URL / 项目相对路径）仍依赖外部资产，纯 MBT
   迁移需资产清单；Sketch 导入的 bitmap 已内联为 data URL，随 MBT 自包含；
8. `meta.version > 123` 的新字段只保留不解释；
9. `sketch-map` sidecar 不支持；`content_hash` 增量判定未实现；
10. Sketch 原型 `animationType` 与 MoonViz `Transition` 无映射表（导入不解析，导出写 0）；
11. 开发期 schema 校验（`scripts/check-sketch.mjs` + `@sketch-hq/sketch-file-format`）
    与官方 v123 golden fixtures 未落地，测试目前使用内联 fixture；
12. 完整排版模型未映射：line-height/kerning/字族/多 run 富文本与
    `textBehaviour` 动态重排不迁移（当前只保留字号/字重/斜体/颜色/对齐与
    固定 frame）；
13. 板级 `exportOptions.exportFormats` 导出预设未实现（见 §7.6.3）。
14. **签名迁移**：修复前已导入、且在导入期被 spec 重着色改写过展开实例子层
    的旧文档，其存量 `symbol_instance_<sig>` 是在重着色前计算的；首次补丁仍
    可能 detach 一次（这是旧缺陷的既有结果）。重新导入即可写入新签名；
    未发生重着色的文档签名不变，无需迁移。签名输入格式保持向后兼容
    （wrapper layout 为 None 时零输出），不引入签名版本号。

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

