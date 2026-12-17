/// Sketch 补丁回写（docs/14 §7.5）：原稿 JSON 合并 + 未识别字段保留。
///
/// 与再生成导出的区别：以原 `.sketch` 为底，只覆盖 MoonViz 能映射的字段；
/// 未映射的 JSON 字段（userInfo/第三方插件数据/未来字段）原样保留。
/// 节点匹配靠导入时锚定的 `do_objectID`（node id = sanitize_id("sk_"+objectID)）。

///|
pub(all) struct SketchPatchResult {
  bytes : Bytes
  boards : Int
  /// 被覆盖的图层数（含画板）
  updated : Int
  /// 新增图层数（含画板）
  added : Int
  /// 删除图层数（含画板）
  removed : Int
  warnings : Array[String]
  lossy : Array[String]
  /// 实际生效的入口板：显式参数，或原稿 isFlowHome；无则 ""
  entry_board : String
}

///|
pub fn sketch_patch_summary_json(result : SketchPatchResult) -> String {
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
  ",\"updated\":" +
  result.updated.to_string() +
  ",\"added\":" +
  result.added.to_string() +
  ",\"removed\":" +
  result.removed.to_string() +
  ",\"entry_board\":\"" +
  json_escape(result.entry_board) +
  "\",\"warnings\":[" +
  warnings.join(",") +
  "],\"lossy\":[" +
  lossy.join(",") +
  "]}"
}

///|
fn sk_patch_obj_copy(j : @json.Json?) -> Map[String, @json.Json] {
  let out : Map[String, @json.Json] = Map([])
  match j {
    Some(v) =>
      if v is Object(m) {
        for k in m.keys() {
          out.set(k, m.get(k).unwrap())
        }
      }
    None => ()
  }
  out
}

///|
fn sk_patch_field_obj(
  m : Map[String, @json.Json],
  key : String,
) -> Map[String, @json.Json] {
  sk_patch_obj_copy(m.get(key))
}

///|
fn sk_patch_value(j : @json.Json, key : String) -> @json.Json? {
  if j is Object(o) {
    o.get(key)
  } else {
    None
  }
}

///|
fn sk_patch_color(hex : String) -> @json.Json? {
  match sk_hex_rgb(hex) {
    Some(rgb) => {
      let (r, g, b) = rgb
      Some(
        @json.Json::object(
          Map([
            ("_class", @json.Json::string("color")),
            ("alpha", @json.Json::number(1.0)),
            ("red", @json.Json::number(r.to_double() / 255.0)),
            ("green", @json.Json::number(g.to_double() / 255.0)),
            ("blue", @json.Json::number(b.to_double() / 255.0)),
          ]),
        ),
      )
    }
    None => None
  }
}

///|
fn sk_patch_color_or_keep(
  map : Map[String, @json.Json],
  key : String,
  hex : String,
  name : String,
  lossy : Array[String],
) -> Bool {
  match sk_patch_color(hex) {
    Some(c) => {
      map.set(key, c)
      true
    }
    None => {
      lossy.push("sketch_color_unmapped: " + name + " " + hex)
      false
    }
  }
}

///|
/// 与 `sk_fill_hex` 同规则：该 paint 是否能读出颜色（实底 color 或
/// 渐变首 stop 的 color）。图案/无 stop 渐变读不出。
fn sk_patch_fill_readable(fill : @json.Json) -> Bool {
  if fill.value("color") is Some(_) {
    return true
  }
  match fill.value("gradient") {
    Some(g) => {
      let stops = sk_jarr(g, "stops")
      if stops.length() > 0 && stops[0].value("color") is Some(_) {
        true
      } else {
        false
      }
    }
    None => false
  }
}

///|
/// 实底 paint：fillType=0 且没有 gradient/pattern 结构。渐变/图案在补丁
/// 中保留原样（无法用单一 fill 色表达）。
fn sk_patch_fill_is_solid(fill : @json.Json) -> Bool {
  sk_jnum(fill, "fillType", fallback=0.0) == 0.0 &&
  fill.value("gradient") is None &&
  fill.value("patternFillType") is None
}

///|
/// 当前 paint 模型可完整回写的 filled paint：实底 / 渐变 / 归档里真实存在
/// 的图片。图片条目缺失时导入侧本就无法建模，fill=none 只能保留并上报。
fn sk_patch_fill_is_modeled(
  fill : @json.Json,
  images : Map[String, Bytes]?,
) -> Bool {
  if fill.value("color") is Some(_) || fill.value("gradient") is Some(_) {
    return true
  }
  match fill.value("image") {
    Some(img) => {
      let ref = sk_jstr(img, "_ref")
      match images {
        Some(m) => ref != "" && m.contains(ref)
        None => false
      }
    }
    None => false
  }
}

///|
fn sk_patch_new_fill(color : @json.Json) -> @json.Json {
  @json.Json::object(
    Map([
      ("_class", @json.Json::string("fill")),
      ("isEnabled", @json.Json::boolean(true)),
      ("fillType", @json.Json::number(0.0)),
      ("color", color),
    ]),
  )
}

///|
fn sk_patch_new_border(
  color : @json.Json,
  width : Double,
  dash~ : String = "solid",
) -> @json.Json {
  let m : Map[String, @json.Json] = Map([
    ("_class", @json.Json::string("border")),
    ("isEnabled", @json.Json::boolean(true)),
    ("fillType", @json.Json::number(0.0)),
    ("position", @json.Json::number(1.0)),
    ("thickness", @json.Json::number(width)),
    ("color", color),
  ])
  match dash {
    "dashed" =>
      m.set(
        "dashPattern",
        @json.Json::array([
          @json.Json::number(6.0),
          @json.Json::number(4.0),
        ]),
      )
    "dotted" =>
      m.set(
        "dashPattern",
        @json.Json::array([
          @json.Json::number(1.5),
          @json.Json::number(3.0),
        ]),
      )
    _ => ()
  }
  @json.Json::object(m)
}

///|
fn sk_patch_border_dash(bm : Map[String, @json.Json], dash : String) -> Unit {
  match dash {
    "dashed" =>
      bm.set(
        "dashPattern",
        @json.Json::array([
          @json.Json::number(6.0),
          @json.Json::number(4.0),
        ]),
      )
    "dotted" =>
      bm.set(
        "dashPattern",
        @json.Json::array([
          @json.Json::number(1.5),
          @json.Json::number(3.0),
        ]),
      )
    _ => {
      let _ = bm.remove("dashPattern")
    }
  }
}

///|
fn sk_patch_flip_fields(m : Map[String, @json.Json], flip : String) -> Unit {
  let h = flip == "h" || flip == "both"
  let v = flip == "v" || flip == "both"
  m.set("isFlippedHorizontal", @json.Json::boolean(h))
  m.set("isFlippedVertical", @json.Json::boolean(v))
}

///|
/// 文本 encodedAttributes 回写：字号 / 字体名（斜体开关）/ 颜色 / 对齐。
/// 返回 (新 attrs, 是否有字段变化)。颜色非法时保留原值（color_unmapped）。
fn sk_patch_text_encoded_attrs(
  attrs : @json.Json,
  node : Node,
  lossy : Array[String],
) -> (@json.Json, Bool) {
  let inner = sk_patch_obj_copy(Some(attrs))
  let font = sk_patch_field_obj(inner, "MSAttributedStringFontAttribute")
  let fattrs = sk_patch_field_obj(font, "attributes")
  let old_size = match fattrs.get("size") {
    Some(v) => v.as_number().unwrap_or(-1.0)
    None => -1.0
  }
  if old_size != node.style.font_size {
    fattrs.set("size", @json.Json::number(node.style.font_size))
  }
  let old_name = match fattrs.get("name") {
    Some(v) => v.as_string().unwrap_or("")
    None => ""
  }
  if old_name != "" {
    let new_name = sk_patch_font_name(old_name, node.style)
    if new_name != old_name {
      fattrs.set("name", @json.Json::string(new_name))
    }
  }
  font.set("attributes", @json.Json::object(fattrs))
  inner.set("MSAttributedStringFontAttribute", @json.Json::object(font))
  let color_ok = sk_patch_color_or_keep(
    inner,
    "MSAttributedStringColorAttribute",
    node.style.text_color,
    node.name,
    lossy,
  )
  let para = sk_patch_field_obj(inner, "paragraphStyle")
  let align = if node.style.text_align == "center" {
    2.0
  } else if node.style.text_align == "right" {
    1.0
  } else {
    0.0
  }
  let old_align = match para.get("alignment") {
    Some(v) => v.as_number().unwrap_or(-1.0)
    None => -1.0
  }
  if old_align != align {
    para.set("alignment", @json.Json::number(align))
  }
  inner.set("paragraphStyle", @json.Json::object(para))
  let changed = old_size != node.style.font_size ||
    old_align != align ||
    color_ok
  (@json.Json::object(inner), changed)
}

///|
fn sk_patch_frame(
  old : @json.Json?,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> @json.Json {
  let m = sk_patch_obj_copy(old)
  m.set("x", @json.Json::number(x))
  m.set("y", @json.Json::number(y))
  m.set("width", @json.Json::number(w))
  m.set("height", @json.Json::number(h))
  @json.Json::object(m)
}

///|
/// 单层 Paint → 新 fill JSON（解析失败安全回退 null）。
fn sk_patch_paint_json(
  p : Paint,
  tok : DesignTokens,
  images : Map[String, Bytes]?,
  image_order : Array[String]?,
  lossy : Array[String],
  label : String,
) -> @json.Json {
  let text = sk_paint_fill_json(p, tok, label, images, image_order, lossy)
  @json.parse(text) catch {
    _ => @json.Json::null()
  }
}

///|
/// 把旧 fill 的未知键与目标 paint 的已知键合并：先删除旧 kind 专属键，
/// 再覆盖新生成的键，保留 userInfo/未知字段。
fn sk_patch_merge_fill(
  old : @json.Json,
  p : Paint,
  tok : DesignTokens,
  images : Map[String, Bytes]?,
  image_order : Array[String]?,
  lossy : Array[String],
  label : String,
) -> @json.Json {
  if paint_kind_eq(p.kind, PaintSolid) &&
    paint_hex_rgba(tok.resolve_color(p.color)) is None {
    lossy.push("sketch_color_unmapped: " + label + " " + p.color)
    return old
  }
  let fm = sk_patch_obj_copy(Some(old))
  for k in [
    "color", "gradient", "image", "patternFillType", "patternTileScale",
  ] {
    fm.remove(k)
  }
  let gen = sk_patch_paint_json(p, tok, images, image_order, lossy, label)
  match gen.as_object() {
    Some(gm) =>
      for k in gm.keys() {
        match gm.get(k) {
          Some(v) => fm.set(k, v)
          None => ()
        }
      }
    None => ()
  }
  @json.Json::object(fm)
}

///|
/// Project fill → Sketch fills[]：按索引原地合并、尾部追加；旧数组多出的
/// enabled 项删除（disabled 保留），不再对渐变/多 paint 报 kept。
fn sk_patch_fill_stack(
  target_fill : String,
  old_fills : Array[@json.Json],
  tok : DesignTokens,
  images : Map[String, Bytes]?,
  image_order : Array[String]?,
  lossy : Array[String],
  label : String,
) -> Array[@json.Json] {
  let list = PaintList::parse_load(target_fill).resolve_tokens(tok)
  let targets : Array[Paint] = []
  for p in list.paints.iter() {
    if paint_kind_eq(p.kind, PaintSolid) && p.color == "none" && p.legacy == "" {
      continue
    }
    targets.push(p)
  }
  let out : Array[@json.Json] = []
  let mut ti = 0
  // 旧 disabled 项原位保留，不消耗目标 paint；旧 enabled 项按顺序与目标
  // 一一合并；目标多出的层追加，旧多出的 enabled 层删除并上报。
  for old in old_fills.iter() {
    if !sk_jbool(old, "isEnabled", fallback=true) {
      out.push(old)
      continue
    }
    if ti < targets.length() {
      let p = targets[ti]
      if p.legacy != "" {
        // 目标色不可映射：保留旧 fill 原值（不把 #ff0000 改成灰色兜底）
        lossy.push("sketch_color_unmapped: " + label + " " + p.color)
        out.push(old)
      } else {
        out.push(
          sk_patch_merge_fill(
            old,
            p,
            tok,
            images,
            image_order,
            lossy,
            label + "#" + ti.to_string(),
          ),
        )
      }
      ti = ti + 1
    } else {
      lossy.push("sketch_patch_fill_removed: " + label + "#" + out.length().to_string())
    }
  }
  while ti < targets.length() {
    out.push(
      sk_patch_paint_json(
        targets[ti],
        tok,
        images,
        image_order,
        lossy,
        label + "#" + ti.to_string(),
      ),
    )
    ti = ti + 1
  }
  out
}

///|
fn sk_patch_style(
  layer : @json.Json,
  node : Node,
  lossy : Array[String],
  tokens~ : DesignTokens? = None,
  images~ : Map[String, Bytes]? = None,
  image_order~ : Array[String]? = None,
) -> @json.Json {
  let old = match sk_jobj(layer, "style") {
    Some(s) => s
    None => @json.Json::empty_object()
  }
  let m = sk_patch_obj_copy(Some(old))
  let tok = match tokens {
    Some(t) => t
    None => DesignTokens::default()
  }
  let is_text = match node.kind {
    Text => true
    _ => false
  }
  // Text 的可见颜色走 attributedString run0 / style.textStyle，不写
  // style.fills：否则再导入时共享样式会把文字色当实底 fill，spec 重着色
  // 在语义底上直派 on_primary，文字被洗成白。style.fills 始终跟随
  // node.style.fill（Text 通常为 none）。
  let tok = match tokens {
    Some(t) => t
    None => DesignTokens::default()
  }
  let new_fills = if node.style.fill == "none" || node.style.fill == "" {
    // fill=none：删除当前模型可表达的 enabled paint（实底/渐变/图片），
    // 只保留尚未建模的图案并上报，避免“删了又还在”的假闭环。
    let kept : Array[@json.Json] = []
    let mut kept_pattern = false
    for f in sk_jarr(old, "fills").iter() {
      let enabled = sk_jbool(f, "isEnabled", fallback=true)
      if enabled && sk_patch_fill_is_modeled(f, images) {
        continue
      }
      if enabled && !sk_patch_fill_is_modeled(f, images) {
        kept_pattern = true
      }
      kept.push(f)
    }
    if kept_pattern {
      lossy.push("sketch_patch_fill_kept: " + node.name)
    }
    kept
  } else {
    sk_patch_fill_stack(
      node.style.fill,
      sk_jarr(old, "fills"),
      tok,
      images,
      image_order,
      lossy,
      node.name,
    )
  }
  m.set("fills", @json.Json::array(new_fills))
  // 描边：sk_border 只读首个启用 border 的 color（不检查 fillType）。
  let borders = sk_jarr(old, "borders")
  let new_borders : Array[@json.Json] = []
  let want_stroke = node.style.stroke != "none" && node.style.stroke_width > 0.0
  if want_stroke {
    let mut first_enabled = -1
    let mut i = 0
    for b in borders.iter() {
      if first_enabled < 0 && sk_jbool(b, "isEnabled", fallback=true) {
        first_enabled = i
      }
      i = i + 1
    }
    if first_enabled >= 0 && borders[first_enabled].value("color") is Some(_) {
      // 首个启用 border 可读：原地更新（与 sk_border 完全一致）。
      let mut j = 0
      for b in borders.iter() {
        if j == first_enabled {
          let bm = sk_patch_obj_copy(Some(b))
          if sk_patch_color_or_keep(
            bm,
            "color",
            node.style.stroke,
            node.name,
            lossy,
          ) {
            bm.set("thickness", @json.Json::number(node.style.stroke_width))
            bm.set("isEnabled", @json.Json::boolean(true))
            sk_patch_border_dash(bm, node.style.stroke_dash)
            new_borders.push(@json.Json::object(bm))
          } else {
            new_borders.push(b)
          }
        } else {
          new_borders.push(b)
        }
        j = j + 1
      }
    } else {
      // 首个启用 border 不可读（渐变/图案无 color）或没有启用项：
      // 在首个启用位置之前插入实底，保证 sk_border 先读到 Project stroke。
      match sk_patch_color(node.style.stroke) {
        Some(c) => {
          let new_border = sk_patch_new_border(
            c,
            node.style.stroke_width,
            dash=node.style.stroke_dash,
          )
          if first_enabled < 0 {
            new_borders.push(new_border)
            for b in borders.iter() {
              new_borders.push(b)
            }
          } else {
            let mut j = 0
            for b in borders.iter() {
              if j == first_enabled {
                new_borders.push(new_border)
              }
              new_borders.push(b)
              j = j + 1
            }
            lossy.push("sketch_patch_border_kept: " + node.name)
          }
        }
        None => {
          lossy.push(
            "sketch_color_unmapped: " + node.name + " " + node.style.stroke,
          )
          for b in borders.iter() {
            new_borders.push(b)
          }
        }
      }
    }
  } else {
    // 项目无描边：禁用 sk_border 能读出的启用 border（有 color），保留
    // 对象与未知字段；无 color 的非实底项保持启用（sk_border 仍返回 none）。
    let mut disabled_any = false
    for b in borders.iter() {
      if sk_jbool(b, "isEnabled", fallback=true) &&
        b.value("color") is Some(_) {
        let bm = sk_patch_obj_copy(Some(b))
        bm.set("isEnabled", @json.Json::boolean(false))
        new_borders.push(@json.Json::object(bm))
        disabled_any = true
      } else {
        new_borders.push(b)
      }
    }
    if disabled_any {
      lossy.push("sketch_patch_border_kept: " + node.name)
    }
  }
  m.set("borders", @json.Json::array(new_borders))
  // 透明度：fill alpha 已在 paint 栈内，节点 opacity 只来自
  // contextSettings——不再乘/除 fill alpha（重复相乘会改变半透明层）。
  let ctx_opacity = sk_clamp01(node.style.opacity, fallback=1.0)
  let ctx = sk_patch_field_obj(m, "contextSettings")
  ctx.set("opacity", @json.Json::number(ctx_opacity))
  ctx.set(
    "blendMode",
    @json.Json::number(sk_blend_mode_of(node.style.blend).to_double()),
  )
  m.set("contextSettings", @json.Json::object(ctx))
  // Text：style.textStyle.encodedAttributes 与 attributedString run0 同源，
  // 否则 style 侧保留旧颜色/字号（Sketch 打开时可能优先读 style）。
  if is_text {
    match m.get("textStyle") {
      Some(ts) => {
        let tsm = sk_patch_obj_copy(Some(ts))
        let enc = sk_patch_field_obj(tsm, "encodedAttributes")
        let (enc2, _) = sk_patch_text_encoded_attrs(
          @json.Json::object(enc),
          node,
          lossy,
        )
        tsm.set("encodedAttributes", enc2)
        m.set("textStyle", @json.Json::object(tsm))
      }
      None => ()
    }
  }
  @json.Json::object(m)
}

///|
/// 补丁回写字体名时只处理斜体开关，保留原稿的字族/字重（docs/14 §7.5.4）。
/// 目标字形与当前名一致时原样返回（无编辑 patch 不得把 Helvetica-Oblique
/// 改成 Helvetica-Oblique-Italic）。斜体化按 MT / 字重后缀 / 普通名三类；
/// 去斜体识别 ItalicMT / ObliqueMT / Italic / Oblique。
fn sk_patch_font_name(name : String, style : NodeStyle) -> String {
  if style.font_style == sk_font_style_of_name(name) {
    return name
  }
  if name.trim().to_owned() == "" {
    return name
  }
  if style.font_style == "italic" {
    if name.has_suffix("MT") {
      let base = name[0:name.length() - 2].to_owned()
      if sk_font_name_weight_suffix(base) {
        base + "ItalicMT"
      } else {
        base + "-ItalicMT"
      }
    } else if sk_font_name_weight_suffix(name) {
      name + "Italic"
    } else {
      name + "-Italic"
    }
  } else {
    // MT 后缀是字族的一部分：去斜体后保留 MT（Arial-ItalicMT → ArialMT，
    // Arial-BoldItalicMT → Arial-BoldMT），不能把字族后缀一起删掉。
    match sk_font_strip_italic(name, "ItalicMT") {
      Some(v) => v + "MT"
      None =>
        match sk_font_strip_italic(name, "ObliqueMT") {
          Some(v) => v + "MT"
          None =>
            match sk_font_strip_italic(name, "Italic") {
              Some(v) => v
              None => sk_font_strip_italic(name, "Oblique").unwrap_or(name)
            }
        }
    }
  }
}

///|
fn sk_font_name_weight_suffix(name : String) -> Bool {
  name.has_suffix("-Bold") ||
  name.has_suffix("-SemiBold") ||
  name.has_suffix("-Medium") ||
  name.has_suffix("-Heavy") ||
  name.has_suffix("-Black") ||
  name.has_suffix("-Light") ||
  name.has_suffix("-Thin")
}

///|
fn sk_font_strip_italic(name : String, suffix : String) -> String? {
  if !name.has_suffix(suffix) {
    return None
  }
  let base = name[0:name.length() - suffix.length()].to_owned()
  if base.has_suffix("-") {
    Some(base[0:base.length() - 1].to_owned())
  } else {
    Some(base)
  }
}

///|
/// 文本：字符串 / 字号 / 颜色 / 对齐 / 斜体；未知属性（字距等）保留。
/// 单 run 更新 length；文本变化且多 run 时塌缩为单 run（sketch_text_runs）；
/// 文本未变的多 run 不塌缩。无 attributedString 时写顶层 text 字段。
fn sk_patch_text(
  layer : @json.Json,
  node : Node,
  lossy : Array[String],
) -> Map[String, @json.Json] {
  let m = sk_patch_obj_copy(Some(layer))
  m.set("name", @json.Json::string(node.name))
  // Project 的 SizeSpec 是权威：固定尺寸文本写 2，避免原稿 Flexible 在
  // Sketch 打开时按字体实测重排；Hug 文本仍允许自适应。
  m.set(
    "textBehaviour",
    @json.Json::number(sk_text_behaviour(node).to_double()),
  )
  match sk_jobj(layer, "attributedString") {
    Some(astr_j) => {
      let old_str = sk_jstr(astr_j, "string")
      let astr = sk_patch_obj_copy(Some(astr_j))
      astr.set("string", @json.Json::string(node.text))
      let attrs = sk_jarr(astr_j, "attributes")
      if attrs.length() == 0 {
        // 有 attributedString 但没有 run：同步顶层 text，避免内容静默丢失。
        m.set("text", @json.Json::string(node.text))
      } else {
        let a0 = sk_patch_obj_copy(Some(attrs[0]))
        let text_changed = old_str != node.text
        if text_changed {
          // 文本变化才改 run0 区间；未编辑时保留每个 run 的 location/length，
          // 否则多 run 会被写成重叠区间（run0 扩到整串、后续 run 原样保留）。
          a0.set("location", @json.Json::number(0.0))
          a0.set("length", @json.Json::number(node.text.length().to_double()))
        }
        let inner = sk_patch_field_obj(a0, "attributes")
        let (inner2, _) = sk_patch_text_encoded_attrs(
          @json.Json::object(inner),
          node,
          lossy,
        )
        a0.set("attributes", inner2)
        let out : Array[@json.Json] = [@json.Json::object(a0)]
        if text_changed && attrs.length() > 1 {
          // 多 run 富文本编辑塌缩为单 run（逐 run 编辑不在 v1 范围）。
          lossy.push("sketch_text_runs: " + node.name)
        } else {
          for i in 1..<attrs.length() {
            out.push(attrs[i])
          }
        }
        astr.set("attributes", @json.Json::array(out))
      }
      m.set("attributedString", @json.Json::object(astr))
    }
    None => m.set("text", @json.Json::string(node.text))
  }
  m
}

///|
/// 单板 flow_map：源节点 id → destination。
/// destination 优先用原稿画板 do_objectID（再导入可解析），只有项目
/// 新板（无原稿 artboard 对象）才回退 `sketch_uuid("board:"+bid)`。
/// 非 tap trigger 不写入 Sketch flow，统一进 lossy。
fn sk_patch_flow_map(
  project : Project,
  bid : String,
  board_object_ids : Map[String, String],
  lossy : Array[String],
) -> Map[String, String] {
  let m : Map[String, String] = Map([])
  for edge in project.flows.iter() {
    if edge.from != bid {
      continue
    }
    if !edge.trigger.has_prefix("tap:") {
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
    let dest = match board_object_ids.get(edge.to) {
      Some(oid) => oid
      None => sketch_uuid("board:" + edge.to)
    }
    m.set(node_id, dest)
  }
  m
}

///|
fn sk_bytes_eq(a : Bytes, b : Bytes) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mut i = 0
  while i < a.length() {
    if a.at(i) != b.at(i) {
      return false
    }
    i = i + 1
  }
  true
}

///|
/// 既有 bitmap 的图片数据回写：内容与旧 `_ref` 字节相等时不重写（也不新增
/// images/ 条目）；node.text 为空/非 data URL 时保留旧图并报 no_data；
/// 内容变化才按内容哈希写新条目。
fn sk_patch_image_ref(
  node : Node,
  layer : @json.Json,
  images : Map[String, Bytes],
  image_order : Array[String],
  lossy : Array[String],
) -> @json.Json? {
  match sk_data_url(node.text) {
    Some(pair) => {
      let (bytes, ext) = pair
      let old_ref = match sk_jobj(layer, "image") {
        Some(img) => sk_jstr(img, "_ref")
        None => ""
      }
      if old_ref != "" {
        let key = if old_ref.has_prefix("images/") {
          old_ref[7:].to_owned()
        } else {
          old_ref
        }
        match images.get(key) {
          Some(old) =>
            if sk_bytes_eq(old, bytes) {
              return None
            }
          None => ()
        }
      }
      let name = "img_" + sk_pad_hex8(sk_fnv32(node.text)) + "." + ext
      if !images.contains(name) {
        images.set(name, bytes)
        image_order.push(name)
      }
      Some(
        @json.Json::object(
          Map([
            ("_class", @json.Json::string("MSJSONFileReference")),
            ("_ref_class", @json.Json::string("MSImageData")),
            ("_ref", @json.Json::string("images/" + name)),
          ]),
        ),
      )
    }
    None => {
      lossy.push("sketch_patch_image_no_data: " + node.name)
      None
    }
  }
}

///|
/// 原稿图层子树的导入节点数：与 sk_import_layer 的递归口径一致
///（text/bitmap/矩形/自由路径不吸收子层；symbolInstance 的 layers 是展开
/// 产物而非原稿子层，导入侧不读取，因此恒按 1 计；group/未知容器递归）。
fn sk_patch_original_layer_count(layer : @json.Json) -> Int {
  let cls = sk_jclass(layer)
  let recurse = match cls {
    "text" | "bitmap" | "rectangle" | "oval" | "shapeGroup" | "shapePath" |
    "line" | "triangle" | "polygon" | "star" | "symbolInstance" => false
    _ => true
  }
  if !recurse {
    return 1
  }
  let mut n = 1
  for child in sk_jarr(layer, "layers").iter() {
    n = n + sk_patch_original_layer_count(child)
  }
  n
}

///|
/// 原稿画板子树：画板自身 + 全部导入图层（用于整板删除计数）。
fn sk_patch_original_artboard_count(layer : @json.Json) -> Int {
  let mut n = 1
  for child in sk_jarr(layer, "layers").iter() {
    n = n + sk_patch_original_layer_count(child)
  }
  n
}

///|
/// Project 子树节点数（含自身）。
fn sk_patch_project_count(doc : Document, id : String) -> Int {
  match doc.nodes.get(id) {
    None => 0
    Some(n) => {
      let mut count = 1
      for cid in n.children.iter() {
        count = count + sk_patch_project_count(doc, cid)
      }
      count
    }
  }
}

///|
/// 与导入侧 sk_import_node_id 同规：同名 base 首次原样，后续 `_1`/`_2`。
/// 补丁按原稿遍历顺序消费，因此重复 do_objectID 的两个图层能分别命中
/// 导入时分配的 sk_id / sk_id_1。
fn sk_patch_allocate_id(base : String, used : Map[String, Bool]) -> String {
  if !used.contains(base) {
    used.set(base, true)
    return base
  }
  let mut i = 1
  while used.contains(base + "_" + i.to_string()) {
    i = i + 1
  }
  let id = base + "_" + i.to_string()
  used.set(id, true)
  id
}

///|
/// flow 回写的唯一事实源：project.flows 决定保留/改向/删除。通用路径、
/// symbolInstance 的保留分支与扁平化分支都必须调用本函数，不能各自复制
///（detached 分支尤其不能因为 obj_copy 保留了旧 flow 就跳过）。
fn sk_patch_apply_flow(
  flow_map : Map[String, String],
  m : Map[String, @json.Json],
  nid : String,
) -> Unit {
  match flow_map.get(nid) {
    Some(dest) => {
      let f = sk_patch_field_obj(m, "flow")
      f.set("_class", @json.Json::string("flowConnection"))
      f.set("destinationArtboardID", @json.Json::string(dest))
      match f.get("animationType") {
        Some(_) => ()
        None => f.set("animationType", @json.Json::number(0.0))
      }
      m.set("flow", @json.Json::object(f))
    }
    None => m.remove("flow")
  }
}

///|
/// symbolInstance 的回写分支（docs/14 §7.5.2）：
/// - 无子层：保留原 `symbolInstance`（symbolID/overrideValues/scale/style 原样），
///   只写 name/frame/isVisible/rotation 与 flow；
/// - 有子层：Project 已把实例展开为渲染内容且子层被编辑，整体转为普通
///   `group`（丢弃 symbol 元数据），子层按 Project 顺序用 sk_export_node 物化。
/// 克隆子层 ID 不进入 used_ids：补丁只分配原稿树 `sk_<oid>`。
fn sk_patch_symbol_instance(
  doc : Document,
  rects : Map[String, Rect],
  board_id : String,
  parent_id : String,
  nid : String,
  n : Node,
  layer : @json.Json,
  flow_map : Map[String, String],
  images : Map[String, Bytes],
  image_order : Array[String],
  warnings : Array[String],
  lossy : Array[String],
  counters : Array[Int],
  oid_ledger : SkOidLedger,
) -> @json.Json {
  let m = sk_patch_obj_copy(Some(layer))
  m.set("name", @json.Json::string(n.name))
  let fr = match (rects.get(nid), rects.get(parent_id)) {
    (Some(r), Some(pr)) => (r.x - pr.x, r.y - pr.y, r.width, r.height)
    _ => (node_x(n), node_y(n), node_w(n), node_h(n))
  }
  let (rx, ry, rw, rh) = fr
  m.set("frame", sk_patch_frame(sk_patch_value(layer, "frame"), rx, ry, rw, rh))
  m.set("isVisible", @json.Json::boolean(n.style.visible))
  m.set("rotation", @json.Json::number(n.style.rotate))
  sk_patch_flip_fields(m, n.style.flip)
  // `symbol_instance_<sig>` 是导入时的展开标记：子层签名未变 = 用户没改
  // 展开内容，保留原 symbolInstance（保持 master 联动）；签名变了 = 编辑过
  //（含删光子层），整体 detach，不能保留原实例让 master 内容复活。
  // 无标记且无子层 = 未展开（缺失/尺寸不符/隐藏/循环等），同样保留。
  let marker = n.component
  let expanded = if marker.has_prefix("symbol_instance") {
    let sig = if marker.length() > 16 {
      marker[16:].to_owned()
    } else {
      ""
    }
    sig == "" || sig != sk_symbol_children_signature(doc, nid, flow_map=flow_map)
  } else {
    n.children.length() > 0
  }
  if !expanded {
    sk_patch_apply_flow(flow_map, m, nid)
    return @json.Json::object(m)
  }
  // 展开后被编辑：实例整体扁平化为普通 group
  m.set("_class", @json.Json::string("group"))
  m.remove("symbolID")
  m.remove("overrideValues")
  m.remove("scale")
  m.remove("horizontalSpacing")
  m.remove("verticalSpacing")
  m.remove("preservesSpaceWhenHidden")
  m.remove("allowsOverrides")
  m.remove("overrideProperties")
  m.remove("resizesContent")
  m.set("hasClickThrough", @json.Json::boolean(false))
  let out : Array[@json.Json] = []
  for cid in n.children.iter() {
    let dummy : Array[Int] = [0]
    let fresh = sk_export_node(
      doc,
      cid,
      board_id,
      rects,
      nid,
      flow_map,
      images,
      image_order,
      warnings,
      lossy,
      dummy,
      oid_ledger=Some(oid_ledger),
    )
    let parsed = @json.parse(fresh) catch {
      _ => @json.Json::null()
    }
    out.push(parsed)
    counters[1] = counters[1] + sk_patch_project_count(doc, cid)
  }
  m.set("layers", @json.Json::array(out))
  // wrapper 自身的 layout 编辑在 detach 后仍需回写：可表达时写 Smart
  // Layout，不可表达时删除原稿 inferred/flex（与通用 Frame 分支同规）。
  sk_patch_group_layout(m, n, rects)
  sk_patch_apply_flow(flow_map, m, nid)
  lossy.push("sketch_symbol_detached: " + n.name)
  @json.Json::object(m)
}

///|
/// 把 Project 节点的栈布局写回 groupLayout（Inferred）；不可表达时删除
/// 原稿的 inferred/flex。通用 Frame 分支与 detach 后的实例 wrapper 共用，
/// 保证 wrapper 自身 layout 编辑在补丁后可回写。
fn sk_patch_group_layout(
  m : Map[String, @json.Json],
  n : Node,
  rects : Map[String, Rect],
) -> Unit {
  match sk_export_group_layout(n, rects) {
    Some((axis, anchor_hint)) => {
      // Project 的 justify 是权威；但导入统一映射为 Start(0)，此时
      // 同轴原稿的既有生长方向更可信，保留它。
      let mut anchor = anchor_hint
      let g : Map[String, @json.Json] = match m.get("groupLayout") {
        Some(old) =>
          if sk_jclass(old) == "MSImmutableInferredGroupLayout" {
            if anchor_hint == 0 &&
              sk_jnum(old, "axis", fallback=-1.0) == axis.to_double() {
              let a = sk_jnum(old, "layoutAnchor", fallback=0.0)
              if a >= 0.0 && a <= 2.0 {
                anchor = a.to_int()
              }
            }
            sk_patch_obj_copy(Some(old))
          } else {
            Map([])
          }
        None => Map([])
      }
      g.set("_class", @json.Json::string("MSImmutableInferredGroupLayout"))
      g.set("axis", @json.Json::number(axis.to_double()))
      g.set("layoutAnchor", @json.Json::number(anchor.to_double()))
      m.set("groupLayout", @json.Json::object(g))
    }
    None =>
      match m.get("groupLayout") {
        Some(old) => {
          let cls = sk_jclass(old)
          if cls == "MSImmutableInferredGroupLayout" ||
            cls == "MSImmutableFlexGroupLayout" {
            m.remove("groupLayout")
          }
        }
        None => ()
      }
  }
}

///|
/// 节点 style.path → Sketch points JSON（单条子路径；多子路径不支持）。
/// 目标 shapePath 的 frame 尺寸 (w,h)、组内偏移 (ox,oy) 用于归一化。
fn sk_patch_subpath_points_json(
  sub : VecSubpath,
  w : Double,
  h : Double,
  ox : Double,
  oy : Double,
) -> (Array[@json.Json], Bool)? {
  let pts = vec_subpath_points(sub)
  if pts.length() < 2 {
    return None
  }
  let nw = if w > 0.0 { w } else { 1.0 }
  let nh = if h > 0.0 { h } else { 1.0 }
  let out : Array[@json.Json] = []
  for p in pts.iter() {
    let shifted = {
      ..p,
      x: p.x - ox,
      y: p.y - oy,
      in_x: p.in_x - ox,
      in_y: p.in_y - oy,
      out_x: p.out_x - ox,
      out_y: p.out_y - oy,
    }
    let raw = sk_path_point_json(shifted, nw, nh)
    let j = @json.parse(raw) catch {
      _ => @json.Json::null()
    }
    out.push(j)
  }
  Some((out, sub.closed))
}

///|
fn sk_patch_points_json(
  n : Node,
  w : Double,
  h : Double,
  ox : Double,
  oy : Double,
) -> (Array[@json.Json], Bool)? {
  if n.style.path == "" {
    return None
  }
  // R12/2b：消费 resolved path（authored 按 path_frame 解析到目标尺寸 w/h；
  // legacy path_frame=0 时原样 authored）。points 按其目标 frame 归一化。
  let resolved_d = vec_node_resolved_path(n, w, h)
  let subs = match vec_path_parse(resolved_d) {
    Some(v) => v
    None => return None
  }
  if subs.length() != 1 {
    return None
  }
  sk_patch_subpath_points_json(subs[0], w, h, ox, oy)
}

///|
/// R12：按 raw sketch_oid 回写匹配。
/// 同 oid 多节点的确定性分配次序（sk_patch_allocate_id：base、base_1…）
/// 为权威；仅当候选节点 `style.sketch_oid == oid` 时命中（克隆节点
/// sketch_oid 为空不命中）。候选占位不是原稿 oid 时，在该 base 族未消费
/// 节点中按序号升序找 `sketch_oid == oid` 的下一个；均未命中回退旧逻辑
///（allocate_id 结果，保持原有无 provenance 文档行为不变）。回写保留原 oid
///（调用方复制原稿 layer JSON）。
fn sk_patch_resolve_id(
  doc : Document,
  base : String,
  oid : String,
  used_ids : Map[String, Bool],
) -> String {
  // 候选占位先按旧分配逻辑确定（deleted slot 仍按旧语义判 removed）
  if oid == "" {
    return sk_patch_allocate_id(base, used_ids)
  }
  let cand = sk_patch_allocate_id(base, used_ids)
  match doc.nodes.get(cand) {
    Some(n) =>
      if n.style.sketch_oid == oid {
        return cand
      }
    None =>
      // 候选槽位本身不在文档（原稿层被删除/从未映射）：旧逻辑权威，
      // 不做跨槽位偷配，避免把后面重复 oid 的节点错配到删除槽位。
      return cand
  }
  // 候选在文档但 provenance 不匹配（如用户改绑/新建节点占用该 id）：
  // 在 base 族未消费节点中按分配次序找 raw oid 匹配的下一个。
  let prefix = base + "_"
  let cands : Array[(Int, String)] = []
  for id in doc.nodes.keys() {
    if used_ids.get(id) is Some(_) {
      continue
    }
    if id == base {
      cands.push((0, id))
    } else if id.starts_with(prefix) && id.length() > prefix.length() {
      let rest = id[prefix.length():].to_owned()
      let mut digits = true
      for c in rest.iter() {
        let code = c.to_int()
        if code < 48 || code > 57 {
          digits = false
          break
        }
      }
      if digits {
        match parse_int_opt(rest) {
          Some(n) => cands.push((n, id))
          None => ()
        }
      }
    }
  }
  let m = cands.length()
  for a in 0..<m {
    for b in 0..<(m - 1 - a) {
      let (na, sa) = cands[b]
      let (nb, sb) = cands[b + 1]
      if na > nb || (na == nb && sa > sb) {
        cands[b] = (nb, sb)
        cands[b + 1] = (na, sa)
      }
    }
  }
  for pair in cands.iter() {
    let (_, id) = pair
    match doc.nodes.get(id) {
      Some(n) =>
        if n.style.sketch_oid == oid {
          used_ids.set(id, true)
          return id
        }
      None => ()
    }
  }
  cand
}

///|
/// shapeGroup 子层的路径归一化目标：子层 frame 与原组 frame 对齐时跟随
/// 节点当前尺寸（resize 后仍与组同大小），否则保留子层自身 frame/偏移。
fn sk_patch_group_child_target(
  kx : Double,
  ky : Double,
  kw : Double,
  kh : Double,
  layer : @json.Json,
  rw : Double,
  rh : Double,
) -> (Double, Double, Double, Double) {
  let (_, _, gw, gh) = sk_frame(layer)
  if sk_near(kx, 0.0, eps=0.5) &&
    sk_near(ky, 0.0, eps=0.5) &&
    sk_near(kw, gw, eps=0.5) &&
    sk_near(kh, gh, eps=0.5) &&
    gw > 0.0 &&
    gh > 0.0 {
    (rw, rh, 0.0, 0.0)
  } else {
    (kw, kh, kx, ky)
  }
}

///|
/// 点级几何比较容差：resize 后 authored path 会被缩放/四位小数重排，
/// 未编辑的 path 必须仍判为「未变」（R12(c)）。
fn sk_patch_near(a : Double, b : Double) -> Bool {
  let d = a - b
  (if d < 0.0 { -d } else { d }) <= 1.0e-3
}

///|
fn sk_patch_sub_equiv(a : VecSubpath, b : VecSubpath) -> Bool {
  if a.closed != b.closed || a.segs.length() != b.segs.length() {
    return false
  }
  if !sk_patch_near(a.start_x, b.start_x) ||
    !sk_patch_near(a.start_y, b.start_y) {
    return false
  }
  let mut i = 0
  for seg in a.segs.iter() {
    match (seg, b.segs[i]) {
      (VecLine(x, y), VecLine(x2, y2)) =>
        if !sk_patch_near(x, x2) || !sk_patch_near(y, y2) {
          return false
        }
      (VecCubic(x1, y1, x2, y2, x3, y3), VecCubic(a1, b1, a2, b2, a3, b3)) =>
        if !sk_patch_near(x1, a1) ||
          !sk_patch_near(y1, b1) ||
          !sk_patch_near(x2, a2) ||
          !sk_patch_near(y2, b2) ||
          !sk_patch_near(x3, a3) ||
          !sk_patch_near(y3, b3) {
          return false
        }
      _ => return false
    }
    i = i + 1
  }
  true
}

///|
fn sk_patch_scale_sub(sub : VecSubpath, sx : Double, sy : Double) -> VecSubpath {
  let segs : Array[VecSeg] = []
  for seg in sub.segs.iter() {
    match seg {
      VecLine(x, y) => segs.push(VecLine(x * sx, y * sy))
      VecCubic(x1, y1, x2, y2, x, y) =>
        segs.push(
          VecCubic(x1 * sx, y1 * sy, x2 * sx, y2 * sy, x * sx, y * sy),
        )
    }
  }
  {
    start_x: sub.start_x * sx,
    start_y: sub.start_y * sy,
    segs,
    closed: sub.closed,
  }
}

///|
/// R12(c)：比较前统一 canonicalize（`d → parse`）。导入侧的 `style.path` 是
/// canonical d：闭合子路径末点重复起点（points [A,B,A]）时，R3 会省略
/// B→A 这段直线。baseline 若直接取 points 重算会多出一段，未编辑也判
/// changed 并重写 points。canonicalize 两侧消除该差异。
fn sk_patch_canon_sub(sub : VecSubpath) -> VecSubpath? {
  match vec_path_parse(vec_subpaths_to_d([sub])) {
    Some(subs) => if subs.length() == 1 { Some(subs[0]) } else { None }
    None => None
  }
}

///|
/// baseline（原稿 points + 原稿 frame 重算，按 resize 比例映射）与当前
/// authored path 是否等价。None = baseline 不可判定（frame 未知）。
/// 两侧都先 canonicalize（R12(c)），再按几何容差比较。
fn sk_patch_path_changed(
  base : VecSubpath?,
  sx : Double,
  sy : Double,
  current : VecSubpath,
) -> Bool? {
  match base {
    None => None
    Some(sub) => {
      let scaled = sk_patch_canon_sub(sk_patch_scale_sub(sub, sx, sy))
      let cur = sk_patch_canon_sub(current)
      Some(
        match (scaled, cur) {
          (Some(b), Some(c)) => !sk_patch_sub_equiv(b, c)
          (None, None) => false
          _ => true
        },
      )
    }
  }
}

///|
/// 点数不变时按索引保留原稿点级 cornerRadius；点数变化/无法映射写 0 并
/// 上报 sketch_patch_point_radius_lost（R12(c)）。
fn sk_patch_apply_points(
  m : Map[String, @json.Json],
  pts : Array[@json.Json],
  closed : Bool,
  orig : Array[@json.Json],
  name : String,
  lossy : Array[String],
) -> Unit {
  let same = pts.length() == orig.length()
  let out : Array[@json.Json] = []
  let mut i = 0
  for p in pts.iter() {
    let pm = sk_patch_obj_copy(Some(p))
    let r = if same && i < orig.length() {
      sk_jnum(orig[i], "cornerRadius", fallback=0.0)
    } else {
      0.0
    }
    pm.set("cornerRadius", @json.Json::number(r))
    out.push(@json.Json::object(pm))
    i = i + 1
  }
  if !same {
    let mut lost = false
    for p in orig.iter() {
      if sk_jnum(p, "cornerRadius", fallback=0.0) > 0.0 {
        lost = true
      }
    }
    if lost {
      lossy.push("sketch_patch_point_radius_lost: " + name)
    }
  }
  m.set("points", @json.Json::array(out))
  m.set("isClosed", @json.Json::boolean(closed))
}

///|
/// 圆角回写：rectangle 写自身 fixedRadius；shapeGroup 只写唯一目标子层，
/// 组层删除 fixedRadius；单 oval 的隐式半径 = w/2 为 no-op（R12(b)）。
fn sk_patch_apply_radius(
  m : Map[String, @json.Json],
  layer : @json.Json,
  n : Node,
  lossy : Array[String],
) -> Unit {
  let cls = sk_jclass(layer)
  let r = n.style.corner_radius
  if cls == "rectangle" {
    m.set("fixedRadius", @json.Json::number(r))
  } else if cls == "oval" {
    // 顶层 oval（w==h 导入为满半径圆角）：隐式半径 = min(w,h)/2 为 no-op；
    // 其它半径 Sketch 的 oval 无法表达（完整导出会改为 rectangle），必须
    // 显式上报而不是静默保留原稿满圆（R12(b)）。
    // w≠h oval 导入为 path，几何已由 shapePath 承载，半径不参与渲染，
    // 不做半径判定（否则未编辑的 path oval 会误报）。
    if sk_path_cleared(n.style.path) {
      let (_, _, ow, oh) = sk_frame(layer)
      let implicit = (if ow < oh { ow } else { oh }) / 2.0
      if !sk_near(r, implicit, eps=1.0e-6) {
        lossy.push("sketch_patch_radius_unsupported: " + n.name)
      }
    }
  } else if cls == "shapeGroup" {
    m.remove("fixedRadius")
    let kids = sk_jarr(layer, "layers")
    if kids.length() == 1 {
      let k = kids[0]
      let kc = sk_jclass(k)
      if kc == "rectangle" {
        let child = sk_patch_obj_copy(Some(k))
        child.set("fixedRadius", @json.Json::number(r))
        m.set("layers", @json.Json::array([@json.Json::object(child)]))
      } else if kc == "oval" {
        let (_, _, kw, kh) = sk_frame(k)
        let implicit = (if kw < kh { kw } else { kh }) / 2.0
        if !sk_near(r, implicit, eps=1.0e-6) {
          lossy.push("sketch_patch_radius_unsupported: " + n.name)
        }
      } else if r > 0.0 {
        lossy.push("sketch_patch_radius_unsupported: " + n.name)
      }
    } else if r > 0.0 ||
      sk_jnum(layer, "fixedRadius", fallback=0.0) > 0.0 {
      lossy.push("sketch_patch_radius_unsupported: " + n.name)
    }
  }
}

///|
fn sk_patch_layer(
  doc : Document,
  rects : Map[String, Rect],
  parent_id : String,
  path : String,
  layer : @json.Json,
  board_id : String,
  flow_map : Map[String, String],
  used_ids : Map[String, Bool],
  mapped_all : Map[String, @json.Json],
  images : Map[String, Bytes],
  image_order : Array[String],
  counters : Array[Int],
  warnings : Array[String],
  lossy : Array[String],
  oid_ledger : SkOidLedger,
  tokens~ : DesignTokens? = None,
) -> (String, @json.Json)? {
  let tok = match tokens {
    Some(t) => t
    None => DesignTokens::default()
  }
  let oid = sk_jstr(layer, "do_objectID")
  // 无 objectID 时用导入侧同款结构路径锚定，原地回写而不是删除后重发
  let base = if oid == "" {
    sanitize_id("sk_path_" + path)
  } else {
    sanitize_id("sk_" + oid)
  }
  let nid = sk_patch_resolve_id(doc, base, oid, used_ids)
  let node : Node? = doc.nodes.get(nid)
  match node {
    None => {
      // 原稿图层在当前 Project 中已删除（或从未映射）：按整棵子树计数
      counters[2] = counters[2] + sk_patch_original_layer_count(layer)
      None
    }
    Some(n) => {
      // symbolInstance 独占分支（docs/14 §7.5.2）：必须在通用字段覆盖前
      // 分流；只在此处自增一次 updated，不再落回通用递归。
      if sk_jclass(layer) == "symbolInstance" {
        counters[0] = counters[0] + 1
        return Some((
          nid,
          sk_patch_symbol_instance(
            doc,
            rects,
            board_id,
            parent_id,
            nid,
            n,
            layer,
            flow_map,
            images,
            image_order,
            warnings,
            lossy,
            counters,
            oid_ledger,
          ),
        ))
      }
      counters[0] = counters[0] + 1
      let is_text = match n.kind {
        Text => true
        _ => false
      }
      let m = if is_text {
        sk_patch_text(layer, n, lossy)
      } else {
        sk_patch_obj_copy(Some(layer))
      }
      m.set("name", @json.Json::string(n.name))
      let fr = match (rects.get(nid), rects.get(parent_id)) {
        (Some(r), Some(pr)) => (r.x - pr.x, r.y - pr.y, r.width, r.height)
        _ => (node_x(n), node_y(n), node_w(n), node_h(n))
      }
      let (rx, ry, rw, rh) = fr
      m.set("frame", sk_patch_frame(sk_patch_value(layer, "frame"), rx, ry, rw, rh))
      m.set("isVisible", @json.Json::boolean(n.style.visible))
      m.set("rotation", @json.Json::number(n.style.rotate))
      sk_patch_flip_fields(m, n.style.flip)
      sk_patch_apply_radius(m, layer, n, lossy)
      m.set(
        "style",
        sk_patch_style(
          layer,
          n,
          lossy,
          tokens=Some(tok),
          images=Some(images),
          image_order=Some(image_order),
        ),
      )
      // 自由路径回写：shapePath 等 curvePoint 层按节点 path 重算 points；
      // 单路径 shapeGroup 写回其唯一 shapePath 子层（样式仍归组）。
      if !sk_path_cleared(n.style.path) {
        let cls = sk_jclass(layer)
        if sk_is_path_class(cls) {
          match sk_patch_points_json(n, rw, rh, 0.0, 0.0) {
            Some((pts, closed)) => {
              // R12/2b：subs 取 resolved path（与 points 重建同一坐标系）。
              let resolved_d = vec_node_resolved_path(n, rw, rh)
              let subs = match vec_path_parse(resolved_d) {
                Some(v) => v
                None => []
              }
              let (_, _, lfw, lfh) = sk_frame(layer)
              let mut changed = true
              if subs.length() == 1 {
                if lfw > 0.0 && lfh > 0.0 {
                  match
                    sk_patch_path_changed(
                      sk_layer_points_subpath(layer, lfw, lfh, 0.0, 0.0),
                      rw / lfw,
                      rh / lfh,
                      subs[0],
                    ) {
                    Some(c) => changed = c
                    None => {
                      // 原稿 frame 不可判定：不重写 points，避免把点级圆角清零。
                      lossy.push("sketch_patch_baseline_unknown: " + n.name)
                      changed = false
                    }
                  }
                } else {
                  lossy.push("sketch_patch_baseline_unknown: " + n.name)
                  changed = false
                }
              }
              if changed {
                sk_patch_apply_points(
                  m,
                  pts,
                  closed,
                  sk_jarr(layer, "points"),
                  n.name,
                  lossy,
                )
              }
            }
            None =>
              lossy.push("sketch_patch_path_unsupported: " + n.name)
          }
        } else if cls == "shapeGroup" {
          let kids = sk_jarr(layer, "layers")
          // R12/2b：复合 shapeGroup 同样消费 resolved path（authored 按
          // path_frame 解析到 rw/rh），subs 与 baseline 比较都在目标坐标系。
          let resolved_d = vec_node_resolved_path(n, rw, rh)
          let subs = match vec_path_parse(resolved_d) {
            Some(v) => v
            None => []
          }
          let all_paths = if kids.length() == 0 || subs.length() == 0 {
            false
          } else {
            let mut ok = true
            for k in kids.iter() {
              if !sk_is_path_class(sk_jclass(k)) {
                ok = false
              }
            }
            ok
          }
          if all_paths && kids.length() == subs.length() {
            // 一子层一子路径：未编辑的 path 保留原 points（点级圆角不动）；
            // 编辑过的才按当前 path 重写（R12(c)）。
            let out : Array[@json.Json] = []
            let mut ok = true
            let mut i = 0
            let (_, _, gfw, gfh) = sk_frame(layer)
            for k in kids.iter() {
              let child = sk_patch_obj_copy(Some(k))
              let (kx, ky, kw, kh) = sk_frame(k)
              let (gw, gh, gox, goy) = sk_patch_group_child_target(
                kx,
                ky,
                kw,
                kh,
                layer,
                rw,
                rh,
              )
              match sk_patch_subpath_points_json(subs[i], gw, gh, gox, goy) {
                Some((pts, closed)) => {
                  let aligned = gox == 0.0 &&
                    goy == 0.0 &&
                    (gw != kw || gh != kh)
                  // R12/2b：resolved subs 已按 rw/gfw、rh/gfh 在组坐标系
                  // 缩放，baseline 是原稿组 frame 坐标 → 同比例缩放后比较；
                  // 未改尺寸时 rw==gfw（sx=1）且 resolved==authored → unchanged。
                  let sx = if gfw > 0.0 { rw / gfw } else { 1.0 }
                  let sy = if gfh > 0.0 { rh / gfh } else { 1.0 }
                  let mut changed = true
                  if kw > 0.0 && kh > 0.0 {
                    match
                      sk_patch_path_changed(
                        sk_layer_points_subpath(k, kw, kh, kx, ky),
                        sx,
                        sy,
                        subs[i],
                      ) {
                      Some(c) => changed = c
                      None => {
                        lossy.push(
                          "sketch_patch_baseline_unknown: " + n.name,
                        )
                        changed = false
                      }
                    }
                  } else {
                    lossy.push("sketch_patch_baseline_unknown: " + n.name)
                    changed = false
                  }
                  if changed {
                    sk_patch_apply_points(
                      child,
                      pts,
                      closed,
                      sk_jarr(k, "points"),
                      n.name,
                      lossy,
                    )
                  }
                  if aligned {
                    // 组缩放后子层 frame 必须跟随；points 未编辑时保留归一化
                    // 坐标即可得到正确的新尺寸（不误判为实质变化）。
                    child.set("frame", sk_patch_frame(None, 0.0, 0.0, gw, gh))
                  }
                  out.push(@json.Json::object(child))
                }
                None => {
                  ok = false
                  break
                }
              }
              i = i + 1
            }
            if ok {
              m.set("layers", @json.Json::array(out))
            } else {
              lossy.push("sketch_patch_path_unsupported: " + n.name)
            }
          } else {
            // R12：子层不是 curvePoint（rectangle/oval）或子路径数与子层数
            // 不等时**不得**重建 shapePath 子层——那会改写子层类型/oid/未知
            // 字段，并覆盖 sk_patch_apply_radius 刚写入的子层 fixedRadius。
            // 保留原稿 layers/points，只上报 lossy（docs/14:355）。
            lossy.push("sketch_patch_path_unsupported: " + n.name)
          }
        } else {
          lossy.push("sketch_patch_path_unsupported: " + n.name)
        }
      }
      // 既有 bitmap：Project 改图后重写 image 引用与归档字节
      match n.kind {
        Image => {
          match sk_patch_image_ref(n, layer, images, image_order, lossy) {
            Some(img) => m.set("image", img)
            None => ()
          }
        }
        _ => ()
      }
      // flow：project.flows 是唯一事实源——旧边删除、改向、新增都在这落
      sk_patch_apply_flow(flow_map, m, nid)
      // 容器递归：Group/Frame 都是容器（Smart Layout 会导入为 Frame）；
      // shapeGroup 的子路径未导入（node 是 Rect），不递归。
      let recurse = match n.kind {
        Group | Frame => true
        _ => false
      }
      if recurse {
        let children = sk_jarr(layer, "layers")
        let mapped : Map[String, @json.Json] = Map([])
        let mut idx = 0
        for child in children.iter() {
          match sk_patch_layer(
            doc,
            rects,
            nid,
            path + "/" + idx.to_string(),
            child,
            board_id,
            flow_map,
            used_ids,
            mapped_all,
            images,
            image_order,
            counters,
            warnings,
            lossy,
            oid_ledger,
            tokens=Some(tok),
          ) {
            Some((child_id, j)) => {
              mapped.set(child_id, j)
              mapped_all.set(child_id, j)
            }
            None => ()
          }
          idx = idx + 1
        }
        // 按 Project 的 children 顺序发射：reorder 回写、删除项丢弃、
        // 新增节点（原稿没有）在正确位置即时导出。
        let out : Array[@json.Json] = []
        for cid in n.children.iter() {
          match mapped.get(cid) {
            Some(j) => out.push(j)
            None => {
              let dummy : Array[Int] = [0]
              let fresh = sk_export_node(
                doc,
                cid,
                board_id,
                rects,
                nid,
                flow_map,
                images,
                image_order,
                warnings,
                lossy,
                dummy,
                oid_ledger=Some(oid_ledger),
              )
              let parsed = @json.parse(fresh) catch {
                _ => @json.Json::null()
              }
              out.push(parsed)
              counters[1] = counters[1] + sk_patch_project_count(doc, cid)
            }
          }
        }
        m.set("layers", @json.Json::array(out))
        // 布局回写：可表达的 Frame 栈写成 Smart Layout；Frame 已不可表达时
        // 删除原稿的 inferred/flex，避免 Sketch 按旧布局重排。Group 的
        // groupLayout 保持原样——它可能是未能投影的 Smart Layout，静默保留
        // 比销毁原稿信息更安全。
        let is_frame = match n.kind {
          Frame => true
          _ => false
        }
        if is_frame {
          sk_patch_group_layout(m, n, rects)
        }
      }
      Some((nid, @json.Json::object(m)))
    }
  }
}

///|
/// __free__ 内的原稿图层被内联到画板根部时，frame 需从原父层相对坐标
/// 重算为 root 相对坐标（do_objectID/未知字段原样保留）。
fn sk_patch_rebase_frame(
  j : @json.Json,
  rects : Map[String, Rect],
  id : String,
  root_id : String,
) -> @json.Json {
  let m = sk_patch_obj_copy(Some(j))
  match (rects.get(id), rects.get(root_id)) {
    (Some(r), Some(pr)) =>
      m.set(
        "frame",
        sk_patch_frame(
          j.value("frame"),
          r.x - pr.x,
          r.y - pr.y,
          r.width,
          r.height,
        ),
      )
    _ => ()
  }
  @json.Json::object(m)
}

///|
/// 画板 / 整页导入板的根层回写：按 Project root.children 顺序发射，
/// 未知字段保留、删除项丢弃、新增节点即时导出；__free__ 伪容器内联。
fn sk_patch_root_layers(
  project : Project,
  ab : ArtboardMeta,
  bid : String,
  layer : @json.Json,
  flow_map : Map[String, String],
  images : Map[String, Bytes],
  image_order : Array[String],
  counters : Array[Int],
  warnings : Array[String],
  lossy : Array[String],
  oid_ledger : SkOidLedger,
) -> Array[@json.Json] {
  let root = match ab.doc.nodes.get(ab.doc.root_id) {
    Some(r) => r
    None => return []
  }
  let rects = solve(ab.doc).rects
  // 每板独立分配 id：同一 do_objectID 出现在两块板时应各自命中导入时的
  // sk_<oid>，不能被另一板的出现次序改写。
  let used_ids : Map[String, Bool] = Map([])
  let mapped : Map[String, @json.Json] = Map([])
  let mapped_all : Map[String, @json.Json] = Map([])
  let mut idx = 0
  for child in sk_jarr(layer, "layers").iter() {
    match sk_patch_layer(
      ab.doc,
      rects,
      ab.doc.root_id,
      bid + "/" + idx.to_string(),
      child,
      bid,
      flow_map,
      used_ids,
      mapped_all,
      images,
      image_order,
      counters,
      warnings,
      lossy,
      oid_ledger,
      tokens=Some(project.tokens),
    ) {
      Some((child_id, j)) => {
        mapped.set(child_id, j)
        mapped_all.set(child_id, j)
      }
      None => ()
    }
    idx = idx + 1
  }
  counters[0] = counters[0] + 1
  // 按 Project root.children 顺序发射，回写 reorder；原稿有但 Project 无的
  // 图层已在 sk_patch_layer 中计入 removed，不再输出；新增节点即时导出。
  // __free__ 是运行时伪容器：不发射该组，把其子层内联到当前位置。
  let out : Array[@json.Json] = []
  for cid in root.children.iter() {
    if cid == FREE_LAYER_ID {
      match ab.doc.nodes.get(FREE_LAYER_ID) {
        Some(free) =>
          for fid in free.children.iter() {
            match mapped_all.get(fid) {
              Some(j) =>
                out.push(
                  sk_patch_rebase_frame(j, rects, fid, ab.doc.root_id),
                )
              None => {
                let dummy : Array[Int] = [0]
                let fresh = sk_export_node(
                  ab.doc,
                  fid,
                  bid,
                  rects,
                  ab.doc.root_id,
                  flow_map,
                  images,
                  image_order,
                  warnings,
                  lossy,
                  dummy,
                  oid_ledger=Some(oid_ledger),
                )
                let parsed = @json.parse(fresh) catch {
                  _ => @json.Json::null()
                }
                out.push(parsed)
                counters[1] = counters[1] + sk_patch_project_count(ab.doc, fid)
              }
            }
          }
        None => ()
      }
    } else {
      match mapped.get(cid) {
        Some(j) => out.push(j)
        None => {
          let dummy : Array[Int] = [0]
          let fresh = sk_export_node(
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
            dummy,
            oid_ledger=Some(oid_ledger),
          )
          let parsed = @json.parse(fresh) catch {
            _ => @json.Json::null()
          }
          out.push(parsed)
          counters[1] = counters[1] + sk_patch_project_count(ab.doc, cid)
        }
      }
    }
  }
  out
}

///|
fn sk_patch_artboard(
  project : Project,
  bid : String,
  board_object_ids : Map[String, String],
  layer : @json.Json,
  images : Map[String, Bytes],
  image_order : Array[String],
  counters : Array[Int],
  warnings : Array[String],
  lossy : Array[String],
  entry_board : String,
  oid_ledger : SkOidLedger,
) -> @json.Json {
  let ab = project.artboards.get(bid).unwrap()
  let flow_map = sk_patch_flow_map(project, bid, board_object_ids, lossy)
  let m = sk_patch_obj_copy(Some(layer))
  // 显式入口：目标板 true，其余板 false；未显式指定则保留原稿标记。
  if entry_board != "" {
    m.set("isFlowHome", @json.Json::boolean(bid == entry_board))
  }
  // 画板尺寸以 Project 为准；x/y 保留原稿排布
  let frame_old = sk_patch_value(layer, "frame")
  let fx = match frame_old {
    Some(f) => sk_jnum(f, "x", fallback=0.0)
    None => 0.0
  }
  let fy = match frame_old {
    Some(f) => sk_jnum(f, "y", fallback=0.0)
    None => 0.0
  }
  m.set("frame", sk_patch_frame(frame_old, fx, fy, ab.width, ab.height))
  let root = match ab.doc.nodes.get(ab.doc.root_id) {
    Some(r) => r
    None => return @json.Json::object(m)
  }
  let root_paint = PaintList::parse_load(root.style.fill).resolve_tokens(project.tokens)
  let root_vis = root_paint.visible()
  if root_vis.length() == 0 {
    m.set("hasBackgroundColor", @json.Json::boolean(false))
    m.set("includeBackgroundColorInExport", @json.Json::boolean(false))
  } else if root_vis.length() == 1 &&
    paint_kind_eq(root_vis[0].kind, PaintSolid) &&
    sk_hex_rgb(root_vis[0].color) is Some(_) {
    match sk_patch_color(root_vis[0].color) {
      Some(c) => {
        m.set("hasBackgroundColor", @json.Json::boolean(true))
        m.set("backgroundColor", c)
        m.set("includeBackgroundColorInExport", @json.Json::boolean(true))
      }
      None => lossy.push("sketch_artboard_paint_unsupported: " + ab.name)
    }
  } else {
    // Sketch 画板背景只支持单实色：多 paint/渐变/image 保留原稿并上报。
    lossy.push("sketch_artboard_paint_unsupported: " + ab.name)
  }
  let layers = sk_patch_root_layers(
    project,
    ab,
    bid,
    layer,
    flow_map,
    images,
    image_order,
    counters,
    warnings,
    lossy,
    oid_ledger,
  )
  m.set("layers", @json.Json::array(layers))
  @json.Json::object(m)
}

///|
fn sk_patch_imported_boards(project : Project) -> Map[Int, String] {
  let m : Map[Int, String] = Map([])
  for bid in project.artboards.keys() {
    if bid.has_prefix("sk_board_") {
      match parse_int_opt(bid[9:].to_owned()) {
        Some(v) => m.set(v, bid)
        None => ()
      }
    }
  }
  m
}

///|
fn sk_patch_extra_boards(
  project : Project,
  used : Map[String, Bool],
) -> Array[String] {
  let ids : Array[String] = []
  for bid in project.artboards.keys() {
    if used.get(bid) is None {
      ids.push(bid)
    }
  }
  let n = ids.length()
  for a in 0..<n {
    for b in 0..<(n - 1 - a) {
      if ids[b] > ids[b + 1] {
        let tmp = ids[b]
        ids[b] = ids[b + 1]
        ids[b + 1] = tmp
      }
    }
  }
  ids
}

///|
/// project 画板 id → 原稿画板 do_objectID。
/// 按 `sk_board_<n>` 与原稿页内 artboard 出现序配对（与导入侧一致）。
/// 整页导入板没有原稿 artboard 对象，不回填——flow destination 回退 hash。
fn sk_patch_board_object_ids(
  archive : SketchArchive,
  page_files : Array[String],
  imported : Map[Int, String],
) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  let mut idx = 0
  for file in page_files.iter() {
    let page = match archive.json(file) {
      Ok(j) => j
      Err(_) => continue
    }
    let layers = sk_jarr(page, "layers")
    let mut found = false
    for layer in layers.iter() {
      if !sk_layer_is_artboard(layer) {
        continue
      }
      found = true
      match imported.get(idx) {
        Some(bid) => {
          let oid = sk_jstr(layer, "do_objectID")
          if oid != "" {
            out.set(bid, oid)
          }
        }
        None => ()
      }
      idx = idx + 1
    }
    if !found && layers.length() > 0 {
      match imported.get(idx) {
        Some(_) => idx = idx + 1
        None => ()
      }
    }
  }
  out
}

///|
/// R12：把原稿归档里全部页/层 do_objectID 登记进导出账本（原稿层补丁回写
/// 保留原 JSON 的 oid；用尾随物化节点不得复用这些 oid）。
fn sk_seed_archive_oids_walk(j : @json.Json, ledger : SkOidLedger) -> Unit {
  let oid = sk_jstr(j, "do_objectID")
  if oid != "" {
    ledger.add(oid)
  }
  for child in sk_jarr(j, "layers").iter() {
    sk_seed_archive_oids_walk(child, ledger)
  }
}

///|
fn sk_seed_archive_oids(
  archive : SketchArchive,
  page_files : Array[String],
  ledger : SkOidLedger,
) -> Unit {
  match archive.json("document.json") {
    Ok(doc) => {
      let d_oid = sk_jstr(doc, "do_objectID")
      if d_oid != "" {
        ledger.add(d_oid)
      }
    }
    Err(_) => ()
  }
  for file in page_files.iter() {
    match archive.json(file) {
      Ok(page) => sk_seed_archive_oids_walk(page, ledger)
      Err(_) => ()
    }
  }
}

///|
fn sk_patch_page_ref_stem(file : String) -> String {
  if file.has_suffix(".json") {
    file[0:file.length() - 5].to_owned()
  } else {
    file
  }
}

///|
fn sk_patch_page_ref(stem : String) -> @json.Json {
  @json.Json::object(
    Map([
      ("_class", @json.Json::string("MSJSONFileReference")),
      ("_ref_class", @json.Json::string("MSImmutablePage")),
      ("_ref", @json.Json::string(stem)),
    ]),
  )
}

///|
/// 原稿 → 补丁回写字节。导入板按 `sk_board_<n>` 与原稿画板序号配对；
/// 非导入板（Agent 新建）追加到 safe 页（或新建 Extras 页），不会打乱
/// 原稿配对。
pub fn sketch_patch_export(
  original : Bytes,
  project : Project,
  entry_board~ : String = "",
) -> Result[SketchPatchResult, String] {
  if project.artboards.length() == 0 {
    return Err("sketch_no_artboards")
  }
  let archive = match SketchArchive::open(original) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let warnings : Array[String] = []
  let lossy : Array[String] = []
  // 显式入口板：未知板告警后回退「保留原稿标记」
  let explicit_entry : String = if entry_board != "" {
    if project.artboards.contains(entry_board) {
      entry_board
    } else {
      warnings.push("sketch_entry_board_unknown: " + entry_board)
      ""
    }
  } else {
    ""
  }
  // 原稿已有 isFlowHome（板 id 由导入配对给出）
  let mut preserved_entry = ""
  // counters: updated / added / removed
  let counters : Array[Int] = [0, 0, 0]
  let imported = sk_patch_imported_boards(project)
  let used : Map[String, Bool] = Map([])
  let page_files = sk_page_files(archive, warnings)
  if page_files.length() == 0 {
    return Err("sketch_no_pages")
  }
  let board_object_ids = sk_patch_board_object_ids(archive, page_files, imported)
  // R12：补丁物化路径（新增层/展开子层/新增板）的 oid 账本：先登记原稿
  // 归档全部 do_objectID，物化节点 raw sketch_oid 与之冲突时回落派生 UUID，
  // 保持归档内 do_objectID 唯一。
  let oid_ledger = SkOidLedger::new()
  sk_seed_archive_oids(archive, page_files, oid_ledger)
  let patched : Map[String, String] = Map([])
  // 新增节点的图片字节：先以原稿 images/ 条目占名，避免生成名与原稿重名；
  // 只有 image_order 里的（本次新生成）条目会追加进归档。
  let images : Map[String, Bytes] = Map([])
  for name in archive.names.iter() {
    if name.has_prefix("images/") {
      match archive.entries.get(name) {
        Some(b) => images.set(name[7:].to_owned(), b)
        None => ()
      }
    }
  }
  let image_order : Array[String] = []
  let mut artboard_index = 0
  // 非导入板追加目标：页内已有 artboard，或页为空（无图层）。整页导入
  // 页面（非空且无 artboard）不安全，symbols-only 页也不接收新增板。
  let mut target_page_file = ""
  let mut target_page_id = ""
  let mut target_page_name = ""
  let mut new_page_file = ""
  for file in page_files.iter() {
    let page = match archive.json(file) {
      Ok(j) => j
      Err(e) => {
        warnings.push(e)
        continue
      }
    }
    let page_id = sk_jstr(page, "do_objectID")
    let page_name = sk_jstr(page, "name", fallback="Page")
    let m = sk_patch_obj_copy(Some(page))
    let out : Array[@json.Json] = []
    let mut found_artboard = false
    for layer in sk_jarr(page, "layers").iter() {
      if !sk_layer_is_artboard(layer) {
        out.push(layer)
        continue
      }
      found_artboard = true
      let bid_opt = imported.get(artboard_index)
      artboard_index = artboard_index + 1
      match bid_opt {
        Some(bid) => {
          used.set(bid, true)
          if preserved_entry == "" &&
            sk_jbool(layer, "isFlowHome", fallback=false) {
            preserved_entry = bid
          }
          out.push(
            sk_patch_artboard(
              project,
              bid,
              board_object_ids,
              layer,
              images,
              image_order,
              counters,
              warnings,
              lossy,
              explicit_entry,
              oid_ledger,
            ),
          )
        }
        None => counters[2] = counters[2] + sk_patch_original_artboard_count(layer)
      }
    }
    // 整页导入（无 artboard 且有图层）的板：导入时整页作为一块隐式画板，
    // 补丁按同一序号配对，把根层原地写回页面 layers（无板 frame/背景，
    // 页面未知字段保留）。空页在导入侧不建板，这里也不消耗序号。
    if !found_artboard && sk_jarr(page, "layers").length() > 0 {
      // symbols-only 页是符号定义页，不是可编辑画板：配对占位但保持原稿
      // 字节不动（新增板也不会追加到该页，见 target_page_file 规则）。
      let page_layers = sk_jarr(page, "layers")
      let mut symbols_only = page_layers.length() > 0
      let mut has_master = false
      for l in page_layers.iter() {
        if sk_jclass(l) == "symbolMaster" {
          has_master = true
        } else {
          symbols_only = false
        }
      }
      match imported.get(artboard_index) {
        Some(bid) => {
          used.set(bid, true)
          artboard_index = artboard_index + 1
          if !symbols_only && !has_master {
            match project.artboards.get(bid) {
              Some(ab) =>
                if !ab.doc.nodes.contains(ab.doc.root_id) {
                  warnings.push(
                    "sketch_patch_page_without_artboard: " + page_name,
                  )
                } else {
                  let flow_map = sk_patch_flow_map(
                    project,
                    bid,
                    board_object_ids,
                    lossy,
                  )
                  let layers = sk_patch_root_layers(
                    project,
                    ab,
                    bid,
                    page,
                    flow_map,
                    images,
                    image_order,
                    counters,
                    warnings,
                    lossy,
                    oid_ledger,
                  )
                  m.set("layers", @json.Json::array(layers))
                }
              None =>
                warnings.push("sketch_patch_page_without_artboard: " + page_name)
            }
          } else if has_master {
            // 混合页含 symbolMaster：导入已摊平定义点，补丁不能把定义
            // 扁平化成普通图层，整页保持原稿。
            warnings.push("sketch_patch_page_without_artboard: " + page_name)
          }
        }
        None =>
          warnings.push("sketch_patch_page_without_artboard: " + page_name)
      }
    }
    m.set("layers", @json.Json::array(out))
    patched.set(file, @json.Json::object(m).stringify())
    if found_artboard || sk_jarr(page, "layers").length() == 0 {
      target_page_file = file
      target_page_id = page_id
      target_page_name = page_name
    }
  }
  // 非导入板（Agent 新建）追加到最后一个 safe 页；没有 safe 页时新建
  // MoonViz Extras 页，不会把画板塞进 symbols-only 页。
  let extras = sk_patch_extra_boards(project, used)
  let page_added : Array[(String, String)] = []
  if extras.length() > 0 {
    if target_page_file == "" {
      // 重建 document.pages 为「当前 page_files 全量 + 新页」：pages 缺失/
      // 为空时 sk_page_files 靠扫描回退，只写一个新 ref 会让再导入丢原页。
      let page_id = sk_ledger_derive_uuid(oid_ledger, "patch:extras-page")
      new_page_file = "pages/" + page_id + ".json"
      target_page_file = new_page_file
      target_page_id = page_id
      target_page_name = "MoonViz Extras"
      let frame_j = @json.parse(sk_frame_json(0.0, 0.0, 0.0, 0.0)) catch {
        _ => @json.Json::empty_object()
      }
      let page_j = @json.Json::object(
        Map([
          ("_class", @json.Json::string("page")),
          ("do_objectID", @json.Json::string(page_id)),
          ("name", @json.Json::string(target_page_name)),
          ("frame", frame_j),
          ("hasClickThrough", @json.Json::boolean(true)),
          ("isVisible", @json.Json::boolean(true)),
          ("layers", @json.Json::array([])),
        ]),
      )
      patched.set(target_page_file, page_j.stringify())
      match archive.json("document.json") {
        Ok(docj) => {
          let dm = sk_patch_obj_copy(Some(docj))
          let refs : Array[@json.Json] = []
          for pf in page_files.iter() {
            refs.push(sk_patch_page_ref(sk_patch_page_ref_stem(pf)))
          }
          refs.push(sk_patch_page_ref(sk_patch_page_ref_stem(new_page_file)))
          dm.set("pages", @json.Json::array(refs))
          patched.set("document.json", @json.Json::object(dm).stringify())
        }
        Err(e) => warnings.push("sketch_patch_document_pages: " + e)
      }
    }
    let pj = @json.parse(patched.get(target_page_file).unwrap()) catch {
      _ => @json.Json::null()
    }
    let m = sk_patch_obj_copy(Some(pj))
    let layers = sk_jarr(pj, "layers")
    let out : Array[@json.Json] = []
    let mut max_right = 0.0
    for l in layers.iter() {
      out.push(l)
      if sk_layer_is_artboard(l) {
        match sk_patch_value(l, "frame") {
          Some(f) => {
            let right = sk_jnum(f, "x", fallback=0.0) +
              sk_jnum(f, "width", fallback=0.0)
            if right > max_right {
              max_right = right
            }
          }
          None => ()
        }
      }
    }
    for bid in extras.iter() {
      let ab = project.artboards.get(bid).unwrap()
      let dummy : Array[Int] = [0]
      let (uuid, fresh) = sk_export_artboard(
        project,
        bid,
        max_right + 100.0,
        board_object_ids,
        images,
        image_order,
        warnings,
        lossy,
        dummy,
        bid == explicit_entry,
        oid_ledger=Some(oid_ledger),
      )
      let parsed = @json.parse(fresh) catch {
        _ => @json.Json::null()
      }
      out.push(parsed)
      page_added.push((uuid, ab.name))
      max_right = max_right + ab.width + 100.0
      let board_count = sk_patch_project_count(ab.doc, ab.doc.root_id)
      counters[1] = counters[1] + (if board_count > 0 { board_count } else { 1 })
    }
    m.set("layers", @json.Json::array(out))
    patched.set(target_page_file, @json.Json::object(m).stringify())
  }
  // meta：把新增画板登记进 pagesAndArtboards（新页同样登记）
  let mut meta_out : String? = None
  if page_added.length() > 0 && target_page_id != "" {
    match archive.json("meta.json") {
      Ok(meta) => {
        let m = sk_patch_obj_copy(Some(meta))
        let pa = sk_patch_field_obj(m, "pagesAndArtboards")
        let entry = sk_patch_field_obj(pa, target_page_id)
        if entry.is_empty() {
          entry.set("name", @json.Json::string(target_page_name))
        }
        let arts = sk_patch_field_obj(entry, "artboards")
        for pair in page_added.iter() {
          let (uuid, name) = pair
          arts.set(
            uuid,
            @json.Json::object(Map([("name", @json.Json::string(name))])),
          )
        }
        entry.set("artboards", @json.Json::object(arts))
        pa.set(target_page_id, @json.Json::object(entry))
        m.set("pagesAndArtboards", @json.Json::object(pa))
        meta_out = Some(@json.Json::object(m).stringify())
      }
      Err(e) => warnings.push("sketch_patch_meta_missing: " + e)
    }
  }
  // 重组归档：按原条目序，只替换改过的条目
  let entries : Array[(String, Bytes)] = []
  for name in archive.names.iter() {
    if name == "meta.json" {
      match meta_out {
        Some(s) => entries.push((name, @utf8.encode(s)))
        None =>
          match archive.entries.get(name) {
            Some(b) => entries.push((name, b))
            None => ()
          }
      }
    } else {
      match patched.get(name) {
        Some(s) => entries.push((name, @utf8.encode(s)))
        None =>
          match archive.entries.get(name) {
            Some(b) => entries.push((name, b))
            None => ()
          }
      }
    }
  }
  // 新增 page 文件不在原归档条目序中：补在 meta/images 之前。
  if new_page_file != "" {
    match patched.get(new_page_file) {
      Some(s) => entries.push((new_page_file, @utf8.encode(s)))
      None => ()
    }
  }
  // 新增节点的图片字节：名字生成时已避开原稿 images/ 重名，按生成序追加
  for name in image_order.iter() {
    match images.get(name) {
      Some(b) => entries.push(("images/" + name, b))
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
    updated: counters[0],
    added: counters[1],
    removed: counters[2],
    warnings,
    lossy,
    entry_board: if explicit_entry != "" { explicit_entry } else { preserved_entry },
  })
}
