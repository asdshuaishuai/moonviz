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
  let rect = "{\"_class\":\"rectangle\",\"do_objectID\":\"RECT1\",\"name\":\"Card\",\"frame\":{\"_class\":\"rect\",\"x\":24,\"y\":160,\"width\":342,\"height\":120},\"fixedRadius\":12,\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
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
test "sketch: 设计 spec 识别（source=sketch）与缺口上报" {
  let data = sk_test_archive_bytes()
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let spec = imported.design_spec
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
