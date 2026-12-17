/// 人类视觉编辑（双向同步）：拖拽 / 改尺寸 / 改样式 / 删除。
/// 每个操作都是中间态（场景图）上的一个可序列化补丁，与 Agent 命令
/// 共享同一份表示——编辑器拖拽与 Agent 命令最终都变成这里的调用。
///
/// 拖拽核心语义：栈布局中的节点被拖动 = 脱离自动布局，进入自由层
/// （画布级 Group，主轴 Fixed(0) 不占栈位），与 Figma 拖出 Auto Layout 一致。

///|
/// 自由层节点 id（每个画布一棵）
pub const FREE_LAYER_ID : String = "__free__"

///|
/// 收集子树全部 id（删除用）
fn collect_subtree(doc : Document, id : String, acc : Array[String]) -> Unit {
  acc.push(id)
  match doc.get(id) {
    Some(n) =>
      for c in n.children.iter() {
        collect_subtree(doc, c, acc)
      }
    None => ()
  }
}

///|
/// 解析十进制数（含小数与负号）；非法输入返回 0
pub fn parse_double(s : String) -> Double {
  let mut result = 0.0
  let mut frac = 0.0
  let mut div = 10.0
  let mut seen_dot = false
  let mut neg = false
  let mut started = false
  for c in s.iter() {
    let code = c.to_int()
    if code == 45 && !started {
      neg = true
      started = true
    } else if code >= 48 && code <= 57 {
      if seen_dot {
        frac = frac + (code - 48).to_double() / div
        div = div * 10.0
      } else {
        result = result * 10.0 + (code - 48).to_double()
      }
      started = true
    } else if code == 46 && !seen_dot {
      seen_dot = true
      started = true
    }
  }
  if neg {
    -(result + frac)
  } else {
    result + frac
  }
}

///|
/// 确保画布根部存在自由层 Group（主轴不占位），返回是否新建
fn ensure_free_layer(doc : Document) -> Bool {
  if doc.has(FREE_LAYER_ID) {
    return false
  }
  // 自由层尺寸：按根栈方向，主轴 Fixed(0) 零占位；根无栈则铺满
  let (w, h) : (SizeSpec, SizeSpec) = match doc.get(doc.root_id) {
    Some(rn) =>
      match rn.layout {
        Some(l) =>
          match l.dir {
            Horizontal => (Fixed(0.0), Fill)
            Vertical => (Fill, Fixed(0.0))
          }
        None => (Fill, Fill)
      }
    None => (Fill, Fill)
  }
  let free = {
    ..Node::make(FREE_LAYER_ID, Group),
    name: "Free Layer",
    width: w,
    height: h,
  }
  doc.insert_node(free, doc.root_id)
}

///|
/// 人类拖拽：把节点放到画布绝对坐标 (x, y)。
/// 父容器无栈布局 → 就地改相对坐标；父容器有栈布局 → reparent 到自由层。
pub fn Project::move_node(
  self : Project,
  artboard~ : String,
  node_id~ : String,
  x~ : Double,
  y~ : Double,
) -> Result[String, String] {
  match self.artboards.get(artboard) {
    None => Err("unknown_artboard: \{artboard}")
    Some(ab) => {
      if node_id == ab.doc.root_id {
        return Err("cannot_move_root")
      }
      if node_id == FREE_LAYER_ID {
        return Err("cannot_move_free_layer")
      }
      match ab.doc.get(node_id) {
        None => Err("unknown_node: \{node_id}")
        Some(_n) => {
          let parent = match ab.doc.find_parent(node_id) {
            Some(p) => p
            None => return Err("orphan_node: \{node_id}")
          }
          // 宿主：父无栈 → 父本身；父有栈 → 自由层
          let host : String = match ab.doc.get(parent) {
            Some(pn) =>
              match pn.layout {
                None => parent
                Some(_) => FREE_LAYER_ID
              }
            None => FREE_LAYER_ID
          }
          let detached = host == FREE_LAYER_ID && parent != FREE_LAYER_ID
          if detached {
            let _ = ensure_free_layer(ab.doc)
            let _ = ab.doc.update_node(parent, pn => {
              ..pn,
              children: pn.children.filter(c => c != node_id),
            })
            // children 是数组引用，直接追加即可
            match ab.doc.get(FREE_LAYER_ID) {
              Some(fl) => fl.children.push(node_id)
              None => ()
            }
          }
          // 自由层新建后需重解一次才能拿到宿主矩形
          let layout = solve(ab.doc)
          let (hx, hy) : (Double, Double) = match layout.rect_of(host) {
            Some(r) => (r.x, r.y)
            None => (0.0, 0.0)
          }
          // 与 place 相同的边界策略：节点完整留在画板内容盒内。
          let nw : Double = match _n.width {
            Fixed(v) => v
            _ => 0.0
          }
          let nh : Double = match _n.height {
            Fixed(v) => v
            _ => 0.0
          }
          let safe_x = clamp_coord(x, 0.0, max_coord(ab.width - nw))
          let safe_y = clamp_coord(y, 0.0, max_coord(ab.height - nh))
          let rel_x = safe_x - hx
          let rel_y = safe_y - hy
          let _ = ab.doc.update_node(node_id, n => {
            ..n,
            x: Fixed(rel_x),
            y: Fixed(rel_y),
          })
          self.revision = self.revision + 1
          Ok(
            "{\"ok\":true,\"op\":\"move\",\"node\":\"\{node_id}\",\"x\":\{safe_x},\"y\":\{safe_y},\"host\":\"\{host}\",\"detached\":\{detached}}",
          )
        }
      }
    }
  }
}

///|
/// 文档/工具面使用的长键名 → edit 内部规范键。两种写法都接受，
/// 内部 match 只维护规范键一套落点，避免同义分支漂移。
fn normalize_edit_key(k : String) -> String {
  match k {
    "line_height" => "line"
    "stroke_dash" => "dash"
    "text_align" => "align"
    "font_style" => "italic"
    "font_weight" => "weight"
    _ => k
  }
}

///|
/// update/edit k=v 的合法键词汇表（edit_node 预检的单一事实源）。
/// 此前未识别 key 被静默丢弃仍返回 ok:true/fields:0——typo（如 colr=）
/// 得到成功响应却什么都没改。新增键必须两处同步（match 臂 + 本表），
/// 漏同步会被使用新键的既有测试当场打红。
fn is_edit_key(k : String) -> Bool {
  match k {
    "w"
    | "h"
    | "text"
    | "fill"
    | "text_color"
    | "stroke"
    | "radius"
    | "opacity"
    | "font_size"
    | "weight"
    | "shadow"
    | "rotate"
    | "blur"
    | "blend"
    | "line"
    | "line_height"
    | "tracking"
    | "constraint"
    | "name"
    | "stroke_width"
    | "align"
    | "text_align"
    | "italic"
    | "font_style"
    | "font_weight"
    | "dash"
    | "stroke_dash"
    | "flip"
    | "path"
    | "visible"
    | "width_mode"
    | "height_mode"
    | "x_mode"
    | "y_mode"
    | "layout"
    | "gap"
    | "justify"
    | "padding"
    | "motion" => true
    _ => false
  }
}

///|
/// 节点 kind 的规范名（写错误 path_requires_rect:<kind> 用）。
fn edit_kind_name(kind : NodeKind) -> String {
  match kind {
    Frame => "frame"
    Group => "group"
    Rect => "rect"
    Text => "text"
    Image => "image"
  }
}

///|
/// update 词表中的数值字段（R2：严格整串解析，不允许前缀解析）。
fn edit_is_numeric_key(k : String) -> Bool {
  match k {
    "w"
    | "h"
    | "radius"
    | "opacity"
    | "font_size"
    | "rotate"
    | "blur"
    | "line"
    | "tracking"
    | "stroke_width"
    | "gap"
    | "padding" => true
    _ => false
  }
}

///|
/// 路径串归一（R1/R4）：trim 后空或 "none" 清除 → ""。
fn edit_normalize_path(raw : String) -> String {
  let t = raw.trim().to_owned()
  if t == "" || t == "none" {
    ""
  } else {
    t
  }
}

///|
/// 按 kvs 顺序计算最终宽/高规格（R6 零尺寸与同批 w/h+path 判定用）。
fn edit_final_size_spec(
  initial : SizeSpec,
  kvs : Array[(String, String)],
  is_width : Bool,
) -> SizeSpec {
  let mut spec = initial
  for kv in kvs.iter() {
    let (raw_k, v) = kv
    let k = normalize_edit_key(raw_k)
    if is_width {
      match k {
        "w" =>
          spec = match v {
            "fill" => Fill
            "hug" => Hug
            _ =>
              match vec_number_parse(v) {
                Some(d) => Fixed(d)
                None => spec
              }
          }
        "width_mode" =>
          match v {
            "hug" => spec = Hug
            "fill" => spec = Fill
            _ => ()
          }
        _ => ()
      }
    } else {
      match k {
        "h" =>
          spec = match v {
            "fill" => Fill
            "hug" => Hug
            _ =>
              match vec_number_parse(v) {
                Some(d) => Fixed(d)
                None => spec
              }
          }
        "height_mode" =>
          match v {
            "hug" => spec = Hug
            "fill" => spec = Fill
            _ => ()
          }
        _ => ()
      }
    }
  }
  spec
}

///|
/// fields 计数（R4 共享校验器拆分后保留 edit_node 信封 fields 语义）：
/// 与 apply 循环同条件计一次 —— x_mode/y_mode 仅 center/start、layout 仅
/// none/vertical/horizontal、gap/justify/padding 仅 layout Some 时计。
fn edit_fields_count(node : Node, kvs : Array[(String, String)]) -> Int32 {
  let mut has_layout = match node.layout {
    Some(_) => true
    None => false
  }
  let mut n = 0
  for kv in kvs.iter() {
    let (raw_k, v) = kv
    let k = normalize_edit_key(raw_k)
    match k {
      "x_mode" => if v == "center" || v == "start" { n = n + 1 }
      "y_mode" => if v == "center" || v == "start" { n = n + 1 }
      "layout" =>
        if v == "none" {
          n = n + 1
          has_layout = false
        } else if v == "vertical" || v == "horizontal" {
          n = n + 1
          has_layout = true
        }
      "gap" | "justify" | "padding" => if has_layout { n = n + 1 }
      _ => n = n + 1
    }
  }
  n
}

///|
/// R4 共享 k=v 校验/应用器（edit_node 与 place_component 单一事实源）：
/// 在节点副本上校验并应用全部 k=v，任一失败返回 Err 且不触碰文档；
/// 未知键返回 unknown_prefix + raw_k。
///
/// 语义要点：
/// - fill/text_color 先 paint_canonical 严格校验（非法 → paint_invalid），
///   应用时按 self.tokens.resolve_paint 解析令牌；stroke 走 resolve_color。
/// - 数值键整串严格解析（vec_number_parse），w/h 还须 0 ≤ v ≤ SIZE_SANITY_LIMIT。
/// - path 写面：非 Rect → path_requires_rect:<kind>；vec_path_validate 严格校验；
///   同批 path+Hug（最终状态）→ path_size_unsupported:hug。
/// - R6：path 节点最终 Fixed w/h == 0（同批未清空 path）→ invalid_number:w|h。
/// - R6：非同批 path 的 size 变更不改写 style.path；仅当 path 非空、
///   path_frame 为 0 且原 Fixed 宽高 > 0 时先捕获旧 Fixed 宽高为 frame；
///   以 vec_scale_path_strict(authored, frame→新尺寸) 校验越界，合法只在
///   读时 resolved 缩放；失败且 authored 合法 → path_numeric_range:0 原子失败。
/// - 同批 path 写（非清空）落 authored 并写 path_frame_w/h=最终 Fixed 尺寸
///   （最终非 Fixed 写 0/0）并清 path_error；清空时 frame 归零、path_error=""。
pub fn Project::validate_edit_kvs(
  self : Project,
  node : Node,
  kvs : Array[(String, String)],
  unknown_prefix~ : String,
) -> Result[Node, String] {
  let kind_name = edit_kind_name(node.kind)
  let mut path_write = false
  let mut path_kv_present = false
  let mut size_mode_write = false
  // ---- 前置校验 pass（任何失败均不触碰文档/节点） ----
  for kv in kvs.iter() {
    let (raw_k, v) = kv
    let k = normalize_edit_key(raw_k)
    if !is_edit_key(k) {
      return Err(unknown_prefix + raw_k)
    }
    if k == "motion" {
      match validate_node_motion(v) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
    if k == "fill" || k == "text_color" {
      match paint_canonical(v) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
    if k == "path" {
      path_kv_present = true
      let t = edit_normalize_path(v)
      if t != "" {
        match node.kind {
          Rect => ()
          _ => return Err("path_requires_rect:" + kind_name)
        }
        match vec_path_validate(t) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
        path_write = true
      }
    }
    if k == "width_mode" || k == "height_mode" || k == "w" || k == "h" {
      size_mode_write = true
    }
    if edit_is_numeric_key(k) {
      if (k == "w" || k == "h") && (v == "fill" || v == "hug") {
        // 尺寸模式简写
      } else {
        match vec_number_parse(v) {
          Some(x) =>
            if (k == "w" || k == "h") &&
              (x < 0.0 || x > SIZE_SANITY_LIMIT) {
              return Err("invalid_number:" + k)
            }
          None => return Err("invalid_number:" + k)
        }
      }
    }
  }
  // ---- 最终状态判定：Hug / 零尺寸（与 k=v 顺序无关） ----
  let current_norm = edit_normalize_path(node.style.path)
  let mut final_has_path = current_norm != ""
  let mut final_w_hug = match node.width {
    Hug => true
    _ => false
  }
  let mut final_h_hug = match node.height {
    Hug => true
    _ => false
  }
  for kv in kvs.iter() {
    let (raw_k, v) = kv
    let k = normalize_edit_key(raw_k)
    match k {
      "path" => final_has_path = edit_normalize_path(v) != ""
      "w" => final_w_hug = v == "hug"
      "width_mode" =>
        if v == "hug" {
          final_w_hug = true
        } else if v == "fill" {
          final_w_hug = false
        }
      "h" => final_h_hug = v == "hug"
      "height_mode" =>
        if v == "hug" {
          final_h_hug = true
        } else if v == "fill" {
          final_h_hug = false
        }
      _ => ()
    }
  }
  if (path_write || size_mode_write) &&
    final_has_path &&
    (final_w_hug || final_h_hug) {
    return Err("path_size_unsupported:hug")
  }
  let final_w_spec = edit_final_size_spec(node.width, kvs, true)
  let final_h_spec = edit_final_size_spec(node.height, kvs, false)
  // R6 零尺寸门仅约束写面（同批写 path 或改尺寸）：legacy 零尺寸 path 节点
  // 的无关属性编辑（name/fill/...）不得被拒——lenient 载入只诊断不阻断。
  if (path_write || size_mode_write) && final_has_path {
    match final_w_spec {
      Fixed(v) => if v == 0.0 { return Err("invalid_number:w") }
      _ => ()
    }
    match final_h_spec {
      Fixed(v) => if v == 0.0 { return Err("invalid_number:h") }
      _ => ()
    }
  }
  // ---- 应用 pass（节点副本） ----
  let mut cur = node
  if size_mode_write &&
    !path_kv_present &&
    current_norm != "" &&
    cur.style.path_frame_w == 0.0 &&
    cur.style.path_frame_h == 0.0 {
    match (node.width, node.height) {
      (Fixed(ow), Fixed(oh)) =>
        if ow > 0.0 && oh > 0.0 {
          cur = {
            ..cur,
            style: { ..cur.style, path_frame_w: ow, path_frame_h: oh },
          }
        }
      _ => ()
    }
  }
  let applied : Array[String] = []
  for kv in kvs.iter() {
    let (raw_k, v) = kv
    let k = normalize_edit_key(raw_k)
    let d = match vec_number_parse(v) {
      Some(x) => x
      None => 0.0
    }
    match k {
      // w/h 只改尺寸规格，不改写 authored path（R6 读时 resolver）
      "w" => {
        let next_w = match v {
          "fill" => Fill
          "hug" => Hug
          _ => Fixed(d)
        }
        cur = { ..cur, width: next_w, }
        applied.push("w")
      }
      "h" => {
        let next_h = match v {
          "fill" => Fill
          "hug" => Hug
          _ => Fixed(d)
        }
        cur = { ..cur, height: next_h, }
        applied.push("h")
      }
      "text" => {
        cur = { ..cur, text: v, }
        applied.push("text")
      }
      "fill" => {
        cur = {
          ..cur,
          style: { ..cur.style, fill: self.tokens.resolve_paint(v), },
        }
        applied.push("fill")
      }
      "text_color" => {
        cur = {
          ..cur,
          style: {
            ..cur.style,
            text_color: self.tokens.resolve_paint(v),
          },
        }
        applied.push("text_color")
      }
      "stroke" => {
        cur = {
          ..cur,
          style: { ..cur.style, stroke: self.tokens.resolve_color(v), },
        }
        applied.push("stroke")
      }
      "radius" => {
        cur = { ..cur, style: { ..cur.style, corner_radius: d, }, }
        applied.push("radius")
      }
      "opacity" => {
        let o = if d < 0.0 { 0.0 } else if d > 1.0 { 1.0 } else { d }
        cur = { ..cur, style: { ..cur.style, opacity: o, }, }
        applied.push("opacity")
      }
      "font_size" => {
        cur = { ..cur, style: { ..cur.style, font_size: d, }, }
        applied.push("font_size")
      }
      "weight" => {
        cur = { ..cur, style: { ..cur.style, font_weight: v, }, }
        applied.push("weight")
      }
      "shadow" => {
        cur = { ..cur, style: { ..cur.style, shadow: v, }, }
        applied.push("shadow")
      }
      "rotate" => {
        cur = { ..cur, style: { ..cur.style, rotate: d, }, }
        applied.push("rotate")
      }
      "blur" => {
        let b = if d < 0.0 { 0.0 } else { d }
        cur = { ..cur, style: { ..cur.style, blur: b, }, }
        applied.push("blur")
      }
      "blend" => {
        cur = { ..cur, style: { ..cur.style, blend: v, }, }
        applied.push("blend")
      }
      "line" => {
        let lh = if d < 1.0 { 1.0 } else { d }
        cur = { ..cur, style: { ..cur.style, line_height: lh, }, }
        applied.push("line")
      }
      "tracking" => {
        cur = { ..cur, style: { ..cur.style, tracking: d, }, }
        applied.push("tracking")
      }
      "constraint" => {
        cur = { ..cur, constraint: v, }
        applied.push("constraint")
      }
      "name" => {
        cur = { ..cur, name: v, }
        applied.push("name")
      }
      "stroke_width" => {
        let sw = if d < 0.0 { 0.0 } else { d }
        cur = { ..cur, style: { ..cur.style, stroke_width: sw, }, }
        applied.push("stroke_width")
      }
      "align" => {
        let a = if v == "center" || v == "right" { v } else { "left" }
        cur = { ..cur, style: { ..cur.style, text_align: a, }, }
        applied.push("align")
      }
      "italic" => {
        let f = if v == "true" || v == "1" || v == "italic" {
          "italic"
        } else {
          "normal"
        }
        cur = { ..cur, style: { ..cur.style, font_style: f, }, }
        applied.push("italic")
      }
      "motion" => {
        cur = { ..cur, style: { ..cur.style, motion: v, }, }
        applied.push("motion")
      }
      "dash" => {
        let ds = if v == "dashed" || v == "dotted" { v } else { "solid" }
        cur = { ..cur, style: { ..cur.style, stroke_dash: ds, }, }
        applied.push("dash")
      }
      "flip" => {
        let f = match v {
          "h" | "horizontal" => "h"
          "v" | "vertical" => "v"
          "both" => "both"
          _ => "none"
        }
        cur = { ..cur, style: { ..cur.style, flip: f, }, }
        applied.push("flip")
      }
      // R6：同批 path 落 authored，并按最终 Fixed 尺寸写 frame（非 Fixed
      // 写 0/0）；清空时 frame 归零、path_error 清空。
      "path" => {
        let t = edit_normalize_path(v)
        if t == "" {
          cur = {
            ..cur,
            style: {
              ..cur.style,
              path: "",
              path_frame_w: 0.0,
              path_frame_h: 0.0,
              path_error: "",
            },
          }
        } else {
          let (fw, fh) = match (final_w_spec, final_h_spec) {
            (Fixed(w), Fixed(h)) => (w, h)
            _ => (0.0, 0.0)
          }
          cur = {
            ..cur,
            style: {
              ..cur.style,
              path: t,
              path_frame_w: fw,
              path_frame_h: fh,
              path_error: "",
            },
          }
        }
        applied.push("path")
      }
      "visible" => {
        let vis = !(v == "false" ||
          v == "0" ||
          v == "off" ||
          v == "hidden")
        cur = { ..cur, style: { ..cur.style, visible: vis, }, }
        applied.push("visible")
      }
      "width_mode" => {
        match v {
          "hug" => cur = { ..cur, width: Hug, }
          "fill" => cur = { ..cur, width: Fill, }
          _ => ()
        }
        applied.push("width_mode")
      }
      "height_mode" => {
        match v {
          "hug" => cur = { ..cur, height: Hug, }
          "fill" => cur = { ..cur, height: Fill, }
          _ => ()
        }
        applied.push("height_mode")
      }
      "x_mode" =>
        if v == "center" {
          cur = { ..cur, x: CenterInParent, }
          applied.push("x_mode")
        } else if v == "start" {
          cur = { ..cur, x: AlignStart(pos_offset_x(cur.x)), }
          applied.push("x_mode")
        }
      "y_mode" =>
        if v == "center" {
          cur = { ..cur, y: CenterInParent, }
          applied.push("y_mode")
        } else if v == "start" {
          cur = { ..cur, y: AlignStart(pos_offset_y(cur.y)), }
          applied.push("y_mode")
        }
      "layout" =>
        match v {
          "none" => {
            cur = { ..cur, layout: None, }
            applied.push("layout")
          }
          "vertical" | "horizontal" => {
            let base = match cur.layout {
              Some(l) => l
              None =>
                {
                  dir: Vertical,
                  gap: 0.0,
                  justify: Start,
                  padding: Padding::uniform(0.0),
                }
            }
            let dir = if v == "horizontal" {
              Horizontal
            } else {
              Vertical
            }
            cur = { ..cur, layout: Some({ ..base, dir, }), }
            applied.push("layout")
          }
          _ => ()
        }
      "gap" =>
        match cur.layout {
          Some(l) => {
            let g = if d < 0.0 { 0.0 } else { d }
            cur = { ..cur, layout: Some({ ..l, gap: g, }), }
            applied.push("gap")
          }
          None => ()
        }
      "justify" =>
        match cur.layout {
          Some(l) => {
            let j = match v {
              "center" => Center
              "end" => End
              _ => Start
            }
            cur = { ..cur, layout: Some({ ..l, justify: j, }), }
            applied.push("justify")
          }
          None => ()
        }
      "padding" =>
        match cur.layout {
          Some(l) => {
            let p = if d < 0.0 { 0.0 } else { d }
            cur = {
              ..cur,
              layout: Some({ ..l, padding: Padding::uniform(p), }),
            }
            applied.push("padding")
          }
          None => ()
        }
      _ => ()
    }
  }
  // ---- R6：非同批 path 的尺寸变更只做越界校验，不改写 authored ----
  if size_mode_write && !path_kv_present {
    let final_norm = edit_normalize_path(cur.style.path)
    if final_norm != "" {
      let fw = cur.style.path_frame_w
      let fh = cur.style.path_frame_h
      match (final_w_spec, final_h_spec) {
        (Fixed(nw), Fixed(nh)) =>
          if !fw.is_nan() &&
            !fw.is_inf() &&
            !fh.is_nan() &&
            !fh.is_inf() &&
            fw > 0.0 &&
            fh > 0.0 &&
            nw > 0.0 &&
            nh > 0.0 &&
            (nw != fw || nh != fh) {
            let valid = match vec_path_validate(cur.style.path) {
              Ok(_) => true
              Err(_) => false
            }
            match vec_scale_path_strict(cur.style.path, nw / fw, nh / fh) {
              Ok(_) => ()
              Err(_) => if valid { return Err("path_numeric_range:0") }
            }
          }
        _ => ()
      }
    }
  }
  Ok(cur)
}

///|
/// 人类编辑：key=value 批量更新节点属性。
/// 支持键：w h text fill text_color stroke radius opacity font_size weight path
///
/// 原子性（R1/R4）：所有校验在 update_node 之前完成，任一失败返回 Err
/// 且文档零变更；path 是 hard surface（严格解析 + 非退化 + 仅 Rect）。
pub fn Project::edit_node(
  self : Project,
  artboard~ : String,
  node_id~ : String,
  kvs~ : Array[(String, String)],
) -> Result[String, String] {
  match self.artboards.get(artboard) {
    None => Err("unknown_artboard: \{artboard}")
    Some(ab) => {
      let node = match ab.doc.get(node_id) {
        Some(n) => n
        None => return Err("unknown_node: \{node_id}")
      }
      match
        self.validate_edit_kvs(
          node,
          kvs,
          unknown_prefix="mbt_operation_unknown_key:",
        ) {
        Err(e) => Err(e)
        Ok(cur) => {
          let _ = ab.doc.update_node(node_id, _ => cur)
          self.revision = self.revision + 1
          Ok(
            "{\"ok\":true,\"op\":\"update\",\"node\":\"\{node_id}\",\"fields\":\{edit_fields_count(node, kvs)}}",
          )
        }
      }
    }
  }
}

///|
/// 取位置规格的数值分量（x_mode/y_mode 降级为 AlignStart 时保留原偏移）
pub fn pos_offset_x(p : PosSpec) -> Double {
  match p {
    Fixed(v) => v
    AlignStart(v) => v
    AlignEnd(v) => v
    CenterInParent => 0.0
  }
}

///|
pub fn pos_offset_y(p : PosSpec) -> Double {
  match p {
    Fixed(v) => v
    AlignStart(v) => v
    AlignEnd(v) => v
    CenterInParent => 0.0
  }
}

///|
/// 人类删除：摘除整个子树
pub fn Project::delete_node(
  self : Project,
  artboard~ : String,
  node_id~ : String,
) -> Result[String, String] {
  match self.artboards.get(artboard) {
    None => Err("unknown_artboard: \{artboard}")
    Some(ab) => {
      if node_id == ab.doc.root_id {
        return Err("cannot_delete_root")
      }
      match ab.doc.find_parent(node_id) {
        None => Err("unknown_node: \{node_id}")
        Some(parent) => {
          let ids : Array[String] = []
          collect_subtree(ab.doc, node_id, ids)
          let _ = ab.doc.update_node(parent, pn => {
            ..pn,
            children: pn.children.filter(c => c != node_id),
          })
          for i in ids.iter() {
            ab.doc.content_seq = ab.doc.content_seq + 1
            ab.doc.nodes.remove(i)
          }
          self.revision = self.revision + 1
          Ok(
            "{\"ok\":true,\"op\":\"delete\",\"node\":\"\{node_id}\",\"removed\":\{ids.length()}}",
          )
        }
      }
    }
  }
}
