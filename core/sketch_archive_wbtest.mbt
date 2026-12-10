/// Sketch 归档层：ZIP 条目往返、manifest 校验与路径校验。

///|
fn sketch_test_archive() -> Bytes {
  let page = "{\"_class\":\"page\",\"do_objectID\":\"PAGE0001\",\"name\":\"Page 1\",\"layers\":[]}"
  let entries : Array[(String, Bytes)] = [
    ("document.json", @utf8.encode("{\"_class\":\"document\",\"pages\":[]}")),
    ("meta.json", @utf8.encode("{\"version\":123,\"compatibilityVersion\":99}")),
    ("user.json", @utf8.encode("{}")),
    ("pages/PAGE0001.json", @utf8.encode(page)),
  ]
  match sketch_archive_write(entries) {
    Ok(bytes) => bytes
    Err(e) => abort("合成归档失败：" + e)
  }
}

///|
test "sketch_archive: ZIP 往返 + 版本 + JSON 读取" {
  let bytes = sketch_test_archive()
  let archive = match SketchArchive::open(bytes) {
    Ok(a) => a
    Err(e) => fail("打开归档失败：" + e)
  }
  assert_eq(archive.format_version, 123)
  assert_true(archive.has("pages/PAGE0001.json"))
  assert_eq(archive.names.length(), 4)
  let meta = match archive.json("meta.json") {
    Ok(j) => j
    Err(e) => fail(e)
  }
  match meta.value("compatibilityVersion") {
    Some(v) => assert_eq(v.as_number().unwrap(), 99.0)
    None => fail("meta 缺 compatibilityVersion")
  }
  match archive.text("pages/PAGE0001.json") {
    Ok(text) => assert_true(text.contains("Page 1"))
    Err(e) => fail(e)
  }
}

///|
test "sketch_archive: 缺 manifest / 路径穿越被拒绝" {
  let only_page : Array[(String, Bytes)] = [
    ("pages/x.json", @utf8.encode("{}")),
  ]
  match sketch_archive_write(only_page) {
    Ok(bytes) =>
      match SketchArchive::open(bytes) {
        Err(e) => assert_eq(e, "sketch_missing_manifest")
        Ok(_) => fail("缺 manifest 必须拒绝")
      }
    Err(e) => fail(e)
  }
  // 写入侧拒绝路径穿越（读取侧同一校验）
  let evil : Array[(String, Bytes)] = [
    ("document.json", @utf8.encode("{}")),
    ("meta.json", @utf8.encode("{\"version\":123}")),
    ("../evil.json", @utf8.encode("{}")),
  ]
  match sketch_archive_write(evil) {
    Err(e) => assert_true(e.has_prefix("sketch_path_traversal:"))
    Ok(_) => fail("路径穿越必须拒绝")
  }
}

///|
test "sketch_archive: 读取侧拒绝路径穿越条目" {
  let archive = @zip.Archive()
  archive.add("document.json", @utf8.encode("{}").exact_view())
  archive.add("meta.json", @utf8.encode("{\"version\":123}").exact_view())
  archive.add("../evil.json", @utf8.encode("{}").exact_view())
  let bytes = @zip.write(archive) catch {
    _ => abort("构造恶意归档失败")
  }
  match SketchArchive::open(bytes) {
    Err(e) => assert_true(e.has_prefix("sketch_path_traversal:"))
    Ok(_) => fail("读取侧必须拒绝路径穿越")
  }
}

///|
test "sketch_archive: 条目数上限被拒绝" {
  let entries : Array[(String, Bytes)] = [
    ("document.json", @utf8.encode("{}")),
    ("meta.json", @utf8.encode("{\"version\":123}")),
  ]
  // 2049 条目 > SKETCH_MAX_ENTRIES（2048）
  for i in 0..<2047 {
    entries.push(("images/x" + i.to_string() + ".png", @utf8.encode("x")))
  }
  assert_eq(entries.length(), 2049)
  let bytes = match sketch_archive_write(entries) {
    Ok(b) => b
    Err(e) => abort("合成归档失败：" + e)
  }
  match SketchArchive::open(bytes) {
    Err(e) =>
      assert_true(
        e.has_prefix("sketch_zip_error:"),
        msg="条目数上限应落 zip 限额错误：" + e,
      )
    Ok(_) => fail("超过 SKETCH_MAX_ENTRIES 必须拒绝")
  }
}

///|
fn sk_test_nested_json(depth : Int) -> String {
  let mut s = "0"
  for _ in 0..<depth {
    s = "[" + s + "]"
  }
  s
}

///|
test "sketch_archive: JSON 嵌套深度上限（64）" {
  let ok_page = "{\"_class\":\"page\",\"layers\":" +
    sk_test_nested_json(32) +
    "}"
  let deep_page = "{\"_class\":\"page\",\"layers\":" +
    sk_test_nested_json(65) +
    "}"
  let entries : Array[(String, Bytes)] = [
    ("document.json", @utf8.encode("{}")),
    ("meta.json", @utf8.encode("{\"version\":123}")),
    ("pages/ok.json", @utf8.encode(ok_page)),
    ("pages/deep.json", @utf8.encode(deep_page)),
  ]
  let bytes = match sketch_archive_write(entries) {
    Ok(b) => b
    Err(e) => abort("合成归档失败：" + e)
  }
  let archive = match SketchArchive::open(bytes) {
    Ok(a) => a
    Err(e) => fail("归档应可打开：" + e)
  }
  match archive.json("pages/ok.json") {
    Ok(_) => ()
    Err(e) => fail("深度 32 应可解析：" + e)
  }
  match archive.json("pages/deep.json") {
    Err(e) => assert_eq(e, "sketch_invalid_json: pages/deep.json")
    Ok(_) => fail("深度 65 必须拒绝（SKETCH_JSON_DEPTH=64）")
  }
}
