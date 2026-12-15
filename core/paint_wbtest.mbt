/// Paint stack 契约测试：解析/规范化、可见性、SVG/React/JSON、状态闸门。
/// 单 paint 的 legacy 语法必须逐字节稳定（旧文档/旧断言不漂移）。

///|
fn pl(raw : String) -> PaintList {
  match PaintList::parse_strict(raw) {
    Ok(v) => v
    Err(e) => abort("paint parse failed: " + e)
  }
}

///|
test "paint: legacy solid/gradient canonical 字节稳定" {
  assert_eq(pl("#FFFFFF").to_text(), "#FFFFFF")
  assert_eq(pl("none").to_text(), "none")
  assert_eq(pl("primary").to_text(), "primary")
  assert_eq(pl("linear:#a:#b@45").to_text(), "linear:#a:#b@45")
  assert_eq(pl("radial:#a:#b").to_text(), "radial:#a:#b")
  assert_eq(pl("#a").to_text(), "#a")
}

///|
test "paint: N-stop / alpha / blend / image / disabled" {
  let raw = "linear:#FF0000*0.8^0:#00FF00*1^0.5:#0000FF^1@45~multiply*0.9"
  let list = pl(raw)
  let vis = list.visible()
  assert_eq(vis.length(), 1)
  let p = vis[0]
  assert_eq(p.stops.length(), 3)
  assert_eq(p.alpha, 0.9)
  assert_eq(p.blend, "multiply")
  assert_eq(p.angle, 45.0)
  assert_eq(p.stops[1].offset, 0.5)
  let img = pl("image:fill:data%3Aimage%2Fpng%3Bbase64%2CAAAA*0.5")
  let iv = img.visible()[0]
  assert_true(paint_kind_eq(iv.kind, PaintImage))
  assert_eq(iv.fit, "fill")
  assert_eq(iv.src, "data:image/png;base64,AAAA")
  let dis = pl("#fff;!linear:#000:#111;image:fit:https://x/a.png")
  assert_eq(dis.visible().length(), 2)
  assert_eq(dis.paints[1].enabled, false)
  assert_eq(dis.representative_color(), "#E5E7EB")
}

///|
test "paint: 非法串 strict 报 paint_invalid" {
  for bad in [
    "#zzz", "linear:#fff", "linear:#fff:#000*2", "#fff*2", "#fff~bogus",
    "image:nope:https://x/a.png", "image:fill:javascript:alert(1)",
  ] {
    match PaintList::parse_strict(bad) {
      Ok(_) => abort("should reject: " + bad)
      Err(e) => assert_true(e.has_prefix("paint_invalid"), msg=e)
    }
  }
  // 加载期旧值保值，不崩
  assert_eq(PaintList::parse_load("#zzz").to_text(), "#zzz")
  assert_eq(PaintList::parse_load("linear:#a").to_text(), "linear:#a")
}

///|
test "paint: 令牌解析 / representative / color entries" {
  let tok = DesignTokens::default()
  let list = pl("primary;linear:primary:error@0")
  let resolved = list.resolve_tokens(tok)
  assert_eq(resolved.paints[0].color, "#4361EE")
  assert_eq(resolved.paints[1].stops[0].color, "#4361EE")
  assert_eq(resolved.representative_color(), "#4361EE")
  assert_eq(list.color_entries(tok).length(), 3)
  assert_true(list.contains_color(tok, "primary"))
}

///|
test "paint: JSON fills 投影合法且空集合为 []" {
  assert_eq(PaintList::parse_load("none").to_json_array(), "[]")
  let j = pl("#fff;#000*0.5").to_json_array()
  assert_true(j.contains("\"kind\":\"solid\""))
  assert_true(j.contains("\"alpha\":0.5"))
  assert_true(j.has_prefix("["))
}

///|
test "svg: N-stop 走新分支且输出全部 stop" {
  let doc = Document::new({ width: 390.0, height: 844.0, })
  let n = {
    ..Node::make("grad", Rect),
    width: Fixed(100.0),
    height: Fixed(50.0),
    style: { ..NodeStyle::default(), fill: "linear:#FF0000:#00FF00:#0000FF@45" },
  }
  let _ = doc.insert_node(n, doc.root_id)
  let svg = render_svg(doc)
  assert_true(svg.contains("g_grad_0"))
  assert_true(svg.contains("stop offset=\"0.5\""))
  assert_true(svg.contains("<stop offset=\"1\" stop-color=\"#0000FF\"/>"))
}

///|
test "svg: 多 paint bottom→top、blend 隔离、stroke 置顶、image" {
  let doc = Document::new({ width: 390.0, height: 844.0, })
  let n = {
    ..Node::make("multi", Rect),
    width: Fixed(100.0),
    height: Fixed(50.0),
    style: {
      ..NodeStyle::default(),
      fill: "#FFFFFF;#000000*0.5~multiply;image:fill:data%3Aimage%2Fpng%3Bbase64%2CAAAA",
    },
  }
  let n = { ..n, style: { ..n.style, stroke: "#FF0000", stroke_width: 1.0 } }
  let _ = doc.insert_node(n, doc.root_id)
  let svg = render_svg(doc)
  assert_true(svg.contains("isolation:isolate"))
  assert_true(svg.contains("mix-blend-mode:multiply"))
  assert_true(svg.contains("href=\"data:image/png;base64,AAAA\""))
  // 最后一个绘制层之后才是 stroke
  let stroke_at = match svg.find("fill=\"none\" stroke=\"#FF0000\"") {
    Some(i) => i
    None => abort("stroke rect missing")
  }
  let img_at = match svg.find("href=\"data:image/png;base64,AAAA\"") {
    Some(i) => i
    None => abort("image fill missing")
  }
  assert_true(img_at < stroke_at)
}

///|
test "svg: legacy 属性注入被转义" {
  let doc = Document::new({ width: 390.0, height: 844.0, })
  let evil = "#fff\" onload=\"alert(1)"
  let n = { ..Node::make("evil", Rect), width: Fixed(10.0), height: Fixed(10.0) }
  let n = { ..n, style: { ..n.style, fill: evil } }
  let _ = doc.insert_node(n, doc.root_id)
  let svg = render_svg(doc)
  assert_false(svg.contains("onload=\"alert"))
  assert_true(svg.contains("&quot;"))
}

///|
test "svg: multi-board 同名节点渐变 id 不重复" {
  let p = Project::new()
  let a = p.create_artboard(name="a", width=100.0, height=100.0)
  let b = p.create_artboard(name="b", width=100.0, height=100.0)
  for ab_id in [a, b] {
    match p.artboards.get(ab_id) {
      Some(ab) => {
        let n = {
          ..Node::make("box", Rect),
          width: Fixed(20.0),
          height: Fixed(20.0),
          style: { ..NodeStyle::default(), fill: "linear:#FF0000:#0000FF@45" },
        }
        let _ = ab.doc.insert_node(n, ab.doc.root_id)
      }
      None => ()
    }
  }
  let html = p.export_html()
  let first = match html.find("id=\"g_box") {
    Some(i) => i
    None => abort("gradient def missing")
  }
  let rest = html[first + 1:].to_owned()
  assert_true(rest.contains("id=\"g_box_"))
}

///|
test "react: 多 paint 输出合法 CSS，不再 background:'linear:" {
  let p = Project::new()
  let ab = p.create_artboard(name="r", width=390.0, height=200.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let n = {
        ..Node::make("card", Rect),
        width: Fixed(100.0),
        height: Fixed(50.0),
        style: {
          ..NodeStyle::default(),
          fill: "#FFFFFF;linear:#FF0000:#0000FF@45*0.8;image:fit:https://x/a.png",
        },
      }
      let _ = a.doc.insert_node(n, a.doc.root_id)
    }
    None => ()
  }
  let tsx = p.export_react()
  assert_false(tsx.contains("background:'linear:"))
  assert_true(tsx.contains("backgroundImage:"))
  assert_true(tsx.contains("linear-gradient("))
  assert_true(tsx.contains("url(\"https://x/a.png\")"))
}

///|
test "doc json: fill 转义后仍是合法 JSON 文本" {
  let doc = Document::new({ width: 390.0, height: 844.0, })
  let n = { ..Node::make("q", Rect), width: Fixed(10.0), height: Fixed(10.0) }
  let _ = doc.update_node("root", fn(r) { r })
  let _ = doc.insert_node({ ..n, style: { ..n.style, fill: "#fff\"x" } }, doc.root_id)
  let json = doc.to_json()
  assert_true(json.contains("\\\"x"))
  assert_false(json.contains("fills"))
}

///|
test "state: 多 paint 基底拒绝定义状态" {
  let p = Project::new()
  let ab = p.create_artboard(name="s", width=390.0, height=200.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let n = {
        ..Node::make("cta", Rect),
        width: Fixed(80.0),
        height: Fixed(40.0),
        style: { ..NodeStyle::default(), fill: "#FFFFFF;linear:#FF0000:#0000FF@45" },
      }
      let _ = a.doc.insert_node(n, a.doc.root_id)
    }
    None => ()
  }
  let r = p.define_component_state(
    artboard=ab,
    node_id="cta",
    state_name="pressed",
    patch={ ..NodePatch::empty(), fill: Some("#000000") },
  )
  match r {
    Ok(_) => abort("multi paint state should be rejected")
    Err(e) => assert_true(e.contains("state_paint_multi_unsupported"), msg=e)
  }
}

///|
/// 基底多 paint 只影响状态改写 fill 的场景；只改 text_color/stroke 时
/// 不存在压扁风险，不应被误拒。
test "state: 多 paint 基底允许仅改文字色" {
  let p = Project::new()
  let ab = p.create_artboard(name="s2", width=390.0, height=200.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let n = {
        ..Node::make("cta", Rect),
        width: Fixed(80.0),
        height: Fixed(40.0),
        style: { ..NodeStyle::default(), fill: "#FFFFFF;linear:#FF0000:#0000FF@45" },
      }
      let _ = a.doc.insert_node(n, a.doc.root_id)
    }
    None => ()
  }
  match
    p.define_component_state(
      artboard=ab,
      node_id="cta",
      state_name="pressed",
      patch={ ..NodePatch::empty(), text_color: Some("#FFFFFF") },
    ) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
}

///|
/// 状态补丁必须能随 [state:...] 标记往返；name/几何/布局字段无法编码，
/// 接受会 save/load 后静默丢失。
test "state: 不可序列化字段明确拒绝" {
  let p = Project::new()
  let ab = p.create_artboard(name="s3", width=390.0, height=200.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let n = {
        ..Node::make("cta", Rect),
        width: Fixed(80.0),
        height: Fixed(40.0),
      }
      let _ = a.doc.insert_node(n, a.doc.root_id)
    }
    None => ()
  }
  let r = p.define_component_state(
    artboard=ab,
    node_id="cta",
    state_name="pressed",
    patch={ ..NodePatch::empty(), name: Some("renamed") },
  )
  match r {
    Ok(_) => abort("state name patch should be rejected")
    Err(e) => assert_true(e.contains("state_field_unsupported: name"), msg=e)
  }
}

///|
test "paint: image URL 的 ~ 编码/解析幂等且 SVG 走 image" {
  let raw = "image:fill:https://x/%7Euser/a.png"
  let list = pl(raw)
  assert_eq(list.paints[0].src, "https://x/~user/a.png")
  // canonical 必须能再次被 strict 接受（'~' 不能裸露）
  let canon = list.to_text()
  assert_false(canon.contains("~user"), msg=canon)
  assert_eq(pl(canon).to_text(), canon)
  let doc = Document::new({ width: 100.0, height: 100.0, })
  let n = {
    ..Node::make("img_fill", Rect),
    width: Fixed(50.0),
    height: Fixed(50.0),
    style: { ..NodeStyle::default(), fill: canon },
  }
  let _ = doc.insert_node(n, doc.root_id)
  let svg = render_svg(doc)
  assert_true(svg.contains("<image href=\"https://x/~user/a.png\""), msg=svg)
}

///|
test "react: 单层 alpha/blend 与 image alpha 走独立层" {
  let p = Project::new()
  let ab = p.create_artboard(name="rl", width=200.0, height=100.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let n = {
        ..Node::make("lay", Rect),
        width: Fixed(100.0),
        height: Fixed(50.0),
        style: {
          ..NodeStyle::default(),
          fill: "#FF0000*0.5~multiply;image:fill:https://x/a.png*0.5",
        },
      }
      let _ = a.doc.insert_node(n, a.doc.root_id)
    }
    None => ()
  }
  let tsx = p.export_react()
  assert_true(tsx.contains("mixBlendMode:'multiply'"), msg=tsx)
  assert_true(tsx.contains("isolation:'isolate'"), msg=tsx)
  assert_true(tsx.contains("backgroundSize:'cover'"), msg=tsx)
  assert_true(tsx.contains("backgroundRepeat:'no-repeat'"), msg=tsx)
  assert_true(tsx.contains("opacity:0.5"), msg=tsx)
}

///|
test "react: 多层 paint 不丢 stroke 与 Text 字体/文字色" {
  let p = Project::new()
  let ab = p.create_artboard(name="rl2", width=240.0, height=120.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let box = {
        ..Node::make("lay_box", Rect),
        width: Fixed(100.0),
        height: Fixed(50.0),
        style: {
          ..NodeStyle::default(),
          fill: "linear:#ff0000:#0000ff@45;image:fill:https://x/a.png",
          stroke: "#00FF00",
          stroke_width: 1.0,
        },
      }
      let _ = a.doc.insert_node(box, a.doc.root_id)
      let label = {
        ..Node::make("lay_text", Text),
        width: Fixed(100.0),
        height: Fixed(24.0),
        text: "Hi",
        style: {
          ..NodeStyle::default(),
          fill: "linear:#ff0000:#0000ff@45;image:fill:https://x/a.png",
          text_color: "linear:#111111:#222222@0",
          font_size: 18.0,
        },
      }
      let _ = a.doc.insert_node(label, a.doc.root_id)
    }
    None => ()
  }
  let tsx = p.export_react()
  assert_true(tsx.contains("border:'1px solid #00FF00'"), msg=tsx)
  assert_true(tsx.contains("fontSize:18"), msg=tsx)
  assert_true(tsx.contains("data-id=\"lay_text\""), msg=tsx)
  assert_true(tsx.contains("backgroundClip:'text'"), msg=tsx)
  assert_true(tsx.contains("backgroundImage:url(\"https://x/a.png\")"), msg=tsx)
}

///|
test "norms/lint: image fill 报 contrast_unverified，渐变文字逐 stop" {
  let doc = Document::new({ width: 200.0, height: 100.0, })
  let img = {
    ..Node::make("photo", Rect),
    width: Fixed(100.0),
    height: Fixed(50.0),
    text: "Hi",
    style: {
      ..NodeStyle::default(),
      fill: "image:fill:https://x/a.png",
      text_color: "#000000",
    },
  }
  let _ = doc.insert_node(img, doc.root_id)
  let issues = norm_issues(doc, solve(doc))
  let mut found = false
  for i in issues.iter() {
    if i.contains("contrast_unverified") {
      found = true
    }
  }
  assert_true(found, msg=issues.join("; "))

  // 文字自身无 fill，但父容器是 image fill：有效背景仍不可验证。
  let doc2 = Document::new({ width: 200.0, height: 100.0, })
  let parent = {
    ..Node::make("photo_parent", Frame),
    width: Fixed(100.0),
    height: Fixed(50.0),
    style: { ..NodeStyle::default(), fill: "image:fill:https://x/a.png" },
  }
  let _ = doc2.insert_node(parent, doc2.root_id)
  let label = {
    ..Node::make("photo_label", Text),
    width: Fixed(100.0),
    height: Fixed(20.0),
    text: "Hi",
    style: { ..NodeStyle::default(), text_color: "#000000" },
  }
  let _ = doc2.insert_node(label, "photo_parent")
  let issues2 = norm_issues(doc2, solve(doc2))
  let mut found2 = false
  for i in issues2.iter() {
    if i.contains("contrast_unverified") {
      found2 = true
    }
  }
  assert_true(found2, msg=issues2.join("; "))

  let p = Project::new()
  let ab = p.create_artboard(name="lt", width=200.0, height=100.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let t = {
        ..Node::make("t", Text),
        width: Fixed(100.0),
        height: Fixed(20.0),
        text: "Hi",
        style: {
          ..NodeStyle::default(),
          fill: "#FFFFFF",
          text_color: "linear:#EEEEEE:#DDDDDD@0",
        },
      }
      let _ = a.doc.insert_node(t, a.doc.root_id)
    }
    None => ()
  }
  let lint = match p.lint(artboard=ab) {
    Ok(s) => s
    Err(e) => abort(e)
  }
  assert_true(lint.contains("\"rule\":\"contrast\""), msg=lint)

  // 3 位 hex 必须按真实 RGB 展开计算，不能误报低对比度。
  let p2 = Project::new()
  let ab2 = p2.create_artboard(name="hex3", width=200.0, height=100.0)
  match p2.artboards.get(ab2) {
    Some(a) => {
      let t = {
        ..Node::make("t3", Text),
        width: Fixed(100.0),
        height: Fixed(20.0),
        text: "Hi",
        style: {
          ..NodeStyle::default(),
          fill: "#FFFFFF",
          text_color: "#555",
        },
      }
      let _ = a.doc.insert_node(t, a.doc.root_id)
    }
    None => ()
  }
  let lint3 = match p2.lint(artboard=ab2) {
    Ok(s) => s
    Err(e) => abort(e)
  }
  assert_false(lint3.contains("\"rule\":\"contrast\""), msg=lint3)
}

///|
test "collab: DesignOp 双渐变 fill 冒号切分" {
  match
    DesignOp::from_text(
      "fill:n:linear:#ff0000:#0000ff@45:linear:#00ff00:#0000ff@45",
    ) {
    Some(OpSetFill(id, old, new)) => {
      assert_eq(id, "n")
      assert_eq(old, "linear:#ff0000:#0000ff@45")
      assert_eq(new, "linear:#00ff00:#0000ff@45")
    }
    _ => abort("fill op not parsed")
  }
}

///|
test "json: Document 多 paint 经 fill 往返" {
  let doc = Document::new({ width: 100.0, height: 100.0, })
  let fill = "#FFFFFF;linear:#ff0000:#0000ff@45;image:fit:https://x/a.png"
  let n = {
    ..Node::make("m", Rect),
    width: Fixed(20.0),
    height: Fixed(20.0),
    style: { ..NodeStyle::default(), fill },
  }
  let _ = doc.insert_node(n, doc.root_id)
  let json = doc.to_json()
  assert_false(json.contains("\"fills\""))
  let back = match Document::from_json(json) {
    Ok(d) => d
    Err(e) => abort(e)
  }
  match back.nodes.get("m") {
    Some(v) => assert_eq(v.style.fill, fill)
    None => abort("roundtrip node missing")
  }
}

///|
test "html: 继承 SVG 的 multi-paint/isolation" {
  let p = Project::new()
  let ab = p.create_artboard(name="h", width=100.0, height=100.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let n = {
        ..Node::make("hbox", Rect),
        width: Fixed(50.0),
        height: Fixed(50.0),
        style: {
          ..NodeStyle::default(),
          fill: "#FFFFFF;image:fit:https://x/a.png;#000000*0.5~multiply",
        },
      }
      let _ = a.doc.insert_node(n, a.doc.root_id)
    }
    None => ()
  }
  let html = p.export_html()
  assert_true(html.contains("<image href=\"https://x/a.png\""), msg=html)
  assert_true(html.contains("mix-blend-mode:multiply"), msg=html)
  assert_true(html.contains("isolation:isolate"), msg=html)
}

///|
test "react: text_color 渐变输出 background-clip" {
  let p = Project::new()
  let ab = p.create_artboard(name="rt", width=200.0, height=100.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let n = {
        ..Node::make("txt", Text),
        width: Fixed(100.0),
        height: Fixed(20.0),
        text: "Hi",
        style: {
          ..NodeStyle::default(),
          text_color: "linear:#ff0000:#0000ff@45",
        },
      }
      let _ = a.doc.insert_node(n, a.doc.root_id)
    }
    None => ()
  }
  let tsx = p.export_react()
  assert_true(tsx.contains("backgroundClip:'text'"), msg=tsx)
  assert_true(tsx.contains("WebkitBackgroundClip:'text'"), msg=tsx)
  assert_false(tsx.contains("color:'linear:"), msg=tsx)
}

///|
test "svg: image fill 的 tile/fit/stretch" {
  let doc = Document::new({ width: 300.0, height: 100.0, })
  let mk = fn(id : String, fit : String, x : Double) -> Node {
    {
      ..Node::make(id, Rect),
      width: Fixed(60.0),
      height: Fixed(60.0),
      x: Fixed(x),
      y: Fixed(0.0),
      style: { ..NodeStyle::default(), fill: "image:" + fit + ":https://x/a.png" },
    }
  }
  let _ = doc.insert_node(mk("tile", "tile", 0.0), doc.root_id)
  let _ = doc.insert_node(mk("fit", "fit", 70.0), doc.root_id)
  let _ = doc.insert_node(mk("stretch", "stretch", 140.0), doc.root_id)
  let svg = render_svg(doc)
  assert_true(svg.contains("<pattern id=\"pat_tile_0\""), msg=svg)
  assert_true(svg.contains("preserveAspectRatio=\"xMidYMid meet\""), msg=svg)
  assert_true(svg.contains("preserveAspectRatio=\"none\""), msg=svg)
}

///|
test "svg: 单 paint 实底/legacy 渐变保持旧形态" {
  let doc = Document::new({ width: 100.0, height: 100.0, })
  let solid = {
    ..Node::make("s", Rect),
    width: Fixed(10.0),
    height: Fixed(10.0),
    style: { ..NodeStyle::default(), fill: "#FF0000" },
  }
  let grad = {
    ..Node::make("leg", Rect),
    width: Fixed(10.0),
    height: Fixed(10.0),
    y: Fixed(20.0),
    style: { ..NodeStyle::default(), fill: "linear:#a:#b@45" },
  }
  let _ = doc.insert_node(solid, doc.root_id)
  let _ = doc.insert_node(grad, doc.root_id)
  let svg = render_svg(doc)
  assert_true(svg.contains("fill=\"#FF0000\""), msg=svg)
  assert_true(svg.contains("<linearGradient id=\"g_leg\""), msg=svg)
  assert_true(svg.contains("<stop offset=\"0\" stop-color=\"#a\"/>"), msg=svg)
  assert_true(svg.contains("<stop offset=\"1\" stop-color=\"#b\"/>"), msg=svg)
}

///|
test "design_spec: 渐变逐 stop 无遗漏" {
  let p = Project::new()
  let ab = p.create_artboard(name="ds", width=100.0, height=100.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let n = {
        ..Node::make("g", Rect),
        width: Fixed(50.0),
        height: Fixed(50.0),
        style: {
          ..NodeStyle::default(),
          fill: "linear:#123456:#654321@45",
        },
      }
      let _ = a.doc.insert_node(n, a.doc.root_id)
    }
    None => ()
  }
  let vs = p.design_spec_color_violations(artboard=ab)
  assert_true(vs.length() > 0, msg=vs.join("; "))
  assert_true(vs[0].contains("#123456") || vs[0].contains("#654321"), msg=vs[0])
}

///|
test "lineage: 渐变 stop 颜色计入令牌使用" {
  let p = Project::new()
  let ab = p.create_artboard(name="lg", width=100.0, height=100.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let n = {
        ..Node::make("g", Rect),
        width: Fixed(10.0),
        height: Fixed(10.0),
        style: {
          ..NodeStyle::default(),
          fill: "linear:#4361EE:#000000@0",
        },
      }
      let _ = a.doc.insert_node(n, a.doc.root_id)
    }
    None => ()
  }
  let direct = PaintList::parse_load("linear:#4361EE:#000000@0").color_entries(p.tokens)
  assert_eq(direct.length(), 2, msg=direct.length().to_string())
  assert_true(
    PaintList::parse_load("linear:#4361EE:#000000@0").contains_color(p.tokens, "#4361EE"),
  )
  let r = match p.token_lineage(token_name="primary") {
    Ok(s) => s
    Err(e) => abort(e)
  }
  assert_true(r.contains("\"usage_count\":1"), msg=r)
}

///|
test "extract: 渐变逐 stop 提取颜色" {
  let p = Project::new()
  let ab = p.create_artboard(name="ex", width=100.0, height=100.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let n = {
        ..Node::make("g", Rect),
        width: Fixed(50.0),
        height: Fixed(50.0),
        style: {
          ..NodeStyle::default(),
          fill: "linear:#123456:#654321@45",
        },
      }
      let _ = a.doc.insert_node(n, a.doc.root_id)
    }
    None => ()
  }
  let ds = match p.extract_design_system(artboard=ab) {
    Ok(v) => v
    Err(e) => abort(e)
  }
  assert_true(ds.total_colors >= 2, msg=ds.total_colors.to_string())
  assert_true(ds.color_tokens.length() >= 2, msg=ds.color_tokens.length().to_string())
}
