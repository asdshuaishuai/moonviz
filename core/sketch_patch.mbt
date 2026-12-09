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
  ",\"warnings\":[" +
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
fn sk_patch_color(hex : String) -> @json.Json {
  match sk_hex_rgb(hex) {
    Some(rgb) => {
      let (r, g, b) = rgb
      @json.Json::object(
        Map([
          ("_class", @json.Json::string("color")),
          ("alpha", @json.Json::number(1.0)),
          ("red", @json.Json::number(r.to_double() / 255.0)),
          ("green", @json.Json::number(g.to_double() / 255.0)),
          ("blue", @json.Json::number(b.to_double() / 255.0)),
        ]),
      )
    }
    None => @json.Json::null()
  }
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
fn sk_patch_style(
  layer : @json.Json,
  node : Node,
  lossy : Array[String],
) -> @json.Json {
  let old = match sk_jobj(layer, "style") {
    Some(s) => s
    None => @json.Json::empty_object()
  }
  let m = sk_patch_obj_copy(Some(old))
  // 填色：只覆盖实色；原稿是渐变时保留渐变并上报（避免丢特性）
  let fills = sk_jarr(old, "fills")
  let new_fills : Array[@json.Json] = []
  if node.style.fill != "none" {
    if fills.length() > 0 {
      let f0 = sk_patch_obj_copy(Some(fills[0]))
      let ft = sk_jnum(fills[0], "fillType", fallback=0.0)
      if ft == 0.0 {
        f0.set("color", sk_patch_color(node.style.fill))
        f0.set("isEnabled", @json.Json::boolean(true))
      } else {
        lossy.push("sketch_patch_gradient_kept: " + node.name)
      }
      new_fills.push(@json.Json::object(f0))
      for i in 1..<fills.length() {
        new_fills.push(fills[i])
      }
    } else {
      new_fills.push(
        @json.Json::object(
          Map([
            ("_class", @json.Json::string("fill")),
            ("isEnabled", @json.Json::boolean(true)),
            ("fillType", @json.Json::number(0.0)),
            ("color", sk_patch_color(node.style.fill)),
          ]),
        ),
      )
    }
  }
  m.set("fills", @json.Json::array(new_fills))
  // 描边
  let borders = sk_jarr(old, "borders")
  let new_borders : Array[@json.Json] = []
  if node.style.stroke != "none" && node.style.stroke_width > 0.0 {
    if borders.length() > 0 {
      let b0 = sk_patch_obj_copy(Some(borders[0]))
      b0.set("color", sk_patch_color(node.style.stroke))
      b0.set("thickness", @json.Json::number(node.style.stroke_width))
      b0.set("isEnabled", @json.Json::boolean(true))
      new_borders.push(@json.Json::object(b0))
      for i in 1..<borders.length() {
        new_borders.push(borders[i])
      }
    } else {
      new_borders.push(
        @json.Json::object(
          Map([
            ("_class", @json.Json::string("border")),
            ("isEnabled", @json.Json::boolean(true)),
            ("fillType", @json.Json::number(0.0)),
            ("position", @json.Json::number(1.0)),
            ("thickness", @json.Json::number(node.style.stroke_width)),
            ("color", sk_patch_color(node.style.stroke)),
          ]),
        ),
      )
    }
  }
  m.set("borders", @json.Json::array(new_borders))
  // 透明度
  let ctx = sk_patch_field_obj(m, "contextSettings")
  ctx.set("opacity", @json.Json::number(node.style.opacity))
  m.set("contextSettings", @json.Json::object(ctx))
  @json.Json::object(m)
}

///|
/// 文本：字符串 / 字号 / 颜色 / 对齐；未知属性（字体名、字距等）保留。
fn sk_patch_text(layer : @json.Json, node : Node) -> Map[String, @json.Json] {
  let m = sk_patch_obj_copy(Some(layer))
  m.set("name", @json.Json::string(node.name))
  match sk_jobj(layer, "attributedString") {
    Some(astr_j) => {
      let astr = sk_patch_obj_copy(Some(astr_j))
      astr.set("string", @json.Json::string(node.text))
      let attrs = sk_jarr(astr_j, "attributes")
      if attrs.length() > 0 {
        let a0 = sk_patch_obj_copy(Some(attrs[0]))
        a0.set("length", @json.Json::number(node.text.length().to_double()))
        let inner = sk_patch_field_obj(a0, "attributes")
        let font = sk_patch_field_obj(inner, "MSAttributedStringFontAttribute")
        let fattrs = sk_patch_field_obj(font, "attributes")
        fattrs.set("size", @json.Json::number(node.style.font_size))
        font.set("attributes", @json.Json::object(fattrs))
        inner.set("MSAttributedStringFontAttribute", @json.Json::object(font))
        inner.set(
          "MSAttributedStringColorAttribute",
          sk_patch_color(node.style.text_color),
        )
        let para = sk_patch_field_obj(inner, "paragraphStyle")
        let align = if node.style.text_align == "center" {
          2.0
        } else if node.style.text_align == "right" {
          1.0
        } else {
          0.0
        }
        para.set("alignment", @json.Json::number(align))
        inner.set("paragraphStyle", @json.Json::object(para))
        a0.set("attributes", @json.Json::object(inner))
        let out : Array[@json.Json] = [@json.Json::object(a0)]
        for i in 1..<attrs.length() {
          out.push(attrs[i])
        }
        astr.set("attributes", @json.Json::array(out))
      }
      m.set("attributedString", @json.Json::object(astr))
    }
    None => ()
  }
  m
}

///|
fn sk_patch_layer(
  doc : Document,
  rects : Map[String, Rect],
  parent_id : String,
  layer : @json.Json,
  board_id : String,
  seen : Map[String, Bool],
  counters : Array[Int],
  warnings : Array[String],
  lossy : Array[String],
) -> @json.Json? {
  let oid = sk_jstr(layer, "do_objectID")
  let nid = if oid == "" {
    ""
  } else {
    sanitize_id("sk_" + oid)
  }
  let node : Node? = if nid == "" {
    None
  } else {
    doc.nodes.get(nid)
  }
  match node {
    None => {
      // 原稿图层在当前 Project 中已删除（或从未映射）
      counters[2] = counters[2] + 1
      None
    }
    Some(n) => {
      seen.set(nid, true)
      counters[0] = counters[0] + 1
      let is_text = match n.kind {
        Text => true
        _ => false
      }
      let m = if is_text {
        sk_patch_text(layer, n)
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
      if sk_jclass(layer) == "rectangle" || sk_jclass(layer) == "shapeGroup" {
        m.set("fixedRadius", @json.Json::number(n.style.corner_radius))
      }
      m.set("style", sk_patch_style(layer, n, lossy))
      // 容器递归；shapeGroup 的子路径未导入，不递归
      if sk_jclass(layer) == "group" {
        let children = sk_jarr(layer, "layers")
        let out : Array[@json.Json] = []
        for child in children.iter() {
          match sk_patch_layer(
            doc,
            rects,
            nid,
            child,
            board_id,
            seen,
            counters,
            warnings,
            lossy,
          ) {
            Some(j) => out.push(j)
            None => ()
          }
        }
        // 新增节点：Project 中存在、原稿没有的 child
        for cid in n.children.iter() {
          if seen.get(cid) is None {
            let dummy : Array[Int] = [0]
            let fresh = sk_export_node(
              doc,
              cid,
              board_id,
              Map([]),
              Map([]),
              [],
              warnings,
              lossy,
              dummy,
            )
            let parsed = @json.parse(fresh) catch {
              _ => @json.Json::null()
            }
            out.push(parsed)
            counters[1] = counters[1] + 1
          }
        }
        m.set("layers", @json.Json::array(out))
      }
      Some(@json.Json::object(m))
    }
  }
}

///|
fn sk_patch_artboard(
  project : Project,
  bid : String,
  layer : @json.Json,
  counters : Array[Int],
  warnings : Array[String],
  lossy : Array[String],
) -> @json.Json {
  let ab = project.artboards.get(bid).unwrap()
  let m = sk_patch_obj_copy(Some(layer))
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
  match sk_hex_rgb(root.style.fill) {
    Some(_) => {
      m.set("hasBackgroundColor", @json.Json::boolean(true))
      m.set("backgroundColor", sk_patch_color(root.style.fill))
      m.set("includeBackgroundColorInExport", @json.Json::boolean(true))
    }
    None => {
      m.set("hasBackgroundColor", @json.Json::boolean(false))
      m.set("includeBackgroundColorInExport", @json.Json::boolean(false))
    }
  }
  let rects = solve(ab.doc).rects
  let seen : Map[String, Bool] = Map([])
  let out : Array[@json.Json] = []
  for child in sk_jarr(layer, "layers").iter() {
    match sk_patch_layer(
      ab.doc,
      rects,
      ab.doc.root_id,
      child,
      bid,
      seen,
      counters,
      warnings,
      lossy,
    ) {
      Some(j) => out.push(j)
      None => ()
    }
  }
  counters[0] = counters[0] + 1
  for cid in root.children.iter() {
    if seen.get(cid) is None {
      let dummy : Array[Int] = [0]
      let fresh = sk_export_node(
        ab.doc,
        cid,
        bid,
        Map([]),
        Map([]),
        [],
        warnings,
        lossy,
        dummy,
      )
      let parsed = @json.parse(fresh) catch {
        _ => @json.Json::null()
      }
      out.push(parsed)
      counters[1] = counters[1] + 1
    }
  }
  m.set("layers", @json.Json::array(out))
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
/// 原稿 → 补丁回写字节。导入板按 `sk_board_<n>` 与原稿画板序号配对；
/// 非导入板（Agent 新建）追加到最后一页，不会打乱原稿配对。
pub fn sketch_patch_export(
  original : Bytes,
  project : Project,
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
  // counters: updated / added / removed
  let counters : Array[Int] = [0, 0, 0]
  let imported = sk_patch_imported_boards(project)
  let used : Map[String, Bool] = Map([])
  let page_files = sk_page_files(archive, warnings)
  if page_files.length() == 0 {
    return Err("sketch_no_pages")
  }
  let patched : Map[String, String] = Map([])
  let mut artboard_index = 0
  let mut last_page_file = ""
  let mut last_page_id = ""
  let mut last_page_name = ""
  let mut last_page_added : Array[(String, String)] = []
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
          out.push(
            sk_patch_artboard(project, bid, layer, counters, warnings, lossy),
          )
        }
        None => counters[2] = counters[2] + 1
      }
    }
    // 整页导入（无 artboard）的板：不原地改写，报缺口并占位
    if !found_artboard {
      match imported.get(artboard_index) {
        Some(bid) => {
          used.set(bid, true)
          artboard_index = artboard_index + 1
        }
        None => ()
      }
      warnings.push("sketch_patch_page_without_artboard: " + page_name)
    }
    m.set("layers", @json.Json::array(out))
    patched.set(file, @json.Json::object(m).stringify())
    last_page_file = file
    last_page_id = page_id
    last_page_name = page_name
    last_page_added = []
  }
  // 非导入板（Agent 新建）追加到最后一页
  let extras = sk_patch_extra_boards(project, used)
  if extras.length() > 0 && last_page_file != "" {
    let pj = @json.parse(patched.get(last_page_file).unwrap()) catch {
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
        Map([]),
        [],
        warnings,
        lossy,
        dummy,
      )
      let parsed = @json.parse(fresh) catch {
        _ => @json.Json::null()
      }
      out.push(parsed)
      last_page_added.push((uuid, ab.name))
      max_right = max_right + ab.width + 100.0
      counters[1] = counters[1] + 1
    }
    m.set("layers", @json.Json::array(out))
    patched.set(last_page_file, @json.Json::object(m).stringify())
  }
  // meta：把新增画板登记进 pagesAndArtboards
  let mut meta_out : String? = None
  if last_page_added.length() > 0 && last_page_id != "" {
    match archive.json("meta.json") {
      Ok(meta) => {
        let m = sk_patch_obj_copy(Some(meta))
        let pa = sk_patch_field_obj(m, "pagesAndArtboards")
        let entry = sk_patch_field_obj(pa, last_page_id)
        if entry.is_empty() {
          entry.set("name", @json.Json::string(last_page_name))
        }
        let arts = sk_patch_field_obj(entry, "artboards")
        for pair in last_page_added.iter() {
          let (uuid, name) = pair
          arts.set(
            uuid,
            @json.Json::object(Map([("name", @json.Json::string(name))])),
          )
        }
        entry.set("artboards", @json.Json::object(arts))
        pa.set(last_page_id, @json.Json::object(entry))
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
  })
}
