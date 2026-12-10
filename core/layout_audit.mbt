///|
/// 递归布局审计（0.3）：对求解后的节点树做「设计合理性」检查。
///
/// 与 predicates.mbt 的协议谓词分工：
/// - predicates 只判结构（无解/越界/栈内重叠），服务双门；
/// - 本文件判设计债：图文碰撞、文本裁切、贴合过紧、边缘过窄、错位、
///   空壳容器。**只报不修**，供 critique/comply/generate 验收与无头截图
///   回归的确定性几何基准。
///
/// 严重度：
/// - hard：文本溢出/图文部分相交/关键节点部分重叠/子节点越界；
/// - soft：贴合过紧、错位、边缘过窄、空壳、图像文字覆盖（有意分层）。
///
/// 递归：从 root 深度遍历所有容器；兄弟检查逐层做，图文检查跨子树
/// 做（同一画板内所有 Image × Text 两两配对）。
pub(all) struct LayoutIssue {
  code : String
  board : String
  node_id : String
  other_id : String
  severity : String
  detail : String
}

///|
fn layout_issue(
  code : String,
  board : String,
  node_id : String,
  other_id : String,
  severity : String,
  detail : String,
) -> LayoutIssue {
  { code, board, node_id, other_id, severity, detail, }
}

///|
fn layout_rect_contains_eps(outer : Rect, inner : Rect, eps : Double) -> Bool {
  inner.x >= outer.x - eps &&
  inner.y >= outer.y - eps &&
  inner.right() <= outer.right() + eps &&
  inner.bottom() <= outer.bottom() + eps
}

///|
fn layout_critical(n : Node) -> Bool {
  match n.kind {
    Text => true
    Image => true
    _ =>
      n.component == "button" ||
      n.component == "text_input" ||
      n.component == "search_bar" ||
      n.component == "list_item" ||
      n.component == "tab_bar" ||
      n.component == "app_bar" ||
      n.component == "card" ||
      n.component == "dialog" ||
      n.component == "sheet" ||
      n.component == "nav_bar"
  }
}

///|
fn layout_decorative(n : Node) -> Bool {
  let c = n.component
  c == "spacer" ||
  c == "divider" ||
  c == "line" ||
  c == "background" ||
  c == "overlay" ||
  c == "scrim" ||
  c == "decoration" ||
  c == "blob" ||
  c == "glow"
}

///|
fn layout_content_rect(n : Node, rect : Rect) -> Rect {
  match n.layout {
    Some(l) =>
      rect.inset(l.padding.top, l.padding.right, l.padding.bottom, l.padding.left)
    None => rect
  }
}

///|
/// 文本是否溢出求解后的盒子（宽/高任一）。
/// 必须用 solve 后的 rect 判定：只判 Fixed 维度会让 Fill 宽度 / Hug
/// 尺寸直接跳过——Fill 390 宽 + Fixed 20 高的真实裁切此前漏报。
fn layout_text_overflow(
  n : Node,
  rect : Rect,
) -> (Bool, String) {
  if n.text == "" {
    return (false, "")
  }
  let w = rect.width
  if w <= 0.0 {
    return (false, "")
  }
  let intr = text_intrinsic_wrapped(
    n.text,
    n.style.font_size,
    w,
    line_height=n.style.line_height,
  )
  let h = rect.height
  if intr.width > w + 1.5 {
    return (
      true,
      "文本宽 " +
      intr.width.to_int().to_string() +
      " > 盒宽 " +
      w.to_int().to_string(),
    )
  }
  if h > 0.0 {
    // 裁切判据用「行数 × 字号（字形 em）」，不用 line_height 行盒：
    // 单行 caption 的盒高常等于字号（12/12），按 1.5 行盒会全员假阳性。
    let line_h = if n.style.line_height > 0.1 {
      n.style.line_height
    } else {
      1.5
    }
    let mut lines = (intr.height / (n.style.font_size * line_h) + 0.99).to_int()
    if lines < 1 {
      lines = 1
    }
    let need_h = lines.to_double() * n.style.font_size
    if need_h > h + 1.5 {
      return (
        true,
        "文本需 " +
        lines.to_string() +
        " 行 × " +
        n.style.font_size.to_int().to_string() +
        "px = " +
        need_h.to_int().to_string() +
        " > 盒高 " +
        h.to_int().to_string() +
        "（可能裁切）",
      )
    }
  }
  (false, "")
}

///|
/// 两矩形是否部分相交（非包含）：包含视为有意分层。
fn layout_partial_intersect(a : Rect, b : Rect) -> Bool {
  a.intersects(b) &&
  !layout_rect_contains_eps(a, b, 0.5) &&
  !layout_rect_contains_eps(b, a, 0.5)
}

///|
/// 同层兄弟的间距/错位检查（只对非包含、非相交对）。
fn layout_pair_spacing(
  out : Array[LayoutIssue],
  board : String,
  a_id : String,
  a : Node,
  ar : Rect,
  b_id : String,
  b : Node,
  br : Rect,
) -> Unit {
  if layout_decorative(a) || layout_decorative(b) {
    return
  }
  let x_overlap = ar.x < br.right() && br.x < ar.right()
  let y_overlap = ar.y < br.bottom() && br.y < ar.bottom()
  if x_overlap {
    // 纵向相邻
    let gap = if br.y >= ar.y { br.y - ar.bottom() } else { ar.y - br.bottom() }
    if gap > -0.5 && gap < 2.0 {
      out.push(
        layout_issue(
          "tight_spacing",
          board,
          a_id,
          b_id,
          "soft",
          "纵向间距 " + gap.to_int().to_string() + "px 过紧（<2）",
        ),
      )
    }
    if a.component == b.component &&
      (ar.width - br.width).abs() <= 2.0 &&
      (ar.x - br.x).abs() > 0.5 &&
      (ar.x - br.x).abs() <= 8.0 {
      out.push(
        layout_issue(
          "misaligned",
          board,
          a_id,
          b_id,
          "soft",
          "同类元素左边缘错位 " + (ar.x - br.x).abs().to_int().to_string() + "px",
        ),
      )
    }
  }
  if y_overlap {
    // 横向相邻
    let gap = if br.x >= ar.x { br.x - ar.right() } else { ar.x - br.right() }
    if gap > -0.5 && gap < 2.0 {
      out.push(
        layout_issue(
          "tight_spacing",
          board,
          a_id,
          b_id,
          "soft",
          "横向间距 " + gap.to_int().to_string() + "px 过紧（<2）",
        ),
      )
    }
  }
}

///|
/// 单画板递归审计。
pub fn layout_audit_document(
  board : String,
  doc : Document,
) -> Array[LayoutIssue] {
  let out : Array[LayoutIssue] = []
  let layout = solve(doc)
  for f in layout.failures.iter() {
    out.push(
      layout_issue(
        "solve_failure",
        board,
        doc.root_id,
        "",
        "hard",
        solve_failure_text(f),
      ),
    )
  }
  let images : Array[(String, Rect)] = []
  let texts : Array[(String, Rect)] = []
  let visited : Map[String, Bool] = Map([])
  let stack : Array[String] = [doc.root_id]
  while stack.length() > 0 {
    let cur = match stack.pop() {
      None => ""
      Some(x) => x
    }
    if cur == "" || visited.contains(cur) {
      continue
    }
    visited.set(cur, true)
    match (doc.nodes.get(cur), layout.rect_of(cur)) {
      (Some(n), Some(rect)) => {
        // 文本裁切
        match n.kind {
          Text => {
            texts.push((cur, rect))
            let (bad, why) = layout_text_overflow(n, rect)
            if bad {
              out.push(
                layout_issue("text_overflow", board, cur, "", "hard", why),
              )
            }
          }
          Image => images.push((cur, rect))
          _ => ()
        }
        // 子节点越界 + 兄弟重叠
        let content = layout_content_rect(n, rect)
        let kids = n.children
        for cid in kids.iter() {
          match (doc.nodes.get(cid), layout.rect_of(cid)) {
            (Some(child), Some(cr)) =>
              // 整幅背景/有意包含视为分层，不算越界
              if !layout_rect_contains_eps(content, cr, 0.5) &&
                !layout_rect_contains_eps(cr, content, 0.5) &&
                !layout_decorative(child) {
                out.push(
                  layout_issue(
                    "out_of_bounds",
                    board,
                    cid,
                    cur,
                    "hard",
                    "子节点超出容器内容盒",
                  ),
                )
              }
            _ => ()
          }
        }
        for i in 0..<kids.length() {
          match (doc.nodes.get(kids[i]), layout.rect_of(kids[i])) {
            (Some(fi), Some(ri)) => {
              let mut j = i + 1
              while j < kids.length() {
                match (doc.nodes.get(kids[j]), layout.rect_of(kids[j])) {
                  (Some(fj), Some(rj)) =>
                    if layout_partial_intersect(ri, rj) {
                      let hard = layout_critical(fi) || layout_critical(fj)
                      out.push(
                        layout_issue(
                          "sibling_overlap",
                          board,
                          kids[i],
                          kids[j],
                          if hard { "hard" } else { "soft" },
                          "兄弟部分重叠（非有意分层）",
                        ),
                      )
                    } else if !ri.intersects(rj) {
                      layout_pair_spacing(
                        out,
                        board,
                        kids[i],
                        fi,
                        ri,
                        kids[j],
                        fj,
                        rj,
                      )
                    }
                  _ => ()
                }
                j = j + 1
              }
            }
            _ => ()
          }
        }
        // 递归
        for cid in kids.iter() {
          if !visited.contains(cid) {
            stack.push(cid)
          }
        }
      }
      _ => ()
    }
  }
  // 图文配对（跨子树）：同板所有 Image × Text
  for img in images.iter() {
    for tx in texts.iter() {
      let (iid, ir) = img
      let (tid, tr) = tx
      if layout_partial_intersect(ir, tr) {
        out.push(
          layout_issue(
            "image_text_collision",
            board,
            iid,
            tid,
            "hard",
            "图片与文字部分相交（非有意覆盖）",
          ),
        )
      } else if ir.intersects(tr) {
        out.push(
          layout_issue(
            "image_text_overlay",
            board,
            iid,
            tid,
            "soft",
            "文字完全落在图片内（有意覆盖请确认对比度与可读性）",
          ),
        )
      } else {
        let x_overlap = ir.x < tr.right() && tr.x < ir.right()
        if x_overlap {
          let gap = if tr.y >= ir.y { tr.y - ir.bottom() } else { ir.y - tr.bottom() }
          if gap > -0.5 && gap < 2.0 {
            out.push(
              layout_issue(
                "image_text_tight",
                board,
                iid,
                tid,
                "hard",
                "图文间距 " + gap.to_int().to_string() + "px 过紧（<2）",
              ),
            )
          }
        }
      }
    }
  }
  // 根层边缘留白（只报 soft；整幅背景/装饰跳过）
  match layout.rect_of(doc.root_id) {
    None => ()
    Some(root) =>
      match doc.nodes.get(doc.root_id) {
        None => ()
        Some(rn) =>
          for cid in rn.children.iter() {
            match (doc.nodes.get(cid), layout.rect_of(cid)) {
              (Some(n), Some(r)) =>
                if !layout_decorative(n) &&
                  !layout_rect_contains_eps(r, root, 0.5) &&
                  (r.width < root.width - 16.0) {
                  let left = r.x
                  let right = root.right() - r.right()
                  let top = r.y
                  let bottom = root.bottom() - r.bottom()
                  if (left > 0.5 && left < 8.0) ||
                    (right > 0.5 && right < 8.0) ||
                    (top > 0.5 && top < 8.0) ||
                    (bottom > 0.5 && bottom < 8.0) {
                    out.push(
                      layout_issue(
                        "edge_margin",
                        board,
                        cid,
                        "",
                        "soft",
                        "距画板边缘 <8px（左/上/右/下之一过窄）",
                      ),
                    )
                  }
                }
              _ => ()
            }
          }
      }
  }
  // 空壳容器
  for id in doc.nodes.keys() {
    if id == doc.root_id {
      continue
    }
    match doc.nodes.get(id) {
      None => ()
      Some(n) =>
        match n.kind {
          Frame | Group =>
            if n.children.length() == 0 &&
              n.text == "" &&
              !layout_decorative(n) {
              out.push(
                layout_issue("empty_container", board, id, "", "soft", "空壳容器（无子节点/无文本）"),
              )
            }
          _ => ()
        }
    }
  }
  out
}

///|
fn solve_failure_text(f : SolveFailure) -> String {
  match f {
    MissingRoot => "根节点缺失，无法求解"
    MissingNode(id) => "布局引用不存在的节点：" + id
    NegativeResidual(id, r) =>
      "容器 " + id + " 内容超出可用空间，缺口 " + r.to_int().to_string()
    UnsupportedSpec(id) => "节点 " + id + " 的尺寸规格无解"
  }
}

///|
/// 项目级审计（按画板；artboard 为空 = 全板）。
pub fn Project::layout_audit_issues(
  self : Project,
  artboard~ : String = "",
) -> Array[LayoutIssue] {
  let out : Array[LayoutIssue] = []
  let ids : Array[String] = []
  if artboard == "" {
    for id in self.artboards.keys() {
      ids.push(id)
    }
  } else {
    ids.push(artboard)
  }
  for id in ids.iter() {
    match self.artboards.get(id) {
      None => ()
      Some(ab) => {
        for issue in layout_audit_document(id, ab.doc).iter() {
          out.push(issue)
        }
      }
    }
  }
  out
}

///|
/// 审计 JSON：`{ok,checked[],issues[],count,hard,soft}`；空集输出 `[]`。
pub fn Project::layout_audit_json(
  self : Project,
  artboard~ : String = "",
) -> String {
  let issues = self.layout_audit_issues(artboard~)
  let parts : Array[String] = []
  let mut hard = 0
  let mut soft = 0
  for i in issues.iter() {
    if i.severity == "hard" {
      hard = hard + 1
    } else {
      soft = soft + 1
    }
    parts.push(
      "{\"code\":\"" +
      json_escape(i.code) +
      "\",\"board\":\"" +
      json_escape(i.board) +
      "\",\"node\":\"" +
      json_escape(i.node_id) +
      "\",\"other\":\"" +
      json_escape(i.other_id) +
      "\",\"severity\":\"" +
      i.severity +
      "\",\"detail\":\"" +
      json_escape(i.detail) +
      "\"}",
    )
  }
  "{\"ok\":" +
  (if hard == 0 { "true" } else { "false" }) +
  ",\"checked\":[\"recursive_layout\",\"text_overflow\",\"image_text\"," +
  "\"sibling_overlap\",\"spacing\",\"alignment\",\"edge_margin\",\"empty_container\"]," +
  "\"issues\":[" +
  parts.join(",") +
  "],\"count\":" +
  issues.length().to_string() +
  ",\"hard\":" +
  hard.to_string() +
  ",\"soft\":" +
  soft.to_string() +
  "}"
}

///|
/// 硬问题简述（生成信封/门禁用），最多 8 条。
pub fn Project::layout_audit_hard_summary(
  self : Project,
  artboard~ : String = "",
) -> Array[String] {
  let out : Array[String] = []
  for i in self.layout_audit_issues(artboard~).iter() {
    if i.severity == "hard" {
      out.push(i.code + ":" + i.board + ":" + i.node_id + ":" + i.detail)
      if out.length() >= 8 {
        break
      }
    }
  }
  out
}
