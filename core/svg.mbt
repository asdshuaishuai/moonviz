/// 渲染桥接层：从文档模型生成 SVG。
/// 渲染层不承担正确性责任——能走到这里的文档都已通过（或被人类路线明确
/// 接受为）验证层的谓词检查。
///
/// v2 现代视觉：elevation 阴影令牌、系统字体栈、多行文本、浅底衬托白卡。

///|
/// 文档 → SVG 字符串（根矩形即画布尺寸，浅底）
///
/// surface 为画布底色令牌值：主题切换后由 Project 侧传入当前主题的
/// surface（如 nord 的 #2E3440）；默认浅色 #F6F7F9 保持既有文档兼容。
pub fn render_svg(
  doc : Document,
  surface~ : String = "#F6F7F9",
  frame~ : String = "#C9CFDA",
  filter_ns~ : String = "",
  node_ids~ : Map[String, String]? = None,
  tokens~ : DesignTokens? = None,
) -> String {
  let tok = match tokens {
    Some(t) => t
    None => DesignTokens::default()
  }
  let layout = solve(doc)
  let root_rect : Rect = match layout.rect_of(doc.root_id) {
    Some(r) => r
    None => Rect::new(0.0, 0.0, 390.0, 844.0)
  }
  // 多板 HTML 导出时 filter id 必须按画板命名空间化（e1_<ab> 等）：
  // <defs> 内的 filter 是文档级 id，重复板会让 url(#e1) 互相串台/非法重复。
  // 单板 SVG 导出保持空 ns（e1/e2/e3），兼容既有产物。
  // 可逆编码（svg_ns_tag）而非 svg_id_tag 的有损清洗：a-b 与 a_b 必须
  // 映射到不同命名空间，否则同页 filter id 会重复（验收④的对抗性 id）
  let ns = if filter_ns == "" { "" } else { "_" + svg_ns_tag(filter_ns) }
  let sb = StringBuilder()
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\{root_rect.width}\" height=\"\{root_rect.height}\" viewBox=\"0 0 \{root_rect.width} \{root_rect.height}\">",
  )
  // 现代视觉基座：字体栈 + elevation 阴影令牌
  sb.write_string(
    "<style>text{font-family:-apple-system,'SF Pro Text','PingFang SC','Segoe UI',Roboto,sans-serif}</style>",
  )
  // Paint 栈 defs：solid 无 def；linear/radial N-stop、image pattern 在此注册。
  // layout 参与 path 节点的渐变坐标空间（userSpaceOnUse，见 R9）。
  let defs = collect_paint_defs(doc, tok, ns, layout)
  if defs != "" {
    sb.write_string(defs)
  }
  sb.write_string(
    "<defs><filter id=\"e1\{ns}\" x=\"-30%\" y=\"-30%\" width=\"160%\" height=\"160%\"><feDropShadow dx=\"0\" dy=\"2\" stdDeviation=\"4\" flood-opacity=\"0.10\"/></filter><filter id=\"e2\{ns}\" x=\"-30%\" y=\"-30%\" width=\"160%\" height=\"160%\"><feDropShadow dx=\"0\" dy=\"6\" stdDeviation=\"14\" flood-opacity=\"0.14\"/></filter><filter id=\"e3\{ns}\" x=\"-30%\" y=\"-30%\" width=\"160%\" height=\"170%\"><feDropShadow dx=\"0\" dy=\"16\" stdDeviation=\"30\" flood-opacity=\"0.18\"/></filter></defs>",
  )
  sb.write_string(
    "<rect x=\"0\" y=\"0\" width=\"\{root_rect.width}\" height=\"\{root_rect.height}\" fill=\"\{surface}\" pointer-events=\"none\"/>",
  )
  // SVG viewBox 自带裁剪（root rect 与 viewBox 同尺寸），不再用 clipPath 包裹：
  // WebKit 对 clip-path 组内元素的 hit-test 会整体失效，原型交互点击会穿透。
  render_node(
    sb,
    doc,
    doc.root_id,
    layout,
    surface~,
    frame~,
    ns~,
    node_ids~,
    tok~,
  )
  sb.write_string("</svg>")
  sb.to_string()
}

///|
fn render_node(
  sb : StringBuilder,
  doc : Document,
  id : String,
  layout : SolvedLayout,
  surface~ : String,
  frame~ : String,
  ns~ : String,
  node_ids~ : Map[String, String]?,
  tok~ : DesignTokens,
) -> Unit {
  match doc.nodes.get(id) {
    None => ()
    // 隐藏节点：整棵子树不参与渲染（文档中仍保留，可随时 visible=true 恢复）
    Some(n) if !n.style.visible => ()
    Some(n) =>
      match layout.rect_of(id) {
        None => ()
        Some(r) => {
          // 每个节点包一层 <g id>：编辑器据此把 DOM 元素与场景图节点关联。
          // node_ids 提供跨板重复节点 id → __dupN 的映射（DOM id 唯一化）；
          // 首个出现保持原名，#n_<id> 契约不变。
          let dom_id = match node_ids {
            Some(m) =>
              match m.get(id) {
                Some(d) => d
                None => id
              }
            None => id
          }
          sb.write_string(
            "<g id=\"n_\{dom_id}\" data-kind=\"\{svg_kind_of(n)}\"",
          )
          // 容器透明度写在 <g> 上：作用于整棵子树（含子层）；Rect/Text
          // 保持元素级 opacity，避免改变既有单元素渲染语义。
          let container = match n.kind {
            Group | Frame => true
            _ => false
          }
          if container && n.style.opacity != 1.0 {
            sb.write_string(" opacity=\"\{n.style.opacity}\"")
          }
          // 节点级 blend 统一在外层 <g>（叶子元素的背景/描边/文字一起混合）。
          // 容器 transform/filter 放进内层 wrapper：外层 g 留给 HTML 导出
          // 的 hover/active CSS transform，避免 CSS 覆盖 rotate 属性。
          if n.style.blend != "normal" {
            sb.write_string(
              " style=\"mix-blend-mode:\{xml_attr_escape(n.style.blend)}\"",
            )
          }
          sb.write_string(">")
          let container_fx = container &&
            (n.style.shadow != "none" ||
              n.style.blur > 0.0 ||
              n.style.flip != "none" ||
              n.style.rotate != 0.0)
          if container_fx {
            sb.write_string("<g")
            write_shape_filter(sb, n, ns)
            write_shape_transform(sb, n, r)
            sb.write_string(">")
          }
          // issue #22：radius=999 只在方形节点上是圆；非方形必须钳制为
          // min(r, min(w,h)/2) 并同时输出 rx/ry，否则 SVG 各自半边钳制
          // 产出极端椭圆（420×40 搜索框 rx=210/ry=20）。
          let rr = if n.style.corner_radius > r.width / 2.0 ||
            n.style.corner_radius > r.height / 2.0 {
            if r.width < r.height {
              r.width / 2.0
            } else {
              r.height / 2.0
            }
          } else {
            n.style.corner_radius
          }
          match n.kind {
            Text => render_text_node(sb, n, r, ns, tok)
            Image => {
              // 图片透明度统一由内层 <g> 承载（与容器一致作用于 image/
              // 占位整块），Rect/Text 仍走元素级 opacity。
              let img_op = n.style.opacity
              let img_needs_wrap = img_op != 1.0 ||
                n.style.shadow != "none" ||
                n.style.blur > 0.0 ||
                n.style.flip != "none" ||
                n.style.rotate != 0.0
              if img_needs_wrap {
                sb.write_string("<g")
                if img_op != 1.0 {
                  sb.write_string(" opacity=\"\{img_op}\"")
                }
                write_shape_filter(sb, n, ns)
                write_shape_transform(sb, n, r)
                sb.write_string(">")
              }
              // text 承载 src：http(s)/data URL → 真 <image>（圆角裁剪）；
              // 空/非 URL → 占位渲染（浅灰底 + 山形/太阳图标）
              let src = xml_escape(n.text)
              if has_url_prefix(src) {
                if n.style.corner_radius > 0.0 {
                  sb.write_string(
                    "<clipPath id=\"img_\{svg_id_tag(n.id)}\"><rect x=\"\{r.x}\" y=\"\{r.y}\" width=\"\{r.width}\" height=\"\{r.height}\" rx=\"\{rr}\" ry=\"\{rr}\"/></clipPath>",
                  )
                  sb.write_string(
                    "<image href=\"\{src}\" x=\"\{r.x}\" y=\"\{r.y}\" width=\"\{r.width}\" height=\"\{r.height}\" preserveAspectRatio=\"xMidYMid slice\" clip-path=\"url(#img_\{svg_id_tag(n.id)})\"/>",
                  )
                } else {
                  sb.write_string(
                    "<image href=\"\{src}\" x=\"\{r.x}\" y=\"\{r.y}\" width=\"\{r.width}\" height=\"\{r.height}\" preserveAspectRatio=\"xMidYMid slice\"/>",
                  )
                }
              } else {
                // 图片占位：浅灰底 + 山形/太阳图标 + 细边框，任何尺寸下可辨识
                sb.write_string(
                  "<rect x=\"\{r.x}\" y=\"\{r.y}\" width=\"\{r.width}\" height=\"\{r.height}\" rx=\"\{rr}\" ry=\"\{rr}\" fill=\"#EEF0F4\" stroke=\"#D5DAE3\" stroke-width=\"1\"/>",
                )
                let ic = r.width / 6.0
                if ic > 2.0 {
                  let cx = r.x + r.width / 2.0
                  let cy = r.y + r.height / 2.0
                  let iw = ic * 2.4
                  let ih = ic * 1.5
                  sb.write_string(
                    "<path d=\"M\{cx - iw / 2.0} \{cy + ih / 2.0 - ih * 0.2} L\{cx - iw * 0.22} \{cy - ih / 2.0 + ih * 0.15} L\{cx + iw * 0.05} \{cy + ih * 0.1} L\{cx + iw * 0.35} \{cy - ih * 0.35} L\{cx + iw / 2.0} \{cy + ih / 2.0 - ih * 0.2}\" fill=\"#C3CAD6\"/>",
                  )
                  sb.write_string(
                    "<circle cx=\"\{cx + iw * 0.28}\" cy=\"\{cy - ih * 0.42}\" r=\"\{ic * 0.32}\" fill=\"#C3CAD6\"/>",
                  )
                }
              }
              if img_needs_wrap {
                sb.write_string("</g>")
              }
            }
            _ => {
              let is_rect = match n.kind {
                Rect => true
                _ => false
              }
              // 非法/退化 path 是 lenient ingest 的合法状态：渲染回退节点矩形，
              // 不新增返回通道（R1；诊断只由 lint/critique 读 path_debts）。
              if is_rect && path_geometry_ok(n.style.path) {
                render_path_shape(sb, n, r, ns, tok)
              } else {
              // Frame / Group / Rect
              let paints = svg_paint_list(n.style.fill, tok)
              let vis = paints.visible()
              if paints.needs_stack() {
                // 多 paint / N-stop / per-paint alpha·blend / image fill：
                // 节点级 opacity/filter/transform 作用在合成组上（一次），
                // 层序 bottom→top，stroke 置顶。
                sb.write_string("<g")
                if !container && n.style.opacity != 1.0 {
                  sb.write_string(" opacity=\"\{n.style.opacity}\"")
                }
                if !container {
                  write_shape_filter(sb, n, ns)
                  write_shape_transform(sb, n, r)
                }
                if paints.needs_blend() {
                  sb.write_string(" style=\"isolation:isolate\"")
                }
                sb.write_string(">")
                for i in 0..<vis.length() {
                  write_paint_layer(
                    sb,
                    vis[i],
                    r,
                    rr,
                    n.id,
                    i,
                    ns,
                    tok,
                  )
                }
                if n.style.stroke != "none" {
                  write_stroke_rect(sb, n, r, rr, tok)
                }
                sb.write_string("</g>")
              } else {
                sb.write_string(
                  "<rect x=\"\{r.x}\" y=\"\{r.y}\" width=\"\{r.width}\" height=\"\{r.height}\" rx=\"\{rr}\" ry=\"\{rr}\" fill=\"\{svg_paint_ref(n.style.fill, n.id, ns, tok)}\"",
                )
                if n.style.stroke != "none" {
                  let sw = if n.style.stroke_width > 0.0 {
                    n.style.stroke_width
                  } else {
                    1.0
                  }
                  sb.write_string(
                    " stroke=\"\{xml_attr_escape(tokens_resolve(tok, n.style.stroke))}\" stroke-width=\"\{sw}\"",
                  )
                  match dash_array(n.style.stroke_dash) {
                    Some(da) => sb.write_string(" stroke-dasharray=\"\{da}\"")
                    None => ()
                  }
                } else if !paints.has_visible() &&
                  n.text == "" &&
                  n.id != doc.root_id &&
                  n.children.length() == 0 &&
                  n.component != "spacer" {
                  // 无填充无文字的**叶子**矩形：细虚线边界，避免"幽灵组件"融
                  // 进背景。豁免三类——根节点（画板本身是画布边界，surface 底
                  // 已由 wrapper rect 画出）；有子节点的容器（结构式模板的布局
                  // Frame，描虚线整页像线框稿）；spacer（刻意留白，不是待填的
                  // 幽灵组件）。
                  sb.write_string(
                    " stroke=\"\{frame}\" stroke-width=\"1\" stroke-dasharray=\"4 3\"",
                  )
                }
                // 容器 opacity 已写在外层 <g>：rect 只给 Rect 元素级 opacity，
                // 否则 Group/Frame 会把同一透明度叠加两次。
                if !container && n.style.opacity != 1.0 {
                  sb.write_string(" opacity=\"\{n.style.opacity}\"")
                }
                if !container {
                  write_shape_filter(sb, n, ns)
                  write_shape_transform(sb, n, r)
                }
                sb.write_string("/>")
              }
              }
              // 带文字的形状（按钮 / 输入框占位符）：默认水平垂直居中，
              // align=left/right 时改为左/右对齐到内边距
              if n.text != "" {
                let baseline = r.y + (r.height + n.style.font_size * 0.7) / 2.0
                let pad = 12.0
                let (tx, anchor) = match n.style.text_align {
                  // text-anchor 值不带前导空格：浏览器容忍渲染，严格
                  // XML/SVG 消费者按属性值校验会拒收（"start" 不是 " start"）
                  "left" => (r.x + pad, "start")
                  "right" => (r.x + r.width - pad, "end")
                  _ => (r.x + r.width / 2.0, "middle")
                }
                sb.write_string(
                  "<text xml:space=\"preserve\" x=\"\{tx}\" y=\"\{baseline}\" text-anchor=\"\{anchor}\" font-size=\"\{n.style.font_size}\" font-weight=\"\{xml_attr_escape(n.style.font_weight)}\"",
                )
                if n.style.font_style == "italic" {
                  sb.write_string(" font-style=\"italic\"")
                }
                if !container {
                  if n.style.opacity != 1.0 {
                    sb.write_string(" opacity=\"\{n.style.opacity}\"")
                  }
                  write_shape_filter(sb, n, ns)
                  write_shape_transform(sb, n, r)
                }
                sb.write_string(
                  " fill=\"\{svg_paint_ref_t(n.style.text_color, n.id, ns, tok)}\">\{xml_escape(n.text)}</text>",
                )
              }
            }
          }
          for cid in n.children.iter() {
            render_node(sb, doc, cid, layout, surface~, frame~, ns~, node_ids~, tok~)
          }
          if container_fx {
            sb.write_string("</g>")
          }
          sb.write_string("</g>")
        }
      }
  }
}

///|
/// 文本节点：支持 \n 多行、按节点宽贪心折行（CJK 逐字断 / 拉丁按词断）、
/// 自定义行高、字距；盒高大于内容块时整块在行盒内垂直居中（审计 detail
/// 参数行 / checkout 费用行顶对齐、行盒下半空的根因）；xml:space=preserve
/// 保留模板用空格做的字段间隔（SVG 默认折叠连续空白会把它们挤成一串）。
fn render_text_node(
  sb : StringBuilder,
  n : Node,
  r : Rect,
  ns : String,
  tok : DesignTokens,
) -> Unit {
  let lines = wrap_text_lines(n.text, n.style.font_size, r.width)
  let lh = n.style.font_size * n.style.line_height
  let block_h = lines.length().to_double() * lh
  // 行盒内垂直居中：盒高足够时整块下移居中；Hug 高由求解器按内容给值，
  // block_h == r.height，此分支天然不触发（渲染与布局同口径）
  let block_top = if r.height > block_h + 0.5 {
    r.y + (r.height - block_h) / 2.0
  } else {
    r.y
  }
  let first_baseline = block_top + n.style.font_size * 1.0
  // 水平对齐：left（默认，x 起点）/ center / right（x 终点 + text-anchor）
  let (tx, anchor) = match n.style.text_align {
    "center" => (r.x + r.width / 2.0, " text-anchor=\"middle\"")
    "right" => (r.x + r.width, " text-anchor=\"end\"")
    _ => (r.x, "")
  }
  sb.write_string(
    "<text xml:space=\"preserve\" x=\"\{tx}\" y=\"\{first_baseline}\" font-size=\"\{n.style.font_size}\" font-weight=\"\{xml_attr_escape(n.style.font_weight)}\" letter-spacing=\"\{n.style.tracking * n.style.font_size}\" fill=\"\{svg_paint_ref_t(n.style.text_color, n.id, ns, tok)}\"",
  )
  if anchor != "" {
    sb.write_string(anchor)
  }
  if n.style.font_style == "italic" {
    sb.write_string(" font-style=\"italic\"")
  }
  if n.style.opacity != 1.0 {
    sb.write_string(" opacity=\"\{n.style.opacity}\"")
  }
  write_shape_filter(sb, n, ns)
  write_shape_transform(sb, n, r)
  if lines.length() == 1 {
    sb.write_string(">\{xml_escape(lines[0])}</text>")
  } else {
    sb.write_string(">")
    for i in 0..<lines.length() {
      let dy = if i == 0 { 0.0 } else { lh }
      sb.write_string(
        "<tspan x=\"\{tx}\" dy=\"\{dy}\">\{xml_escape(lines[i])}</tspan>",
      )
    }
    sb.write_string("</text>")
  }
}

///|
/// 描边线型 → SVG stroke-dasharray 值；solid 返回 None（不输出该属性）
fn dash_array(dash : String) -> String? {
  match dash {
    "dashed" => Some("6 4")
    "dotted" => Some("1.5 3")
    _ => None
  }
}

///|
/// elevation 阴影令牌参数 (dx, dy, stdDeviation, flood-opacity)——
/// 与 render_svg 顶部 defs 的 e1/e2/e3 定义一一对应；未知令牌取 e2 档兜底
fn shadow_token_params(tok : String) -> (Double, Double, Double, Double) {
  match tok {
    "e1" => (0.0, 2.0, 4.0, 0.10)
    "e2" => (0.0, 6.0, 14.0, 0.14)
    "e3" => (0.0, 16.0, 30.0, 0.18)
    _ => (0.0, 6.0, 14.0, 0.14)
  }
}

///|
/// 按 \n 拆行（无换行返回单元素数组）
fn split_lines(s : String) -> Array[String] {
  let out : Array[String] = []
  let cur = StringBuilder()
  for c in s.iter() {
    if c == '\n' {
      out.push(cur.to_string())
      cur.reset()
    } else {
      cur.write_char(c)
    }
  }
  out.push(cur.to_string())
  out
}

///|
fn svg_kind_of(n : Node) -> String {
  let is_rect = match n.kind {
    Rect => true
    _ => false
  }
  if is_rect && path_geometry_ok(n.style.path) {
    return "path"
  }
  match n.kind {
    Frame => "frame"
    Group => "group"
    Rect => "rect"
    Text => "text"
    Image => "image"
  }
}

///|
fn svg_paint_list(raw : String, tok : DesignTokens) -> PaintList {
  PaintList::parse_load(raw).resolve_tokens(tok)
}

///|
fn tokens_resolve(tok : DesignTokens, color : String) -> String {
  tok.resolve_color(color)
}

///|
/// paint def id：普通节点沿用 g_<tag>；多 paint 用 g_<tag>_<i>；文字加 _t。
/// tag 用可逆 svg_ns_tag（a-b / a_b 不碰撞），ns 让多板同页不串台。
fn svg_paint_def_id(
  node_id : String,
  index : Int32,
  ns : String,
  text~ : Bool,
  legacy_single~ : Bool,
) -> String {
  let tag = svg_ns_tag(node_id)
  let suffix = if text { "_t" } else { "" }
  if legacy_single {
    "g_" + tag + suffix + ns
  } else {
    "g_" + tag + suffix + "_" + index.to_string() + ns
  }
}

///|
/// Paint DSL 引用："#hex"/令牌 原样；渐变 → url(#g_tag)；legacy 只做属性
/// 转义并返回原串（绝不按前缀猜渐变）。
fn svg_paint_ref(
  fill : String,
  node_id : String,
  ns : String,
  tok : DesignTokens,
) -> String {
  let list = svg_paint_list(fill, tok)
  match list.first_visible() {
    None => "none"
    Some(p) => match p.kind {
      PaintSolid => xml_attr_escape(p.color)
      PaintLinear | PaintRadial => {
        let legacy = list.legacy_single_gradient()
        "url(#" +
        svg_paint_def_id(node_id, 0, ns, text=false, legacy_single=legacy) +
        ")"
      }
      PaintImage => "none"
    }
  }
}

///|
/// 文字色 paint 引用（def 以 _t 后缀注册）
fn svg_paint_ref_t(
  color : String,
  node_id : String,
  ns : String,
  tok : DesignTokens,
) -> String {
  let list = svg_paint_list(color, tok)
  match list.first_visible() {
    None => "none"
    Some(p) => match p.kind {
      PaintSolid => xml_attr_escape(p.color)
      PaintLinear | PaintRadial => {
        let legacy = list.legacy_single_gradient()
        "url(#" +
        svg_paint_def_id(node_id, 0, ns, text=true, legacy_single=legacy) +
        ")"
      }
      PaintImage => "none"
    }
  }
}

///|
/// 节点 id → SVG id 安全 tag

///|
/// 图片 src 判定：http(s)/data URL 才渲染真 <image>，其余（含空）走占位
fn has_url_prefix(s : String) -> Bool {
  let http = "http://"
  let https = "https://"
  let data = "data:"
  if s.length() >= http.length() &&
    s[0:http.length()].to_owned() == http {
    true
  } else if s.length() >= https.length() &&
    s[0:https.length()].to_owned() == https {
    true
  } else {
    s.length() >= data.length() &&
    s[0:data.length()].to_owned() == data
  }
}

///|
fn svg_id_tag(id : String) -> String {
  let sb = StringBuilder()
  for c in id.iter() {
    let code = c.to_int()
    if (code >= 48 && code <= 57) ||
      (code >= 65 && code <= 90) ||
      (code >= 97 && code <= 122) {
      sb.write_char(c)
    } else {
      sb.write_char('_')
    }
  }
  sb.to_string()
}

///|
/// 可逆命名空间编码：字母数字原样；'_' → "__"；其余字符 → "_<hex>_"。
/// 与有损的 svg_id_tag（任何非字母数字→'_'）不同，不同输入不会碰撞，
/// 用于多板同页的 filter id 命名空间（a-b → a_2d_b / a_b → a_5f_b）。
fn svg_ns_tag(id : String) -> String {
  let sb = StringBuilder()
  for c in id.iter() {
    let code = c.to_int()
    if (code >= 48 && code <= 57) ||
      (code >= 65 && code <= 90) ||
      (code >= 97 && code <= 122) {
      sb.write_char(c)
    } else if c == '_' {
      sb.write_string("__")
    } else {
      // 小写十六进制，两侧下划线作定界符（编码可逆）
      let hex = StringBuilder()
      let mut v = code
      if v == 0 {
        hex.write_char('0')
      } else {
        while v > 0 {
          let d = v % 16
          hex.write_char((if d < 10 { d + 48 } else { d + 87 }).unsafe_to_char())
          v = v / 16
        }
      }
      // 反转十六进制串
      let digits = hex.to_string()
      let rev = StringBuilder()
      let mut i = digits.length()
      while i > 0 {
        rev.write_char(
          match digits.get_char(i - 1) {
            Some(ch) => ch
            None => '0'
          },
        )
        i = i - 1
      }
      sb.write_string("_" + rev.to_string() + "_")
    }
  }
  sb.to_string()
}

///|
/// 遍历文档收集 paint defs：N-stop 渐变、image tile pattern、blur 滤镜。
/// path 节点的渐变以 userSpaceOnUse 注册（坐标 = 节点局部 0..w/0..h），
/// rect/text 仍走 objectBoundingBox 且输出字节不变（R9）。
fn collect_paint_defs(
  doc : Document,
  tok : DesignTokens,
  ns : String,
  layout : SolvedLayout,
) -> String {
  let sb = StringBuilder()
  for id in doc.nodes.keys() {
    match doc.get(id) {
      None => ()
      Some(n) => {
        let is_path = match n.kind {
          Rect => path_geometry_ok(n.style.path)
          _ => false
        }
        let (pw, ph) = if is_path {
          match layout.rect_of(id) {
            Some(r) => (r.width, r.height)
            None => (0.0, 0.0)
          }
        } else {
          (0.0, 0.0)
        }
        let list = svg_paint_list(n.style.fill, tok)
        collect_list_defs(
          sb,
          list,
          id,
          ns,
          tok,
          text=false,
          path_space=is_path,
          w=pw,
          h=ph,
        )
        let text_list = svg_paint_list(n.style.text_color, tok)
        collect_list_defs(
          sb,
          text_list,
          id,
          ns,
          tok,
          text=true,
          path_space=false,
          w=0.0,
          h=0.0,
        )
      }
    }
  }
  // blur 滤镜 defs；shadow+blur 同设时生成合并滤镜（先模糊、再对模糊结果投阴影）
  for id in doc.nodes.keys() {
    match doc.get(id) {
      None => ()
      Some(n) => {
        let has_blur = n.style.blur > 0.0
        let has_shadow = n.style.shadow != "none"
        if has_blur && has_shadow {
          let (dx, dy, std, op) = shadow_token_params(n.style.shadow)
          sb.write_string(
            "<filter id=\"fx_\{svg_id_tag(id)}\{ns}\" x=\"-30%\" y=\"-30%\" width=\"160%\" height=\"170%\"><feGaussianBlur in=\"SourceGraphic\" stdDeviation=\"\{n.style.blur}\" result=\"b\"/><feDropShadow in=\"b\" dx=\"\{dx}\" dy=\"\{dy}\" stdDeviation=\"\{std}\" flood-opacity=\"\{op}\"/></filter>",
          )
        } else if has_blur {
          sb.write_string(
            "<filter id=\"blur_\{svg_id_tag(id)}\{ns}\" x=\"-30%\" y=\"-30%\" width=\"160%\" height=\"160%\"><feGaussianBlur stdDeviation=\"\{n.style.blur}\"/></filter>",
          )
        }
      }
    }
  }
  let inner = sb.to_string()
  if inner == "" {
    ""
  } else {
    "<defs>\{inner}</defs>"
  }
}

///|
fn collect_list_defs(
  sb : StringBuilder,
  list : PaintList,
  node_id : String,
  ns : String,
  tok : DesignTokens,
  text~ : Bool,
  path_space~ : Bool,
  w~ : Double,
  h~ : Double,
) -> Unit {
  let vis = list.visible()
  // path 节点的渐变必须用索引 id + userSpaceOnUse；legacy 单渐变 id/坐标
  // 是 rect/text 的既有字节契约，不得被 path 复用。
  let legacy_single = if path_space {
    false
  } else {
    list.legacy_single_gradient()
  }
  if text {
    // 文字色只消费首个可见 paint
    if vis.length() > 0 {
      collect_paint_def(
        sb,
        vis[0],
        node_id,
        0,
        ns,
        tok,
        text=true,
        legacy_single~,
        path_space~,
        w~,
        h~,
      )
    }
  } else {
    for i in 0..<vis.length() {
      collect_paint_def(
        sb,
        vis[i],
        node_id,
        i,
        ns,
        tok,
        text=false,
        legacy_single~,
        path_space~,
        w~,
        h~,
      )
    }
  }
}

///|
fn collect_paint_def(
  sb : StringBuilder,
  p : Paint,
  node_id : String,
  index : Int32,
  ns : String,
  tok : DesignTokens,
  text~ : Bool,
  legacy_single~ : Bool,
  path_space~ : Bool,
  w~ : Double,
  h~ : Double,
) -> Unit {
  match p.kind {
    PaintSolid => ()
    PaintImage =>
      if p.fit == "tile" {
        let id = "pat_" +
          svg_ns_tag(node_id) +
          (if text { "_t" } else { "" }) +
          "_" +
          index.to_string() +
          ns
        sb.write_string(
          "<pattern id=\"" +
          id +
          "\" patternUnits=\"userSpaceOnUse\" width=\"32\" height=\"32\"><image href=\"" +
          xml_attr_escape(p.src) +
          "\" x=\"0\" y=\"0\" width=\"32\" height=\"32\" preserveAspectRatio=\"xMidYMid slice\"/></pattern>",
        )
      }
    PaintLinear | PaintRadial => {
      let id = svg_paint_def_id(
        node_id,
        index,
        ns,
        text~,
        legacy_single~,
      )
      if paint_kind_eq(p.kind, PaintLinear) {
        let rad = p.angle * 3.14159265 / 180.0
        let x2 = (0.5 + 0.5 * rad_cos(rad)).to_string()
        let y2 = (0.5 + 0.5 * rad_sin(rad)).to_string()
        let x1 = (0.5 - 0.5 * rad_cos(rad)).to_string()
        let y1 = (0.5 - 0.5 * rad_sin(rad)).to_string()
        if path_space {
          // 局部 0..w/0..h 的 userSpaceOnUse：角度向量按节点尺寸展开。
          sb.write_string(
            "<linearGradient id=\"" +
            id +
            "\" gradientUnits=\"userSpaceOnUse\" x1=\"" +
            paint_num((0.5 - 0.5 * rad_cos(rad)) * w) +
            "\" y1=\"" +
            paint_num((0.5 - 0.5 * rad_sin(rad)) * h) +
            "\" x2=\"" +
            paint_num((0.5 + 0.5 * rad_cos(rad)) * w) +
            "\" y2=\"" +
            paint_num((0.5 + 0.5 * rad_sin(rad)) * h) +
            "\">",
          )
        } else {
          sb.write_string(
            "<linearGradient id=\"" +
            id +
            "\" x1=\"" +
            x1 +
            "\" y1=\"" +
            y1 +
            "\" x2=\"" +
            x2 +
            "\" y2=\"" +
            y2 +
            "\">",
          )
        }
      } else {
        sb.write_string("<radialGradient id=\"" + id + "\"")
        if path_space {
          let dim = if w < h { w } else { h }
          sb.write_string(
            " gradientUnits=\"userSpaceOnUse\" cx=\"" +
            paint_num(p.cx * w) +
            "\" cy=\"" +
            paint_num(p.cy * h) +
            "\" r=\"" +
            paint_num(p.radius * dim) +
            "\"",
          )
        } else if !legacy_single {
          sb.write_string(
            " cx=\"" +
            paint_num(p.cx) +
            "\" cy=\"" +
            paint_num(p.cy) +
            "\" r=\"" +
            paint_num(p.radius) +
            "\"",
          )
        }
        sb.write_string(">")
      }
      let count = p.stops.length()
      for i in 0..<count {
        let st = p.stops[i]
        let color = xml_attr_escape(tok.resolve_color(st.color))
        if legacy_single {
          sb.write_string(
            "<stop offset=\"" +
            i.to_string() +
            "\" stop-color=\"" +
            color +
            "\"/>",
          )
        } else {
          sb.write_string(
            "<stop offset=\"" +
            paint_num(st.offset) +
            "\" stop-color=\"" +
            color +
            "\"",
          )
          if st.alpha != 1.0 {
            sb.write_string(" stop-opacity=\"" + paint_num(st.alpha) + "\"")
          }
          sb.write_string("/>")
        }
      }
      if paint_kind_eq(p.kind, PaintLinear) {
        sb.write_string("</linearGradient>")
      } else {
        sb.write_string("</radialGradient>")
      }
    }
  }
}

///|
/// 路径可否作为矢量绘制：语法合法且至少有一段可绘制几何（R1/R5）。
/// 非法/退化 path（lenient ingest 保留的原始串）在渲染层回退节点矩形。
fn path_geometry_ok(d : String) -> Bool {
  // R1：只有 trim 空或小写 none 清除 path；其余非空串一律进入校验。
  let t = d.trim()
  if t == "" || t == "none" {
    return false
  }
  match vec_path_validate(d) {
    Ok(_) => true
    Err(_) => false
  }
}

///|
/// 自由路径节点：局部坐标 path，套 translate(x y) 组后按节点框输出。
/// 多 paint 栈/渐变/图片填充/描边与矩形同语义；圆角对路径不生效。
/// 所有可见 paint 层复用同一 d（R8/R9），填充显式 fill-rule=nonzero；
/// 图片填充用 path 作 clipPath（clip-rule=nonzero），圆角永不参与。
fn render_path_shape(
  sb : StringBuilder,
  n : Node,
  r : Rect,
  ns : String,
  tok : DesignTokens,
) -> Unit {
  let lr = Rect::new(0.0, 0.0, r.width, r.height)
  // R6 读时 resolver：authored path 按 path_frame 解析到 solved 尺寸
  let d = vec_node_resolved_path(n, r.width, r.height)
  sb.write_string("<g transform=\"translate(\{r.x} \{r.y})\"")
  if n.style.opacity != 1.0 {
    sb.write_string(" opacity=\"\{n.style.opacity}\"")
  }
  write_shape_filter(sb, n, ns)
  sb.write_string("><g")
  write_shape_transform(sb, n, lr)
  sb.write_string(">")
  let paints = svg_paint_list(n.style.fill, tok)
  let vis = paints.visible()
  if paints.needs_stack() {
    // 合成组与矩形栈同规则：层间混合必须在隔离组内求值（R9）。
    sb.write_string("<g")
    if paints.needs_blend() {
      sb.write_string(" style=\"isolation:isolate\"")
    }
    sb.write_string(">")
    for i in 0..<vis.length() {
      write_paint_layer(sb, vis[i], lr, 0.0, n.id, i, ns, tok, path_d=d)
    }
    if n.style.stroke != "none" {
      write_stroke_rect(sb, n, lr, 0.0, tok, path_d=d)
    }
    sb.write_string("</g>")
  } else {
    // 单层快路径：solid 或单个 legacy 渐变。渐变 def 已按 path 的
    // userSpaceOnUse 注册，这里固定引用索引 id（不走 legacy g_<tag>）。
    let fill = if vis.length() == 0 {
      "none"
    } else {
      match vis[0].kind {
        PaintSolid => xml_attr_escape(vis[0].color)
        PaintLinear | PaintRadial =>
          "url(#" +
          svg_paint_def_id(n.id, 0, ns, text=false, legacy_single=false) +
          ")"
        PaintImage => "none"
      }
    }
    // 填充与描边分成两个 path：描边恒为 fill=none 的同一 d（R9），
    // 与 React 的内联 SVG 层序一致。
    if fill != "none" {
      sb.write_string(
        "<path d=\"" +
        xml_attr_escape(d) +
        "\" fill=\"" +
        fill +
        "\" fill-rule=\"nonzero\"/>",
      )
    }
    if n.style.stroke != "none" {
      let sw = if n.style.stroke_width > 0.0 {
        n.style.stroke_width
      } else {
        1.0
      }
      sb.write_string(
        "<path d=\"" +
        xml_attr_escape(d) +
        "\" fill=\"none\" stroke=\"" +
        xml_attr_escape(tokens_resolve(tok, n.style.stroke)) +
        "\" stroke-width=\"" +
        sw.to_string() +
        "\"",
      )
      match dash_array(n.style.stroke_dash) {
        Some(da) => sb.write_string(" stroke-dasharray=\"" + da + "\"")
        None => ()
      }
      sb.write_string("/>")
    }
  }
  sb.write_string("</g></g>")
}

///|
/// 写出单层 paint（bottom→top 中的一层）。
fn write_paint_layer(
  sb : StringBuilder,
  p : Paint,
  r : Rect,
  rr : Double,
  node_id : String,
  index : Int32,
  ns : String,
  tok : DesignTokens,
  path_d~ : String = "",
) -> Unit {
  let is_path = path_d != ""
  let blend_attr = if p.blend == "normal" {
    ""
  } else {
    " style=\"mix-blend-mode:" + xml_attr_escape(p.blend) + "\""
  }
  let alpha_attr = if p.alpha != 1.0 {
    " opacity=\"" + paint_num(p.alpha) + "\""
  } else {
    ""
  }
  match p.kind {
    PaintImage => {
      let tag = svg_ns_tag(node_id) + "_" + index.to_string() + ns
      if p.fit == "tile" {
        if is_path {
          sb.write_string(
            "<path d=\"" +
            xml_attr_escape(path_d) +
            "\" fill=\"url(#pat_" +
            tag +
            ")\" fill-rule=\"nonzero\"" +
            alpha_attr +
            blend_attr +
            "/>",
          )
        } else {
          sb.write_string(
            "<rect x=\"" +
            r.x.to_string() +
            "\" y=\"" +
            r.y.to_string() +
            "\" width=\"" +
            r.width.to_string() +
            "\" height=\"" +
            r.height.to_string() +
            "\" rx=\"" +
            rr.to_string() +
            "\" ry=\"" +
            rr.to_string() +
            "\" fill=\"url(#pat_" +
            tag +
            ")\"" +
            alpha_attr +
            blend_attr +
            "/>",
          )
        }
      } else {
        // path 的图片填充必须由 path 自身裁剪：节点外框 rect 会露出
        // 轮廓外的图片像素（R9）。clipPath 里的 path 写 clip-rule=nonzero。
        let (par0, clip_attr, clip_close) = if is_path {
          let cid = "imgfill_" + tag
          (
            "xMidYMid slice",
            " clip-path=\"url(#" + cid + ")\"",
            "<clipPath id=\"" +
            cid +
            "\"><path d=\"" +
            xml_attr_escape(path_d) +
            "\" clip-rule=\"nonzero\"/></clipPath>",
          )
        } else if rr > 0.0 {
          let cid = "imgfill_" + tag
          (
            "xMidYMid slice",
            " clip-path=\"url(#" + cid + ")\"",
            "<clipPath id=\"" +
            cid +
            "\">" +
            "<rect x=\"" +
            r.x.to_string() +
            "\" y=\"" +
            r.y.to_string() +
            "\" width=\"" +
            r.width.to_string() +
            "\" height=\"" +
            r.height.to_string() +
            "\" rx=\"" +
            rr.to_string() +
            "\" ry=\"" +
            rr.to_string() +
            "\"/>" +
            "</clipPath>",
          )
        } else {
          ("xMidYMid slice", "", "")
        }
        let par = match p.fit {
          "fill" => "xMidYMid slice"
          "fit" => "xMidYMid meet"
          "stretch" => "none"
          _ => par0
        }
        if clip_close != "" {
          sb.write_string(clip_close)
        }
        sb.write_string(
          "<image href=\"" +
          xml_attr_escape(p.src) +
          "\" x=\"" +
          r.x.to_string() +
          "\" y=\"" +
          r.y.to_string() +
          "\" width=\"" +
          r.width.to_string() +
          "\" height=\"" +
          r.height.to_string() +
          "\" preserveAspectRatio=\"" +
          par +
          "\"" +
          clip_attr +
          alpha_attr +
          blend_attr +
          "/>",
        )
      }
    }
    PaintSolid => {
      if is_path {
        sb.write_string(
          "<path d=\"" +
          xml_attr_escape(path_d) +
          "\" fill=\"" +
          xml_attr_escape(p.color) +
          "\" fill-rule=\"nonzero\"" +
          alpha_attr +
          blend_attr +
          "/>",
        )
      } else {
        sb.write_string(
          "<rect x=\"" +
          r.x.to_string() +
          "\" y=\"" +
          r.y.to_string() +
          "\" width=\"" +
          r.width.to_string() +
          "\" height=\"" +
          r.height.to_string() +
          "\" rx=\"" +
          rr.to_string() +
          "\" ry=\"" +
          rr.to_string() +
          "\" fill=\"" +
          xml_attr_escape(p.color) +
          "\"" +
          alpha_attr +
          blend_attr +
          "/>",
        )
      }
    }
    PaintLinear | PaintRadial => {
      let id = svg_paint_def_id(
        node_id,
        index,
        ns,
        text=false,
        legacy_single=false,
      )
      if is_path {
        sb.write_string(
          "<path d=\"" +
          xml_attr_escape(path_d) +
          "\" fill=\"url(#" +
          id +
          ")\" fill-rule=\"nonzero\"" +
          alpha_attr +
          blend_attr +
          "/>",
        )
      } else {
        sb.write_string(
          "<rect x=\"" +
          r.x.to_string() +
          "\" y=\"" +
          r.y.to_string() +
          "\" width=\"" +
          r.width.to_string() +
          "\" height=\"" +
          r.height.to_string() +
          "\" rx=\"" +
          rr.to_string() +
          "\" ry=\"" +
          rr.to_string() +
          "\" fill=\"url(#" +
          id +
          ")\"" +
          alpha_attr +
          blend_attr +
          "/>",
        )
      }
    }
  }
}

///|
/// 描边 rect（paint 栈置顶；fill 不参与）
fn write_stroke_rect(
  sb : StringBuilder,
  n : Node,
  r : Rect,
  rr : Double,
  tok : DesignTokens,
  path_d~ : String = "",
) -> Unit {
  let sw = if n.style.stroke_width > 0.0 {
    n.style.stroke_width
  } else {
    1.0
  }
  if path_d != "" {
    sb.write_string(
      "<path d=\"" +
      xml_attr_escape(path_d) +
      "\" fill=\"none\" stroke=\"" +
      xml_attr_escape(tok.resolve_color(n.style.stroke)) +
      "\" stroke-width=\"" +
      sw.to_string() +
      "\"",
    )
  } else {
  sb.write_string(
    "<rect x=\"" +
    r.x.to_string() +
    "\" y=\"" +
    r.y.to_string() +
    "\" width=\"" +
    r.width.to_string() +
    "\" height=\"" +
    r.height.to_string() +
    "\" rx=\"" +
    rr.to_string() +
    "\" ry=\"" +
    rr.to_string() +
    "\" fill=\"none\" stroke=\"" +
    xml_attr_escape(tok.resolve_color(n.style.stroke)) +
    "\" stroke-width=\"" +
    sw.to_string() +
    "\"",
  )
  }
  match dash_array(n.style.stroke_dash) {
    Some(da) => sb.write_string(" stroke-dasharray=\"" + da + "\"")
    None => ()
  }
  sb.write_string("/>")
}

///|
/// 单一 filter 属性：shadow+blur 同设时引用合并滤镜 def（fx_<id>，
/// collect_paint_defs 生成）——输出两个同名属性是 XML 非良构。
fn write_shape_filter(sb : StringBuilder, n : Node, ns : String) -> Unit {
  if n.style.shadow != "none" && n.style.blur > 0.0 {
    sb.write_string(" filter=\"url(#fx_\{svg_id_tag(n.id)}\{ns})\"")
  } else if n.style.shadow != "none" {
    sb.write_string(" filter=\"url(#\{n.style.shadow}\{ns})\"")
  } else if n.style.blur > 0.0 {
    sb.write_string(" filter=\"url(#blur_\{svg_id_tag(n.id)}\{ns})\"")
  }
}

///|
/// 单一 transform 属性：变换列表从右向左作用，flip 矩阵写在左侧即左乘 rotate。
fn write_shape_transform(sb : StringBuilder, n : Node, r : Rect) -> Unit {
  let transforms : Array[String] = []
  if n.style.flip != "none" {
    let cx = r.x + r.width / 2.0
    let cy = r.y + r.height / 2.0
    let m = match n.style.flip {
      "h" => "-1,1"
      "v" => "1,-1"
      _ => "-1,-1"
    }
    transforms.push(
      "translate(\{cx} \{cy}) scale(\{m}) translate(\{-cx} \{-cy})",
    )
  }
  if n.style.rotate != 0.0 {
    let cx = r.x + r.width / 2.0
    let cy = r.y + r.height / 2.0
    transforms.push("rotate(\{n.style.rotate} \{cx} \{cy})")
  }
  if transforms.length() > 0 {
    sb.write_string(" transform=\"\{jstr8(transforms, " ")}\"")
  }
}

///|
/// 单个 Paint DSL → 渐变 def；非渐变返回 ""
fn has_prefix(s : String, pre : String) -> Bool {
  if s.length() < pre.length() {
    return false
  }
  s[0:pre.length()].to_owned() == pre
}

///|
fn gradient_def(paint : String, id : String) -> String {
  if has_prefix(paint, "linear:") {
    let body = paint[7:paint.length()].to_owned()
    let (c1, c2, deg) = parse_two_colors_angle(body)
    let tag = "g_\{svg_id_tag(id)}"
    // 角度 → (x1,y1,x2,y2)：0°=→ 90°=↓
    let rad = deg * 3.14159265 / 180.0
    let x2 = (0.5 + 0.5 * rad_cos(rad)).to_string()
    let y2 = (0.5 + 0.5 * rad_sin(rad)).to_string()
    let x1 = (0.5 - 0.5 * rad_cos(rad)).to_string()
    let y1 = (0.5 - 0.5 * rad_sin(rad)).to_string()
    return "<linearGradient id=\"\{tag}\" x1=\"\{x1}\" y1=\"\{y1}\" x2=\"\{x2}\" y2=\"\{y2}\"><stop offset=\"0\" stop-color=\"\{c1}\"/><stop offset=\"1\" stop-color=\"\{c2}\"/></linearGradient>"
  }
  if has_prefix(paint, "radial:") {
    let body = paint[7:paint.length()].to_owned()
    let (c1, c2, _deg) = parse_two_colors_angle(body)
    let tag = "g_\{svg_id_tag(id)}"
    return "<radialGradient id=\"\{tag}\"><stop offset=\"0\" stop-color=\"\{c1}\"/><stop offset=\"1\" stop-color=\"\{c2}\"/></radialGradient>"
  }
  ""
}

///|
/// "a@45" / "a" / "a:b@45" → (c1, c2, deg)
fn parse_two_colors_angle(body : String) -> (String, String, Double) {
  // 先拆角度
  let mut color_part = body
  let mut deg = 90.0
  let at = index_of_at(body)
  if at >= 0 {
    color_part = body[0:at].to_owned()
    deg = parse_deg(body[at + 1:body.length()].to_owned())
  }
  let parts = split_char(color_part, ':')
  let c1 = if parts.length() > 0 { parts[0] } else { "#cccccc" }
  let c2 = if parts.length() > 1 { parts[1] } else { c1 }
  (c1, c2, deg)
}

///|
/// 找 @ 首次出现位置，未找到 -1
fn index_of_at(s : String) -> Int32 {
  let mut i = 0
  for c in s.iter() {
    if c == '@' {
      return i
    }
    i = i + 1
  }
  -1
}

///|
fn parse_deg(s : String) -> Double {
  let mut v = 0.0
  for c in s.iter() {
    let code = c.to_int()
    if code >= 48 && code <= 57 {
      v = v * 10.0 + (code - 48).to_double()
    }
  }
  v
}

///|
fn split_char(s : String, sep : Char) -> Array[String] {
  let out : Array[String] = []
  let cur = StringBuilder()
  for c in s.iter() {
    if c == sep {
      out.push(cur.to_string())
      cur.reset()
    } else {
      cur.write_char(c)
    }
  }
  out.push(cur.to_string())
  out
}

///|
fn rad_cos(r : Double) -> Double {
  // cos 的泰勒近似（-π..π 精度足够渲染视觉）
  let x = wrap_angle(r)
  let x2 = x * x
  1.0 - x2 / 2.0 + x2 * x2 / 24.0 - x2 * x2 * x2 / 720.0
}

///|
fn rad_sin(r : Double) -> Double {
  let x = wrap_angle(r)
  let x2 = x * x
  x - x * x2 / 6.0 + x * x2 * x2 / 120.0
}

///|
fn wrap_angle(r : Double) -> Double {
  // 归一到 -π..π
  let pi = 3.14159265
  let mut x = r
  while x > pi {
    x = x - 2.0 * pi
  }
  while x < -pi {
    x = x + 2.0 * pi
  }
  x
}

///|
fn xml_escape(s : String) -> String {
  let sb = StringBuilder()
  for c in s.iter() {
    match c {
      '&' => sb.write_string("&amp;")
      '<' => sb.write_string("&lt;")
      '>' => sb.write_string("&gt;")
      _ => sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
/// XML 属性值转义：除 & < > 外还处理引号与全部 C0 控制符。
/// 文本内容仍用 xml_escape（只转 & < >），属性值一律走本函数。
fn xml_attr_escape(s : String) -> String {
  let sb = StringBuilder()
  for c in s.iter() {
    match c {
      '&' => sb.write_string("&amp;")
      '<' => sb.write_string("&lt;")
      '>' => sb.write_string("&gt;")
      '"' => sb.write_string("&quot;")
      '\'' => sb.write_string("&#39;")
      _ => {
        let code = c.to_int()
        if code < 0x20 {
          sb.write_string("&#x")
          let hi = (code >> 4) & 15
          let lo = code & 15
          sb.write_char((if hi < 10 { hi + 48 } else { hi + 87 }).unsafe_to_char())
          sb.write_char((if lo < 10 { lo + 48 } else { lo + 87 }).unsafe_to_char())
          sb.write_string(";")
        } else {
          sb.write_char(c)
        }
      }
    }
  }
  sb.to_string()
}
