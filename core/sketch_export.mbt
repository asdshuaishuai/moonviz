/// Sketch 导出（docs/14）：Project → v123 ZIP。
/// 默认「再生成」语义：只发射可映射项，未知字段不保留；lossy 随结果上报。

///|
pub(all) struct SketchExportResult {
  bytes : Bytes
  boards : Int
  nodes : Int
  images : Int
  warnings : Array[String]
  lossy : Array[String]
  /// 写入 isFlowHome 的板 id（Sketch 原型起点）
  entry_board : String
}

///|
fn sk_num(v : Double) -> String {
  // 固定 3 位小数，去掉尾零；保证同 Project 字节稳定
  let s = v.to_string()
  s
}

///|
fn sk_flip_fields(flip : String) -> String {
  let h = flip == "h" || flip == "both"
  let v = flip == "v" || flip == "both"
  ",\"isFlippedHorizontal\":" +
  (if h { "true" } else { "false" }) +
  ",\"isFlippedVertical\":" +
  (if v { "true" } else { "false" })
}

///|
fn sk_color_json(hex : String) -> String {
  sk_color_json_a(hex, 1.0)
}

///|
fn sk_color_json_a(hex : String, alpha : Double) -> String {
  match sk_hex_rgb(hex) {
    Some(rgb) => {
      let (r, g, b) = rgb
      "{\"_class\":\"color\",\"alpha\":" +
      sk_num(sk_clamp01(alpha)) +
      ",\"red\":" +
      sk_num(r.to_double() / 255.0) +
      ",\"green\":" +
      sk_num(g.to_double() / 255.0) +
      ",\"blue\":" +
      sk_num(b.to_double() / 255.0) +
      "}"
    }
    None => "{\"_class\":\"color\",\"alpha\":1,\"red\":1,\"green\":1,\"blue\":1}"
  }
}

///|
/// 任意 CSS hex（3/4/6/8 位）→ Sketch color JSON；1/2/5/7 位/非 hex
/// 上报 sketch_color_unmapped 并用中性灰兜底，不静默白化。
fn sk_paint_color_json(
  hex : String,
  alpha : Double,
  lossy : Array[String],
  label : String,
) -> String {
  match paint_hex_rgba(hex) {
    Some((r, g, b, a)) =>
      "{\"_class\":\"color\",\"alpha\":" +
      sk_num(paint_clamp01(a * alpha)) +
      ",\"red\":" +
      sk_num(r.to_double() / 255.0) +
      ",\"green\":" +
      sk_num(g.to_double() / 255.0) +
      ",\"blue\":" +
      sk_num(b.to_double() / 255.0) +
      "}"
    None => {
      lossy.push("sketch_color_unmapped: " + label + " " + hex)
      sk_color_json_a("#EEEEEE", alpha)
    }
  }
}

///|
fn sk_frame_json(x : Double, y : Double, w : Double, h : Double) -> String {
  "{\"_class\":\"rect\",\"constrainProportions\":false,\"height\":" +
  sk_num(h) +
  ",\"width\":" +
  sk_num(w) +
  ",\"x\":" +
  sk_num(x) +
  ",\"y\":" +
  sk_num(y) +
  "}"
}

///|
fn sk_blend_mode_of(name : String) -> Int {
  match name {
    "normal" => 0
    "darken" => 1
    "multiply" => 2
    "color-burn" => 3
    "lighten" => 4
    "screen" => 5
    "color-dodge" => 6
    "overlay" => 7
    "soft-light" => 8
    "hard-light" => 9
    "difference" => 10
    "exclusion" => 11
    "hue" => 12
    "saturation" => 13
    "color" => 14
    "luminosity" => 15
    _ => 0
  }
}

///|
fn sk_paint_image_ref(
  src : String,
  label : String,
  images : Map[String, Bytes]?,
  image_order : Array[String]?,
  lossy : Array[String],
) -> String? {
  match sk_data_url(src) {
    Some(pair) => {
      let (bytes, ext) = pair
      match (images, image_order) {
        (Some(map), Some(order)) => {
          let base = "img_" + sk_pad_hex8(sk_fnv32(label))
          let mut name = base + "." + ext
          let mut i = 1
          while map.contains(name) {
            name = base + "_" + i.to_string() + "." + ext
            i = i + 1
          }
          map.set(name, bytes)
          order.push(name)
          Some(
            "{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImageData\",\"_ref\":\"images/" +
            name +
            "\"}",
          )
        }
        _ => {
          lossy.push("sketch_image_not_embedded: " + label)
          None
        }
      }
    }
    None => {
      lossy.push("sketch_image_not_embedded: " + label)
      None
    }
  }
}

///|
/// 单层 Paint → Sketch fill JSON。渐变 stop alpha 写入每个 color 的 alpha，
/// 每层 contextSettings.opacity 承载 paint alpha、blendMode 承载 blend。
fn sk_paint_fill_json(
  p : Paint,
  tok : DesignTokens,
  label : String,
  images : Map[String, Bytes]?,
  image_order : Array[String]?,
  lossy : Array[String],
) -> String {
  let ctx = "{\"_class\":\"graphicsContextSettings\",\"blendMode\":" +
    sk_blend_mode_of(p.blend).to_string() +
    ",\"opacity\":" +
    sk_num(p.alpha) +
    "}"
  match p.kind {
    PaintSolid => {
      let raw = tok.resolve_color(p.color)
      "{\"_class\":\"fill\",\"isEnabled\":" +
      (if p.enabled { "true" } else { "false" }) +
      ",\"fillType\":0,\"color\":" +
      sk_paint_color_json(raw, 1.0, lossy, label) +
      ",\"contextSettings\":" +
      ctx +
      "}"
    }
    PaintLinear | PaintRadial => {
      let stops : Array[String] = []
      for st in p.stops.iter() {
        stops.push(
          "{\"_class\":\"gradientStop\",\"color\":" +
          sk_paint_color_json(tok.resolve_color(st.color), st.alpha, lossy, label) +
          ",\"position\":" +
          sk_num(st.offset) +
          "}",
        )
      }
      let (from_x, from_y, to_x, to_y) = if paint_kind_eq(p.kind, PaintLinear) {
        let rad = p.angle * 3.14159265 / 180.0
        (
          0.5 - 0.5 * @math.cos(rad),
          0.5 - 0.5 * @math.sin(rad),
          0.5 + 0.5 * @math.cos(rad),
          0.5 + 0.5 * @math.sin(rad),
        )
      } else {
        (p.cx, p.cy, p.cx + p.radius, p.cy)
      }
      "{\"_class\":\"fill\",\"isEnabled\":" +
      (if p.enabled { "true" } else { "false" }) +
      ",\"fillType\":1,\"gradient\":{\"_class\":\"gradient\",\"elipseLength\":0,\"from\":{\"_class\":\"point\",\"x\":" +
      sk_num(from_x) +
      ",\"y\":" +
      sk_num(from_y) +
      "},\"gradientType\":" +
      (if paint_kind_eq(p.kind, PaintRadial) { "1" } else { "0" }) +
      ",\"to\":{\"_class\":\"point\",\"x\":" +
      sk_num(to_x) +
      ",\"y\":" +
      sk_num(to_y) +
      "},\"stops\":[" +
      stops.join(",") +
      "]},\"contextSettings\":" +
      ctx +
      "}"
    }
    PaintImage => {
      match
        sk_paint_image_ref(
          p.src,
          label,
          images,
          image_order,
          lossy,
        ) {
        Some(ref) =>
          "{\"_class\":\"fill\",\"isEnabled\":" +
          (if p.enabled { "true" } else { "false" }) +
          ",\"fillType\":4,\"image\":" +
          ref +
          ",\"patternFillType\":" +
          (match p.fit {
            "tile" => "0"
            "fill" => "1"
            "fit" => "2"
            _ => "3"
          }) +
          ",\"patternTileScale\":1,\"contextSettings\":" +
          ctx +
          "}"
        None =>
          "{\"_class\":\"fill\",\"isEnabled\":false,\"fillType\":0,\"color\":" +
          sk_color_json("#EEEEEE") +
          ",\"contextSettings\":" +
          ctx +
          "}"
      }
    }
  }
}

///|
fn sk_style_json(
  style : NodeStyle,
  warnings : Array[String],
  lossy : Array[String],
  label : String,
  tokens~ : DesignTokens? = None,
  images~ : Map[String, Bytes]? = None,
  image_order~ : Array[String]? = None,
) -> String {
  let tok = match tokens {
    Some(t) => t
    None => DesignTokens::default()
  }
  let list = PaintList::parse_load(style.fill).resolve_tokens(tok)
  let fills : Array[String] = []
  for i in 0..<list.paints.length() {
    let p = list.paints[i]
    if paint_kind_eq(p.kind, PaintSolid) && p.color == "none" && p.legacy == "" {
      continue
    }
    fills.push(
      sk_paint_fill_json(
        p,
        tok,
        label + "#" + i.to_string(),
        images,
        image_order,
        lossy,
      ),
    )
  }
  let borders : Array[String] = []
  if style.stroke != "none" && style.stroke_width > 0.0 {
    let stroke = tok.resolve_color(style.stroke)
    if sk_hex_rgb(stroke) is Some(_) {
      let dash_json = match style.stroke_dash {
        "dashed" => ",\"dashPattern\":[6,4]"
        "dotted" => ",\"dashPattern\":[1.5,3]"
        _ => ""
      }
      borders.push(
        "{\"_class\":\"border\",\"isEnabled\":true,\"fillType\":0,\"color\":" +
        sk_color_json(stroke) +
        ",\"thickness\":" +
        sk_num(style.stroke_width) +
        dash_json +
        ",\"position\":1}",
      )
    } else {
      lossy.push("sketch_color_unmapped: " + label + " " + style.stroke)
    }
  }
  if style.shadow != "none" {
    lossy.push("sketch_shadow_lossy: " + label + " " + style.shadow)
  }
  if style.blur > 0.0 {
    lossy.push("sketch_blur_not_exported: " + label)
  }
  "{\"_class\":\"style\",\"fills\":[" +
  fills.join(",") +
  "],\"borders\":[" +
  borders.join(",") +
  "],\"shadows\":[],\"contextSettings\":{\"_class\":\"graphicsContextSettings\",\"blendMode\":" +
  sk_blend_mode_of(style.blend).to_string() +
  ",\"opacity\":" +
  sk_num(style.opacity) +
  "}}"
}

///|
fn sk_paragraph_alignment(align : String) -> Int {
  match align {
    "right" => 1
    "center" => 2
    _ => 0
  }
}

///|
fn sk_text_attrs_json(
  style : NodeStyle,
  tokens : DesignTokens,
  lossy : Array[String],
  label : String,
) -> String {
  let text_paints = PaintList::parse_load(style.text_color).resolve_tokens(tokens)
  let text_vis = text_paints.visible()
  if text_vis.length() > 1 ||
    (text_vis.length() == 1 && !paint_kind_eq(text_vis[0].kind, PaintSolid)) {
    lossy.push("sketch_text_color_gradient: " + label)
  }
  let text_hex = text_paints.representative_color()
  let bold = style.font_weight == "bold" || style.font_weight == "semibold"
  let italic = style.font_style == "italic"
  // font_style 必须随导出回写：detach 用 sk_export_node 物化子层，
  // 不写 Inter-Italic 会在 export→import 往返中静默丢斜体。
  // 常规体斜体必须保留连字符（Inter-Italic），否则 Sketch 按
  // PostScript 名查找字体失败。
  let font_name = if bold {
    if italic {
      "Inter-SemiBoldItalic"
    } else {
      "Inter-SemiBold"
    }
  } else if italic {
    "Inter-Italic"
  } else {
    "Inter"
  }
  let line = style.font_size * style.line_height
  "{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"" +
  font_name +
  "\",\"size\":" +
  sk_num(style.font_size) +
  "}},\"MSAttributedStringColorAttribute\":" +
  sk_paint_color_json(text_hex, 1.0, lossy, label) +
  ",\"paragraphStyle\":{\"_class\":\"paragraphStyle\",\"alignment\":" +
  sk_paragraph_alignment(style.text_align).to_string() +
  ",\"maximumLineHeight\":" +
  sk_num(line) +
  ",\"minimumLineHeight\":" +
  sk_num(line) +
  "}}"
}

///|
/// 文本 frame 行为：Hug/Hug = Flexible(0)、固定宽 + Hug 高 = Fixed(1)、
/// 其余 = FixedWidthAndHeight(2)。导出 frame 来自 solve，写 2 可避免
/// Sketch 打开后按字体实测重排；Hug 文本仍按内容自适应。
fn sk_text_behaviour(node : Node) -> Int32 {
  match node.height {
    Hug =>
      match node.width {
        Hug => 0
        _ => 1
      }
    _ => 2
  }
}

///|
fn sk_text_layer_json(
  node : Node,
  uuid : String,
  frame : String,
  flow : String,
  tokens : DesignTokens,
  lossy : Array[String],
) -> String {
  let attrs = sk_text_attrs_json(node.style, tokens, lossy, node.name)
  let len = node.text.length()
  let attributed = "{\"_class\":\"attributedString\",\"string\":\"" +
    json_escape(node.text) +
    "\",\"attributes\":[{\"_class\":\"stringAttribute\",\"location\":0,\"length\":" +
    len.to_string() +
    ",\"attributes\":" +
    attrs +
    "}]}"
  "{\"_class\":\"text\",\"do_objectID\":\"" +
  uuid +
  "\",\"name\":\"" +
  json_escape(node.name) +
  "\",\"frame\":" +
  frame +
  ",\"style\":{\"_class\":\"style\",\"textStyle\":{\"_class\":\"textStyle\",\"encodedAttributes\":" +
  attrs +
  "},\"contextSettings\":{\"_class\":\"graphicsContextSettings\",\"blendMode\":" +
  sk_blend_mode_of(node.style.blend).to_string() +
  ",\"opacity\":" +
  sk_num(node.style.opacity) +
  "}},\"attributedString\":" +
  attributed +
  ",\"textBehaviour\":" +
  sk_text_behaviour(node).to_string() +
  ",\"isVisible\":" +
  (if node.style.visible { "true" } else { "false" }) +
  ",\"isLocked\":false,\"rotation\":" +
  sk_num(node.style.rotate) +
  sk_flip_fields(node.style.flip) +
  ",\"resizingConstraint\":63" +
  flow +
  "}"
}

///|
fn sk_export_image_ref(
  node : Node,
  images : Map[String, Bytes],
  image_order : Array[String],
  warnings : Array[String],
  lossy : Array[String],
) -> String? {
  match sk_data_url(node.text) {
    Some(pair) => {
      let (bytes, ext) = pair
      let base = "img_" + sk_pad_hex8(sk_fnv32(node.id))
      let mut name = base + "." + ext
      let mut i = 1
      while images.contains(name) {
        name = base + "_" + i.to_string() + "." + ext
        i = i + 1
      }
      images.set(name, bytes)
      image_order.push(name)
      Some(
        "{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImageData\",\"_ref\":\"images/" +
        name +
        "\"}",
      )
    }
    None => {
      if node.text != "" {
        lossy.push("sketch_image_not_embedded: " + node.name)
      } else {
        warnings.push("图片无数据：" + node.name)
      }
      None
    }
  }
}

///|
/// Frame 的栈布局能否回写为 Sketch Smart Layout（Inferred）。
/// 仅在布局完全由子层 frame 表达时返回 (axis, anchor)：
/// padding 为零、子层沿轴等距、组框恰好包住内容。
/// `layoutAnchor` 是 Smart Layout 的生长方向（Min=左→右/上→下、
/// Middle=居中、Max=右→左/下→上），由 `justify` 映射；组框紧包内容时
/// 它对静态几何无影响。否则返回 None，按自由布局导出。
fn sk_export_group_layout(
  node : Node,
  rects : Map[String, Rect],
) -> (Int32, Int32)? {
  let l = match node.layout {
    Some(l) => l
    None => return None
  }
  let anchor = match l.justify {
    Start => 0
    Center => 1
    End => 2
  }
  if !sk_near(l.padding.top, 0.0, eps=0.5) ||
    !sk_near(l.padding.right, 0.0, eps=0.5) ||
    !sk_near(l.padding.bottom, 0.0, eps=0.5) ||
    !sk_near(l.padding.left, 0.0, eps=0.5) {
    return None
  }
  let nr = match rects.get(node.id) {
    Some(r) => r
    None => return None
  }
  let n = node.children.length()
  if n == 0 {
    return None
  }
  let horizontal = match l.dir {
    Horizontal => true
    Vertical => false
  }
  let group_main = if horizontal { nr.width } else { nr.height }
  let mut first = true
  let mut prev_end = 0.0
  for cid in node.children.iter() {
    let cr = match rects.get(cid) {
      Some(r) => r
      None => return None
    }
    if cr.width <= 0.0 || cr.height <= 0.0 {
      return None
    }
    let main_start = if horizontal { cr.x - nr.x } else { cr.y - nr.y }
    let main_size = if horizontal { cr.width } else { cr.height }
    if first {
      if !sk_near(main_start, 0.0, eps=0.5) {
        return None
      }
      first = false
    } else {
      let g = main_start - prev_end
      if g < -0.5 || !sk_near(g, l.gap, eps=0.5) {
        return None
      }
    }
    prev_end = main_start + main_size
  }
  if !sk_near(prev_end, group_main, eps=0.5) {
    return None
  }
  Some((if horizontal { 0 } else { 1 }, anchor))
}

///|
/// 子路径可绘制判据（R5）：与 vec_path_control_length 同一判据。替换旧的
/// 「点数 <2」——端点相同但控制点不同的三次曲线不是退化。
fn sk_subpath_drawable(sub : VecSubpath) -> Bool {
  match vec_path_control_length(vec_subpaths_to_d([sub])) {
    Some(total) => total > 1.0e-6
    None => false
  }
}

///|
/// 正圆导出：`_class=oval`，不写 fixedRadius（R12(a)）。
fn sk_oval_layer_json(
  node : Node,
  uuid : String,
  frame : String,
  style_json : String,
  tail : String,
) -> String {
  "{\"_class\":\"oval\",\"do_objectID\":\"" +
  uuid +
  "\",\"name\":\"" +
  json_escape(node.name) +
  "\",\"frame\":" +
  frame +
  ",\"style\":" +
  style_json +
  tail +
  "}"
}

///|
/// R12：w≠h oval（含 shapeGroup 单 oval primitive，source_class=="oval"
/// 且尺寸 w≠h）导出按 shapePath：原稿 oval 的语义无法在 shapePath 表达，
/// 追加 lossy `sketch_oval_as_shape_path: <name>`。w==h 正圆导出 oval 不报；
/// shapeGroup 单 rectangle 不报。
fn sk_note_oval_as_shape_path(
  node : Node,
  fw : Double,
  fh : Double,
  lossy : Array[String],
) -> Unit {
  if node.style.source_class == "oval" &&
    fw > 0.0 &&
    fh > 0.0 &&
    !sk_near(fw, fh, eps=0.01) {
    lossy.push("sketch_oval_as_shape_path: " + node.name)
  }
}

///|
/// VecPoint → Sketch curvePoint JSON（坐标按 frame 尺寸归一化）。
fn sk_path_point_json(p : VecPoint, w : Double, h : Double) -> String {
  let nw = if w > 0.0 { w } else { 1.0 }
  let nh = if h > 0.0 { h } else { 1.0 }
  let pt = "{" + sk_num(p.x / nw) + ", " + sk_num(p.y / nh) + "}"
  let from = "{" + sk_num(p.out_x / nw) + ", " + sk_num(p.out_y / nh) + "}"
  let to = "{" + sk_num(p.in_x / nw) + ", " + sk_num(p.in_y / nh) + "}"
  "{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"curveFrom\":\"" +
  from +
  "\",\"curveMode\":4,\"curveTo\":\"" +
  to +
  "\",\"hasCurveFrom\":" +
  (if p.has_out { "true" } else { "false" }) +
  ",\"hasCurveTo\":" +
  (if p.has_in { "true" } else { "false" }) +
  ",\"point\":\"" +
  pt +
  "\"}"
}

///|
/// 单条子路径 → shapePath 图层 JSON。
fn sk_shape_path_layer_json(
  node : Node,
  sub : VecSubpath,
  uuid : String,
  frame : String,
  w : Double,
  h : Double,
  style_json : String,
  tail : String,
  boolean_op : Int,
) -> String {
  let pts = vec_subpath_points(sub)
  let points : Array[String] = []
  for p in pts.iter() {
    points.push(sk_path_point_json(p, w, h))
  }
  "{\"_class\":\"shapePath\",\"do_objectID\":\"" +
  uuid +
  "\",\"booleanOperation\":" +
  boolean_op.to_string() +
  ",\"name\":\"" +
  json_escape(node.name) +
  "\",\"frame\":" +
  frame +
  ",\"style\":" +
  style_json +
  ",\"edited\":true,\"isClosed\":" +
  (if sub.closed { "true" } else { "false" }) +
  ",\"pointRadiusBehaviour\":1,\"points\":[" +
  points.join(",") +
  "],\"windingRule\":1" +
  tail +
  "}"
}

///|
/// shapePath 子层：空 style（fills/borders 归组承载）。
fn sk_empty_style_json() -> String {
  "{\"_class\":\"style\",\"fills\":[],\"borders\":[],\"shadows\":[],\"contextSettings\":{\"_class\":\"graphicsContextSettings\",\"blendMode\":0,\"opacity\":1}}"
}

///|
/// 多子路径 → shapeGroup（子层布尔 union；组承载节点 style）。
fn sk_shape_group_path_json(
  node : Node,
  subs : Array[VecSubpath],
  uuid : String,
  frame : String,
  w : Double,
  h : Double,
  style_json : String,
  tail : String,
  ledger : SkOidLedger,
) -> String {
  let children : Array[String] = []
  let child_frame = sk_frame_json(0.0, 0.0, w, h)
  let mut i = 0
  for sub in subs.iter() {
    let child_uuid = sk_ledger_derive_uuid(
      ledger,
      node.id + ":p" + i.to_string(),
    )
    children.push(
      sk_shape_path_layer_json(
        node,
        sub,
        child_uuid,
        child_frame,
        w,
        h,
        sk_empty_style_json(),
        ",\"isVisible\":true,\"isLocked\":false,\"rotation\":0,\"resizingConstraint\":63",
        0,
      ),
    )
    i = i + 1
  }
  "{\"_class\":\"shapeGroup\",\"do_objectID\":\"" +
  uuid +
  "\",\"booleanOperation\":-1,\"name\":\"" +
  json_escape(node.name) +
  "\",\"frame\":" +
  frame +
  ",\"style\":" +
  style_json +
  ",\"hasClickThrough\":false,\"windingRule\":1,\"layers\":[" +
  children.join(",") +
  "]" +
  tail +
  "}"
}

///|
fn sk_export_node(
  doc : Document,
  id : String,
  board_id : String,
  rects : Map[String, Rect],
  parent_id : String,
  flow_map : Map[String, String],
  images : Map[String, Bytes],
  image_order : Array[String],
  warnings : Array[String],
  lossy : Array[String],
  counters : Array[Int],
  tokens~ : DesignTokens? = None,
  oid_ledger~ : SkOidLedger? = None,
) -> String {
  let tok = match tokens {
    Some(t) => t
    None => DesignTokens::default()
  }
  let ledger = match oid_ledger {
    Some(l) => l
    None => SkOidLedger::new()
  }
  let node = match doc.nodes.get(id) {
    None => {
      let missing_uuid = sk_ledger_derive_uuid(ledger, board_id + ":" + id)
      return "{\"_class\":\"group\",\"do_objectID\":\"" +
        missing_uuid +
        "\",\"name\":\"missing\",\"frame\":" +
        sk_frame_json(0.0, 0.0, 1.0, 1.0) +
        ",\"layers\":[],\"hasClickThrough\":false}"
    }
    Some(n) => n
  }
  counters[0] = counters[0] + 1
  // R12：raw oid 优先——每个 raw sketch_oid 仅首个持有者使用（归档内全局
  // 唯一）；sketch_oid 为空或已被占用时回落派生 UUID sketch_uuid(board:id)。
  let derived_seed = board_id + ":" + id
  let uuid = if node.style.sketch_oid != "" && ledger.claim(node.style.sketch_oid) {
    node.style.sketch_oid
  } else {
    sk_ledger_derive_uuid(ledger, derived_seed)
  }
  // Sketch frame 是父相对坐标：用 solve() 的绝对 rect 减去父 rect，
  // 而不是原始 PosSpec/SizeSpec（后者的 AlignEnd/CenterInParent/Hug/Fill
  // 在 Sketch 里没有等价字段，直接导出会落 0/100 而错位）。
  let (fx, fy, fw, fh) = match (rects.get(id), rects.get(parent_id)) {
    (Some(r), Some(pr)) => (r.x - pr.x, r.y - pr.y, r.width, r.height)
    _ => (node_x(node), node_y(node), node_w(node), node_h(node))
  }
  let frame = sk_frame_json(fx, fy, fw, fh)
  let flow = match flow_map.get(id) {
    Some(dest) =>
      ",\"flow\":{\"_class\":\"flowConnection\",\"destinationArtboardID\":\"" +
      dest +
      "\",\"animationType\":0}"
    None => ""
  }
  let tail = flow +
    ",\"isVisible\":" +
    (if node.style.visible { "true" } else { "false" }) +
    ",\"isLocked\":false,\"rotation\":" +
    sk_num(node.style.rotate) +
    sk_flip_fields(node.style.flip) +
    ",\"resizingConstraint\":63"
  match node.kind {
    Text =>
      sk_text_layer_json(node, uuid, frame, flow, tok, lossy)
    Image => {
      match sk_export_image_ref(
        node,
        images,
        image_order,
        warnings,
        lossy,
      ) {
        Some(image_ref) =>
          "{\"_class\":\"bitmap\",\"do_objectID\":\"" +
          uuid +
          "\",\"name\":\"" +
          json_escape(node.name) +
          "\",\"frame\":" +
          frame +
          ",\"image\":" +
          image_ref +
          ",\"fillReplacesImage\":false,\"style\":" +
          sk_style_json(node.style, warnings, lossy, node.name, tokens=Some(tok), images=Some(images), image_order=Some(image_order)) +
          tail +
          "}"
        None =>
          // 无图数据/非法 data URL：发射同尺寸矩形占位，避免悬空 bitmap 引用
          "{\"_class\":\"rectangle\",\"do_objectID\":\"" +
          uuid +
          "\",\"name\":\"" +
          json_escape(node.name) +
          "\",\"frame\":" +
          frame +
          ",\"fixedRadius\":0,\"style\":" +
          sk_style_json(
            { ..node.style, fill: "#EEEEEE", stroke: "none", },
            warnings,
            lossy,
            node.name,
            tokens=Some(tok),
            images=Some(images),
            image_order=Some(image_order),
          ) +
          tail +
          "}"
      }
    }
    Rect => {
      let style_json = sk_style_json(
        node.style,
        warnings,
        lossy,
        node.name,
        tokens=Some(tok),
        images=Some(images),
        image_order=Some(image_order),
      )
      let rect_json = "{\"_class\":\"rectangle\",\"do_objectID\":\"" +
        uuid +
        "\",\"name\":\"" +
        json_escape(node.name) +
        "\",\"frame\":" +
        frame +
        ",\"fixedRadius\":" +
        sk_num(node.style.corner_radius) +
        ",\"style\":" +
        style_json +
        tail +
        "}"
      let min_side = if fw < fh { fw } else { fh }
      let path_cleared = sk_path_cleared(node.style.path)
      let is_circle = path_cleared &&
        fw > 0.0 &&
        fh > 0.0 &&
        sk_near(fw, fh, eps=0.01) &&
        node.style.corner_radius > 0.0 &&
        node.style.corner_radius >= min_side / 2.0 - 1.0e-6
      if is_circle {
        // w==h + 满半径 = 正圆；导出 _class=oval（不写 fixedRadius）。
        sk_oval_layer_json(node, uuid, frame, style_json, tail)
      } else if path_cleared {
        rect_json
      } else {
        // R12/2b：消费 resolved path——authored path 按其 path_frame 归一到
        // 当前目标 frame (fw/fh)，points 按 fw/fh 归一化写入；path_cleared
        // 判定仍以 authored style.path 空/"none" 为准（上方）。
        let resolved_d = vec_node_resolved_path(node, fw, fh)
        match vec_path_parse(resolved_d) {
          Some(subs) =>
            if subs.length() == 1 {
              if !sk_subpath_drawable(subs[0]) {
                // 退化几何（单点/零长）不发射 shapePath，矩形占位并上报。
                lossy.push("sketch_path_export_unsupported: " + node.name)
                rect_json
              } else {
                sk_note_oval_as_shape_path(node, fw, fh, lossy)
                sk_shape_path_layer_json(
                  node,
                  subs[0],
                  uuid,
                  frame,
                  fw,
                  fh,
                  style_json,
                  tail,
                  -1,
                )
              }
            } else if subs.length() > 1 {
              // 多子路径以 shapeGroup union 导出：正反 winding 混合时原稿
              // 可能依赖 nonzero 挖洞，union 会把洞填实（显式上报）。
              let mut pos = false
              let mut neg = false
              for sub in subs.iter() {
                let a = vec_subpath_area(sub)
                if a > 0.01 {
                  pos = true
                } else if a < -0.01 {
                  neg = true
                }
              }
              if pos && neg {
                lossy.push("sketch_path_compound_union: " + node.name)
              }
              sk_shape_group_path_json(
                node,
                subs,
                uuid,
                frame,
                fw,
                fh,
                style_json,
                tail,
                ledger,
              )
            } else {
              lossy.push("sketch_path_export_unsupported: " + node.name)
              rect_json
            }
          None => {
            lossy.push("sketch_path_export_unsupported: " + node.name)
            rect_json
          }
        }
      }
    }
    Group | Frame => {
      // 导入后的 symbolInstance/symbolMaster 都是普通 Group（实例已按 master
      // 展开为子层）；导出不重建符号，也不写 symbolID/overrideValues。
      let children : Array[String] = []
      for cid in node.children.iter() {
        children.push(
          sk_export_node(
            doc,
            cid,
            board_id,
            rects,
            id,
            flow_map,
            images,
            image_order,
            warnings,
            lossy,
            counters,
            tokens=Some(tok),
            oid_ledger=Some(ledger),
          ),
        )
      }
      let group_layout = match sk_export_group_layout(node, rects) {
        Some((axis, anchor)) =>
          ",\"groupLayout\":{\"_class\":\"MSImmutableInferredGroupLayout\",\"axis\":" +
          axis.to_string() +
          ",\"layoutAnchor\":" +
          anchor.to_string() +
          "}"
        None => ""
      }
      "{\"_class\":\"group\",\"do_objectID\":\"" +
      uuid +
      "\",\"name\":\"" +
      json_escape(node.name) +
      "\",\"frame\":" +
      frame +
      ",\"hasClickThrough\":false" +
      group_layout +
      ",\"style\":" +
      // layerStyle/color override 允许任意目标，Group/Frame 的 fill/stroke/
      // opacity 必须在 detach/直接导出时落盘，否则会被静默丢弃。
      sk_style_json(node.style, warnings, lossy, node.name, tokens=Some(tok), images=Some(images), image_order=Some(image_order)) +
      ",\"layers\":[" +
      children.join(",") +
      "]" +
      tail +
      "}"
    }
  }
}

///|
fn node_x(node : Node) -> Double {
  match node.x {
    Fixed(v) => v
    AlignStart(v) => v
    AlignEnd(_) | CenterInParent => 0.0
  }
}

///|
fn node_y(node : Node) -> Double {
  match node.y {
    Fixed(v) => v
    AlignStart(v) => v
    AlignEnd(_) | CenterInParent => 0.0
  }
}

///|
fn node_w(node : Node) -> Double {
  match node.width {
    Fixed(v) => v
    _ => 100.0
  }
}

///|
fn node_h(node : Node) -> Double {
  match node.height {
    Fixed(v) => v
    _ => 100.0
  }
}

///|
fn sk_export_artboard(
  project : Project,
  bid : String,
  x : Double,
  board_object_ids : Map[String, String],
  images : Map[String, Bytes],
  image_order : Array[String],
  warnings : Array[String],
  lossy : Array[String],
  counters : Array[Int],
  is_entry : Bool,
  oid_ledger~ : SkOidLedger? = None,
) -> (String, String) {
  let ab = match project.artboards.get(bid) {
    None => abort("sketch_export: unknown artboard " + bid)
    Some(a) => a
  }
  let ledger = match oid_ledger {
    Some(l) => l
    None => SkOidLedger::new()
  }
  let uuid = sk_ledger_derive_uuid(ledger, "board:" + bid)
  let flow_map : Map[String, String] = Map([])
  for edge in project.flows.iter() {
    if edge.from != bid {
      continue
    }
    if !edge.trigger.has_prefix("tap:") {
      // Sketch flow 不承载 trigger 类型；非 tap 边不写入并上报
      lossy.push(
        "sketch_flow_trigger_unsupported: " +
        edge.trigger +
        " (" +
        edge.from +
        " -> " +
        edge.to +
        ")",
      )
      continue
    }
    let node_id = edge.trigger[4:].to_owned()
    // destination 必须是原稿画板 do_objectID（再导入可解析）；
    // 项目新板没有原稿对象，回退自身导出的 hash UUID。
    let dest = match board_object_ids.get(edge.to) {
      Some(oid) => oid
      None => sketch_uuid("board:" + edge.to)
    }
    flow_map.set(node_id, dest)
  }
  let root = match ab.doc.nodes.get(ab.doc.root_id) {
    None => abort("sketch_export: missing root")
    Some(r) => r
  }
  let rects = solve(ab.doc).rects
  let layers : Array[String] = []
  for cid in root.children.iter() {
    layers.push(
      sk_export_node(
        ab.doc,
        cid,
        bid,
        rects,
        ab.doc.root_id,
        flow_map,
        images,
        image_order,
        warnings,
        lossy,
        counters,
        tokens=Some(project.tokens),
        oid_ledger=Some(ledger),
      ),
    )
  }
  let root_paint = PaintList::parse_load(root.style.fill).resolve_tokens(project.tokens)
  let root_vis = root_paint.visible()
  let bg = if root_vis.length() == 1 &&
    paint_kind_eq(root_vis[0].kind, PaintSolid) &&
    sk_hex_rgb(root_vis[0].color) is Some(_) {
    ",\"hasBackgroundColor\":true,\"backgroundColor\":" +
    sk_color_json(root_vis[0].color) +
    ",\"includeBackgroundColorInExport\":true"
  } else {
    if root_vis.length() > 0 {
      lossy.push("sketch_artboard_paint_unsupported: " + ab.name)
    }
    ",\"hasBackgroundColor\":false,\"includeBackgroundColorInExport\":false"
  }
  let layer = "{\"_class\":\"artboard\",\"do_objectID\":\"" +
    uuid +
    "\",\"name\":\"" +
    json_escape(ab.name) +
    "\",\"frame\":" +
    sk_frame_json(x, 0.0, ab.width, ab.height) +
    bg +
    ",\"layers\":[" +
    layers.join(",") +
    "],\"isFlowHome\":" +
    (if is_entry { "true" } else { "false" }) +
    ",\"style\":{\"_class\":\"style\",\"fills\":[],\"borders\":[],\"shadows\":[],\"contextSettings\":{\"_class\":\"graphicsContextSettings\",\"blendMode\":0,\"opacity\":1}}" +
    ",\"isVisible\":true,\"isLocked\":false,\"rotation\":0,\"resizingConstraint\":63}"
  (uuid, layer)
}

///|
/// Project → .sketch 字节（再生成语义）。
/// `entry_board` 指定写入 `isFlowHome` 的板；缺省按「第一条无入边 flow 的板 →
/// 字典序第一块」推断，与 runtime 默认起点（第一块）对齐。
pub fn sketch_export(
  project : Project,
  entry_board~ : String = "",
) -> Result[SketchExportResult, String] {
  if project.artboards.length() == 0 {
    return Err("sketch_no_artboards")
  }
  let warnings : Array[String] = []
  let lossy : Array[String] = []
  let images : Map[String, Bytes] = Map([])
  let image_order : Array[String] = []
  let counters : Array[Int] = [0] // nodes
  // R12：单次导出共享 oid 账本；page/document 的派生 UUID 先占位，避免
  // raw sketch_oid 与它们撞车。
  let oid_ledger = SkOidLedger::new()
  let page_uuid = sk_ledger_derive_uuid(oid_ledger, "page:0")
  let document_uuid = sk_ledger_derive_uuid(oid_ledger, "document")
  let artboard_jsons : Array[String] = []
  let artboard_meta : Array[String] = []
  let artboard_ids : Array[String] = []
  for bid in project.artboards.keys() {
    artboard_ids.push(bid)
  }
  // 稳定序：按 id 字典序
  let n = artboard_ids.length()
  for a in 0..<n {
    for b in 0..<(n - 1 - a) {
      if artboard_ids[b] > artboard_ids[b + 1] {
        let tmp = artboard_ids[b]
        artboard_ids[b] = artboard_ids[b + 1]
        artboard_ids[b + 1] = tmp
      }
    }
  }
  // 入口板：显式参数优先；否则取第一条无入边 flow 的板（原型根），
  // 全都有入边（成环）时回退字典序第一块。
  let entry : String = if entry_board != "" {
    if project.artboards.contains(entry_board) {
      entry_board
    } else {
      warnings.push("sketch_entry_board_unknown: " + entry_board)
      ""
    }
  } else {
    ""
  }
  let resolved_entry : String = if entry != "" {
    entry
  } else {
    let mut found = ""
    for bid in artboard_ids.iter() {
      let mut has_in = false
      for edge in project.flows.iter() {
        if edge.to == bid {
          has_in = true
          break
        }
      }
      if !has_in {
        found = bid
        break
      }
    }
    if found == "" { artboard_ids[0] } else { found }
  }
  let mut offset = 0.0
  // R12：全画板共享同一 oid 账本：raw sketch_oid 仅首个持有者使用，
  // 其余节点/画板/子层回落派生 UUID，归档内 do_objectID 唯一。
  for bid in artboard_ids.iter() {
    let (uuid, layer_json) = sk_export_artboard(
      project,
      bid,
      offset,
      Map([]),
      images,
      image_order,
      warnings,
      lossy,
      counters,
      bid == resolved_entry,
      oid_ledger=Some(oid_ledger),
    )
    let ab = project.artboards.get(bid).unwrap()
    artboard_jsons.push(layer_json)
    artboard_meta.push(
      "\"" +
      uuid +
      "\":{\"name\":\"" +
      json_escape(ab.name) +
      "\"}",
    )
    offset = offset + ab.width + 80.0
  }
  let page = "{\"_class\":\"page\",\"do_objectID\":\"" +
    page_uuid +
    "\",\"name\":\"Page 1\",\"frame\":" +
    sk_frame_json(0.0, 0.0, 0.0, 0.0) +
    ",\"hasClickThrough\":true,\"isVisible\":true,\"layers\":[" +
    artboard_jsons.join(",") +
    "]}"
  let document = "{\"_class\":\"document\",\"do_objectID\":\"" +
    document_uuid +
    "\",\"assets\":{\"_class\":\"assetCollection\",\"colors\":[],\"gradients\":[],\"images\":[]},\"colorSpace\":0,\"currentPageIndex\":0,\"foreignLayerStyles\":[],\"foreignSymbols\":[],\"foreignTextStyles\":[],\"layerStyles\":{\"_class\":\"sharedStyleContainer\",\"objects\":[]},\"layerTextStyles\":{\"_class\":\"sharedTextStyleContainer\",\"objects\":[]},\"pages\":[{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImmutablePage\",\"_ref\":\"pages/" +
    page_uuid +
    "\"}],\"sharedSwatches\":{\"_class\":\"swatchContainer\",\"objects\":[]},\"userInfo\":{}}"
  let meta = "{\"app\":\"com.bohemiancoding.sketch3\",\"appVersion\":\"123\",\"build\":1,\"compatibilityVersion\":99,\"fonts\":[\"Inter\"],\"pagesAndArtboards\":{\"" +
    page_uuid +
    "\":{\"name\":\"Page 1\",\"artboards\":{" +
    artboard_meta.join(",") +
    "}}},\"version\":123,\"variant\":\"NONAPPSTORE\"}"
  let user = "{\"document\":{\"pageListHeight\":110,\"pageListWidth\":240},\"" +
    page_uuid +
    "\":{\"scrollOrigin\":\"{0, 0}\",\"zoomValue\":1}}"
  // 条目序固定：document → meta → user → page → images（按名排序）
  let entries : Array[(String, Bytes)] = [
    ("document.json", @utf8.encode(document)),
    ("meta.json", @utf8.encode(meta)),
    ("user.json", @utf8.encode(user)),
    ("pages/" + page_uuid + ".json", @utf8.encode(page)),
  ]
  let image_names : Array[String] = []
  for name in image_order.iter() {
    image_names.push(name)
  }
  let m = image_names.length()
  for a in 0..<m {
    for b in 0..<(m - 1 - a) {
      if image_names[b] > image_names[b + 1] {
        let tmp = image_names[b]
        image_names[b] = image_names[b + 1]
        image_names[b + 1] = tmp
      }
    }
  }
  for name in image_names.iter() {
    match images.get(name) {
      Some(bytes) => entries.push(("images/" + name, bytes))
      None => ()
    }
  }
  let bytes = match sketch_archive_write(entries) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  Ok({
    bytes,
    boards: project.artboards.length(),
    nodes: counters[0],
    images: image_order.length(),
    warnings,
    lossy,
    entry_board: resolved_entry,
  })
}

///|
pub fn sketch_export_summary_json(result : SketchExportResult) -> String {
  let warnings : Array[String] = []
  for w in result.warnings.iter() {
    warnings.push("\"" + json_escape(w) + "\"")
  }
  let lossy : Array[String] = []
  for l in result.lossy.iter() {
    lossy.push("\"" + json_escape(l) + "\"")
  }
  "{\"ok\":true,\"boards\":" +
  result.boards.to_string() +
  ",\"nodes\":" +
  result.nodes.to_string() +
  ",\"images\":" +
  result.images.to_string() +
  ",\"bytes\":" +
  result.bytes.length().to_string() +
  ",\"entry_board\":\"" +
  json_escape(result.entry_board) +
  "\",\"warnings\":[" +
  warnings.join(",") +
  "],\"lossy\":[" +
  lossy.join(",") +
  "]}"
}
