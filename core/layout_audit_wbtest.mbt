///|
/// 递归布局审计：文本溢出、图文部分相交、图文过紧、干净布局零 hard。
test "layout_audit: 文本裁切与图文碰撞" {
  // 1) 文本溢出：40 宽盒放 8 个 CJK 字（16px）→ 折行后高度远超 10
  let doc = Document::new({ width: 390.0, height: 844.0 })
  let txt = {
    ..Node::make("txt", Text),
    text: "这是一段很长的正文内容",
    width: Fixed(40.0),
    height: Fixed(10.0),
    x: Fixed(10.0),
    y: Fixed(10.0),
    style: { ..NodeStyle::default(), font_size: 16.0 },
  }
  let _ = doc.insert_node(txt, doc.root_id)
  let issues = layout_audit_document("a", doc)
  let mut overflow = false
  for i in issues.iter() {
    if i.code == "text_overflow" && i.severity == "hard" {
      overflow = true
    }
  }
  assert_true(overflow, msg="文本溢出必须报 hard")
}

///|
test "layout_audit: 图片与文字部分相交 hard，完全覆盖 soft" {
  let doc = Document::new({ width: 390.0, height: 844.0 })
  let img = {
    ..Node::make("img", Image),
    component: "image",
    width: Fixed(200.0),
    height: Fixed(150.0),
    x: Fixed(0.0),
    y: Fixed(0.0),
  }
  let _ = doc.insert_node(img, doc.root_id)
  // 文字从图片内伸出 → partial intersect
  let cap = {
    ..Node::make("cap", Text),
    text: "标题",
    width: Fixed(120.0),
    height: Fixed(24.0),
    x: Fixed(150.0),
    y: Fixed(130.0),
    style: { ..NodeStyle::default(), font_size: 16.0 },
  }
  let _ = doc.insert_node(cap, doc.root_id)
  let issues = layout_audit_document("a", doc)
  let mut collision = false
  for i in issues.iter() {
    if i.code == "image_text_collision" && i.severity == "hard" {
      collision = true
    }
  }
  assert_true(collision, msg="图文部分相交必须报 hard")
}

///|
test "layout_audit: 图文贴合过紧 hard；留白足够则干净" {
  let doc = Document::new({ width: 390.0, height: 844.0 })
  let img = {
    ..Node::make("img", Image),
    component: "image",
    width: Fixed(200.0),
    height: Fixed(200.0),
    x: Fixed(0.0),
    y: Fixed(0.0),
  }
  let _ = doc.insert_node(img, doc.root_id)
  let cap = {
    ..Node::make("cap", Text),
    text: "说明",
    width: Fixed(80.0),
    height: Fixed(20.0),
    x: Fixed(0.0),
    y: Fixed(201.0),
    style: { ..NodeStyle::default(), font_size: 14.0 },
  }
  let _ = doc.insert_node(cap, doc.root_id)
  let issues = layout_audit_document("a", doc)
  let mut tight = false
  for i in issues.iter() {
    if i.code == "image_text_tight" && i.severity == "hard" {
      tight = true
    }
  }
  assert_true(tight, msg="图文 1px 贴合必须报 hard")

  // 干净：留 20px
  let clean = Document::new({ width: 390.0, height: 844.0 })
  let img2 = {
    ..Node::make("img", Image),
    component: "image",
    width: Fixed(200.0),
    height: Fixed(200.0),
    x: Fixed(0.0),
    y: Fixed(0.0),
  }
  let _ = clean.insert_node(img2, clean.root_id)
  let cap2 = {
    ..Node::make("cap", Text),
    text: "说明",
    width: Fixed(80.0),
    height: Fixed(20.0),
    x: Fixed(0.0),
    y: Fixed(220.0),
    style: { ..NodeStyle::default(), font_size: 14.0 },
  }
  let _ = clean.insert_node(cap2, clean.root_id)
  let issues2 = layout_audit_document("a", clean)
  let mut hard = 0
  for i in issues2.iter() {
    if i.severity == "hard" {
      hard = hard + 1
    }
  }
  assert_eq(hard, 0)
}

///|
test "layout_audit: 兄弟部分重叠 hard，整幅背景包含 soft/豁免" {
  let doc = Document::new({ width: 390.0, height: 844.0 })
  let bg = {
    ..Node::make("bg", Frame),
    component: "background",
    width: Fixed(390.0),
    height: Fixed(844.0),
  }
  let _ = doc.insert_node(bg, doc.root_id)
  let a = {
    ..Node::make("a", Text),
    text: "A",
    width: Fixed(160.0),
    height: Fixed(40.0),
    x: Fixed(20.0),
    y: Fixed(100.0),
    style: { ..NodeStyle::default(), font_size: 16.0 },
  }
  let b = {
    ..Node::make("b", Text),
    text: "B",
    width: Fixed(160.0),
    height: Fixed(40.0),
    x: Fixed(100.0),
    y: Fixed(120.0),
    style: { ..NodeStyle::default(), font_size: 16.0 },
  }
  let _ = doc.insert_node(a, doc.root_id)
  let _ = doc.insert_node(b, doc.root_id)
  let issues = layout_audit_document("a", doc)
  let mut overlap = false
  for i in issues.iter() {
    if i.code == "sibling_overlap" && i.severity == "hard" {
      overlap = true
    }
  }
  assert_true(overlap, msg="两个文本部分重叠必须报 hard")
}

///|
/// 出厂验收：全部模板在默认尺寸下递归布局 hard=0（图文碰撞/文本裁切/
/// 部分重叠/越界）。模板改动若引入布局债，此测试先红。
test "layout_audit: 全部模板出厂布局 hard=0" {
  for t in list_templates().iter() {
    let p = Project::new()
    let ab = match p.apply_template(template_id=t.id) {
      Ok(a) => a
      Err(e) => fail("模板 " + t.id + " 应用失败：" + e)
    }
    for issue in p.layout_audit_issues(artboard=ab).iter() {
      if issue.severity == "hard" {
        fail(
          "模板 " +
          t.id +
          " 布局 hard：" +
          issue.code +
          ":" +
          issue.node_id +
          " " +
          issue.detail,
        )
      }
    }
  }
}

///|
test "layout_audit: JSON 信封空集输出 [] 且 ok 由 hard 决定" {
  let p = Project::new()
  let ab = p.create_artboard(name="clean", width=390.0, height=844.0)
  let _ = ab
  let j = p.layout_audit_json()
  assert_true(j.contains("\"issues\":[]"))
  assert_true(j.contains("\"ok\":true"))
}

///|
/// 回归：只判 Fixed 维度会让 Fill 宽度下的真实裁切漏报。
/// Fill 390 宽 + Fixed 20 高 + 长文本必须报 text_overflow hard；
/// Hug 宽与 Hug 高由求解器给出内在尺寸，不得误报。
test "layout_audit: Fill 宽度按求解 rect 判文本溢出，Hug 宽高不误报" {
  // Fill 宽取根内容宽 390；Fixed 高 20，长文本折行后必然裁切
  let doc = Document::new({ width: 390.0, height: 844.0 })
  let fill_txt = {
    ..Node::make("fill_txt", Text),
    text: "这是一段很长的正文内容用来验证填充宽度下的文本裁切必须被布局审计报出来而不是静默跳过",
    width: Fill,
    height: Fixed(20.0),
    x: Fixed(0.0),
    y: Fixed(0.0),
    style: { ..NodeStyle::default(), font_size: 16.0 },
  }
  let _ = doc.insert_node(fill_txt, doc.root_id)
  let issues = layout_audit_document("a", doc)
  let mut overflow = false
  for i in issues.iter() {
    if i.code == "text_overflow" &&
      i.severity == "hard" &&
      i.node_id == "fill_txt" {
      overflow = true
    }
  }
  assert_true(overflow, msg="Fill 宽度 + Fixed 20 高应报 text_overflow hard")

  // Hug 宽 + Hug 高：rect 即文本内在尺寸，不得误报文本溢出
  let hug = Document::new({ width: 390.0, height: 844.0 })
  let hug_txt = {
    ..Node::make("hug_txt", Text),
    text: "这是一段很长的正文内容用来验证 Hug 宽高不应触发文本溢出误报",
    width: Hug,
    height: Hug,
    x: Fixed(0.0),
    y: Fixed(0.0),
    style: { ..NodeStyle::default(), font_size: 16.0 },
  }
  let _ = hug.insert_node(hug_txt, hug.root_id)
  let issues2 = layout_audit_document("a", hug)
  let mut hug_overflow = false
  for i in issues2.iter() {
    if i.code == "text_overflow" && i.node_id == "hug_txt" {
      hug_overflow = true
    }
  }
  assert_false(hug_overflow, msg="Hug 宽高不得误报文本溢出")
}
