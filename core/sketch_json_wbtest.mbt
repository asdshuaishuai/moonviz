/// Sketch 导入/导出往返：artboard/text/rect/flow/image 与空集合信封。

///|
fn sk_test_color(r : Double, g : Double, b : Double) -> String {
  "{\"_class\":\"color\",\"alpha\":1,\"red\":" +
  r.to_string() +
  ",\"green\":" +
  g.to_string() +
  ",\"blue\":" +
  b.to_string() +
  "}"
}

///|
fn sk_test_archive_bytes() -> Bytes {
  let color = sk_test_color(0.9, 0.95, 0.9)
  let text_color = sk_test_color(0.1, 0.2, 0.3)
  let text1 = "{\"_class\":\"text\",\"do_objectID\":\"TXT1\",\"name\":\"Title\",\"frame\":{\"_class\":\"rect\",\"x\":24,\"y\":100,\"width\":300,\"height\":40},\"attributedString\":{\"_class\":\"attributedString\",\"string\":\"Hello\",\"attributes\":[{\"_class\":\"stringAttribute\",\"location\":0,\"length\":5,\"attributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter\",\"size\":24}},\"MSAttributedStringColorAttribute\":" +
    text_color +
    ",\"paragraphStyle\":{\"_class\":\"paragraphStyle\",\"alignment\":0}}}]}}"
  let rect = "{\"_class\":\"rectangle\",\"do_objectID\":\"RECT1\",\"name\":\"Card\",\"frame\":{\"_class\":\"rect\",\"x\":24,\"y\":160,\"width\":342,\"height\":120},\"fixedRadius\":12,\"userInfo\":{\"plugin\":\"keep-me\"},\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    color +
    "}],\"borders\":[]}}"
  let flow = "{\"_class\":\"rectangle\",\"do_objectID\":\"BTN1\",\"name\":\"Go\",\"frame\":{\"_class\":\"rect\",\"x\":24,\"y\":700,\"width\":342,\"height\":44},\"fixedRadius\":8,\"flow\":{\"_class\":\"flowConnection\",\"destinationArtboardID\":\"ART2\",\"animationType\":0},\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    color +
    "}]}}"
  let art1 = "{\"_class\":\"artboard\",\"do_objectID\":\"ART1\",\"name\":\"Login\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":390,\"height\":844},\"hasBackgroundColor\":true,\"backgroundColor\":" +
    sk_test_color(1.0, 1.0, 1.0) +
    ",\"layers\":[" +
    text1 +
    "," +
    rect +
    "," +
    flow +
    "]}"
  let text2 = "{\"_class\":\"text\",\"do_objectID\":\"TXT2\",\"name\":\"Home\",\"frame\":{\"_class\":\"rect\",\"x\":24,\"y\":100,\"width\":300,\"height\":40},\"attributedString\":{\"_class\":\"attributedString\",\"string\":\"Home\",\"attributes\":[{\"_class\":\"stringAttribute\",\"location\":0,\"length\":4,\"attributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter\",\"size\":24}}}}]}}"
  let art2 = "{\"_class\":\"artboard\",\"do_objectID\":\"ART2\",\"name\":\"Home\",\"frame\":{\"_class\":\"rect\",\"x\":480,\"y\":0,\"width\":390,\"height\":844},\"layers\":[" +
    text2 +
    "]}"
  let page = "{\"_class\":\"page\",\"do_objectID\":\"PAGE1\",\"name\":\"Page 1\",\"layers\":[" +
    art1 +
    "," +
    art2 +
    "]}"
  let document = "{\"_class\":\"document\",\"pages\":[{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImmutablePage\",\"_ref\":\"pages/PAGE1\"}]}"
  let meta = "{\"version\":123,\"compatibilityVersion\":99}"
  let entries : Array[(String, Bytes)] = [
    ("document.json", @utf8.encode(document)),
    ("meta.json", @utf8.encode(meta)),
    ("user.json", @utf8.encode("{}")),
    ("pages/PAGE1.json", @utf8.encode(page)),
  ]
  match sketch_archive_write(entries) {
    Ok(b) => b
    Err(e) => abort("合成 sketch 失败：" + e)
  }
}

///|
fn sk_find_node_by_name(doc : Document, want : String) -> Node? {
  for id in doc.nodes.keys() {
    match doc.nodes.get(id) {
      Some(n) =>
        if n.name == want {
          return Some(n)
        }
      None => ()
    }
  }
  None
}

///|
fn sk_find_text(doc : Document, want : String) -> Bool {
  for id in doc.nodes.keys() {
    match doc.nodes.get(id) {
      Some(n) => {
        let is_text = match n.kind {
          Text => true
          _ => false
        }
        if is_text && n.text == want {
          return true
        }
      }
      None => ()
    }
  }
  false
}

///|
test "sketch: 导入 artboard/text/rect/flow，导出再导入保持结构" {
  let data = sk_test_archive_bytes()
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(imported.boards, 2)
  assert_eq(imported.texts, 2)
  assert_true(imported.nodes >= 4)
  assert_eq(imported.device_classes.length(), 1)
  assert_eq(imported.device_classes[0], "mobile")
  assert_eq(imported.project.flows.length(), 1)
  let login = imported.project.artboards.get("sk_board_0").unwrap()
  assert_true(sk_find_text(login.doc, "Hello"))
  let home = imported.project.artboards.get("sk_board_1").unwrap()
  assert_true(sk_find_text(home.doc, "Home"))
  // 导出
  let exported = match sketch_export(imported.project) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  assert_eq(exported.boards, 2)
  assert_eq(exported.images, 0)
  assert_true(exported.bytes.length() > 0)
  // 再导入：板/文本/flow 保持
  let again = match sketch_import(exported.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  assert_eq(again.boards, 2)
  assert_eq(again.texts, 2)
  assert_eq(again.project.flows.length(), 1)
  // 字节稳定：同 Project 两次导出相同
  let exported2 = match sketch_export(imported.project) {
    Ok(r) => r
    Err(e) => fail(e)
  }
  assert_eq(exported.bytes.length(), exported2.bytes.length())
  assert_eq(@base64.encode(exported.bytes.exact_view()), @base64.encode(exported2.bytes.exact_view()))
}

///|
fn sk_test_component_archive_bytes() -> Bytes {
  let white = sk_test_color(1.0, 1.0, 1.0)
  let card_bg = sk_test_color(0.96, 0.96, 0.96)
  let blue = sk_test_color(0.2, 0.4, 1.0)
  let text = fn(id : String, name : String, x : Double, y : Double, w : Double, h : Double, s : String) {
    "{\"_class\":\"text\",\"do_objectID\":\"" +
    id +
    "\",\"name\":\"" +
    name +
    "\",\"frame\":{\"_class\":\"rect\",\"x\":" +
    x.to_string() +
    ",\"y\":" +
    y.to_string() +
    ",\"width\":" +
    w.to_string() +
    ",\"height\":" +
    h.to_string() +
    "},\"attributedString\":{\"_class\":\"attributedString\",\"string\":\"" +
    s +
    "\",\"attributes\":[{\"_class\":\"stringAttribute\",\"location\":0,\"length\":" +
    s.length().to_string() +
    ",\"attributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter\",\"size\":16}},\"paragraphStyle\":{\"_class\":\"paragraphStyle\",\"alignment\":2}}}]}}"
  }
  let rect = fn(id : String, name : String, x : Double, y : Double, w : Double, h : Double, r : Double, color : String) {
    "{\"_class\":\"rectangle\",\"do_objectID\":\"" +
    id +
    "\",\"name\":\"" +
    name +
    "\",\"frame\":{\"_class\":\"rect\",\"x\":" +
    x.to_string() +
    ",\"y\":" +
    y.to_string() +
    ",\"width\":" +
    w.to_string() +
    ",\"height\":" +
    h.to_string() +
    "},\"fixedRadius\":" +
    r.to_string() +
    ",\"userInfo\":{\"plugin\":\"keep-me\"},\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    color +
    "}]}}"
  }
  let group = fn(id : String, name : String, x : Double, y : Double, w : Double, h : Double, layers : String) {
    "{\"_class\":\"group\",\"do_objectID\":\"" +
    id +
    "\",\"name\":\"" +
    name +
    "\",\"frame\":{\"_class\":\"rect\",\"x\":" +
    x.to_string() +
    ",\"y\":" +
    y.to_string() +
    ",\"width\":" +
    w.to_string() +
    ",\"height\":" +
    h.to_string() +
    "},\"layers\":[" +
    layers +
    "]}"
  }
  let app_bar = group(
    "APPBAR",
    "AppBar",
    0.0,
    0.0,
    390.0,
    56.0,
    rect("APPBAR_BG", "BarBg", 0.0, 0.0, 390.0, 56.0, 0.0, white) +
    "," +
    text("APPBAR_TXT", "Title", 145.0, 16.0, 100.0, 24.0, "Title"),
  )
  let card = group(
    "CARD",
    "Card",
    24.0,
    120.0,
    342.0,
    180.0,
    rect("CARD_BG", "CardBg", 0.0, 0.0, 342.0, 180.0, 12.0, card_bg) +
    "," +
    text("CARD_T1", "CardTitle", 16.0, 16.0, 200.0, 24.0, "Card") +
    "," +
    text("CARD_T2", "CardBody", 16.0, 52.0, 300.0, 20.0, "Body"),
  )
  let button = group(
    "BTN",
    "Button",
    24.0,
    400.0,
    342.0,
    48.0,
    rect("BTN_BG", "BtnBg", 0.0, 0.0, 342.0, 48.0, 8.0, blue) +
    "," +
    text("BTN_TXT", "Label", 121.0, 12.0, 100.0, 24.0, "Continue"),
  )
  let tab_bar = group(
    "TABBAR",
    "TabBar",
    0.0,
    780.0,
    390.0,
    64.0,
    rect("TABBAR_BG", "TabBg", 0.0, 0.0, 390.0, 64.0, 0.0, white) +
    "," +
    text("TABBAR_TXT", "HomeTab", 20.0, 20.0, 80.0, 24.0, "Home"),
  )
  let pressed = group(
    "BTN2",
    "Button/pressed",
    24.0,
    470.0,
    342.0,
    48.0,
    rect("BTN2_BG", "PressedBg", 0.0, 0.0, 342.0, 48.0, 8.0, blue) +
    "," +
    text("BTN2_TXT", "PressedLabel", 121.0, 12.0, 100.0, 24.0, "Continue"),
  )
  let art = "{\"_class\":\"artboard\",\"do_objectID\":\"ART1\",\"name\":\"Demo\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":390,\"height\":844},\"layers\":[" +
    app_bar +
    "," +
    card +
    "," +
    button +
    "," +
    pressed +
    "," +
    tab_bar +
    "]}"
  let page = "{\"_class\":\"page\",\"do_objectID\":\"PAGE1\",\"name\":\"Page 1\",\"layers\":[" +
    art +
    "]}"
  let document = "{\"_class\":\"document\",\"pages\":[{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImmutablePage\",\"_ref\":\"pages/PAGE1\"}]}"
  let meta = "{\"version\":123,\"compatibilityVersion\":99}"
  let entries : Array[(String, Bytes)] = [
    ("document.json", @utf8.encode(document)),
    ("meta.json", @utf8.encode(meta)),
    ("user.json", @utf8.encode("{}")),
    ("pages/PAGE1.json", @utf8.encode(page)),
  ]
  match sketch_archive_write(entries) {
    Ok(b) => b
    Err(e) => abort("合成组件 sketch 失败：" + e)
  }
}

///|
test "sketch: 组件/交互识别只报告候选（app_bar/card/button/tab_bar）" {
  let imported = match sketch_import(sk_test_component_archive_bytes()) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let rec = imported.recognized
  assert_true(rec.contains("\"source\":\"sketch\""))
  assert_true(rec.contains("\"kind\":\"app_bar\",\"confidence\":\"high\""))
  assert_true(rec.contains("\"kind\":\"card\",\"confidence\":\"high\""))
  assert_true(rec.contains("\"kind\":\"button\",\"confidence\":\"high\""))
  assert_true(rec.contains("\"kind\":\"tab_bar\",\"confidence\":\"high\""))
  assert_true(rec.contains("\"state\":\"pressed\",\"base\":\"button\""))
  assert_true(rec.contains("\"unmatched\":[]"))
  // 单板 = 入口板，无出边 flow 不报缺口
  assert_true(rec.contains("\"interaction_gaps\":[]"))
  let summary = sketch_import_summary_json(imported)
  assert_true(summary.contains("\"recognized\":{\"v\":1,\"source\":\"sketch\""))
}

///|
test "sketch: 设计 spec 识别（source=sketch）与缺口上报" {
  let data = sk_test_archive_bytes()
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let spec = imported.design_spec
  // 识别稿随项目生效（后续 critique/norms/重生成读 project.design_spec）
  assert_eq(imported.project.design_spec, spec)
  assert_true(spec.contains("\"v\":1"))
  assert_true(spec.contains("\"source\":\"sketch\""))
  // 画板背景（白）成为 palette.background；浅色卡面成为 surface
  assert_true(spec.contains("\"background\":\"#ffffff\""))
  assert_true(spec.contains("\"surface\":\"#e6f2e6\""))
  // 字号 24 → body；圆角 8/12 → sm/md
  assert_true(spec.contains("\"body\":24"))
  assert_true(spec.contains("\"sm\":8"))
  assert_true(spec.contains("\"md\":12"))
  // 无彩色主色时不臆造品牌色，缺口上报
  let mut has_primary_gap = false
  for g in imported.spec_gaps.iter() {
    if g == "palette.primary" {
      has_primary_gap = true
    }
  }
  assert_true(has_primary_gap)
  // 摘要信封：spec 为合法对象、缺口为数组（空也必须是 []）
  let summary = sketch_import_summary_json(imported)
  assert_true(summary.contains("\"design_spec\":{\"v\":1,\"source\":\"sketch\""))
  assert_true(summary.contains("\"spec_gaps\":[\"palette.primary\""))
  assert_false(summary.contains("null"))
}

///|
test "sketch: 补丁回写保留原稿未知字段，更新/新增/删除生效" {
  let data = sk_test_archive_bytes()
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let project = imported.project
  let login = project.artboards.get("sk_board_0").unwrap()
  let doc = login.doc
  let title = match sk_find_node_by_name(doc, "Title") {
    Some(n) => n
    None => fail("缺少 Title")
  }
  let _ = doc.update_node(title.id, fn(n) { { ..n, text: "Welcome" } })
  let card = match sk_find_node_by_name(doc, "Card") {
    Some(n) => n
    None => fail("缺少 Card")
  }
  let _ = doc.update_node(card.id, fn(n) {
    { ..n, style: { ..n.style, fill: "#ff0000", corner_radius: 20.0, } }
  })
  let added = {
    ..Node::make("added_node", Text),
    name: "Added",
    text: "New",
    width: Fixed(120.0),
    height: Fixed(24.0),
    x: Fixed(16.0),
    y: Fixed(60.0),
  }
  let _ = doc.insert_node(added, doc.root_id)
  // 删除 Home 板的文本，验证补丁删除分支
  let home = project.artboards.get("sk_board_1").unwrap()
  let home_text = match sk_find_node_by_name(home.doc, "Home") {
    Some(n) => n
    None => fail("缺少 Home")
  }
  match project.delete_node(artboard="sk_board_1", node_id=home_text.id) {
    Ok(_) => ()
    Err(e) => fail("删除失败：" + e)
  }
  // 新增画板：补丁应追加并登记 meta.pagesAndArtboards
  let _ = project.create_artboard(name="Settings", width=390.0, height=844.0)
  let patched = match sketch_patch_export(data, project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_true(patched.updated >= 4)
  assert_eq(patched.added, 2)
  assert_eq(patched.removed, 1)
  // 原稿未知字段保留（userInfo/第三方插件数据）
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = match arch.json("pages/PAGE1.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  assert_true(page.stringify().contains("\"plugin\":\"keep-me\""))
  // 新增画板登记进 meta.pagesAndArtboards
  let meta = match arch.json("meta.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  assert_true(meta.stringify().contains("\"Settings\""))
  // 回写结果再导入：文本/样式/新增/删除全部生效
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  assert_eq(again.boards, 3)
  assert_true(again.texts >= 2)
  let login2 = again.project.artboards.get("sk_board_0").unwrap()
  assert_true(sk_find_text(login2.doc, "Welcome"))
  assert_true(sk_find_text(login2.doc, "New"))
  assert_false(sk_find_text(login2.doc, "Hello"))
  let card2 = match sk_find_node_by_name(login2.doc, "Card") {
    Some(n) => n
    None => fail("补丁后缺少 Card")
  }
  assert_eq(card2.style.fill, "#ff0000")
  assert_eq(card2.style.corner_radius, 20.0)
  let home2 = again.project.artboards.get("sk_board_1").unwrap()
  assert_false(sk_find_text(home2.doc, "Home"))
}

///|
test "sketch: 空集合信封为 []，缺页拒绝" {
  let data = sk_test_archive_bytes()
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail(e)
  }
  let summary = sketch_import_summary_json(imported)
  assert_true(summary.contains("\"warnings\":["))
  assert_true(summary.contains("\"lossy\":["))
  assert_false(summary.contains("null"))
  let exported = match sketch_export(imported.project) {
    Ok(r) => r
    Err(e) => fail(e)
  }
  let ej = sketch_export_summary_json(exported)
  assert_true(ej.contains("\"warnings\":[]"))
  assert_true(ej.contains("\"lossy\":[]"))
  // 空项目导出拒绝
  let empty = Project::new()
  match sketch_export(empty) {
    Err(e) => assert_eq(e, "sketch_no_artboards")
    Ok(_) => fail("空项目不应导出")
  }
}
