/// Sketch JSON 共用工具：字段读取、颜色/框架/样式、确定性 UUID、data URL。
/// 语义映射在 sketch_import.mbt / sketch_export.mbt。

///|
fn sk_jstr(j : @json.Json, key : String, fallback~ : String = "") -> String {
  match j.value(key) {
    Some(v) =>
      match v.as_string() {
        Some(s) => s
        None => fallback
      }
    None => fallback
  }
}

///|
fn sk_jnum(j : @json.Json, key : String, fallback~ : Double = 0.0) -> Double {
  match j.value(key) {
    Some(v) =>
      match v.as_number() {
        Some(n) => n
        None => fallback
      }
    None => fallback
  }
}

///|
fn sk_jbool(j : @json.Json, key : String, fallback~ : Bool = false) -> Bool {
  match j.value(key) {
    Some(v) =>
      match v.as_bool() {
        Some(b) => b
        None => fallback
      }
    None => fallback
  }
}

///|
fn sk_jobj(j : @json.Json, key : String) -> @json.Json? {
  match j.value(key) {
    Some(v) =>
      match v.as_object() {
        Some(_) => Some(v)
        None => None
      }
    None => None
  }
}

///|
fn sk_jarr(j : @json.Json, key : String) -> Array[@json.Json] {
  match j.value(key) {
    Some(v) =>
      match v.as_array() {
        Some(a) => a
        None => []
      }
    None => []
  }
}

///|
fn sk_jclass(j : @json.Json) -> String {
  sk_jstr(j, "_class")
}

///|
fn sk_hex_digit(code : Int) -> Int {
  if code >= 48 && code <= 57 {
    code - 48
  } else if code >= 65 && code <= 70 {
    code - 55
  } else if code >= 97 && code <= 102 {
    code - 87
  } else {
    -1
  }
}

///|
/// `#RRGGBB` → (r,g,b) 0..255；非法返回 None。
fn sk_hex_rgb(hex : String) -> (Int, Int, Int)? {
  let h = hex.trim().to_lower()
  if h.length() != 7 || h[0:1].to_owned() != "#" {
    return None
  }
  let chars = h.to_array()
  let r1 = sk_hex_digit(chars[1].to_int())
  let r2 = sk_hex_digit(chars[2].to_int())
  let g1 = sk_hex_digit(chars[3].to_int())
  let g2 = sk_hex_digit(chars[4].to_int())
  let b1 = sk_hex_digit(chars[5].to_int())
  let b2 = sk_hex_digit(chars[6].to_int())
  if r1 < 0 || r2 < 0 || g1 < 0 || g2 < 0 || b1 < 0 || b2 < 0 {
    return None
  }
  Some((r1 * 16 + r2, g1 * 16 + g2, b1 * 16 + b2))
}

///|
/// Sketch color `{red,green,blue,alpha}`（0..1）→ `#rrggbb`。
fn sk_color_hex(j : @json.Json) -> String {
  let r = sk_jnum(j, "red", fallback=0.0)
  let g = sk_jnum(j, "green", fallback=0.0)
  let b = sk_jnum(j, "blue", fallback=0.0)
  let ri = if r < 0.0 {
    0
  } else if r > 1.0 {
    255
  } else {
    (r * 255.0 + 0.5).to_int()
  }
  let gi = if g < 0.0 {
    0
  } else if g > 1.0 {
    255
  } else {
    (g * 255.0 + 0.5).to_int()
  }
  let bi = if b < 0.0 {
    0
  } else if b > 1.0 {
    255
  } else {
    (b * 255.0 + 0.5).to_int()
  }
  "#" + sk_hex2(ri) + sk_hex2(gi) + sk_hex2(bi)
}

///|
/// Sketch color 的 alpha（0..1，缺省 1）；越界 clamp。
fn sk_color_alpha(j : @json.Json) -> Double {
  let a = sk_jnum(j, "alpha", fallback=1.0)
  if a < 0.0 {
    0.0
  } else if a > 1.0 {
    1.0
  } else {
    a
  }
}

///|
fn sk_hex2(v : Int) -> String {
  let digits = "0123456789abcdef"
  let hi = (v / 16) % 16
  let lo = v % 16
  digits[hi:hi + 1].to_owned() + digits[lo:lo + 1].to_owned()
}

///|
/// 0..1 clamp（NaN/Inf 回退 fallback）：opacity/alpha 合并的统一守卫，
/// 避免 base alpha=0 的除法与越界上下文把 NaN 写进节点样式。
fn sk_clamp01(v : Double, fallback~ : Double = 1.0) -> Double {
  if v.is_nan() || v.is_inf() {
    return fallback
  }
  if v < 0.0 {
    0.0
  } else if v > 1.0 {
    1.0
  } else {
    v
  }
}

///|
/// Sketch blendMode → canonical blend 名。16/17（plus/unknown）返回 None。
fn sk_blend_name(mode : Double) -> String? {
  match mode.to_int() {
    0 => Some("normal")
    1 => Some("darken")
    2 => Some("multiply")
    3 => Some("color-burn")
    4 => Some("lighten")
    5 => Some("screen")
    6 => Some("color-dodge")
    7 => Some("overlay")
    8 => Some("soft-light")
    9 => Some("hard-light")
    10 => Some("difference")
    11 => Some("exclusion")
    12 => Some("hue")
    13 => Some("saturation")
    14 => Some("color")
    15 => Some("luminosity")
    _ => None
  }
}

///|
/// 渐变 from/to（Sketch 单位空间）→ 线性角度（度）。
fn sk_gradient_angle(from : @json.Json, to : @json.Json) -> Double {
  let fx = sk_jnum(from, "x", fallback=0.0)
  let fy = sk_jnum(from, "y", fallback=0.0)
  let tx = sk_jnum(to, "x", fallback=1.0)
  let ty = sk_jnum(to, "y", fallback=0.0)
  let dx = tx - fx
  let dy = ty - fy
  if dx == 0.0 && dy == 0.0 {
    return 90.0
  }
  let pi = 3.141592653589793
  let mut deg = @math.atan2(dy, dx) * 180.0 / pi
  while deg < 0.0 {
    deg = deg + 360.0
  }
  while deg >= 360.0 {
    deg = deg - 360.0
  }
  deg
}

///|
/// fills[] → canonical paint-list。顺序/disabled/每层
/// contextSettings.opacity+blendMode/gradient stops/pattern image 全量映射；
/// 角向/噪声/pattern transform 走 lossy 键。
fn sk_paint_list(
  style : @json.Json,
  archive : SketchArchive,
  warnings : Array[String],
  lossy : Array[String],
  name : String,
) -> String {
  let paints : Array[Paint] = []
  for fill in sk_jarr(style, "fills").iter() {
    let enabled = sk_jbool(fill, "isEnabled", fallback=true)
    let ft = sk_jnum(fill, "fillType", fallback=0.0)
    let ctx = match sk_jobj(fill, "contextSettings") {
      Some(c) => c
      None => @json.Json::null()
    }
    let paint_alpha = sk_clamp01(sk_jnum(ctx, "opacity", fallback=1.0))
    let blend = match sk_blend_name(sk_jnum(ctx, "blendMode", fallback=0.0)) {
      Some(b) => b
      None => {
        lossy.push("sketch_blend_unsupported: " + name)
        "normal"
      }
    }
    if ft == 0.0 {
      match fill.value("color") {
        Some(c) =>
          paints.push({
            kind: PaintSolid,
            enabled,
            color: sk_color_hex(c),
            stops: [],
            angle: 0.0,
            cx: 0.0,
            cy: 0.0,
            radius: 0.0,
            fit: "",
            src: "",
            alpha: paint_alpha * sk_color_alpha(c),
            blend,
            legacy: "",
          })
        None => lossy.push("sketch_fill_unknown: " + name)
      }
    } else if ft == 1.0 {
      let g = match sk_jobj(fill, "gradient") {
        Some(g) => g
        None => {
          lossy.push("sketch_gradient_empty: " + name)
          continue
        }
      }
      let raw_stops = sk_jarr(g, "stops")
      if raw_stops.length() == 0 {
        lossy.push("sketch_gradient_empty: " + name)
        continue
      }
      if raw_stops.length() < 2 {
        lossy.push("sketch_gradient_single_stop: " + name)
        continue
      }
      let stops : Array[PaintStop] = []
      for st in raw_stops.iter() {
        match st.value("color") {
          Some(c) =>
            stops.push({
              offset: sk_clamp01(sk_jnum(st, "position", fallback=0.0)),
              color: sk_color_hex(c),
              alpha: sk_color_alpha(c),
            })
          None => ()
        }
      }
      if stops.length() == 0 {
        lossy.push("sketch_gradient_empty: " + name)
        continue
      }
      let gtype = sk_jnum(g, "gradientType", fallback=0.0).to_int()
      let kind = if gtype == 1 { PaintRadial } else { PaintLinear }
      if gtype == 2 || gtype == 3 {
        lossy.push("sketch_gradient_angular: " + name)
      }
      let from = match sk_jobj(g, "from") {
        Some(v) => v
        None => @json.Json::null()
      }
      let to = match sk_jobj(g, "to") {
        Some(v) => v
        None => @json.Json::null()
      }
      let angle = sk_gradient_angle(from, to)
      let fx = sk_jnum(from, "x", fallback=0.0)
      let fy = sk_jnum(from, "y", fallback=0.0)
      let tx = sk_jnum(to, "x", fallback=1.0)
      let ty = sk_jnum(to, "y", fallback=0.0)
      let dx = tx - fx
      let dy = ty - fy
      let radius = Double::sqrt(dx * dx + dy * dy)
      paints.push({
        kind,
        enabled,
        color: "",
        stops,
        angle,
        cx: fx,
        cy: fy,
        radius: if radius > 0.0 { radius } else { 0.5 },
        fit: "",
        src: "",
        alpha: paint_alpha,
        blend,
        legacy: "",
      })
    } else if ft == 4.0 {
      let fit = match sk_jnum(fill, "patternFillType", fallback=0.0).to_int() {
        0 => "tile"
        1 => "fill"
        2 => "fit"
        3 => "stretch"
        _ => "fill"
      }
      if sk_jnum(fill, "patternTileScale", fallback=1.0) != 1.0 {
        lossy.push("sketch_pattern_transform: " + name)
      }
      let ref = match sk_jobj(fill, "image") {
        Some(img) => sk_jstr(img, "_ref")
        None => ""
      }
      if ref == "" {
        lossy.push("sketch_pattern_image_missing: " + name)
      } else {
        match sk_image_data_url(archive, ref) {
          Some(data) =>
            paints.push({
              kind: PaintImage,
              enabled,
              color: "",
              stops: [],
              angle: 0.0,
              cx: 0.0,
              cy: 0.0,
              radius: 0.0,
              fit,
              src: data,
              alpha: paint_alpha,
              blend,
              legacy: "",
            })
          None => {
            warnings.push("sketch_image_missing: " + ref)
            lossy.push("sketch_pattern_image_missing: " + name)
          }
        }
      }
    } else if ft == 5.0 {
      lossy.push("sketch_noise_fill: " + name)
    } else {
      lossy.push("sketch_fill_unknown: " + name)
    }
  }
  PaintList::{ paints }.to_text()
}

///|
/// 样式里第一个启用的实色填充；渐变取第一个 stop。找不到返回 "none"。
fn sk_fill_hex(style : @json.Json) -> String {
  for fill in sk_jarr(style, "fills").iter() {
    if !sk_jbool(fill, "isEnabled", fallback=true) {
      continue
    }
    match fill.value("color") {
      Some(c) => return sk_color_hex(c)
      None => ()
    }
    // 渐变：gradient.stops[0].color
    match fill.value("gradient") {
      Some(g) => {
        let stops = sk_jarr(g, "stops")
        if stops.length() > 0 {
          match stops[0].value("color") {
            Some(c) => return sk_color_hex(c)
            None => ()
          }
        }
      }
      None => ()
    }
  }
  "none"
}

///|
/// 与 sk_fill_hex 同一只填充的 alpha；无填充返回 1.0。
fn sk_fill_alpha(style : @json.Json) -> Double {
  for fill in sk_jarr(style, "fills").iter() {
    if !sk_jbool(fill, "isEnabled", fallback=true) {
      continue
    }
    match fill.value("color") {
      Some(c) => return sk_color_alpha(c)
      None => ()
    }
    match fill.value("gradient") {
      Some(g) => {
        let stops = sk_jarr(g, "stops")
        if stops.length() > 0 {
          match stops[0].value("color") {
            Some(c) => return sk_color_alpha(c)
            None => ()
          }
        }
      }
      None => ()
    }
  }
  1.0
}

///|
fn sk_border(style : @json.Json) -> (String, Double) {
  for b in sk_jarr(style, "borders").iter() {
    if !sk_jbool(b, "isEnabled", fallback=true) {
      continue
    }
    let color = match b.value("color") {
      Some(c) => sk_color_hex(c)
      None => "none"
    }
    let w = sk_jnum(b, "thickness", fallback=1.0)
    return (color, w)
  }
  ("none", 0.0)
}

///|
/// 首个启用 border 的 dashPattern → 引擎三态线型。
/// dashPattern 的具体间距不保留（导出写回规范 [6,4]/[1.5,3]）。
fn sk_dash_of_border(b : @json.Json) -> String {
  let arr = sk_jarr(b, "dashPattern")
  if arr.length() == 0 {
    return "solid"
  }
  let first = match arr[0].as_number() {
    Some(v) => v
    None => 0.0
  }
  if first <= 1.5 {
    "dotted"
  } else {
    "dashed"
  }
}

///|
fn sk_border_dash(style : @json.Json) -> String {
  for b in sk_jarr(style, "borders").iter() {
    if !sk_jbool(b, "isEnabled", fallback=true) {
      continue
    }
    return sk_dash_of_border(b)
  }
  "solid"
}

///|
/// Sketch 水平/垂直翻转 → NodeStyle.flip 单字段。
fn sk_flip_of(layer : @json.Json) -> String {
  let h = sk_jbool(layer, "isFlippedHorizontal", fallback=false)
  let v = sk_jbool(layer, "isFlippedVertical", fallback=false)
  if h && v {
    "both"
  } else if h {
    "h"
  } else if v {
    "v"
  } else {
    "none"
  }
}

///|
fn sk_layer_style(
  layer : @json.Json,
  archive : SketchArchive,
  warnings : Array[String],
  lossy : Array[String],
  name : String,
) -> NodeStyle {
  let style = match sk_jobj(layer, "style") {
    Some(s) => s
    None => @json.Json::null()
  }
  let fill = sk_paint_list(style, archive, warnings, lossy, name)
  let (stroke, stroke_w) = sk_border(style)
  let ctx = match sk_jobj(style, "contextSettings") {
    Some(c) => c
    None => @json.Json::null()
  }
  // 节点 opacity 只来自 contextSettings；fill 每层 alpha 在 paint 栈内。
  let opacity = sk_jnum(ctx, "opacity", fallback=1.0)
  let opacity = if opacity < 0.0 {
    0.0
  } else if opacity > 1.0 {
    1.0
  } else {
    opacity
  }
  let visible = sk_jbool(layer, "isVisible", fallback=true)
  let rotation = sk_jnum(layer, "rotation", fallback=0.0)
  let flip = sk_flip_of(layer)
  let stroke_dash = sk_border_dash(style)
  let blend = match sk_blend_name(sk_jnum(ctx, "blendMode", fallback=0.0)) {
    Some(b) => b
    None => "normal"
  }
  {
    ..NodeStyle::default(),
    fill,
    stroke,
    stroke_width: stroke_w,
    opacity,
    visible,
    rotate: rotation,
    flip,
    stroke_dash,
    blend,
  }
}

///|
/// (x, y, width, height)
fn sk_frame(layer : @json.Json) -> (Double, Double, Double, Double) {
  match sk_jobj(layer, "frame") {
    Some(f) =>
      (
        sk_jnum(f, "x", fallback=0.0),
        sk_jnum(f, "y", fallback=0.0),
        sk_jnum(f, "width", fallback=0.0),
        sk_jnum(f, "height", fallback=0.0),
      )
    None => (0.0, 0.0, 0.0, 0.0)
  }
}

///|
/// 共享文本样式 / 图层 style 的 encodedAttributes 读取器：
/// `style.textStyle.encodedAttributes`。供基础文本导入与 shared style
/// override 共用同一套解析，避免两处语义漂移。
fn sk_text_attrs_from_style(style : @json.Json) -> @json.Json? {
  match sk_jobj(style, "textStyle") {
    Some(ts) =>
      match sk_jobj(ts, "encodedAttributes") {
        Some(a) => Some(a)
        None => None
      }
    None => None
  }
}

///|
/// 文本属性：优先 attributedString 首个 run，其次 style.textStyle。
fn sk_text_attrs(layer : @json.Json) -> @json.Json? {
  match sk_jobj(layer, "attributedString") {
    Some(astr) => {
      let attrs = sk_jarr(astr, "attributes")
      if attrs.length() > 0 {
        match sk_jobj(attrs[0], "attributes") {
          Some(a) => return Some(a)
          None => ()
        }
      }
    }
    None => ()
  }
  match sk_jobj(layer, "style") {
    Some(style) => sk_text_attrs_from_style(style)
    None => None
  }
}

///|
/// 字体属性 presence-aware 读取（共享样式提取不能拿默认值覆盖节点原值）：
/// 键存在且为有限数字才返回 Some。
fn sk_attrs_font_size(attrs : @json.Json) -> Double? {
  let font = match sk_jobj(attrs, "MSAttributedStringFontAttribute") {
    Some(f) => f
    None => return None
  }
  let a = match sk_jobj(font, "attributes") {
    Some(x) => x
    None => return None
  }
  let v = match a.value("size") {
    Some(x) => x
    None => return None
  }
  let n = match v.as_number() {
    Some(x) => x
    None => return None
  }
  if n.is_nan() || n.is_inf() {
    None
  } else {
    Some(n)
  }
}

///|
fn sk_attrs_font_name(attrs : @json.Json) -> String? {
  let font = match sk_jobj(attrs, "MSAttributedStringFontAttribute") {
    Some(f) => f
    None => return None
  }
  let a = match sk_jobj(font, "attributes") {
    Some(x) => x
    None => return None
  }
  let v = match a.value("name") {
    Some(x) => x
    None => return None
  }
  match v.as_string() {
    Some(s) => Some(s)
    None => None
  }
}

///|
fn sk_attrs_color(attrs : @json.Json) -> String? {
  match attrs.value("MSAttributedStringColorAttribute") {
    Some(c) => Some(sk_color_hex(c))
    None => None
  }
}

///|
fn sk_attrs_color_alpha(attrs : @json.Json) -> Double? {
  match attrs.value("MSAttributedStringColorAttribute") {
    Some(c) => Some(sk_color_alpha(c))
    None => None
  }
}

///|
/// 段落对齐 presence-aware；3/4（Justified/Natural）按 left 返回，
/// 是否算有损由 `sk_attrs_align_lossy` 判定。
fn sk_attrs_align(attrs : @json.Json) -> String? {
  let p = match sk_jobj(attrs, "paragraphStyle") {
    Some(x) => x
    None => return None
  }
  let v = match p.value("alignment") {
    Some(x) => x
    None => return None
  }
  let n = match v.as_number() {
    Some(x) => x
    None => return None
  }
  if n == 1.0 {
    Some("right")
  } else if n == 2.0 {
    Some("center")
  } else {
    Some("left")
  }
}

///|
fn sk_attrs_align_lossy(attrs : @json.Json) -> Bool {
  let p = match sk_jobj(attrs, "paragraphStyle") {
    Some(x) => x
    None => return false
  }
  let v = match p.value("alignment") {
    Some(x) => x
    None => return false
  }
  let n = match v.as_number() {
    Some(x) => x
    None => return false
  }
  n == 3.0 || n == 4.0
}

///|
fn sk_text_string(layer : @json.Json) -> String {
  match sk_jobj(layer, "attributedString") {
    Some(a) => sk_jstr(a, "string")
    None => sk_jstr(layer, "text")
  }
}

///|
/// 图层文本字号（缺省 15.0）；共享样式提取用 presence-aware 版本。
fn sk_text_font_size(layer : @json.Json) -> Double {
  match sk_text_attrs(layer) {
    Some(a) => sk_attrs_font_size(a).unwrap_or(15.0)
    None => 15.0
  }
}

///|
fn sk_text_font_name(layer : @json.Json) -> String {
  match sk_text_attrs(layer) {
    Some(a) => sk_attrs_font_name(a).unwrap_or("")
    None => ""
  }
}

///|
fn sk_text_color(layer : @json.Json) -> String {
  match sk_text_attrs(layer) {
    Some(a) => sk_attrs_color(a).unwrap_or("#111111")
    None => "#111111"
  }
}

///|
/// 文本颜色 alpha；缺省 1.0。与 context opacity 相乘后落到节点 opacity。
fn sk_text_color_alpha(layer : @json.Json) -> Double {
  match sk_text_attrs(layer) {
    Some(a) => sk_attrs_color_alpha(a).unwrap_or(1.0)
    None => 1.0
  }
}

///|
fn sk_text_align(
  layer : @json.Json,
  name~ : String = "",
  lossy~ : Array[String] = [],
) -> String {
  match sk_text_attrs(layer) {
    Some(a) => {
      if sk_attrs_align_lossy(a) && name != "" {
        // Justified / Natural 无对应排版语义：按 left 落位并上报
        lossy.push("sketch_text_align_unsupported: " + name)
      }
      sk_attrs_align(a).unwrap_or("left")
    }
    None => "left"
  }
}

///|
/// 字体名 → 字重（与基础文本导入同一规则）：
/// 含 `bold` 优先（semibold 也含该子串，落 bold），含 `medium` → semibold。
fn sk_text_weight_of_name(name : String) -> String {
  let n = name.to_lower()
  if n.contains("bold") {
    "bold"
  } else if n.contains("semibold") || n.contains("medium") {
    "semibold"
  } else {
    "normal"
  }
}

///|
fn sk_text_weight(layer : @json.Json) -> String {
  sk_text_weight_of_name(sk_text_font_name(layer))
}

///|
/// 字体名 → 字形；italic/oblique 落 italic，其余 normal。
/// 基础文本导入与 override 共用，保证 export→import 往返不丢斜体。
fn sk_font_style_of_name(name : String) -> String {
  let n = name.to_lower()
  if n.contains("italic") || n.contains("oblique") {
    "italic"
  } else {
    "normal"
  }
}

///|
fn sk_is_text_layer(layer : @json.Json) -> Bool {
  sk_jclass(layer) == "text"
}

///|
fn sk_layer_name(layer : @json.Json, fallback : String) -> String {
  let name = sk_jstr(layer, "name")
  if name == "" {
    fallback
  } else {
    name
  }
}

///|
fn sk_fnv32(seed : String) -> UInt {
  let mut h : UInt = 2166136261
  for c in seed.iter() {
    h = (h ^ c.to_int().to_uint()) & 0xffffffff
    h = (h * 16777619) & 0xffffffff
  }
  h
}

///|
fn sk_pad_hex8(v : UInt) -> String {
  let s = (v & 0xffffffff).to_string(radix=16)
  let mut out = ""
  let mut i = s.length()
  while i < 8 {
    out = out + "0"
    i = i + 1
  }
  out + s
}

///|
/// 确定性 UUID（大写，8-4-4-4-12）：同 seed 永远同值，用于导出字节稳定。
pub fn sketch_uuid(seed : String) -> String {
  let a = sk_pad_hex8(sk_fnv32(seed))
  let b = sk_pad_hex8(sk_fnv32(seed + "#b"))
  let c = sk_pad_hex8(sk_fnv32(seed + "#c"))
  let d = sk_pad_hex8(sk_fnv32(seed + "#d"))
  let hex = (a + b + c + d).to_upper()
  hex[0:8].to_owned() +
  "-" +
  hex[8:12].to_owned() +
  "-" +
  hex[12:16].to_owned() +
  "-" +
  hex[16:20].to_owned() +
  "-" +
  hex[20:32].to_owned()
}

///|
/// R12：导出/补丁归档 do_objectID 唯一性账本。内部桶数组按引用共享：
/// 跨递归调用、跨画板共享已占用 oid 集合。`sketch_export` 与
/// `sketch_patch_export` 的物化路径（`sk_export_node` / `sk_export_artboard`）
/// 都经它申领：raw `sketch_oid` 仅首个持有者可用，后续节点回落派生 UUID。
priv struct SkOidLedger {
  buckets : Array[Array[String]]
}

///|
fn SkOidLedger::new() -> SkOidLedger {
  let buckets : Array[Array[String]] = []
  let mut i = 0
  while i < 256 {
    buckets.push([])
    i = i + 1
  }
  { buckets }
}

///|
fn sk_ledger_bucket(oid : String) -> Int {
  (sk_fnv32(oid) & 0xff).to_int()
}

///|
fn SkOidLedger::has(self : SkOidLedger, oid : String) -> Bool {
  let b = self.buckets[sk_ledger_bucket(oid)]
  for x in b.iter() {
    if x == oid {
      return true
    }
  }
  false
}

///|
fn SkOidLedger::add(self : SkOidLedger, oid : String) -> Unit {
  if oid == "" || self.has(oid) {
    return
  }
  self.buckets[sk_ledger_bucket(oid)].push(oid)
}

///|
/// 申领 oid：空串或已占用返回 false；否则登记并返回 true。
fn SkOidLedger::claim(self : SkOidLedger, oid : String) -> Bool {
  if oid == "" || self.has(oid) {
    return false
  }
  self.add(oid)
  true
}

///|
/// 登记派生 UUID（`sketch_uuid(seed)`）；若与已占用 oid 冲突，追加
/// `-<n>` 确定性后缀直到唯一。无冲突时严格返回 `sketch_uuid(seed)`。
fn sk_ledger_derive_uuid(ledger : SkOidLedger, seed : String) -> String {
  let base = sketch_uuid(seed)
  if ledger.claim(base) {
    return base
  }
  let mut i = 1
  while true {
    let cand = base + "-" + i.to_string()
    if ledger.claim(cand) {
      return cand
    }
    i = i + 1
  }
  base
}

///|
/// data URL → (bytes, extension)；非法/非 base64 返回 None。
fn sk_data_url(text : String) -> (Bytes, String)? {
  if !text.starts_with("data:") {
    return None
  }
  let comma = match text.find(",") {
    Some(i) => i
    None => return None
  }
  let header = text[5:comma].to_owned()
  if !header.contains(";base64") {
    return None
  }
  let mime = header.split(";").collect()[0].to_lower()
  let ext = if mime.contains("png") {
    "png"
  } else if mime.contains("jpeg") || mime.contains("jpg") {
    "jpg"
  } else if mime.contains("webp") {
    "webp"
  } else if mime.contains("svg") {
    "svg"
  } else {
    "bin"
  }
  let payload = text[comma + 1:].to_owned()
  let bytes = @base64.decode(payload) catch {
    _ => return None
  }
  Some((bytes, ext))
}

///|
/// 图片条目名后缀 → data URL MIME 子类型；未知按 png
/// （与基础 bitmap 导入原逻辑一致）。
fn sk_image_mime_of_ref(ref : String) -> String {
  if ref.has_suffix(".png") {
    "png"
  } else if ref.has_suffix(".jpg") || ref.has_suffix(".jpeg") {
    "jpeg"
  } else if ref.has_suffix(".webp") {
    "webp"
  } else if ref.has_suffix(".svg") {
    "svg+xml"
  } else {
    "png"
  }
}

///|
/// 归档图片字节 → data URL。基础 bitmap 导入与图片 override 共用。
fn sk_image_data_url_of_bytes(ref : String, bytes : Bytes) -> String {
  "data:image/" +
  sk_image_mime_of_ref(ref) +
  ";base64," +
  @base64.encode(bytes.exact_view())
}

///|
/// 从归档读取 `images/...` 条目并生成 data URL；缺失返回 None。
fn sk_image_data_url(archive : SketchArchive, ref : String) -> String? {
  match archive.bytes(ref) {
    Some(bytes) => Some(sk_image_data_url_of_bytes(ref, bytes))
    None => None
  }
}

///|
/// R1：path 清除语义只有 trim 空或小写 none；其余非空串进入解析。
fn sk_path_cleared(d : String) -> Bool {
  let t = d.trim()
  t == "" || t == "none"
}
