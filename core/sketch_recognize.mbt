/// Sketch 组件/交互识别（docs/14 §7.4.2 / §7.4.5）：只报告候选，不改结构。

///|
struct SkComponentHit {
  board : String
  node : String
  kind : String
  confidence : String
}

///|
fn sk_rec_is_container(n : Node) -> Bool {
  match n.kind {
    Group | Frame => true
    _ => false
  }
}

///|
/// 背景子层：Rect 且覆盖父容器 ≥60% 面积（有填色或圆角）。
fn sk_rec_background(
  doc : Document,
  rects : Map[String, Rect],
  parent : Node,
) -> Node? {
  let pr = match rects.get(parent.id) {
    Some(r) => r
    None => return None
  }
  for cid in parent.children.iter() {
    match doc.nodes.get(cid) {
      Some(c) =>
        match c.kind {
          Rect => {
            match rects.get(cid) {
              Some(cr) =>
                if cr.width >= pr.width * 0.6 &&
                  cr.height >= pr.height * 0.6 &&
                  (c.style.fill != "none" || c.style.corner_radius > 0.0) {
                  return Some(c)
                }
              None => ()
            }
          }
          _ => ()
        }
      None => ()
    }
  }
  None
}

///|
fn sk_rec_text_children(doc : Document, parent : Node) -> Array[Node] {
  let out : Array[Node] = []
  for cid in parent.children.iter() {
    match doc.nodes.get(cid) {
      Some(c) =>
        match c.kind {
          Text => out.push(c)
          _ => ()
        }
      None => ()
    }
  }
  out
}

///|
fn sk_rec_centered_text(
  doc : Document,
  rects : Map[String, Rect],
  parent : Node,
) -> Bool {
  let pr = match rects.get(parent.id) {
    Some(r) => r
    None => return false
  }
  for t in sk_rec_text_children(doc, parent).iter() {
    match rects.get(t.id) {
      Some(tr) => {
        let tc = tr.x + tr.width / 2.0
        let pc = pr.x + pr.width / 2.0
        let dx = if tc > pc { tc - pc } else { pc - tc }
        if dx <= 8.0 {
          return true
        }
      }
      None => ()
    }
  }
  false
}

///|
fn sk_rec_add(
  hits : Map[String, (String, String)],
  id : String,
  kind : String,
  confidence : String,
) -> Unit {
  if hits.get(id).is_none() {
    hits.set(id, (kind, confidence))
  }
}

///|
/// 识别一块板：结构启发式，置信度 low/high；只报告，不替换节点。
fn sk_rec_board(
  board_w : Double,
  board_h : Double,
  doc : Document,
  root_id : String,
  hits : Map[String, (String, String)],
) -> Unit {
  let rects = solve(doc).rects
  let roots : Array[Node] = []
  match doc.nodes.get(root_id) {
    Some(root) =>
      for cid in root.children.iter() {
        match doc.nodes.get(cid) {
          Some(c) => roots.push(c)
          None => ()
        }
      }
    None => ()
  }
  // 1) app_bar / tab_bar：贴顶/贴底的整宽条
  for n in roots.iter() {
    match rects.get(n.id) {
      Some(r) => {
        if r.width >= board_w * 0.9 && r.height >= 44.0 && r.height <= 72.0 &&
          r.y <= 8.0 {
          sk_rec_add(hits, n.id, "app_bar", "high")
        }
        if r.width >= board_w * 0.9 && r.height >= 44.0 && r.height <= 96.0 &&
          r.y + r.height >= board_h - 8.0 {
          sk_rec_add(hits, n.id, "tab_bar", "high")
        }
      }
      None => ()
    }
  }
  // 2) 容器级：button / text_input / card
  for id in doc.nodes.keys() {
    let n = doc.nodes.get(id).unwrap()
    if !sk_rec_is_container(n) {
      continue
    }
    let r = match rects.get(id) {
      Some(r) => r
      None => continue
    }
    let texts = sk_rec_text_children(doc, n)
    let bg = sk_rec_background(doc, rects, n)
    let centered = sk_rec_centered_text(doc, rects, n)
    if r.height >= 36.0 && r.height <= 64.0 && r.width >= 72.0 &&
      r.width <= 400.0 && centered && bg is Some {
      let bg_node = bg.unwrap()
      if bg_node.style.fill != "none" && bg_node.style.corner_radius >= 4.0 {
        let conf = if bg_node.style.corner_radius >= 8.0 && texts.length() == 1 {
          "high"
        } else {
          "low"
        }
        sk_rec_add(hits, id, "button", conf)
      }
    }
    if r.height >= 40.0 && r.height <= 64.0 && r.width >= 160.0 &&
      texts.length() >= 1 {
      match bg {
        Some(b) =>
          if b.style.stroke != "none" && b.style.stroke_width > 0.0 &&
            !centered {
            sk_rec_add(hits, id, "text_input", "low")
          }
        None => ()
      }
    }
    if r.width >= 200.0 && r.height >= 90.0 && texts.length() >= 1 {
      match bg {
        Some(b) =>
          if b.style.corner_radius >= 8.0 {
            let conf = if b.style.shadow != "none" ||
              b.style.stroke != "none" ||
              b.style.corner_radius >= 12.0 {
              "high"
            } else {
              "low"
            }
            sk_rec_add(hits, id, "card", conf)
          }
        None => ()
      }
    }
  }
  // 3) list_item：同父 ≥3 个同宽同高的行（未被更具体类型占用）
  for id in doc.nodes.keys() {
    let parent = doc.nodes.get(id).unwrap()
    if !sk_rec_is_container(parent) {
      continue
    }
    let rows : Array[(String, Double, Double)] = []
    for cid in parent.children.iter() {
      match doc.nodes.get(cid) {
        Some(c) =>
          match c.kind {
            Rect | Group | Frame =>
              match rects.get(cid) {
                Some(cr) =>
                  if cr.height >= 40.0 && cr.height <= 96.0 &&
                    cr.width >= 120.0 {
                    rows.push((cid, cr.width, cr.height))
                  }
                None => ()
              }
            _ => ()
          }
        None => ()
      }
    }
    if rows.length() < 3 {
      continue
    }
    let (_, w0, h0) = rows[0]
    let mut same = true
    for i in 1..<rows.length() {
      let (_, w, h) = rows[i]
      if (w > w0 && w - w0 > 2.0) || (w0 > w && w0 - w > 2.0) ||
        (h > h0 && h - h0 > 2.0) || (h0 > h && h0 - h > 2.0) {
        same = false
        break
      }
    }
    if same {
      for row in rows.iter() {
        let (rid, _, _) = row
        sk_rec_add(hits, rid, "list_item", "low")
      }
    }
  }
}

///|
fn sk_rec_trim_seps(text : String) -> String {
  let mut start = 0
  let mut end = text.length()
  while start < end {
    let c = text[start:start + 1].to_owned()
    if c == "_" || c == "-" || c == "/" || c == ":" || c == " " {
      start = start + 1
    } else {
      break
    }
  }
  while end > start {
    let c = text[end - 1:end].to_owned()
    if c == "_" || c == "-" || c == "/" || c == ":" || c == " " {
      end = end - 1
    } else {
      break
    }
  }
  text[start:end].to_owned()
}

///|
/// 状态候选（docs/14 §7.4.5）：图层名含 pressed/disabled/hover/active 时，
/// 上报 base 名称与状态，交给 Agent 建 ComponentStateDef；只报告不落模型。
/// base 由图层名派生（可能含引号/反斜杠/控制符），拼信封前必须 json_escape，
/// 否则 recognized 被原样嵌入导入摘要时整份 JSON 非法。
fn sk_rec_states(
  board_id : String,
  doc : Document,
  out : Array[String],
) -> Unit {
  for id in doc.nodes.keys() {
    match doc.nodes.get(id) {
      Some(n) => {
        let lower = n.name.to_lower()
        for token in ["pressed", "disabled", "hover", "active"] {
          if lower.contains(token) {
            let base = sk_rec_trim_seps(lower.split(token).collect().join(""))
            out.push(
              "{\"board\":\"" +
              board_id +
              "\",\"node\":\"" +
              id +
              "\",\"state\":\"" +
              token +
              "\",\"base\":\"" +
              json_escape(base) +
              "\",\"confidence\":\"low\"}",
            )
            break
          }
        }
      }
      None => ()
    }
  }
}

///|
/// 识别整个导入项目：组件候选 + 状态候选 + 无出边 flow 板的交互缺口。
/// `entry_board` 为原稿 isFlowHome 板（缺省取板序第一块），入口板不判缺口。
/// 输出 JSON（数组空集为 `[]`），供 `sketch_import_summary_json` 复用。
pub fn sketch_recognize(
  project : Project,
  entry_board~ : String = "",
) -> String {
  let hits : Map[String, (String, String)] = Map([])
  let states : Array[String] = []
  let board_ids : Array[String] = []
  for bid in project.artboards.keys() {
    board_ids.push(bid)
  }
  // 板 id 排序，保证 JSON 稳定
  let bn = board_ids.length()
  for a in 0..<bn {
    for b in 0..<(bn - 1 - a) {
      if board_ids[b] > board_ids[b + 1] {
        let tmp = board_ids[b]
        board_ids[b] = board_ids[b + 1]
        board_ids[b + 1] = tmp
      }
    }
  }
  for bid in board_ids.iter() {
    let meta = project.artboards.get(bid).unwrap()
    sk_rec_board(meta.width, meta.height, meta.doc, meta.doc.root_id, hits)
    sk_rec_states(bid, meta.doc, states)
  }
  // 状态候选按 board/node 稳定排序
  let sn = states.length()
  for a in 0..<sn {
    for b in 0..<(sn - 1 - a) {
      if states[b] > states[b + 1] {
        let tmp = states[b]
        states[b] = states[b + 1]
        states[b + 1] = tmp
      }
    }
  }
  // 组件候选按 node id 排序输出
  let ids : Array[String] = []
  for id in hits.keys() {
    ids.push(id)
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
  let comps : Array[String] = []
  for id in ids.iter() {
    let (kind, conf) = hits.get(id).unwrap()
    // 找到节点所属板
    let mut owner = ""
    for bid in board_ids.iter() {
      if project.artboards.get(bid).unwrap().doc.nodes.get(id).is_some() {
        owner = bid
        break
      }
    }
    comps.push(
      "{\"board\":\"" +
      owner +
      "\",\"node\":\"" +
      id +
      "\",\"kind\":\"" +
      kind +
      "\",\"confidence\":\"" +
      conf +
      "\"}",
    )
  }
  // 交互缺口：非入口板没有出边 flow（Sketch 不编码手势，只报告）
  let gaps : Array[String] = []
  let entry = if entry_board != "" && project.artboards.contains(entry_board) {
    entry_board
  } else if board_ids.length() > 0 {
    board_ids[0]
  } else {
    ""
  }
  for bid in board_ids.iter() {
    if bid == entry {
      continue
    }
    let mut has_out = false
    for f in project.flows.iter() {
      if f.from == bid {
        has_out = true
        break
      }
    }
    if !has_out {
      // 返回类节点与 norms norm_back_issues 同口径：有返回兜底就不算卡死页
      let mut has_back = false
      match project.artboards.get(bid) {
        Some(ab) => {
          for nid in ab.doc.nodes.keys() {
            match ab.doc.nodes.get(nid) {
              Some(n) =>
                if is_back_like_node(n) {
                  has_back = true
                  break
                }
              None => ()
            }
          }
        }
        None => ()
      }
      if !has_back {
        gaps.push("{\"board\":\"" + bid + "\",\"missing\":[\"outgoing_flow\"]}")
      }
    }
  }
  "{\"v\":1,\"source\":\"sketch\",\"components\":[" +
  comps.join(",") +
  "],\"states\":[" +
  states.join(",") +
  "],\"unmatched\":[],\"interaction_gaps\":[" +
  gaps.join(",") +
  "]}"
}
