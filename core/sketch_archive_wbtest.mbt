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
