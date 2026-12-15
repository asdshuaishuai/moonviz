/// Paint stack（0.2.1-dev）：NodeStyle.fill 的唯一事实源仍是单个字符串，
/// 语义升级为 canonical paint-list。
///
///   fill  := paint (';' paint)*
///   paint := '!'? ('none'
///           | color ('*' alpha)? ('~' blend)?
///           | 'linear:' stop (':' stop)+ ('@' angle)? ('~' blend)? ('*' alpha)?
///           | 'radial:' stop (':' stop)+ ('@' cx ':' cy ':' radius)? ('~' blend)? ('*' alpha)?
///           | 'image:' fit ':' url ('~' blend)? ('*' alpha)?)
///   stop  := color ('*' alpha)? ('^' offset)?
///
/// PaintList 有序 bottom→top；disabled 层保留但不渲染/不统计。单 paint 的
/// canonical 字节与 legacy 语法（linear:#a:#b@45 / radial:#a:#b）保持一致。
/// 渲染/JSON/语义层统一经本模块解析，禁止把裸串直接写进 SVG/JSON。

///|
/// 单层 paint 的种类（Image 构造器避免与 NodeKind.Image 冲突）
pub(all) enum PaintKind {
  PaintSolid
  PaintLinear
  PaintRadial
  PaintImage
}

///|
/// PaintKind 的等值判断（枚举未 derive Eq，避免给 pub 枚举引入额外 trait 约束）
fn paint_kind_eq(a : PaintKind, b : PaintKind) -> Bool {
  match (a, b) {
    (PaintSolid, PaintSolid) => true
    (PaintLinear, PaintLinear) => true
    (PaintRadial, PaintRadial) => true
    (PaintImage, PaintImage) => true
    _ => false
  }
}

///|
/// 渐变色标：offset 0..1，color 保留原始色串（可能是令牌名），alpha 为该
/// stop 的独立透明度。
pub(all) struct PaintStop {
  offset : Double
  color : String
  alpha : Double
}

///|
/// 单层 paint。legacy 非空表示加载期无法解析的旧值，按原串保值（渲染时
/// 只做属性转义，绝不进入渐变前缀分支）。
pub(all) struct Paint {
  kind : PaintKind
  enabled : Bool
  color : String
  stops : Array[PaintStop]
  angle : Double
  cx : Double
  cy : Double
  radius : Double
  fit : String
  src : String
  alpha : Double
  blend : String
  legacy : String
}

///|
/// 有序 paint 栈（bottom→top）
pub(all) struct PaintList {
  paints : Array[Paint]
}

// ---------------------------------------------------------------------------
// 基础工具
// ---------------------------------------------------------------------------

///|
fn paint_has_prefix(s : String, pre : String) -> Bool {
  if s.length() < pre.length() {
    return false
  }
  s[0:pre.length()].to_owned() == pre
}

///|
fn paint_suffix(s : String, start : Int32) -> String {
  if start >= s.length() {
    ""
  } else {
    s[start:s.length()].to_owned()
  }
}

///|
fn paint_last_index_of(s : String, ch : Char) -> Int32 {
  let mut idx = -1
  let mut i = 0
  for c in s.iter() {
    if c == ch {
      idx = i
    }
    i = i + 1
  }
  idx
}

///|
fn paint_is_hex_digit(code : Int32) -> Bool {
  (code >= 48 && code <= 57) ||
  (code >= 65 && code <= 70) ||
  (code >= 97 && code <= 102)
}

///|
fn paint_is_hex_color(c : String) -> Bool {
  if c.length() < 2 || c[0:1].to_owned() != "#" || c.length() > 9 {
    return false
  }
  let mut i = 1
  while i < c.length() {
    match c.get_char(i) {
      Some(ch) =>
        if !paint_is_hex_digit(ch.to_int()) {
          return false
        }
      None => return false
    }
    i = i + 1
  }
  true
}

///|
fn paint_is_ident_char(c : Char) -> Bool {
  let code = c.to_int()
  (code >= 48 && code <= 57) ||
  (code >= 65 && code <= 90) ||
  (code >= 97 && code <= 122) ||
  code == 95 ||
  code == 45
}

///|
/// 严格模式接受的颜色：hex / 令牌名 / 少量安全 CSS 颜色函数。
/// 引号、尖括号、花括号一律拒绝——这些是属性/JSON 注入面。
fn paint_color_strict_ok(c : String) -> Bool {
  if c == "" {
    return false
  }
  if paint_is_hex_color(c) {
    return true
  }
  if paint_has_prefix(c, "rgb(") ||
    paint_has_prefix(c, "rgba(") ||
    paint_has_prefix(c, "hsl(") ||
    paint_has_prefix(c, "hsla(") {
    let mut ok = true
    for ch in c.iter() {
      match ch {
        '"' | '\'' | '<' | '>' | '\\' => ok = false
        _ => ()
      }
    }
    return ok
  }
  let mut first = true
  for ch in c.iter() {
    let code = ch.to_int()
    if first {
      if !((code >= 65 && code <= 90) ||
        (code >= 97 && code <= 122) ||
        code == 95) {
        return false
      }
      first = false
    } else if !paint_is_ident_char(ch) {
      return false
    }
  }
  !first
}

///|
fn paint_parse_number(s : String) -> Double? {
  if s == "" {
    return None
  }
  let mut dot = false
  let mut digits = false
  let mut idx = 0
  for ch in s.iter() {
    let code = ch.to_int()
    if code == 45 && idx == 0 {
      idx = idx + 1
      continue
    }
    if code == 46 && !dot {
      dot = true
    } else if code >= 48 && code <= 57 {
      digits = true
    } else {
      return None
    }
    idx = idx + 1
  }
  if !digits {
    None
  } else {
    Some(parse_double(s))
  }
}

///|
fn paint_clamp01(v : Double) -> Double {
  if v.is_nan() || v.is_inf() {
    1.0
  } else if v < 0.0 {
    0.0
  } else if v > 1.0 {
    1.0
  } else {
    v
  }
}

///|
fn paint_num(v : Double) -> String {
  if v.is_nan() || v.is_inf() {
    return "0"
  }
  let neg = v < 0.0
  let abs = if neg { -v } else { v }
  let scaled = (abs * 10000.0 + 0.5).to_int()
  let whole = scaled / 10000
  let frac = scaled % 10000
  let sb = StringBuilder()
  if neg && scaled != 0 {
    sb.write_char('-')
  }
  sb.write_string(whole.to_string())
  if frac != 0 {
    let digits = frac.to_string()
    sb.write_char('.')
    let mut pad = 4 - digits.length()
    while pad > 0 {
      sb.write_char('0')
      pad = pad - 1
    }
    let mut end = digits.length()
    while end > 0 {
      match digits.get_char(end - 1) {
        Some(ch) =>
          if ch == '0' {
            end = end - 1
          } else {
            break
          }
        None => break
      }
    }
    sb.write_string(digits[0:end].to_owned())
  }
  sb.to_string()
}

///|
fn paint_hex2(v : Int32, upper~ : Bool = false) -> String {
  let digits = if upper {
    "0123456789ABCDEF"
  } else {
    "0123456789abcdef"
  }
  let hi = (v / 16) % 16
  let lo = v % 16
  digits[hi:hi + 1].to_owned() + digits[lo:lo + 1].to_owned()
}

///|
fn paint_hex_digit_value(code : Int32) -> Int32 {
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
/// 解析 CSS 语义的 hex：3/4/6/8 位。4/8 位的末位/末两位是 alpha。
/// 返回 (r,g,b,alpha)；1/2/5/7 位或非 hex 返回 None（legacy 不做颜色数学）。
fn paint_hex_rgba(color : String) -> (Int32, Int32, Int32, Double)? {
  if !paint_is_hex_color(color) {
    return None
  }
  let body = color[1:color.length()].to_owned()
  let n = body.length()
  let digit = fn(i : Int32) -> Int32 {
    match body.get_char(i) {
      Some(c) => paint_hex_digit_value(c.to_int())
      None => 0
    }
  }
  if n == 3 || n == 4 {
    let r = digit(0) * 17
    let g = digit(1) * 17
    let b = digit(2) * 17
    let a = if n == 4 { digit(3).to_double() / 15.0 } else { 1.0 }
    Some((r, g, b, a))
  } else if n == 6 || n == 8 {
    let r = digit(0) * 16 + digit(1)
    let g = digit(2) * 16 + digit(3)
    let b = digit(4) * 16 + digit(5)
    let a = if n == 8 {
      (digit(6) * 16 + digit(7)).to_double() / 255.0
    } else {
      1.0
    }
    Some((r, g, b, a))
  } else {
    None
  }
}

///|
/// 色彩数学用的 #RRGGBB 形态；非 3/4/6/8 位 hex 原样返回（调用方按 legacy 处理）。
pub fn Paint::hex6(self : Paint) -> String {
  match paint_hex_rgba(self.color) {
    Some((r, g, b, _a)) =>
      "#" +
      paint_hex2(r, upper=true) +
      paint_hex2(g, upper=true) +
      paint_hex2(b, upper=true)
    None => self.color
  }
}

///|
fn paint_color_alpha_of(color : String) -> Double {
  match paint_hex_rgba(color) {
    Some((_r, _g, _b, a)) => a
    None => 1.0
  }
}

///|
/// 在底色上按 alpha 复合顶色，返回 #RRGGBB（用于 norms/representative）。
fn paint_composite_hex(bottom : String, top : String, alpha : Double) -> String {
  let a = paint_clamp01(alpha) * paint_color_alpha_of(top)
  match (paint_hex_rgba(bottom), paint_hex_rgba(top)) {
    (Some((br, bg, bb, _ba)), Some((tr, tg, tb, _ta))) => {
      let mix = fn(b : Int32, t : Int32) -> Int32 {
        let v = b.to_double() * (1.0 - a) + t.to_double() * a + 0.5
        let iv = v.to_int()
        if iv < 0 {
          0
        } else if iv > 255 {
          255
        } else {
          iv
        }
      }
      "#" +
      paint_hex2(mix(br, tr), upper=true) +
      paint_hex2(mix(bg, tg), upper=true) +
      paint_hex2(mix(bb, tb), upper=true)
    }
    _ => top
  }
}

///|
fn paint_luminance(color : String) -> Double {
  match paint_hex_rgba(color) {
    Some((r, g, b, _a)) => {
      let lin = fn(v : Int32) -> Double {
        let x = v.to_double() / 255.0
        if x <= 0.03928 {
          x / 12.92
        } else {
          @math.pow((x + 0.055) / 1.055, 2.4)
        }
      }
      0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }
    None => 0.0
  }
}

///|
fn paint_contrast(a : String, b : String) -> Double {
  let la = paint_luminance(a)
  let lb = paint_luminance(b)
  let hi = if la > lb { la } else { lb }
  let lo = if la > lb { lb } else { la }
  (hi + 0.05) / (lo + 0.05)
}

// ---------------------------------------------------------------------------
// URL percent 编码
// ---------------------------------------------------------------------------

///|
fn paint_pct_digit(code : Int32) -> Bool {
  (code >= 48 && code <= 57) ||
  (code >= 65 && code <= 90) ||
  (code >= 97 && code <= 122) ||
  code == 45 ||
  code == 46 ||
  code == 95
}

///|
/// 图片 URL canonical 编码：转义列表分隔符与属性/JSON 危险字符。
/// 保留 : / ? & = # 与 RFC3986 unreserved，避免把 URL 结构编码掉。
fn paint_pct_encode(s : String) -> String {
  let sb = StringBuilder()
  for c in s.iter() {
    let code = c.to_int()
    if paint_pct_digit(code) {
      sb.write_char(c)
    } else if code == 58 || code == 47 || code == 63 ||
      code == 38 || code == 61 || code == 35 {
      sb.write_char(c)
    } else if code >= 0 && code <= 127 {
      sb.write_char('%')
      sb.write_char(
        match "0123456789ABCDEF".get_char((code / 16) % 16) {
          Some(ch) => ch
          None => '0'
        },
      )
      sb.write_char(
        match "0123456789ABCDEF".get_char(code % 16) {
          Some(ch) => ch
          None => '0'
        },
      )
    } else {
      // 非 ASCII 原样保留（中文 URL 常见）；属性层仍会做 XML/JS 转义
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn paint_pct_decode(s : String) -> String {
  let sb = StringBuilder()
  let mut i = 0
  while i < s.length() {
    match s.get_char(i) {
      Some('%') => {
        if i + 2 < s.length() {
          let hi = match s.get_char(i + 1) {
            Some(c) => paint_hex_digit_value(c.to_int())
            None => -1
          }
          let lo = match s.get_char(i + 2) {
            Some(c) => paint_hex_digit_value(c.to_int())
            None => -1
          }
          if hi >= 0 && lo >= 0 {
            let code = hi * 16 + lo
            if code > 0 {
              sb.write_char(code.unsafe_to_char())
              i = i + 3
              continue
            }
          }
        }
        sb.write_char('%')
        i = i + 1
      }
      Some(c) => {
        sb.write_char(c)
        i = i + 1
      }
      None => i = i + 1
    }
  }
  sb.to_string()
}

// ---------------------------------------------------------------------------
// 解析
// ---------------------------------------------------------------------------

///|
fn paint_blend_ok(b : String) -> Bool {
  match b {
    "normal" | "multiply" | "screen" | "overlay" | "darken" | "lighten" |
    "color-dodge" | "color-burn" | "hard-light" | "soft-light" |
    "difference" | "exclusion" | "hue" | "saturation" | "color" |
    "luminosity" => true
    _ => false
  }
}

///|
/// 从末尾剥离 `~blend` / `*alpha`（两者顺序任意）。严格模式：后缀出现但
/// 非法时报错，避免 `#fff*abc` 被当成颜色。
fn paint_strip_tail(s : String) -> Result[(String, Double, String), String] {
  let mut body = s
  let mut alpha = 1.0
  let mut blend = "normal"
  let mut go = true
  while go {
    go = false
    let star = paint_last_index_of(body, '*')
    let tilde = paint_last_index_of(body, '~')
    if star > tilde {
      let cand = paint_suffix(body, star + 1)
      match paint_parse_number(cand) {
        Some(v) => {
          if v < 0.0 || v > 1.0 {
            return Err("paint_invalid: alpha out of range")
          }
          alpha = v
          body = body[0:star].to_owned()
          go = true
        }
        None => return Err("paint_invalid: bad alpha '" + cand + "'")
      }
    } else if tilde >= 0 {
      let cand = paint_suffix(body, tilde + 1)
      if paint_blend_ok(cand.to_lower()) {
        blend = cand.to_lower()
        body = body[0:tilde].to_owned()
        go = true
      } else {
        return Err("paint_invalid: unknown blend '" + cand + "'")
      }
    }
  }
  Ok((body, alpha, blend))
}

///|
/// 解析单个 stop：color[*alpha][^offset]
fn paint_parse_stop(s : String, index : Int32, count : Int32) -> Result[PaintStop, String] {
  let mut body = s
  let mut alpha = 1.0
  let mut offset : Double? = None
  let caret = paint_last_index_of(body, '^')
  if caret >= 0 {
    let cand = paint_suffix(body, caret + 1)
    match paint_parse_number(cand) {
      Some(v) =>
        if v < 0.0 || v > 1.0 {
          return Err("paint_invalid: stop offset out of range")
        } else {
          offset = Some(v)
          body = body[0:caret].to_owned()
        }
      None => return Err("paint_invalid: bad stop offset '" + cand + "'")
    }
  }
  let star = paint_last_index_of(body, '*')
  if star >= 0 {
    let cand = paint_suffix(body, star + 1)
    match paint_parse_number(cand) {
      Some(v) =>
        if v < 0.0 || v > 1.0 {
          return Err("paint_invalid: stop alpha out of range")
        } else {
          alpha = v
          body = body[0:star].to_owned()
        }
      None => return Err("paint_invalid: bad stop alpha '" + cand + "'")
    }
  }
  if !paint_color_strict_ok(body) {
    return Err("paint_invalid: bad stop color '" + body + "'")
  }
  let default_off = if count <= 1 {
    1.0
  } else {
    index.to_double() / (count - 1).to_double()
  }
  Ok({
    offset: match offset {
      Some(v) => v
      None => default_off
    },
    color: body,
    alpha,
  })
}

///|
fn paint_stop_sort(stops : Array[PaintStop]) -> Array[PaintStop] {
  // 稳定插入排序：offset 相同的显式顺序保持不变
  let out : Array[PaintStop] = []
  for st in stops.iter() {
    let mut pos = out.length()
    for i in 0..<out.length() {
      if st.offset < out[i].offset {
        pos = i
        break
      }
    }
    out.push(st)
    let mut j = out.length() - 1
    while j > pos {
      out[j] = out[j - 1]
      j = j - 1
    }
    out[pos] = st
  }
  out
}

///|
fn paint_parse_gradient(
  kind : PaintKind,
  body : String,
) -> Result[Paint, String] {
  let at = paint_last_index_of(body, '@')
  let mut params = body
  let mut param_text = ""
  if at >= 0 {
    params = body[0:at].to_owned()
    param_text = paint_suffix(body, at + 1)
  }
  // 语法规定 paint alpha/blend 只能出现在 @ 之后；@ 之前的 '*' 属于末 stop。
  let mut final_alpha = 1.0
  let mut final_blend = "normal"
  if param_text != "" {
    match paint_strip_tail(param_text) {
      Ok((p, a, b)) => {
        param_text = p
        final_alpha = a
        final_blend = b
      }
      Err(e) => return Err(e)
    }
  }
  let raw_stops = params.split(":").collect().map(fn(x) { x.to_owned() })
  if raw_stops.length() < 2 {
    return Err("paint_invalid: gradient needs at least 2 stops")
  }
  let stops : Array[PaintStop] = []
  let count = raw_stops.length()
  for i in 0..<count {
    match paint_parse_stop(raw_stops[i], i, count) {
      Ok(st) => stops.push(st)
      Err(e) => return Err(e)
    }
  }
  let sorted = paint_stop_sort(stops)
  let mut angle = 90.0
  let mut cx = 0.5
  let mut cy = 0.5
  let mut radius = 0.5
  if param_text != "" {
    let nums = param_text.split(":").collect().map(fn(x) { x.to_owned() })
    if paint_kind_eq(kind, PaintLinear) {
      match paint_parse_number(nums[0]) {
        Some(v) => angle = v
        None => return Err("paint_invalid: bad linear angle")
      }
    } else {
      // radial 旧语法 @45 只有一个参数：忽略（保持 legacy 兼容）
      if nums.length() >= 3 {
        let cxv = match paint_parse_number(nums[0]) {
          Some(v) => v
          None => return Err("paint_invalid: bad radial cx")
        }
        let cyv = match paint_parse_number(nums[1]) {
          Some(v) => v
          None => return Err("paint_invalid: bad radial cy")
        }
        let rv = match paint_parse_number(nums[2]) {
          Some(v) => v
          None => return Err("paint_invalid: bad radial radius")
        }
        cx = cxv
        cy = cyv
        radius = rv
      }
    }
  }
  Ok({
    kind,
    enabled: true,
    color: "",
    stops: sorted,
    angle,
    cx,
    cy,
    radius,
    fit: "",
    src: "",
    alpha: final_alpha,
    blend: final_blend,
    legacy: "",
  })
}

///|
fn paint_url_ok(url : String) -> Bool {
  if !(paint_has_prefix(url, "http://") ||
    paint_has_prefix(url, "https://") ||
    paint_has_prefix(url, "data:image/")) {
    return false
  }
  for c in url.iter() {
    let code = c.to_int()
    if code < 0x20 || c == '"' || c == '\'' || c == '<' || c == '>' ||
      c == '\\' {
      return false
    }
  }
  true
}

///|
fn paint_parse_image(body : String) -> Result[Paint, String] {
  match body.find(":") {
    None => Err("paint_invalid: image needs fit:url")
    Some(ci) => {
      let fit = body[0:ci].to_owned()
      if fit != "tile" && fit != "fill" && fit != "fit" && fit != "stretch" {
        return Err("paint_invalid: bad image fit '" + fit + "'")
      }
      let rest = paint_suffix(body, ci + 1)
      let (url_text, alpha, blend) = match paint_strip_tail(rest) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let url = paint_pct_decode(url_text)
      if !paint_url_ok(url) {
        return Err("paint_invalid: unsafe or unsupported image url")
      }
      Ok({
        kind: PaintImage,
        enabled: true,
        color: "",
        stops: [],
        angle: 0.0,
        cx: 0.0,
        cy: 0.0,
        radius: 0.0,
        fit,
        src: url,
        alpha,
        blend,
        legacy: "",
      })
    }
  }
}

///|
fn paint_parse_one(raw : String) -> Result[Paint, String] {
  let seg = raw.trim().to_owned()
  if seg == "" {
    return Err("paint_invalid: empty paint")
  }
  let mut body = seg
  let mut enabled = true
  if paint_has_prefix(body, "!") {
    enabled = false
    body = paint_suffix(body, 1)
    if body == "" {
      return Err("paint_invalid: empty disabled paint")
    }
  }
  if body == "none" {
    return Ok({
      kind: PaintSolid,
      enabled,
      color: "none",
      stops: [],
      angle: 0.0,
      cx: 0.0,
      cy: 0.0,
      radius: 0.0,
      fit: "",
      src: "",
      alpha: 1.0,
      blend: "normal",
      legacy: "",
    })
  }
  let parsed : Result[Paint, String] = if paint_has_prefix(body, "linear:") {
    paint_parse_gradient(PaintLinear, paint_suffix(body, 7))
  } else if paint_has_prefix(body, "radial:") {
    paint_parse_gradient(PaintRadial, paint_suffix(body, 7))
  } else if paint_has_prefix(body, "image:") {
    paint_parse_image(paint_suffix(body, 6))
  } else {
    match paint_strip_tail(body) {
      Err(e) => Err(e)
      Ok((color, alpha, blend)) =>
        if !paint_color_strict_ok(color) {
          Err("paint_invalid: bad color '" + color + "'")
        } else {
          Ok({
            kind: PaintSolid,
            enabled: true,
            color,
            stops: [],
            angle: 0.0,
            cx: 0.0,
            cy: 0.0,
            radius: 0.0,
            fit: "",
            src: "",
            alpha,
            blend,
            legacy: "",
          })
        }
    }
  }
  match parsed {
    Err(e) => Err(e)
    Ok(p) => Ok({ ..p, enabled, })
  }
}

///|
/// 严格解析：新写入路径使用。非法返回以 "paint_invalid" 开头的错误。
pub fn PaintList::parse_strict(raw : String) -> Result[PaintList, String] {
  let text = raw.trim().to_owned()
  if text == "" || text == "none" {
    return Ok({ paints: [paint_none()] })
  }
  let segments = paint_split_list(text)
  let paints : Array[Paint] = []
  for seg in segments.iter() {
    if seg.trim().to_owned() == "" {
      continue
    }
    match paint_parse_one(seg) {
      Ok(p) => paints.push(p)
      Err(e) => return Err(e)
    }
  }
  if paints.length() == 0 {
    return Ok({ paints: [paint_none()] })
  }
  Ok({ paints, })
}

///|
fn paint_none() -> Paint {
  {
    kind: PaintSolid,
    enabled: true,
    color: "none",
    stops: [],
    angle: 0.0,
    cx: 0.0,
    cy: 0.0,
    radius: 0.0,
    fit: "",
    src: "",
    alpha: 1.0,
    blend: "normal",
    legacy: "",
  }
}

///|
/// 加载期解析：旧值（#zzz / legacy CSS / 旧畸形 linear:）保值成 legacy
/// paint，不报错；新语法写错也同样落到 legacy（不崩溃、不注入）。
pub fn PaintList::parse_load(raw : String) -> PaintList {
  let text = raw.trim().to_owned()
  if text == "" || text == "none" {
    return { paints: [paint_none()] }
  }
  let segments = paint_split_list(text)
  let paints : Array[Paint] = []
  for seg in segments.iter() {
    if seg.trim().to_owned() == "" {
      continue
    }
    match paint_parse_one(seg) {
      Ok(p) => paints.push(p)
      Err(_e) =>
        paints.push({
          kind: PaintSolid,
          enabled: !paint_has_prefix(seg.trim().to_owned(), "!"),
          color: seg.trim().to_owned(),
          stops: [],
          angle: 0.0,
          cx: 0.0,
          cy: 0.0,
          radius: 0.0,
          fit: "",
          src: "",
          alpha: 1.0,
          blend: "normal",
          legacy: seg.trim().to_owned(),
        })
    }
  }
  if paints.length() == 0 {
    { paints: [paint_none()] }
  } else {
    { paints, }
  }
}

///|
/// `;` 切分但保护 data URL 的 `;base64,`：后续段不是 paint 起始标记时并回
/// 上一段（URL 内的分号随 URL 一起保留）。
fn paint_split_list(s : String) -> Array[String] {
  let raw = s.split(";").collect().map(fn(x) { x.to_owned() })
  let out : Array[String] = []
  for part in raw {
    let t = part.trim().to_owned()
    let starts = paint_segment_start(t)
    if out.length() == 0 || starts {
      out.push(part)
    } else {
      out[out.length() - 1] = out[out.length() - 1] + ";" + part
    }
  }
  out
}

///|
fn paint_segment_start(t : String) -> Bool {
  if t == "" {
    return true
  }
  let body = if paint_has_prefix(t, "!") {
    paint_suffix(t, 1)
  } else {
    t
  }
  if body == "none" || paint_has_prefix(body, "#") ||
    paint_has_prefix(body, "linear:") ||
    paint_has_prefix(body, "radial:") ||
    paint_has_prefix(body, "image:") {
    return true
  }
  // 令牌/solid 名：首字符必须字母或下划线，且整段是 ident（不含 URL 的
  // '=' ',' '/' 等）
  if body == "" {
    return false
  }
  let mut ok = true
  let mut first = true
  for c in body.iter() {
    let code = c.to_int()
    if first {
      if !((code >= 65 && code <= 90) ||
        (code >= 97 && code <= 122) ||
        code == 95) {
        ok = false
      }
      first = false
    } else if !paint_is_ident_char(c) && c != '.' {
      ok = false
    }
  }
  ok
}

// ---------------------------------------------------------------------------
// 规范化输出
// ---------------------------------------------------------------------------

///|
fn paint_stop_text(st : PaintStop, index : Int32, count : Int32) -> String {
  let sb = StringBuilder()
  sb.write_string(st.color)
  if st.alpha != 1.0 {
    sb.write_string("*" + paint_num(st.alpha))
  }
  let default_off = if count <= 1 {
    1.0
  } else {
    index.to_double() / (count - 1).to_double()
  }
  if (st.offset - default_off).abs() > 0.0001 {
    sb.write_string("^" + paint_num(st.offset))
  }
  sb.to_string()
}

///|
pub fn Paint::to_text(self : Paint) -> String {
  if self.legacy != "" {
    return self.legacy
  }
  let sb = StringBuilder()
  if !self.enabled {
    sb.write_char('!')
  }
  match self.kind {
    PaintImage => {
      sb.write_string("image:" + self.fit + ":" + paint_pct_encode(self.src))
      if self.blend != "normal" {
        sb.write_string("~" + self.blend)
      }
      if self.alpha != 1.0 {
        sb.write_string("*" + paint_num(self.alpha))
      }
    }
    PaintSolid =>
      if self.color == "none" && self.stops.length() == 0 {
        sb.write_string("none")
      } else {
        sb.write_string(self.color)
        if self.alpha != 1.0 {
          sb.write_string("*" + paint_num(self.alpha))
        }
        if self.blend != "normal" {
          sb.write_string("~" + self.blend)
        }
      }
    PaintLinear | PaintRadial => {
      let prefix = if paint_kind_eq(self.kind, PaintLinear) { "linear:" } else { "radial:" }
      sb.write_string(prefix)
      let count = self.stops.length()
      for i in 0..<count {
        if i > 0 {
          sb.write_string(":")
        }
        sb.write_string(paint_stop_text(self.stops[i], i, count))
      }
      let default_angle = paint_kind_eq(self.kind, PaintLinear) && self.angle == 90.0
      let default_radial = paint_kind_eq(self.kind, PaintRadial) &&
        self.cx == 0.5 && self.cy == 0.5 && self.radius == 0.5
      let need_at = if paint_kind_eq(self.kind, PaintLinear) {
        !default_angle
      } else {
        !default_radial
      }
      if need_at || self.alpha != 1.0 {
        if paint_kind_eq(self.kind, PaintLinear) {
          sb.write_string("@" + paint_num(self.angle))
        } else {
          sb.write_string(
            "@" +
            paint_num(self.cx) +
            ":" +
            paint_num(self.cy) +
            ":" +
            paint_num(self.radius),
          )
        }
      }
      if self.blend != "normal" {
        sb.write_string("~" + self.blend)
      }
      if self.alpha != 1.0 {
        sb.write_string("*" + paint_num(self.alpha))
      }
    }
  }
  sb.to_string()
}

///|
pub fn PaintList::to_text(self : PaintList) -> String {
  let parts : Array[String] = []
  for p in self.paints.iter() {
    parts.push(p.to_text())
  }
  if parts.length() == 0 || (parts.length() == 1 && parts[0] == "none") {
    "none"
  } else {
    parts.join(";")
  }
}

// ---------------------------------------------------------------------------
// 查询 / 语义辅助
// ---------------------------------------------------------------------------

///|
fn paint_visible_one(p : Paint) -> Bool {
  if !p.enabled {
    return false
  }
  if p.legacy != "" {
    return p.legacy != "none"
  }
  if paint_kind_eq(p.kind, PaintSolid) && p.color == "none" && p.stops.length() == 0 {
    return false
  }
  true
}

///|
pub fn PaintList::visible(self : PaintList) -> Array[Paint] {
  let out : Array[Paint] = []
  for p in self.paints.iter() {
    if paint_visible_one(p) {
      out.push(p)
    }
  }
  out
}

///|
pub fn PaintList::has_visible(self : PaintList) -> Bool {
  for p in self.paints.iter() {
    if paint_visible_one(p) {
      return true
    }
  }
  false
}

///|
pub fn PaintList::is_none(self : PaintList) -> Bool {
  !self.has_visible()
}

///|
pub fn PaintList::first_visible(self : PaintList) -> Paint? {
  for p in self.paints.iter() {
    if paint_visible_one(p) {
      return Some(p)
    }
  }
  None
}

///|
/// 顶层可见 paint 的代表色：solid 原色；渐变取最接近 offset=0.5 的 stop；
/// image 用中性灰。供 PNG/终端/playground 的平面降级使用。
pub fn PaintList::representative_color(self : PaintList) -> String {
  let vis = self.visible()
  if vis.length() == 0 {
    return "none"
  }
  let p = vis[vis.length() - 1]
  match p.kind {
    PaintImage => "#E5E7EB"
    PaintLinear | PaintRadial =>
      if p.stops.length() == 0 {
        "none"
      } else {
        let mut best = p.stops[0]
        let mut best_d = (best.offset - 0.5).abs()
        for st in p.stops.iter() {
          let d = (st.offset - 0.5).abs()
          if d < best_d {
            best = st
            best_d = d
          }
        }
        best.color
      }
    PaintSolid => p.color
  }
}

///|
/// 代表色（令牌解析后）
pub fn PaintList::representative_color_resolved(
  self : PaintList,
  tokens : DesignTokens,
) -> String {
  let c = self.representative_color()
  tokens.resolve_color(c)
}

///|
/// 令牌解析：逐 solid/stop 解析，image/legacy 原样。
pub fn PaintList::resolve_tokens(
  self : PaintList,
  tokens : DesignTokens,
) -> PaintList {
  let out : Array[Paint] = []
  for p in self.paints.iter() {
    let stops : Array[PaintStop] = []
    for st in p.stops.iter() {
      stops.push({ ..st, color: tokens.resolve_color(st.color), })
    }
    out.push({
      ..p,
      color: if paint_kind_eq(p.kind, PaintSolid) && p.legacy == "" {
        tokens.resolve_color(p.color)
      } else {
        p.color
      },
      stops,
    })
  }
  { paints: out, }
}

///|
pub fn DesignTokens::resolve_paint(self : DesignTokens, raw : String) -> String {
  PaintList::parse_load(raw).resolve_tokens(self).to_text()
}

///|
/// 颜色项：可见 paint 的每个 solid/stop 展开成 (颜色, 有效 alpha)。
/// image 不产生颜色项（对比度不可验证）。
pub fn PaintList::color_entries(
  self : PaintList,
  tokens : DesignTokens,
) -> Array[(String, Double)] {
  let out : Array[(String, Double)] = []
  for p in self.paints.iter() {
    if !paint_visible_one(p) {
      continue
    }
    match p.kind {
      PaintImage => ()
      PaintSolid => {
        let c = tokens.resolve_color(p.color)
        if paint_hex_rgba(c) is Some((r, g, b, a)) {
          // 统一成 #RRGGBB 供 WCAG 亮度/playground 使用；alpha 单独返回。
          let c6 = "#" + paint_hex2(r, upper=true) + paint_hex2(g, upper=true) + paint_hex2(b, upper=true)
          out.push((c6, paint_clamp01(p.alpha * a)))
        }
      }
      PaintLinear | PaintRadial =>
        for st in p.stops.iter() {
          let c = tokens.resolve_color(st.color)
          if paint_hex_rgba(c) is Some((r, g, b, a)) {
            let c6 = "#" + paint_hex2(r, upper=true) + paint_hex2(g, upper=true) + paint_hex2(b, upper=true)
            out.push((c6, paint_clamp01(p.alpha * st.alpha * a)))
          }
        }
    }
  }
  out
}

///|
/// 逐 stop 采样到给定底色上的有效颜色（对比度/碰撞检测）。
/// image 用 "unverified" 标记（调用方据此跳过或上报 contrast_unverified）。
pub fn PaintList::sample_colors(
  self : PaintList,
  tokens : DesignTokens,
  backdrop : String,
) -> Array[String] {
  let out : Array[String] = []
  let base = if paint_hex_rgba(backdrop) is Some(_) {
    backdrop
  } else {
    "#FFFFFF"
  }
  for p in self.paints.iter() {
    if !paint_visible_one(p) {
      continue
    }
    match p.kind {
      PaintImage => out.push("unverified")
      PaintSolid => {
        let c = tokens.resolve_color(p.color)
        if paint_hex_rgba(c) is Some(_) {
          out.push(paint_composite_hex(base, c, p.alpha))
        } else {
          out.push(c)
        }
      }
      PaintLinear | PaintRadial =>
        for st in p.stops.iter() {
          let c = tokens.resolve_color(st.color)
          if paint_hex_rgba(c) is Some(_) {
            out.push(paint_composite_hex(base, c, p.alpha * st.alpha))
          } else {
            out.push(c)
          }
        }
    }
  }
  if out.length() == 0 {
    out.push(base)
  }
  out
}

///|
pub fn PaintList::contains_color(
  self : PaintList,
  tokens : DesignTokens,
  target : String,
) -> Bool {
  let want = tokens.resolve_color(target).to_lower()
  for (c, _a) in self.color_entries(tokens).iter() {
    if c.to_lower() == want {
      return true
    }
  }
  false
}

///|
/// 渲染/扁平后端是否需要多层/新 def 分支：单层且是 legacy 可表达形态时
/// 走旧路径（保证单 paint 字节稳定）。
pub fn PaintList::needs_stack(self : PaintList) -> Bool {
  let vis = self.visible()
  if vis.length() == 0 {
    return false
  }
  if vis.length() != 1 {
    return true
  }
  !paint_is_legacy_simple(vis[0])
}

///|
/// 旧渲染路径能逐字节表达的形态：solid（alpha=1/blend=normal）或
/// 2-stop、offset 0/1、stop alpha=1、paint alpha=1/blend=normal、
/// radial 默认圆心/半径的渐变。
fn paint_is_legacy_simple(p : Paint) -> Bool {
  if p.legacy != "" {
    return false
  }
  if p.alpha != 1.0 || p.blend != "normal" {
    return false
  }
  match p.kind {
    PaintSolid => true
    PaintImage => false
    PaintLinear | PaintRadial => {
      if p.stops.length() != 2 {
        return false
      }
      if p.stops[0].offset != 0.0 || p.stops[1].offset != 1.0 {
        return false
      }
      if p.stops[0].alpha != 1.0 || p.stops[1].alpha != 1.0 {
        return false
      }
      if paint_kind_eq(p.kind, PaintRadial) {
        p.cx == 0.5 && p.cy == 0.5 && p.radius == 0.5
      } else {
        true
      }
    }
  }
}

///|
/// 单 paint 旧渐变（供 SVG def id 保持 g_<tag>）
pub fn PaintList::legacy_single_gradient(self : PaintList) -> Bool {
  let vis = self.visible()
  vis.length() == 1 && paint_is_legacy_simple(vis[0]) &&
  (paint_kind_eq(vis[0].kind, PaintLinear) || paint_kind_eq(vis[0].kind, PaintRadial))
}

///|
pub fn PaintList::needs_blend(self : PaintList) -> Bool {
  for p in self.paints.iter() {
    if paint_visible_one(p) && p.blend != "normal" {
      return true
    }
  }
  false
}

// ---------------------------------------------------------------------------
// JSON
// ---------------------------------------------------------------------------

///|
fn paint_kind_name(k : PaintKind) -> String {
  match k {
    PaintSolid => "solid"
    PaintLinear => "linear"
    PaintRadial => "radial"
    PaintImage => "image"
  }
}

///|
/// query 投影中的只读 fills 视图。Document/project JSON 不写该键——fill
/// 仍是唯一事实源。
pub fn PaintList::to_json_array(self : PaintList) -> String {
  let parts : Array[String] = []
  for p in self.paints.iter() {
    // "none" 是 no-op，不作为 fills 项投影（空集合恒 []）
    if paint_kind_eq(p.kind, PaintSolid) && p.color == "none" && p.legacy == "" {
      continue
    }
    let sb = StringBuilder()
    sb.write_string("{\"kind\":\"" + paint_kind_name(p.kind) + "\"")
    sb.write_string(",\"enabled\":" + (if p.enabled { "true" } else { "false" }))
    if p.legacy != "" {
      sb.write_string(",\"legacy\":\"" + json_escape(p.legacy) + "\"")
    }
    match p.kind {
      PaintSolid =>
        sb.write_string(",\"color\":\"" + json_escape(p.color) + "\"")
      PaintImage =>
        sb.write_string(
          ",\"fit\":\"" +
          json_escape(p.fit) +
          "\",\"src\":\"" +
          json_escape(p.src) +
          "\"",
        )
      PaintLinear =>
        sb.write_string(",\"angle\":" + paint_num(p.angle))
      PaintRadial =>
        sb.write_string(
          ",\"cx\":" +
          paint_num(p.cx) +
          ",\"cy\":" +
          paint_num(p.cy) +
          ",\"radius\":" +
          paint_num(p.radius),
        )
    }
    if paint_kind_eq(p.kind, PaintLinear) || paint_kind_eq(p.kind, PaintRadial) {
      let stops : Array[String] = []
      for st in p.stops.iter() {
        stops.push(
          "{\"offset\":" +
          paint_num(st.offset) +
          ",\"color\":\"" +
          json_escape(st.color) +
          "\",\"alpha\":" +
          paint_num(st.alpha) +
          "}",
        )
      }
      sb.write_string(",\"stops\":[" + stops.join(",") + "]")
    }
    sb.write_string(",\"alpha\":" + paint_num(p.alpha))
    sb.write_string(",\"blend\":\"" + json_escape(p.blend) + "\"}")
    parts.push(sb.to_string())
  }
  "[" + parts.join(",") + "]"
}

///|
/// 新写入路径的统一入口：严格解析并返回 canonical 串。
pub fn paint_canonical(raw : String) -> Result[String, String] {
  match PaintList::parse_strict(raw) {
    Ok(list) => Ok(list.to_text())
    Err(e) => Err(e)
  }
}

///|
/// state/variant 的 paint 闸门：只允许 none 或单层实色（hex/token）。
/// 渐变/图片/多 paint/非 hex legacy 一律 state_paint_unsupported——
/// 状态 CSS 只有一条 fill 声明，多层会被压扁且可能产生非法 CSS。
pub fn PaintList::state_css_color(
  self : PaintList,
  tokens : DesignTokens,
) -> String? {
  let vis = self.visible()
  if vis.length() == 0 {
    return Some("none")
  }
  if vis.length() != 1 || !paint_kind_eq(vis[0].kind, PaintSolid) ||
    vis[0].legacy != "" {
    return None
  }
  let resolved = tokens.resolve_color(vis[0].color)
  match paint_hex_rgba(resolved) {
    Some(_) => Some(resolved)
    None => None
  }
}

///|
/// 是否存在不可验证颜色的可见 paint（image fill）。语义层据此上报
/// `contrast_unverified`，而不是把图片当实底或静默跳过。
pub fn PaintList::has_unverified_color(self : PaintList) -> Bool {
  for p in self.paints.iter() {
    if paint_visible_one(p) && paint_kind_eq(p.kind, PaintImage) {
      return true
    }
  }
  false
}
