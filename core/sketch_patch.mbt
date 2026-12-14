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
  // 填色：只覆盖实色；原稿是渐变/图案时保留并上报（避免丢特性）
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
  } else {
    // 项目 fill=none：未映射的非实底 fill（图案/渐变等）不能静默清空，
    // 原样保留并上报；只有实底被项目置 none 才清空。
    let mut unmapped = false
    for f in fills.iter() {
      if sk_jbool(f, "isEnabled", fallback=true) &&
        sk_jnum(f, "fillType", fallback=0.0) != 0.0 {
        unmapped = true
      }
    }
    if unmapped {
      for f in fills.iter() {
        new_fills.push(f)
      }
      lossy.push("sketch_patch_fill_kept: " + node.name)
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
/// 补丁回写字体名时只处理斜体开关，保留原稿的字族/字重（docs/14 §7.5.4）。
/// 原稿字体名没有 Italic 而 Project 要求斜体时，按 PostScript 习惯补
/// `-Italic` / `Italic`；从斜体改回常规时去掉 `Italic` 后缀。
fn sk_patch_font_name(name : String, style : NodeStyle) -> String {
  let lower = name.to_lower()
  if style.font_style == "italic" {
    if lower.contains("italic") {
      name
    } else if lower.contains("bold") || lower.contains("semibold") {
      name + "Italic"
    } else if name.has_suffix("-") {
      name + "Italic"
    } else {
      name + "-Italic"
    }
  } else if lower.contains("italic") && name.has_suffix("Italic") {
    let base = name[0:name.length() - 6].to_owned()
    if base.has_suffix("-") {
      base[0:base.length() - 1].to_owned()
    } else {
      base
    }
  } else {
    name
  }
}

///|
/// 文本：字符串 / 字号 / 颜色 / 对齐 / 斜体；未知属性（字距等）保留。
fn sk_patch_text(layer : @json.Json, node : Node) -> Map[String, @json.Json] {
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
/// 既有 bitmap 的图片数据回写：按 data URL 内容寻址命名，命中原稿同名即复用；
/// 新字节进 images/image_order，由补丁末尾统一追加 images/ 条目。
fn sk_patch_image_ref(
  node : Node,
  images : Map[String, Bytes],
  image_order : Array[String],
  lossy : Array[String],
) -> @json.Json? {
  match sk_data_url(node.text) {
    Some(pair) => {
      let (bytes, ext) = pair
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
      if node.text != "" {
        lossy.push("sketch_patch_image_no_data: " + node.name)
      }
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
    )
    let parsed = @json.parse(fresh) catch {
      _ => @json.Json::null()
    }
    out.push(parsed)
    counters[1] = counters[1] + sk_patch_project_count(doc, cid)
  }
  m.set("layers", @json.Json::array(out))
  sk_patch_apply_flow(flow_map, m, nid)
  lossy.push("sketch_symbol_detached: " + n.name)
  @json.Json::object(m)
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
  images : Map[String, Bytes],
  image_order : Array[String],
  counters : Array[Int],
  warnings : Array[String],
  lossy : Array[String],
) -> (String, @json.Json)? {
  let oid = sk_jstr(layer, "do_objectID")
  // 无 objectID 时用导入侧同款结构路径锚定，原地回写而不是删除后重发
  let base = if oid == "" {
    sanitize_id("sk_path_" + path)
  } else {
    sanitize_id("sk_" + oid)
  }
  let nid = sk_patch_allocate_id(base, used_ids)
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
          ),
        ))
      }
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
      // 既有 bitmap：Project 改图后重写 image 引用与归档字节
      match n.kind {
        Image => {
          match sk_patch_image_ref(n, images, image_order, lossy) {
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
            images,
            image_order,
            counters,
            warnings,
            lossy,
          ) {
            Some((child_id, j)) => mapped.set(child_id, j)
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
              g.set(
                "_class",
                @json.Json::string("MSImmutableInferredGroupLayout"),
              )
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
      }
      Some((nid, @json.Json::object(m)))
    }
  }
}

///|
fn sk_patch_artboard(
  project : Project,
  bid : String,
  board_object_ids : Map[String, String],
  layer : @json.Json,
  used_ids : Map[String, Bool],
  images : Map[String, Bytes],
  image_order : Array[String],
  counters : Array[Int],
  warnings : Array[String],
  lossy : Array[String],
  entry_board : String,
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
  let mapped : Map[String, @json.Json] = Map([])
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
      images,
      image_order,
      counters,
      warnings,
      lossy,
    ) {
      Some((child_id, j)) => mapped.set(child_id, j)
      None => ()
    }
    idx = idx + 1
  }
  counters[0] = counters[0] + 1
  // 按 Project root.children 顺序发射，回写 reorder；原稿有但 Project 无的
  // 图层已在 sk_patch_layer 中计入 removed，不再输出；新增节点即时导出。
  let out : Array[@json.Json] = []
  for cid in root.children.iter() {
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
        )
        let parsed = @json.parse(fresh) catch {
          _ => @json.Json::null()
        }
        out.push(parsed)
        counters[1] = counters[1] + sk_patch_project_count(ab.doc, cid)
      }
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
/// 原稿 → 补丁回写字节。导入板按 `sk_board_<n>` 与原稿画板序号配对；
/// 非导入板（Agent 新建）追加到最后一页，不会打乱原稿配对。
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
  // 导入侧 ID 分配顺序（重复 do_objectID 的 _1/_2 后缀）在补丁侧重放
  let imported_ids : Map[String, Bool] = Map([])
  let page_files = sk_page_files(archive, warnings)
  if page_files.length() == 0 {
    return Err("sketch_no_pages")
  }
  let board_object_ids = sk_patch_board_object_ids(archive, page_files, imported)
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
              imported_ids,
              images,
              image_order,
              counters,
              warnings,
              lossy,
              explicit_entry,
            ),
          )
        }
        None => counters[2] = counters[2] + sk_patch_original_artboard_count(layer)
      }
    }
    // 整页导入（无 artboard 且有图层）的板：不原地改写，报缺口并占位。
    // 空页在导入侧不建板（sketch_import 仅 layers.length() > 0 时整页建板），
    // 这里同样不消耗序号，否则后续页的 sk_board 配对整体错位、画板被误删。
    if !found_artboard && sk_jarr(page, "layers").length() > 0 {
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
        board_object_ids,
        images,
        image_order,
        warnings,
        lossy,
        dummy,
        bid == explicit_entry,
      )
      let parsed = @json.parse(fresh) catch {
        _ => @json.Json::null()
      }
      out.push(parsed)
      last_page_added.push((uuid, ab.name))
      max_right = max_right + ab.width + 100.0
      let board_count = sk_patch_project_count(ab.doc, ab.doc.root_id)
      counters[1] = counters[1] + (if board_count > 0 { board_count } else { 1 })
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
