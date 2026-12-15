/// 自由路径（NodeStyle.path）：SVG path ⇄ VecSubpath ⇄ Sketch curvePoint。

///|
fn vec_contains(xs : Array[String], needle : String) -> Bool {
  for x in xs.iter() {
    if x == needle {
      return true
    }
  }
  false
}

///|
fn vec_find_node(doc : Document, name : String) -> Node {
  for id in doc.nodes.keys() {
    let n = doc.nodes.get(id).unwrap()
    if n.name == name {
      return n
    }
  }
  abort("节点未找到：" + name)
}

///|
test "vector: SVG path 相对/平滑/二次命令归一到 MLCZ 且可再解析" {
  let d = "M 10 10 l 10 0 h 5 v 5 q 5 0 5 5 t 5 5 s 5 5 5 0 z"
  let subs = match vec_path_parse(d) {
    Some(v) => v
    None => fail("path 解析失败")
  }
  assert_eq(subs.length(), 1)
  assert_true(subs[0].closed)
  let canon = vec_subpaths_to_d(subs)
  // 相对命令已绝对化、二次曲线已转三次
  assert_true(canon.contains("C "))
  let again = match vec_path_parse(canon) {
    Some(v) => v
    None => fail("规范化 d 再解析失败")
  }
  assert_eq(vec_subpaths_to_d(again), canon)
}

///|
test "vector: 椭圆弧 A 转三次贝塞尔并可结构化导出" {
  let d = "M 100 100 A 50 50 0 0 1 200 100"
  let subs = match vec_path_parse(d) {
    Some(v) => v
    None => fail("圆弧解析失败")
  }
  assert_eq(subs.length(), 1)
  assert_eq(subs[0].segs.length(), 2)
  let canon = vec_subpaths_to_d(subs)
  assert_true(canon.contains("C "))
  let again = match vec_path_parse(canon) {
    Some(v) => v
    None => fail("圆弧规范化再解析失败")
  }
  assert_eq(vec_subpaths_to_d(again), canon)
  // 半圆终点回到 (200,100)，控制点应落在上半圆（y<100）
  let pts = vec_subpath_points(subs[0])
  let last = pts[pts.length() - 1]
  assert_true(last.x > 199.9 && last.x < 200.1)
  assert_true(last.y > 99.9 && last.y < 100.1)
  assert_true(pts[0].has_out)
  assert_true(pts[0].out_y < 100.0)
}

///|
test "vector: 隐式重复命令（裸坐标对）按上一命令解析" {
  let d = "M 0 0 100 0 100 100 Z"
  let subs = match vec_path_parse(d) {
    Some(v) => v
    None => fail("隐式 lineto 解析失败")
  }
  assert_eq(subs.length(), 1)
  assert_eq(subs[0].segs.length(), 2)
  let c = "M 0 0 C 10 0 20 10 20 20 30 30 40 40 50 50"
  let cs = match vec_path_parse(c) {
    Some(v) => v
    None => fail("隐式三次曲线解析失败")
  }
  assert_eq(cs[0].segs.length(), 2)
}

///|
test "vector: path 点集互转保持端点与控制柄" {
  let pts : Array[VecPoint] = [
    {
      x: 0.0,
      y: 125.0,
      in_x: 0.0,
      in_y: 125.0,
      has_in: false,
      out_x: 33.0,
      out_y: -41.0,
      has_out: true,
    },
    {
      x: 100.0,
      y: 125.0,
      in_x: 66.0,
      in_y: -41.0,
      has_in: true,
      out_x: 133.0,
      out_y: 291.0,
      has_out: true,
    },
    {
      x: 200.0,
      y: 125.0,
      in_x: 166.0,
      in_y: 291.0,
      has_in: true,
      out_x: 200.0,
      out_y: 125.0,
      has_out: false,
    },
  ]
  let sub = match vec_subpath_from_points(pts, false) {
    Some(v) => v
    None => fail("点集转路径失败")
  }
  let d = vec_subpaths_to_d([sub])
  let parsed = match vec_path_parse(d) {
    Some(v) => v
    None => fail("往返 d 解析失败")
  }
  let back = vec_subpath_points(parsed[0])
  assert_eq(back.length(), 3)
  assert_true(back[0].has_out)
  assert_true(back[1].has_in)
  assert_true(back[1].has_out)
  assert_true(back[2].has_in)
  assert_true(!back[2].has_out)
}

///|
test "vector: 闭合路径末点回起点不产生重复点" {
  let d = "M 0 0 L 100 0 L 100 100 C 100 120 80 120 60 100 Z"
  let subs = match vec_path_parse(d) {
    Some(v) => v
    None => fail("path 解析失败")
  }
  let pts = vec_subpath_points(subs[0])
  // 末段回到起点附近时合并（这里是 60,100 不回起点，不应误合并）
  assert_eq(pts.length(), 4)
  let square = "M 0 0 L 100 0 L 100 100 L 0 100 Z"
  let sq = match vec_path_parse(square) {
    Some(v) => v
    None => fail("square 解析失败")
  }
  assert_eq(vec_subpath_points(sq[0]).length(), 4)
}

///|
test "vector: 缩放路径保持轮廓语义" {
  let d = "M 0 0 L 10 0 C 12 0 12 5 10 5 Z"
  let scaled = vec_scale_path(d, 2.0, 3.0)
  assert_true(scaled.contains("M 0 0"))
  assert_true(scaled.contains("L 20 0"))
  assert_true(scaled.contains("C 24 0 24 15 20 15"))
}

///|
fn vec_test_shape_path_archive(closed : Bool) -> Bytes {
  let green = sk_test_color(0.0, 1.0, 0.0)
  let points = "[" +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"curveFrom\":\"{0.16666666666666657, -0.16666666666666663}\",\"curveMode\":4,\"curveTo\":\"{0, 0.5}\",\"hasCurveFrom\":true,\"hasCurveTo\":false,\"point\":\"{0, 0.5}\"}," +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"curveFrom\":\"{0.66666666666666652, 1.1666666666666665}\",\"curveMode\":2,\"curveTo\":\"{0.33333333333333343, -0.16666666666666663}\",\"hasCurveFrom\":true,\"hasCurveTo\":true,\"point\":\"{0.5, 0.5}\"}," +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"curveFrom\":\"{1, 0.5}\",\"curveMode\":4,\"curveTo\":\"{0.83333333333333348, 1.1666666666666665}\",\"hasCurveFrom\":false,\"hasCurveTo\":true,\"point\":\"{1, 0.5}\"}" +
    "]"
  let path = "{\"_class\":\"shapePath\",\"do_objectID\":\"PATH1\",\"name\":\"Path\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":200,\"height\":250},\"isClosed\":" +
    (if closed { "true" } else { "false" }) +
    ",\"points\":" +
    points +
    ",\"style\":{\"_class\":\"style\",\"fills\":[{\"_class\":\"fill\",\"isEnabled\":true,\"fillType\":0,\"color\":" +
    green +
    "}],\"borders\":[]}}"
  sk_test_archive_custom(path, [])
}

///|
/// 官方 shape-paths 同构：页面根直接放图层，没有 artboard。
fn vec_test_page_free_path_archive() -> Bytes {
  let green = sk_test_color(0.0, 1.0, 0.0)
  let points = "[" +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":true,\"hasCurveTo\":false,\"curveFrom\":\"{0.2, -0.2}\",\"curveTo\":\"{0, 0.5}\",\"point\":\"{0, 0.5}\"}," +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":true,\"curveFrom\":\"{1, 0.5}\",\"curveTo\":\"{0.8, 1.2}\",\"point\":\"{1, 0.5}\"}" +
    "]"
  let path = "{\"_class\":\"shapePath\",\"do_objectID\":\"FREEPATH\",\"name\":\"FreePath\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":100,\"height\":100},\"isClosed\":false,\"points\":" +
    points +
    ",\"style\":{\"_class\":\"style\",\"fills\":[{\"_class\":\"fill\",\"isEnabled\":true,\"fillType\":0,\"color\":" +
    green +
    "}],\"borders\":[]}}"
  let page = "{\"_class\":\"page\",\"do_objectID\":\"PAGE1\",\"name\":\"Page 1\",\"layers\":[" +
    path +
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
    Err(e) => abort("合成 page sketch 失败：" + e)
  }
}

///|
fn vec_test_shape_group_archive(children : String) -> Bytes {
  let green = sk_test_color(0.0, 1.0, 0.0)
  let group = "{\"_class\":\"shapeGroup\",\"do_objectID\":\"GROUP1\",\"name\":\"Icon\",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":200,\"height\":250},\"booleanOperation\":-1,\"layers\":[" +
    children +
    "],\"style\":{\"_class\":\"style\",\"fills\":[{\"_class\":\"fill\",\"isEnabled\":true,\"fillType\":0,\"color\":" +
    green +
    "}],\"borders\":[]}}"
  sk_test_archive_custom(group, [])
}

///|
fn vec_test_shape_path_child(id : String, x : Double, w : Double, op : Int) -> String {
  let cx = x / 200.0
  let cw = w / 200.0
  let points = "[" +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{" +
    cx.to_string() +
    ", 0.1}\"}," +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{" +
    (cx + cw).to_string() +
    ", 0.1}\"}," +
    "{\"_class\":\"curvePoint\",\"cornerRadius\":0,\"hasCurveFrom\":false,\"hasCurveTo\":false,\"point\":\"{" +
    (cx + cw).to_string() +
    ", 0.9}\"}" +
    "]"
  "{\"_class\":\"shapePath\",\"do_objectID\":\"" +
  id +
  "\",\"name\":\"" +
  id +
  "\",\"booleanOperation\":" +
  op.to_string() +
  ",\"frame\":{\"_class\":\"rect\",\"x\":0,\"y\":0,\"width\":200,\"height\":250},\"isClosed\":false,\"points\":" +
  points +
  ",\"style\":{\"_class\":\"style\",\"fills\":[],\"borders\":[]}}"
}

///|
test "sketch: shapePath 自由路径导入、渲染与导出往返" {
  let archive = vec_test_shape_path_archive(false)
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：\{e}")
  }
  assert_eq(imported.lossy.length(), 0)
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = doc.nodes.get("sk_path1").unwrap()
  assert_eq(
    node.style.path,
    "M 0 125 C 33.3333 -41.6667 66.6667 -41.6667 100 125 C 133.3333 291.6667 166.6667 291.6667 200 125",
  )
  match node.kind {
    Rect => ()
    _ => fail("shapePath 应落 Rect + style.path")
  }
  let svg = render_svg(doc)
  assert_true(svg.contains("<path d=\"M 0 125 C"))
  assert_true(svg.contains("fill=\"#00ff00\""))
  let react = imported.project.export_react()
  assert_true(react.contains("clipPath:'path("))
  let _ = doc.update_node("sk_path1", fn(n) {
    { ..n, style: { ..n.style, stroke: "#000000", stroke_width: 2.0 } }
  })
  let react_stroke = imported.project.export_react()
  assert_true(react_stroke.contains("strokeWidth=\"2\""))
  // 导出再导入：点数/闭合/端点保持
  let exported = match sketch_export(imported.project) {
    Ok(r) => r
    Err(e) => fail("导出失败：\{e}")
  }
  assert_eq(exported.lossy.length(), 0)
  let again = match sketch_import(exported.bytes) {
    Ok(r) => r
    Err(e) => fail("回读失败：\{e}")
  }
  let node2 = vec_find_node(
    again.project.artboards.get("sk_board_0").unwrap().doc,
    "Path",
  )
  let subs = match vec_path_parse(node2.style.path) {
    Some(v) => v
    None => fail("回读路径解析失败")
  }
  assert_eq(subs.length(), 1)
  assert_eq(subs[0].segs.length(), 2)
  assert_true(!subs[0].closed)
  assert_true(node2.style.path.contains("M 0 125"))
}

///|
test "sketch: shapeGroup 多路径并集导入为复合路径且导出可回读" {
  let children = vec_test_shape_path_child("P1", 0.0, 80.0, 0) +
    "," +
    vec_test_shape_path_child("P2", 100.0, 80.0, 0)
  let archive = vec_test_shape_group_archive(children)
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：\{e}")
  }
  assert_eq(imported.lossy.length(), 0)
  let doc = imported.project.artboards.get("sk_board_0").unwrap().doc
  let node = doc.nodes.get("sk_group1").unwrap()
  let subs = match vec_path_parse(node.style.path) {
    Some(v) => v
    None => fail("复合路径解析失败")
  }
  assert_eq(subs.length(), 2)
  let svg = render_svg(doc)
  assert_true(svg.contains("<path d=\"M 0 25 L 80 25"))
  // 导出为 shapeGroup（两个子路径），再导入仍是两条子路径
  let exported = match sketch_export(imported.project) {
    Ok(r) => r
    Err(e) => fail("导出失败：\{e}")
  }
  let again = match sketch_import(exported.bytes) {
    Ok(r) => r
    Err(e) => fail("回读失败：\{e}")
  }
  let node2 = vec_find_node(
    again.project.artboards.get("sk_board_0").unwrap().doc,
    "Icon",
  )
  let subs2 = match vec_path_parse(node2.style.path) {
    Some(v) => v
    None => fail("回读复合路径解析失败")
  }
  assert_eq(subs2.length(), 2)
}

///|
test "sketch: 多子层非并集 shapeGroup 仍按不支持上报" {
  let children = vec_test_shape_path_child("P1", 0.0, 80.0, 1) +
    "," +
    vec_test_shape_path_child("P2", 100.0, 80.0, 0)
  let archive = vec_test_shape_group_archive(children)
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：\{e}")
  }
  assert_true(vec_contains(imported.lossy, "sketch_shape_unsupported: Icon"))
}

///|
test "sketch: 补丁按 style.path 回写 shapePath 点集" {
  let archive = vec_test_shape_path_archive(false)
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：\{e}")
  }
  let ab = imported.project.artboards.get("sk_board_0").unwrap()
  let doc = ab.doc
  let _ = doc.update_node("sk_path1", fn(n) {
    {
      ..n,
      style: {
        ..n.style,
        path: "M 0 0 L 200 0 L 200 250 Z",
      },
    }
  })
  let patched = match sketch_patch_export(archive, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：\{e}")
  }
  assert_eq(patched.lossy.length(), 0)
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("补丁回读失败：\{e}")
  }
  let node = vec_find_node(
    again.project.artboards.get("sk_board_0").unwrap().doc,
    "Path",
  )
  assert_eq(node.style.path, "M 0 0 L 200 0 L 200 250 Z")
  let subs = match vec_path_parse(node.style.path) {
    Some(v) => v
    None => fail("补丁回读路径解析失败")
  }
  assert_true(subs[0].closed)
}

///|
test "sketch: 节点改宽时路径按比例缩放" {
  // update_node 的 w 由 edit.mbt 处理；这里直接验证底层缩放语义，
  // 端到端 w/h 编辑在 CLI 集成测试里覆盖。
  let d = "M 0 0 L 100 0 L 100 100 Z"
  let scaled = vec_scale_path(d, 1.5, 1.0)
  assert_true(scaled.contains("L 150 0"))
  assert_true(scaled.contains("L 150 100"))
}

///|
test "sketch: 复合路径 shapeGroup 补丁逐子路径回写" {
  let children = vec_test_shape_path_child("P1", 0.0, 80.0, 0) +
    "," +
    vec_test_shape_path_child("P2", 100.0, 80.0, 0)
  let archive = vec_test_shape_group_archive(children)
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：\{e}")
  }
  let ab = imported.project.artboards.get("sk_board_0").unwrap()
  let doc = ab.doc
  let _ = doc.update_node("sk_group1", fn(n) {
    {
      ..n,
      style: {
        ..n.style,
        path: "M 0 0 L 100 0 L 100 100 Z M 100 100 L 200 100 L 200 200 Z",
      },
    }
  })
  let patched = match sketch_patch_export(archive, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：\{e}")
  }
  assert_eq(patched.lossy.length(), 0)
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("补丁回读失败：\{e}")
  }
  let node = vec_find_node(
    again.project.artboards.get("sk_board_0").unwrap().doc,
    "Icon",
  )
  let subs = match vec_path_parse(node.style.path) {
    Some(v) => v
    None => fail("补丁回读复合路径解析失败")
  }
  assert_eq(subs.length(), 2)
  assert_eq(subs[0].segs.length(), 2)
  assert_true(subs[0].closed)
  assert_true(subs[1].closed)
}

///|
test "sketch: 页面根自由图层（无 artboard）补丁原地回写" {
  let archive = vec_test_page_free_path_archive()
  let imported = match sketch_import(archive) {
    Ok(r) => r
    Err(e) => fail("导入失败：\{e}")
  }
  assert_eq(imported.lossy.length(), 0)
  let ab = imported.project.artboards.get("sk_board_0").unwrap()
  assert_eq(ab.doc.nodes.get("sk_freepath").unwrap().style.path != "", true)
  let patched = match sketch_patch_export(archive, imported.project) {
    Ok(r) => r
    Err(e) => fail("补丁失败：\{e}")
  }
  assert_eq(patched.warnings.length(), 0)
  assert_true(patched.updated > 0)
  let again = match sketch_import(patched.bytes) {
    Ok(r) => r
    Err(e) => fail("补丁回读失败：\{e}")
  }
  let node = vec_find_node(
    again.project.artboards.get("sk_board_0").unwrap().doc,
    "FreePath",
  )
  assert_true(node.style.path.contains("M 0 50 C 20 -20"))
}
