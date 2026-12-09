/// Sketch 导入（docs/14）：page/artboard/group/text/rect/image/flow → Project。
/// Sketch 是适配器，不是第二事实源；导入结果仍是 .mbt.md 可承载的 Project。

///|
pub(all) struct SketchImportResult {
  project : Project
  boards : Int
  nodes : Int
  texts : Int
  images : Int
  warnings : Array[String]
  lossy : Array[String]
  device_classes : Array[String]
}

///|
struct SkBoardInput {
  page_name : String
  board_name : String
  layer : @json.Json
  object_id : String
  bid : String
  width : Double
  height : Double
}

///|
fn sk_device_class_for(width : Double, height : Double) -> String {
  if width <= 500.0 && height <= 600.0 {
    "wear"
  } else if width < 600.0 {
    "mobile"
  } else if width < 1200.0 {
    "wide"
  } else {
    "pc"
  }
}

///|
fn sk_push_unique(arr : Array[String], v : String) -> Unit {
  for x in arr.iter() {
    if x == v {
      return
    }
  }
  arr.push(v)
}

///|
fn sk_page_files(archive : SketchArchive, warnings : Array[String]) -> Array[String] {
  let out : Array[String] = []
  match archive.json("document.json") {
    Err(e) => {
      warnings.push(e)
      []
    }
    Ok(doc) => {
      for r in sk_jarr(doc, "pages").iter() {
        let ref = sk_jstr(r, "_ref")
        if ref != "" {
          let file = if ref.has_suffix(".json") {
            ref
          } else {
            ref + ".json"
          }
          if archive.has(file) {
            out.push(file)
          } else {
            warnings.push("sketch_page_missing: " + file)
          }
        }
      }
      if out.length() == 0 {
        // document.pages 缺失/无效：回退扫描 pages/*.json
        for name in archive.names.iter() {
          if name.starts_with("pages/") && name.has_suffix(".json") {
            out.push(name)
          }
        }
      }
      out
    }
  }
}

///|
fn sk_layer_is_artboard(layer : @json.Json) -> Bool {
  sk_jclass(layer) == "artboard"
}

///|
fn sk_import_node_id(doc : Document, name : String) -> String {
  let base = if name == "" { "n" } else { sanitize_id(name) }
  let mut id = base
  let mut i = 1
  while doc.nodes.contains(id) {
    id = base + "_" + i.to_string()
    i = i + 1
  }
  id
}

///|
fn sk_import_layer(
  archive : SketchArchive,
  doc : Document,
  layer : @json.Json,
  parent : String,
  board_id : String,
  object_map : Map[String, String],
  flows : Array[(String, String, String)],
  warnings : Array[String],
  lossy : Array[String],
  counters : Array[Int],
) -> String? {
  let cls = sk_jclass(layer)
  let (x, y, w, h) = sk_frame(layer)
  let name = sk_layer_name(layer, cls)
  let nid = sk_import_node_id(doc, "n_" + doc.nodes.length().to_string())
  let kind = match cls {
    "text" => Text
    "bitmap" => Image
    "rectangle" | "oval" | "shapeGroup" | "shapePath" | "line" | "triangle" |
    "polygon" | "star" => Rect
    _ => Group
  }
  let mut style = sk_layer_style(layer)
  let mut text = ""
  if cls == "text" {
    text = sk_text_string(layer)
    let fs = sk_text_font_size(layer)
    style = {
      ..style,
      font_size: fs,
      text_color: sk_text_color(layer),
      text_align: sk_text_align(layer),
      font_weight: sk_text_weight(layer),
    }
    counters[1] = counters[1] + 1
  } else if cls == "oval" {
    let r = if w < h { w / 2.0 } else { h / 2.0 }
    style = { ..style, corner_radius: r, }
  } else if cls == "rectangle" || cls == "shapeGroup" {
    let radius = sk_jnum(layer, "fixedRadius", fallback=0.0)
    if radius > 0.0 {
      style = { ..style, corner_radius: radius, }
    }
    if cls == "shapeGroup" && sk_jarr(layer, "layers").length() > 0 {
      lossy.push("shapeGroup 子路径按外接框降级：" + name)
    }
  } else if cls == "bitmap" {
    let ref = match sk_jobj(layer, "image") {
      Some(img) => sk_jstr(img, "_ref")
      None => ""
    }
    if ref != "" {
      match archive.bytes(ref) {
        Some(bytes) => {
          let ext = if ref.has_suffix(".png") {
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
          text = "data:image/" +
            ext +
            ";base64," +
            @base64.encode(bytes.exact_view())
          counters[2] = counters[2] + 1
        }
        None => warnings.push("sketch_image_missing: " + ref)
      }
    } else {
      warnings.push("sketch_image_ref_missing: " + name)
    }
  } else if cls == "symbolInstance" || cls == "symbolMaster" {
    lossy.push("symbol 摊平为 Group：" + name)
  } else if cls != "group" && cls != "artboard" && cls != "page" {
    lossy.push("未知图层降级为 Group/Rect：" + cls + " " + name)
  }
  let node = {
    ..Node::make(nid, kind),
    name,
    width: Fixed(if w > 0.0 { w } else { 100.0 }),
    height: Fixed(if h > 0.0 { h } else { 100.0 }),
    x: Fixed(x),
    y: Fixed(y),
    style,
    text,
  }
  if !doc.insert_node(node, parent) {
    warnings.push("sketch_node_insert_failed: " + name)
    return None
  }
  counters[0] = counters[0] + 1
  // flow：源节点的 tap 去向
  match sk_jobj(layer, "flow") {
    Some(flow) => {
      let dest = sk_jstr(flow, "destinationArtboardID")
      if dest != "" {
        match object_map.get(dest) {
          Some(to) => flows.push((board_id, to, nid))
          None => warnings.push("sketch_flow_dest_unknown: " + dest)
        }
      }
    }
    None => ()
  }
  // 递归子层：Group/未知容器保留层级；Rect/Bitmap/Text 不吸收子层
  // （shapeGroup 的自由路径按外接框降级，已在上面记 lossy）。
  let recurse = match kind {
    Group => true
    _ => false
  }
  if recurse {
    for child in sk_jarr(layer, "layers").iter() {
      let _ = sk_import_layer(
        archive,
        doc,
        child,
        nid,
        board_id,
        object_map,
        flows,
        warnings,
        lossy,
        counters,
      )
    }
  }
  Some(nid)
}

///|
/// 打开 .sketch 字节并导入为 Project。
pub fn sketch_import(data : Bytes) -> Result[SketchImportResult, String] {
  let archive = match SketchArchive::open(data) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let warnings : Array[String] = []
  let lossy : Array[String] = []
  let device_classes : Array[String] = []
  if archive.format_version > 123 {
    warnings.push(
      "sketch_format_newer: " +
      archive.format_version.to_string() +
      "（只读尽力解析）",
    )
  } else if archive.format_version == 0 {
    warnings.push("sketch_format_missing: meta.version 缺失")
  }
  let page_files = sk_page_files(archive, warnings)
  if page_files.length() == 0 {
    return Err("sketch_no_pages")
  }
  let project = Project::new()
  let boards : Array[SkBoardInput] = []
  let object_map : Map[String, String] = Map([])
  let mut board_index = 0
  // 第一遍：建板 + objectID → board id
  for file in page_files.iter() {
    let page = match archive.json(file) {
      Ok(j) => j
      Err(e) => {
        warnings.push(e)
        continue
      }
    }
    let page_name = sk_jstr(page, "name", fallback="Page")
    let layers = sk_jarr(page, "layers")
    let mut found = false
    for layer in layers.iter() {
      if !sk_layer_is_artboard(layer) {
        continue
      }
      found = true
      let (_, _, w, h) = sk_frame(layer)
      let bw = if w > 0.0 { w } else { 390.0 }
      let bh = if h > 0.0 { h } else { 844.0 }
      let board_name = sk_layer_name(layer, "Artboard")
      let display = if page_name == "" || page_name == "Page 1" {
        board_name
      } else {
        page_name + " / " + board_name
      }
      let bid = "sk_board_" + board_index.to_string()
      board_index = board_index + 1
      let ab = project.create_artboard(name=bid, width=bw, height=bh)
      match project.artboards.get(ab) {
        Some(meta) => project.artboards.set(ab, { ..meta, name: display })
        None => ()
      }
      let object_id = sk_jstr(layer, "do_objectID")
      if object_id != "" {
        object_map.set(object_id, bid)
      }
      boards.push({
        page_name,
        board_name,
        layer,
        object_id,
        bid,
        width: bw,
        height: bh,
      })
      sk_push_unique(device_classes, sk_device_class_for(bw, bh))
    }
    // 页面没有 artboard：整页作为一块板导入
    if !found && layers.length() > 0 {
      let bid = "sk_board_" + board_index.to_string()
      board_index = board_index + 1
      let _ = project.create_artboard(name=bid, width=390.0, height=844.0)
      boards.push({
        page_name,
        board_name: page_name,
        layer: page,
        object_id: "",
        bid,
        width: 390.0,
        height: 844.0,
      })
      sk_push_unique(device_classes, "mobile")
    }
  }
  if boards.length() == 0 {
    return Err("sketch_no_artboards")
  }
  // 第二遍：导入图层 + flow
  let flows : Array[(String, String, String)] = []
  let counters : Array[Int] = [0, 0, 0] // nodes, texts, images
  for b in boards.iter() {
    let meta = match project.artboards.get(b.bid) {
      Some(m) => m
      None => continue
    }
    let doc = meta.doc
    // 画板背景
    if sk_jbool(b.layer, "hasBackgroundColor", fallback=false) {
      match sk_jobj(b.layer, "backgroundColor") {
        Some(c) => {
          let fill = sk_color_hex(c)
          let _ = doc.update_node(doc.root_id, fn(n) {
            { ..n, style: { ..n.style, fill, } }
          })
        }
        None => ()
      }
    }
    let layers = if sk_layer_is_artboard(b.layer) {
      sk_jarr(b.layer, "layers")
    } else {
      sk_jarr(b.layer, "layers")
    }
    for layer in layers.iter() {
      let _ = sk_import_layer(
        archive,
        doc,
        layer,
        doc.root_id,
        b.bid,
        object_map,
        flows,
        warnings,
        lossy,
        counters,
      )
    }
  }
  for f in flows.iter() {
    let (from, to, node) = f
    project.flows.push({
      from,
      to,
      trigger: "tap:" + node,
      transition: "push",
    })
  }
  // 逐板布局审计：导入稿不阻断，hard 数随结果上报
  let mut layout_hard = 0
  for b in boards.iter() {
    for issue in layout_audit_document(
      b.bid,
      project.artboards.get(b.bid).unwrap().doc,
    ).iter() {
      if issue.severity == "hard" {
        layout_hard = layout_hard + 1
      }
    }
  }
  if layout_hard > 0 {
    warnings.push("sketch_layout_hard: " + layout_hard.to_string())
  }
  Ok({
    project,
    boards: boards.length(),
    nodes: counters[0],
    texts: counters[1],
    images: counters[2],
    warnings,
    lossy,
    device_classes,
  })
}

///|
/// 导入结果摘要 JSON（inspect / 信封用）。
pub fn sketch_import_summary_json(result : SketchImportResult) -> String {
  let warnings : Array[String] = []
  for w in result.warnings.iter() {
    warnings.push("\"" + json_escape(w) + "\"")
  }
  let lossy : Array[String] = []
  for l in result.lossy.iter() {
    lossy.push("\"" + json_escape(l) + "\"")
  }
  let devices : Array[String] = []
  for d in result.device_classes.iter() {
    devices.push("\"" + json_escape(d) + "\"")
  }
  "{\"ok\":true,\"boards\":" +
  result.boards.to_string() +
  ",\"nodes\":" +
  result.nodes.to_string() +
  ",\"texts\":" +
  result.texts.to_string() +
  ",\"images\":" +
  result.images.to_string() +
  ",\"device_classes\":[" +
  devices.join(",") +
  "],\"warnings\":[" +
  warnings.join(",") +
  "],\"lossy\":[" +
  lossy.join(",") +
  "]}"
}
