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
fn sk_test_color_alpha(r : Double, g : Double, b : Double, a : Double) -> String {
  "{\"_class\":\"color\",\"alpha\":" +
  a.to_string() +
  ",\"red\":" +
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
/// 两板归档，可分别给 ART1/ART2 打 isFlowHome（用于入口板识别/回写）。
fn sk_test_flow_home_archive(first_home : Bool, second_home : Bool) -> Bytes {
  let art = fn(id : String, name : String, x : Double, home : Bool) -> String {
    "{\"_class\":\"artboard\",\"do_objectID\":\"" +
    id +
    "\",\"name\":\"" +
    name +
    "\",\"frame\":{\"_class\":\"rect\",\"x\":" +
    x.to_string() +
    ",\"y\":0,\"width\":390,\"height\":844}" +
    (if home { ",\"isFlowHome\":true" } else { "" }) +
    ",\"layers\":[]}"
  }
  let page = "{\"_class\":\"page\",\"do_objectID\":\"PAGE1\",\"name\":\"Page 1\",\"layers\":[" +
    art("ART1", "Login", 0.0, first_home) +
    "," +
    art("ART2", "Home", 480.0, second_home) +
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
fn sk_test_has_text(items : Array[String], needle : String) -> Bool {
  for item in items.iter() {
    if item.contains(needle) {
      return true
    }
  }
  false
}

///|
test "sketch: isFlowHome 入口板识别与导出回写" {
  // 无标记：回退第一块（= runtime 默认起点），来源 default
  let plain = match sketch_import(sk_test_flow_home_archive(false, false)) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(plain.entry_board, "sk_board_0")
  assert_eq(plain.entry_source, "default")
  let plain_summary = sketch_import_summary_json(plain)
  assert_true(
    plain_summary.contains("\"entry_board\":\"sk_board_0\""),
    msg=plain_summary,
  )
  assert_true(plain_summary.contains("\"entry_source\":\"default\""))
  // ART2 标记 isFlowHome：入口跟随标记，而非板序
  let marked = match sketch_import(sk_test_flow_home_archive(false, true)) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(marked.entry_board, "sk_board_1")
  assert_eq(marked.entry_source, "isFlowHome")
  // 入口板随 Project 落库：runtime 默认起点 / norms 豁免 / 后续 MBT entry
  assert_eq(marked.project.entry_board, "sk_board_1")
  assert_eq(plain.project.entry_board, "sk_board_0")
  assert_eq(marked.project.norm_back_issues(artboard="sk_board_1").length(), 0)
  assert_true(marked.project.norm_back_issues(artboard="sk_board_0").length() > 0)
  let rt = match MoonVizRT::create(marked.project.clone()) {
    Ok(r) => r
    Err(e) => fail("runtime 创建失败：" + e)
  }
  assert_eq(rt.current_artboard(), "sk_board_1")
  // 交互缺口按真实入口板判定：非入口的板序第一块缺出边被报，入口板豁免
  assert_true(
    marked.recognized.contains(
      "{\"board\":\"sk_board_0\",\"missing\":[\"outgoing_flow\"]}",
    ),
    msg=marked.recognized,
  )
  assert_false(
    marked.recognized.contains(
      "{\"board\":\"sk_board_1\",\"missing\":[\"outgoing_flow\"]}",
    ),
    msg=marked.recognized,
  )
  assert_true(
    sketch_import_summary_json(marked).contains("\"entry_board\":\"sk_board_1\""),
  )
  // 导出默认：无 flow 时字典序第一块（与 runtime 默认一致）
  let auto = match sketch_export(marked.project) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  assert_eq(auto.entry_board, "sk_board_0")
  let auto_back = match sketch_import(auto.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  assert_eq(auto_back.entry_board, "sk_board_0")
  // 显式入口：isFlowHome 回写到指定板，再导入保持
  let explicit = match sketch_export(marked.project, entry_board="sk_board_1") {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  assert_eq(explicit.entry_board, "sk_board_1")
  assert_true(
    sketch_export_summary_json(explicit).contains("\"entry_board\":\"sk_board_1\""),
  )
  let explicit_back = match sketch_import(explicit.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  assert_eq(explicit_back.entry_board, "sk_board_1")
  assert_eq(explicit_back.entry_source, "isFlowHome")
  // 未知入口：告警并回退推断
  let fallback = match sketch_export(marked.project, entry_board="nope") {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  assert_eq(fallback.entry_board, "sk_board_0")
  assert_true(sk_test_has_text(fallback.warnings, "sketch_entry_board_unknown"))
  // 多个 isFlowHome：取第一个并告警
  let multi = match sketch_import(sk_test_flow_home_archive(true, true)) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(multi.entry_board, "sk_board_0")
  assert_true(sk_test_has_text(multi.warnings, "sketch_multiple_flow_home"))
  // 补丁显式入口：目标板写 true、其余板清 false，再导入保持
  let patch_in = sk_test_flow_home_archive(false, false)
  let patched = match sketch_patch_export(
    patch_in,
    plain.project,
    entry_board="sk_board_1",
  ) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_eq(patched.entry_board, "sk_board_1")
  let patched_back = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("补丁再导入失败：" + e)
  }
  assert_eq(patched_back.entry_board, "sk_board_1")
  assert_eq(patched_back.entry_source, "isFlowHome")
  // 补丁缺省：保留原稿 isFlowHome
  let preserved = match sketch_patch_export(
    sk_test_flow_home_archive(false, true),
    marked.project,
  ) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_eq(preserved.entry_board, "sk_board_1")
  let preserved_back = match sketch_import(preserved.bytes) {
    Ok(r) => r
    Err(e) => fail("补丁再导入失败：" + e)
  }
  assert_eq(preserved_back.entry_board, "sk_board_1")
  // 补丁未知入口：告警并保留原稿（无标记则仍回退 default）
  let invalid_patch = match sketch_patch_export(
    patch_in,
    plain.project,
    entry_board="nope",
  ) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_eq(invalid_patch.entry_board, "")
  assert_true(sk_test_has_text(invalid_patch.warnings, "sketch_entry_board_unknown"))
  let invalid_back = match sketch_import(invalid_patch.bytes) {
    Ok(r) => r
    Err(e) => fail("补丁再导入失败：" + e)
  }
  assert_eq(invalid_back.entry_board, "sk_board_0")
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
fn sk_find_text_node(doc : Document, want : String) -> Node? {
  for id in doc.nodes.keys() {
    match doc.nodes.get(id) {
      Some(n) => {
        let is_text = match n.kind {
          Text => true
          _ => false
        }
        if is_text && n.text == want {
          return Some(n)
        }
      }
      None => ()
    }
  }
  None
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
/// 通用合成归档：一个页面、一块 390×844 画板，layers 原样拼入；
/// extra 为额外的 images/ 等条目。
fn sk_test_archive_custom(
  layers : String,
  extra : Array[(String, Bytes)],
) -> Bytes {
  let art = "{\"_class\":\"artboard\",\"do_objectID\":\"ART1\",\"name\":\"Board\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":390,\"height\":844},\"layers\":[" +
    layers +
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
  for pair in extra.iter() {
    entries.push(pair)
  }
  match sketch_archive_write(entries) {
    Ok(b) => b
    Err(e) => abort("合成 sketch 失败：" + e)
  }
}

///|
fn sk_test_data_url_bytes(url : String) -> Bytes {
  let comma = match url.find(",") {
    Some(i) => i
    None => abort("bad data url")
  }
  @base64.decode(url[comma + 1:].to_owned()) catch {
    _ => abort("bad base64")
  }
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
/// 状态候选的 base 由图层名派生后必须 JSON 转义：图层名含 `"` 与 `\` 时，
/// recognized 与导入摘要仍必须是可解析的合法 JSON（修复前直接拼接会截断字符串）。
test "sketch: 状态候选 base 含引号/反斜杠仍是合法 JSON" {
  // 原始 JSON 中的图层名：Button \"Primary\"_C:\\Temp_pressed
  // （解析后即 Button "Primary"_C:\Temp_pressed）
  let escaped_name = "Button \\\"Primary\\\"_C:\\\\Temp_pressed"
  let group = "{\"_class\":\"group\",\"do_objectID\":\"BTNQ\",\"name\":\"" +
    escaped_name +
    "\",\"frame\":{\"_class\":\"rect\",\"x\":24,\"y\":24,\"width\":342,\"height\":48},\"layers\":[{\"_class\":\"rectangle\",\"do_objectID\":\"BTNQ_BG\",\"name\":\"Bg\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":342,\"height\":48},\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":{\"_class\":\"color\",\"alpha\":1,\"red\":0.2,\"green\":0.4,\"blue\":1.0}}]}}]}"
  let imported = match sketch_import(sk_test_archive_custom(group, [])) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let rec = imported.recognized
  // recognized 可解析；解析失败（截断/非法转义）即断言 false
  let rec_json = @json.parse(rec) catch {
    _ => @json.Json::null()
  }
  let mut states_count = -1
  let mut base = ""
  match rec_json {
    @json.Json::Object(obj) =>
      match obj.get("states") {
        Some(@json.Json::Array(states)) => {
          states_count = states.length()
          if states.length() > 0 {
            match states[0] {
              @json.Json::Object(st) =>
                match st.get("base") {
                  Some(@json.Json::String(b)) => base = b
                  _ => ()
                }
              _ => ()
            }
          }
        }
        _ => ()
      }
    _ => ()
  }
  // 只有组节点命中 pressed（子层 Bg 不命中），base 完整保留引号与反斜杠
  assert_eq(states_count, 1)
  assert_eq(base, "button \"primary\"_c:\\temp")
  // 摘要把 recognized 原样嵌入，也必须是合法 JSON 对象
  let summary = sketch_import_summary_json(imported)
  let summary_json = @json.parse(summary) catch {
    _ => @json.Json::null()
  }
  let mut summary_ok = false
  match summary_json {
    @json.Json::Object(_) => summary_ok = true
    _ => ()
  }
  assert_true(summary_ok)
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
  // 键名与引擎 spec 契约一致：text / muted，而不是 text_primary/text_secondary
  assert_true(spec.contains("\"text\":\""))
  assert_true(spec.contains("\"muted\":\""))
  assert_false(spec.contains("\"text_primary\":"))
  // 识别稿必须落到 DesignTokens：comply/生成按同一份配色判定
  assert_eq(imported.project.tokens.resolve_color("background"), "#ffffff")
  assert_eq(imported.project.tokens.resolve_color("surface"), "#e6f2e6")
  let tp = imported.project.tokens.resolve_color("text_primary")
  assert_true(tp == "#1a334d" || tp == "#111111")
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
  // 空集合信封必须是 JSON 数组且长度 0（不是裸 join / null）
  let parsed = @json.parse(summary) catch {
    _ => fail("summary 不是合法 JSON")
  }
  match parsed.value("warnings") {
    Some(v) =>
      match v.as_array() {
        Some(a) => assert_eq(a.length(), 0)
        None => fail("warnings 不是数组")
      }
    None => fail("缺少 warnings")
  }
  match parsed.value("lossy") {
    Some(v) =>
      match v.as_array() {
        Some(a) => assert_eq(a.length(), 0)
        None => fail("lossy 不是数组")
      }
    None => fail("缺少 lossy")
  }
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

///|
/// 三页 fixture：P1 空页 / P2 有图层无 artboard / P3 含 ART1。
/// 导入侧只在「无 artboard 且有图层」时整页建板，空页不产生板。
fn sk_test_three_page_archive_bytes() -> Bytes {
  let loose = "{\"_class\":\"rectangle\",\"do_objectID\":\"LOOSE1\",\"name\":\"Loose\",\"frame\":{\"_class\":\"rect\",\"x\":10,\"y\":10,\"width\":100,\"height\":40},\"fixedRadius\":0,\"style\":{\"fills\":[]}}"
  let p1 = "{\"_class\":\"page\",\"do_objectID\":\"PG_EMPTY\",\"name\":\"Empty\",\"layers\":[]}"
  let p2 = "{\"_class\":\"page\",\"do_objectID\":\"PG_LOOSE\",\"name\":\"Loose Page\",\"layers\":[" +
    loose +
    "]}"
  let art = "{\"_class\":\"artboard\",\"do_objectID\":\"ART1\",\"name\":\"Demo\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":390,\"height\":844},\"hasBackgroundColor\":false,\"layers\":[]}"
  let p3 = "{\"_class\":\"page\",\"do_objectID\":\"PG_ART\",\"name\":\"With Art\",\"layers\":[" +
    art +
    "]}"
  let document = "{\"_class\":\"document\",\"pages\":[{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImmutablePage\",\"_ref\":\"pages/PG_EMPTY\"},{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImmutablePage\",\"_ref\":\"pages/PG_LOOSE\"},{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImmutablePage\",\"_ref\":\"pages/PG_ART\"}]}"
  let meta = "{\"version\":123,\"compatibilityVersion\":99}"
  let entries : Array[(String, Bytes)] = [
    ("document.json", @utf8.encode(document)),
    ("meta.json", @utf8.encode(meta)),
    ("user.json", @utf8.encode("{}")),
    ("pages/PG_EMPTY.json", @utf8.encode(p1)),
    ("pages/PG_LOOSE.json", @utf8.encode(p2)),
    ("pages/PG_ART.json", @utf8.encode(p3)),
  ]
  match sketch_archive_write(entries) {
    Ok(b) => b
    Err(e) => abort("合成三页 sketch 失败：" + e)
  }
}

///|
/// 从补丁 JSON 文本里抽取 `"_ref":"images/..."` 引用（测试辅助）。
fn sk_test_image_refs(s : String) -> Array[String] {
  let out : Array[String] = []
  let parts = s.split("_ref\":\"images/").collect()
  for i in 1..<parts.length() {
    match parts[i].find("\"") {
      Some(end) => out.push("images/" + parts[i][0:end].to_owned())
      None => ()
    }
  }
  out
}

///|
/// 1×1 PNG（data URL），用于补丁新增 bitmap。
let sk_test_png_data_url : String = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="

///|
/// 另一张 1×1 PNG：用于验证“改图”后补丁真的换了归档字节。
let sk_test_png_data_url2 : String = "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="

///|
test "sketch: 空页不消耗 sk_board 序号，后续画板不被误删" {
  let data = sk_test_three_page_archive_bytes()
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(imported.boards, 2)
  // 导入后立即补丁：P1 空页不占位，P2 占位 sk_board_0，P3 配 sk_board_1
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_eq(patched.boards, 2)
  assert_eq(patched.removed, 0)
  let mut empty_warn = false
  for w in patched.warnings.iter() {
    if w == "sketch_patch_page_without_artboard: Empty" {
      empty_warn = true
    }
  }
  assert_false(empty_warn)
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let p3 = match arch.json("pages/PG_ART.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  assert_true(p3.stringify().contains("\"do_objectID\":\"ART1\""))
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  assert_eq(again.boards, 2)
}

///|
test "sketch: 补丁新增 bitmap 写入图片字节（组内新增 + 新增画板）" {
  let data = sk_test_archive_bytes()
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let project = imported.project
  // (a) sk_board_0 新建 Group，组内插入 Image
  let login = project.artboards.get("sk_board_0").unwrap()
  let doc = login.doc
  let group = {
    ..Node::make("patch_group", Group),
    name: "Patch Group",
    width: Fixed(160.0),
    height: Fixed(120.0),
    x: Fixed(40.0),
    y: Fixed(300.0),
  }
  assert_true(doc.insert_node(group, doc.root_id))
  let pic = {
    ..Node::make("patch_pic", Image),
    name: "Patch Pic",
    text: sk_test_png_data_url,
    width: Fixed(64.0),
    height: Fixed(64.0),
    x: Fixed(0.0),
    y: Fixed(0.0),
  }
  assert_true(doc.insert_node(pic, "patch_group"))
  // (b) 新建 gallery 画板，插入 Image
  let gallery = project.create_artboard(name="gallery", width=390.0, height=844.0)
  let gdoc = project.artboards.get(gallery).unwrap().doc
  let gpic = {
    ..Node::make("gallery_pic", Image),
    name: "Gallery Pic",
    text: sk_test_png_data_url,
    width: Fixed(120.0),
    height: Fixed(80.0),
    x: Fixed(16.0),
    y: Fixed(16.0),
  }
  assert_true(gdoc.insert_node(gpic, gdoc.root_id))
  let patched = match sketch_patch_export(data, project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  // 两条 images/ 条目、无重名
  let image_names : Array[String] = []
  for name in arch.names.iter() {
    if name.has_prefix("images/") {
      image_names.push(name)
    }
  }
  assert_eq(image_names.length(), 2)
  let unique : Map[String, Bool] = Map([])
  for name in arch.names.iter() {
    unique.set(name, true)
  }
  assert_eq(unique.length(), arch.names.length())
  // 两个 bitmap 的 _ref 都能在归档条目中找到
  let page = match arch.json("pages/PAGE1.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let refs = sk_test_image_refs(page.stringify())
  assert_eq(refs.length(), 2)
  for r in refs.iter() {
    assert_true(arch.has(r))
  }
  // 再导入：图片字节随归档回读，无缺失告警
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  assert_true(again.images >= 2)
  let mut image_missing = false
  for w in again.warnings.iter() {
    if w.contains("sketch_image_missing") {
      image_missing = true
    }
  }
  assert_false(image_missing)
}

///|
/// 子串出现次数（测试辅助）。
fn sk_test_count(hay : String, needle : String) -> Int {
  hay.split(needle).collect().length() - 1
}

///|
/// 回归：补丁从不读 project.flows——删旧边/改向/新增导航都被保留为旧图。
/// 补丁必须按 project.flows 重写：旧边删除、改向落到原稿 do_objectID。
test "sketch: 补丁回写既有节点 flow（删旧边/改向，destination 用原稿 ID）" {
  let data = sk_test_archive_bytes()
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let project = imported.project
  assert_eq(project.flows.length(), 1)
  let home = project.artboards.get("sk_board_1").unwrap()
  let home_text = match sk_find_node_by_name(home.doc, "Home") {
    Some(n) => n
    None => fail("缺少 Home 文本")
  }
  // 删旧边（Login BTN1 → Home），改由 Home 文本 → Login
  project.flows = []
  project.add_flow(
    from="sk_board_1",
    to="sk_board_0",
    trigger="tap:" + home_text.id,
  )
  // 非 tap trigger 不写入 Sketch flow，lossy 上报
  project.add_flow(from="sk_board_0", to="sk_board_1", trigger="swipe_left")
  let patched = match sketch_patch_export(data, project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let mut unsupported = false
  for l in patched.lossy.iter() {
    if l.contains("sketch_flow_trigger_unsupported") {
      unsupported = true
    }
  }
  assert_true(unsupported, msg="swipe_left 应上报 unsupported")
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let mut page_name = ""
  for name in arch.names.iter() {
    if name.has_prefix("pages/") && name.has_suffix(".json") {
      page_name = name
      break
    }
  }
  let page_s = match arch.json(page_name) {
    Ok(j) => j.stringify()
    Err(e) => fail(e)
  }
  // 恰 1 条 flow，且 destination 是原稿画板 ART1（不是 hash）
  assert_eq(sk_test_count(page_s, "\"destinationArtboardID\""), 1)
  assert_true(page_s.contains("\"destinationArtboardID\":\"ART1\""), msg=page_s)
  assert_false(page_s.contains("\"destinationArtboardID\":\"ART2\""))
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  assert_eq(again.project.flows.length(), 1)
  let edge = again.project.flows[0]
  assert_eq(edge.from, "sk_board_1")
  assert_eq(edge.to, "sk_board_0")
  assert_eq(edge.trigger, "tap:" + home_text.id)
  let mut dest_unknown = false
  for w in again.warnings.iter() {
    if w.contains("sketch_flow_dest_unknown") {
      dest_unknown = true
    }
  }
  assert_false(dest_unknown, msg=again.warnings.join("; "))
}

///|
/// 回归：新增子节点分支曾给 sk_export_node 传 Map([])，新节点的 tap 边
/// 不写进 Sketch。补丁必须把本板 flow_map 传入新增节点导出。
test "sketch: 补丁回写新增节点 flow（sk_export_node 传 flow_map）" {
  let data = sk_test_archive_bytes()
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let project = imported.project
  let login = project.artboards.get("sk_board_0").unwrap()
  let nav = {
    ..Node::make("patch_nav", Rect),
    name: "Patch Nav",
    width: Fixed(120.0),
    height: Fixed(44.0),
    x: Fixed(24.0),
    y: Fixed(760.0),
  }
  assert_true(login.doc.insert_node(nav, login.doc.root_id))
  project.add_flow(from="sk_board_0", to="sk_board_1", trigger="tap:patch_nav")
  let patched = match sketch_patch_export(data, project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  // 原 BTN1 边 + 新增 patch_nav 边
  let mut same_pair = 0
  for f in again.project.flows.iter() {
    if f.from == "sk_board_0" && f.to == "sk_board_1" {
      same_pair = same_pair + 1
    }
  }
  assert_eq(same_pair, 2, msg="新增节点边应写入")
  let expected_id = sanitize_id("sk_" + sketch_uuid("sk_board_0:patch_nav"))
  let mut found = false
  for f in again.project.flows.iter() {
    if f.trigger == "tap:" + expected_id {
      found = true
    }
  }
  assert_true(found, msg="缺少新增节点 flow: " + expected_id)
}

///|
/// 回归：新增板走 sk_export_artboard，flow 固定用 hash UUID，指向既有
/// 原稿板的 destination 变成不存在的 UUID（再导入 sketch_flow_dest_unknown）。
/// 补丁必须传入 board→原稿 do_objectID 映射，仅新板回退 hash。
test "sketch: 补丁回写新增板 flow（destination 用原稿 do_objectID）" {
  let data = sk_test_archive_bytes()
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let project = imported.project
  let detail = project.create_artboard(name="detail", width=390.0, height=844.0)
  let ddoc = project.artboards.get(detail).unwrap().doc
  let btn = {
    ..Node::make("detail_btn", Rect),
    name: "Detail Btn",
    width: Fixed(120.0),
    height: Fixed(44.0),
    x: Fixed(24.0),
    y: Fixed(700.0),
  }
  assert_true(ddoc.insert_node(btn, ddoc.root_id))
  project.add_flow(from=detail, to="sk_board_0", trigger="tap:detail_btn")
  let patched = match sketch_patch_export(data, project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  assert_eq(again.project.flows.length(), 2, msg="原边 + 新板边")
  let expected_id = sanitize_id("sk_" + sketch_uuid(detail + ":detail_btn"))
  let mut found = false
  for f in again.project.flows.iter() {
    if f.from == "sk_board_2" &&
      f.to == "sk_board_0" &&
      f.trigger == "tap:" + expected_id {
      found = true
    }
  }
  assert_true(found, msg="新增板 flow 缺失或 destination 未解析")
  let mut dest_unknown = false
  for w in again.warnings.iter() {
    if w.contains("sketch_flow_dest_unknown") {
      dest_unknown = true
    }
  }
  assert_false(dest_unknown, msg=again.warnings.join("; "))
}

///|
/// 图案/渐变 fill：补丁在 project fill=none 时曾无条件清空 fills 且无
/// lossy。未映射的非实底 fill 必须原样保留并上报；实底置 none 仍清空。
fn sk_test_fills_archive_bytes() -> Bytes {
  let red = sk_test_color(1.0, 0.0, 0.0)
  let pattern = "{\"_class\":\"rectangle\",\"do_objectID\":\"PAT1\",\"name\":\"Pattern\",\"frame\":{\"_class\":\"rect\",\"x\":24,\"y\":100,\"width\":100,\"height\":100},\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":4,\"image\":{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImageData\",\"_ref\":\"images/pattern.png\"},\"patternFillType\":1,\"patternTileScale\":1}],\"borders\":[]}}"
  let solid = "{\"_class\":\"rectangle\",\"do_objectID\":\"SOL1\",\"name\":\"Solid\",\"frame\":{\"_class\":\"rect\",\"x\":24,\"y\":220,\"width\":100,\"height\":100},\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    red +
    "}],\"borders\":[]}}"
  let art = "{\"_class\":\"artboard\",\"do_objectID\":\"ART1\",\"name\":\"Fills\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":390,\"height\":844},\"layers\":[" +
    pattern +
    "," +
    solid +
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
    Err(e) => abort("合成 fills sketch 失败：" + e)
  }
}

///|
test "sketch: 补丁保留未映射图案 fills，实底置 none 仍清空" {
  let data = sk_test_fills_archive_bytes()
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let project = imported.project
  let ab = project.artboards.get("sk_board_0").unwrap()
  let solid = match sk_find_node_by_name(ab.doc, "Solid") {
    Some(n) => n
    None => fail("缺少 Solid")
  }
  // 项目把实底 fill 置 none；图案节点导入即 none（未映射）
  let _ = ab.doc.update_node(solid.id, fn(n) {
    { ..n, style: { ..n.style, fill: "none" } }
  })
  let patched = match sketch_patch_export(data, project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let mut kept = false
  for l in patched.lossy.iter() {
    if l.contains("sketch_patch_fill_kept") {
      kept = true
    }
  }
  assert_true(kept, msg="图案 fill 保留应上报 lossy")
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let mut page_name = ""
  for name in arch.names.iter() {
    if name.has_prefix("pages/") && name.has_suffix(".json") {
      page_name = name
      break
    }
  }
  let page_s = match arch.json(page_name) {
    Ok(j) => j.stringify()
    Err(e) => fail(e)
  }
  assert_eq(sk_test_count(page_s, "\"fillType\":4"), 1, msg=page_s)
  // 实底置 none 仍清空：不再有 fillType 0，且出现空 fills
  assert_eq(sk_test_count(page_s, "\"fillType\":0"), 0, msg=page_s)
  assert_true(page_s.contains("\"fills\":[]"), msg=page_s)
}

///|
test "sketch: fill=none 清空已建模渐变 fill" {
  let red = sk_test_color(1.0, 0.0, 0.0)
  let blue = sk_test_color(0.0, 0.0, 1.0)
  let grad = "{\"isEnabled\":true,\"fillType\":1,\"gradient\":{\"_class\":\"gradient\",\"gradientType\":0,\"from\":{\"_class\":\"point\",\"x\":0.0,\"y\":0.0},\"to\":{\"_class\":\"point\",\"x\":1.0,\"y\":0.0},\"stops\":[{\"_class\":\"gradientStop\",\"position\":0,\"color\":" +
    red +
    "},{\"_class\":\"gradientStop\",\"position\":1,\"color\":" +
    blue +
    "}]}}"
  let style = ",\"style\":{\"fills\":[" + grad + "]}"
  let data = sk_test_archive_custom(
    sk_test_rect_layer("G0", "GradNone", 0.0, 0.0, 100.0, 20.0, extra=style),
    [],
  )
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "GradNone") {
    Some(v) => v
    None => fail("缺少 GradNone")
  }
  let _ = doc.update_node(n.id, fn(v) {
    { ..v, style: { ..v.style, fill: "none" } }
  })
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_false(
    sk_test_has_lossy(patched.lossy, "sketch_patch_fill_kept"),
    msg=patched.lossy.join("; "),
  )
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = match arch.json("pages/PAGE1.json") {
    Ok(j) => j.stringify()
    Err(e) => fail(e)
  }
  assert_true(page.contains("\"fills\":[]"), msg=page)
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let rdoc = again.project.artboards.get("sk_board_0").unwrap().doc
  let rn = match sk_find_node_by_name(rdoc, "GradNone") {
    Some(v) => v
    None => fail("再导入缺少 GradNone")
  }
  assert_eq(rn.style.fill, "none")
}

///|
test "sketch: 单图元 shapeGroup 落 Rect，不再误报自由路径降级" {
  let red = sk_test_color(1.0, 0.0, 0.0)
  let child = sk_test_rect_layer("SG_CHILD", "Rectangle", 0.0, 0.0, 100.0, 100.0)
  let style = ",\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    red +
    "}]}"
  let group = "{\"_class\":\"shapeGroup\",\"do_objectID\":\"SG1\",\"name\":\"Compound\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100}" +
    style +
    ",\"layers\":[" +
    child +
    "]}"
  let data = sk_test_archive_custom(group, [])
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_false(
    sk_test_has_lossy(imported.lossy, "sketch_shape_unsupported"),
    msg=imported.lossy.join("; "),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "Compound") {
    Some(v) => v
    None => fail("缺少 Compound")
  }
  match n.kind {
    Rect => ()
    _ => fail("shapeGroup 单图元应为 Rect")
  }
  assert_eq(n.style.fill, "#ff0000")
}

///|
fn sk_test_has_lossy(lossy : Array[String], needle : String) -> Bool {
  for l in lossy.iter() {
    if l.contains(needle) {
      return true
    }
  }
  false
}

///|
fn sk_test_count_lossy(lossy : Array[String], needle : String) -> Int {
  let mut n = 0
  for l in lossy.iter() {
    if l.contains(needle) {
      n = n + 1
    }
  }
  n
}

///|
test "sketch: 补丁更新既有 bitmap 的图片数据与引用" {
  let old_bytes = sk_test_data_url_bytes(sk_test_png_data_url)
  let bitmap = "{\"_class\":\"bitmap\",\"do_objectID\":\"PIC1\",\"name\":\"Pic\",\"frame\":{\"_class\":\"rect\",\"x\":10,\"y\":10,\"width\":64,\"height\":64},\"image\":{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImageData\",\"_ref\":\"images/old.png\"}}"
  let data = sk_test_archive_custom(bitmap, [("images/old.png", old_bytes)])
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let pic = match sk_find_node_by_name(doc, "Pic") {
    Some(n) => n
    None => fail("缺少 Pic")
  }
  let _ = doc.update_node(pic.id, fn(n) {
    { ..n, text: sk_test_png_data_url2 }
  })
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let mut page_name = ""
  for name in arch.names.iter() {
    if name.has_prefix("pages/") && name.has_suffix(".json") {
      page_name = name
      break
    }
  }
  let page_s = match arch.json(page_name) {
    Ok(j) => j.stringify()
    Err(e) => fail(e)
  }
  assert_false(page_s.contains("images/old.png"), msg=page_s)
  let want = @base64.encode(
    sk_test_data_url_bytes(sk_test_png_data_url2).exact_view(),
  )
  let mut found = false
  for name in arch.names.iter() {
    if name.has_prefix("images/") {
      match arch.entries.get(name) {
        Some(b) =>
          if @base64.encode(b.exact_view()) == want {
            found = true
          }
        None => ()
      }
    }
  }
  assert_true(found, msg="新图片字节未写入归档")
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let doc2 = again.project.artboards.get("sk_board_0").unwrap().doc
  let pic2 = match sk_find_node_by_name(doc2, "Pic") {
    Some(n) => n
    None => fail("再导入缺少 Pic")
  }
  assert_eq(pic2.text, sk_test_png_data_url2)
}

///|
test "sketch: 补丁递归 symbol/未知容器子层" {
  let label = "{\"_class\":\"text\",\"do_objectID\":\"SYMTXT\",\"name\":\"Label\",\"frame\":{\"_class\":\"rect\",\"x\":8,\"y\":8,\"width\":100,\"height\":24},\"textBehaviour\":0,\"attributedString\":{\"_class\":\"attributedString\",\"string\":\"Label\",\"attributes\":[{\"_class\":\"stringAttribute\",\"location\":0,\"length\":5,\"attributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter\",\"size\":16}}}}]}}"
  let symbol = "{\"_class\":\"symbolMaster\",\"do_objectID\":\"SYM1\",\"symbolID\":\"SYMID\",\"name\":\"Symbol\",\"frame\":{\"_class\":\"rect\",\"x\":20,\"y\":40,\"width\":160,\"height\":80},\"layers\":[" +
    label +
    "]}"
  let data = sk_test_archive_custom(symbol, [])
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_flattened"),
    msg="symbol 摊平应上报",
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = match sk_find_node_by_name(doc, "Label") {
    Some(n) => n
    None => fail("缺少 Label")
  }
  let _ = doc.update_node(node.id, fn(n) {
    { ..n, text: "Changed" }
  })
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let mut page_name = ""
  for name in arch.names.iter() {
    if name.has_prefix("pages/") && name.has_suffix(".json") {
      page_name = name
      break
    }
  }
  let page_s = match arch.json(page_name) {
    Ok(j) => j.stringify()
    Err(e) => fail(e)
  }
  assert_true(page_s.contains("\"string\":\"Changed\""), msg=page_s)
  // 导入落 Fixed/Fixed；补丁按 Project SizeSpec 修正原稿 Flexible 行为
  assert_true(page_s.contains("\"textBehaviour\":2"), msg=page_s)
}

///|
test "sketch: 渐变/图案/多填充导入上报 lossy key" {
  let blue = sk_test_color(0.2, 0.4, 1.0)
  let grad = "{\"_class\":\"rectangle\",\"do_objectID\":\"GRAD1\",\"name\":\"Grad\",\"frame\":{\"_class\":\"rect\",\"x\":10,\"y\":10,\"width\":100,\"height\":40},\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":1,\"gradient\":{\"stops\":[]}}]}}"
  let pat = "{\"_class\":\"rectangle\",\"do_objectID\":\"PAT1\",\"name\":\"Pat\",\"frame\":{\"_class\":\"rect\",\"x\":10,\"y\":60,\"width\":100,\"height\":40},\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":4,\"pattern\":{}}]}}"
  let multi = "{\"_class\":\"rectangle\",\"do_objectID\":\"MULTI1\",\"name\":\"Multi\",\"frame\":{\"_class\":\"rect\",\"x\":10,\"y\":110,\"width\":100,\"height\":40},\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    blue +
    "},{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    blue +
    "}]}}"
  let constrained = "{\"_class\":\"rectangle\",\"do_objectID\":\"CON1\",\"name\":\"Constrained\",\"frame\":{\"_class\":\"rect\",\"x\":10,\"y\":160,\"width\":100,\"height\":40,\"constrainProportions\":true},\"resizingConstraint\":12,\"style\":{\"fills\":[]}}"
  let data = sk_test_archive_custom(
    grad + "," + pat + "," + multi + "," + constrained,
    [("fonts/test.ttf", @utf8.encode("fake-font"))],
  )
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_gradient_empty"))
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_pattern_image_missing"))
  assert_false(sk_test_has_lossy(imported.lossy, "sketch_multi_fill"))
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_font_embedded"))
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_constraint_lost: Constrained"))
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_constraint_lost: Constrained (proportions)"))
}

///|
test "sketch: 无 do_objectID 图层按结构路径原地回写（未知字段保留）" {
  let text = "{\"_class\":\"text\",\"name\":\"NoId\",\"frame\":{\"_class\":\"rect\",\"x\":12,\"y\":20,\"width\":120,\"height\":24},\"userInfo\":{\"plugin\":\"keep-me\"},\"attributedString\":{\"_class\":\"attributedString\",\"string\":\"Before\",\"attributes\":[{\"_class\":\"stringAttribute\",\"location\":0,\"length\":6,\"attributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter\",\"size\":16}}}}]}}"
  let data = sk_test_archive_custom(text, [])
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = match sk_find_node_by_name(doc, "NoId") {
    Some(n) => n
    None => fail("缺少 NoId")
  }
  let _ = doc.update_node(node.id, fn(n) {
    { ..n, text: "After" }
  })
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let mut page_name = ""
  for name in arch.names.iter() {
    if name.has_prefix("pages/") && name.has_suffix(".json") {
      page_name = name
      break
    }
  }
  let page_s = match arch.json(page_name) {
    Ok(j) => j.stringify()
    Err(e) => fail(e)
  }
  assert_true(page_s.contains("\"string\":\"After\""), msg=page_s)
  assert_true(page_s.contains("\"plugin\":\"keep-me\""), msg=page_s)
  assert_eq(sk_test_count(page_s, "\"_class\":\"text\""), 1, msg=page_s)
}

///|
fn sk_test_find_layer(layers : Array[@json.Json], name : String) -> @json.Json? {
  for l in layers.iter() {
    if sk_jstr(l, "name") == name {
      return Some(l)
    }
  }
  None
}

///|
test "sketch: 导出按 solve() 绝对 rect 转父相对 frame" {
  let p = Project::new()
  let ab = p.create_artboard(name="layout", width=390.0, height=844.0)
  let doc = p.artboards.get(ab).unwrap().doc
  // CenterInParent + Hug：旧实现落 x=0 / width=100
  let centered = {
    ..Node::make("centered", Text),
    name: "Centered",
    text: "Hi",
    x: CenterInParent,
    y: Fixed(40.0),
    width: Hug,
    height: Hug,
  }
  let _ = doc.insert_node(centered, doc.root_id)
  // AlignEnd：旧实现落 x=0
  let right = {
    ..Node::make("right", Rect),
    name: "Right",
    x: AlignEnd(16.0),
    y: Fixed(100.0),
    width: Fixed(40.0),
    height: Fixed(20.0),
  }
  let _ = doc.insert_node(right, doc.root_id)
  // Fill：旧实现落 width=100
  let fill = {
    ..Node::make("fill", Rect),
    name: "Fill",
    x: Fixed(10.0),
    y: Fixed(130.0),
    width: Fill,
    height: Fixed(20.0),
  }
  let _ = doc.insert_node(fill, doc.root_id)
  // 嵌套组：子层 frame 必须相对组，而不是绝对坐标
  let card = {
    ..Node::make("card", Group),
    name: "Card",
    x: Fixed(50.0),
    y: Fixed(200.0),
    width: Fixed(200.0),
    height: Fixed(100.0),
  }
  let _ = doc.insert_node(card, doc.root_id)
  let inner = {
    ..Node::make("inner", Text),
    name: "Inner",
    text: "X",
    x: CenterInParent,
    y: CenterInParent,
    width: Hug,
    height: Hug,
  }
  let _ = doc.insert_node(inner, "card")
  let solved = solve(doc)
  let exported = match sketch_export(p) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  let archive = match SketchArchive::open(exported.bytes) {
    Ok(a) => a
    Err(e) => fail("打开导出归档失败：" + e)
  }
  let mut page_file = ""
  for name in archive.names.iter() {
    if name.starts_with("pages/") {
      page_file = name
      break
    }
  }
  if page_file == "" {
    fail("导出归档缺页面")
  }
  let page = match archive.json(page_file) {
    Ok(j) => j
    Err(e) => fail("页面 JSON 解析失败：" + e)
  }
  let art = sk_jarr(page, "layers")[0]
  let layers = sk_jarr(art, "layers")
  // 绝对坐标 = 父相对（artboard root 在 0,0）
  let centered_json = match sk_test_find_layer(layers, "Centered") {
    Some(j) => j
    None => fail("缺 Centered")
  }
  let cf = match sk_jobj(centered_json, "frame") {
    Some(f) => f
    None => fail("Centered 缺 frame")
  }
  let cr = match solved.rect_of("centered") {
    Some(r) => r
    None => fail("求解缺 centered")
  }
  assert_eq(sk_jnum(cf, "x", fallback=-1.0), cr.x)
  assert_eq(sk_jnum(cf, "y", fallback=-1.0), cr.y)
  assert_eq(sk_jnum(cf, "width", fallback=-1.0), cr.width)
  assert_eq(sk_jnum(cf, "height", fallback=-1.0), cr.height)
  let right_json = match sk_test_find_layer(layers, "Right") {
    Some(j) => j
    None => fail("缺 Right")
  }
  let rf = match sk_jobj(right_json, "frame") {
    Some(f) => f
    None => fail("Right 缺 frame")
  }
  let rr = match solved.rect_of("right") {
    Some(r) => r
    None => fail("求解缺 right")
  }
  assert_eq(sk_jnum(rf, "x", fallback=-1.0), rr.x)
  assert_eq(sk_jnum(rf, "x", fallback=-1.0), 334.0)
  let fill_json = match sk_test_find_layer(layers, "Fill") {
    Some(j) => j
    None => fail("缺 Fill")
  }
  let ff = match sk_jobj(fill_json, "frame") {
    Some(f) => f
    None => fail("Fill 缺 frame")
  }
  assert_eq(sk_jnum(ff, "width", fallback=-1.0), 380.0)
  // 嵌套组：组相对 artboard，子层相对组
  let card_json = match sk_test_find_layer(layers, "Card") {
    Some(j) => j
    None => fail("缺 Card")
  }
  let card_f = match sk_jobj(card_json, "frame") {
    Some(f) => f
    None => fail("Card 缺 frame")
  }
  assert_eq(sk_jnum(card_f, "x", fallback=-1.0), 50.0)
  assert_eq(sk_jnum(card_f, "y", fallback=-1.0), 200.0)
  let inner_json = match sk_test_find_layer(sk_jarr(card_json, "layers"), "Inner") {
    Some(j) => j
    None => fail("缺 Inner")
  }
  let in_f = match sk_jobj(inner_json, "frame") {
    Some(f) => f
    None => fail("Inner 缺 frame")
  }
  let ir = match solved.rect_of("inner") {
    Some(r) => r
    None => fail("求解缺 inner")
  }
  assert_eq(sk_jnum(in_f, "x", fallback=-1.0), ir.x - 50.0)
  assert_eq(sk_jnum(in_f, "y", fallback=-1.0), ir.y - 200.0)
  assert_eq(sk_jnum(in_f, "width", fallback=-1.0), ir.width)
}

///|
test "sketch: 非法 data URL 导出为矩形占位，不产生悬空图片引用" {
  let p = Project::new()
  let ab = p.create_artboard(name="img", width=390.0, height=844.0)
  let doc = p.artboards.get(ab).unwrap().doc
  let bad = {
    ..Node::make("bad", Image),
    name: "Bad",
    text: "data:image/png;base64,!!!not-base64!!!",
    width: Fixed(120.0),
    height: Fixed(80.0),
  }
  let _ = doc.insert_node(bad, doc.root_id)
  let exported = match sketch_export(p) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(exported.lossy, "sketch_image_not_embedded"),
    msg=exported.lossy.join("; "),
  )
  let archive = match SketchArchive::open(exported.bytes) {
    Ok(a) => a
    Err(e) => fail("打开导出归档失败：" + e)
  }
  for name in archive.names.iter() {
    assert_false(
      name == "images/missing.png",
      msg="不得写入悬空 images/missing.png",
    )
  }
  let mut page_file = ""
  for name in archive.names.iter() {
    if name.starts_with("pages/") {
      page_file = name
      break
    }
  }
  let page = match archive.json(page_file) {
    Ok(j) => j
    Err(e) => fail("页面 JSON 解析失败：" + e)
  }
  let art = sk_jarr(page, "layers")[0]
  let layer = match sk_test_find_layer(sk_jarr(art, "layers"), "Bad") {
    Some(j) => j
    None => fail("缺 Bad")
  }
  assert_eq(sk_jclass(layer), "rectangle")
  // 占位矩形保持原尺寸
  let f = match sk_jobj(layer, "frame") {
    Some(x) => x
    None => fail("Bad 缺 frame")
  }
  assert_eq(sk_jnum(f, "width", fallback=-1.0), 120.0)
  assert_eq(sk_jnum(f, "height", fallback=-1.0), 80.0)
}

///|
test "sketch: fill alpha 进 paint 栈，节点 opacity 只取 context opacity" {
  let faded = sk_test_color_alpha(0.2, 0.4, 1.0, 0.5)
  let rect = "{\"_class\":\"rectangle\",\"do_objectID\":\"FADE1\",\"name\":\"Faded\",\"frame\":{\"_class\":\"rect\",\"x\":10,\"y\":10,\"width\":100,\"height\":40},\"style\":{\"fills\":[{\"isEnabled\":true,\"color\":" +
    faded +
    "}],\"contextSettings\":{\"_class\":\"graphicsContextSettings\",\"opacity\":0.8}}}"
  let text = "{\"_class\":\"text\",\"do_objectID\":\"FADE2\",\"name\":\"FadedText\",\"frame\":{\"_class\":\"rect\",\"x\":10,\"y\":60,\"width\":100,\"height\":24},\"style\":{\"contextSettings\":{\"_class\":\"graphicsContextSettings\",\"opacity\":0.8}},\"attributedString\":{\"_class\":\"attributedString\",\"string\":\"Hi\",\"attributes\":[{\"_class\":\"stringAttribute\",\"location\":0,\"length\":2,\"attributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter\",\"size\":16}},\"MSAttributedStringColorAttribute\":" +
    faded +
    "}}]}}"
  let imported = match sketch_import(sk_test_archive_custom(rect + "," + text, [])) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let rn = match sk_find_node_by_name(doc, "Faded") {
    Some(n) => n
    None => fail("缺 Faded")
  }
  assert_eq(rn.style.opacity, 0.8)
  assert_true(rn.style.fill.contains("*0.5"), msg=rn.style.fill)
  let tn = match sk_find_node_by_name(doc, "FadedText") {
    Some(n) => n
    None => fail("缺 FadedText")
  }
  assert_eq(tn.style.opacity, 0.4)
}

///|
test "sketch: 补丁按 Project children 顺序回写 reorder" {
  let a = "{\"_class\":\"rectangle\",\"do_objectID\":\"RA\",\"name\":\"A\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":40},\"style\":{\"fills\":[]}}"
  let b = "{\"_class\":\"rectangle\",\"do_objectID\":\"RB\",\"name\":\"B\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":50,\"width\":100,\"height\":40},\"style\":{\"fills\":[]}}"
  let data = sk_test_archive_custom(a + "," + b, [])
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let na = match sk_find_node_by_name(doc, "A") {
    Some(n) => n
    None => fail("缺 A")
  }
  // A 原在 B 之前；front 后 Project 顺序应为 B、A
  match imported.project.reorder_node(
    artboard="sk_board_0",
    node_id=na.id,
    order="front",
  ) {
    Ok(_) => ()
    Err(e) => fail("reorder 失败：" + e)
  }
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let root = again.project.artboards.get("sk_board_0").unwrap().doc
  let rn = root.nodes.get(root.root_id).unwrap()
  assert_eq(rn.children.length(), 2)
  assert_eq(root.nodes.get(rn.children[0]).unwrap().name, "B")
  assert_eq(root.nodes.get(rn.children[1]).unwrap().name, "A")
}

///|
test "sketch: 补丁按导入规则反查重复 do_objectID 的 _1 后缀" {
  let t1 = "{\"_class\":\"text\",\"do_objectID\":\"DUP1\",\"name\":\"First\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":24},\"attributedString\":{\"_class\":\"attributedString\",\"string\":\"One\",\"attributes\":[{\"_class\":\"stringAttribute\",\"location\":0,\"length\":3,\"attributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter\",\"size\":16}}}}]}}"
  let t2 = "{\"_class\":\"text\",\"do_objectID\":\"DUP1\",\"name\":\"Second\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":30,\"width\":100,\"height\":24},\"attributedString\":{\"_class\":\"attributedString\",\"string\":\"Two\",\"attributes\":[{\"_class\":\"stringAttribute\",\"location\":0,\"length\":3,\"attributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter\",\"size\":16}}}}]}}"
  let data = sk_test_archive_custom(t1 + "," + t2, [])
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  assert_true(doc.nodes.contains("sk_dup1"))
  assert_true(doc.nodes.contains("sk_dup1_1"))
  // R12：重复 do_objectID 恰好上报一条 sketch_duplicate_oid；两节点均保留
  // 原稿 raw oid provenance。
  assert_eq(sk_test_count_lossy(imported.lossy, "sketch_duplicate_oid"), 1)
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_duplicate_oid: DUP1"))
  let n1 = match sk_find_node_by_name(doc, "First") {
    Some(n) => n
    None => fail("缺 First")
  }
  let n2 = match sk_find_node_by_name(doc, "Second") {
    Some(n) => n
    None => fail("缺 Second")
  }
  assert_eq(n1.style.sketch_oid, "DUP1")
  assert_eq(n2.style.sketch_oid, "DUP1")
  let _ = doc.update_node(n1.id, fn(n) { { ..n, text: "Changed1", } })
  let _ = doc.update_node(n2.id, fn(n) { { ..n, text: "Changed2", } })
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let doc2 = again.project.artboards.get("sk_board_0").unwrap().doc
  assert_true(sk_find_text(doc2, "Changed1"))
  assert_true(sk_find_text(doc2, "Changed2"))
}

///|
test "sketch: 补丁 added/removed 递归统计子树" {
  let c1 = "{\"_class\":\"rectangle\",\"do_objectID\":\"C1\",\"name\":\"C1\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":40,\"height\":20},\"style\":{\"fills\":[]}}"
  let c2 = "{\"_class\":\"rectangle\",\"do_objectID\":\"C2\",\"name\":\"C2\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":30,\"width\":40,\"height\":20},\"style\":{\"fills\":[]}}"
  let g = "{\"_class\":\"group\",\"do_objectID\":\"G1\",\"name\":\"G\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"layers\":[" +
    c1 +
    "," +
    c2 +
    "]}"
  let data = sk_test_archive_custom(g, [])
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  // 删除含 2 子层的组：removed 应计 3（旧实现只计 1）
  let ng = match sk_find_node_by_name(doc, "G") {
    Some(n) => n
    None => fail("缺 G")
  }
  match imported.project.delete_node(artboard="sk_board_0", node_id=ng.id) {
    Ok(_) => ()
    Err(e) => fail("删除失败：" + e)
  }
  let removed = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_eq(removed.removed, 3)
  // 反向：新组 + 2 子层，added 应计 3
  let imported2 = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc2 = imported2.project.artboards.get("sk_board_0").unwrap().doc
  let added_g = {
    ..Node::make("new_g", Group),
    name: "NewG",
    width: Fixed(100.0),
    height: Fixed(100.0),
    x: Fixed(10.0),
    y: Fixed(10.0),
  }
  let _ = doc2.insert_node(added_g, doc2.root_id)
  let added_c1 = {
    ..Node::make("new_c1", Rect),
    name: "NewC1",
    width: Fixed(20.0),
    height: Fixed(20.0),
  }
  let added_c2 = {
    ..Node::make("new_c2", Rect),
    name: "NewC2",
    width: Fixed(20.0),
    height: Fixed(20.0),
    y: Fixed(30.0),
  }
  let _ = doc2.insert_node(added_c1, "new_g")
  let _ = doc2.insert_node(added_c2, "new_g")
  let added = match sketch_patch_export(data, imported2.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_eq(added.added, 3)
}

///|
/// 两板归档：第二板放一个返回类文本（或普通文本），用于 interaction_gaps 口径。
fn sk_test_back_archive(with_back : Bool) -> Bytes {
  let label = if with_back { "返回" } else { "Home" }
  let oid = if with_back { "TXT_BACK" } else { "TXT_NAV" }
  let lname = if with_back { "Back" } else { "Label" }
  let text = "{\"_class\":\"text\",\"do_objectID\":\"" +
    oid +
    "\",\"name\":\"" +
    lname +
    "\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":80,\"height\":32},\"attributedString\":{\"_class\":\"attributedString\",\"string\":\"" +
    label +
    "\",\"attributes\":[{\"_class\":\"stringAttribute\",\"location\":0,\"length\":2,\"attributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter\",\"size\":16}}}}]}}"
  let art1 = "{\"_class\":\"artboard\",\"do_objectID\":\"ART1\",\"name\":\"Login\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":390,\"height\":844},\"layers\":[]}"
  let art2 = "{\"_class\":\"artboard\",\"do_objectID\":\"ART2\",\"name\":\"Detail\",\"frame\":{\"_class\":\"rect\",\"x\":480,\"y\":0,\"width\":390,\"height\":844},\"layers\":[" +
    text +
    "]}"
  let page = "{\"_class\":\"page\",\"do_objectID\":\"PAGE1\",\"name\":\"Page 1\",\"layers\":[" +
    art1 +
    "," +
    art2 +
    "]}"
  let document = "{\"_class\":\"document\",\"pages\":[{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImmutablePage\",\"_ref\":\"pages/PAGE1\"}]}"
  let entries : Array[(String, Bytes)] = [
    ("document.json", @utf8.encode(document)),
    ("meta.json", @utf8.encode("{\"version\":123,\"compatibilityVersion\":99}")),
    ("user.json", @utf8.encode("{}")),
    ("pages/PAGE1.json", @utf8.encode(page)),
  ]
  match sketch_archive_write(entries) {
    Ok(b) => b
    Err(e) => abort("合成 sketch 失败：" + e)
  }
}

///|
test "sketch: interaction_gaps 识别返回类节点，与 norms 同口径" {
  let with_back = match sketch_import(sk_test_back_archive(true)) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    with_back.recognized.contains("\"interaction_gaps\":[]"),
    msg=with_back.recognized,
  )
  let without_back = match sketch_import(sk_test_back_archive(false)) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    without_back.recognized.contains(
      "{\"board\":\"sk_board_1\",\"missing\":[\"outgoing_flow\"]}",
    ),
    msg=without_back.recognized,
  )
}

///|
test "sketch: 阴影仍 lossy；blend/dash 映射进 NodeStyle" {
  let styled = "{\"_class\":\"rectangle\",\"do_objectID\":\"STY1\",\"name\":\"Styled\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":40},\"style\":{\"fills\":[],\"shadows\":[{\"isEnabled\":true,\"blurRadius\":4}],\"borders\":[{\"isEnabled\":true,\"thickness\":1,\"dashPattern\":[2,2]}],\"contextSettings\":{\"_class\":\"graphicsContextSettings\",\"blendMode\":1,\"opacity\":1}}}"
  let imported = match sketch_import(sk_test_archive_custom(styled, [])) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_shadow_not_imported: Styled"))
  assert_false(sk_test_has_lossy(imported.lossy, "sketch_blend_not_imported"))
  assert_false(sk_test_has_lossy(imported.lossy, "sketch_dash_not_imported"))
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "Styled") {
    Some(v) => v
    None => fail("缺少 Styled")
  }
  assert_eq(n.style.blend, "darken")
  assert_eq(n.style.stroke_dash, "dashed")
}

///|
fn sk_test_rect_layer(
  id : String,
  name : String,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  extra~ : String = "",
) -> String {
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
  "}" +
  extra +
  "}"
}

///|
fn sk_test_group_layer(
  id : String,
  name : String,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  extra : String,
  layers : Array[String],
) -> String {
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
  "}" +
  extra +
  ",\"layers\":[" +
  layers.join(",") +
  "]}"
}

///|
fn sk_test_page_text(arch : SketchArchive) -> String {
  for name in arch.names.iter() {
    if name.starts_with("pages/") {
      match arch.json(name) {
        Ok(j) => return j.stringify()
        Err(_) => ()
      }
    }
  }
  ""
}

///|
fn sk_test_inferred_stack_archive(anchor~ : Int = 0) -> Bytes {
  let group = sk_test_group_layer(
    "GRP1",
    "Stack",
    40.0,
    200.0,
    200.0,
    110.0,
    ",\"groupLayout\":{\"_class\":\"MSImmutableInferredGroupLayout\",\"axis\":1,\"layoutAnchor\":" +
    anchor.to_string() +
    "}",
    [
      sk_test_rect_layer("R1", "R1", 0.0, 0.0, 200.0, 30.0),
      sk_test_rect_layer("R2", "R2", 0.0, 40.0, 200.0, 30.0),
      sk_test_rect_layer("R3", "R3", 0.0, 80.0, 200.0, 30.0),
    ],
  )
  sk_test_archive_custom(group, [])
}

///|
fn sk_test_flex_stack_archive(wrapping : Bool) -> Bytes {
  let group = sk_test_group_layer(
    "GRP1",
    "Stack",
    40.0,
    300.0,
    300.0,
    100.0,
    ",\"groupLayout\":{\"_class\":\"MSImmutableFlexGroupLayout\",\"flexDirection\":0,\"justifyContent\":1,\"alignItems\":0,\"allGuttersGap\":20,\"crossAxisGutterGap\":0,\"wrappingEnabled\":" +
    (if wrapping { "true" } else { "false" }) +
    ",\"alignContent\":0,\"bordersAffectLayout\":false,\"stackingOrder\":0}" +
    ",\"leftPadding\":30,\"topPadding\":20,\"rightPadding\":90,\"bottomPadding\":20,\"paddingSelection\":0",
    [
      sk_test_rect_layer("R1", "R1", 30.0, 20.0, 80.0, 60.0),
      sk_test_rect_layer("R2", "R2", 130.0, 20.0, 80.0, 60.0),
    ],
  )
  sk_test_archive_custom(group, [])
}

///|
test "sketch: Smart Layout 导入为 Frame+StackLayout，导出回写 groupLayout" {
  let data = sk_test_inferred_stack_archive()
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_smart_layout_static: Stack"),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let g = match doc.nodes.get("sk_grp1") {
    Some(n) => n
    None => fail("缺少 Stack 节点")
  }
  match g.kind {
    Frame => ()
    _ => fail("Smart Layout 群组应为 Frame")
  }
  match g.layout {
    Some(l) => {
      match l.dir {
        Vertical => ()
        Horizontal => fail("dir 应为 Vertical")
      }
      assert_eq(l.gap, 10.0)
      assert_eq(l.padding.top, 0.0)
      assert_eq(l.padding.right, 0.0)
      assert_eq(l.padding.bottom, 0.0)
      assert_eq(l.padding.left, 0.0)
    }
    None => fail("Frame 缺少 StackLayout")
  }
  // 静态几何逐像素保持：group(40,200) + 子层相对坐标
  let solved = solve(doc)
  let r1 = solved.rects.get("sk_r1").unwrap()
  let r2 = solved.rects.get("sk_r2").unwrap()
  let r3 = solved.rects.get("sk_r3").unwrap()
  assert_eq(r1.x, 40.0)
  assert_eq(r1.y, 200.0)
  assert_eq(r2.y, 240.0)
  assert_eq(r3.y, 280.0)
  // 导出：轴/锚点由 solve 结果推断，写成 v123 的 Inferred 布局
  let exported = match sketch_export(imported.project) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  let arch = match SketchArchive::open(exported.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = sk_test_page_text(arch)
  assert_true(
    page.contains(
      "\"groupLayout\":{\"_class\":\"MSImmutableInferredGroupLayout\",\"axis\":1,\"layoutAnchor\":0}",
    ),
    msg=page,
  )
  // 再导入闭环：仍是 Frame，几何不变
  let reimported = match sketch_import(exported.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let rdoc = reimported.project.artboards.get("sk_board_0").unwrap().doc
  let rg = match sk_find_node_by_name(rdoc, "Stack") {
    Some(n) => n
    None => fail("再导入缺少 Stack")
  }
  match rg.kind {
    Frame => ()
    _ => fail("导出的 Smart Layout 应再导入为 Frame")
  }
  let rs = solve(rdoc).rects
  let rr1 = match sk_find_node_by_name(rdoc, "R1") {
    Some(n) => n
    None => fail("再导入缺少 R1")
  }
  assert_eq(rs.get(rr1.id).unwrap().x, 40.0)
  assert_eq(rs.get(rr1.id).unwrap().y, 200.0)
}

///|
test "sketch: Flex Layout 导入为 StackLayout，padding 不可表达时不回写 groupLayout" {
  let data = sk_test_flex_stack_archive(false)
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_flex_layout_static: Stack"),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let g = match doc.nodes.get("sk_grp1") {
    Some(n) => n
    None => fail("缺少 Stack 节点")
  }
  match g.kind {
    Frame => ()
    _ => fail("Flex Layout 群组应为 Frame")
  }
  match g.layout {
    Some(l) => {
      match l.dir {
        Horizontal => ()
        Vertical => fail("dir 应为 Horizontal")
      }
      assert_eq(l.gap, 20.0)
      assert_eq(l.padding.top, 20.0)
      assert_eq(l.padding.right, 90.0)
      assert_eq(l.padding.bottom, 20.0)
      assert_eq(l.padding.left, 30.0)
    }
    None => fail("Frame 缺少 StackLayout")
  }
  let solved = solve(doc)
  assert_eq(solved.rects.get("sk_r1").unwrap().x, 70.0)
  assert_eq(solved.rects.get("sk_r2").unwrap().x, 170.0)
  let exported = match sketch_export(imported.project) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  let arch = match SketchArchive::open(exported.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = sk_test_page_text(arch)
  assert_false(page.contains("\"groupLayout\""), msg=page)
  // 自由布局回写：子层 frame 保持 solve 结果
  let reimported = match sketch_import(exported.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let rdoc = reimported.project.artboards.get("sk_board_0").unwrap().doc
  let rs = solve(rdoc).rects
  let rr2 = match sk_find_node_by_name(rdoc, "R2") {
    Some(n) => n
    None => fail("再导入缺少 R2")
  }
  assert_eq(rs.get(rr2.id).unwrap().x, 170.0)
}

///|
test "sketch: Freeform groupLayout 不误报 Smart Layout lossy" {
  let group = sk_test_group_layer(
    "GRP1",
    "Plain",
    20.0,
    20.0,
    100.0,
    60.0,
    ",\"groupLayout\":{\"_class\":\"MSImmutableFreeformGroupLayout\"}",
    [sk_test_rect_layer("R1", "R1", 0.0, 0.0, 40.0, 20.0)],
  )
  let imported = match sketch_import(sk_test_archive_custom(group, [])) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  for l in imported.lossy.iter() {
    assert_false(l.contains("sketch_smart_layout"), msg=l)
    assert_false(l.contains("sketch_flex_layout"), msg=l)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  match doc.nodes.get("sk_grp1").unwrap().kind {
    Group => ()
    _ => fail("Freeform 群组应保持 Group")
  }
}

///|
test "sketch: Smart Layout 间距不均时回退 Group 并上报原因" {
  let group = sk_test_group_layer(
    "GRP1",
    "Ragged",
    20.0,
    20.0,
    200.0,
    140.0,
    ",\"groupLayout\":{\"_class\":\"MSImmutableInferredGroupLayout\",\"axis\":1,\"layoutAnchor\":0}",
    [
      sk_test_rect_layer("R1", "R1", 0.0, 0.0, 100.0, 30.0),
      sk_test_rect_layer("R2", "R2", 0.0, 50.0, 100.0, 30.0),
      sk_test_rect_layer("R3", "R3", 0.0, 110.0, 100.0, 30.0),
    ],
  )
  let imported = match sketch_import(sk_test_archive_custom(group, [])) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(
      imported.lossy,
      "sketch_smart_layout_flattened: Ragged (non_uniform_gap)",
    ),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  match doc.nodes.get("sk_grp1").unwrap().kind {
    Group => ()
    _ => fail("非等距 Smart Layout 应回退 Group")
  }
  // 未能投影的 Group 补丁时保留原稿 groupLayout（不销毁原信息）
  let patched = match sketch_patch_export(
    sk_test_archive_custom(group, []),
    imported.project,
  ) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = sk_test_page_text(arch)
  assert_true(page.contains("\"MSImmutableInferredGroupLayout\""), msg=page)
}

///|
test "sketch: Flex Layout 换行时回退 Group 并上报 wrapping" {
  let imported = match sketch_import(sk_test_flex_stack_archive(true)) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(
      imported.lossy,
      "sketch_flex_layout_flattened: Stack (wrapping)",
    ),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  match doc.nodes.get("sk_grp1").unwrap().kind {
    Group => ()
    _ => fail("换行 Flex Layout 应回退 Group")
  }
}

///|
fn sk_test_nested_stack_archive() -> Bytes {
  let inner = sk_test_group_layer(
    "GRP2",
    "Inner",
    0.0,
    50.0,
    190.0,
    50.0,
    ",\"groupLayout\":{\"_class\":\"MSImmutableInferredGroupLayout\",\"axis\":0,\"layoutAnchor\":0}",
    [
      sk_test_rect_layer("A", "A", 0.0, 0.0, 90.0, 50.0),
      sk_test_rect_layer("B", "B", 100.0, 0.0, 90.0, 50.0),
    ],
  )
  let outer = sk_test_group_layer(
    "GRP1",
    "Outer",
    20.0,
    20.0,
    200.0,
    150.0,
    ",\"groupLayout\":{\"_class\":\"MSImmutableInferredGroupLayout\",\"axis\":1,\"layoutAnchor\":0}",
    [
      sk_test_rect_layer("R1", "R1", 0.0, 0.0, 200.0, 40.0),
      inner,
      sk_test_rect_layer("R3", "R3", 0.0, 110.0, 200.0, 40.0),
    ],
  )
  sk_test_archive_custom(outer, [])
}

///|
test "sketch: 嵌套 Smart Layout 逐层投影为 Frame，几何不漂移" {
  let imported = match sketch_import(sk_test_nested_stack_archive()) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let outer = match doc.nodes.get("sk_grp1") {
    Some(n) => n
    None => fail("缺少 Outer")
  }
  match outer.kind {
    Frame => ()
    _ => fail("外层 Smart Layout 应为 Frame")
  }
  let inner = match doc.nodes.get("sk_grp2") {
    Some(n) => n
    None => fail("缺少 Inner")
  }
  match inner.kind {
    Frame => ()
    _ => fail("内层 Smart Layout 应为 Frame")
  }
  let solved = solve(doc)
  // 外层：20 + [0,50,110]；内层水平：20 + [0,100]
  assert_eq(solved.rects.get("sk_r1").unwrap().y, 20.0)
  assert_eq(solved.rects.get("sk_grp2").unwrap().y, 70.0)
  assert_eq(solved.rects.get("sk_a").unwrap().x, 20.0)
  assert_eq(solved.rects.get("sk_b").unwrap().x, 120.0)
  assert_eq(solved.rects.get("sk_r3").unwrap().y, 130.0)
  // 导出的外层/内层都应带 groupLayout，并可再次导入
  let exported = match sketch_export(imported.project) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  let arch = match SketchArchive::open(exported.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = sk_test_page_text(arch)
  assert_true(page.contains("\"axis\":1,\"layoutAnchor\":0"), msg=page)
  assert_true(page.contains("\"axis\":0,\"layoutAnchor\":0"), msg=page)
  let reimported = match sketch_import(exported.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let rdoc = reimported.project.artboards.get("sk_board_0").unwrap().doc
  let rs = solve(rdoc).rects
  let ra = match sk_find_node_by_name(rdoc, "A") {
    Some(n) => n
    None => fail("再导入缺少 A")
  }
  let rb = match sk_find_node_by_name(rdoc, "B") {
    Some(n) => n
    None => fail("再导入缺少 B")
  }
  assert_eq(rs.get(ra.id).unwrap().x, 20.0)
  assert_eq(rs.get(rb.id).unwrap().x, 120.0)
}

///|
test "sketch: 补丁递归 Frame 并回写/移除 groupLayout" {
  let data = sk_test_inferred_stack_archive(anchor=2)
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let _ = doc.update_node("sk_r1", fn(n) {
    { ..n, style: { ..n.style, fill: "#FF0000", } }
  })
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = sk_test_page_text(arch)
  // Frame 容器必须递归：原稿三个子层仍在，布局保持
  assert_true(page.contains("\"name\":\"R1\""), msg=page)
  assert_true(page.contains("\"name\":\"R2\""), msg=page)
  assert_true(page.contains("\"name\":\"R3\""), msg=page)
  assert_true(
    page.contains("\"_class\":\"MSImmutableInferredGroupLayout\""),
    msg=page,
  )
  // 同轴补丁保留原稿生长方向（anchor=2），不擅自改成 Min
  assert_true(page.contains("\"layoutAnchor\":2"), msg=page)
  // 改成 padding>0 的栈：不可表达为 Inferred，补丁移除旧 groupLayout
  let _ = doc.update_node("sk_grp1", fn(n) {
    {
      ..n,
      layout: Some({
        dir: Vertical,
        gap: 10.0,
        justify: Start,
        padding: Padding::uniform(8.0),
      }),
    }
  })
  let patched2 = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch2 = match SketchArchive::open(patched2.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page2 = sk_test_page_text(arch2)
  assert_false(page2.contains("groupLayout"), msg=page2)
}

///|
test "sketch: 文本导出按 SizeSpec 写 textBehaviour" {
  let p = Project::new()
  let bid = p.create_artboard(name="b", width=390.0, height=844.0)
  let doc = p.artboards.get(bid).unwrap().doc
  let text = fn(id : String, x : Double, y : Double, w : SizeSpec, h : SizeSpec) -> Node {
    {
      ..Node::make(id, Text),
      name: id,
      text: "Hello",
      x: Fixed(x),
      y: Fixed(y),
      width: w,
      height: h,
      style: { ..NodeStyle::default(), font_size: 16.0, },
    }
  }
  let _ = doc.insert_node(text("t_flex", 0.0, 0.0, Hug, Hug), doc.root_id)
  let _ = doc.insert_node(text("t_fixed_w", 0.0, 40.0, Fixed(200.0), Hug), doc.root_id)
  let _ = doc.insert_node(
    text("t_fixed_both", 0.0, 80.0, Fixed(200.0), Fixed(30.0)),
    doc.root_id,
  )
  let exported = match sketch_export(p) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  let arch = match SketchArchive::open(exported.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = sk_test_page_text(arch)
  assert_true(page.contains("\"textBehaviour\":0"), msg=page)
  assert_true(page.contains("\"textBehaviour\":1"), msg=page)
  assert_true(page.contains("\"textBehaviour\":2"), msg=page)
}

///|
test "sketch: Frame 的 justify 映射 layoutAnchor（Center=1/End=2）" {
  let p = Project::new()
  let bid = p.create_artboard(name="b", width=390.0, height=300.0)
  let doc = p.artboards.get(bid).unwrap().doc
  let frame = fn(id : String, y : Double, justify : Justify) -> Node {
    {
      ..Node::make(id, Frame),
      name: id,
      x: Fixed(0.0),
      y: Fixed(y),
      width: Fixed(110.0),
      height: Fixed(50.0),
      layout: Some({
        dir: Horizontal,
        gap: 10.0,
        justify,
        padding: Padding::uniform(0.0),
      }),
    }
  }
  let center = frame("f_center", 0.0, Center)
  let end = frame("f_end", 100.0, End)
  let _ = doc.insert_node(center, doc.root_id)
  let _ = doc.insert_node(end, doc.root_id)
  let child = fn(id : String) -> Node {
    {
      ..Node::make(id, Rect),
      name: id,
      x: AlignStart(0.0),
      y: Fixed(0.0),
      width: Fixed(50.0),
      height: Fixed(50.0),
    }
  }
  let _ = doc.insert_node(child("c1"), center.id)
  let _ = doc.insert_node(child("c2"), center.id)
  let _ = doc.insert_node(child("e1"), end.id)
  let _ = doc.insert_node(child("e2"), end.id)
  let exported = match sketch_export(p) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  let arch = match SketchArchive::open(exported.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = sk_test_page_text(arch)
  assert_true(
    page.contains(
      "\"groupLayout\":{\"_class\":\"MSImmutableInferredGroupLayout\",\"axis\":0,\"layoutAnchor\":1}",
    ),
    msg=page,
  )
  assert_true(
    page.contains(
      "\"groupLayout\":{\"_class\":\"MSImmutableInferredGroupLayout\",\"axis\":0,\"layoutAnchor\":2}",
    ),
    msg=page,
  )
}

///|
test "sketch: Justified/Natural 对齐降级为 left 并上报" {
  let text = "{\"_class\":\"text\",\"do_objectID\":\"JUST1\",\"name\":\"Justified\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":200,\"height\":40},\"attributedString\":{\"_class\":\"attributedString\",\"string\":\"Hello\",\"attributes\":[{\"_class\":\"stringAttribute\",\"location\":0,\"length\":5,\"attributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter\",\"size\":16}},\"paragraphStyle\":{\"_class\":\"paragraphStyle\",\"alignment\":3}}}]}}"
  let imported = match sketch_import(sk_test_archive_custom(text, [])) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(
      imported.lossy,
      "sketch_text_align_unsupported: Justified",
    ),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "Justified") {
    Some(n) => n
    None => fail("缺少 Justified")
  }
  assert_eq(n.style.text_align, "left")
}

///|
test "sketch: 非法 groupLayout 轴/未知类回退并上报原因" {
  let bad_axis = sk_test_group_layer(
    "BADAXIS",
    "BadAxis",
    0.0,
    0.0,
    100.0,
    50.0,
    ",\"groupLayout\":{\"_class\":\"MSImmutableInferredGroupLayout\",\"axis\":9,\"layoutAnchor\":0}",
    [sk_test_rect_layer("BX1", "BX1", 0.0, 0.0, 100.0, 50.0)],
  )
  let bad_class = sk_test_group_layer(
    "BADCLS",
    "BadClass",
    0.0,
    100.0,
    100.0,
    50.0,
    ",\"groupLayout\":{\"_class\":\"MSImmutableBogusLayout\"}",
    [sk_test_rect_layer("BC1", "BC1", 0.0, 0.0, 100.0, 50.0)],
  )
  let imported = match sketch_import(
    sk_test_archive_custom(bad_axis + "," + bad_class, []),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(
      imported.lossy,
      "sketch_smart_layout_flattened: BadAxis (axis)",
    ),
  )
  assert_true(
    sk_test_has_lossy(
      imported.lossy,
      "sketch_smart_layout_flattened: BadClass (class)",
    ),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  match doc.nodes.get("sk_badaxis").unwrap().kind {
    Group => ()
    _ => fail("非法轴应回退 Group")
  }
  match doc.nodes.get("sk_badcls").unwrap().kind {
    Group => ()
    _ => fail("未知布局类应回退 Group")
  }
}

// ---------------------------------------------------------------------------
// symbolMaster / symbolInstance（docs/14 §7.2.5）
// ---------------------------------------------------------------------------

///|
/// 符号 fixture：页序固定 [SCREEN, SYM]。SCREEN 含 ART1 画板；
/// SYM 在 defs_has_artboard=true 时含空 DEFS 板（页级 master 只索引不导入），
/// false 时整页成为 sk_board_1（定义就地摊平导入）。
fn sk_test_symbol_archive(
  defs_layers : Array[String],
  screen_layers : Array[String],
  defs_has_artboard : Bool,
  document_extra~ : String = "",
  extra_entries~ : Array[(String, Bytes)] = [],
) -> Bytes {
  let art = "{\"_class\":\"artboard\",\"do_objectID\":\"ART1\",\"name\":\"Screen\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":390,\"height\":844},\"layers\":[" +
    screen_layers.join(",") +
    "]}"
  let screen = "{\"_class\":\"page\",\"do_objectID\":\"PAGE_SCREEN\",\"name\":\"Screen Page\",\"layers\":[" +
    art +
    "]}"
  let sym_layers : Array[String] = []
  if defs_has_artboard {
    sym_layers.push(
      "{\"_class\":\"artboard\",\"do_objectID\":\"ART_DEFS\",\"name\":\"Defs\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":390,\"height\":844},\"layers\":[]}",
    )
  }
  for layer in defs_layers.iter() {
    sym_layers.push(layer)
  }
  let sym = "{\"_class\":\"page\",\"do_objectID\":\"PAGE_SYM\",\"name\":\"Symbols\",\"layers\":[" +
    sym_layers.join(",") +
    "]}"
  let document = "{\"_class\":\"document\",\"pages\":[{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImmutablePage\",\"_ref\":\"pages/PAGE_SCREEN\"},{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImmutablePage\",\"_ref\":\"pages/PAGE_SYM\"}]" +
    document_extra +
    "}"
  let entries : Array[(String, Bytes)] = [
    ("document.json", @utf8.encode(document)),
    ("meta.json", @utf8.encode("{\"version\":123,\"compatibilityVersion\":99}")),
    ("user.json", @utf8.encode("{}")),
    ("pages/PAGE_SCREEN.json", @utf8.encode(screen)),
    ("pages/PAGE_SYM.json", @utf8.encode(sym)),
  ]
  for pair in extra_entries.iter() {
    entries.push(pair)
  }
  match sketch_archive_write(entries) {
    Ok(b) => b
    Err(e) => abort("合成符号 sketch 失败：" + e)
  }
}

///|
fn sk_test_symbol_text(
  id : String,
  name : String,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  size : Double,
  s : String,
  extra~ : String = "",
  font~ : String = "Inter",
  color~ : String = "",
) -> String {
  let color_attr = if color == "" {
    ""
  } else {
    let (r, g, b) = match sk_hex_rgb(color) {
      Some(v) => v
      None => abort("bad hex: " + color)
    }
    ",\"MSAttributedStringColorAttribute\":" +
    sk_test_color(r.to_double() / 255.0, g.to_double() / 255.0, b.to_double() / 255.0)
  }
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
  ",\"attributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"" +
  font +
  "\",\"size\":" +
  size.to_string() +
  "}}" +
  color_attr +
  "}}]}" +
  extra +
  "}"
}

///|
fn sk_test_symbol_master(
  id : String,
  symbol_id : String,
  name : String,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  extra : String,
  layers : Array[String],
) -> String {
  "{\"_class\":\"symbolMaster\",\"do_objectID\":\"" +
  id +
  "\",\"symbolID\":\"" +
  symbol_id +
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
  "}" +
  extra +
  ",\"layers\":[" +
  layers.join(",") +
  "]}"
}

///|
fn sk_test_symbol_instance(
  id : String,
  symbol_id : String,
  name : String,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  extra : String,
) -> String {
  "{\"_class\":\"symbolInstance\",\"do_objectID\":\"" +
  id +
  "\",\"symbolID\":\"" +
  symbol_id +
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
  "}" +
  extra +
  "}"
}

///|
fn sk_test_symbol_override(name : String, value : String) -> String {
  "{\"_class\":\"overrideValue\",\"overrideName\":\"" +
  name +
  "\",\"value\":\"" +
  value +
  "\"}"
}

///|
/// 任意 JSON 值形态的 override（颜色对象/布尔/数字/image 对象）。
fn sk_test_symbol_override_json(name : String, value_json : String) -> String {
  "{\"_class\":\"overrideValue\",\"overrideName\":\"" +
  name +
  "\",\"value\":" +
  value_json +
  "}"
}

///|
fn sk_test_symbol_oval(
  id : String,
  name : String,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> String {
  "{\"_class\":\"oval\",\"do_objectID\":\"" +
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
  "}}"
}

///|
fn sk_test_symbol_artboard(
  id : String,
  name : String,
  x : Double,
  layers : Array[String],
) -> String {
  "{\"_class\":\"artboard\",\"do_objectID\":\"" +
  id +
  "\",\"name\":\"" +
  name +
  "\",\"frame\":{\"_class\":\"rect\",\"x\":" +
  x.to_string() +
  ",\"y\":0,\"width\":390,\"height\":844},\"layers\":[" +
  layers.join(",") +
  "]}"
}

///|
/// 在补丁后的页面 JSON 里按 do_objectID 查找图层（递归 layers）。
fn sk_test_json_layer(j : @json.Json, oid : String) -> @json.Json? {
  if sk_jstr(j, "do_objectID") == oid {
    return Some(j)
  }
  for child in sk_jarr(j, "layers").iter() {
    match sk_test_json_layer(child, oid) {
      Some(found) => return Some(found)
      None => ()
    }
  }
  None
}

///|
test "sketch: symbol 跨页索引/多实例 scale/文本 override" {
  let label = sk_test_symbol_text(
    "TXT1",
    "Label Node",
    12.0,
    12.0,
    80.0,
    24.0,
    16.0,
    "Label",
  )
  let master = sk_test_symbol_master(
    "SYM_BTN",
    "SYM_BTN",
    "Button",
    20.0,
    40.0,
    120.0,
    48.0,
    "",
    [label],
  )
  let inst1 = sk_test_symbol_instance(
    "INST1",
    "SYM_BTN",
    "INST 1",
    100.0,
    200.0,
    120.0,
    48.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("TXT1_stringValue", "Go") +
    "]",
  )
  let inst2 = sk_test_symbol_instance(
    "INST2",
    "SYM_BTN",
    "INST 2",
    100.0,
    300.0,
    60.0,
    24.0,
    ",\"scale\":0.5,\"overrideValues\":[" +
    sk_test_symbol_override("TXT1_stringValue", "Small") +
    "]",
  )
  let data = sk_test_symbol_archive([master], [inst1, inst2], false)
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(imported.boards, 2)
  assert_eq(imported.entry_board, "sk_board_0")
  assert_eq(imported.nodes, 6)
  assert_eq(imported.texts, 3)
  let screen = imported.project.artboards.get("sk_board_0").unwrap()
  let go = match sk_find_text_node(screen.doc, "Go") {
    Some(n) => n
    None => fail("缺少 override 文本 Go")
  }
  assert_eq(node_x(go), 12.0)
  assert_eq(node_y(go), 12.0)
  let small = match sk_find_text_node(screen.doc, "Small") {
    Some(n) => n
    None => fail("缺少 override 文本 Small")
  }
  assert_eq(node_x(small), 6.0)
  assert_eq(node_y(small), 6.0)
  assert_eq(node_w(small), 40.0)
  assert_eq(node_h(small), 12.0)
  assert_eq(small.style.font_size, 8.0)
  let defs = imported.project.artboards.get("sk_board_1").unwrap()
  assert_true(sk_find_text(defs.doc, "Label"))
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_symbol_flattened"))
  assert_false(sk_test_has_lossy(imported.lossy, "master_missing"))
  // R12：克隆节点不参与 duplicate、不带 provenance；定义点原稿层带 raw oid。
  assert_false(sk_test_has_lossy(imported.lossy, "sketch_duplicate_oid"))
  let mut clone_count = 0
  for id in screen.doc.nodes.keys() {
    match screen.doc.nodes.get(id) {
      Some(n) =>
        if n.name == "Label Node" {
          clone_count = clone_count + 1
          assert_eq(n.style.sketch_oid, "", msg=n.id)
          assert_eq(n.style.source_class, "", msg=n.id)
        }
      None => ()
    }
  }
  assert_eq(clone_count, 2)
  // 只有定义点摊平一条：实例来自 master，不额外报缺失/尺寸问题
  assert_eq(imported.lossy.length(), 1, msg=imported.lossy.join(" | "))
}

///|
test "sketch: 重复 symbolID 保留首个 master" {
  let first = sk_test_symbol_master(
    "M_FIRST",
    "DUP",
    "First Master",
    0.0,
    0.0,
    120.0,
    48.0,
    "",
    [sk_test_symbol_text("T1", "First Text", 0.0, 0.0, 80.0, 24.0, 12.0, "First")],
  )
  let second = sk_test_symbol_master(
    "M_SECOND",
    "DUP",
    "Second Master",
    0.0,
    0.0,
    120.0,
    48.0,
    "",
    [sk_test_symbol_text("T2", "Second Text", 0.0, 0.0, 80.0, 24.0, 12.0, "Second")],
  )
  let inst = sk_test_symbol_instance(
    "INST",
    "DUP",
    "Dup Instance",
    0.0,
    0.0,
    120.0,
    48.0,
    ",\"scale\":1",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive([first, second], [inst], true),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_symbol_master_duplicate"))
  let screen = imported.project.artboards.get("sk_board_0").unwrap()
  assert_true(sk_find_text(screen.doc, "First"))
  assert_false(sk_find_text(screen.doc, "Second"))
  assert_eq(imported.boards, 2)
  assert_eq(imported.nodes, 2)
  assert_eq(imported.texts, 1)
}

///|
test "sketch: 嵌套实例递归展开，定义点嵌套实例静态化" {
  let btext = sk_test_symbol_text(
    "BTXT",
    "Base Text",
    0.0,
    0.0,
    40.0,
    20.0,
    10.0,
    "Base",
  )
  let master_b = sk_test_symbol_master(
    "MB",
    "B",
    "Master B",
    0.0,
    0.0,
    40.0,
    20.0,
    "",
    [btext],
  )
  let nested = sk_test_symbol_instance(
    "NEST",
    "B",
    "Nested B",
    0.0,
    0.0,
    40.0,
    20.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("BTXT_stringValue", "Nested") +
    "]",
  )
  let master_a = sk_test_symbol_master(
    "MA",
    "A",
    "Master A",
    0.0,
    0.0,
    100.0,
    50.0,
    "",
    [nested],
  )
  let outer = sk_test_symbol_instance(
    "OUTER",
    "A",
    "Instance A",
    0.0,
    0.0,
    100.0,
    50.0,
    ",\"scale\":1",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive([master_a, master_b], [outer], false),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(imported.boards, 2)
  assert_eq(imported.nodes, 7)
  assert_eq(imported.texts, 2)
  assert_false(sk_test_has_lossy(imported.warnings, "sketch_node_insert_failed"))
  let screen = imported.project.artboards.get("sk_board_0").unwrap()
  let outer_node = match sk_find_node_by_name(screen.doc, "Instance A") {
    Some(n) => n
    None => fail("缺少 Instance A")
  }
  assert_eq(outer_node.children.length(), 1)
  let inner = match screen.doc.nodes.get(outer_node.children[0]) {
    Some(n) => n
    None => fail("缺少内层实例")
  }
  assert_eq(inner.name, "Nested B")
  assert_eq(inner.children.length(), 1)
  let btxt = match screen.doc.nodes.get(inner.children[0]) {
    Some(n) => n
    None => fail("缺少嵌套文本")
  }
  assert_eq(btxt.text, "Nested")
  // 定义点：A 里的 B 保留空 Group，不展开
  let defs = imported.project.artboards.get("sk_board_1").unwrap()
  let nested_def = match sk_find_node_by_name(defs.doc, "Nested B") {
    Some(n) => n
    None => fail("定义点缺少 Nested B")
  }
  assert_eq(nested_def.children.length(), 0)
  assert_true(
    sk_test_has_lossy(
      imported.lossy,
      "sketch_symbol_definition_instance_static",
    ),
  )
}

///|
test "sketch: 符号循环展开被截断且不 panic" {
  let a_inst_b = sk_test_symbol_instance(
    "A_B",
    "B",
    "A to B",
    0.0,
    0.0,
    80.0,
    40.0,
    ",\"scale\":1",
  )
  let master_a = sk_test_symbol_master(
    "MA",
    "A",
    "Cycle A",
    0.0,
    0.0,
    100.0,
    50.0,
    "",
    [a_inst_b],
  )
  let b_inst_a = sk_test_symbol_instance(
    "B_A",
    "A",
    "B to A",
    0.0,
    0.0,
    100.0,
    50.0,
    ",\"scale\":1",
  )
  let master_b = sk_test_symbol_master(
    "MB",
    "B",
    "Cycle B",
    0.0,
    0.0,
    80.0,
    40.0,
    "",
    [b_inst_a],
  )
  let outer = sk_test_symbol_instance(
    "CYCLE_A",
    "A",
    "Cycle Outer",
    0.0,
    0.0,
    100.0,
    50.0,
    ",\"scale\":1",
  )
  let rect = sk_test_rect_layer("CYCLE_RECT", "Cycle Rect", 10.0, 100.0, 50.0, 20.0)
  let imported = match sketch_import(
    sk_test_symbol_archive([master_a, master_b], [outer, rect], true),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(imported.boards, 2)
  assert_eq(imported.nodes, 4)
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_symbol_cycle"))
  let screen = imported.project.artboards.get("sk_board_0").unwrap()
  assert_true(sk_find_node_by_name(screen.doc, "Cycle Rect") is Some(_))
}

///|
test "sketch: 符号展开深度上限 16" {
  let masters : Array[String] = []
  let mut i = 0
  while i < 18 {
    let layers : Array[String] = if i == 17 {
      [
        sk_test_symbol_text(
          "DEEP_TXT",
          "Deep Text",
          0.0,
          0.0,
          100.0,
          50.0,
          10.0,
          "Deep",
        ),
      ]
    } else {
      [
        sk_test_symbol_instance(
          "M_I_" + i.to_string(),
          "M" + (i + 1).to_string(),
          "M Instance " + i.to_string(),
          0.0,
          0.0,
          100.0,
          50.0,
          ",\"scale\":1",
        ),
      ]
    }
    masters.push(
      sk_test_symbol_master(
        "M_ID_" + i.to_string(),
        "M" + i.to_string(),
        "M" + i.to_string(),
        0.0,
        0.0,
        100.0,
        50.0,
        "",
        layers,
      ),
    )
    i = i + 1
  }
  let outer = sk_test_symbol_instance(
    "OUTER_M0",
    "M0",
    "M0 Instance",
    0.0,
    0.0,
    100.0,
    50.0,
    ",\"scale\":1",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive(masters, [outer], true),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(imported.boards, 2)
  // M0..M16 实例节点（M16 超深不展开），M17 的文本不导入
  assert_eq(imported.nodes, 17)
  assert_eq(imported.texts, 0)
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_symbol_depth_exceeded"))
}

///|
test "sketch: 符号缺失/尺寸不符/隐藏的保守回退与补丁保留" {
  let mm = sk_test_symbol_master(
    "MM",
    "MISMATCH_MASTER",
    "Mismatch Master",
    0.0,
    0.0,
    120.0,
    48.0,
    "",
    [
      sk_test_symbol_text(
        "MMT",
        "Mismatch Text",
        0.0,
        0.0,
        120.0,
        48.0,
        12.0,
        "Mismatch",
      ),
    ],
  )
  let hm = sk_test_symbol_master(
    "HM",
    "HIDDEN_MASTER",
    "Hidden Master",
    0.0,
    0.0,
    100.0,
    50.0,
    "",
    [
      sk_test_symbol_text(
        "HMT",
        "Hidden Text",
        0.0,
        0.0,
        100.0,
        50.0,
        12.0,
        "Hidden",
      ),
    ],
  )
  let missing = sk_test_symbol_instance(
    "MISSING",
    "NOPE",
    "Missing Instance",
    0.0,
    0.0,
    100.0,
    50.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("X_stringValue", "y") +
    "]",
  )
  let mismatch = sk_test_symbol_instance(
    "MISMATCH",
    "MISMATCH_MASTER",
    "Mismatch Instance",
    100.0,
    0.0,
    240.0,
    48.0,
    ",\"scale\":1",
  )
  let hidden = sk_test_symbol_instance(
    "HIDDEN",
    "HIDDEN_MASTER",
    "Hidden Instance",
    0.0,
    100.0,
    100.0,
    50.0,
    ",\"scale\":1,\"isVisible\":false",
  )
  let other = sk_test_rect_layer("OTHER", "Other Rect", 200.0, 200.0, 40.0, 40.0)
  let data = sk_test_symbol_archive(
    [mm, hm],
    [missing, mismatch, hidden, other],
    true,
  )
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(imported.boards, 2)
  assert_eq(imported.nodes, 4)
  assert_eq(imported.texts, 0)
  assert_eq(imported.entry_board, "sk_board_0")
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_symbol_master_missing"))
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_symbol_size_mismatch"))
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_symbol_hidden_flattened"))
  let screen = imported.project.artboards.get("sk_board_0").unwrap()
  let hidden_node = match sk_find_node_by_name(screen.doc, "Hidden Instance") {
    Some(n) => n
    None => fail("缺少 Hidden Instance")
  }
  assert_false(hidden_node.style.visible)
  // 补丁：三条实例都走 symbolInstance 保留分支，不物化子层
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_eq(patched.added, 0)
  assert_eq(patched.removed, 0)
  assert_eq(patched.updated, 6)
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = match arch.json("pages/PAGE_SCREEN.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let missing_layer = match sk_test_json_layer(page, "MISSING") {
    Some(j) => j
    None => fail("补丁后缺少 MISSING")
  }
  assert_eq(sk_jclass(missing_layer), "symbolInstance")
  assert_eq(sk_jstr(missing_layer, "symbolID"), "NOPE")
  assert_eq(sk_jarr(missing_layer, "overrideValues").length(), 1)
  let mismatch_layer = match sk_test_json_layer(page, "MISMATCH") {
    Some(j) => j
    None => fail("补丁后缺少 MISMATCH")
  }
  assert_eq(sk_jclass(mismatch_layer), "symbolInstance")
  let hidden_layer = match sk_test_json_layer(page, "HIDDEN") {
    Some(j) => j
    None => fail("补丁后缺少 HIDDEN")
  }
  assert_false(sk_jbool(hidden_layer, "isVisible", fallback=true))
  // 再导入仍是三条 fallback
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  assert_eq(again.boards, 2)
  assert_eq(again.nodes, 4)
  assert_true(sk_test_has_lossy(again.lossy, "sketch_symbol_master_missing"))
  assert_true(sk_test_has_lossy(again.lossy, "sketch_symbol_size_mismatch"))
  assert_true(sk_test_has_lossy(again.lossy, "sketch_symbol_hidden_flattened"))
}

///|
test "sketch: override 路径感知应用与其余分类上报" {
  let master = sk_test_symbol_master(
    "MO",
    "OVR",
    "Override Master",
    0.0,
    0.0,
    200.0,
    80.0,
    "",
    [
      sk_test_symbol_text("TXT1", "Label Text", 0.0, 0.0, 100.0, 30.0, 14.0, "Base"),
      sk_test_rect_layer("RECT1", "Backdrop", 0.0, 40.0, 100.0, 20.0),
    ],
  )
  let overrides : Array[String] = [
    sk_test_symbol_override("TXT1_stringValue", "OK"),
    sk_test_symbol_override("TXT1_layerStyle", "STYLE1"),
    sk_test_symbol_override("RECT1_stringValue", "bad"),
    sk_test_symbol_override("MISSING_stringValue", "x"),
    sk_test_symbol_override("NESTED/TXT1_stringValue", "x"),
    sk_test_symbol_override("TXT1_blendMode:fill-0", "x"),
    sk_test_symbol_override("TXT1_stringValue", "second"),
  ]
  let inst = sk_test_symbol_instance(
    "OVR_INST",
    "OVR",
    "Override Instance",
    0.0,
    0.0,
    200.0,
    80.0,
    ",\"scale\":1,\"overrideValues\":[" + overrides.join(",") + "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive([master], [inst], true),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(imported.nodes, 3)
  assert_eq(imported.texts, 1)
  let screen = imported.project.artboards.get("sk_board_0").unwrap()
  assert_true(sk_find_text(screen.doc, "OK"))
  assert_false(sk_find_text(screen.doc, "second"))
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_unsupported"),
  )
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_unresolved"),
  )
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_duplicate"),
  )
  // 共享样式 id 不存在：style_missing（不再是 unsupported）
  assert_true(
    sk_test_has_lossy(
      imported.lossy,
      "sketch_symbol_override_style_missing",
    ),
  )
}

///|
test "sketch: 未展开实例的 override 上报契约" {
  let master = sk_test_symbol_master(
    "M_ABORT",
    "ABORT",
    "Abort Master",
    0.0,
    0.0,
    100.0,
    50.0,
    "",
    [sk_test_symbol_text("AT", "Abort Text", 0.0, 0.0, 100.0, 50.0, 12.0, "A")],
  )
  let own = ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("AT_stringValue", "x") +
    "]"
  let empty_sid = sk_test_symbol_instance(
    "EMPTY_SID",
    "",
    "Empty Sid",
    0.0,
    0.0,
    100.0,
    50.0,
    own,
  )
  let missing = sk_test_symbol_instance(
    "MISSING",
    "NOPE",
    "Missing Instance",
    0.0,
    60.0,
    100.0,
    50.0,
    own,
  )
  let hidden = sk_test_symbol_instance(
    "HIDDEN",
    "ABORT",
    "Hidden Instance",
    0.0,
    120.0,
    100.0,
    50.0,
    ",\"scale\":1,\"isVisible\":false,\"overrideValues\":[" +
    sk_test_symbol_override("AT_stringValue", "x") +
    "]",
  )
  let mismatch = sk_test_symbol_instance(
    "MISMATCH",
    "ABORT",
    "Mismatch Instance",
    0.0,
    180.0,
    80.0,
    40.0,
    own,
  )
  let imported = match sketch_import(
    sk_test_symbol_archive([master], [empty_sid, missing, hidden, mismatch], true),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_master_id_missing"),
  )
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_symbol_master_missing"))
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_symbol_hidden_flattened"))
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_symbol_size_mismatch"))
  // 每个未展开实例恰好一条实例级 lossy + 每条 override 一条
  // unresolved(instance not expanded)。
  assert_eq(
    sk_test_count_lossy(imported.lossy, "instance not expanded"),
    4,
    msg=imported.lossy.join(" | "),
  )
}

///|
test "sketch: 父帧 delegated 在 hidden 实例上只报一条 unresolved" {
  let btxt = sk_test_symbol_text(
    "XTXT",
    "X Text",
    0.0,
    0.0,
    100.0,
    50.0,
    12.0,
    "X",
  )
  let master_b = sk_test_symbol_master(
    "MB_H",
    "B_H",
    "B Hidden",
    0.0,
    0.0,
    100.0,
    50.0,
    "",
    [btxt],
  )
  let nested = sk_test_symbol_instance(
    "N_H",
    "B_H",
    "Nested Hidden",
    0.0,
    0.0,
    100.0,
    50.0,
    ",\"scale\":1",
  )
  let master_a = sk_test_symbol_master(
    "MA_H",
    "A_H",
    "A Hidden",
    0.0,
    0.0,
    200.0,
    100.0,
    "",
    [nested],
  )
  let outer = sk_test_symbol_instance(
    "OUTER_H",
    "A_H",
    "Outer Hidden",
    0.0,
    0.0,
    200.0,
    100.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override_json("N_H_isVisible", "false") +
    "," +
    sk_test_symbol_override("N_H/XTXT_stringValue", "Deep") +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive([master_a, master_b], [outer], true),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_symbol_hidden_flattened"))
  assert_eq(
    sk_test_count_lossy(imported.lossy, "instance not expanded"),
    1,
    msg=imported.lossy.join(" | "),
  )
  assert_false(
    sk_test_has_lossy(imported.lossy, "N_H_isVisible"),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let nested_node = match sk_find_node_by_name(doc, "Nested Hidden") {
    Some(n) => n
    None => fail("缺少 Nested Hidden")
  }
  assert_false(nested_node.style.visible)
}

///|
test "sketch: override 大小写归一化（oid/路径/shared style id）" {
  let txt = sk_test_symbol_text(
    "txt_lower",
    "Lower Text",
    0.0,
    0.0,
    100.0,
    30.0,
    12.0,
    "Base",
  )
  let group = sk_test_group_layer(
    "grp_lower",
    "Lower Group",
    0.0,
    0.0,
    100.0,
    30.0,
    "",
    [txt],
  )
  let master = sk_test_symbol_master(
    "sym_lower",
    "sym_lower",
    "Lower Master",
    0.0,
    0.0,
    100.0,
    30.0,
    "",
    [group],
  )
  let ts = "{\"do_objectID\":\"ts_lower\",\"name\":\"Lower TS\",\"value\":{\"textStyle\":{\"encodedAttributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter-BoldItalic\",\"size\":20}},\"paragraphStyle\":{\"_class\":\"paragraphStyle\",\"alignment\":2}}}}}"
  let document_extra = ",\"layerTextStyles\":{\"_class\":\"sharedTextStyleContainer\",\"objects\":[" +
    ts +
    "]}"
  let i1 = sk_test_symbol_instance(
    "L1",
    "SYM_LOWER",
    "Lower 1",
    0.0,
    0.0,
    100.0,
    30.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("TXT_LOWER_STRINGVALUE", "One") +
    "]",
  )
  let i2 = sk_test_symbol_instance(
    "L2",
    "SYM_LOWER",
    "Lower 2",
    0.0,
    40.0,
    100.0,
    30.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("GRP_LOWER/TXT_LOWER_STRINGVALUE", "Two") +
    "]",
  )
  let i3 = sk_test_symbol_instance(
    "L3",
    "SYM_LOWER",
    "Lower 3",
    0.0,
    80.0,
    100.0,
    30.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("GRP_LOWER/TXT_LOWER_TEXTSTYLE", "TS_LOWER") +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive(
      [master],
      [i1, i2, i3],
      true,
      document_extra=document_extra,
    ),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(sk_find_text(imported.project.artboards.get("sk_board_0").unwrap().doc, "One"))
  assert_true(sk_find_text(imported.project.artboards.get("sk_board_0").unwrap().doc, "Two"))
  assert_true(sk_find_text(imported.project.artboards.get("sk_board_0").unwrap().doc, "Base"))
  assert_false(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_unresolved"),
  )
  assert_false(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_style_missing"),
  )
  // 第三条只换字体：文本仍是 Base，但同一克隆文本的样式被改。
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let mut styled = 0
  for id in doc.nodes.keys() {
    match doc.nodes.get(id) {
      Some(n) =>
        if n.text == "Base" && n.style.font_size == 20.0 &&
          n.style.font_style == "italic" {
          styled = styled + 1
        }
      None => ()
    }
  }
  assert_eq(styled, 1)
}

///|
test "sketch: override 重复 oid 多段路径歧义不改任一克隆" {
  let t1 = sk_test_symbol_text("DUPID", "Dup A", 0.0, 0.0, 100.0, 20.0, 12.0, "OrigA")
  let t2 = sk_test_symbol_text("DUPID", "Dup B", 0.0, 20.0, 100.0, 20.0, 12.0, "OrigB")
  let group = sk_test_group_layer(
    "G",
    "Group",
    0.0,
    0.0,
    100.0,
    40.0,
    "",
    [t1, t2],
  )
  let master = sk_test_symbol_master(
    "MDUP",
    "DUP",
    "Dup Master",
    0.0,
    0.0,
    100.0,
    40.0,
    "",
    [group],
  )
  let inst = sk_test_symbol_instance(
    "IDUP",
    "DUP",
    "Dup Instance",
    0.0,
    0.0,
    100.0,
    40.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("G/DUPID_stringValue", "X") +
    "," +
    sk_test_symbol_override("DUPID_stringValue", "Y") +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive([master], [inst], true),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(
    sk_test_count_lossy(imported.lossy, "ambiguous target"),
    2,
    msg=imported.lossy.join(" | "),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  assert_true(sk_find_text(doc, "OrigA"))
  assert_true(sk_find_text(doc, "OrigB"))
  assert_false(sk_find_text(doc, "X"))
  assert_false(sk_find_text(doc, "Y"))
}

///|
test "sketch: override 任意深度文本与空串清空" {
  let txt = sk_test_symbol_text(
    "TXT",
    "Deep Text",
    0.0,
    0.0,
    100.0,
    20.0,
    12.0,
    "DeepBase",
  )
  let g2 = sk_test_group_layer("G2", "G2", 0.0, 0.0, 100.0, 20.0, "", [txt])
  let g1 = sk_test_group_layer("G1", "G1", 0.0, 0.0, 100.0, 20.0, "", [g2])
  let master = sk_test_symbol_master(
    "M_DEEP",
    "DEEP",
    "Deep Master",
    0.0,
    0.0,
    100.0,
    20.0,
    "",
    [g1],
  )
  let i1 = sk_test_symbol_instance(
    "D1",
    "DEEP",
    "Deep 1",
    0.0,
    0.0,
    100.0,
    20.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("G1/G2/TXT_stringValue", "") +
    "]",
  )
  let i2 = sk_test_symbol_instance(
    "D2",
    "DEEP",
    "Deep 2",
    0.0,
    40.0,
    100.0,
    20.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("TXT_stringValue", "Implicit") +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive([master], [i1, i2], true),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_false(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_unresolved"),
  )
  assert_false(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_unsupported"),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  assert_true(sk_find_text(doc, ""))
  assert_true(sk_find_text(doc, "Implicit"))
}

///|
test "sketch: override 嵌套 symbolInstance swap 与深层路径" {
  // B/C 的文本刻意用不同 oid：swap 到 C 后必须按 C 的 master 索引解析，
  // 若误用旧 B 索引，NEST_SW/CTXT_SW_stringValue 会 unresolved。
  let btxt = sk_test_symbol_text("BTXT_SW", "B Text", 0.0, 0.0, 100.0, 40.0, 12.0, "BText")
  let bmaster = sk_test_symbol_master(
    "MB_SW",
    "B",
    "Master B",
    0.0,
    0.0,
    100.0,
    40.0,
    "",
    [btxt],
  )
  let etxt = sk_test_symbol_text("ETXT_SW", "E Text", 0.0, 0.0, 100.0, 20.0, 12.0, "EDefault")
  let emaster = sk_test_symbol_master(
    "ME_SW",
    "E",
    "Master E",
    0.0,
    0.0,
    100.0,
    20.0,
    "",
    [etxt],
  )
  let ctxt = sk_test_symbol_text("CTXT_SW", "C Text", 0.0, 0.0, 100.0, 20.0, 12.0, "CText")
  let c_nested = sk_test_symbol_instance(
    "E_IN_C",
    "E",
    "E In C",
    0.0,
    20.0,
    100.0,
    20.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("ETXT_SW_stringValue", "CDefault") +
    "]",
  )
  let cmaster = sk_test_symbol_master(
    "MC_SW",
    "C",
    "Master C",
    0.0,
    0.0,
    100.0,
    40.0,
    "",
    [ctxt, c_nested],
  )
  let dtxt = sk_test_symbol_text("DTXT_SW", "D Text", 0.0, 0.0, 100.0, 60.0, 12.0, "DText")
  let dmaster = sk_test_symbol_master(
    "MD_SW",
    "D",
    "Master D",
    0.0,
    0.0,
    100.0,
    60.0,
    "",
    [dtxt],
  )
  let nested = sk_test_symbol_instance(
    "NEST_SW",
    "B",
    "Nested Swap",
    0.0,
    0.0,
    100.0,
    40.0,
    ",\"scale\":1",
  )
  let amaster = sk_test_symbol_master(
    "MA_SW",
    "A",
    "Master A",
    0.0,
    0.0,
    200.0,
    80.0,
    "",
    [nested],
  )
  let i1 = sk_test_symbol_instance(
    "SW1",
    "A",
    "Swap 1",
    0.0,
    0.0,
    200.0,
    80.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("NEST_SW_symbolID", "C") +
    "," +
    sk_test_symbol_override("NEST_SW/CTXT_SW_stringValue", "Deep") +
    "]",
  )
  let i2 = sk_test_symbol_instance(
    "SW2",
    "A",
    "Swap 2",
    0.0,
    100.0,
    200.0,
    80.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("NEST_SW_symbolID", "MISSING") +
    "," +
    sk_test_symbol_override("NEST_SW/BTXT_SW_stringValue", "Dropped") +
    "]",
  )
  let i3 = sk_test_symbol_instance(
    "SW3",
    "A",
    "Swap 3",
    0.0,
    200.0,
    200.0,
    80.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("NEST_SW_symbolID", "A") +
    "]",
  )
  let i4 = sk_test_symbol_instance(
    "SW4",
    "A",
    "Swap 4",
    0.0,
    300.0,
    200.0,
    80.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("NEST_SW_symbolID", "D") +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive(
      [amaster, bmaster, cmaster, dmaster, emaster],
      [i1, i2, i3, i4],
      true,
    ),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_symbol_override_swap_master_missing"))
  assert_true(sk_test_has_lossy(imported.lossy, "sketch_symbol_cycle"))
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_swap_size_mismatch"),
  )
  assert_true(sk_test_has_lossy(imported.lossy, "swap not applied"))
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  assert_true(sk_find_text(doc, "Deep"))
  assert_true(sk_find_text(doc, "BText"))
  assert_true(sk_find_text(doc, "DText"))
  // 目标 master C 自身嵌套实例的默认 override 也必须递归生效。
  assert_true(sk_find_text(doc, "CDefault"))
  assert_false(sk_find_text(doc, "Dropped"))
}

///|
test "sketch: override 图片与可见性" {
  let bmp = "{\"_class\":\"bitmap\",\"do_objectID\":\"BMP\",\"name\":\"Photo\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":64,\"height\":64},\"image\":{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImageData\",\"_ref\":\"images/a.png\"}}"
  let txt = sk_test_symbol_text("CAP", "Caption", 0.0, 70.0, 64.0, 20.0, 12.0, "Cap")
  let master = sk_test_symbol_master(
    "M_IMG",
    "IMG",
    "Image Master",
    0.0,
    0.0,
    64.0,
    90.0,
    "",
    [bmp, txt],
  )
  let i1 = sk_test_symbol_instance(
    "IMG1",
    "IMG",
    "Image 1",
    0.0,
    0.0,
    64.0,
    90.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("BMP_image", "b.png") +
    "]",
  )
  let i2 = sk_test_symbol_instance(
    "IMG2",
    "IMG",
    "Image 2",
    0.0,
    100.0,
    64.0,
    90.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("BMP_image", "images/missing.png") +
    "]",
  )
  let i3 = sk_test_symbol_instance(
    "IMG3",
    "IMG",
    "Image 3",
    0.0,
    200.0,
    64.0,
    90.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override_json("CAP_isVisible", "false") +
    "]",
  )
  // 非法 data URL（base64 解码失败）也归 image_missing，并回退原图。
  let i4 = sk_test_symbol_instance(
    "IMG4",
    "IMG",
    "Image 4",
    0.0,
    300.0,
    64.0,
    90.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override_json(
      "BMP_image",
      "\"data:image/png;base64,!!!\"",
    ) +
    "]",
  )
  let bytes_a = sk_test_data_url_bytes(sk_test_png_data_url)
  let bytes_b = sk_test_data_url_bytes(sk_test_png_data_url2)
  let imported = match sketch_import(
    sk_test_symbol_archive(
      [master],
      [i1, i2, i3, i4],
      true,
      extra_entries=[
        ("images/a.png", bytes_a),
        ("images/b.png", bytes_b),
      ],
    ),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(imported.images, 4)
  assert_eq(
    sk_test_count_lossy(imported.lossy, "sketch_symbol_override_image_missing"),
    2,
  )
  let want_b = sk_image_data_url_of_bytes("images/b.png", bytes_b)
  let want_a = sk_image_data_url_of_bytes("images/a.png", bytes_a)
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let mut count_b = 0
  let mut count_a = 0
  let mut hidden_texts = 0
  for id in doc.nodes.keys() {
    match doc.nodes.get(id) {
      Some(n) => {
        match n.kind {
          Image =>
            if n.text == want_b {
              count_b = count_b + 1
            } else if n.text == want_a {
              count_a = count_a + 1
            }
          Text =>
            if !n.style.visible {
              hidden_texts = hidden_texts + 1
            }
          _ => ()
        }
      }
      None => ()
    }
  }
  assert_eq(count_b, 1)
  assert_eq(count_a, 3)
  assert_eq(hidden_texts, 1)
}

///|
test "sketch: override 样式类（textColor/textStyle/color/layerStyle）" {
  let red = sk_test_color(1.0, 0.0, 0.0)
  let blue = sk_test_color(0.0, 0.0, 1.0)
  let green = sk_test_color(0.0, 0.8, 0.0)
  let border = sk_test_color(0.2, 0.2, 0.8)
  let border_alpha = sk_test_color_alpha(0.2, 0.2, 0.8, 0.5)
  let layer_fill = sk_test_color(0.1, 0.6, 0.2)
  let rect_style = ",\"style\":{\"borders\":[{\"isEnabled\":true,\"thickness\":2,\"color\":" +
    border_alpha +
    "}]}"
  let master = sk_test_symbol_master(
    "M_STY",
    "STY",
    "Style Master",
    0.0,
    0.0,
    200.0,
    160.0,
    "",
    [
      sk_test_symbol_text("TXT1", "T1", 0.0, 0.0, 100.0, 20.0, 12.0, "One"),
      sk_test_symbol_text("TXT2", "T2", 0.0, 20.0, 100.0, 20.0, 12.0, "Two"),
      sk_test_rect_layer("RECT", "R1", 0.0, 40.0, 100.0, 20.0, extra=rect_style),
      sk_test_rect_layer("RECT2", "R2", 0.0, 60.0, 100.0, 20.0),
      sk_test_rect_layer("RECT3", "R3", 0.0, 80.0, 100.0, 20.0),
      sk_test_rect_layer("RECT4", "R4", 0.0, 100.0, 100.0, 20.0),
      sk_test_symbol_text("TXT3", "T3", 0.0, 120.0, 100.0, 20.0, 12.0, "Three"),
      sk_test_group_layer("GRP", "RG", 0.0, 140.0, 100.0, 20.0, "", []),
    ],
  )
  let layer_style = "{\"do_objectID\":\"LS1\",\"name\":\"LS\",\"value\":{\"_class\":\"style\",\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    layer_fill +
    "}],\"borders\":[{\"isEnabled\":true,\"thickness\":2,\"color\":" +
    border_alpha +
    "}],\"shadows\":[],\"contextSettings\":{\"_class\":\"graphicsContextSettings\",\"blendMode\":0,\"opacity\":0.8}}}"
  let dup1 = "{\"do_objectID\":\"DUP\",\"name\":\"D1\",\"value\":{\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    red +
    "}]}}"
  let dup2 = "{\"do_objectID\":\"DUP\",\"name\":\"D2\",\"value\":{\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    green +
    "}]}}"
  let ts = "{\"do_objectID\":\"TS1\",\"name\":\"TS\",\"value\":{\"textStyle\":{\"encodedAttributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter-BoldItalic\",\"size\":18}},\"MSAttributedStringColorAttribute\":" +
    green +
    ",\"paragraphStyle\":{\"_class\":\"paragraphStyle\",\"alignment\":2}}}}}"
  let document_extra = ",\"layerStyles\":{\"_class\":\"sharedStyleContainer\",\"objects\":[" +
    layer_style +
    "," +
    dup1 +
    "," +
    dup2 +
    "]},\"layerTextStyles\":{\"_class\":\"sharedTextStyleContainer\",\"objects\":[" +
    ts +
    "]}"
  let inst = sk_test_symbol_instance(
    "ISTY",
    "STY",
    "Style Instance",
    0.0,
    0.0,
    200.0,
    160.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override_json("TXT1_textColor", red) +
    "," +
    sk_test_symbol_override("TXT2_textStyle", "TS1") +
    "," +
    sk_test_symbol_override_json("TXT3_color:fill-0", green) +
    "," +
    sk_test_symbol_override_json("RECT_color:fill-0", green) +
    "," +
    sk_test_symbol_override_json("RECT_color:border-0", blue) +
    "," +
    sk_test_symbol_override("RECT2_layerStyle", "ls1") +
    "," +
    sk_test_symbol_override("RECT3_layerStyle", "DUP") +
    "," +
    sk_test_symbol_override("RECT4_layerStyle", "NOPE") +
    "," +
    sk_test_symbol_override_json("GRP_color:fill-0", red) +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive(
      [master],
      [inst],
      true,
      document_extra=document_extra,
    ),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_style_ambiguous"),
  )
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_style_missing"),
  )
  assert_false(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_unresolved"),
  )
  // 共享 layer style 的边框颜色 alpha 被丢弃 → partial。
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_partial"),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let t1 = match sk_find_node_by_name(doc, "T1") {
    Some(n) => n
    None => fail("缺少 T1")
  }
  assert_eq(t1.style.text_color, "#ff0000")
  let t2 = match sk_find_node_by_name(doc, "T2") {
    Some(n) => n
    None => fail("缺少 T2")
  }
  assert_eq(t2.style.font_size, 18.0)
  assert_eq(t2.style.font_weight, "bold")
  assert_eq(t2.style.font_style, "italic")
  assert_eq(t2.style.text_align, "center")
  assert_eq(t2.style.text_color, "#00cc00")
  let r1 = match sk_find_node_by_name(doc, "R1") {
    Some(n) => n
    None => fail("缺少 R1")
  }
  assert_eq(r1.style.fill, "#00cc00")
  assert_eq(r1.style.stroke, "#0000ff")
  assert_eq(r1.style.stroke_width, 2.0)
  let r2 = match sk_find_node_by_name(doc, "R2") {
    Some(n) => n
    None => fail("缺少 R2")
  }
  assert_eq(r2.style.fill, "#1a9933")
  assert_eq(r2.style.stroke, "#3333cc")
  assert_eq(r2.style.stroke_width, 2.0)
  assert_eq(r2.style.opacity, 0.8)
  // 官方 text 颜色形态 `_color:fill-0` 必须落到 text_color。
  let t3 = match sk_find_node_by_name(doc, "T3") {
    Some(n) => n
    None => fail("缺少 T3")
  }
  assert_eq(t3.style.text_color, "#00cc00")
  // Group 目标的 color/layerStyle 必须经导出保留（detach 同路径）。
  let grp = match sk_find_node_by_name(doc, "RG") {
    Some(n) => n
    None => fail("缺少 RG")
  }
  assert_eq(grp.style.fill, "#ff0000")
  let exported = match sketch_export(imported.project) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  let again = match sketch_import(exported.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let rdoc = again.project.artboards.get("sk_board_0").unwrap().doc
  let rgrp = match sk_find_node_by_name(rdoc, "RG") {
    Some(n) => n
    None => fail("再导入缺少 RG")
  }
  assert_eq(rgrp.style.fill, "#ff0000")
}

///|
test "sketch: italic 经 detach/导出后再导入不丢 font_style" {
  let txt = sk_test_symbol_text(
    "ITXT",
    "Italic Base",
    0.0,
    0.0,
    100.0,
    20.0,
    12.0,
    "Italic Base",
  )
  let plain = sk_test_symbol_text(
    "PLTXT",
    "Plain Text",
    0.0,
    20.0,
    100.0,
    20.0,
    12.0,
    "Plain",
  )
  let nitalic = sk_test_symbol_text(
    "NITXT",
    "Normal Italic",
    0.0,
    40.0,
    100.0,
    20.0,
    12.0,
    "Normal Italic",
    font="Inter-Italic",
  )
  let master = sk_test_symbol_master(
    "M_IT",
    "IT",
    "Italic Master",
    0.0,
    0.0,
    100.0,
    60.0,
    "",
    [txt, plain, nitalic],
  )
  let ts = "{\"do_objectID\":\"TS_IT\",\"name\":\"TS Italic\",\"value\":{\"textStyle\":{\"encodedAttributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter-BoldItalic\",\"size\":18}}}}}}"
  let document_extra = ",\"layerTextStyles\":{\"_class\":\"sharedTextStyleContainer\",\"objects\":[" +
    ts +
    "]}"
  let inst = sk_test_symbol_instance(
    "IIT",
    "IT",
    "Italic Instance",
    0.0,
    0.0,
    100.0,
    60.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("ITXT_textStyle", "TS_IT") +
    "]",
  )
  let data = sk_test_symbol_archive(
    [master],
    [inst],
    true,
    document_extra=document_extra,
  )
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let clone = match sk_find_text_node(doc, "Italic Base") {
    Some(n) => n
    None => fail("缺少克隆文本")
  }
  assert_eq(clone.style.font_style, "italic")
  let _ = doc.update_node(clone.id, fn(n) {
    { ..n, text: "Italic Edited" }
  })
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_true(sk_test_has_lossy(patched.lossy, "sketch_symbol_detached"))
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = match arch.json("pages/PAGE_SCREEN.json") {
    Ok(j) => j.stringify()
    Err(e) => fail(e)
  }
  assert_true(page.contains("\"name\":\"Inter-SemiBoldItalic\""), msg=page)
  assert_true(page.contains("\"name\":\"Inter-Italic\""), msg=page)
  // 直接导出同样保留 italic；非 italic 文本仍写 Inter。
  let exported = match sketch_export(imported.project) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  let earch = match SketchArchive::open(exported.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let epage = sk_test_page_text(earch)
  assert_true(epage.contains("\"name\":\"Inter-SemiBoldItalic\""), msg=epage)
  assert_true(epage.contains("\"name\":\"Inter-Italic\""), msg=epage)
  assert_true(epage.contains("\"name\":\"Inter\""), msg=epage)
  // export → import 往返：基础文本导入同样识别 italic。
  let again = match sketch_import(exported.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let rdoc = again.project.artboards.get("sk_board_0").unwrap().doc
  let edited = match sk_find_text_node(rdoc, "Italic Edited") {
    Some(n) => n
    None => fail("再导入缺少斜体文本")
  }
  assert_eq(edited.style.font_style, "italic")
  let normal_italic = match sk_find_text_node(rdoc, "Normal Italic") {
    Some(n) => n
    None => fail("再导入缺少常规斜体文本")
  }
  assert_eq(normal_italic.style.font_style, "italic")
  assert_eq(normal_italic.style.font_weight, "normal")
}

///|
test "sketch: text 的 fillColor 别名落到 text_color" {
  let master = sk_test_symbol_master(
    "M_FC",
    "FC",
    "FillColor Master",
    0.0,
    0.0,
    100.0,
    40.0,
    "",
    [
      sk_test_symbol_text("TFC", "FC Text", 0.0, 0.0, 100.0, 40.0, 12.0, "FC"),
    ],
  )
  let inst = sk_test_symbol_instance(
    "I_FC",
    "FC",
    "FillColor Instance",
    0.0,
    0.0,
    100.0,
    40.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override_json("TFC_fillColor", sk_test_color(1.0, 0.0, 0.0)) +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive([master], [inst], true),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_false(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_unresolved"),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "FC Text") {
    Some(n) => n
    None => fail("缺少 FC Text")
  }
  // Text 只读 text_color；fillColor 写 style.fill 会静默无效。
  assert_eq(n.style.text_color, "#ff0000")
}

///|
test "sketch: shared layerStyle 单 stop 渐变报 partial" {
  let red = sk_test_color(1.0, 0.0, 0.0)
  let grad = "{\"_class\":\"gradient\",\"gradientType\":0,\"from\":{\"_class\":\"point\",\"x\":0,\"y\":0},\"to\":{\"_class\":\"point\",\"x\":1,\"y\":0},\"stops\":[{\"_class\":\"gradientStop\",\"position\":0,\"color\":" +
    red +
    "}]}"
  let ls = "{\"do_objectID\":\"LS_1STOP\",\"name\":\"One Stop\",\"value\":{\"_class\":\"style\",\"fills\":[{\"isEnabled\":true,\"fillType\":1,\"gradient\":" +
    grad +
    "}]}}"
  let document_extra = ",\"layerStyles\":{\"_class\":\"sharedStyleContainer\",\"objects\":[" +
    ls +
    "]}"
  let master = sk_test_symbol_master(
    "M_1STOP",
    "ONE",
    "One Stop Master",
    0.0,
    0.0,
    100.0,
    40.0,
    "",
    [sk_test_rect_layer("R_1STOP", "R", 0.0, 0.0, 100.0, 40.0)],
  )
  let inst = sk_test_symbol_instance(
    "I_1STOP",
    "ONE",
    "One Stop Instance",
    0.0,
    0.0,
    100.0,
    40.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("R_1STOP_layerStyle", "LS_1STOP") +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive(
      [master],
      [inst],
      true,
      document_extra=document_extra,
    ),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_partial"),
    msg=imported.lossy.join("; "),
  )
}

///|
test "sketch: text 上的 layerStyle fill 映射 text_color，边框明确不支持" {
  let red = sk_test_color(1.0, 0.0, 0.0)
  let border = sk_test_color(0.2, 0.2, 0.8)
  let layer_style = "{\"do_objectID\":\"LS_TXT\",\"name\":\"LS Text\",\"value\":{\"_class\":\"style\",\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    red +
    "}],\"borders\":[{\"isEnabled\":true,\"thickness\":2,\"color\":" +
    border +
    "}],\"shadows\":[],\"contextSettings\":{\"_class\":\"graphicsContextSettings\",\"blendMode\":0,\"opacity\":0.8}}}"
  let document_extra = ",\"layerStyles\":{\"_class\":\"sharedStyleContainer\",\"objects\":[" +
    layer_style +
    "]}"
  let master = sk_test_symbol_master(
    "M_LST",
    "LST",
    "LayerStyle Text Master",
    0.0,
    0.0,
    100.0,
    40.0,
    "",
    [
      sk_test_symbol_text(
        "TLS",
        "TLS Text",
        0.0,
        0.0,
        100.0,
        40.0,
        12.0,
        "TLS",
      ),
    ],
  )
  let inst = sk_test_symbol_instance(
    "I_LST",
    "LST",
    "LayerStyle Text Instance",
    0.0,
    0.0,
    100.0,
    40.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("TLS_layerStyle", "LS_TXT") +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive(
      [master],
      [inst],
      true,
      document_extra=document_extra,
    ),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "TLS Text") {
    Some(n) => n
    None => fail("缺少 TLS Text")
  }
  assert_eq(n.style.text_color, "#ff0000")
  assert_eq(n.style.opacity, 0.8)
  // Text 不渲染描边；layerStyle 的 border 不能静默写进 style.stroke。
  assert_true(
    sk_test_has_lossy(
      imported.lossy,
      "sketch_symbol_override_unsupported",
    ),
  )
  assert_eq(n.style.stroke, "none")
}

///|
test "sketch: 补丁按 font_style 回写 italic 字体名" {
  let data = sk_test_archive_custom(
    sk_test_symbol_text(
      "TXT_PATCH_IT",
      "Patch Italic",
      0.0,
      0.0,
      100.0,
      20.0,
      12.0,
      "Patch",
    ),
    [],
  )
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = match sk_find_node_by_name(doc, "Patch Italic") {
    Some(n) => n
    None => fail("缺少 Patch Italic")
  }
  let _ = doc.update_node(node.id, fn(n) {
    { ..n, style: { ..n.style, font_style: "italic" } }
  })
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = sk_test_page_text(arch)
  assert_true(page.contains("\"name\":\"Inter-Italic\""), msg=page)
  // 改回常规：原稿字体名是 Inter，补丁不得留下 Italic。
  let _ = doc.update_node(node.id, fn(n) {
    { ..n, style: { ..n.style, font_style: "normal" } }
  })
  let patched2 = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch2 = match SketchArchive::open(patched2.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page2 = sk_test_page_text(arch2)
  assert_true(page2.contains("\"name\":\"Inter\""), msg=page2)
  assert_false(page2.contains("\"name\":\"Inter-Italic\""), msg=page2)
}

///|
test "sketch: 符号预算耗尽只报一次" {
  let ctx : SkSymCtx = {
    masters: Map([]),
    stack: [],
    depth: 0,
    scale: 1.0,
    ns: "budget_",
    ov: None,
    ov_prefix: "",
    shared: SkSharedStyles::default(),
    idx_cache: Map([]),
    in_master_def: false,
    budget: [1],
    oid_counts: Map([]),
  }
  let lossy : Array[String] = []
  assert_true(sk_symbol_take_budget(ctx, "A", lossy))
  assert_false(sk_symbol_take_budget(ctx, "B", lossy))
  assert_eq(lossy.length(), 1)
  assert_false(sk_symbol_take_budget(ctx, "C", lossy))
  assert_eq(lossy.length(), 1)
  assert_true(sk_test_has_lossy(lossy, "sketch_symbol_budget_exceeded"))
}

///|
test "sketch: 克隆预算在导入路径耗尽后停止插入" {
  let arch = match SketchArchive::open(sk_test_archive_custom("", [])) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let doc = Document::new({ width: 390.0, height: 844.0 })
  let first = @json.parse(
    sk_test_symbol_oval("BUD1", "Budget 1", 0.0, 0.0, 10.0, 10.0),
  ) catch {
    _ => fail("预算 fixture 非法")
  }
  let second = @json.parse(
    sk_test_symbol_oval("BUD2", "Budget 2", 0.0, 10.0, 10.0, 10.0),
  ) catch {
    _ => fail("预算 fixture 非法")
  }
  let sym : SkSymCtx = {
    masters: Map([]),
    stack: [],
    depth: 0,
    scale: 1.0,
    ns: "probe_",
    ov: None,
    ov_prefix: "",
    shared: SkSharedStyles::default(),
    idx_cache: Map([]),
    in_master_def: false,
    budget: [1],
    oid_counts: Map([]),
  }
  let warnings : Array[String] = []
  let lossy : Array[String] = []
  let counters : Array[Int] = [0, 0, 0]
  let a = sk_import_layer(
    arch,
    doc,
    first,
    "root",
    "0",
    "board",
    Map([]),
    [],
    warnings,
    lossy,
    counters,
    sym,
  )
  let b = sk_import_layer(
    arch,
    doc,
    second,
    "root",
    "1",
    "board",
    Map([]),
    [],
    warnings,
    lossy,
    counters,
    sym,
  )
  assert_true(a is Some(_))
  assert_true(b is None)
  assert_eq(counters[0], 1)
  assert_eq(lossy.length(), 1)
  assert_true(sk_test_has_lossy(lossy, "sketch_symbol_budget_exceeded"))
}

///|
test "sketch: override 后补丁保留与编辑后 detach" {
  let master = sk_test_symbol_master(
    "M_PO",
    "PO",
    "Patch Override",
    0.0,
    0.0,
    100.0,
    50.0,
    "",
    [sk_test_symbol_text("PT", "Patch Text", 0.0, 0.0, 100.0, 50.0, 12.0, "Base")],
  )
  let inst = sk_test_symbol_instance(
    "IPO",
    "PO",
    "Patch Override Instance",
    0.0,
    0.0,
    100.0,
    50.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("PT_stringValue", "O") +
    "]",
  )
  let data = sk_test_symbol_archive([master], [inst], true)
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let clone = match sk_find_text_node(doc, "O") {
    Some(n) => n
    None => fail("缺少 override 文本")
  }
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_false(sk_test_has_lossy(patched.lossy, "sketch_symbol_detached"))
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = match arch.json("pages/PAGE_SCREEN.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let layer = match sk_test_json_layer(page, "IPO") {
    Some(j) => j
    None => fail("补丁后缺少实例")
  }
  assert_eq(sk_jclass(layer), "symbolInstance")
  assert_eq(sk_jstr(layer, "symbolID"), "PO")
  assert_eq(sk_jarr(layer, "overrideValues").length(), 1)
  // 编辑克隆文本后 detach：补丁保留 override 的渲染结果。
  let _ = doc.update_node(clone.id, fn(n) {
    { ..n, text: "Edited" }
  })
  let patched2 = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("二次补丁失败：" + e)
  }
  assert_true(sk_test_has_lossy(patched2.lossy, "sketch_symbol_detached"))
  let arch2 = match SketchArchive::open(patched2.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page2 = match arch2.json("pages/PAGE_SCREEN.json") {
    Ok(j) => j.stringify()
    Err(e) => fail(e)
  }
  assert_true(page2.contains("Edited"), msg=page2)
}

///|
test "sketch: 外层 override 覆盖嵌套默认且不同属性互不覆盖" {
  let btxt = sk_test_symbol_text(
    "BTXT",
    "Base Text",
    0.0,
    0.0,
    100.0,
    20.0,
    12.0,
    "InnerBase",
  )
  let bmaster = sk_test_symbol_master(
    "MB_MERGE",
    "B_MERGE",
    "Merge B",
    0.0,
    0.0,
    100.0,
    20.0,
    "",
    [btxt],
  )
  let nested = sk_test_symbol_instance(
    "N_MERGE",
    "B_MERGE",
    "Nested Merge",
    0.0,
    0.0,
    100.0,
    20.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("BTXT_stringValue", "Local") +
    "]",
  )
  let amaster = sk_test_symbol_master(
    "MA_MERGE",
    "A_MERGE",
    "Merge A",
    0.0,
    0.0,
    200.0,
    40.0,
    "",
    [nested],
  )
  let outer = sk_test_symbol_instance(
    "OUTER_MERGE",
    "A_MERGE",
    "Outer Merge",
    0.0,
    0.0,
    200.0,
    40.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("N_MERGE/BTXT_stringValue", "Parent") +
    "," +
    sk_test_symbol_override_json("N_MERGE/BTXT_isVisible", "false") +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive([amaster, bmaster], [outer], true),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  // 外层实例的显式 override 覆盖 master 内嵌套实例的默认值。
  assert_true(sk_find_text(doc, "Parent"))
  assert_false(sk_find_text(doc, "Local"))
  // 被覆盖的嵌套默认值仍以 duplicate 透明上报（保留首条 = 外层值）。
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_duplicate"),
  )
  let text = match sk_find_text_node(doc, "Parent") {
    Some(n) => n
    None => fail("缺少合并文本")
  }
  assert_false(text.style.visible)
}

///|
test "sketch: 补丁扁平化实例、再导入与导出字节稳定" {
  let label = sk_test_symbol_text(
    "TXT1",
    "Label Node",
    12.0,
    12.0,
    80.0,
    24.0,
    16.0,
    "Label",
  )
  let master = sk_test_symbol_master(
    "SYM_BTN",
    "SYM_BTN",
    "Button",
    20.0,
    40.0,
    120.0,
    48.0,
    "",
    [label],
  )
  let inst1 = sk_test_symbol_instance(
    "INST1",
    "SYM_BTN",
    "INST 1",
    100.0,
    200.0,
    120.0,
    48.0,
    ",\"scale\":1",
  )
  let inst2 = sk_test_symbol_instance(
    "INST2",
    "SYM_BTN",
    "INST 2",
    100.0,
    300.0,
    120.0,
    48.0,
    ",\"scale\":1",
  )
  let data = sk_test_symbol_archive([master], [inst1, inst2], false)
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let project = imported.project
  let screen = project.artboards.get("sk_board_0").unwrap()
  let go = match sk_find_text_node(screen.doc, "Label") {
    Some(n) => n
    None => fail("缺少克隆文本")
  }
  // 两个实例的克隆文本都来自 master：按实例依次改名
  let _ = screen.doc.update_node(go.id, fn(n) {
    { ..n, text: "Patched1" }
  })
  let second = match sk_find_text_node(screen.doc, "Label") {
    Some(n) => n
    None => fail("缺少第二个克隆文本")
  }
  let _ = screen.doc.update_node(second.id, fn(n) {
    { ..n, text: "Patched2" }
  })
  let patched = match sketch_patch_export(data, project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_eq(patched.added, 2)
  assert_eq(patched.updated, 3)
  assert_eq(patched.removed, 0)
  assert_true(sk_test_has_lossy(patched.lossy, "sketch_symbol_detached"))
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page_s = match arch.json("pages/PAGE_SCREEN.json") {
    Ok(j) => j.stringify()
    Err(e) => fail(e)
  }
  assert_eq(sk_test_count(page_s, "\"symbolID\""), 0, msg=page_s)
  assert_eq(sk_test_count(page_s, "\"overrideValues\""), 0, msg=page_s)
  assert_true(page_s.contains("Patched1"), msg=page_s)
  assert_true(page_s.contains("Patched2"), msg=page_s)
  assert_eq(sk_test_count(page_s, "\"_class\":\"group\""), 2, msg=page_s)
  let sym_s = match arch.json("pages/PAGE_SYM.json") {
    Ok(j) => j.stringify()
    Err(e) => fail(e)
  }
  assert_true(sym_s.contains("\"_class\":\"symbolMaster\""), msg=sym_s)
  assert_true(sym_s.contains("\"symbolID\":\"SYM_BTN\""), msg=sym_s)
  // 同一原稿 + Project 连续补丁两次，字节逐字相等
  let patched2 = match sketch_patch_export(data, project) {
    Ok(r) => r
    Err(e) => fail("二次补丁失败：" + e)
  }
  assert_eq(
    @base64.encode(patched.bytes.exact_view()),
    @base64.encode(patched2.bytes.exact_view()),
  )
  // 导出：实例按普通 group 发射；不写 symbolID/overrideValues
  let exported = match sketch_export(project) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  let earch = match SketchArchive::open(exported.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let epage = sk_test_page_text(earch)
  // 两个实例 group + 定义点摊平后的 master group（整页回退板）
  assert_eq(sk_test_count(epage, "\"_class\":\"group\""), 3, msg=epage)
  assert_eq(sk_test_count(epage, "\"symbolID\""), 0, msg=epage)
  assert_eq(sk_test_count(epage, "\"overrideValues\""), 0, msg=epage)
  let exported2 = match sketch_export(project) {
    Ok(r) => r
    Err(e) => fail(e)
  }
  assert_eq(
    @base64.encode(exported.bytes.exact_view()),
    @base64.encode(exported2.bytes.exact_view()),
  )
  let again = match sketch_import(exported.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  assert_eq(again.boards, 2)
  assert_eq(again.texts, 3)
  assert_false(sk_test_has_lossy(again.lossy, "sketch_symbol_master_missing"))
}

///|
test "sketch: 实例 flow 的删除/改向/新增与补丁双分支" {
  let master = sk_test_symbol_master(
    "M_FLOW",
    "M",
    "Flow Master",
    0.0,
    0.0,
    100.0,
    50.0,
    "",
    [sk_test_symbol_text("MTXT", "M Text", 0.0, 0.0, 100.0, 50.0, 12.0, "M")],
  )
  let flow_to_art2 = ",\"flow\":{\"_class\":\"flowConnection\",\"destinationArtboardID\":\"ART2\",\"animationType\":0}"
  let i1 = sk_test_symbol_instance(
    "I1",
    "M",
    "I1",
    0.0,
    0.0,
    100.0,
    50.0,
    ",\"scale\":1" + flow_to_art2,
  )
  let i2 = sk_test_symbol_instance(
    "I2",
    "M",
    "I2",
    0.0,
    100.0,
    100.0,
    50.0,
    ",\"scale\":1" + flow_to_art2,
  )
  let i3 = sk_test_symbol_instance(
    "I3",
    "NOPE",
    "I3",
    0.0,
    200.0,
    100.0,
    50.0,
    ",\"scale\":1",
  )
  let art1 = sk_test_symbol_artboard("ART1", "One", 0.0, [i1, i2, i3])
  let art2 = sk_test_symbol_artboard("ART2", "Two", 480.0, [])
  let art3 = sk_test_symbol_artboard("ART3", "Three", 960.0, [])
  let page = "{\"_class\":\"page\",\"do_objectID\":\"PAGE1\",\"name\":\"Flows\",\"layers\":[" +
    art1 +
    "," +
    art2 +
    "," +
    art3 +
    "," +
    master +
    "]}"
  let document = "{\"_class\":\"document\",\"pages\":[{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImmutablePage\",\"_ref\":\"pages/PAGE1\"}]}"
  let entries : Array[(String, Bytes)] = [
    ("document.json", @utf8.encode(document)),
    ("meta.json", @utf8.encode("{\"version\":123,\"compatibilityVersion\":99}")),
    ("user.json", @utf8.encode("{}")),
    ("pages/PAGE1.json", @utf8.encode(page)),
  ]
  let data = match sketch_archive_write(entries) {
    Ok(b) => b
    Err(e) => abort("合成 flow sketch 失败：" + e)
  }
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(imported.project.flows.length(), 2)
  let project = imported.project
  let next : Array[FlowEdge] = []
  for e in project.flows.iter() {
    if e.trigger == "tap:sk_i1" {
      continue
    } else if e.trigger == "tap:sk_i2" {
      next.push({ ..e, to: "sk_board_2" })
    } else {
      next.push(e)
    }
  }
  next.push({
    from: "sk_board_0",
    to: "sk_board_1",
    trigger: "tap:sk_i3",
    transition: "push",
  })
  project.flows = next
  let patched = match sketch_patch_export(data, project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_eq(patched.removed, 0)
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let mut page_name = ""
  for name in arch.names.iter() {
    if name.has_prefix("pages/") && name.has_suffix(".json") {
      page_name = name
      break
    }
  }
  let page_s = match arch.json(page_name) {
    Ok(j) => j.stringify()
    Err(e) => fail(e)
  }
  assert_eq(sk_test_count(page_s, "destinationArtboardID"), 2, msg=page_s)
  let page_j = match arch.json("pages/PAGE1.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let i1_layer = match sk_test_json_layer(page_j, "I1") {
    Some(j) => j
    None => fail("补丁后缺少 I1")
  }
  match i1_layer.value("flow") {
    Some(_) => fail("I1 的旧 flow 应被删除")
    None => ()
  }
  let i2_layer = match sk_test_json_layer(page_j, "I2") {
    Some(j) => j
    None => fail("补丁后缺少 I2")
  }
  let i2_flow = match sk_jobj(i2_layer, "flow") {
    Some(f) => f
    None => fail("I2 应保留 flow")
  }
  assert_eq(sk_jstr(i2_flow, "destinationArtboardID"), "ART3")
  let i3_layer = match sk_test_json_layer(page_j, "I3") {
    Some(j) => j
    None => fail("补丁后缺少 I3")
  }
  assert_eq(sk_jclass(i3_layer), "symbolInstance")
  let i3_flow = match sk_jobj(i3_layer, "flow") {
    Some(f) => f
    None => fail("I3 应新增 flow")
  }
  assert_eq(sk_jstr(i3_flow, "destinationArtboardID"), "ART2")
  // 再导入：删除/改向/新增都从 flow 事实源恢复
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  assert_eq(again.project.flows.length(), 2)
  let mut i2_ok = false
  let mut i3_ok = false
  for e in again.project.flows.iter() {
    if e.from == "sk_board_0" &&
      e.trigger == "tap:sk_i2" &&
      e.to == "sk_board_2" {
      i2_ok = true
    }
    if e.from == "sk_board_0" &&
      e.trigger == "tap:sk_i3" &&
      e.to == "sk_board_1" {
      i3_ok = true
    }
  }
  assert_true(i2_ok, msg="I2 改向未恢复")
  assert_true(i3_ok, msg="I3 新增 flow 未恢复")
}

///|
test "sketch: 嵌套缩放只乘一次（文本/oval 单次缩放）" {
  let ntext = sk_test_symbol_text(
    "T",
    "T Text",
    10.0,
    5.0,
    20.0,
    10.0,
    16.0,
    "Scaled",
  )
  let master_n = sk_test_symbol_master(
    "MN",
    "N",
    "Master N",
    0.0,
    0.0,
    40.0,
    20.0,
    "",
    [ntext],
  )
  let nest = sk_test_symbol_instance(
    "NEST_N",
    "N",
    "Nested N",
    0.0,
    0.0,
    40.0,
    20.0,
    ",\"scale\":1",
  )
  let oval = sk_test_symbol_oval("OVAL", "Oval", 40.0, 20.0, 40.0, 20.0)
  let master_m = sk_test_symbol_master(
    "MM",
    "M",
    "Master M",
    0.0,
    0.0,
    100.0,
    50.0,
    "",
    [nest, oval],
  )
  let outer = sk_test_symbol_instance(
    "OUTER_M",
    "M",
    "Instance M",
    0.0,
    0.0,
    200.0,
    100.0,
    ",\"scale\":2",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive([master_m, master_n], [outer], true),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_false(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_size_mismatch"),
  )
  let screen = imported.project.artboards.get("sk_board_0").unwrap()
  let nest_node = match sk_find_node_by_name(screen.doc, "Nested N") {
    Some(n) => n
    None => fail("缺少 Nested N")
  }
  assert_eq(node_w(nest_node), 80.0)
  assert_eq(node_h(nest_node), 40.0)
  let t = match sk_find_text_node(screen.doc, "Scaled") {
    Some(n) => n
    None => fail("缺少缩放文本")
  }
  assert_eq(node_x(t), 20.0)
  assert_eq(node_y(t), 10.0)
  assert_eq(node_w(t), 40.0)
  assert_eq(node_h(t), 20.0)
  assert_eq(t.style.font_size, 32.0)
  let oval_node = match sk_find_node_by_name(screen.doc, "Oval") {
    Some(n) => n
    None => fail("缺少 Oval")
  }
  assert_eq(node_w(oval_node), 80.0)
  assert_eq(node_h(oval_node), 40.0)
  // R11(a): w≠h oval 落四段贝塞尔 path，不再用 min(w,h)/2 胶囊圆角。
  assert_eq(oval_node.style.corner_radius, 0.0)
  let oval_subs = match vec_path_parse(oval_node.style.path) {
    Some(v) => v
    None => fail("oval 应导入为 path")
  }
  assert_eq(oval_subs.length(), 1)
  assert_eq(oval_subs[0].segs.length(), 4)
  assert_true(oval_subs[0].closed)
}

///|
test "sketch: 定义点嵌套实例不被补丁自动 detach" {
  let atext = sk_test_symbol_text(
    "ATXT",
    "A Text",
    0.0,
    0.0,
    50.0,
    20.0,
    12.0,
    "A",
  )
  let nested_b = sk_test_symbol_instance(
    "NEST_B",
    "B",
    "Nested B",
    0.0,
    20.0,
    40.0,
    20.0,
    ",\"scale\":1",
  )
  let master_a = sk_test_symbol_master(
    "MA",
    "A",
    "Master A",
    0.0,
    0.0,
    100.0,
    50.0,
    "",
    [atext, nested_b],
  )
  let outer = sk_test_symbol_instance(
    "OUTER_A",
    "A",
    "Instance A",
    0.0,
    0.0,
    100.0,
    50.0,
    ",\"scale\":1",
  )
  let master_b = sk_test_symbol_master(
    "MB",
    "B",
    "Master B",
    0.0,
    0.0,
    40.0,
    20.0,
    "",
    [sk_test_symbol_text("BTXT2", "B Text", 0.0, 0.0, 40.0, 20.0, 10.0, "B")],
  )
  let data = sk_test_symbol_archive([master_b], [master_a, outer], true)
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let screen = imported.project.artboards.get("sk_board_0").unwrap()
  let ma_node = match sk_find_node_by_name(screen.doc, "Master A") {
    Some(n) => n
    None => fail("缺少 Master A")
  }
  let mut nb_def : Node? = None
  for cid in ma_node.children.iter() {
    match screen.doc.nodes.get(cid) {
      Some(c) =>
        if c.name == "Nested B" {
          nb_def = Some(c)
        }
      None => ()
    }
  }
  let nb = match nb_def {
    Some(n) => n
    None => fail("定义点缺少 Nested B")
  }
  assert_eq(nb.children.length(), 0)
  assert_true(
    sk_test_has_lossy(
      imported.lossy,
      "sketch_symbol_definition_instance_static",
    ),
  )
  let ia_node = match sk_find_node_by_name(screen.doc, "Instance A") {
    Some(n) => n
    None => fail("缺少 Instance A")
  }
  let mut nb_inst : Node? = None
  for cid in ia_node.children.iter() {
    match screen.doc.nodes.get(cid) {
      Some(c) =>
        if c.name == "Nested B" {
          nb_inst = Some(c)
        }
      None => ()
    }
  }
  let nbi = match nb_inst {
    Some(n) => n
    None => fail("实例里缺少 Nested B")
  }
  assert_eq(nbi.children.length(), 1)
  let nbi_text = match screen.doc.nodes.get(nbi.children[0]) {
    Some(n) => n
    None => fail("实例里的 B 缺少文本")
  }
  assert_eq(nbi_text.text, "B")
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  // 未编辑的展开实例保留 symbolInstance，不物化克隆子层
  assert_eq(patched.added, 0)
  // SCREEN 板 1 + Master A 1 + A Text 1 + 定义点 Nested B 1 + Instance A 1
  // + SYM 空板 1 = 6
  assert_eq(patched.updated, 6)
  assert_eq(patched.removed, 0)
  assert_false(
    sk_test_has_lossy(patched.lossy, "sketch_symbol_detached: Instance A"),
  )
  assert_false(
    sk_test_has_lossy(patched.lossy, "sketch_symbol_detached: Nested B"),
  )
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = match arch.json("pages/PAGE_SCREEN.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let ma_layer = match sk_test_json_layer(page, "MA") {
    Some(j) => j
    None => fail("补丁后缺少 MA")
  }
  assert_eq(sk_jclass(ma_layer), "symbolMaster")
  let nb_layer = match sk_test_json_layer(page, "NEST_B") {
    Some(j) => j
    None => fail("补丁后缺少 NEST_B")
  }
  assert_eq(sk_jclass(nb_layer), "symbolInstance")
  match nb_layer.value("layers") {
    Some(_) => fail("定义点实例不应被物化 layers")
    None => ()
  }
  let outer_layer = match sk_test_json_layer(page, "OUTER_A") {
    Some(j) => j
    None => fail("补丁后缺少 OUTER_A")
  }
  assert_eq(sk_jclass(outer_layer), "symbolInstance")
  assert_eq(sk_jstr(outer_layer, "symbolID"), "A")
}

///|
test "sketch: override 作用域不污染兄弟层（group + text）" {
  // master 直接子层顺序 [group, text]：group 递归不得清空共享 override map，
  // 否则后续 text 兄弟的 override 丢失。
  let inner = sk_test_symbol_text(
    "INNER",
    "Inner Text",
    0.0,
    0.0,
    50.0,
    20.0,
    12.0,
    "Inner",
  )
  let group = sk_test_group_layer(
    "GRP",
    "Inner Group",
    0.0,
    0.0,
    100.0,
    20.0,
    "",
    [inner],
  )
  let label = sk_test_symbol_text(
    "TXT1",
    "Sibling Text",
    0.0,
    25.0,
    100.0,
    20.0,
    12.0,
    "Base",
  )
  let master = sk_test_symbol_master(
    "MO",
    "OVR",
    "Scope Master",
    0.0,
    0.0,
    100.0,
    50.0,
    "",
    [group, label],
  )
  let inst = sk_test_symbol_instance(
    "SCOPE_INST",
    "OVR",
    "Scope Instance",
    0.0,
    0.0,
    100.0,
    50.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("TXT1_stringValue", "After") +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive([master], [inst], true),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(imported.nodes, 4)
  assert_eq(imported.texts, 2)
  let screen = imported.project.artboards.get("sk_board_0").unwrap()
  assert_true(sk_find_text(screen.doc, "Inner"))
  assert_true(sk_find_text(screen.doc, "After"))
  assert_false(sk_find_text(screen.doc, "Base"))
}

///|
test "sketch: 展开实例删除全部子层后补丁 detach 为空 group" {
  let master = sk_test_symbol_master(
    "MDEL",
    "M_DEL",
    "Delete Master",
    0.0,
    0.0,
    100.0,
    50.0,
    "",
    [
      sk_test_symbol_text("DA", "A", 0.0, 0.0, 100.0, 25.0, 12.0, "A"),
      sk_test_symbol_text("DB", "B", 0.0, 25.0, 100.0, 25.0, 12.0, "B"),
    ],
  )
  let inst = sk_test_symbol_instance(
    "IDEL",
    "M_DEL",
    "Delete Instance",
    10.0,
    10.0,
    100.0,
    50.0,
    ",\"scale\":1,\"userInfo\":{\"plugin\":\"keep\"}",
  )
  let data = sk_test_symbol_archive([master], [inst], false)
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = match sk_find_node_by_name(doc, "Delete Instance") {
    Some(n) => n
    None => fail("缺少实例")
  }
  assert_true(node.component.has_prefix("symbol_instance"), msg=node.component)
  assert_eq(node.children.length(), 2)
  for cid in node.children.iter() {
    match imported.project.delete_node(artboard="sk_board_0", node_id=cid) {
      Ok(_) => ()
      Err(e) => fail("删除子层失败：" + e)
    }
  }
  let doc2 = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node2 = match sk_find_node_by_name(doc2, "Delete Instance") {
    Some(n) => n
    None => fail("删除后实例丢失")
  }
  assert_eq(node2.children.length(), 0)
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = match arch.json("pages/PAGE_SCREEN.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let layer = match sk_test_json_layer(page, "IDEL") {
    Some(j) => j
    None => fail("补丁后缺少实例")
  }
  let s = layer.stringify()
  assert_eq(sk_jclass(layer), "group")
  assert_eq(sk_jstr(layer, "symbolID"), "")
  assert_eq(sk_jarr(layer, "layers").length(), 0)
  // 顶层未知字段不能因 detach 丢失
  assert_true(s.contains("\"plugin\":\"keep\""), msg=s)
  // 再导入不能复活 master 内容
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let adoc = again.project.artboards.get("sk_board_0").unwrap().doc
  let ainst = match sk_find_node_by_name(adoc, "Delete Instance") {
    Some(n) => n
    None => fail("再导入缺少实例")
  }
  assert_eq(ainst.children.length(), 0)
}

///|
test "sketch: 符号 lossy 分支（scale/master/背景/layout/自带 layers）" {
  let ok_master = sk_test_symbol_master(
    "MOK",
    "M_OK",
    "Ok Master",
    0.0,
    0.0,
    100.0,
    50.0,
    "",
    [sk_test_symbol_text("OKT", "Ok Text", 0.0, 0.0, 100.0, 50.0, 12.0, "Ok")],
  )
  let bad_frame = sk_test_symbol_master(
    "MBAD",
    "M_BAD",
    "Bad Master",
    0.0,
    0.0,
    0.0,
    0.0,
    "",
    [sk_test_symbol_text("BADT", "Bad Text", 0.0, 0.0, 10.0, 10.0, 12.0, "Bad")],
  )
  let bg_master = sk_test_symbol_master(
    "MBG",
    "M_BG",
    "Bg Master",
    0.0,
    0.0,
    100.0,
    50.0,
    ",\"hasBackgroundColor\":true,\"includeBackgroundColorInInstance\":true",
    [sk_test_symbol_text("BGT", "Bg Text", 0.0, 0.0, 100.0, 50.0, 12.0, "Bg")],
  )
  let layout_master = sk_test_symbol_master(
    "MLAY",
    "M_LAY",
    "Layout Master",
    0.0,
    0.0,
    100.0,
    50.0,
    "",
    [
      sk_test_group_layer(
        "MLG",
        "Inner Group",
        0.0,
        0.0,
        100.0,
        50.0,
        ",\"groupLayout\":{\"_class\":\"MSImmutableFreeformGroupLayout\"}",
        [],
      ),
    ],
  )
  let def_bg_master = sk_test_symbol_master(
    "MDBG",
    "M_DBG",
    "Def Bg Master",
    0.0,
    0.0,
    50.0,
    50.0,
    ",\"hasBackgroundColor\":true",
    [],
  )
  let scale0 = sk_test_symbol_instance(
    "SCALE0",
    "M_OK",
    "Scale Zero",
    0.0,
    0.0,
    100.0,
    50.0,
    ",\"scale\":0",
  )
  let no_id = sk_test_symbol_instance(
    "NOID",
    "",
    "No Id",
    100.0,
    0.0,
    100.0,
    50.0,
    ",\"scale\":1",
  )
  let own_layers = sk_test_symbol_instance(
    "OWN",
    "M_OK",
    "Own Layers",
    200.0,
    0.0,
    100.0,
    50.0,
    ",\"scale\":1,\"layers\":[" +
    sk_test_rect_layer("OWNC", "Own Child", 0.0, 0.0, 10.0, 10.0) +
    "]",
  )
  let bad_inst = sk_test_symbol_instance(
    "BADINST",
    "M_BAD",
    "Bad Instance",
    0.0,
    100.0,
    10.0,
    10.0,
    ",\"scale\":1",
  )
  let bg_inst = sk_test_symbol_instance(
    "BGINST",
    "M_BG",
    "Bg Instance",
    100.0,
    100.0,
    100.0,
    50.0,
    ",\"scale\":1",
  )
  let lay_inst = sk_test_symbol_instance(
    "LAYINST",
    "M_LAY",
    "Layout Instance",
    200.0,
    100.0,
    100.0,
    50.0,
    ",\"scale\":1",
  )
  let data = sk_test_symbol_archive(
    [ok_master, bad_frame, bg_master, layout_master, def_bg_master],
    [scale0, no_id, own_layers, bad_inst, bg_inst, lay_inst],
    false,
  )
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  for key in [
    "sketch_symbol_scale_invalid: Scale Zero",
    "sketch_symbol_master_id_missing: No Id",
    "sketch_symbol_instance_layers_ignored: Own Layers",
    "sketch_symbol_master_invalid: Bad Instance",
    "sketch_symbol_background_unsupported: Bg Instance",
    "sketch_symbol_layout_static: Inner Group",
    "sketch_symbol_master_background_ignored: Def Bg Master",
  ].iter() {
    assert_true(sk_test_has_lossy(imported.lossy, key), msg=key)
  }
}

///|
test "sketch: 实例背景合成，克隆子层 flow 不复制" {
  let bg = sk_test_color(1.0, 0.0, 0.0)
  let child = "{\"_class\":\"rectangle\",\"do_objectID\":\"BGC\",\"name\":\"Child\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":50},\"flow\":{\"_class\":\"flowConnection\",\"destinationArtboardID\":\"ART1\",\"animationType\":0}}"
  let master = sk_test_symbol_master(
    "MBG2",
    "M_BG2",
    "Bg Master 2",
    0.0,
    0.0,
    100.0,
    50.0,
    ",\"hasBackgroundColor\":true,\"includeBackgroundColorInInstance\":true,\"backgroundColor\":" +
    bg,
    [child],
  )
  let inst = sk_test_symbol_instance(
    "IBG2",
    "M_BG2",
    "Bg Instance 2",
    0.0,
    0.0,
    100.0,
    50.0,
    ",\"scale\":1",
  )
  let data = sk_test_symbol_archive([master], [inst], false)
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_flow_skipped: Child"),
  )
  // 定义点自身的 flow 照旧导入（在 Symbols 板）；克隆子树不复制 flow
  assert_eq(imported.project.flows.length(), 1)
  for edge in imported.project.flows.iter() {
    assert_false(edge.trigger.contains("ibg2"), msg=edge.trigger)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = match sk_find_node_by_name(doc, "Bg Instance 2") {
    Some(n) => n
    None => fail("缺少实例")
  }
  assert_eq(node.children.length(), 2)
  let bg_node = match doc.nodes.get(node.children[0]) {
    Some(n) => n
    None => fail("缺少背景")
  }
  assert_eq(bg_node.name, "Bg Instance 2 Background")
  assert_eq(bg_node.style.fill, "#ff0000")
}

///|
test "sketch: 未编辑的展开实例补丁保留 symbolInstance" {
  let master = sk_test_symbol_master(
    "MKEEP",
    "M_KEEP",
    "Keep Master",
    0.0,
    0.0,
    100.0,
    50.0,
    "",
    [sk_test_symbol_text("KT", "Keep Text", 0.0, 0.0, 100.0, 50.0, 12.0, "Keep")],
  )
  let inst = sk_test_symbol_instance(
    "IKEEP",
    "M_KEEP",
    "Keep Instance",
    20.0,
    20.0,
    100.0,
    50.0,
    ",\"scale\":1",
  )
  let data = sk_test_symbol_archive([master], [inst], false)
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = match sk_find_node_by_name(doc, "Keep Instance") {
    Some(n) => n
    None => fail("缺少实例")
  }
  assert_true(node.component.has_prefix("symbol_instance"), msg=node.component)
  assert_eq(node.children.length(), 1)
  // 不编辑展开内容：补丁保留原 symbolInstance，不 detach
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_eq(patched.added, 0)
  assert_eq(patched.removed, 0)
  assert_false(sk_test_has_lossy(patched.lossy, "sketch_symbol_detached"))
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = match arch.json("pages/PAGE_SCREEN.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let layer = match sk_test_json_layer(page, "IKEEP") {
    Some(j) => j
    None => fail("补丁后缺少实例")
  }
  assert_eq(sk_jclass(layer), "symbolInstance")
  assert_eq(sk_jstr(layer, "symbolID"), "M_KEEP")
  // 编辑克隆文本后同一实例才 detach
  let text = match sk_find_text_node(doc, "Keep") {
    Some(n) => n
    None => fail("缺少克隆文本")
  }
  let _ = doc.update_node(text.id, fn(n) {
    { ..n, text: "Edited" }
  })
  let patched2 = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("二次补丁失败：" + e)
  }
  assert_true(sk_test_has_lossy(patched2.lossy, "sketch_symbol_detached"))
  let arch2 = match SketchArchive::open(patched2.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page2 = match arch2.json("pages/PAGE_SCREEN.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let layer2 = match sk_test_json_layer(page2, "IKEEP") {
    Some(j) => j
    None => fail("二次补丁后缺少实例")
  }
  assert_eq(sk_jclass(layer2), "group")
  assert_true(page2.stringify().contains("Edited"))
}

///|
test "sketch: override 非法名称与单实例限额上报" {
  let master = sk_test_symbol_master(
    "M_LIM",
    "LIM",
    "Limit Master",
    0.0,
    0.0,
    100.0,
    50.0,
    "",
    [sk_test_symbol_text("LT", "Limit Text", 0.0, 0.0, 100.0, 50.0, 12.0, "Base")],
  )
  let segs : Array[String] = []
  let mut i = 0
  while i < 33 {
    segs.push("S" + i.to_string())
    i = i + 1
  }
  let long_path = segs.join("/") + "_stringValue"
  let bad_names : Array[String] = [
    "",
    "NoUnderscore",
    "bad path/LT_stringValue",
    "A//B_stringValue",
    long_path,
  ]
  let bad_items : Array[String] = []
  for key in bad_names.iter() {
    bad_items.push(sk_test_symbol_override(key, "x"))
  }
  let many : Array[String] = []
  let mut j = 0
  while j < 1025 {
    many.push(sk_test_symbol_override("LT_stringValue", "v" + j.to_string()))
    j = j + 1
  }
  let i1 = sk_test_symbol_instance(
    "L_BAD",
    "LIM",
    "Bad Names",
    0.0,
    0.0,
    100.0,
    50.0,
    ",\"scale\":1,\"overrideValues\":[" + bad_items.join(",") + "]",
  )
  let i2 = sk_test_symbol_instance(
    "L_MANY",
    "LIM",
    "Many Items",
    0.0,
    60.0,
    100.0,
    50.0,
    ",\"scale\":1,\"overrideValues\":[" + many.join(",") + "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive([master], [i1, i2], true),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(
    sk_test_count_lossy(imported.lossy, "sketch_symbol_override_name_invalid"),
    5,
    msg=imported.lossy.join(" | "),
  )
  assert_eq(
    sk_test_count_lossy(imported.lossy, "sketch_symbol_override_limit_exceeded"),
    1,
  )
}

///|
test "sketch: master override 索引节点上限上报" {
  let sb = StringBuilder()
  sb.write_string("{\"layers\":[")
  let mut i = 0
  while i < 20001 {
    if i > 0 {
      sb.write_string(",")
    }
    sb.write_string(
      "{\"_class\":\"rectangle\",\"do_objectID\":\"N" +
      i.to_string() +
      "\",\"name\":\"n\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":1,\"height\":1}}",
    )
    i = i + 1
  }
  sb.write_string("]}")
  let master = @json.parse(sb.to_string()) catch {
    _ => fail("索引限额 fixture JSON 非法")
  }
  let lossy : Array[String] = []
  let _ = sk_override_index_master(master, lossy, "Index Limit")
  assert_eq(
    sk_test_count_lossy(lossy, "sketch_symbol_override_limit_exceeded"),
    1,
    msg=lossy.join(" | "),
  )
}

///|
test "sketch: 展开实例子层 layout/flow 编辑触发 detach" {
  let sub = sk_test_group_layer(
    "SGRP",
    "Sub",
    0.0,
    0.0,
    100.0,
    40.0,
    "",
    [sk_test_symbol_text("ST", "Sub Text", 0.0, 0.0, 100.0, 40.0, 12.0, "Sub")],
  )
  let master = sk_test_symbol_master(
    "M_SIG",
    "SIG",
    "Sig Master",
    0.0,
    0.0,
    100.0,
    40.0,
    "",
    [sub],
  )
  let inst = sk_test_symbol_instance(
    "ISIG",
    "SIG",
    "Sig Instance",
    0.0,
    0.0,
    100.0,
    40.0,
    ",\"scale\":1",
  )
  let data = sk_test_symbol_archive([master], [inst], true)
  // layout 编辑（未改文本/几何表面字段）也必须改变签名。
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let g = match sk_find_node_by_name(doc, "Sub") {
    Some(n) => n
    None => fail("缺少 Sub")
  }
  let _ = doc.update_node(g.id, fn(n) {
    {
      ..n,
      layout: Some({
        dir: Horizontal,
        gap: 0.0,
        justify: Start,
        padding: { top: 0.0, right: 0.0, bottom: 0.0, left: 0.0 },
      }),
    }
  })
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_true(sk_test_has_lossy(patched.lossy, "sketch_symbol_detached"))
  // flow 编辑同样必须改变签名（flow 不在 write_node_json 投影里）。
  let imported2 = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("二次导入失败：" + e)
  }
  let doc2 = imported2.project.artboards.get("sk_board_0").unwrap().doc
  let g2 = match sk_find_node_by_name(doc2, "Sub") {
    Some(n) => n
    None => fail("二次导入缺少 Sub")
  }
  imported2.project.flows.push({
    from: "sk_board_0",
    to: "sk_board_0",
    trigger: "tap:" + g2.id,
    transition: "push",
  })
  let patched2 = match sketch_patch_export(data, imported2.project) {
    Ok(r) => r
    Err(e) => fail("flow 补丁失败：" + e)
  }
  assert_true(sk_test_has_lossy(patched2.lossy, "sketch_symbol_detached"))
  let arch2 = match SketchArchive::open(patched2.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page2 = match arch2.json("pages/PAGE_SCREEN.json") {
    Ok(j) => j.stringify()
    Err(e) => fail(e)
  }
  assert_true(page2.contains("\"destinationArtboardID\":\"ART1\""), msg=page2)
}

// ---------------------------------------------------------------------------
// 0.2.1 修复回归：override 字段优先级 / 共享样式 / 补丁保真
// ---------------------------------------------------------------------------

///|
fn sk_test_text_colored(
  id : String,
  name : String,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  size : Double,
  s : String,
  hex : String,
  alpha~ : Double = 1.0,
  extra~ : String = "",
) -> String {
  let (r, g, b) = match sk_hex_rgb(hex) {
    Some(v) => v
    None => abort("bad hex: " + hex)
  }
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
  ",\"attributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter\",\"size\":" +
  size.to_string() +
  "}},\"MSAttributedStringColorAttribute\":" +
  sk_test_color_alpha(
    r.to_double() / 255.0,
    g.to_double() / 255.0,
    b.to_double() / 255.0,
    alpha,
  ) +
  "}}]}" +
  extra +
  "}"
}

///|
fn sk_test_gradient_fill_json(enabled : Bool) -> String {
  "{\"isEnabled\":" +
  (if enabled { "true" } else { "false" }) +
  ",\"fillType\":1,\"gradient\":{\"_class\":\"gradient\",\"stops\":[]}}"
}

///|
fn sk_test_border_nocolor_json(thickness : Double) -> String {
  "{\"isEnabled\":true,\"fillType\":1,\"thickness\":" +
  thickness.to_string() +
  ",\"gradient\":{\"_class\":\"gradient\",\"stops\":[]}}"
}

///|
/// 两页各含同 do_objectID 的文本：补丁必须按板独立分配 id。
fn sk_test_two_board_dup_archive() -> Bytes {
  let text = "{\"_class\":\"text\",\"do_objectID\":\"DUP\",\"name\":\"Dup\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":20},\"userInfo\":{\"plugin\":1},\"attributedString\":{\"_class\":\"attributedString\",\"string\":\"Dup\",\"attributes\":[{\"_class\":\"stringAttribute\",\"location\":0,\"length\":3,\"attributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter\",\"size\":12}}}}]}}"
  let art1 = "{\"_class\":\"artboard\",\"do_objectID\":\"ART1\",\"name\":\"Board One\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":390,\"height\":844},\"layers\":[" +
    text +
    "]}"
  let art2 = "{\"_class\":\"artboard\",\"do_objectID\":\"ART2\",\"name\":\"Board Two\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":390,\"height\":844},\"layers\":[" +
    text +
    "]}"
  let page1 = "{\"_class\":\"page\",\"do_objectID\":\"PAGE1\",\"name\":\"P1\",\"layers\":[" +
    art1 +
    "]}"
  let page2 = "{\"_class\":\"page\",\"do_objectID\":\"PAGE2\",\"name\":\"P2\",\"layers\":[" +
    art2 +
    "]}"
  let document = "{\"_class\":\"document\",\"pages\":[{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImmutablePage\",\"_ref\":\"pages/PAGE1\"},{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImmutablePage\",\"_ref\":\"pages/PAGE2\"}]}"
  let entries : Array[(String, Bytes)] = [
    ("document.json", @utf8.encode(document)),
    ("meta.json", @utf8.encode("{\"version\":123,\"compatibilityVersion\":99}")),
    ("user.json", @utf8.encode("{}")),
    ("pages/PAGE1.json", @utf8.encode(page1)),
    ("pages/PAGE2.json", @utf8.encode(page2)),
  ]
  match sketch_archive_write(entries) {
    Ok(b) => b
    Err(e) => abort("合成双板 sketch 失败：" + e)
  }
}

///|
/// 全 symbols-only 归档（无 artboard）。`pages_empty` 时 document.pages 为
/// 空数组，导入走 pages/*.json 回退扫描。
fn sk_test_symbols_only_archive(pages_empty : Bool) -> Bytes {
  let m1 = sk_test_symbol_master(
    "SM1",
    "S1",
    "Master One",
    0.0,
    0.0,
    100.0,
    20.0,
    "",
    [sk_test_symbol_text("MT1", "M Text One", 0.0, 0.0, 100.0, 20.0, 12.0, "One")],
  )
  let m2 = sk_test_symbol_master(
    "SM2",
    "S2",
    "Master Two",
    0.0,
    0.0,
    100.0,
    20.0,
    "",
    [sk_test_symbol_text("MT2", "M Text Two", 0.0, 0.0, 100.0, 20.0, 12.0, "Two")],
  )
  let page1 = "{\"_class\":\"page\",\"do_objectID\":\"PAGE_SYM1\",\"name\":\"Symbols One\",\"layers\":[" +
    m1 +
    "]}"
  let page2 = "{\"_class\":\"page\",\"do_objectID\":\"PAGE_SYM2\",\"name\":\"Symbols Two\",\"layers\":[" +
    m2 +
    "]}"
  let pages = if pages_empty {
    "[]"
  } else {
    "[{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImmutablePage\",\"_ref\":\"pages/PAGE_SYM1\"},{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImmutablePage\",\"_ref\":\"pages/PAGE_SYM2\"}]"
  }
  let document = "{\"_class\":\"document\",\"pages\":" + pages + "}"
  let entries : Array[(String, Bytes)] = [
    ("document.json", @utf8.encode(document)),
    ("meta.json", @utf8.encode("{\"version\":123,\"compatibilityVersion\":99}")),
    ("user.json", @utf8.encode("{}")),
    ("pages/PAGE_SYM1.json", @utf8.encode(page1)),
    ("pages/PAGE_SYM2.json", @utf8.encode(page2)),
  ]
  match sketch_archive_write(entries) {
    Ok(b) => b
    Err(e) => abort("合成 symbols-only sketch 失败：" + e)
  }
}

///|
/// 多 run 文本（run0 0..2 / run1 2..5），style.textStyle 保留旧颜色。
fn sk_test_multi_run_text() -> String {
  let run0 = "{\"_class\":\"stringAttribute\",\"location\":0,\"length\":2,\"attributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter\",\"size\":12}},\"MSAttributedStringColorAttribute\":" +
    sk_test_color(0.1, 0.1, 0.1) +
    "}}"
  let run1 = "{\"_class\":\"stringAttribute\",\"location\":2,\"length\":3,\"attributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter\",\"size\":12}},\"MSAttributedStringColorAttribute\":" +
    sk_test_color(0.1, 0.1, 0.1) +
    "}}"
  "{\"_class\":\"text\",\"do_objectID\":\"RUNS\",\"name\":\"Runs Text\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":40},\"style\":{\"textStyle\":{\"_class\":\"textStyle\",\"encodedAttributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter\",\"size\":12}},\"MSAttributedStringColorAttribute\":" +
  sk_test_color(0.1, 0.1, 0.1) +
  "}}},\"attributedString\":{\"_class\":\"attributedString\",\"string\":\"Hello\",\"attributes\":[" +
  run0 +
  "," +
  run1 +
  "]}}"
}

///|
test "sketch: 跨帧异名颜色 override 外层优先" {
  let blue = sk_test_color(0.0, 0.0, 1.0)
  let red = sk_test_color(1.0, 0.0, 0.0)
  let btxt = sk_test_symbol_text(
    "BTXT",
    "Base Text",
    0.0,
    0.0,
    100.0,
    20.0,
    12.0,
    "InnerBase",
  )
  let bmaster = sk_test_symbol_master(
    "MB_CROSS",
    "B_CROSS",
    "Cross B",
    0.0,
    0.0,
    100.0,
    20.0,
    "",
    [btxt],
  )
  let nested = sk_test_symbol_instance(
    "N_CROSS",
    "B_CROSS",
    "Nested Cross",
    0.0,
    0.0,
    100.0,
    20.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override_json("BTXT_fillColor", blue) +
    "]",
  )
  let atext = sk_test_symbol_text(
    "ATXT",
    "A Text",
    0.0,
    20.0,
    100.0,
    20.0,
    12.0,
    "A",
  )
  let amaster = sk_test_symbol_master(
    "MA_CROSS",
    "A_CROSS",
    "Cross A",
    0.0,
    0.0,
    100.0,
    40.0,
    "",
    [nested, atext],
  )
  let outer = sk_test_symbol_instance(
    "OUTER_CROSS",
    "A_CROSS",
    "Outer Cross",
    0.0,
    0.0,
    100.0,
    40.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override_json("N_CROSS/BTXT_textColor", red) +
    "]",
  )
  let omaster = sk_test_symbol_master(
    "MS_ORDER",
    "S_ORDER",
    "Order",
    0.0,
    0.0,
    100.0,
    20.0,
    "",
    [
      sk_test_symbol_text(
        "OTXT",
        "Order Text",
        0.0,
        0.0,
        100.0,
        20.0,
        12.0,
        "Order",
      ),
    ],
  )
  let i1 = sk_test_symbol_instance(
    "O1",
    "S_ORDER",
    "Order 1",
    0.0,
    200.0,
    100.0,
    20.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override_json("OTXT_fillColor", blue) +
    "," +
    sk_test_symbol_override_json("OTXT_color:fill-0", red) +
    "]",
  )
  let i2 = sk_test_symbol_instance(
    "O2",
    "S_ORDER",
    "Order 2",
    0.0,
    240.0,
    100.0,
    20.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override_json("OTXT_color:fill-0", red) +
    "," +
    sk_test_symbol_override_json("OTXT_fillColor", blue) +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive(
      [amaster, bmaster, omaster],
      [outer, i1, i2],
      true,
    ),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let inner = match sk_find_text_node(doc, "InnerBase") {
    Some(n) => n
    None => fail("缺少嵌套文本")
  }
  assert_eq(inner.style.text_color, "#ff0000")
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_duplicate"),
  )
  let mut has_detail = false
  for l in imported.lossy.iter() {
    if l.contains("higher-priority override") {
      has_detail = true
    }
  }
  assert_true(has_detail, msg="duplicate 应标明 higher-priority")
  // 同帧不同属性落到同一目标字段：后写覆盖（两个方向都成立）。
  let mut red_orders = 0
  let mut blue_orders = 0
  for id in doc.nodes.keys() {
    match doc.nodes.get(id) {
      Some(n) =>
        if n.name == "Order Text" {
          if n.style.text_color == "#ff0000" {
            red_orders = red_orders + 1
          } else if n.style.text_color == "#0000ff" {
            blue_orders = blue_orders + 1
          }
        }
      None => ()
    }
  }
  assert_eq(red_orders, 1)
  assert_eq(blue_orders, 1)
}

///|
test "sketch: Text 空 fills 不占用 text_color 槽" {
  let red = sk_test_color(1.0, 0.0, 0.0)
  let empty_style = "{\"do_objectID\":\"LS_EMPTY\",\"name\":\"Empty\",\"value\":{\"_class\":\"style\",\"fills\":[],\"borders\":[],\"shadows\":[]}}"
  let document_extra = ",\"layerStyles\":{\"_class\":\"sharedStyleContainer\",\"objects\":[" +
    empty_style +
    "]}"
  let master = sk_test_symbol_master(
    "M_EMPTY",
    "EMPTY",
    "Empty Fill Master",
    0.0,
    0.0,
    100.0,
    40.0,
    "",
    [
      sk_test_symbol_text(
        "ETXT",
        "Empty Text",
        0.0,
        0.0,
        100.0,
        20.0,
        12.0,
        "Empty",
        color="#123456",
      ),
      sk_test_symbol_text(
        "FTXT",
        "Fill First Text",
        0.0,
        20.0,
        100.0,
        20.0,
        12.0,
        "FillFirst",
        color="#123456",
      ),
    ],
  )
  let i1 = sk_test_symbol_instance(
    "IE1",
    "EMPTY",
    "Empty 1",
    0.0,
    0.0,
    100.0,
    40.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("ETXT_layerStyle", "LS_EMPTY") +
    "," +
    sk_test_symbol_override_json("ETXT_textColor", red) +
    "]",
  )
  let i2 = sk_test_symbol_instance(
    "IE2",
    "EMPTY",
    "Empty 2",
    0.0,
    60.0,
    100.0,
    40.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override_json("FTXT_textColor", red) +
    "," +
    sk_test_symbol_override("FTXT_layerStyle", "LS_EMPTY") +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive(
      [master],
      [i1, i2],
      true,
      document_extra=document_extra,
    ),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let mut colored = 0
  for id in doc.nodes.keys() {
    match doc.nodes.get(id) {
      Some(n) =>
        if (n.name == "Empty Text" || n.name == "Fill First Text") &&
          n.style.text_color == "#ff0000" {
          colored = colored + 1
        }
      None => ()
    }
  }
  assert_eq(colored, 2)
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_unsupported"),
  )
}

///|
test "sketch: oid 含斜杠不产生 canonical path 别名" {
  let nested_text = sk_test_symbol_text(
    "B",
    "Nested",
    0.0,
    0.0,
    100.0,
    20.0,
    12.0,
    "NestedBase",
  )
  let group = sk_test_group_layer(
    "A",
    "Group A",
    0.0,
    0.0,
    100.0,
    20.0,
    "",
    [nested_text],
  )
  let direct = sk_test_symbol_text(
    "A/B",
    "Direct",
    0.0,
    20.0,
    100.0,
    20.0,
    12.0,
    "DirectBase",
  )
  let master = sk_test_symbol_master(
    "M_SLASH",
    "SLASH",
    "Slash Master",
    0.0,
    0.0,
    100.0,
    40.0,
    "",
    [group, direct],
  )
  let inst = sk_test_symbol_instance(
    "I_SLASH",
    "SLASH",
    "Slash Instance",
    0.0,
    0.0,
    100.0,
    40.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("B_stringValue", "HIT") +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive([master], [inst], true),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  assert_true(sk_find_text(doc, "HIT"))
  assert_true(sk_find_text(doc, "DirectBase"))
  assert_false(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_unresolved"),
  )
}

///|
test "sketch: shared layer style 空 fills/borders 清空主层" {
  let red = sk_test_color(1.0, 0.0, 0.0)
  let blue = sk_test_color(0.0, 0.0, 1.0)
  let green = sk_test_color(0.0, 0.8, 0.0)
  let rect_style = ",\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    red +
    "}],\"borders\":[{\"isEnabled\":true,\"thickness\":2,\"color\":" +
    blue +
    "}]}"
  let ls_green = "{\"do_objectID\":\"LS_GREEN\",\"name\":\"Green\",\"value\":{\"_class\":\"style\",\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    green +
    "}],\"borders\":[],\"shadows\":[]}}"
  let ls_blue = "{\"do_objectID\":\"LS_BLUE\",\"name\":\"Blue\",\"value\":{\"_class\":\"style\",\"fills\":[],\"borders\":[{\"isEnabled\":true,\"thickness\":3,\"color\":" +
    blue +
    "}],\"shadows\":[]}}"
  let document_extra = ",\"layerStyles\":{\"_class\":\"sharedStyleContainer\",\"objects\":[" +
    ls_green +
    "," +
    ls_blue +
    "]}"
  let master = sk_test_symbol_master(
    "M_SHELL",
    "SHELL",
    "Shared Clear Master",
    0.0,
    0.0,
    120.0,
    60.0,
    "",
    [
      sk_test_rect_layer("R1", "R1", 0.0, 0.0, 100.0, 20.0, extra=rect_style),
      sk_test_rect_layer("R2", "R2", 0.0, 30.0, 100.0, 20.0, extra=rect_style),
    ],
  )
  let inst = sk_test_symbol_instance(
    "I_SHELL",
    "SHELL",
    "Shared Clear Instance",
    0.0,
    0.0,
    120.0,
    60.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("R1_layerStyle", "LS_GREEN") +
    "," +
    sk_test_symbol_override("R2_layerStyle", "LS_BLUE") +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive(
      [master],
      [inst],
      true,
      document_extra=document_extra,
    ),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let r1 = match sk_find_node_by_name(doc, "R1") {
    Some(n) => n
    None => fail("缺少 R1")
  }
  assert_eq(r1.style.fill, "#00cc00")
  assert_eq(r1.style.stroke, "none")
  assert_eq(r1.style.stroke_width, 0.0)
  let r2 = match sk_find_node_by_name(doc, "R2") {
    Some(n) => n
    None => fail("缺少 R2")
  }
  assert_eq(r2.style.fill, "none")
  assert_eq(r2.style.stroke, "#0000ff")
  assert_eq(r2.style.stroke_width, 3.0)
}

///|
test "sketch: shared layer style 空 fills 对 Text 不清空文字色" {
  let empty_style = "{\"do_objectID\":\"LS_TXT_EMPTY\",\"name\":\"Empty\",\"value\":{\"_class\":\"style\",\"fills\":[],\"borders\":[],\"shadows\":[]}}"
  let document_extra = ",\"layerStyles\":{\"_class\":\"sharedStyleContainer\",\"objects\":[" +
    empty_style +
    "]}"
  let master = sk_test_symbol_master(
    "M_LSE",
    "LSE",
    "Layer Empty Text",
    0.0,
    0.0,
    100.0,
    20.0,
    "",
    [
      sk_test_symbol_text(
        "T_LSE",
        "Layer Empty Text Node",
        0.0,
        0.0,
        100.0,
        20.0,
        12.0,
        "LayerEmpty",
      ),
    ],
  )
  let inst = sk_test_symbol_instance(
    "I_LSE",
    "LSE",
    "Layer Empty Instance",
    0.0,
    0.0,
    100.0,
    20.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("T_LSE_layerStyle", "LS_TXT_EMPTY") +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive(
      [master],
      [inst],
      true,
      document_extra=document_extra,
    ),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "Layer Empty Text Node") {
    Some(v) => v
    None => fail("缺少文本")
  }
  assert_eq(n.style.text_color, "#111111")
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_unsupported"),
  )
  let svg = match imported.project.export_svg(artboard="sk_board_0") {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_true(svg.contains("fill=\"#111111\""), msg=svg)
  let react = imported.project.export_react()
  assert_false(react.contains("color:'none'"))
}

///|
test "sketch: shared layer style fill alpha 保留在 paint 栈" {
  let green = sk_test_color_alpha(0.0, 0.8, 0.0, 0.5)
  let style = "{\"do_objectID\":\"LS_A50\",\"name\":\"Alpha\",\"value\":{\"_class\":\"style\",\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    green +
    "}],\"borders\":[],\"shadows\":[]}}"
  let document_extra = ",\"layerStyles\":{\"_class\":\"sharedStyleContainer\",\"objects\":[" +
    style +
    "]}"
  let master = sk_test_symbol_master(
    "M_A50",
    "A50",
    "Alpha Master",
    0.0,
    0.0,
    100.0,
    20.0,
    "",
    [sk_test_rect_layer("RA50", "RA50", 0.0, 0.0, 100.0, 20.0)],
  )
  let inst = sk_test_symbol_instance(
    "I_A50",
    "A50",
    "Alpha Instance",
    0.0,
    0.0,
    100.0,
    20.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("RA50_layerStyle", "LS_A50") +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive(
      [master],
      [inst],
      true,
      document_extra=document_extra,
    ),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "RA50") {
    Some(v) => v
    None => fail("缺少 RA50")
  }
  assert_eq(n.style.opacity, 1.0)
  assert_true(n.style.fill.contains("*0.5"), msg=n.style.fill)
  assert_false(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_partial"),
  )
}

///|
test "sketch: shared layer style fill alpha + 边框完整映射" {
  let green = sk_test_color_alpha(0.0, 0.8, 0.0, 0.5)
  let blue = sk_test_color(0.0, 0.0, 1.0)
  let style = "{\"do_objectID\":\"LS_AB\",\"name\":\"AlphaBorder\",\"value\":{\"_class\":\"style\",\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    green +
    "}],\"borders\":[{\"isEnabled\":true,\"thickness\":2,\"color\":" +
    blue +
    "}],\"shadows\":[]}}"
  let document_extra = ",\"layerStyles\":{\"_class\":\"sharedStyleContainer\",\"objects\":[" +
    style +
    "]}"
  let master = sk_test_symbol_master(
    "M_AB",
    "AB",
    "Alpha Border Master",
    0.0,
    0.0,
    100.0,
    20.0,
    "",
    [sk_test_rect_layer("RAB", "RAB", 0.0, 0.0, 100.0, 20.0)],
  )
  let inst = sk_test_symbol_instance(
    "I_AB",
    "AB",
    "Alpha Border Instance",
    0.0,
    0.0,
    100.0,
    20.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("RAB_layerStyle", "LS_AB") +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive(
      [master],
      [inst],
      true,
      document_extra=document_extra,
    ),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "RAB") {
    Some(v) => v
    None => fail("缺少 RAB")
  }
  assert_eq(n.style.opacity, 1.0)
  assert_true(n.style.fill.contains("*0.5"), msg=n.style.fill)
  assert_eq(n.style.stroke, "#0000ff")
  assert_false(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_partial"),
  )
}

///|
test "sketch: shared text style 行高记 partial，per-fill blend 进 paint 栈" {
  let green = sk_test_color(0.0, 0.8, 0.0)
  let ts = "{\"do_objectID\":\"TS_LH\",\"name\":\"LineHeight\",\"value\":{\"textStyle\":{\"encodedAttributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter\",\"size\":20}},\"paragraphStyle\":{\"_class\":\"paragraphStyle\",\"alignment\":0,\"maximumLineHeight\":40,\"minimumLineHeight\":40}}}}}"
  let ls = "{\"do_objectID\":\"LS_BLEND\",\"name\":\"Blend\",\"value\":{\"_class\":\"style\",\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    green +
    ",\"contextSettings\":{\"_class\":\"graphicsContextSettings\",\"blendMode\":3,\"opacity\":1}}],\"borders\":[],\"shadows\":[]}}"
  let document_extra = ",\"layerTextStyles\":{\"_class\":\"sharedTextStyleContainer\",\"objects\":[" +
    ts +
    "]},\"layerStyles\":{\"_class\":\"sharedStyleContainer\",\"objects\":[" +
    ls +
    "]}"
  let master = sk_test_symbol_master(
    "M_PART",
    "PART",
    "Partial Master",
    0.0,
    0.0,
    100.0,
    40.0,
    "",
    [
      sk_test_symbol_text(
        "TPART",
        "Partial Text",
        0.0,
        0.0,
        100.0,
        20.0,
        12.0,
        "Partial",
      ),
      sk_test_rect_layer("RPART", "RPART", 0.0, 20.0, 100.0, 20.0),
    ],
  )
  let inst = sk_test_symbol_instance(
    "I_PART",
    "PART",
    "Partial Instance",
    0.0,
    0.0,
    100.0,
    40.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override("TPART_textStyle", "TS_LH") +
    "," +
    sk_test_symbol_override("RPART_layerStyle", "LS_BLEND") +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive(
      [master],
      [inst],
      true,
      document_extra=document_extra,
    ),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let t = match sk_find_node_by_name(doc, "Partial Text") {
    Some(v) => v
    None => fail("缺少 Partial Text")
  }
  assert_eq(t.style.font_size, 20.0)
  let r = match sk_find_node_by_name(doc, "RPART") {
    Some(v) => v
    None => fail("缺少 RPART")
  }
  assert_true(r.style.fill.contains("#00cc00"), msg=r.style.fill)
  assert_true(r.style.fill.contains("~color-burn"), msg=r.style.fill)
  assert_true(
    sk_test_count_lossy(
      imported.lossy,
      "sketch_symbol_override_partial",
    ) >= 1,
  )
}

///|
test "sketch: bitmap 填充/描边 override unsupported 且 opacity 生效" {
  let red = sk_test_color(1.0, 0.0, 0.0)
  let green = sk_test_color(0.0, 0.8, 0.0)
  let blue = sk_test_color(0.0, 0.0, 1.0)
  let bmp = "{\"_class\":\"bitmap\",\"do_objectID\":\"BMP\",\"name\":\"Bmp\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":64,\"height\":64},\"image\":{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImageData\",\"_ref\":\"images/old.png\"}}"
  let ls = "{\"do_objectID\":\"LS_BMP\",\"name\":\"Bmp Style\",\"value\":{\"_class\":\"style\",\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    green +
    "}],\"borders\":[{\"isEnabled\":true,\"thickness\":2,\"color\":" +
    blue +
    "}],\"shadows\":[],\"contextSettings\":{\"_class\":\"graphicsContextSettings\",\"blendMode\":0,\"opacity\":0.5}}}"
  let document_extra = ",\"layerStyles\":{\"_class\":\"sharedStyleContainer\",\"objects\":[" +
    ls +
    "]}"
  let master = sk_test_symbol_master(
    "M_BMP",
    "BMP_SYM",
    "Bitmap Master",
    0.0,
    0.0,
    64.0,
    64.0,
    "",
    [bmp],
  )
  let inst = sk_test_symbol_instance(
    "I_BMP",
    "BMP_SYM",
    "Bitmap Instance",
    0.0,
    0.0,
    64.0,
    64.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override_json("BMP_fillColor", red) +
    "," +
    sk_test_symbol_override_json("BMP_color:fill-0", green) +
    "," +
    sk_test_symbol_override_json("BMP_color:border-0", blue) +
    "," +
    sk_test_symbol_override("BMP_layerStyle", "LS_BMP") +
    "]",
  )
  let png = sk_test_data_url_bytes(sk_test_png_data_url)
  let imported = match sketch_import(
    sk_test_symbol_archive(
      [master],
      [inst],
      true,
      document_extra=document_extra,
      extra_entries=[("images/old.png", png)],
    ),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "Bmp") {
    Some(v) => v
    None => fail("缺少 Bmp")
  }
  assert_eq(n.style.fill, "none")
  assert_eq(n.style.stroke, "none")
  assert_eq(n.style.opacity, 0.5)
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_unsupported"),
  )
  let svg = match imported.project.export_svg(artboard="sk_board_0") {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_true(svg.contains("opacity=\"0.5\""), msg=svg)
  let react = imported.project.export_react()
  assert_true(react.contains("opacity:0.5"), msg=react)
}

///|
test "sketch: 半透明基色被不透明 override 清除 alpha" {
  let opaque_red = sk_test_color(1.0, 0.0, 0.0)
  let half_red = sk_test_color_alpha(1.0, 0.0, 0.0, 0.5)
  let half_green = sk_test_color_alpha(0.0, 0.8, 0.0, 0.5)
  let opaque_green = sk_test_color(0.0, 0.8, 0.0)
  let rect_style = ",\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    half_green +
    "}]}"
  let master = sk_test_symbol_master(
    "M_ALPHA",
    "ALPHA",
    "Alpha Base Master",
    0.0,
    0.0,
    120.0,
    80.0,
    "",
    [
      sk_test_text_colored(
        "TA",
        "Alpha Text A",
        0.0,
        0.0,
        100.0,
        20.0,
        12.0,
        "AlphaA",
        "#808080",
        alpha=0.5,
      ),
      sk_test_rect_layer("RA", "RA", 0.0, 20.0, 100.0, 20.0, extra=rect_style),
      sk_test_text_colored(
        "TB",
        "Alpha Text B",
        0.0,
        40.0,
        100.0,
        20.0,
        12.0,
        "AlphaB",
        "#111111",
      ),
    ],
  )
  let inst = sk_test_symbol_instance(
    "I_ALPHA",
    "ALPHA",
    "Alpha Base Instance",
    0.0,
    0.0,
    120.0,
    80.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override_json("TA_textColor", opaque_red) +
    "," +
    sk_test_symbol_override_json("RA_fillColor", opaque_green) +
    "," +
    sk_test_symbol_override_json("TB_textColor", half_red) +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive([master], [inst], true),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let ta = match sk_find_node_by_name(doc, "Alpha Text A") {
    Some(v) => v
    None => fail("缺少 Alpha Text A")
  }
  assert_eq(ta.style.text_color, "#ff0000")
  assert_eq(ta.style.opacity, 1.0)
  let ra = match sk_find_node_by_name(doc, "RA") {
    Some(v) => v
    None => fail("缺少 RA")
  }
  assert_eq(ra.style.fill, "#00cc00")
  assert_eq(ra.style.opacity, 1.0)
  let tb = match sk_find_node_by_name(doc, "Alpha Text B") {
    Some(v) => v
    None => fail("缺少 Alpha Text B")
  }
  assert_eq(tb.style.text_color, "#ff0000")
  assert_eq(tb.style.opacity, 0.5)
}

///|
test "sketch: 基色 alpha=0 与 ctx>1 的 override opacity 有界" {
  let opaque_red = sk_test_color(1.0, 0.0, 0.0)
  let opaque_green = sk_test_color(0.0, 0.8, 0.0)
  let half_green = sk_test_color_alpha(0.0, 0.8, 0.0, 0.5)
  let rect_style = ",\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    half_green +
    "}],\"contextSettings\":{\"_class\":\"graphicsContextSettings\",\"blendMode\":0,\"opacity\":2}}"
  let master = sk_test_symbol_master(
    "M_ZERO",
    "ZERO",
    "Zero Alpha Master",
    0.0,
    0.0,
    120.0,
    60.0,
    "",
    [
      sk_test_text_colored(
        "ZT",
        "Zero Text",
        0.0,
        0.0,
        100.0,
        20.0,
        12.0,
        "Zero",
        "#111111",
        alpha=0.0,
      ),
      sk_test_rect_layer("ZR", "ZR", 0.0, 20.0, 100.0, 20.0, extra=rect_style),
    ],
  )
  let inst = sk_test_symbol_instance(
    "I_ZERO",
    "ZERO",
    "Zero Alpha Instance",
    0.0,
    0.0,
    120.0,
    60.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override_json("ZT_textColor", opaque_red) +
    "," +
    sk_test_symbol_override_json("ZR_fillColor", opaque_green) +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive([master], [inst], true),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let zt = match sk_find_node_by_name(doc, "Zero Text") {
    Some(v) => v
    None => fail("缺少 Zero Text")
  }
  assert_eq(zt.style.text_color, "#ff0000")
  assert_eq(zt.style.opacity, 1.0)
  assert_false(zt.style.opacity.is_nan() || zt.style.opacity.is_inf())
  let zr = match sk_find_node_by_name(doc, "ZR") {
    Some(v) => v
    None => fail("缺少 ZR")
  }
  assert_eq(zr.style.fill, "#00cc00")
  assert_eq(zr.style.opacity, 1.0)
  assert_true(zr.style.opacity >= 0.0 && zr.style.opacity <= 1.0)
  let mut base_zero = false
  for l in imported.lossy.iter() {
    if l.contains("base alpha 0") {
      base_zero = true
    }
  }
  assert_true(base_zero)
}

///|
test "sketch: color:border-0 alpha≠1 记 partial" {
  let blue_half = sk_test_color_alpha(0.0, 0.0, 1.0, 0.5)
  let border = sk_test_color(0.2, 0.2, 0.8)
  let rect_style = ",\"style\":{\"borders\":[{\"isEnabled\":true,\"thickness\":2,\"color\":" +
    border +
    "}]}"
  let master = sk_test_symbol_master(
    "M_BA",
    "BA",
    "Border Alpha Master",
    0.0,
    0.0,
    100.0,
    20.0,
    "",
    [sk_test_rect_layer("RBA", "RBA", 0.0, 0.0, 100.0, 20.0, extra=rect_style)],
  )
  let inst = sk_test_symbol_instance(
    "I_BA",
    "BA",
    "Border Alpha Instance",
    0.0,
    0.0,
    100.0,
    20.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override_json("RBA_color:border-0", blue_half) +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive([master], [inst], true),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "RBA") {
    Some(v) => v
    None => fail("缺少 RBA")
  }
  assert_eq(n.style.stroke, "#0000ff")
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_symbol_override_partial"),
  )
}

///|
test "sketch: 补丁字体名 Oblique/ItalicMT 保真" {
  let layers = [
    sk_test_symbol_text(
      "FO1",
      "Helvetica Oblique",
      0.0,
      0.0,
      100.0,
      20.0,
      12.0,
      "One",
      font="Helvetica-Oblique",
    ),
    sk_test_symbol_text(
      "FO2",
      "Arial Bold",
      0.0,
      20.0,
      100.0,
      20.0,
      12.0,
      "Two",
      font="Arial-BoldMT",
    ),
    sk_test_symbol_text(
      "FO3",
      "Arial Italic",
      0.0,
      40.0,
      100.0,
      20.0,
      12.0,
      "Three",
      font="Arial-ItalicMT",
    ),
    sk_test_symbol_text(
      "FO4",
      "Inter Semi",
      0.0,
      60.0,
      100.0,
      20.0,
      12.0,
      "Four",
      font="Inter-SemiBoldItalic",
    ),
  ]
  let data = sk_test_archive_custom(layers.join(","), [])
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = sk_test_page_text(arch)
  assert_true(page.contains("\"name\":\"Helvetica-Oblique\""), msg=page)
  assert_true(page.contains("\"name\":\"Arial-BoldMT\""), msg=page)
  assert_true(page.contains("\"name\":\"Arial-ItalicMT\""), msg=page)
  assert_true(page.contains("\"name\":\"Inter-SemiBoldItalic\""), msg=page)
  assert_false(page.contains("Helvetica-Oblique-Italic"), msg=page)
  // 编辑斜体开关：Oblique 回常规、BoldMT 加斜体、ItalicMT 回常规、
  // SemiBoldItalic 去斜体。
  let h = match sk_find_node_by_name(doc, "Helvetica Oblique") {
    Some(v) => v
    None => fail("缺少 Helvetica Oblique")
  }
  let _ = doc.update_node(h.id, fn(n) {
    { ..n, style: { ..n.style, font_style: "normal" } }
  })
  let ab = match sk_find_node_by_name(doc, "Arial Bold") {
    Some(v) => v
    None => fail("缺少 Arial Bold")
  }
  let _ = doc.update_node(ab.id, fn(n) {
    { ..n, style: { ..n.style, font_style: "italic" } }
  })
  let ai = match sk_find_node_by_name(doc, "Arial Italic") {
    Some(v) => v
    None => fail("缺少 Arial Italic")
  }
  let _ = doc.update_node(ai.id, fn(n) {
    { ..n, style: { ..n.style, font_style: "normal" } }
  })
  let isn = match sk_find_node_by_name(doc, "Inter Semi") {
    Some(v) => v
    None => fail("缺少 Inter Semi")
  }
  let _ = doc.update_node(isn.id, fn(n) {
    { ..n, style: { ..n.style, font_style: "normal" } }
  })
  let patched2 = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("二次补丁失败：" + e)
  }
  let arch2 = match SketchArchive::open(patched2.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page2 = sk_test_page_text(arch2)
  assert_true(page2.contains("\"name\":\"Helvetica\""), msg=page2)
  assert_true(page2.contains("\"name\":\"Arial-BoldItalicMT\""), msg=page2)
  assert_true(page2.contains("\"name\":\"ArialMT\""), msg=page2)
  assert_true(page2.contains("\"name\":\"Inter-SemiBold\""), msg=page2)
  let again = match sketch_import(patched2.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let rdoc = again.project.artboards.get("sk_board_0").unwrap().doc
  let rh = match sk_find_node_by_name(rdoc, "Helvetica Oblique") {
    Some(v) => v
    None => fail("再导入缺少 Helvetica")
  }
  assert_eq(rh.style.font_style, "normal")
  let rab = match sk_find_node_by_name(rdoc, "Arial Bold") {
    Some(v) => v
    None => fail("再导入缺少 Arial Bold")
  }
  assert_eq(rab.style.font_style, "italic")
  let rai = match sk_find_node_by_name(rdoc, "Arial Italic") {
    Some(v) => v
    None => fail("再导入缺少 Arial Italic")
  }
  assert_eq(rai.style.font_style, "normal")
  let ris = match sk_find_node_by_name(rdoc, "Inter Semi") {
    Some(v) => v
    None => fail("再导入缺少 Inter Semi")
  }
  assert_eq(ris.style.font_style, "normal")
}

///|
test "sketch: 无 attributedString 文本补丁回写 text 与 textStyle" {
  let text = "{\"_class\":\"text\",\"do_objectID\":\"NOASTR\",\"name\":\"No Astr\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":24},\"text\":\"Before\",\"style\":{\"textStyle\":{\"_class\":\"textStyle\",\"encodedAttributes\":{\"MSAttributedStringFontAttribute\":{\"_class\":\"fontDescriptor\",\"attributes\":{\"name\":\"Inter\",\"size\":12}},\"MSAttributedStringColorAttribute\":" +
    sk_test_color(0.1, 0.1, 0.1) +
    ",\"paragraphStyle\":{\"_class\":\"paragraphStyle\",\"alignment\":0}}}}}"
  let data = sk_test_archive_custom(text, [])
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "No Astr") {
    Some(v) => v
    None => fail("缺少 No Astr")
  }
  let _ = doc.update_node(n.id, fn(v) {
    {
      ..v,
      text: "After",
      style: {
        ..v.style,
        font_size: 18.0,
        text_color: "#ff0000",
        text_align: "center",
      },
    }
  })
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = sk_test_page_text(arch)
  assert_true(page.contains("\"text\":\"After\""), msg=page)
  assert_true(page.contains("\"size\":18"), msg=page)
  assert_true(page.contains("\"alignment\":2"), msg=page)
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let rdoc = again.project.artboards.get("sk_board_0").unwrap().doc
  let rn = match sk_find_node_by_name(rdoc, "No Astr") {
    Some(v) => v
    None => fail("再导入缺少 No Astr")
  }
  assert_eq(rn.text, "After")
  assert_eq(rn.style.font_size, 18.0)
  assert_eq(rn.style.text_color, "#ff0000")
  assert_eq(rn.style.text_align, "center")
}

///|
test "sketch: 多 run 文本编辑塌缩并同步 textStyle" {
  let data = sk_test_archive_custom(sk_test_multi_run_text(), [])
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  // 无编辑补丁不塌缩多 run。
  let patched0 = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_false(sk_test_has_lossy(patched0.lossy, "sketch_text_runs"))
  let arch0 = match SketchArchive::open(patched0.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page0 = sk_test_page_text(arch0)
  assert_eq(sk_test_count(page0, "\"stringAttribute\""), 2, msg=page0)
  let pj0 = match arch0.json("pages/PAGE1.json") {
    Ok(j) => j
    Err(e) => fail("多 run 页面读取失败：" + e)
  }
  let l0 = match sk_test_json_layer(pj0, "RUNS") {
    Some(v) => v
    None => fail("补丁后缺少 Runs Text")
  }
  let astr0 = match sk_jobj(l0, "attributedString") {
    Some(v) => v
    None => fail("补丁后缺少 attributedString")
  }
  let attrs0 = sk_jarr(astr0, "attributes")
  assert_eq(attrs0.length(), 2)
  assert_eq(sk_jnum(attrs0[0], "location", fallback=-1.0), 0.0)
  assert_eq(sk_jnum(attrs0[0], "length", fallback=-1.0), 2.0)
  assert_eq(sk_jnum(attrs0[1], "location", fallback=-1.0), 2.0)
  assert_eq(sk_jnum(attrs0[1], "length", fallback=-1.0), 3.0)
  let n = match sk_find_node_by_name(doc, "Runs Text") {
    Some(v) => v
    None => fail("缺少 Runs Text")
  }
  let _ = doc.update_node(n.id, fn(v) {
    {
      ..v,
      text: "HelloWorld",
      style: { ..v.style, font_size: 18.0, text_color: "#ff0000" },
    }
  })
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_true(sk_test_has_lossy(patched.lossy, "sketch_text_runs"))
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = sk_test_page_text(arch)
  assert_eq(sk_test_count(page, "\"stringAttribute\""), 1, msg=page)
  assert_true(page.contains("\"length\":10"), msg=page)
  assert_true(page.contains("\"size\":18"), msg=page)
  assert_true(page.contains("\"red\":1"), msg=page)
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let rdoc = again.project.artboards.get("sk_board_0").unwrap().doc
  let rn = match sk_find_node_by_name(rdoc, "Runs Text") {
    Some(v) => v
    None => fail("再导入缺少 Runs Text")
  }
  assert_eq(rn.text, "HelloWorld")
  assert_eq(rn.style.font_size, 18.0)
  assert_eq(rn.style.text_color, "#ff0000")
}

///|
test "sketch: 渐变 stop alpha 保留在 paint 栈且不重复乘 opacity" {
  let grad = "{\"isEnabled\":true,\"fillType\":1,\"gradient\":{\"_class\":\"gradient\",\"stops\":[{\"_class\":\"gradientStop\",\"position\":0,\"color\":" +
    sk_test_color_alpha(1.0, 0.0, 0.0, 0.5) +
    "}]}}"
  let style = ",\"style\":{\"fills\":[" +
    grad +
    "],\"borders\":[],\"contextSettings\":{\"_class\":\"graphicsContextSettings\",\"blendMode\":0,\"opacity\":1}}"
  let data = sk_test_archive_custom(
    sk_test_rect_layer(
      "GRAD",
      "Gradient Alpha",
      0.0,
      0.0,
      100.0,
      20.0,
      extra=style,
    ),
    [],
  )
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "Gradient Alpha") {
    Some(v) => v
    None => fail("缺少 Gradient Alpha")
  }
  assert_eq(n.style.opacity, 1.0)
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = match arch.json("pages/PAGE1.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let layer = match sk_test_json_layer(page, "GRAD") {
    Some(j) => j
    None => fail("补丁后缺少 GRAD")
  }
  let st = match sk_jobj(layer, "style") {
    Some(v) => v
    None => fail("GRAD 缺少 style")
  }
  let ctx = match sk_jobj(st, "contextSettings") {
    Some(v) => v
    None => fail("GRAD 缺少 contextSettings")
  }
  assert_eq(sk_jnum(ctx, "opacity", fallback=-1.0), 1.0)
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let rdoc = again.project.artboards.get("sk_board_0").unwrap().doc
  let rn = match sk_find_node_by_name(rdoc, "Gradient Alpha") {
    Some(v) => v
    None => fail("再导入缺少 Gradient Alpha")
  }
  assert_eq(rn.style.opacity, 1.0)
}

///|
test "sketch: Text style.fills 只跟随 NodeStyle.fill" {
  let gray = sk_test_color(0.4667, 0.4667, 0.4667)
  let style = ",\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    gray +
    "}]}"
  let data = sk_test_archive_custom(
    sk_test_text_colored(
      "TFILL",
      "Text Fill",
      0.0,
      0.0,
      100.0,
      20.0,
      12.0,
      "Text",
      "#ff0000",
      extra=style,
    ),
    [],
  )
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "Text Fill") {
    Some(v) => v
    None => fail("缺少 Text Fill")
  }
  assert_eq(n.style.fill, "#777777")
  assert_eq(n.style.text_color, "#ff0000")
  let _ = doc.update_node(n.id, fn(v) {
    { ..v, style: { ..v.style, fill: "none" } }
  })
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = match arch.json("pages/PAGE1.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let layer = match sk_test_json_layer(page, "TFILL") {
    Some(j) => j
    None => fail("补丁后缺少 TFILL")
  }
  let st = match sk_jobj(layer, "style") {
    Some(v) => v
    None => fail("TFILL 缺少 style")
  }
  assert_eq(sk_jarr(st, "fills").length(), 0)
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let rdoc = again.project.artboards.get("sk_board_0").unwrap().doc
  let rn = match sk_find_node_by_name(rdoc, "Text Fill") {
    Some(v) => v
    None => fail("再导入缺少 Text Fill")
  }
  assert_eq(rn.style.fill, "none")
  assert_eq(rn.style.text_color, "#ff0000")
}

///|
test "sketch: 基色 alpha=0 保留 ctx<1 的透明度" {
  let opaque_red = sk_test_color(1.0, 0.0, 0.0)
  let opaque_green = sk_test_color(0.0, 0.8, 0.0)
  let zero_red = sk_test_color_alpha(1.0, 0.0, 0.0, 0.0)
  let rect_style = ",\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    zero_red +
    "}],\"contextSettings\":{\"_class\":\"graphicsContextSettings\",\"blendMode\":0,\"opacity\":0.5}}"
  let text_style = ",\"style\":{\"contextSettings\":{\"_class\":\"graphicsContextSettings\",\"blendMode\":0,\"opacity\":0.5}}"
  let master = sk_test_symbol_master(
    "M_CTX",
    "CTX",
    "Ctx Alpha Master",
    0.0,
    0.0,
    120.0,
    60.0,
    "",
    [
      sk_test_text_colored(
        "CT",
        "Ctx Text",
        0.0,
        0.0,
        100.0,
        20.0,
        12.0,
        "Ctx",
        "#111111",
        alpha=0.0,
        extra=text_style,
      ),
      sk_test_rect_layer(
        "CR",
        "Ctx Rect",
        0.0,
        20.0,
        100.0,
        20.0,
        extra=rect_style,
      ),
    ],
  )
  let inst = sk_test_symbol_instance(
    "I_CTX",
    "CTX",
    "Ctx Alpha Instance",
    0.0,
    0.0,
    120.0,
    60.0,
    ",\"scale\":1,\"overrideValues\":[" +
    sk_test_symbol_override_json("CT_textColor", opaque_red) +
    "," +
    sk_test_symbol_override_json("CR_fillColor", opaque_green) +
    "]",
  )
  let imported = match sketch_import(
    sk_test_symbol_archive([master], [inst], true),
  ) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let ct = match sk_find_node_by_name(doc, "Ctx Text") {
    Some(v) => v
    None => fail("缺少 Ctx Text")
  }
  assert_eq(ct.style.opacity, 0.5)
  let cr = match sk_find_node_by_name(doc, "Ctx Rect") {
    Some(v) => v
    None => fail("缺少 Ctx Rect")
  }
  assert_eq(cr.style.opacity, 0.5)
}

///|
test "sketch: move 出栈父层保留 do_objectID/未知字段/symbolInstance" {
  let text = sk_test_symbol_text(
    "MOVE_TXT",
    "Move Text",
    0.0,
    0.0,
    100.0,
    20.0,
    12.0,
    "Move",
    extra=",\"userInfo\":{\"plugin\":1}",
  )
  let group = sk_test_group_layer(
    "MOVE_GRP",
    "Move Group",
    0.0,
    0.0,
    200.0,
    100.0,
    ",\"groupLayout\":{\"_class\":\"MSImmutableInferredGroupLayout\",\"axis\":0,\"layoutAnchor\":0}",
    [text],
  )
  let data = sk_test_archive_custom(group, [])
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let project = imported.project
  let doc = project.artboards.get("sk_board_0").unwrap().doc
  let t = match sk_find_node_by_name(doc, "Move Text") {
    Some(v) => v
    None => fail("缺少 Move Text")
  }
  let g = match sk_find_node_by_name(doc, "Move Group") {
    Some(v) => v
    None => fail("缺少 Move Group")
  }
  assert_true(g.layout is Some(_))
  let moved = project.move_node(
    artboard="sk_board_0",
    node_id=t.id,
    x=200.0,
    y=300.0,
  )
  assert_true(moved is Ok(_))
  let patched = match sketch_patch_export(data, project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_eq(patched.added, 0)
  assert_eq(patched.removed, 0)
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = match arch.json("pages/PAGE1.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let page_s = page.stringify()
  assert_false(page_s.contains("__free__"), msg=page_s)
  let layer = match sk_test_json_layer(page, "MOVE_TXT") {
    Some(j) => j
    None => fail("补丁后缺少 MOVE_TXT")
  }
  assert_true(layer.value("userInfo") is Some(_))
  let frame = match sk_jobj(layer, "frame") {
    Some(f) => f
    None => fail("缺少 frame")
  }
  assert_eq(sk_jnum(frame, "x", fallback=-1.0), 200.0)
  assert_eq(sk_jnum(frame, "y", fallback=-1.0), 300.0)
}

///|
test "sketch: symbols-only 页不接收新增板" {
  let master = sk_test_symbol_master(
    "M_SAFE",
    "SAFE",
    "Safe Master",
    0.0,
    0.0,
    100.0,
    20.0,
    "",
    [
      sk_test_symbol_text(
        "STXT",
        "Safe Text",
        0.0,
        0.0,
        100.0,
        20.0,
        12.0,
        "Safe",
      ),
    ],
  )
  let inst = sk_test_symbol_instance(
    "I_SAFE",
    "SAFE",
    "Safe Instance",
    0.0,
    0.0,
    100.0,
    20.0,
    ",\"scale\":1",
  )
  let data = sk_test_symbol_archive([master], [inst], false)
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let project = imported.project
  let _ = project.create_artboard(name="Gallery")
  let patched = match sketch_patch_export(data, project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let screen = match arch.json("pages/PAGE_SCREEN.json") {
    Ok(j) => j.stringify()
    Err(e) => fail(e)
  }
  assert_true(screen.contains("\"name\":\"Gallery\""), msg=screen)
  let sym = match arch.json("pages/PAGE_SYM.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  assert_eq(sk_jarr(sym, "layers").length(), 1)
  assert_false(sym.stringify().contains("Gallery"))
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  assert_eq(again.boards, 3)
  assert_true(sk_test_has_artboard_name(again.project, "Gallery"))
  let mut master_text = false
  for bid in again.project.artboards.keys() {
    match again.project.artboards.get(bid) {
      Some(ab) =>
        for id in ab.doc.nodes.keys() {
          match ab.doc.nodes.get(id) {
            Some(n) =>
              if n.text == "Safe" {
                master_text = true
              }
            None => ()
          }
        }
      None => ()
    }
  }
  assert_true(master_text)
}

///|
test "sketch: 全 symbols-only 时新增 Extras 页" {
  let data = sk_test_symbols_only_archive(true)
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(imported.boards, 2)
  let project = imported.project
  let _ = project.create_artboard(name="Gallery")
  let patched = match sketch_patch_export(data, project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let mut extras_file = ""
  let mut extras_id = ""
  for name in arch.names.iter() {
    if name.starts_with("pages/") {
      match arch.json(name) {
        Ok(j) =>
          if sk_jstr(j, "name") == "MoonViz Extras" {
            extras_file = name
            extras_id = sk_jstr(j, "do_objectID")
          }
        Err(_) => ()
      }
    }
  }
  assert_true(extras_file != "", msg="缺少 Extras 页")
  let doc = match arch.json("document.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  assert_eq(sk_jarr(doc, "pages").length(), 3)
  let meta = match arch.json("meta.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let pa = match sk_jobj(meta, "pagesAndArtboards") {
    Some(j) => j
    None => fail("缺少 pagesAndArtboards")
  }
  assert_true(pa.value(extras_id) is Some(_))
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  assert_eq(again.boards, 3)
  assert_true(sk_test_has_artboard_name(again.project, "Gallery"))
  let mut master_text = false
  for bid in again.project.artboards.keys() {
    match again.project.artboards.get(bid) {
      Some(ab) =>
        for id in ab.doc.nodes.keys() {
          match ab.doc.nodes.get(id) {
            Some(n) =>
              if n.text == "One" || n.text == "Two" {
                master_text = true
              }
            None => ()
          }
        }
      None => ()
    }
  }
  assert_true(master_text)
}

///|
test "sketch: bitmap 未改不重写，清空报 no_data" {
  let old_bytes = sk_test_data_url_bytes(sk_test_png_data_url)
  let bitmap = "{\"_class\":\"bitmap\",\"do_objectID\":\"KEEP\",\"name\":\"Keep\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":64,\"height\":64},\"image\":{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImageData\",\"_ref\":\"images/old.png\"}}"
  let data = sk_test_archive_custom(bitmap, [("images/old.png", old_bytes)])
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "Keep") {
    Some(v) => v
    None => fail("缺少 Keep")
  }
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = sk_test_page_text(arch)
  assert_true(page.contains("images/old.png"), msg=page)
  let mut image_names = 0
  for name in arch.names.iter() {
    if name.has_prefix("images/") {
      image_names = image_names + 1
    }
  }
  assert_eq(image_names, 1)
  // 清空 text：保留旧图并报 no_data。
  let _ = doc.update_node(n.id, fn(v) { { ..v, text: "" } })
  let patched2 = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("二次补丁失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(patched2.lossy, "sketch_patch_image_no_data"),
  )
  let arch2 = match SketchArchive::open(patched2.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page2 = sk_test_page_text(arch2)
  assert_true(page2.contains("images/old.png"), msg=page2)
}

///|
test "sketch: 补丁填充/边框按首个启用 paint 回写" {
  let blue = sk_test_color(0.0, 0.0, 1.0)
  let fill_style = ",\"style\":{\"fills\":[" +
    sk_test_gradient_fill_json(false) +
    ",{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    blue +
    "}]}"
  let border_style = ",\"style\":{\"fills\":[],\"borders\":[" +
    sk_test_border_nocolor_json(2.0) +
    "]}"
  let empty_border_style = ",\"style\":{\"fills\":[],\"borders\":[]}"
  let layers = [
    sk_test_rect_layer("FILL", "FILL", 0.0, 0.0, 100.0, 20.0, extra=fill_style),
    sk_test_rect_layer(
      "BORDER",
      "BORDER",
      0.0,
      30.0,
      100.0,
      20.0,
      extra=border_style,
    ),
    sk_test_rect_layer(
      "EMPTYBORDER",
      "EMPTYBORDER",
      0.0,
      60.0,
      100.0,
      20.0,
      extra=empty_border_style,
    ),
    sk_test_rect_layer(
      "NOGRAD",
      "NOGRAD",
      0.0,
      90.0,
      100.0,
      20.0,
      extra=border_style,
    ),
  ]
  let data = sk_test_archive_custom(layers.join(","), [])
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let fill = match sk_find_node_by_name(doc, "FILL") {
    Some(v) => v
    None => fail("缺少 FILL")
  }
  let _ = doc.update_node(fill.id, fn(n) {
    { ..n, style: { ..n.style, fill: "#00ff00" } }
  })
  let border = match sk_find_node_by_name(doc, "BORDER") {
    Some(v) => v
    None => fail("缺少 BORDER")
  }
  let _ = doc.update_node(border.id, fn(n) {
    { ..n, style: { ..n.style, stroke: "#00ff00", stroke_width: 2.0 } }
  })
  let eb = match sk_find_node_by_name(doc, "EMPTYBORDER") {
    Some(v) => v
    None => fail("缺少 EMPTYBORDER")
  }
  let _ = doc.update_node(eb.id, fn(n) {
    { ..n, style: { ..n.style, stroke: "#00ff00", stroke_width: 2.0 } }
  })
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_false(sk_test_has_lossy(patched.lossy, "sketch_patch_gradient_kept"))
  assert_true(sk_test_has_lossy(patched.lossy, "sketch_patch_border_kept"))
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = match arch.json("pages/PAGE1.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let fl = match sk_test_json_layer(page, "FILL") {
    Some(j) => j
    None => fail("缺少 FILL 图层")
  }
  let fst = match sk_jobj(fl, "style") {
    Some(s) => s
    None => fail("FILL 缺少 style")
  }
  let fills = sk_jarr(fst, "fills")
  assert_eq(fills.length(), 2)
  assert_false(sk_jbool(fills[0], "isEnabled", fallback=true))
  assert_true(sk_jbool(fills[1], "isEnabled", fallback=false))
  let bd = match sk_test_json_layer(page, "BORDER") {
    Some(j) => j
    None => fail("缺少 BORDER 图层")
  }
  let bst = match sk_jobj(bd, "style") {
    Some(s) => s
    None => fail("BORDER 缺少 style")
  }
  let borders = sk_jarr(bst, "borders")
  assert_eq(borders.length(), 2)
  assert_true(borders[0].value("color") is Some(_))
  assert_false(borders[1].value("color") is Some(_))
  let ebd = match sk_test_json_layer(page, "EMPTYBORDER") {
    Some(j) => j
    None => fail("缺少 EMPTYBORDER 图层")
  }
  let est = match sk_jobj(ebd, "style") {
    Some(s) => s
    None => fail("EMPTYBORDER 缺少 style")
  }
  assert_eq(sk_jarr(est, "borders").length(), 1)
  assert_true(sk_jarr(est, "borders")[0].value("color") is Some(_))
  let ng = match sk_test_json_layer(page, "NOGRAD") {
    Some(j) => j
    None => fail("缺少 NOGRAD 图层")
  }
  let ngst = match sk_jobj(ng, "style") {
    Some(s) => s
    None => fail("NOGRAD 缺少 style")
  }
  let ngb = sk_jarr(ngst, "borders")
  assert_eq(ngb.length(), 1)
  assert_true(sk_jbool(ngb[0], "isEnabled", fallback=false))
  assert_false(ngb[0].value("color") is Some(_))
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let rdoc = again.project.artboards.get("sk_board_0").unwrap().doc
  let rf = match sk_find_node_by_name(rdoc, "FILL") {
    Some(v) => v
    None => fail("再导入缺少 FILL")
  }
  assert_eq(rf.style.fill, "#00ff00")
  let rb = match sk_find_node_by_name(rdoc, "BORDER") {
    Some(v) => v
    None => fail("再导入缺少 BORDER")
  }
  assert_eq(rb.style.stroke, "#00ff00")
  let reb = match sk_find_node_by_name(rdoc, "EMPTYBORDER") {
    Some(v) => v
    None => fail("再导入缺少 EMPTYBORDER")
  }
  assert_eq(reb.style.stroke, "#00ff00")
  let rng = match sk_find_node_by_name(rdoc, "NOGRAD") {
    Some(v) => v
    None => fail("再导入缺少 NOGRAD")
  }
  assert_eq(rng.style.stroke, "none")
  let patched2 = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("二次补丁失败：" + e)
  }
  assert_eq(
    @base64.encode(patched.bytes.exact_view()),
    @base64.encode(patched2.bytes.exact_view()),
  )
}

///|
test "sketch: 展开实例 wrapper layout 编辑 detach 并回写 groupLayout" {
  let master = sk_test_symbol_master(
    "M_LYT",
    "LYT",
    "Layout Master",
    0.0,
    0.0,
    100.0,
    50.0,
    "",
    [
      sk_test_symbol_text(
        "LYT_TXT",
        "Layout Text",
        0.0,
        0.0,
        100.0,
        50.0,
        12.0,
        "Layout",
      ),
    ],
  )
  let inst = sk_test_symbol_instance(
    "INST_LYT",
    "LYT",
    "Layout Instance",
    0.0,
    0.0,
    100.0,
    50.0,
    ",\"scale\":1",
  )
  let data = sk_test_symbol_archive([master], [inst], true)
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let wrapper = match sk_find_node_by_name(doc, "Layout Instance") {
    Some(v) => v
    None => fail("缺少 Layout Instance")
  }
  let patched0 = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_false(
    sk_test_has_lossy(patched0.lossy, "sketch_symbol_detached"),
  )
  let _ = doc.update_node(wrapper.id, fn(n) {
    {
      ..n,
      layout: Some({
        dir: Vertical,
        gap: 0.0,
        justify: Start,
        padding: { top: 0.0, right: 0.0, bottom: 0.0, left: 0.0 },
      }),
    }
  })
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_true(sk_test_has_lossy(patched.lossy, "sketch_symbol_detached"))
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = match arch.json("pages/PAGE_SCREEN.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let layer = match sk_test_json_layer(page, "INST_LYT") {
    Some(j) => j
    None => fail("补丁后缺少实例")
  }
  assert_eq(sk_jclass(layer), "group")
  let gl = match sk_jobj(layer, "groupLayout") {
    Some(j) => j
    None => fail("detach 后缺少 groupLayout")
  }
  assert_eq(sk_jnum(gl, "axis", fallback=-1.0), 1.0)
}

///|
test "sketch: 补丁非法颜色保留原值并报 color_unmapped" {
  let red = sk_test_color(1.0, 0.0, 0.0)
  let rect = sk_test_rect_layer(
    "BADFILL",
    "BadFill",
    0.0,
    0.0,
    100.0,
    20.0,
    extra=",\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
      red +
      "}]}",
  )
  let text = sk_test_text_colored(
    "BADTXT",
    "Bad Text",
    0.0,
    20.0,
    100.0,
    20.0,
    12.0,
    "Bad",
    "#ff0000",
  )
  let data = sk_test_archive_custom(rect + "," + text, [])
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let r = match sk_find_node_by_name(doc, "BadFill") {
    Some(v) => v
    None => fail("缺少 BadFill")
  }
  let _ = doc.update_node(r.id, fn(n) {
    { ..n, style: { ..n.style, fill: "notacolor" } }
  })
  let t = match sk_find_node_by_name(doc, "Bad Text") {
    Some(v) => v
    None => fail("缺少 Bad Text")
  }
  let _ = doc.update_node(t.id, fn(n) {
    { ..n, style: { ..n.style, text_color: "notacolor" } }
  })
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_true(sk_test_has_lossy(patched.lossy, "sketch_color_unmapped"))
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = match arch.json("pages/PAGE1.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let fl = match sk_test_json_layer(page, "BADFILL") {
    Some(j) => j
    None => fail("缺少 BADFILL")
  }
  let fst = match sk_jobj(fl, "style") {
    Some(s) => s
    None => fail("BADFILL 缺少 style")
  }
  let fills = sk_jarr(fst, "fills")
  assert_true(fills[0].value("color") is Some(_))
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let rdoc = again.project.artboards.get("sk_board_0").unwrap().doc
  let rf = match sk_find_node_by_name(rdoc, "BadFill") {
    Some(v) => v
    None => fail("再导入缺少 BadFill")
  }
  assert_eq(rf.style.fill, "#ff0000")
  let rt = match sk_find_node_by_name(rdoc, "Bad Text") {
    Some(v) => v
    None => fail("再导入缺少 Bad Text")
  }
  assert_eq(rt.style.text_color, "#ff0000")
  assert_true(rf.style.fill != "#000000")
}

///|
test "sketch: 重复 oid 跨画板补丁不重建" {
  let data = sk_test_two_board_dup_archive()
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(imported.boards, 2)
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_eq(patched.removed, 0)
  assert_eq(patched.added, 0)
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  for file in ["pages/PAGE1.json", "pages/PAGE2.json"].iter() {
    let page = match arch.json(file) {
      Ok(j) => j
      Err(e) => fail(e)
    }
    let layer = match sk_test_json_layer(page, "DUP") {
      Some(j) => j
      None => fail("缺少 DUP in " + file)
    }
    assert_true(layer.value("userInfo") is Some(_))
  }
}

///|
test "sketch: 未编辑展开实例在 spec 重着色后补丁不 detach" {
  let dark = "#1a1c1e"
  let secondary = "#42474f"
  let master = sk_test_symbol_master(
    "M_SPEC",
    "SPEC",
    "Spec Master",
    0.0,
    0.0,
    100.0,
    80.0,
    "",
    [
      sk_test_text_colored(
        "SP1",
        "Spec One",
        0.0,
        0.0,
        100.0,
        20.0,
        12.0,
        "One",
        dark,
      ),
      sk_test_text_colored(
        "SP2",
        "Spec Two",
        0.0,
        20.0,
        100.0,
        20.0,
        12.0,
        "Two",
        secondary,
      ),
      sk_test_text_colored(
        "SP3",
        "Spec Three",
        0.0,
        40.0,
        100.0,
        20.0,
        12.0,
        "Three",
        secondary,
      ),
    ],
  )
  let inst = sk_test_symbol_instance(
    "I_SPEC",
    "SPEC",
    "Spec Instance",
    0.0,
    0.0,
    100.0,
    80.0,
    ",\"scale\":1",
  )
  let data = sk_test_symbol_archive([master], [inst], true)
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(imported.design_spec.contains("\"text\":\"#42474f\""))
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let wrapper = match sk_find_node_by_name(doc, "Spec Instance") {
    Some(v) => v
    None => fail("缺少 Spec Instance")
  }
  assert_true(wrapper.component.has_prefix("symbol_instance_"))
  assert_true(wrapper.component.length() > 16)
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_false(
    sk_test_has_lossy(patched.lossy, "sketch_symbol_detached"),
  )
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = match arch.json("pages/PAGE_SCREEN.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let layer = match sk_test_json_layer(page, "I_SPEC") {
    Some(j) => j
    None => fail("补丁后缺少实例")
  }
  assert_eq(sk_jclass(layer), "symbolInstance")
}

///|
test "sketch: 嵌套展开实例无编辑补丁不 detach" {
  let bmaster = sk_test_symbol_master(
    "MB_NEST",
    "B_NEST",
    "Nest B",
    0.0,
    0.0,
    50.0,
    20.0,
    "",
    [
      sk_test_symbol_text(
        "BT_NEST",
        "Nest B Text",
        0.0,
        0.0,
        50.0,
        20.0,
        12.0,
        "B",
      ),
    ],
  )
  let nested = sk_test_symbol_instance(
    "N_NEST",
    "B_NEST",
    "Nested B",
    0.0,
    20.0,
    50.0,
    20.0,
    ",\"scale\":1",
  )
  let amaster = sk_test_symbol_master(
    "MA_NEST",
    "A_NEST",
    "Nest A",
    0.0,
    0.0,
    100.0,
    50.0,
    "",
    [
      sk_test_symbol_text(
        "AT_NEST",
        "Nest A Text",
        0.0,
        0.0,
        50.0,
        20.0,
        12.0,
        "A",
      ),
      nested,
    ],
  )
  let outer = sk_test_symbol_instance(
    "O_NEST",
    "A_NEST",
    "Outer Nest",
    0.0,
    0.0,
    100.0,
    50.0,
    ",\"scale\":1",
  )
  let data = sk_test_symbol_archive([bmaster, amaster], [outer], true)
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let outer_node = match sk_find_node_by_name(doc, "Outer Nest") {
    Some(v) => v
    None => fail("缺少 Outer Nest")
  }
  assert_true(outer_node.component.has_prefix("symbol_instance_"))
  let mut inner_sig = false
  for cid in outer_node.children.iter() {
    match doc.nodes.get(cid) {
      Some(c) =>
        if c.name == "Nested B" && c.component.has_prefix("symbol_instance_") {
          inner_sig = true
        }
      None => ()
    }
  }
  assert_true(inner_sig, msg="内层实例签名未落定")
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_eq(patched.added, 0)
  assert_false(
    sk_test_has_lossy(patched.lossy, "sketch_symbol_detached"),
  )
}

///|
fn sk_test_has_artboard_name(project : Project, needle : String) -> Bool {
  for bid in project.artboards.keys() {
    match project.artboards.get(bid) {
      Some(meta) =>
        if meta.name.contains(needle) {
          return true
        }
      None => ()
    }
  }
  false
}

///|
test "sketch: 渐变 from/to 精确往返 @45" {
  let red = sk_test_color(1.0, 0.0, 0.0)
  let blue = sk_test_color(0.0, 0.0, 1.0)
  let grad = "{\"isEnabled\":true,\"fillType\":1,\"gradient\":{\"_class\":\"gradient\",\"gradientType\":0,\"from\":{\"_class\":\"point\",\"x\":0.1464466094,\"y\":0.1464466094},\"to\":{\"_class\":\"point\",\"x\":0.8535533906,\"y\":0.8535533906},\"stops\":[{\"_class\":\"gradientStop\",\"position\":0,\"color\":" +
    red +
    "},{\"_class\":\"gradientStop\",\"position\":1,\"color\":" +
    blue +
    "}]}}"
  let style = ",\"style\":{\"fills\":[" + grad + "]}"
  let data = sk_test_archive_custom(
    sk_test_rect_layer("G45", "Grad45", 0.0, 0.0, 100.0, 20.0, extra=style),
    [],
  )
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "Grad45") {
    Some(v) => v
    None => fail("缺少 Grad45")
  }
  assert_true(n.style.fill.contains("@45"), msg=n.style.fill)
  let exp = match sketch_export(imported.project) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  let again = match sketch_import(exp.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let rdoc = again.project.artboards.get("sk_board_0").unwrap().doc
  let rn = match sk_find_node_by_name(rdoc, "Grad45") {
    Some(v) => v
    None => fail("再导入缺少 Grad45")
  }
  assert_eq(rn.style.fill, n.style.fill)
}

///|
test "sketch: 短 hex 导出不白化，#a 报 sketch_color_unmapped" {
  let tok = DesignTokens::default()
  let lossy1 : Array[String] = []
  let j1 = sk_style_json(
    { ..NodeStyle::default(), fill: "linear:#fff:#ff000080@45" },
    [],
    lossy1,
    "short",
    tokens=Some(tok),
  )
  assert_eq(lossy1.length(), 0, msg=j1)
  assert_true(j1.contains("\"alpha\":0.5"), msg=j1)
  let lossy2 : Array[String] = []
  let _j2 = sk_style_json(
    { ..NodeStyle::default(), fill: "linear:#a:#b@45" },
    [],
    lossy2,
    "legacy",
    tokens=Some(tok),
  )
  let mut reported = false
  for l in lossy2.iter() {
    if l.contains("sketch_color_unmapped") {
      reported = true
    }
  }
  assert_true(reported, msg=lossy2.join("; "))
}

///|
test "sketch: 补丁把完整 paint-list 按索引写回 fills[]" {
  let red = sk_test_color(1.0, 0.0, 0.0)
  let style = ",\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    red +
    "}],\"borders\":[]}"
  let data = sk_test_archive_custom(
    sk_test_rect_layer("PG", "PaintGrad", 0.0, 0.0, 100.0, 20.0, extra=style),
    [],
  )
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "PaintGrad") {
    Some(v) => v
    None => fail("缺少 PaintGrad")
  }
  let _ = doc.update_node(n.id, fn(v) {
    {
      ..v,
      style: {
        ..v.style,
        fill: "linear:#ff0000:#00ff00:#0000ff@45;!image:fit:data:image/png%3Bbase64%2CAAAA",
      },
    }
  })
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let mut kept = false
  for l in patched.lossy.iter() {
    if l.contains("sketch_patch_gradient_kept") {
      kept = true
    }
  }
  assert_false(kept, msg=patched.lossy.join("; "))
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let page = match arch.json("pages/PAGE1.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let layer = match sk_test_json_layer(page, "PG") {
    Some(j) => j
    None => fail("补丁后缺少 PG")
  }
  let st = match sk_jobj(layer, "style") {
    Some(s) => s
    None => fail("PG 缺少 style")
  }
  let fills = sk_jarr(st, "fills")
  assert_eq(fills.length(), 2)
  assert_eq(sk_jnum(fills[0], "fillType", fallback=-1.0), 1.0)
  assert_true(fills[0].value("gradient") is Some(_))
  assert_false(sk_jbool(fills[1], "isEnabled", fallback=true))
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let rdoc = again.project.artboards.get("sk_board_0").unwrap().doc
  let rn = match sk_find_node_by_name(rdoc, "PaintGrad") {
    Some(v) => v
    None => fail("再导入缺少 PaintGrad")
  }
  assert_true(rn.style.fill.contains("@45"), msg=rn.style.fill)
  assert_true(rn.style.fill.contains("!image:"), msg=rn.style.fill)
}

///|
test "sketch: 单 stop 渐变报 sketch_gradient_single_stop" {
  let red = sk_test_color(1.0, 0.0, 0.0)
  let grad = "{\"isEnabled\":true,\"fillType\":1,\"gradient\":{\"_class\":\"gradient\",\"stops\":[{\"_class\":\"gradientStop\",\"position\":0,\"color\":" +
    red +
    "}]}}"
  let style = ",\"style\":{\"fills\":[" + grad + "]}"
  let data = sk_test_archive_custom(
    sk_test_rect_layer("ONE", "OneStop", 0.0, 0.0, 50.0, 20.0, extra=style),
    [],
  )
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let mut reported = false
  for l in imported.lossy.iter() {
    if l.contains("sketch_gradient_single_stop") {
      reported = true
    }
  }
  assert_true(reported, msg=imported.lossy.join("; "))
}

///|
/// 回归：Sketch 的 isFlipped*/dashPattern/节点 contextSettings.blendMode
/// 此前被静默忽略（flip）或只报 lossy。现在导入进 NodeStyle，导出与补丁
/// 都写回；shapePath 也不再输出重复的 isVisible/isLocked 键。
test "sketch: flip/dash/节点 blend 导入导出补丁往返" {
  let green = sk_test_color(0.0, 0.8, 0.0)
  let layer = "{\"_class\":\"rectangle\",\"do_objectID\":\"FDB1\",\"name\":\"FDB\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":40},\"isFlippedHorizontal\":true,\"isFlippedVertical\":false,\"style\":{\"fills\":[{\"isEnabled\":true,\"fillType\":0,\"color\":" +
    green +
    "}],\"borders\":[{\"isEnabled\":true,\"thickness\":2,\"color\":" +
    green +
    ",\"dashPattern\":[6,4]}],\"shadows\":[],\"contextSettings\":{\"_class\":\"graphicsContextSettings\",\"blendMode\":2,\"opacity\":1}}}"
  let data = sk_test_archive_custom(layer, [])
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "FDB") {
    Some(v) => v
    None => fail("缺少 FDB")
  }
  assert_eq(n.style.flip, "h")
  assert_eq(n.style.stroke_dash, "dashed")
  assert_eq(n.style.blend, "multiply")
  let exported = match sketch_export(imported.project) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  let arch = match SketchArchive::open(exported.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let mut page_name = ""
  for name in arch.names.iter() {
    if name.has_prefix("pages/") && name.has_suffix(".json") {
      page_name = name
      break
    }
  }
  let page_s = match arch.json(page_name) {
    Ok(j) => j.stringify()
    Err(e) => fail(e)
  }
  assert_true(page_s.contains("\"isFlippedHorizontal\":true"), msg=page_s)
  assert_true(page_s.contains("\"dashPattern\":[6,4]"), msg=page_s)
  assert_true(page_s.contains("\"blendMode\":2"), msg=page_s)
  let patched = match sketch_patch_export(data, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let parch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let mut ppage_name = ""
  for name in parch.names.iter() {
    if name.has_prefix("pages/") && name.has_suffix(".json") {
      ppage_name = name
      break
    }
  }
  let ppage = match parch.json(ppage_name) {
    Ok(j) => j.stringify()
    Err(e) => fail(e)
  }
  assert_true(ppage.contains("\"isFlippedHorizontal\":true"), msg=ppage)
  assert_true(ppage.contains("\"dashPattern\":[6,4]"), msg=ppage)
  assert_true(ppage.contains("\"blendMode\":2"), msg=ppage)
}

///|
/// shapePath 导出曾同时写死 isVisible/isLocked 又追加 tail，生成重复键。
test "sketch: shapePath 导出不再重复 isVisible/isLocked" {
  let p = Project::new()
  let ab = p.create_artboard(name="path_key")
  match p.artboards.get(ab) {
    Some(a) => {
      let n = {
        ..Node::make("vec", Rect),
        width: Fixed(100.0),
        height: Fixed(80.0),
        style: {
          ..NodeStyle::default(),
          fill: "#00FF00",
          path: "M 0 0 L 100 0 L 100 80 Z",
        },
      }
      let _ = a.doc.insert_node(n, "root")
    }
    None => fail("画板缺失")
  }
  let exported = match sketch_export(p) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  let arch = match SketchArchive::open(exported.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let mut page_name = ""
  for name in arch.names.iter() {
    if name.has_prefix("pages/") && name.has_suffix(".json") {
      page_name = name
      break
    }
  }
  let page_s = match arch.json(page_name) {
    Ok(j) => j.stringify()
    Err(e) => fail(e)
  }
  assert_false(
    page_s.contains("\"isVisible\":true,\"isLocked\":false,\"pointRadiusBehaviour\""),
    msg=page_s,
  )
  assert_true(
    page_s.contains("\"windingRule\":1,\"isVisible\":true,\"isLocked\":false,\"rotation\":"),
    msg=page_s,
  )
}

///|
fn sk_test_oval_layer(id : String, name : String, w : Double, h : Double) -> String {
  "{\"_class\":\"oval\",\"do_objectID\":\"" +
  id +
  "\",\"name\":\"" +
  name +
  "\",\"frame\":{\"_class\":\"rect\",\"x\":10,\"y\":10,\"width\":" +
  w.to_string() +
  ",\"height\":" +
  h.to_string() +
  "},\"style\":{\"_class\":\"style\",\"fills\":[{\"_class\":\"fill\",\"isEnabled\":true,\"fillType\":0,\"color\":" +
  sk_test_color(0.0, 0.8, 0.2) +
  "}],\"borders\":[]}}"
}

///|
fn sk_r12_rect_layer(
  id : String,
  name : String,
  w : Double,
  h : Double,
  radius : Double,
) -> String {
  "{\"_class\":\"rectangle\",\"do_objectID\":\"" +
  id +
  "\",\"name\":\"" +
  name +
  "\",\"frame\":{\"_class\":\"rect\",\"x\":10,\"y\":10,\"width\":" +
  w.to_string() +
  ",\"height\":" +
  h.to_string() +
  "},\"fixedRadius\":" +
  radius.to_string() +
  ",\"style\":{\"_class\":\"style\",\"fills\":[{\"_class\":\"fill\",\"isEnabled\":true,\"fillType\":0,\"color\":" +
  sk_test_color(0.0, 0.8, 0.2) +
  "}],\"borders\":[]}}"
}

///|
fn sk_test_find_layer_deep(j : @json.Json, name : String) -> @json.Json? {
  if sk_jstr(j, "name") == name {
    match j {
      Object(_) => return Some(j)
      _ => ()
    }
  }
  for child in sk_jarr(j, "layers").iter() {
    match sk_test_find_layer_deep(child, name) {
      Some(v) => return Some(v)
      None => ()
    }
  }
  None
}

///|
fn sk_test_exported_layer(
  bytes : Bytes,
  name : String,
) -> @json.Json? {
  let arch = match SketchArchive::open(bytes) {
    Ok(a) => a
    Err(_) => return None
  }
  let mut page : @json.Json? = None
  for entry in arch.names.iter() {
    if entry.has_prefix("pages/") {
      match arch.json(entry) {
        Ok(j) => {
          page = Some(j)
          break
        }
        Err(_) => ()
      }
    }
  }
  match page {
    Some(p) => sk_test_find_layer_deep(p, name)
    None => None
  }
}

///|
/// R11(a)/R12(a)：w≠h oval 导入为四段贝塞尔闭合 path（无胶囊圆角），导出
/// 走 shapePath；w==h 保留 radius 并导出 _class=oval；方形圆角矩形不误判。
test "R11/R12: oval 导入 path 语义与导出 class" {
  let layers = sk_test_oval_layer("OV1", "Pill", 200.0, 100.0) +
    "," +
    sk_test_oval_layer("OV2", "Dot", 100.0, 100.0) +
    "," +
    sk_r12_rect_layer("RC1", "Card", 100.0, 100.0, 12.0)
  let archive = sk_test_archive_custom(layers, [])
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let pill = match sk_find_node_by_name(doc, "Pill") {
    Some(n) => n
    None => fail("缺少 Pill")
  }
  assert_eq(pill.style.corner_radius, 0.0)
  let subs = match vec_path_parse(pill.style.path) {
    Some(v) => v
    None => fail("Pill 应导入为 path")
  }
  assert_eq(subs.length(), 1)
  assert_eq(subs[0].segs.length(), 4)
  assert_true(subs[0].closed)
  // kappa 曲线 bbox 与外接框误差 < 0.03%
  match vec_path_control_bbox(pill.style.path) {
    Some((x0, y0, x1, y1)) => {
      assert_true(x0 >= -0.1 && y0 >= -0.1)
      assert_true(x1 <= 200.1 && y1 <= 100.1)
    }
    None => fail("Pill bbox 解析失败")
  }
  let dot = match sk_find_node_by_name(doc, "Dot") {
    Some(n) => n
    None => fail("缺少 Dot")
  }
  assert_eq(dot.style.path, "")
  assert_eq(dot.style.corner_radius, 50.0)
  let card = match sk_find_node_by_name(doc, "Card") {
    Some(n) => n
    None => fail("缺少 Card")
  }
  assert_eq(card.style.path, "")
  assert_eq(card.style.corner_radius, 12.0)
  let exported = match sketch_export(imported.project) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  let pill_layer = match sk_test_exported_layer(exported.bytes, "Pill") {
    Some(j) => j
    None => fail("导出缺少 Pill")
  }
  assert_eq(sk_jclass(pill_layer), "shapePath")
  let dot_layer = match sk_test_exported_layer(exported.bytes, "Dot") {
    Some(j) => j
    None => fail("导出缺少 Dot")
  }
  assert_eq(sk_jclass(dot_layer), "oval")
  match dot_layer.value("fixedRadius") {
    Some(_) => fail("oval 不应写 fixedRadius")
    None => ()
  }
  let card_layer = match sk_test_exported_layer(exported.bytes, "Card") {
    Some(j) => j
    None => fail("导出缺少 Card")
  }
  assert_eq(sk_jclass(card_layer), "rectangle")
  assert_eq(sk_jnum(card_layer, "fixedRadius", fallback=0.0), 12.0)
  // 再导入：shapePath 仍是四段贝塞尔；oval 仍是 w/2 半径、无 path。
  let again = match sketch_import(exported.bytes) {
    Ok(r) => r
    Err(e) => fail("回读失败：" + e)
  }
  let doc2 = again.project.artboards.get("sk_board_0").unwrap().doc
  let pill2 = match sk_find_node_by_name(doc2, "Pill") {
    Some(n) => n
    None => fail("回读缺少 Pill")
  }
  match vec_path_parse(pill2.style.path) {
    Some(subs) => {
      assert_eq(subs.length(), 1)
      assert_eq(subs[0].segs.length(), 4)
      assert_true(subs[0].closed)
    }
    None => fail("回读 Pill 应为 path")
  }
  let dot2 = match sk_find_node_by_name(doc2, "Dot") {
    Some(n) => n
    None => fail("回读缺少 Dot")
  }
  assert_eq(dot2.style.path, "")
  assert_eq(dot2.style.corner_radius, 50.0)
}

///|
/// R11(b)：hasClippingMask 的普通组整组降级为 Rect 占位（children=[]，
/// 不导入蒙版层与内容层），key 使用组名。
test "R11: hasClippingMask 整组降级为 Rect 占位" {
  let mask = "{\"_class\":\"rectangle\",\"do_objectID\":\"MASK1\",\"name\":\"MaskShape\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":200,\"height\":100},\"hasClippingMask\":true,\"style\":{\"_class\":\"style\",\"fills\":[],\"borders\":[]}}"
  let content = "{\"_class\":\"rectangle\",\"do_objectID\":\"CONT1\",\"name\":\"Content\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":200,\"height\":100},\"style\":{\"_class\":\"style\",\"fills\":[],\"borders\":[]}}"
  let group = "{\"_class\":\"group\",\"do_objectID\":\"MG1\",\"name\":\"MaskedGroup\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":200,\"height\":100},\"layers\":[" +
    mask +
    "," +
    content +
    "]}"
  let imported = match sketch_import(sk_test_archive_custom(group, [])) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(
      imported.lossy,
      "sketch_clipping_mask_unsupported: MaskedGroup",
    ),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = match sk_find_node_by_name(doc, "MaskedGroup") {
    Some(n) => n
    None => fail("缺少 MaskedGroup")
  }
  match node.kind {
    Rect => ()
    _ => fail("蒙版组应为 Rect 占位")
  }
  assert_eq(node.children.length(), 0)
  assert_eq(node.style.path, "")
  assert_true(sk_find_node_by_name(doc, "Content") is None)
}

///|
/// R11(b)：shapeGroup 含蒙版子层时降级为 bbox Rect 占位（无 path、无子层）。
test "R11: shapeGroup 蒙版子层降级、key 用组名" {
  let child = "{\"_class\":\"shapePath\",\"do_objectID\":\"SGC1\",\"name\":\"SGC1\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"isClosed\":true,\"points\":[{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0, 0}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{1, 0}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{1, 1}\"}],\"hasClippingMask\":true,\"style\":{\"_class\":\"style\",\"fills\":[],\"borders\":[]}}"
  let g = "{\"_class\":\"shapeGroup\",\"do_objectID\":\"SG1\",\"name\":\"MaskedSG\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"layers\":[" +
    child +
    "]}"
  let imported = match sketch_import(sk_test_archive_custom(g, [])) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_clipping_mask_unsupported: MaskedSG"),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = match sk_find_node_by_name(doc, "MaskedSG") {
    Some(n) => n
    None => fail("缺少 MaskedSG")
  }
  assert_eq(node.children.length(), 0)
  assert_eq(node.style.path, "")
}

///|
/// R11(c)：200×0 水平线按真实 bbox 建 1px frame，path 保留且非退化；
/// 单点路径丢 path 落 Rect，均上报 sketch_path_degenerate_frame。
test "R11: 零维 frame 的 path 按 bbox 重建" {
  let line = "{\"_class\":\"shapePath\",\"do_objectID\":\"LN1\",\"name\":\"Line\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":200,\"height\":0},\"isClosed\":false,\"points\":[{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0, 0.5}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{1, 0.5}\"}],\"style\":{\"_class\":\"style\",\"fills\":[],\"borders\":[]}}"
  let dot = "{\"_class\":\"shapePath\",\"do_objectID\":\"DT1\",\"name\":\"DotPath\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":0,\"height\":0},\"isClosed\":false,\"points\":[{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.5, 0.5}\"}],\"style\":{\"_class\":\"style\",\"fills\":[],\"borders\":[]}}"
  let imported = match sketch_import(sk_test_archive_custom(line + "," + dot, [])) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_path_degenerate_frame: Line"),
  )
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_path_degenerate_frame: DotPath"),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let lnode = match sk_find_node_by_name(doc, "Line") {
    Some(n) => n
    None => fail("缺少 Line")
  }
  assert_eq(node_w(lnode), 200.0)
  assert_eq(node_h(lnode), 1.0)
  match vec_path_parse(lnode.style.path) {
    Some(subs) => {
      assert_eq(subs.length(), 1)
      assert_eq(subs[0].segs.length(), 1)
      assert_true(vec_path_control_length(lnode.style.path).unwrap() > 1.0e-6)
    }
    None => fail("Line 的 path 应保留")
  }
  let dnode = match sk_find_node_by_name(doc, "DotPath") {
    Some(n) => n
    None => fail("缺少 DotPath")
  }
  assert_eq(dnode.style.path, "")
}

///|
/// R11(c)：零维 frame 按 bbox 建 frame 时，节点原点必须随 bbox min 平移，
/// 非零维 bbox min≠0 的线段不能整体左移。
test "R11: 零维 frame 的 bbox 原点保留（非零 bbox min 不平移）" {
  let line = "{\"_class\":\"shapePath\",\"do_objectID\":\"LN2\",\"name\":\"OffsetLine\",\"frame\":{\"_class\":\"rect\",\"x\":10,\"y\":20,\"width\":200,\"height\":0},\"isClosed\":false,\"points\":[{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.25, 0.5}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.75, 0.5}\"}],\"style\":{\"_class\":\"style\",\"fills\":[],\"borders\":[]}}"
  let imported = match sketch_import(sk_test_archive_custom(line, [])) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_path_degenerate_frame: OffsetLine"),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n = match sk_find_node_by_name(doc, "OffsetLine") {
    Some(v) => v
    None => fail("缺少 OffsetLine")
  }
  // bbox 在原 frame 内 x∈[50,150]：节点原点 = 10+50，宽度 = 100
  assert_eq(node_x(n), 60.0)
  assert_eq(node_y(n), 20.0)
  assert_eq(node_w(n), 100.0)
  assert_eq(node_h(n), 1.0)
  assert_eq(n.style.path, "M 0 0.5 L 100 0.5")
}

///|
/// R12(c)：闭合路径末点重复起点（[A,B,A]）时，baseline 与 canonical path
/// 比较前必须 canonicalize；未编辑不得误判 changed 并重写 points。
test "R12: 闭合重复起点 baseline 不误判 changed" {
  let points = "[" +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0, 0}\"}," +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{1, 0}\"}," +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0, 0}\"}" +
    "]"
  let layer = "{\"_class\":\"shapePath\",\"do_objectID\":\"DUP1\",\"name\":\"DupStart\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"isClosed\":true,\"points\":" +
    points +
    ",\"style\":{\"_class\":\"style\",\"fills\":[{\"_class\":\"fill\",\"isEnabled\":true,\"fillType\":0,\"color\":" +
    sk_test_color(0.0, 0.8, 0.2) +
    "}],\"borders\":[]}}"
  let archive = sk_test_archive_custom(layer, [])
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = match sk_find_node_by_name(doc, "DupStart") {
    Some(n) => n
    None => fail("缺少 DupStart")
  }
  // canonical 省略回到起点的直线段：M A L B Z
  assert_eq(node.style.path, "M 0 0 L 100 0 Z")
  let patched = match sketch_patch_export(archive, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_false(
    sk_test_has_lossy(patched.lossy, "sketch_patch_point_radius_lost"),
  )
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let mut page : @json.Json? = None
  for entry in arch.names.iter() {
    if entry.has_prefix("pages/") {
      match arch.json(entry) {
        Ok(j) => {
          page = Some(j)
          break
        }
        Err(_) => ()
      }
    }
  }
  let pg = match page {
    Some(p) => p
    None => fail("缺少 page")
  }
  let l1 = match sk_test_json_layer(pg, "DUP1") {
    Some(j) => j
    None => fail("补丁后缺少 DupStart")
  }
  // 未编辑：原稿 3 点（含重复起点）原样保留
  assert_eq(sk_jarr(l1, "points").length(), 3)
}

///|
/// R12：shapeGroup 子层不是 curvePoint 时不得重建 shapePath 子层；
/// 保留原稿 layers/points 并报 sketch_patch_path_unsupported。
test "R12: shapeGroup 非 curvePoint 子层不重建、保留原稿并上报" {
  let child = "{\"_class\":\"oval\",\"do_objectID\":\"OVC1\",\"name\":\"OvalChild\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":120,\"height\":80},\"style\":{\"_class\":\"style\",\"fills\":[],\"borders\":[]}}"
  let group = "{\"_class\":\"shapeGroup\",\"do_objectID\":\"OVG1\",\"name\":\"OvalCompound\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":120,\"height\":80},\"layers\":[" +
    child +
    "],\"style\":{\"_class\":\"style\",\"fills\":[{\"_class\":\"fill\",\"isEnabled\":true,\"fillType\":0,\"color\":" +
    sk_test_color(0.0, 0.8, 0.2) +
    "}],\"borders\":[]}}"
  let archive = sk_test_archive_custom(group, [])
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = match sk_find_node_by_name(doc, "OvalCompound") {
    Some(n) => n
    None => fail("缺少 OvalCompound")
  }
  assert_true(node.style.path != "", msg="w≠h oval 应导入为 path")
  let patched = match sketch_patch_export(archive, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(
      patched.lossy,
      "sketch_patch_path_unsupported: OvalCompound",
    ),
  )
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let mut page : @json.Json? = None
  for entry in arch.names.iter() {
    if entry.has_prefix("pages/") {
      match arch.json(entry) {
        Ok(j) => {
          page = Some(j)
          break
        }
        Err(_) => ()
      }
    }
  }
  let pg = match page {
    Some(p) => p
    None => fail("缺少 page")
  }
  let g = match sk_test_json_layer(pg, "OVG1") {
    Some(j) => j
    None => fail("补丁后缺少 OvalCompound")
  }
  let kids = sk_jarr(g, "layers")
  assert_eq(kids.length(), 1)
  // 子层类型/oid 未被改写
  assert_eq(sk_jclass(kids[0]), "oval")
  assert_eq(sk_jstr(kids[0], "do_objectID"), "OVC1")
}

///|
/// R12(b)：顶层 oval 的隐式半径 no-op；非隐式半径必须上报而不是静默
/// 保留原稿满圆（patch/export 语义不得分叉）。
test "R12: 顶层 oval 非隐式半径上报 sketch_patch_radius_unsupported" {
  let oval = "{\"_class\":\"oval\",\"do_objectID\":\"OVT1\",\"name\":\"OvalTop\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"style\":{\"_class\":\"style\",\"fills\":[{\"_class\":\"fill\",\"isEnabled\":true,\"fillType\":0,\"color\":" +
    sk_test_color(0.0, 0.8, 0.2) +
    "}],\"borders\":[]}}"
  let archive = sk_test_archive_custom(oval, [])
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = match sk_find_node_by_name(doc, "OvalTop") {
    Some(n) => n
    None => fail("缺少 OvalTop")
  }
  assert_eq(node.style.corner_radius, 50.0)
  // 隐式半径（=w/2）no-op
  let patched0 = match sketch_patch_export(archive, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_false(
    sk_test_has_lossy(patched0.lossy, "sketch_patch_radius_unsupported"),
  )
  // 非隐式半径：显式上报
  let _ = doc.update_node(node.id, fn(n) {
    { ..n, style: { ..n.style, corner_radius: 20.0 } }
  })
  let patched = match sketch_patch_export(archive, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(
      patched.lossy,
      "sketch_patch_radius_unsupported: OvalTop",
    ),
  )
}

///|
/// R11(d)/R8：shapeGroup 复合路径保留子路径顺序与绕向，点级 cornerRadius
/// 上报；混合绕向导出继续报 sketch_path_compound_union。
test "R8/R11: shapeGroup 复合路径保留绕向与点级圆角上报" {
  let cw = "{\"_class\":\"shapePath\",\"do_objectID\":\"CW1\",\"name\":\"CW\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"isClosed\":true,\"points\":[{\"_class\":\"curvePoint\",\"cornerRadius\":5,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0, 0}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":5,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{1, 0}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":5,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{1, 1}\"}],\"style\":{\"_class\":\"style\",\"fills\":[],\"borders\":[]}}"
  let ccw = "{\"_class\":\"shapePath\",\"do_objectID\":\"CCW1\",\"name\":\"CCW\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"isClosed\":true,\"points\":[{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0, 0}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{1, 1}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{1, 0}\"}],\"style\":{\"_class\":\"style\",\"fills\":[],\"borders\":[]}}"
  let g = "{\"_class\":\"shapeGroup\",\"do_objectID\":\"SG2\",\"name\":\"Winding\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"layers\":[" +
    cw +
    "," +
    ccw +
    "]}"
  let imported = match sketch_import(sk_test_archive_custom(g, [])) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_path_corner_radius: Winding"),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = match sk_find_node_by_name(doc, "Winding") {
    Some(n) => n
    None => fail("缺少 Winding")
  }
  let subs = match vec_path_parse(node.style.path) {
    Some(v) => v
    None => fail("复合路径解析失败")
  }
  assert_eq(subs.length(), 2)
  // 顺序与绕向原样保留：一正一负，不做 union 归一化。
  assert_true(vec_subpath_area(subs[0]) > 0.0)
  assert_true(vec_subpath_area(subs[1]) < 0.0)
  let exported = match sketch_export(imported.project) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(exported.lossy, "sketch_path_compound_union: Winding"),
  )
}

///|
/// R12(b)：shapeGroup 单 rectangle 子层的半径写子层、组层删除 fixedRadius。
test "R12: shapeGroup 半径补丁写子层且组层无 fixedRadius" {
  let child = "{\"_class\":\"rectangle\",\"do_objectID\":\"RGC1\",\"name\":\"RadiusChild\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"fixedRadius\":4,\"style\":{\"_class\":\"style\",\"fills\":[],\"borders\":[]}}"
  let group = "{\"_class\":\"shapeGroup\",\"do_objectID\":\"RG1\",\"name\":\"RadiusGroup\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"layers\":[" +
    child +
    "],\"style\":{\"_class\":\"style\",\"fills\":[{\"_class\":\"fill\",\"isEnabled\":true,\"fillType\":0,\"color\":" +
    sk_test_color(0.0, 0.8, 0.2) +
    "}],\"borders\":[]}}"
  let archive = sk_test_archive_custom(group, [])
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = match sk_find_node_by_name(doc, "RadiusGroup") {
    Some(n) => n
    None => fail("缺少 RadiusGroup")
  }
  assert_eq(node.style.corner_radius, 4.0)
  let _ = doc.update_node(node.id, fn(n) {
    { ..n, style: { ..n.style, corner_radius: 20.0 } }
  })
  let patched = match sketch_patch_export(archive, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let mut page : @json.Json? = None
  for entry in arch.names.iter() {
    if entry.has_prefix("pages/") {
      match arch.json(entry) {
        Ok(j) => {
          page = Some(j)
          break
        }
        Err(_) => ()
      }
    }
  }
  let pg = match page {
    Some(p) => p
    None => fail("缺少 page")
  }
  let g = match sk_test_json_layer(pg, "RG1") {
    Some(j) => j
    None => fail("补丁后缺少 RadiusGroup")
  }
  match g.value("fixedRadius") {
    Some(_) => fail("shapeGroup 组层不应写 fixedRadius")
    None => ()
  }
  let kids = sk_jarr(g, "layers")
  assert_eq(kids.length(), 1)
  assert_eq(sk_jnum(kids[0], "fixedRadius", fallback=0.0), 20.0)
  assert_false(
    sk_test_has_lossy(patched.lossy, "sketch_patch_radius_unsupported"),
  )
}

///|
/// R12(c)：未改 path 的补丁保留点级 cornerRadius；改 path 且点数变化时
/// 写 0 并报 sketch_patch_point_radius_lost。
test "R12: 未改 path 保留点级圆角、改 path 无法映射报 lost" {
  let points = "[" +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":5,\"curveFrom\":\"{0, 0}\",\"curveMode\":4,\"curveTo\":\"{0, 0}\",\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0, 0}\"}," +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":7,\"curveFrom\":\"{1, 1}\",\"curveMode\":4,\"curveTo\":\"{1, 1}\",\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{1, 1}\"}" +
    "]"
  let layer = "{\"_class\":\"shapePath\",\"do_objectID\":\"RP1\",\"name\":\"RadiusPath\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"isClosed\":false,\"points\":" +
    points +
    ",\"style\":{\"_class\":\"style\",\"fills\":[{\"_class\":\"fill\",\"isEnabled\":true,\"fillType\":0,\"color\":" +
    sk_test_color(0.0, 0.8, 0.2) +
    "}],\"borders\":[]}}"
  let archive = sk_test_archive_custom(layer, [])
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(imported.lossy, "sketch_path_corner_radius: RadiusPath"),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = match sk_find_node_by_name(doc, "RadiusPath") {
    Some(n) => n
    None => fail("缺少 RadiusPath")
  }
  // 未改 path：points 原样保留（包括点级 cornerRadius）。
  let patched = match sketch_patch_export(archive, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_false(
    sk_test_has_lossy(patched.lossy, "sketch_patch_point_radius_lost"),
  )
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let mut page : @json.Json? = None
  for entry in arch.names.iter() {
    if entry.has_prefix("pages/") {
      match arch.json(entry) {
        Ok(j) => {
          page = Some(j)
          break
        }
        Err(_) => ()
      }
    }
  }
  let pg = match page {
    Some(p) => p
    None => fail("缺少 page")
  }
  let l1 = match sk_test_json_layer(pg, "RP1") {
    Some(j) => j
    None => fail("补丁后缺少 RadiusPath")
  }
  let pts1 = sk_jarr(l1, "points")
  assert_eq(pts1.length(), 2)
  assert_eq(sk_jnum(pts1[0], "cornerRadius", fallback=0.0), 5.0)
  assert_eq(sk_jnum(pts1[1], "cornerRadius", fallback=0.0), 7.0)
  // 改 path 且点数变化：无法按索引映射 → 写 0 并上报 lost。
  let _ = doc.update_node(node.id, fn(n) {
    { ..n, style: { ..n.style, path: "M 0 0 L 40 40 L 100 0" } }
  })
  let patched2 = match sketch_patch_export(archive, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(
      patched2.lossy,
      "sketch_patch_point_radius_lost: RadiusPath",
    ),
  )
  let arch2 = match SketchArchive::open(patched2.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let mut page2 : @json.Json? = None
  for entry in arch2.names.iter() {
    if entry.has_prefix("pages/") {
      match arch2.json(entry) {
        Ok(j) => {
          page2 = Some(j)
          break
        }
        Err(_) => ()
      }
    }
  }
  let pg2 = match page2 {
    Some(p) => p
    None => fail("缺少 page")
  }
  let l2 = match sk_test_json_layer(pg2, "RP1") {
    Some(j) => j
    None => fail("补丁后缺少 RadiusPath")
  }
  let pts2 = sk_jarr(l2, "points")
  assert_eq(pts2.length(), 3)
  for p in pts2.iter() {
    assert_eq(sk_jnum(p, "cornerRadius", fallback=1.0), 0.0)
  }
}

///|
/// R12(a)：退化 path 导出回退矩形占位并上报 sketch_path_export_unsupported。
test "R12: 退化 path 导出矩形占位并上报" {
  let p = Project::new()
  let ab = p.create_artboard(name="deg", width=200.0, height=120.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let n = {
        ..Node::make("degnode", Rect),
        name: "Degenerate",
        width: Fixed(80.0),
        height: Fixed(40.0),
        style: {
          ..NodeStyle::default(),
          fill: "#FF0000",
          path: "M 0 0 L 0 0",
        },
      }
      let _ = a.doc.insert_node(n, "root")
    }
    None => assert_true(false)
  }
  let exported = match sketch_export(p) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(
      exported.lossy,
      "sketch_path_export_unsupported: Degenerate",
    ),
  )
  let layer = match sk_test_exported_layer(exported.bytes, "Degenerate") {
    Some(j) => j
    None => fail("导出缺少 Degenerate")
  }
  assert_eq(sk_jclass(layer), "rectangle")
}

///|
/// R12(b)：shapeGroup 单 oval 子层的隐式半径 = w/2 是 no-op，不报 lossy，
/// 组层也不写 fixedRadius。
test "R12: 单 oval shapeGroup 隐式半径 no-op" {
  let child = "{\"_class\":\"oval\",\"do_objectID\":\"OG1\",\"name\":\"OvalChild\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"style\":{\"_class\":\"style\",\"fills\":[],\"borders\":[]}}"
  let group = "{\"_class\":\"shapeGroup\",\"do_objectID\":\"OG0\",\"name\":\"OvalGroup\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"layers\":[" +
    child +
    "],\"style\":{\"_class\":\"style\",\"fills\":[{\"_class\":\"fill\",\"isEnabled\":true,\"fillType\":0,\"color\":" +
    sk_test_color(0.0, 0.8, 0.2) +
    "}],\"borders\":[]}}"
  let archive = sk_test_archive_custom(group, [])
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = match sk_find_node_by_name(doc, "OvalGroup") {
    Some(n) => n
    None => fail("缺少 OvalGroup")
  }
  assert_eq(node.style.corner_radius, 50.0)
  let patched = match sketch_patch_export(archive, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_false(
    sk_test_has_lossy(patched.lossy, "sketch_patch_radius_unsupported"),
  )
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let mut page : @json.Json? = None
  for entry in arch.names.iter() {
    if entry.has_prefix("pages/") {
      match arch.json(entry) {
        Ok(j) => {
          page = Some(j)
          break
        }
        Err(_) => ()
      }
    }
  }
  let pg = match page {
    Some(p) => p
    None => fail("缺少 page")
  }
  let g = match sk_test_json_layer(pg, "OG0") {
    Some(j) => j
    None => fail("补丁后缺少 OvalGroup")
  }
  match g.value("fixedRadius") {
    Some(_) => fail("oval shapeGroup 组层不应写 fixedRadius")
    None => ()
  }
  let kids = sk_jarr(g, "layers")
  assert_eq(kids.length(), 1)
  assert_eq(sk_jclass(kids[0]), "oval")
}

///|
/// R12：重复 do_objectID 恰好上报一条 sketch_duplicate_oid（非空 raw oid，
/// 按 do_objectID 计数 >1 的每个值一条），节点 id 仍用 _1 后缀；第三个
/// 同 oid 不重复上报；匿名层（无 do_objectID）不计数。
test "R12: 重复 do_objectID 上报 sketch_duplicate_oid 且节点 id 带 _1" {
  let r1 = sk_test_rect_layer("DUPX", "R1", 0.0, 0.0, 40.0, 20.0)
  let r2 = sk_test_rect_layer("DUPX", "R2", 0.0, 30.0, 40.0, 20.0)
  let r3 = sk_test_rect_layer("DUPX", "R3", 0.0, 60.0, 40.0, 20.0)
  let r4 = sk_test_rect_layer("UNIQ", "R4", 0.0, 90.0, 40.0, 20.0)
  // 匿名层（无 do_objectID）：不参与 duplicate 统计
  let anon1 = "{\"_class\":\"rectangle\",\"name\":\"Anon1\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":120,\"width\":40,\"height\":20}}"
  let anon2 = "{\"_class\":\"rectangle\",\"name\":\"Anon2\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":150,\"width\":40,\"height\":20}}"
  let archive = sk_test_archive_custom(
    r1 + "," + r2 + "," + r3 + "," + r4 + "," + anon1 + "," + anon2,
    [],
  )
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(imported.lossy.length(), 1, msg=imported.lossy.join(" | "))
  assert_eq(imported.lossy[0], "sketch_duplicate_oid: DUPX")
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  assert_true(doc.nodes.contains("sk_dupx"))
  assert_true(doc.nodes.contains("sk_dupx_1"))
  assert_true(doc.nodes.contains("sk_dupx_2"))
  assert_true(doc.nodes.contains("sk_uniq"))
  let mut anon_ids = 0
  for id in doc.nodes.keys() {
    if id.starts_with("sk_path_") {
      anon_ids = anon_ids + 1
    }
  }
  assert_eq(anon_ids, 2)
}

///|
/// R12：导出按确定性遍历序，每个 raw oid 仅首个持有者使用非空
/// style.sketch_oid，同 oid 后续节点回落派生 UUID sketch_uuid(board:id)；
/// 输出归档内全部 do_objectID 唯一。
test "R12: 导出重复 oid 仅首个用 raw oid 其余回落派生 UUID" {
  let r1 = sk_test_rect_layer("SAME", "First", 0.0, 0.0, 40.0, 20.0)
  let r2 = sk_test_rect_layer("SAME", "Second", 0.0, 30.0, 40.0, 20.0)
  let r3 = sk_test_rect_layer("OWN", "Third", 0.0, 60.0, 40.0, 20.0)
  let archive = sk_test_archive_custom(r1 + "," + r2 + "," + r3, [])
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let first = match sk_find_node_by_name(doc, "First") {
    Some(n) => n
    None => fail("缺 First")
  }
  let second = match sk_find_node_by_name(doc, "Second") {
    Some(n) => n
    None => fail("缺 Second")
  }
  // 克隆/新建无 provenance 节点（sketch_oid=""）保持派生 UUID
  let plain = {
    ..Node::make("plain_node", Rect),
    name: "Plain",
    width: Fixed(20.0),
    height: Fixed(20.0),
    x: Fixed(0.0),
    y: Fixed(90.0),
  }
  let _ = doc.insert_node(plain, doc.root_id)
  let exported = match sketch_export(imported.project) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  let first_layer = match sk_test_exported_layer(exported.bytes, "First") {
    Some(j) => j
    None => fail("导出缺 First")
  }
  let second_layer = match sk_test_exported_layer(exported.bytes, "Second") {
    Some(j) => j
    None => fail("导出缺 Second")
  }
  let third_layer = match sk_test_exported_layer(exported.bytes, "Third") {
    Some(j) => j
    None => fail("导出缺 Third")
  }
  let plain_layer = match sk_test_exported_layer(exported.bytes, "Plain") {
    Some(j) => j
    None => fail("导出缺 Plain")
  }
  assert_eq(sk_jstr(first_layer, "do_objectID"), "SAME")
  assert_eq(
    sk_jstr(second_layer, "do_objectID"),
    sketch_uuid("sk_board_0:" + second.id),
  )
  assert_true(sk_jstr(second_layer, "do_objectID") != "SAME")
  assert_eq(sk_jstr(third_layer, "do_objectID"), "OWN")
  assert_eq(
    sk_jstr(plain_layer, "do_objectID"),
    sketch_uuid("sk_board_0:plain_node"),
  )
  // 整个页面 do_objectID 唯一
  let arch = match SketchArchive::open(exported.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let seen : Map[String, Bool] = Map([])
  assert_true(sk_test_collect_unique_oids(arch, seen))
}

///|
/// 递归收集归档全部 page 层 do_objectID，返回是否唯一（重复即 false）。
fn sk_test_collect_unique_oids(
  arch : SketchArchive,
  seen : Map[String, Bool],
) -> Bool {
  for name in arch.names.iter() {
    if name.has_prefix("pages/") {
      match arch.json(name) {
        Ok(page) =>
          if !sk_test_unique_oids_walk(page, seen) {
            return false
          }
        Err(_) => ()
      }
    }
  }
  true
}

///|
fn sk_test_unique_oids_walk(
  j : @json.Json,
  seen : Map[String, Bool],
) -> Bool {
  let oid = sk_jstr(j, "do_objectID")
  if oid != "" {
    if seen.get(oid) is Some(_) {
      return false
    }
    seen.set(oid, true)
  }
  for child in sk_jarr(j, "layers").iter() {
    if !sk_test_unique_oids_walk(child, seen) {
      return false
    }
  }
  true
}

///|
/// R12：固定 fixture 经 E1(import)→export→reimport→export 两轮后，
/// do_objectID 排序多重集相等且包含原 raw oid（幂等）。
test "R12: 两轮导出/重导入 do_objectID 多重集相等" {
  let rect = sk_test_rect_layer("RID", "Box", 20.0, 30.0, 80.0, 40.0)
  let oval = sk_test_oval_layer("OID", "Pill", 120.0, 60.0)
  let group = sk_test_group_layer(
    "GID",
    "Grp",
    0.0,
    100.0,
    200.0,
    80.0,
    "",
    [
      sk_test_rect_layer("CID", "Child", 0.0, 0.0, 30.0, 30.0),
      sk_test_oval_layer("OCH", "Dot", 30.0, 30.0),
    ],
  )
  let archive = sk_test_archive_custom(rect + "," + oval + "," + group, [])
  let imp1 = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("首次导入失败：" + e)
  }
  let exp1 = match sketch_export(imp1.project) {
    Ok(r) => r
    Err(e) => fail("首次导出失败：" + e)
  }
  let imp2 = match sketch_import(exp1.bytes) {
    Ok(r) => r
    Err(e) => fail("回读导入失败：" + e)
  }
  let exp2 = match sketch_export(imp2.project) {
    Ok(r) => r
    Err(e) => fail("二次导出失败：" + e)
  }
  let ids1 = sk_test_sorted_oids(exp1.bytes)
  let ids2 = sk_test_sorted_oids(exp2.bytes)
  assert_eq(ids1.length(), ids2.length(), msg=ids1.join(",") + " vs " + ids2.join(","))
  for i in 0..<ids1.length() {
    assert_eq(ids1[i], ids2[i], msg=ids1.join(",") + " vs " + ids2.join(","))
  }
  let joined = ids2.join(",")
  for raw in ["RID", "OID", "GID", "CID", "OCH"].iter() {
    assert_true(joined.contains(raw + ","), msg=joined)
  }
  // 同一 Project 重复导出字节稳定
  let exp1b = match sketch_export(imp1.project) {
    Ok(r) => r
    Err(e) => fail(e)
  }
  assert_eq(
    @base64.encode(exp1.bytes.exact_view()),
    @base64.encode(exp1b.bytes.exact_view()),
  )
}

///|
fn sk_test_sorted_oids(bytes : Bytes) -> Array[String] {
  let arch = match SketchArchive::open(bytes) {
    Ok(a) => a
    Err(_) => return []
  }
  let out : Array[String] = []
  for name in arch.names.iter() {
    if name.has_prefix("pages/") {
      match arch.json(name) {
        Ok(page) => sk_test_collect_oids_walk(page, out)
        Err(_) => ()
      }
    }
  }
  let n = out.length()
  for a in 0..<n {
    for b in 0..<(n - 1 - a) {
      if out[b] > out[b + 1] {
        let tmp = out[b]
        out[b] = out[b + 1]
        out[b + 1] = tmp
      }
    }
  }
  out
}

///|
fn sk_test_collect_oids_walk(j : @json.Json, out : Array[String]) -> Unit {
  let oid = sk_jstr(j, "do_objectID")
  if oid != "" {
    out.push(oid)
  }
  for child in sk_jarr(j, "layers").iter() {
    sk_test_collect_oids_walk(child, out)
  }
}

///|
/// R12：w≠h oval（含 shapeGroup 单 oval primitive）导入 provenance
/// source_class="oval"；导出按 shapePath 时上报 sketch_oval_as_shape_path。
/// w==h 正圆导出 _class=oval 不报；shapeGroup 单 rectangle 不报。
test "R12: w≠h oval（含 shapeGroup 单 oval）导出 shapePath 上报 sketch_oval_as_shape_path" {
  let oval = sk_test_oval_layer("OVW", "Pill", 200.0, 100.0)
  let dot = sk_test_oval_layer("OVS", "Dot", 100.0, 100.0)
  let inner_oval = "{\"_class\":\"oval\",\"do_objectID\":\"SGOC\",\"name\":\"OvalInner\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":160,\"height\":80},\"style\":{\"_class\":\"style\",\"fills\":[],\"borders\":[]}}"
  let group_oval = "{\"_class\":\"shapeGroup\",\"do_objectID\":\"SGO1\",\"name\":\"GroupOval\",\"frame\":{\"_class\":\"rect\",\"x\":10,\"y\":200,\"width\":160,\"height\":80},\"layers\":[" +
    inner_oval +
    "],\"style\":{\"_class\":\"style\",\"fills\":[{\"_class\":\"fill\",\"isEnabled\":true,\"fillType\":0,\"color\":" +
    sk_test_color(0.0, 0.8, 0.2) +
    "}],\"borders\":[]}}"
  let group_rect = "{\"_class\":\"shapeGroup\",\"do_objectID\":\"SGR1\",\"name\":\"GroupRect\",\"frame\":{\"_class\":\"rect\",\"x\":200,\"y\":200,\"width\":100,\"height\":100},\"layers\":[" +
    sk_test_rect_layer("SGRC", "RectInner", 0.0, 0.0, 100.0, 100.0) +
    "],\"style\":{\"_class\":\"style\",\"fills\":[{\"_class\":\"fill\",\"isEnabled\":true,\"fillType\":0,\"color\":" +
    sk_test_color(0.2, 0.4, 1.0) +
    "}],\"borders\":[]}}"
  let archive = sk_test_archive_custom(
    oval + "," + dot + "," + group_oval + "," + group_rect,
    [],
  )
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_false(
    sk_test_has_lossy(imported.lossy, "sketch_oval_as_shape_path"),
    msg=imported.lossy.join(" | "),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let pill = match sk_find_node_by_name(doc, "Pill") {
    Some(n) => n
    None => fail("缺 Pill")
  }
  assert_eq(pill.style.source_class, "oval")
  assert_eq(pill.style.sketch_oid, "OVW")
  assert_eq(pill.style.path_frame_w, 200.0)
  assert_eq(pill.style.path_frame_h, 100.0)
  let goval = match sk_find_node_by_name(doc, "GroupOval") {
    Some(n) => n
    None => fail("缺 GroupOval")
  }
  assert_eq(goval.style.source_class, "oval")
  assert_eq(goval.style.sketch_oid, "SGO1")
  assert_true(goval.style.path != "")
  assert_eq(goval.style.path_frame_w, 160.0)
  assert_eq(goval.style.path_frame_h, 80.0)
  let grect = match sk_find_node_by_name(doc, "GroupRect") {
    Some(n) => n
    None => fail("缺 GroupRect")
  }
  assert_eq(grect.style.source_class, "rectangle")
  assert_eq(grect.style.path, "")
  let grect_node = match sk_find_node_by_name(doc, "GroupRect") {
    Some(n) => n
    None => fail("缺 GroupRect")
  }
  assert_eq(grect_node.style.path_frame_w, 0.0)
  let dot_node = match sk_find_node_by_name(doc, "Dot") {
    Some(n) => n
    None => fail("缺 Dot")
  }
  assert_eq(dot_node.style.source_class, "oval")
  assert_eq(dot_node.style.path, "")
  assert_eq(dot_node.style.path_frame_w, 0.0)
  // 导出：w≠h 单 oval 与 shapeGroup 单 oval 均走 shapePath 并上报 lossy
  let exported = match sketch_export(imported.project) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  assert_true(
    sk_test_has_lossy(exported.lossy, "sketch_oval_as_shape_path: Pill"),
    msg=exported.lossy.join(" | "),
  )
  assert_true(
    sk_test_has_lossy(exported.lossy, "sketch_oval_as_shape_path: GroupOval"),
    msg=exported.lossy.join(" | "),
  )
  assert_false(
    sk_test_has_lossy(exported.lossy, "sketch_oval_as_shape_path: Dot"),
    msg=exported.lossy.join(" | "),
  )
  assert_false(
    sk_test_has_lossy(exported.lossy, "sketch_oval_as_shape_path: GroupRect"),
    msg=exported.lossy.join(" | "),
  )
  assert_eq(sk_test_count_lossy(exported.lossy, "sketch_oval_as_shape_path"), 2)
  let pill_layer = match sk_test_exported_layer(exported.bytes, "Pill") {
    Some(j) => j
    None => fail("导出缺 Pill")
  }
  assert_eq(sk_jclass(pill_layer), "shapePath")
  let goval_layer = match sk_test_exported_layer(exported.bytes, "GroupOval") {
    Some(j) => j
    None => fail("导出缺 GroupOval")
  }
  assert_eq(sk_jclass(goval_layer), "shapePath")
  let dot_layer = match sk_test_exported_layer(exported.bytes, "Dot") {
    Some(j) => j
    None => fail("导出缺 Dot")
  }
  assert_eq(sk_jclass(dot_layer), "oval")
  let grect_layer = match sk_test_exported_layer(exported.bytes, "GroupRect") {
    Some(j) => j
    None => fail("导出缺 GroupRect")
  }
  assert_eq(sk_jclass(grect_layer), "rectangle")
}

///|
/// R12：symbol 展开克隆无 sketch_oid/source_class；克隆不参与 duplicate
/// 统计（原稿层与克隆同 do_objectID 不报 duplicate）；克隆 path 节点写
/// 导入后尺寸 path_frame；lossy 仅定义点摊平 1 条。
test "R12: symbol 展开克隆无 sketch_oid、不参与 duplicate 且 lossy 仅 1 条" {
  let sp_points = "[" +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0, 0}\"}," +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{1, 0}\"}," +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{1, 1}\"}" +
    "]"
  let shape = "{\"_class\":\"shapePath\",\"do_objectID\":\"SHP1\",\"name\":\"Shape\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":24,\"width\":100,\"height\":24},\"isClosed\":true,\"points\":" +
    sp_points +
    ",\"style\":{\"_class\":\"style\",\"fills\":[],\"borders\":[]}}"
  let master = sk_test_symbol_master(
    "M_DUP",
    "DUP",
    "Dup Master",
    0.0,
    0.0,
    100.0,
    48.0,
    "",
    [sk_test_symbol_text("TXT1", "Master Text", 0.0, 0.0, 80.0, 24.0, 12.0, "Cloned"), shape],
  )
  let inst = sk_test_symbol_instance(
    "INST_D",
    "DUP",
    "Dup Instance",
    100.0,
    100.0,
    50.0,
    24.0,
    ",\"scale\":0.5",
  )
  let orig = sk_test_rect_layer("ORIG1", "Original", 0.0, 0.0, 40.0, 20.0)
  let data = sk_test_symbol_archive([master], [orig, inst], false)
  let imported = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_false(
    sk_test_has_lossy(imported.lossy, "sketch_duplicate_oid"),
    msg=imported.lossy.join(" | "),
  )
  let screen = imported.project.artboards.get("sk_board_0").unwrap()
  let orig_node = match sk_find_node_by_name(screen.doc, "Original") {
    Some(n) => n
    None => fail("缺 Original")
  }
  assert_eq(orig_node.style.sketch_oid, "ORIG1")
  assert_eq(orig_node.style.source_class, "rectangle")
  // 定义点原稿子层（sk_board_1）带 raw oid（TXT1），与实例克隆同 oid；
  // 只有原稿层计数（=1），克隆不参与 → 不报 duplicate。
  let defs_board = imported.project.artboards.get("sk_board_1").unwrap()
  let def_text = match sk_find_node_by_name(defs_board.doc, "Master Text") {
    Some(n) => n
    None => fail("缺定义点文本")
  }
  assert_eq(def_text.style.sketch_oid, "TXT1")
  assert_eq(def_text.style.source_class, "text")
  let mut clone_text : Node? = None
  let mut clone_shape : Node? = None
  for id in screen.doc.nodes.keys() {
    match screen.doc.nodes.get(id) {
      Some(n) =>
        if n.text == "Cloned" {
          clone_text = Some(n)
        } else if n.name == "Shape" {
          clone_shape = Some(n)
        }
      None => ()
    }
  }
  let ct = match clone_text {
    Some(n) => n
    None => fail("缺克隆文本")
  }
  assert_eq(ct.style.sketch_oid, "")
  assert_eq(ct.style.source_class, "")
  let cs = match clone_shape {
    Some(n) => n
    None => fail("缺克隆 shapePath")
  }
  assert_eq(cs.style.sketch_oid, "")
  assert_eq(cs.style.source_class, "")
  assert_true(cs.style.path != "")
  // 实例 scale 0.5：节点尺寸 50×12，path_frame 为导入后尺寸
  assert_eq(node_w(cs), 50.0)
  assert_eq(node_h(cs), 12.0)
  assert_eq(cs.style.path_frame_w, 50.0)
  assert_eq(cs.style.path_frame_h, 12.0)
  // 仅定义点摊平一条 lossy（无 duplicate/尺寸/缺失）
  assert_eq(imported.lossy.length(), 1, msg=imported.lossy.length().to_string() + ":" + imported.lossy.join(" | "))
  assert_eq(imported.lossy[0], "sketch_symbol_flattened: Dup Master")
}

///|
/// R12：sketch_patch 按 raw sketch_oid 匹配（候选 sketch_oid 不匹配时在
/// base 族未消费节点中按分配次序取下一个）；未命中回退旧分配逻辑；
/// 同 oid 多节点保持 sk_dup1/sk_dup1_1 确定性分配顺序，回写保留原 oid。
test "R12: sketch_patch 按 raw sketch_oid 匹配且重复 oid 保持 sk_dup1/sk_dup1_1 分配顺序" {
  let t1 = sk_test_symbol_text("DUP1", "First", 0.0, 0.0, 100.0, 24.0, 16.0, "One")
  let t2 = sk_test_symbol_text("DUP1", "Second", 0.0, 30.0, 100.0, 24.0, 16.0, "Two")
  let data = sk_test_archive_custom(t1 + "," + t2, [])
  // Part A：默认（两节点均带 DUP1 provenance）→ 依序 sk_dup1/sk_dup1_1
  let imp_a = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc_a = imp_a.project.artboards.get("sk_board_0").unwrap().doc
  assert_eq(doc_a.nodes.get("sk_dup1").unwrap().style.sketch_oid, "DUP1")
  assert_eq(doc_a.nodes.get("sk_dup1_1").unwrap().style.sketch_oid, "DUP1")
  let _ = doc_a.update_node("sk_dup1", fn(n) { { ..n, text: "A1", } })
  let _ = doc_a.update_node("sk_dup1_1", fn(n) { { ..n, text: "A2", } })
  let patched_a = match sketch_patch_export(data, imp_a.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let again_a = match sketch_import(patched_a.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let doc_a2 = again_a.project.artboards.get("sk_board_0").unwrap().doc
  assert_true(sk_find_text(doc_a2, "A1"))
  assert_true(sk_find_text(doc_a2, "A2"))
  let arch_a = match SketchArchive::open(patched_a.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let pg_a = match arch_a.json("pages/PAGE1.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let l1 = match sk_test_json_layer(pg_a, "DUP1") {
    Some(j) => j
    None => fail("缺 DUP1")
  }
  assert_eq(sk_jstr(l1, "name"), "First")
  let text_doc_a2 = again_a.project.artboards.get("sk_board_0").unwrap()
  let nfirst = match sk_find_node_by_name(text_doc_a2.doc, "First") {
    Some(n) => n
    None => fail("缺 First")
  }
  assert_eq(nfirst.text, "A1")
  let nsecond = match sk_find_node_by_name(text_doc_a2.doc, "Second") {
    Some(n) => n
    None => fail("缺 Second")
  }
  assert_eq(nsecond.text, "A2")
  // Part B：候选 sk_dup1 的 provenance 为空（克隆/失配），sk_dup1_1 仍为
  // DUP1 → 第一层跳过 sk_dup1，按同 base 族未消费顺序命中 sk_dup1_1
  let imp_b = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc_b = imp_b.project.artboards.get("sk_board_0").unwrap().doc
  let _ = doc_b.update_node("sk_dup1", fn(n) {
    { ..n, style: { ..n.style, sketch_oid: "" } }
  })
  let _ = doc_b.update_node("sk_dup1_1", fn(n) { { ..n, text: "Matched", } })
  let patched_b = match sketch_patch_export(data, imp_b.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  // 第一层命中 sk_dup1_1（name=Second, text=Matched）；第二层无未消费候选
  // → 回退 allocate_id 得 sk_dup1_2（不在文档）→ 原稿第二层计 removed
  assert_eq(patched_b.removed, 1, msg=patched_b.lossy.join(" | "))
  let arch_b = match SketchArchive::open(patched_b.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let pg_b = match arch_b.json("pages/PAGE1.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let lb = match sk_test_json_layer(pg_b, "DUP1") {
    Some(j) => j
    None => fail("补丁后缺 DUP1")
  }
  assert_eq(sk_jstr(lb, "name"), "Second")
  let again_b = match sketch_import(patched_b.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  assert_true(sk_find_text(again_b.project.artboards.get("sk_board_0").unwrap().doc, "Matched"))
  // Part C：全部无 provenance（旧文档）→ 回退旧 allocate_id 次序 First→sk_dup1、Second→sk_dup1_1
  let imp_c = match sketch_import(data) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc_c = imp_c.project.artboards.get("sk_board_0").unwrap().doc
  let _ = doc_c.update_node("sk_dup1", fn(n) {
    { ..n, text: "Old1", style: { ..n.style, sketch_oid: "" } }
  })
  let _ = doc_c.update_node("sk_dup1_1", fn(n) {
    { ..n, text: "Old2", style: { ..n.style, sketch_oid: "" } }
  })
  let patched_c = match sketch_patch_export(data, imp_c.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_eq(patched_c.removed, 0)
  let arch_c = match SketchArchive::open(patched_c.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let pg_c = match arch_c.json("pages/PAGE1.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let lc1 = match sk_test_json_layer(pg_c, "DUP1") {
    Some(j) => j
    None => fail("补丁后缺 DUP1")
  }
  assert_eq(sk_jstr(lc1, "name"), "First")
  // 两文本在补丁后的页面里按序保留（旧逻辑回写）
  let again_c = match sketch_import(patched_c.bytes) {
    Ok(r) => r
    Err(e) => fail("再导入失败：" + e)
  }
  let doc_c2 = again_c.project.artboards.get("sk_board_0").unwrap().doc
  let cfirst = match sk_find_node_by_name(doc_c2, "First") {
    Some(n) => n
    None => fail("缺 First")
  }
  assert_eq(cfirst.text, "Old1")
  let csecond = match sk_find_node_by_name(doc_c2, "Second") {
    Some(n) => n
    None => fail("缺 Second")
  }
  assert_eq(csecond.text, "Old2")
}

///|
/// R12：导入 shapePath 改宽后导出 points 随 resolved 缩放（authored 不改写）；
/// 未改尺寸节点 patch 不误判 changed / 不报 baseline_unknown；改宽后 patch
/// 写回 resolved 坐标（x 轴按 200/100 缩放）。
test "R12: 导入 shapePath 改宽后导出 points 随 resolved 缩放且未改节点 patch 不误判 changed" {
  let points = "[" +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":3,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0, 0}\"}," +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":4,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{1, 0}\"}," +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{1, 1}\"}" +
    "]"
  let layer = "{\"_class\":\"shapePath\",\"do_objectID\":\"SPW\",\"name\":\"WidePath\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":50},\"isClosed\":true,\"points\":" +
    points +
    ",\"style\":{\"_class\":\"style\",\"fills\":[{\"_class\":\"fill\",\"isEnabled\":true,\"fillType\":0,\"color\":" +
    sk_test_color(0.0, 0.8, 0.2) +
    "}],\"borders\":[]}}"
  let archive = sk_test_archive_custom(layer, [])
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let n0 = match sk_find_node_by_name(doc, "WidePath") {
    Some(n) => n
    None => fail("缺 WidePath")
  }
  assert_eq(n0.style.path, "M 0 0 L 100 0 L 100 50 Z")
  assert_eq(n0.style.path_frame_w, 100.0)
  assert_eq(n0.style.path_frame_h, 50.0)
  assert_eq(node_w(n0), 100.0)
  assert_eq(node_h(n0), 50.0)
  // 未改尺寸 patch：points 不重写（含点级 cornerRadius 3/4 原样），不报
  // point_radius_lost / baseline_unknown。
  let patched0 = match sketch_patch_export(archive, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_false(
    sk_test_has_lossy(patched0.lossy, "sketch_patch_point_radius_lost"),
    msg=patched0.lossy.join(" | "),
  )
  assert_false(
    sk_test_has_lossy(patched0.lossy, "sketch_patch_baseline_unknown"),
    msg=patched0.lossy.join(" | "),
  )
  let arch0 = match SketchArchive::open(patched0.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let pg0 = match arch0.json("pages/PAGE1.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let l0 = match sk_test_json_layer(pg0, "SPW") {
    Some(j) => j
    None => fail("补丁后缺 SPW")
  }
  let pts0 = sk_jarr(l0, "points")
  assert_eq(pts0.length(), 3)
  assert_eq(sk_jnum(pts0[0], "cornerRadius", fallback=0.0), 3.0)
  assert_eq(sk_jnum(pts0[1], "cornerRadius", fallback=0.0), 4.0)
  // 改宽 100→200：authored path 不变、path_frame 不变
  match
    imported.project.edit_node(
      artboard="sk_board_0",
      node_id=n0.id,
      kvs=[("w", "200")],
    ) {
    Ok(_) => ()
    Err(e) => fail("改宽失败：" + e)
  }
  let n1 = match sk_find_node_by_name(doc, "WidePath") {
    Some(n) => n
    None => fail("缺 WidePath")
  }
  assert_eq(n1.style.path, "M 0 0 L 100 0 L 100 50 Z")
  assert_eq(n1.style.path_frame_w, 100.0)
  assert_eq(n1.style.path_frame_h, 50.0)
  assert_eq(node_w(n1), 200.0)
  // 导出：points 随 resolved 缩放：终点 x 200 / 200 = 1，y 50 / 50 = 1
  let exported = match sketch_export(imported.project) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  let layer_exp = match sk_test_exported_layer(exported.bytes, "WidePath") {
    Some(j) => j
    None => fail("导出缺 WidePath")
  }
  assert_eq(sk_jclass(layer_exp), "shapePath")
  let pts = sk_jarr(layer_exp, "points")
  assert_eq(pts.length(), 3)
  assert_eq(sk_jstr(pts[0], "point"), "{0, 0}")
  assert_eq(sk_jstr(pts[1], "point"), "{1, 0}")
  assert_eq(sk_jstr(pts[2], "point"), "{1, 1}")
  let fr = match sk_jobj(layer_exp, "frame") {
    Some(f) => f
    None => fail("缺 frame")
  }
  assert_eq(sk_jnum(fr, "width", fallback=-1.0), 200.0)
  assert_eq(sk_jnum(fr, "height", fallback=-1.0), 50.0)
  // 改宽后 patch：resolved 与 baseline 按 rw/lfw、rh/lfh 缩放的 baseline
  // 一致 → 判 unchanged，不报 point_radius_lost / baseline_unknown。
  let patched1 = match sketch_patch_export(archive, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_false(
    sk_test_has_lossy(patched1.lossy, "sketch_patch_point_radius_lost"),
    msg=patched1.lossy.join(" | "),
  )
  assert_false(
    sk_test_has_lossy(patched1.lossy, "sketch_patch_baseline_unknown"),
    msg=patched1.lossy.join(" | "),
  )
  let arch1 = match SketchArchive::open(patched1.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let pg1 = match arch1.json("pages/PAGE1.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let l1 = match sk_test_json_layer(pg1, "SPW") {
    Some(j) => j
    None => fail("补丁后缺 SPW")
  }
  assert_eq(sk_jnum(sk_jobj(l1, "frame").unwrap(), "width", fallback=-1.0), 200.0)
  // 改宽后同批写 path（edit_node 把 path_frame 重置为最终 Fixed 尺寸
  // 200×50）：authored 即 resolved，points 归一化保持 1,0
  match
    imported.project.edit_node(
      artboard="sk_board_0",
      node_id=n0.id,
      kvs=[("path", "M 0 0 L 200 0 L 200 50 Z")],
    ) {
    Ok(_) => ()
    Err(e) => fail("改 path 失败：" + e)
  }
  let patched2 = match sketch_patch_export(archive, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch2 = match SketchArchive::open(patched2.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let pg2 = match arch2.json("pages/PAGE1.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let l2 = match sk_test_json_layer(pg2, "SPW") {
    Some(j) => j
    None => fail("补丁后缺 SPW")
  }
  let pts2 = sk_jarr(l2, "points")
  assert_eq(pts2.length(), 3)
  assert_eq(sk_jstr(pts2[1], "point"), "{1, 0}")
}

///|
/// R12：复合 shapeGroup 退化（path_geometry_ok 失败）只报
/// sketch_path_degenerate_frame 单键，不再追加 sketch_shape_unsupported。
test "R12: shapeGroup 复合退化只报 sketch_path_degenerate_frame 单键" {
  // 两个子路径均为单点轮廓：子路径可建但向量长度 0（退化）
  let dot1 = "{\"_class\":\"shapePath\",\"do_objectID\":\"DG1\",\"name\":\"D1\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"isClosed\":true,\"points\":[{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.5, 0.5}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.5, 0.5}\"}]}"
  let dot2 = "{\"_class\":\"shapePath\",\"do_objectID\":\"DG2\",\"name\":\"D2\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"isClosed\":true,\"points\":[{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.25, 0.25}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.25, 0.25}\"}]}"
  let group = "{\"_class\":\"shapeGroup\",\"do_objectID\":\"DGSG\",\"name\":\"DegGroup\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"layers\":[" +
    dot1 +
    "," +
    dot2 +
    "],\"style\":{\"_class\":\"style\",\"fills\":[{\"_class\":\"fill\",\"isEnabled\":true,\"fillType\":0,\"color\":" +
    sk_test_color(0.0, 0.8, 0.2) +
    "}],\"borders\":[]}}"
  let archive = sk_test_archive_custom(group, [])
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(
    imported.lossy.length(),
    1,
    msg=imported.lossy.join(" | "),
  )
  assert_eq(imported.lossy[0], "sketch_path_degenerate_frame: DegGroup")
  assert_false(
    sk_test_has_lossy(imported.lossy, "sketch_shape_unsupported"),
    msg=imported.lossy.join(" | "),
  )
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = match sk_find_node_by_name(doc, "DegGroup") {
    Some(n) => n
    None => fail("缺 DegGroup")
  }
  assert_eq(node.style.path, "")
  match node.kind {
    Rect => ()
    _ => fail("退化 shapeGroup 应落 Rect 占位")
  }
}

///|
/// R11/TEST（R12 联动）：正 frame（100×100）退化 shapePath 丢 path 落 Rect，
/// 完整 lossy 键集合恰为 sketch_path_degenerate_frame 单键（不含
/// sketch_shape_unsupported）。
test "R11/TEST: 正 frame 退化 shapePath 丢 path 且只报 sketch_path_degenerate_frame" {
  let single = "{\"_class\":\"shapePath\",\"do_objectID\":\"PTS1\",\"name\":\"SinglePoint\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"isClosed\":false,\"points\":[{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.5, 0.5}\"}],\"style\":{\"_class\":\"style\",\"fills\":[],\"borders\":[]}}"
  let zero = "{\"_class\":\"shapePath\",\"do_objectID\":\"PZL1\",\"name\":\"ZeroLen\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"isClosed\":false,\"points\":[{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.2, 0.3}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.2, 0.3}\"}],\"style\":{\"_class\":\"style\",\"fills\":[],\"borders\":[]}}"
  let archive = sk_test_archive_custom(single + "," + zero, [])
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(imported.lossy.length(), 2, msg=imported.lossy.join(" | "))
  assert_eq(imported.lossy[0], "sketch_path_degenerate_frame: SinglePoint")
  assert_eq(imported.lossy[1], "sketch_path_degenerate_frame: ZeroLen")
  assert_false(sk_test_has_lossy(imported.lossy, "sketch_shape_unsupported"))
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let ns = match sk_find_node_by_name(doc, "SinglePoint") {
    Some(n) => n
    None => fail("缺 SinglePoint")
  }
  assert_eq(ns.style.path, "")
  assert_eq(node_w(ns), 100.0)
  assert_eq(node_h(ns), 100.0)
  let nz = match sk_find_node_by_name(doc, "ZeroLen") {
    Some(n) => n
    None => fail("缺 ZeroLen")
  }
  assert_eq(nz.style.path, "")
}

///|
/// R11/TEST：正 frame 复合 shapeGroup 退化只报 sketch_path_degenerate_frame
/// 单键（不含 sketch_shape_unsupported）。
test "R11/TEST: 正 frame 复合 shapeGroup 退化只报单键" {
  let z1 = "{\"_class\":\"shapePath\",\"do_objectID\":\"Z1\",\"name\":\"Z1\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"isClosed\":true,\"points\":[{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.5, 0.5}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.5, 0.5}\"}]}"
  let z2 = "{\"_class\":\"shapePath\",\"do_objectID\":\"Z2\",\"name\":\"Z2\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"isClosed\":false,\"points\":[{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.1, 0.1}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.1, 0.1}\"}]}"
  let group = "{\"_class\":\"shapeGroup\",\"do_objectID\":\"ZGRP\",\"name\":\"ZeroGroup\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"layers\":[" +
    z1 +
    "," +
    z2 +
    "],\"style\":{\"_class\":\"style\",\"fills\":[{\"_class\":\"fill\",\"isEnabled\":true,\"fillType\":0,\"color\":" +
    sk_test_color(0.2, 0.4, 1.0) +
    "}],\"borders\":[]}}"
  let archive = sk_test_archive_custom(group, [])
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  assert_eq(imported.lossy.length(), 1, msg=imported.lossy.join(" | "))
  assert_eq(imported.lossy[0], "sketch_path_degenerate_frame: ZeroGroup")
  assert_false(sk_test_has_lossy(imported.lossy, "sketch_shape_unsupported"))
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = match sk_find_node_by_name(doc, "ZeroGroup") {
    Some(n) => n
    None => fail("缺 ZeroGroup")
  }
  assert_eq(node.style.path, "")
  assert_eq(node.style.source_class, "shapeGroup")
  assert_eq(node.style.sketch_oid, "ZGRP")
}

///|
/// R12：原稿层 provenance 语义矩阵：text→"text"、bitmap→"image"、
/// group→"group"、line→"shapePath"、复合 shapeGroup→"shapeGroup"；
/// 匿名层 sketch_oid 为空；path 节点 path_frame=导入尺寸，非 path 节点 0/0。
test "R12: 原稿层 provenance source_class 语义与匿名层 sketch_oid 为空" {
  let text = sk_test_symbol_text("PT1", "ProvText", 0.0, 0.0, 80.0, 20.0, 12.0, "Hi")
  let bitmap = "{\"_class\":\"bitmap\",\"do_objectID\":\"PB1\",\"name\":\"ProvPic\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":30,\"width\":16,\"height\":16},\"image\":{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImageData\",\"_ref\":\"images/pic.png\"}}"
  let group = sk_test_group_layer(
    "PG1",
    "ProvGroup",
    0.0,
    60.0,
    100.0,
    40.0,
    "",
    [sk_test_rect_layer("PGC", "GroupChild", 0.0, 0.0, 20.0, 20.0)],
  )
  let line = "{\"_class\":\"line\",\"do_objectID\":\"PL1\",\"name\":\"ProvLine\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":120,\"width\":100,\"height\":100},\"isClosed\":false,\"points\":[{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0, 0.5}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{1, 0.5}\"}]}"
  let sp1 = "{\"_class\":\"shapePath\",\"do_objectID\":\"PSG1\",\"name\":\"A\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"isClosed\":true,\"points\":[{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0, 0}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.5, 0}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.5, 0.5}\"}]}"
  let sp2 = "{\"_class\":\"shapePath\",\"do_objectID\":\"PSG2\",\"name\":\"B\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"isClosed\":true,\"points\":[{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.5, 0.5}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{1, 0.5}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{1, 1}\"}]}"
  let sgroup = "{\"_class\":\"shapeGroup\",\"do_objectID\":\"PSG0\",\"name\":\"ProvSG\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":240,\"width\":100,\"height\":100},\"layers\":[" +
    sp1 +
    "," +
    sp2 +
    "],\"style\":{\"_class\":\"style\",\"fills\":[],\"borders\":[]}}"
  let anon = "{\"_class\":\"rectangle\",\"name\":\"AnonRect\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":350,\"width\":20,\"height\":20}}"
  let archive = sk_test_archive_custom(
    text + "," + bitmap + "," + group + "," + line + "," + sgroup + "," + anon,
    [("images/pic.png", sk_test_data_url_bytes(sk_test_png_data_url))],
  )
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let get = fn(name : String) -> Node raise {
    match sk_find_node_by_name(doc, name) {
      Some(n) => n
      None => fail("缺 " + name)
    }
  }
  let tx = get("ProvText")
  assert_eq(tx.style.sketch_oid, "PT1")
  assert_eq(tx.style.source_class, "text")
  assert_eq(tx.style.path_frame_w, 0.0)
  let pic = get("ProvPic")
  assert_eq(pic.style.sketch_oid, "PB1")
  assert_eq(pic.style.source_class, "image")
  let grp = get("ProvGroup")
  assert_eq(grp.style.sketch_oid, "PG1")
  assert_eq(grp.style.source_class, "group")
  let child = get("GroupChild")
  assert_eq(child.style.sketch_oid, "PGC")
  assert_eq(child.style.source_class, "rectangle")
  let ln = get("ProvLine")
  assert_eq(ln.style.sketch_oid, "PL1")
  assert_eq(ln.style.source_class, "shapePath")
  assert_true(ln.style.path != "")
  assert_eq(ln.style.path_frame_w, 100.0)
  assert_eq(ln.style.path_frame_h, 100.0)
  let sg = get("ProvSG")
  assert_eq(sg.style.sketch_oid, "PSG0")
  assert_eq(sg.style.source_class, "shapeGroup")
  assert_true(sg.style.path != "")
  assert_eq(sg.style.path_frame_w, 100.0)
  assert_eq(sg.style.path_frame_h, 100.0)
  let an = get("AnonRect")
  assert_eq(an.style.sketch_oid, "")
  assert_eq(an.style.source_class, "rectangle")
  assert_eq(an.style.path_frame_w, 0.0)
  assert_eq(an.style.path_frame_h, 0.0)
}

///|
/// R12：补丁物化路径（新增/复制节点）复用 raw sketch_oid 时必须回落派生
/// UUID——原稿归档已占用该 oid，补丁输出 do_objectID 仍唯一。
test "R12: 补丁物化复制节点复用 raw oid 回落派生 UUID" {
  let r1 = sk_test_rect_layer("PRID", "Orig", 0.0, 0.0, 40.0, 20.0)
  let archive = sk_test_archive_custom(r1, [])
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  let cop = imported.project.copy_node(
    artboard="sk_board_0",
    node_id="sk_prid",
    new_id="copy_orig",
    dx=10.0,
    dy=10.0,
  )
  assert_true(cop is Ok(_))
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let copy_node = doc.nodes.get("copy_orig").unwrap()
  assert_eq(copy_node.style.sketch_oid, "PRID")
  let patched = match sketch_patch_export(archive, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let pg = match arch.json("pages/PAGE1.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let pg_s = pg.stringify()
  let derived = sketch_uuid("sk_board_0:copy_orig")
  assert_true(pg_s.contains("\"do_objectID\":\"PRID\""), msg=pg_s)
  assert_true(pg_s.contains("\"do_objectID\":\"" + derived + "\""), msg=pg_s)
  let seen : Map[String, Bool] = Map([])
  assert_true(sk_test_collect_unique_oids(arch, seen))
}

///|
/// R12：复合 shapeGroup 改宽后导出与补丁均消费 resolved path（points 按
/// 目标 frame 归一化；子层 frame 跟随；未编辑点不报 radius_lost/baseline_unknown）。
test "R12: shapeGroup 复合路径改宽后导出与补丁随 resolved 缩放" {
  let p1 = "{\"_class\":\"shapePath\",\"do_objectID\":\"GP1\",\"name\":\"P1\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":200,\"height\":250},\"isClosed\":true,\"points\":[{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0, 0}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":2,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.25, 0}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.25, 0.5}\"}]}"
  let p2 = "{\"_class\":\"shapePath\",\"do_objectID\":\"GP2\",\"name\":\"P2\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":200,\"height\":250},\"isClosed\":true,\"points\":[{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.5, 0.5}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.75, 0.5}\"},{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{0.75, 1}\"}]}"
  let group = "{\"_class\":\"shapeGroup\",\"do_objectID\":\"GG1\",\"name\":\"Compound\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":200,\"height\":250},\"layers\":[" +
    p1 +
    "," +
    p2 +
    "],\"style\":{\"_class\":\"style\",\"fills\":[{\"_class\":\"fill\",\"isEnabled\":true,\"fillType\":0,\"color\":" +
    sk_test_color(0.0, 0.8, 0.2) +
    "}],\"borders\":[]}}"
  let archive = sk_test_archive_custom(group, [])
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：" + e)
  }
  // P1 带点级 cornerRadius=2：导入上报 sketch_path_corner_radius（单条）
  assert_eq(imported.lossy.length(), 1, msg=imported.lossy.join(" | "))
  assert_eq(imported.lossy[0], "sketch_path_corner_radius: Compound")
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = match sk_find_node_by_name(doc, "Compound") {
    Some(n) => n
    None => fail("缺 Compound")
  }
  assert_eq(node.style.path_frame_w, 200.0)
  assert_eq(node.style.path_frame_h, 250.0)
  // 改宽 200→400：authored 与 path_frame 不变
  match
    imported.project.edit_node(
      artboard="sk_board_0",
      node_id=node.id,
      kvs=[("w", "400")],
    ) {
    Ok(_) => ()
    Err(e) => fail("改宽失败：" + e)
  }
  let node2 = match sk_find_node_by_name(doc, "Compound") {
    Some(n) => n
    None => fail("缺 Compound")
  }
  assert_eq(node2.style.path, node.style.path)
  assert_eq(node2.style.path_frame_w, 200.0)
  assert_eq(node2.style.path_frame_h, 250.0)
  // 导出：shapeGroup 子层 frame 宽跟随 400，归一化点不变
  let exported = match sketch_export(imported.project) {
    Ok(r) => r
    Err(e) => fail("导出失败：" + e)
  }
  let gl = match sk_test_exported_layer(exported.bytes, "Compound") {
    Some(j) => j
    None => fail("导出缺 Compound")
  }
  assert_eq(sk_jclass(gl), "shapeGroup")
  assert_eq(
    sk_jnum(sk_jobj(gl, "frame").unwrap(), "width", fallback=-1.0),
    400.0,
  )
  let kids = sk_jarr(gl, "layers")
  assert_eq(kids.length(), 2)
  assert_eq(
    sk_jnum(sk_jobj(kids[0], "frame").unwrap(), "width", fallback=-1.0),
    400.0,
  )
  let pts = sk_jarr(kids[0], "points")
  assert_eq(sk_jstr(pts[0], "point"), "{0, 0}")
  assert_eq(sk_jstr(pts[1], "point"), "{0.25, 0}")
  // 补丁：resolved 与按 rw/gfw 缩放的 baseline 一致 → 不误判 changed、
  // 不报 radius_lost / baseline_unknown，子层 frame 跟随 400。
  let patched = match sketch_patch_export(archive, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：" + e)
  }
  assert_false(
    sk_test_has_lossy(patched.lossy, "sketch_patch_point_radius_lost"),
    msg=patched.lossy.join(" | "),
  )
  assert_false(
    sk_test_has_lossy(patched.lossy, "sketch_patch_baseline_unknown"),
    msg=patched.lossy.join(" | "),
  )
  let arch = match SketchArchive::open(patched.bytes) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  let pg = match arch.json("pages/PAGE1.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  let g = match sk_test_json_layer(pg, "GG1") {
    Some(j) => j
    None => fail("补丁后缺 GG1")
  }
  let patched_kids = sk_jarr(g, "layers")
  assert_eq(patched_kids.length(), 2)
  assert_eq(
    sk_jnum(sk_jobj(patched_kids[0], "frame").unwrap(), "width", fallback=-1.0),
    400.0,
  )
  let ppt = sk_jarr(patched_kids[0], "points")
  assert_eq(sk_jnum(ppt[1], "cornerRadius", fallback=0.0), 2.0)
}
