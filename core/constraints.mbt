/// 约束系统（Figma Constraints）+ Z 序（Reorder）。
///
/// constraint 语义（四字符/词法：水平 _ 垂直，简写如 "lt" "rt" "ct" "cb" "stretch-c" "hscale-m"）：
///   水平：l=左锚定  c=水平居中  r=右锚定  stretch=拉伸  hscale=等比
///   垂直：t=上锚定  m=垂直居中  b=下锚定（stretch/hscale 亦适用）
/// 画板 resize 时按约束重排全部节点——这是 Figma 的灵魂行为：
/// 同一设计稿出一排尺寸，不再需要逐个手调。

///|
/// 解析约束：返回 (水平, 垂直)
/// "lt" → (l,t)；"stretch-c" → (stretch,c)；"hscale_m" → (hscale,m)
fn parse_constraint(c : String) -> (String, String) {
  // 分隔符兼容 '_' 与 '-'
  let parts = split_two_axes(c)
  let h_part = first_char(parts[0])
  let v_part = if parts.length() > 1 {
    first_char(parts[1])
  } else {
    second_char(parts[0], "t")
  }
  let hnorm = normalize_axis(h_part, "l")
  let vnorm = normalize_axis(v_part, "t")
  (hnorm, vnorm)
}

///|
/// 两字符简写的第二个字符（"lt" → "t"）
fn second_char(s : String, fallback : String) -> String {
  if s.length() >= 2 {
    s[1:2].to_owned()
  } else {
    fallback
  }
}

///|
/// 按 '_' 或 '-' 拆成两段（无分隔：两字符简写拆开）
fn split_two_axes(c : String) -> Array[String] {
  let out : Array[String] = []
  let cur = StringBuilder()
  for ch in c.iter() {
    if ch == '_' || ch == '-' {
      out.push(cur.to_string())
      cur.reset()
    } else {
      cur.write_char(ch)
    }
  }
  out.push(cur.to_string())
  out
}

///|
fn first_char(s : String) -> String {
  if s.length() > 0 {
    s[0:1].to_owned()
  } else {
    ""
  }
}

///|
fn normalize_axis(ch : String, fallback : String) -> String {
  match ch {
    "l" | "t" => "l"
    "c" | "m" => "c"
    "r" | "b" => "r"
    "s" => "stretch"
    "h" => "hscale"
    _ => fallback
  }
}

///|
/// 错误键里的尺寸文本：非有限值必须可辨识（不能折成 0 误导排查）。
fn resize_key_num(v : Double) -> String {
  if v.is_nan() {
    "nan"
  } else if v.is_inf() {
    if v < 0.0 { "-inf" } else { "inf" }
  } else {
    vec_fmt_num(v)
  }
}

///|
/// R7：resize 后的 Fixed 尺寸必须有限、非负且不超过 sanity 上限。
fn resize_size_ok(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf() && v >= 0.0 && v <= SIZE_SANITY_LIMIT
}

///|
/// R7：path 节点在 solve 后的解析尺寸必须 > 0（缩放因子恒正）。
fn resize_path_solved_ok(r : Rect) -> Bool {
  !r.width.is_nan() &&
  !r.width.is_inf() &&
  r.width > 0.0 &&
  !r.height.is_nan() &&
  !r.height.is_inf() &&
  r.height > 0.0
}

///|
/// 单节点约束重排（纯函数，staged resize 用；不改文档）。
fn resize_node(
  n : Node,
  d_w : Double,
  d_h : Double,
  old_w : Double,
  old_h : Double,
  width : Double,
  height : Double,
) -> Result[Node, String] {
  let (h_c, v_c) = parse_constraint(n.constraint)
  let mut out = n
  // 水平
  match h_c {
    "r" => {
      let off = pos_offset(out.x)
      out = { ..out, x: Fixed(off + d_w), }
    }
    "c" => {
      let off = pos_offset(out.x)
      out = { ..out, x: Fixed(off + d_w / 2.0), }
    }
    "stretch" => {
      let off = pos_offset(out.x)
      let w = size_val(out.width)
      if w > 0.0 {
        out = { ..out, x: Fixed(off), width: Fixed(w + d_w), }
      }
    }
    "hscale" => {
      let off = pos_offset(out.x)
      let w = size_val(out.width)
      if w > 0.0 && old_w > 0.0 {
        let k = width / old_w
        out = { ..out, x: Fixed(off * k), width: Fixed(w * k), }
      }
    }
    _ => ()
  }
  // 垂直
  match v_c {
    "r" => {
      let off = pos_offset(out.y)
      out = { ..out, y: Fixed(off + d_h), }
    }
    "c" => {
      let off = pos_offset(out.y)
      out = { ..out, y: Fixed(off + d_h / 2.0), }
    }
    "stretch" => {
      let off = pos_offset(out.y)
      let h = size_val(out.height)
      if h > 0.0 {
        out = { ..out, y: Fixed(off), height: Fixed(h + d_h), }
      }
    }
    "hscale" => {
      let off = pos_offset(out.y)
      let h = size_val(out.height)
      if h > 0.0 && old_h > 0.0 {
        let k = height / old_h
        out = { ..out, y: Fixed(off * k), height: Fixed(h * k), }
      }
    }
    _ => ()
  }
  // R6：resize 不改写 authored path / path_frame，只按解析式缩放校验越界
  // （读时 resolved 随 solved 尺寸缩放）。legacy path_frame=0 时 frame 取
  // 旧 Fixed 宽高（旧尺寸即 authored 坐标系）。合法 path 缩放后越界 →
  // Err 由 resize_canvas 折算为 invalid_resize_size:<node_id> 原子失败；
  // legacy 非法 path 保持原样（由 vector_issues 债面报告）。
  let ow = match n.width {
    Fixed(v) => v
    _ => 0.0
  }
  let oh = match n.height {
    Fixed(v) => v
    _ => 0.0
  }
  let nw = match out.width {
    Fixed(v) => v
    _ => ow
  }
  let nh = match out.height {
    Fixed(v) => v
    _ => oh
  }
  let ptext = out.style.path.trim()
  if ptext != "" && ptext != "none" {
    let fw = match out.style.path_frame_w {
      f =>
        if !f.is_nan() && !f.is_inf() && f > 0.0 {
          f
        } else if !n.style.path_frame_w.is_nan() &&
          !n.style.path_frame_w.is_inf() &&
          n.style.path_frame_w > 0.0 {
          n.style.path_frame_w
        } else {
          ow
        }
    }
    let fh = match out.style.path_frame_h {
      f =>
        if !f.is_nan() && !f.is_inf() && f > 0.0 {
          f
        } else if !n.style.path_frame_h.is_nan() &&
          !n.style.path_frame_h.is_inf() &&
          n.style.path_frame_h > 0.0 {
          n.style.path_frame_h
        } else {
          oh
        }
    }
    if fw > 0.0 && fh > 0.0 && nw > 0.0 && nh > 0.0 && (nw != fw || nh != fh) {
      let valid = match vec_path_validate(out.style.path) {
        Ok(_) => true
        Err(_) => false
      }
      match vec_scale_path_strict(out.style.path, nw / fw, nh / fh) {
        Ok(_) => ()
        Err(_) => if valid { return Err("path_numeric_range:0") }
      }
    }
  }
  Ok(out)
}

///|
/// 画板尺寸变更：按约束重排所有节点的 PosSpec / SizeSpec。
/// 逐节点处理（父先于子不敏感——PosSpec 均相对父内容盒，dW/dH 逐层传递比例）。
///
/// R7 原子性：新尺寸必须有限且 > 0；全部节点先在 pending 表上计算并校验
/// （Fixed 尺寸 finite/≥0、path 节点 solved 尺寸 > 0），任一违反整次失败、
/// 原文档不变。__free__ 的 Fixed(0) 与非 path 节点的 0 合法。
pub fn Project::resize_canvas(
  self : Project,
  artboard~ : String,
  width~ : Double,
  height~ : Double,
) -> Result[String, String] {
  if width.is_nan() ||
    width.is_inf() ||
    height.is_nan() ||
    height.is_inf() ||
    width <= 0.0 ||
    height <= 0.0 ||
    width > SIZE_SANITY_LIMIT ||
    height > SIZE_SANITY_LIMIT {
    return Err(
      "invalid_resize_size:" +
      resize_key_num(width) +
      "x" +
      resize_key_num(height),
    )
  }
  match self.artboards.get(artboard) {
    None => Err("unknown_artboard: \{artboard}")
    Some(ab) => {
      let old_w = ab.width
      let old_h = ab.height
      if old_w.is_nan() ||
        old_w.is_inf() ||
        old_h.is_nan() ||
        old_h.is_inf() ||
        old_w <= 0.0 ||
        old_h <= 0.0 {
        return Err("invalid_old_size")
      }
      let d_w = width - old_w
      let d_h = height - old_h
      // 1) 计算 pending（不写文档）
      let pending : Map[String, Node] = Map([])
      match ab.doc.nodes.get(ab.doc.root_id) {
        Some(root) =>
          pending.set(ab.doc.root_id, {
            ..root,
            width: Fixed(width),
            height: Fixed(height),
          })
        None => return Err("invalid_resize_size:" + ab.doc.root_id)
      }
      for id in ab.doc.nodes.keys() {
        if id == ab.doc.root_id {
          continue
        }
        let n = match ab.doc.nodes.get(id) {
          Some(v) => v
          None => continue
        }
        let next = match resize_node(n, d_w, d_h, old_w, old_h, width, height) {
          Ok(v) => v
          Err(_) => return Err("invalid_resize_size:" + id)
        }
        match next.width {
          Fixed(v) =>
            if !resize_size_ok(v) {
              return Err("invalid_resize_size:" + id)
            }
          _ => ()
        }
        match next.height {
          Fixed(v) =>
            if !resize_size_ok(v) {
              return Err("invalid_resize_size:" + id)
            }
          _ => ()
        }
        pending.set(id, next)
      }
      // 2) staged Document 上 solve，校验 path 节点解析尺寸
      let staged_nodes : Map[String, Node] = Map([])
      for id in ab.doc.nodes.keys() {
        match pending.get(id) {
          Some(n) => staged_nodes.set(id, n)
          None =>
            match ab.doc.nodes.get(id) {
              Some(n) => staged_nodes.set(id, n)
              None => ()
            }
        }
      }
      let staged_doc : Document = {
        root_id: ab.doc.root_id,
        nodes: staged_nodes,
        revision: ab.doc.revision,
        journal: [],
        content_seq: ab.doc.content_seq,
      }
      let solved = solve(staged_doc)
      for id in pending.keys() {
        let next = match pending.get(id) {
          Some(n) => n
          None => continue
        }
        let p = next.style.path.trim()
        if p != "" && p != "none" {
          match solved.rect_of(id) {
            Some(r) =>
              if !resize_path_solved_ok(r) {
                return Err("invalid_resize_size:" + id)
              }
            None => return Err("invalid_resize_size:" + id)
          }
        }
      }
      // 3) 提交
      for id in pending.keys() {
        match pending.get(id) {
          Some(n) => ab.doc.nodes.set(id, n)
          None => ()
        }
      }
      // 更新画板元数据
      let meta = self.artboards.get(artboard)
      match meta {
        Some(m) => self.artboards.set(artboard, { ..m, width, height, })
        None => ()
      }
      // 审查修复：板尺寸变化必须推进 content_seq——按板失效的渲染缓存
      // （svg 含画板宽高）依赖它感知 resize
      match self.artboards.get(artboard) {
        Some(m) => m.doc.content_seq = m.doc.content_seq + 1
        None => ()
      }
      self.revision = self.revision + 1
      Ok(
        "{\"ok\":true,\"op\":\"resize_canvas\",\"artboard\":\"\{artboard}\",\"from_w\":\{old_w},\"from_h\":\{old_h},\"to_w\":\{width},\"to_h\":\{height}}",
      )
    }
  }
}

///|
fn pos_offset(p : PosSpec) -> Double {
  match p {
    Fixed(v) => v
    AlignStart(v) => v
    AlignEnd(v) => v
    CenterInParent => 0.0
  }
}

///|
fn size_val(s : SizeSpec) -> Double {
  match s {
    Fixed(v) => v
    _ => 0.0
  }
}

///|
/// Z 序：reorder <ab> <node> front|back|up|down
pub fn Project::reorder_node(
  self : Project,
  artboard~ : String,
  node_id~ : String,
  order~ : String,
) -> Result[String, String] {
  match self.artboards.get(artboard) {
    None => Err("unknown_artboard: \{artboard}")
    Some(ab) => {
      let parent = match ab.doc.find_parent(node_id) {
        Some(p) => p
        None => return Err("orphan_node: \{node_id}")
      }
      let mut moved = false
      let _ = ab.doc.update_node(parent, fn(pn) {
        let kids = pn.children.copy()
        let mut idx = -1
        for i in 0..<kids.length() {
          if kids[i] == node_id {
            idx = i
          }
        }
        if idx < 0 {
          return pn
        }
        let item = kids[idx]
        let rest : Array[String] = []
        for i in 0..<kids.length() {
          if i != idx {
            rest.push(kids[i])
          }
        }
        let out : Array[String] = []
        match order {
          "front" => {
            for c in rest.iter() {
              out.push(c)
            }
            out.push(item)
            moved = true
            { ..pn, children: out, }
          }
          "back" => {
            out.push(item)
            for c in rest.iter() {
              out.push(c)
            }
            moved = true
            { ..pn, children: out, }
          }
          "up" =>
            if idx < kids.length() - 1 {
              // 与后一个交换
              for i in 0..<kids.length() {
                if i == idx {
                  out.push(kids[i + 1])
                  out.push(item)
                } else if i == idx + 1 {
                  continue
                } else {
                  out.push(kids[i])
                }
              }
              moved = true
              { ..pn, children: out, }
            } else {
              pn
            }
          "down" =>
            if idx > 0 {
              for i in 0..<kids.length() {
                if i == idx - 1 {
                  out.push(item)
                  out.push(kids[i])
                } else if i == idx {
                  continue
                } else {
                  out.push(kids[i])
                }
              }
              moved = true
              { ..pn, children: out, }
            } else {
              pn
            }
          _ => pn
        }
      })
      if !moved {
        return Ok("{\"ok\":false,\"reason\":\"no_change\"}")
      }
      self.revision = self.revision + 1
      Ok(
        "{\"ok\":true,\"op\":\"reorder\",\"node\":\"\{node_id}\",\"order\":\"\{order}\"}",
      )
    }
  }
}

///|
/// 主组件样式传播（Figma Component Override 的批量简化语义）：
/// restyle <ab> <component_id> k=v ... → 该画板所有 component 匹配的节点统一重样式。
/// 引擎职责仍是确定性批量命令，不含任何 NL。
pub fn Project::restyle_component(
  self : Project,
  artboard~ : String,
  component_id~ : String,
  kvs~ : Array[(String, String)],
) -> Result[String, String] {
  match self.artboards.get(artboard) {
    None => Err("unknown_artboard: \{artboard}")
    Some(ab) => {
      let targets : Array[String] = []
      for id in ab.doc.nodes.keys() {
        match ab.doc.get(id) {
          Some(n) => if n.component == component_id { targets.push(id) }
          None => ()
        }
      }
      let mut applied = 0
      for tid in targets.iter() {
        match self.edit_node(artboard~, node_id=tid, kvs~) {
          Ok(_) => applied = applied + 1
          Err(_) => ()
        }
      }
      self.revision = self.revision + 1
      Ok(
        "{\"ok\":true,\"op\":\"restyle\",\"component\":\"\{component_id}\",\"instances\":\{applied}}",
      )
    }
  }
}
