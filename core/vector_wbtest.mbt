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
  // R8: path 走内联 svg（fillRule=nonzero），不再用 CSS clip-path:path()
  assert_true(react.contains("<svg viewBox=\"0 0 200 250\""))
  assert_true(react.contains("fillRule=\"nonzero\""))
  assert_false(react.contains("clipPath:'path("))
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

// ════════════════════════════════════════════════════════════════════
// 矢量规范核心路径（docs/15 R1/R2/R3/R4/R5/R6/R7）聚焦测试。
// 只覆盖本补丁允许的四个文件内的语义；lint/critique 载体、path_frame
// 持久化字段与 SVG/React 消费者不在本文件断言范围。
// ════════════════════════════════════════════════════════════════════

///|
fn vec_spec_node(p : Project, ab : String, id : String) -> Node {
  match p.artboards.get(ab) {
    Some(a) =>
      match a.doc.get(id) {
        Some(n) => n
        None => abort("测试节点缺失：" + id)
      }
    None => abort("测试画板缺失：" + ab)
  }
}

///|
fn vec_spec_fixed_w(n : Node) -> Double {
  match n.width {
    Fixed(v) => v
    _ => -1.0
  }
}

///|
fn vec_spec_fixed_h(n : Node) -> Double {
  match n.height {
    Fixed(v) => v
    _ => -1.0
  }
}

///|
fn vec_spec_project(
  id : String,
  kind : NodeKind,
  w : Double,
  h : Double,
) -> (Project, String) {
  let p = Project::new()
  let ab = p.create_artboard(name="vecspec", width=300.0, height=300.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let n = {
        ..Node::make(id, kind),
        width: Fixed(w),
        height: Fixed(h),
        x: Fixed(0.0),
        y: Fixed(0.0),
      }
      let _ = a.doc.insert_node(n, "root")
    }
    None => abort("测试画板创建失败")
  }
  (p, ab)
}

///|
test "R1/R4 vector: hard write 拒绝非法/退化/越界 path 且文档零变更" {
  let (p, ab) = vec_spec_project("v1", Rect, 100.0, 100.0)
  let before = vec_spec_node(p, ab, "v1")
  let cases : Array[(String, String)] = [
    ("M 0 0 L 10", "path_invalid:"),
    ("M 0 0 Z", "path_degenerate:"),
    ("M 1e300 0 L 10 10", "path_numeric_range:"),
    ("M 0 0 A -5 5 0 0 1 10 10", "path_invalid:"),
    ("M 0 0 L 10 0 Z 5 5", "path_invalid:"),
  ]
  for pair in cases.iter() {
    let (raw, key) = pair
    match p.edit_node(artboard=ab, node_id="v1", kvs=[("path", raw)]) {
      Ok(_) => fail("非法 path 不应写入：" + raw)
      Err(e) =>
        assert_true(e.has_prefix(key), msg="期望 " + key + "，实际 " + e)
    }
    let after = vec_spec_node(p, ab, "v1")
    assert_eq(after.style.path, before.style.path)
    assert_eq(vec_spec_fixed_w(after), 100.0)
    assert_eq(vec_spec_fixed_h(after), 100.0)
  }
  // 合法写入 + none/trim 空清除
  match
    p.edit_node(
      artboard=ab,
      node_id="v1",
      kvs=[("path", "M 0 0 L 100 0 L 100 50 Z")],
    ) {
    Ok(_) => ()
    Err(e) => fail("合法 path 被拒绝：" + e)
  }
  assert_eq(
    vec_spec_node(p, ab, "v1").style.path,
    "M 0 0 L 100 0 L 100 50 Z",
  )
  match p.edit_node(artboard=ab, node_id="v1", kvs=[("path", "none")]) {
    Ok(_) => ()
    Err(e) => fail("none 清除失败：" + e)
  }
  assert_eq(vec_spec_node(p, ab, "v1").style.path, "")
  let _ = p.edit_node(artboard=ab, node_id="v1", kvs=[("path", "M 0 0 L 9 0")])
  match p.edit_node(artboard=ab, node_id="v1", kvs=[("path", "   ")]) {
    Ok(_) => ()
    Err(e) => fail("trim 空清除失败：" + e)
  }
  assert_eq(vec_spec_node(p, ab, "v1").style.path, "")
}

///|
test "R4 vector: 非 Rect path 写入返回 path_requires_rect 且不落字段" {
  let (p, ab) = vec_spec_project("f1", Frame, 100.0, 100.0)
  match
    p.edit_node(artboard=ab, node_id="f1", kvs=[("path", "M 0 0 L 10 0")]) {
    Ok(_) => fail("非 Rect 不应接受 path")
    Err(e) => assert_eq(e, "path_requires_rect:frame")
  }
  assert_eq(vec_spec_node(p, ab, "f1").style.path, "")
  // 同批其他键也不得落值（原子）
  match
    p.edit_node(
      artboard=ab,
      node_id="f1",
      kvs=[("w", "50"), ("path", "M 0 0 L 10 0")],
    ) {
    Ok(_) => fail("非 Rect 批不应成功")
    Err(e) => assert_eq(e, "path_requires_rect:frame")
  }
  assert_eq(vec_spec_fixed_w(vec_spec_node(p, ab, "f1")), 100.0)
}

///|
test "R1/R6 vector: 同批 w/h + path 按最终 frame 解释且失败全回滚" {
  let (p, ab) = vec_spec_project("p1", Rect, 100.0, 100.0)
  // 失败批：w 已改但 path 退化 → 整体回滚
  match
    p.edit_node(
      artboard=ab,
      node_id="p1",
      kvs=[("w", "50"), ("path", "M 0 0")],
    ) {
    Ok(_) => fail("退化 path 批不应成功")
    Err(e) => assert_true(e.has_prefix("path_degenerate:"), msg=e)
  }
  let rolled = vec_spec_node(p, ab, "p1")
  assert_eq(vec_spec_fixed_w(rolled), 100.0)
  assert_eq(rolled.style.path, "")
  // 成功批：path 坐标即最终 frame（L 200 不被默认宽度二次放大）
  match
    p.edit_node(
      artboard=ab,
      node_id="p1",
      kvs=[("w", "200"), ("h", "100"), ("path", "M 0 0 L 200 0")],
    ) {
    Ok(_) => ()
    Err(e) => fail("合法批失败：" + e)
  }
  let out = vec_spec_node(p, ab, "p1")
  assert_eq(vec_spec_fixed_w(out), 200.0)
  assert_eq(vec_spec_fixed_h(out), 100.0)
  assert_eq(out.style.path, "M 0 0 L 200 0")
  assert_eq(out.style.path_frame_w, 200.0)
  assert_eq(out.style.path_frame_h, 100.0)
  // R6：既有 path 上只改 w（未同批写 path）→ authored 不变、resolved 随尺寸缩放
  match p.edit_node(artboard=ab, node_id="p1", kvs=[("w", "100")]) {
    Ok(_) => ()
    Err(e) => fail("改宽失败：" + e)
  }
  let resized = vec_spec_node(p, ab, "p1")
  assert_eq(resized.style.path, "M 0 0 L 200 0")
  assert_eq(resized.style.path_frame_w, 200.0)
  assert_eq(resized.style.path_frame_h, 100.0)
  assert_eq(vec_node_resolved_path(resized, 100.0, 100.0), "M 0 0 L 100 0")
}

///|
test "R2 vector: 1e300/1e400/1e800000000 拒绝且不输出 214748.3647" {
  for raw in ["M 1e300 0 L 10 10", "M 1e400 0 L 10 10", "M 1e800000000 0 L 10 10"].iter() {
    match vec_path_validate(raw) {
      Ok(_) => fail("超范围 path 不应通过：" + raw)
      Err(e) =>
        assert_true(e.has_prefix("path_numeric_range:"), msg="实际 " + e)
    }
  }
  // 合法上界附近仍走 Int64 定点，不落 32 位 to_int 溢出值
  let d = "M 0 0 L 999999.9999 0"
  match vec_path_validate(d) {
    Ok(_) => ()
    Err(e) => fail("合法上界 path 被拒绝：" + e)
  }
  let canon = match vec_path_parse(d) {
    Some(subs) => vec_subpaths_to_d(subs)
    None => fail("合法上界 path 解析失败")
  }
  assert_true(canon.contains("999999.9999"), msg=canon)
  assert_true(!canon.contains("214748.3647"), msg=canon)
  // 严格整串数值解析：12x 不再变 12
  match vec_number_parse("12x") {
    Some(_) => fail("12x 不应被前缀解析")
    None => ()
  }
  match vec_number_parse("12.5") {
    Some(v) => assert_eq(v, 12.5)
    None => fail("12.5 应可解析")
  }
  // offset 语义稳定：坐标越界报 token 起点，参数不足报串尾
  match vec_path_validate("M 1e300 0 L 10 10") {
    Ok(_) => fail("越界坐标不应通过")
    Err(e) => assert_eq(e, "path_numeric_range:2")
  }
  match vec_path_validate("M 0 0 L 10") {
    Ok(_) => fail("参数不足不应通过")
    Err(e) => assert_eq(e, "path_invalid:10")
  }
}

///|
test "R2 vector: 紧凑 flag 0110、rx/ry=0 退化直线、负半径报错" {
  let subs = match vec_path_parse("M 0 0 A 5 5 0 0110 20") {
    Some(v) => v
    None => fail("紧凑 flag 解析失败")
  }
  let pts = vec_subpath_points(subs[0])
  let last = pts[pts.length() - 1]
  // 弧线终点经三角函数回算，允许 1e-6 级误差
  assert_true(last.x > 9.9999 && last.x < 10.0001, msg=last.x.to_string())
  assert_true(last.y > 19.9999 && last.y < 20.0001, msg=last.y.to_string())
  // rx=0 → 直线
  let zero = match vec_path_parse("M 0 0 A 0 5 0 0 1 10 10") {
    Some(v) => v
    None => fail("rx=0 应解析为直线")
  }
  match zero[0].segs[0] {
    VecLine(x, y) => {
      assert_eq(x, 10.0)
      assert_eq(y, 10.0)
    }
    _ => fail("rx=0 应落 VecLine")
  }
  // ry=0 → 直线
  match vec_path_validate("M 0 0 A 5 0 0 0 1 10 10") {
    Ok(_) => ()
    Err(e) => fail("ry=0 应合法：" + e)
  }
  // 负半径：拒绝而非取绝对值
  match vec_path_validate("M 0 0 A -5 5 0 0 1 10 10") {
    Ok(_) => fail("负 rx 不应通过")
    Err(e) => assert_true(e.has_prefix("path_invalid:"), msg=e)
  }
  // flag 只接受 0/1
  match vec_path_validate("M 0 0 A 5 5 0 2 1 10 10") {
    Ok(_) => fail("非法 flag 不应通过")
    Err(e) => assert_true(e.has_prefix("path_invalid:"), msg=e)
  }
}

///|
test "R2 vector: vec_scale_path strict 解析失败返回 Err 而非原串" {
  match vec_scale_path_strict("M 0 0 L 1e300 0", 2.0, 2.0) {
    Ok(_) => fail("越界 path 不应缩放成功")
    Err(e) => assert_true(e.has_prefix("path_numeric_range:"), msg=e)
  }
  match vec_scale_path_strict("M 0 0 L 10", 2.0, 2.0) {
    Ok(_) => fail("非法 path 不应缩放成功")
    Err(e) => assert_true(e.has_prefix("path_invalid:"), msg=e)
  }
  match vec_scale_path_strict("M 0 0 L 10 0", 0.0, 1.0) {
    Ok(_) => fail("0 比例不应成功")
    Err(e) => assert_eq(e, "invalid_scale_factor")
  }
  // 兼容包装保持旧行为（返回原串），新写面必须走 strict
  assert_eq(vec_scale_path("M 0 0 L 10", 2.0, 2.0), "M 0 0 L 10")
}

///|
test "R2 vector: update 数值 12x/abc 报 invalid_number 且不落值" {
  let (p, ab) = vec_spec_project("n1", Rect, 100.0, 100.0)
  match p.edit_node(artboard=ab, node_id="n1", kvs=[("w", "12x")]) {
    Ok(_) => fail("12x 不应被接受")
    Err(e) => assert_eq(e, "invalid_number:w")
  }
  assert_eq(vec_spec_fixed_w(vec_spec_node(p, ab, "n1")), 100.0)
  match p.edit_node(artboard=ab, node_id="n1", kvs=[("radius", "abc")]) {
    Ok(_) => fail("abc 不应被接受")
    Err(e) => assert_eq(e, "invalid_number:radius")
  }
  assert_eq(vec_spec_node(p, ab, "n1").style.corner_radius, 0.0)
  // 负尺寸/超 sanity 上限同样拒绝（R7 size_is_valid 域）
  match p.edit_node(artboard=ab, node_id="n1", kvs=[("w", "-5")]) {
    Ok(_) => fail("负宽度不应被接受")
    Err(e) => assert_eq(e, "invalid_number:w")
  }
  match p.edit_node(artboard=ab, node_id="n1", kvs=[("h", "1e300")]) {
    Ok(_) => fail("超上限高度不应被接受")
    Err(e) => assert_eq(e, "invalid_number:h")
  }
  // 尺寸模式简写仍合法
  match p.edit_node(artboard=ab, node_id="n1", kvs=[("w", "fill")]) {
    Ok(_) => ()
    Err(e) => fail("fill 简写应合法：" + e)
  }
}

///|
test "R3 vector: Z 后绘制命令开启新子路径（2 子路径、缩放不丢段）" {
  let d = "M 0 0 L 10 0 Z L 20 20"
  let subs = match vec_path_parse(d) {
    Some(v) => v
    None => fail("Z 后 lineto 解析失败")
  }
  assert_eq(subs.length(), 2)
  assert_true(subs[0].closed)
  assert_true(!subs[1].closed)
  assert_eq(subs[1].start_x, 0.0)
  assert_eq(subs[1].start_y, 0.0)
  assert_eq(subs[1].segs.length(), 1)
  let scaled = vec_scale_path(d, 2.0, 2.0)
  let subs2 = match vec_path_parse(scaled) {
    Some(v) => v
    None => fail("缩放后解析失败")
  }
  assert_eq(subs2.length(), 2)
  match subs2[1].segs[0] {
    VecLine(x, y) => {
      assert_eq(x, 40.0)
      assert_eq(y, 40.0)
    }
    _ => fail("第二子路径应为直线")
  }
  // 回归：Z 后的裸数字仍非法
  match vec_path_validate("M 0 0 L 10 0 Z 5 5") {
    Ok(_) => fail("Z 后裸数字不应通过")
    Err(e) => assert_true(e.has_prefix("path_invalid:"), msg=e)
  }
}

///|
test "R3 vector: 闭合末段直线省 Z、末段三次曲线保留、M 0 0 Z 判退化" {
  let square = "M 0 0 L 10 0 L 10 10 L 0 0 Z"
  let subs = match vec_path_parse(square) {
    Some(v) => v
    None => fail("闭合方框解析失败")
  }
  assert_eq(vec_subpaths_to_d(subs), "M 0 0 L 10 0 L 10 10 Z")
  let cubic = "M 0 0 C 1 0 2 0 0 0 Z"
  let csubs = match vec_path_parse(cubic) {
    Some(v) => v
    None => fail("闭合三次曲线解析失败")
  }
  let ccanon = vec_subpaths_to_d(csubs)
  assert_true(ccanon.contains(" C "), msg=ccanon)
  assert_true(ccanon.has_suffix("Z"), msg=ccanon)
  match vec_path_validate("M 0 0 Z") {
    Ok(_) => fail("无段子路径不应通过")
    Err(e) => assert_eq(e, "path_degenerate:no_drawable_segment")
  }
  // 空子路径不保留：连续 M 只留带段的那条
  let mixed = "M 0 0 M 10 10 L 20 10"
  let msubs = match vec_path_parse(mixed) {
    Some(v) => v
    None => fail("连续 M 解析失败")
  }
  assert_eq(msubs.length(), 1)
  assert_eq(msubs[0].start_x, 10.0)
}

///|
test "R3 vector: canonical 二次解析字节稳定" {
  let d = "M 0 0 L 10 0 L 10 10 L 0 0 Z M 0.00004 1 C 2 3 4 5 6 7"
  let subs = match vec_path_parse(d) {
    Some(v) => v
    None => fail("路径解析失败")
  }
  let c1 = vec_subpaths_to_d(subs)
  assert_eq(vec_subpaths_to_d(subs), c1)
  let subs2 = match vec_path_parse(c1) {
    Some(v) => v
    None => fail("canonical 再解析失败")
  }
  assert_eq(vec_subpaths_to_d(subs2), c1)
}

///|
test "R5 vector: 退化判据（单点/零长/端点同控制点异）" {
  assert_true(vec_path_is_degenerate("M 1 1"))
  assert_true(vec_path_is_degenerate("M 0 0 L 0 0"))
  assert_true(vec_path_is_degenerate("M 0 0 Z"))
  assert_true(!vec_path_is_degenerate("M 0 0 L 10 0"))
  assert_true(!vec_path_is_degenerate("M 0 0 C 10 10 10 10 0 0"))
  match vec_path_control_length("M 0 0 L 10 0") {
    Some(v) => assert_eq(v, 10.0)
    None => fail("控制多边形长度解析失败")
  }
  // 整路径总长判据：两条各 0.6e-6 的子路径总长 > 1e-6 → 合法
  let tiny = "M 0 0 L 0.0000006 0 M 10 10 L 10.0000006 10"
  assert_true(!vec_path_is_degenerate(tiny))
}

///|
test "R5 vector: path_out_of_frame 控制点 bbox 容差" {
  assert_true(vec_path_out_of_frame("M 0 0 L 120 10", 100.0, 50.0, 0.0))
  assert_true(!vec_path_out_of_frame("M 0 0 L 100 50", 100.0, 50.0, 0.0))
  // stroke 40 → 容差 21：120 ≤ 121
  assert_true(!vec_path_out_of_frame("M 0 0 L 120 10", 100.0, 50.0, 40.0))
  // 控制点参与包围盒
  assert_true(
    vec_path_out_of_frame("M 0 0 C 200 0 100 10 100 10", 100.0, 20.0, 0.0),
  )
  // R6：frame ≤0 / 非有限 → 视为越界（零尺寸 legacy path 可被诊断）
  assert_true(vec_path_out_of_frame("M 0 0 L 120 10", 0.0, 50.0, 0.0))
  assert_true(vec_path_out_of_frame("M 0 0 L 120 10", 100.0, 0.0, 0.0))
  assert_true(vec_path_out_of_frame("M 0 0 L 10 0", -1.0, -1.0, 0.0))
  // 非法路径不报 out_of_frame（由 path_invalid 单独承载）
  assert_true(!vec_path_out_of_frame("M 0 0 L", 100.0, 50.0, 0.0))
}

///|
test "R5 vector: compound_same_winding 同向嵌套只报不修" {
  let same = "M 0 0 L 100 0 L 100 100 L 0 100 Z M 20 20 L 80 20 L 80 80 L 20 80 Z"
  assert_true(vec_path_compound_same_winding(same))
  let opposite = "M 0 0 L 100 0 L 100 100 L 0 100 Z M 20 20 L 20 80 L 80 80 L 80 20 Z"
  assert_true(!vec_path_compound_same_winding(opposite))
  assert_true(!vec_path_compound_same_winding("M 0 0 L 100 0 L 100 100 Z"))
}

///|
test "R6 vector: frame<=0 的 out_of_frame 返回 true" {
  let d = "M 0 0 L 10 0 L 10 10 Z"
  assert_true(vec_path_out_of_frame(d, 0.0, 50.0, 0.0))
  assert_true(vec_path_out_of_frame(d, 50.0, 0.0, 0.0))
  assert_true(vec_path_out_of_frame(d, -1.0, 50.0, 0.0))
  assert_true(vec_path_out_of_frame(d, 0.0, 0.0, 0.0))
  assert_true(!vec_path_out_of_frame(d, 10.0, 10.0, 0.0))
}

///|
test "R6 vector: unknown path_frame 不缩放、双轴映射语义" {
  let authored = "M 0 0 L 100 0 L 100 50 Z"
  assert_eq(
    vec_path_in_frame(authored, 100.0, 50.0, 200.0, 100.0),
    "M 0 0 L 200 0 L 200 100 Z",
  )
  assert_eq(vec_path_in_frame(authored, 100.0, 50.0, 100.0, 50.0), authored)
  // path_frame=0/未知：返回 authored、不缩放
  assert_eq(vec_path_in_frame(authored, 0.0, 0.0, 200.0, 100.0), authored)
  assert_eq(vec_path_in_frame(authored, 100.0, 50.0, 0.0, 100.0), authored)
  // R6 resolver：path_frame 未知 → 原样 authored；已知 frame ≠ target → 双轴缩放
  let n_unknown = {
    ..Node::make("v", Rect),
    width: Fixed(200.0),
    height: Fixed(100.0),
    style: { ..NodeStyle::default(), path: authored },
  }
  assert_eq(vec_node_resolved_path(n_unknown, 200.0, 100.0), authored)
  assert_eq(vec_node_resolved_path(n_unknown, 0.0, 100.0), authored)
  let n_framed = {
    ..Node::make("v", Rect),
    width: Fixed(200.0),
    height: Fixed(100.0),
    style: {
      ..NodeStyle::default(),
      path: authored,
      path_frame_w: 100.0,
      path_frame_h: 50.0,
    },
  }
  assert_eq(
    vec_node_resolved_path(n_framed, 200.0, 100.0),
    "M 0 0 L 200 0 L 200 100 Z",
  )
  // frame == target：原样返回 authored（非 canonical 串不被改写）
  let rel = "M 0 0 l 10 0"
  let n_same = {
    ..Node::make("v", Rect),
    width: Fixed(100.0),
    height: Fixed(50.0),
    style: {
      ..NodeStyle::default(),
      path: rel,
      path_frame_w: 100.0,
      path_frame_h: 50.0,
    },
  }
  assert_eq(vec_node_resolved_path(n_same, 100.0, 50.0), rel)
  // R6：frame<=0 的 out_of_frame 返回 true
  assert_true(vec_path_out_of_frame(authored, 0.0, 0.0, 0.0))
}

///|
test "R6/R1 vector: canonical 小数位不被尾零裁剪缩小（0.5/12.34/0.0068）" {
  let d = "M 0.5 0 L 12.34 0 L 12.34 10 Z"
  let canon = match vec_path_parse(d) {
    Some(subs) => vec_subpaths_to_d(subs)
    None => fail("小数 path 解析失败")
  }
  assert_eq(canon, "M 0.5 0 L 12.34 0 L 12.34 10 Z")
  // 裁尾零只补前导零：0.0068 不得写成 0.68，1.2500 应为 1.25
  let tiny = match vec_path_parse("M 0.0068 0.1000 L 1.2500 0") {
    Some(subs) => vec_subpaths_to_d(subs)
    None => fail("小数 path 解析失败")
  }
  assert_eq(tiny, "M 0.0068 0.1 L 1.25 0")
  // 改宽 100→200：12.34 必须变成 24.68（旧实现会输出 24.0068）
  let (p, ab) = vec_spec_project("f1", Rect, 100.0, 50.0)
  match p.edit_node(artboard=ab, node_id="f1", kvs=[("path", d)]) {
    Ok(_) => ()
    Err(e) => fail("写入小数 path 失败：" + e)
  }
  match p.edit_node(artboard=ab, node_id="f1", kvs=[("w", "200")]) {
    Ok(_) => ()
    Err(e) => fail("改宽失败：" + e)
  }
  let n = vec_spec_node(p, ab, "f1")
  // R6：authored 原串不变；resolved 渲染/查询态为缩放后坐标
  assert_eq(n.style.path, d)
  assert_eq(n.style.path_frame_w, 100.0)
  assert_eq(n.style.path_frame_h, 50.0)
  assert_eq(
    vec_node_resolved_path(n, 200.0, 50.0),
    "M 1 0 L 24.68 0 L 24.68 10 Z",
  )
}

///|
test "R1/R2 vector: 首个命令必须是 M（Z 开头报 path_invalid）；A 的 rot 不受坐标上限限制" {
  // 规则 4：Z 分支同样要求已见 M
  match vec_path_validate("Z M 0 0 L 10 0") {
    Ok(_) => fail("Z 开头不应通过")
    Err(e) => assert_eq(e, "path_invalid:0")
  }
  match vec_path_validate("Z") {
    Ok(_) => fail("仅 Z 应按规则报 invalid（而不是 degenerate）")
    Err(e) => assert_eq(e, "path_invalid:0")
  }
  // rot 是角度：任意有限数（不受坐标 ±1e6 限制）
  match vec_path_validate("M 0 0 A 10 10 2000000 0 1 20 0") {
    Ok(_) => ()
    Err(e) => fail("rot=2e6 应合法：" + e)
  }
  // 坐标仍受 ±1e6 限制
  match vec_path_validate("M 0 0 L 2000000 0") {
    Ok(_) => fail("坐标越界不应通过")
    Err(e) => assert_true(e.has_prefix("path_numeric_range:"), msg=e)
  }
}

///|
test "R2 vector: 缩放后越界必须 Err 且 update/resize 原子失败" {
  // 合法输入放大后越界 → strict 缩放 Err（不是静默原串）
  match vec_scale_path_strict("M 0 0 L 900000 0", 2.0, 2.0) {
    Ok(_) => fail("缩放越界不应成功")
    Err(e) => assert_eq(e, "path_numeric_range:0")
  }
  // 无子路径输入 → 退化错误码（不是 path_invalid:0）
  match vec_scale_path_strict("M 0 0 Z", 2.0, 2.0) {
    Ok(_) => fail("空子路径不应缩放成功")
    Err(e) => assert_eq(e, "path_degenerate:no_drawable_segment")
  }
  // update 改宽越界：Err 且尺寸/path 零变更
  let (p, ab) = vec_spec_project("sg", Rect, 100.0, 100.0)
  match
    p.edit_node(artboard=ab, node_id="sg", kvs=[("path", "M 0 0 L 900000 0")]) {
    Ok(_) => ()
    Err(e) => fail("准备 path 失败：" + e)
  }
  let before = vec_spec_node(p, ab, "sg")
  match p.edit_node(artboard=ab, node_id="sg", kvs=[("w", "200")]) {
    Ok(_) => fail("缩放越界的改宽不应成功")
    Err(e) => assert_eq(e, "path_numeric_range:0")
  }
  let after = vec_spec_node(p, ab, "sg")
  assert_eq(vec_spec_fixed_w(after), 100.0)
  assert_eq(after.style.path, before.style.path)
  assert_eq(after.style.path_frame_w, before.style.path_frame_w)
  assert_eq(after.style.path_frame_h, before.style.path_frame_h)
  // resize_canvas：stretch 放大后越界 → 整次失败、原文档不变
  let (q, ab2) = vec_spec_project("sg2", Rect, 100.0, 100.0)
  match q.artboards.get(ab2) {
    Some(a) => {
      let _ = a.doc.update_node("sg2", fn(n) {
        { ..n, constraint: "ss", style: { ..n.style, path: "M 0 0 L 900000 0" } }
      })
    }
    None => abort("画板缺失")
  }
  let kept = vec_spec_node(q, ab2, "sg2")
  match q.resize_canvas(artboard=ab2, width=600.0, height=600.0) {
    Ok(_) => fail("path 缩放越界的 resize 不应成功")
    Err(e) => assert_eq(e, "invalid_resize_size:sg2")
  }
  let kept2 = vec_spec_node(q, ab2, "sg2")
  assert_eq(vec_spec_fixed_w(kept2), vec_spec_fixed_w(kept))
  assert_eq(kept2.style.path, kept.style.path)
  assert_eq(kept2.style.path_frame_w, kept.style.path_frame_w)
  assert_eq(kept2.style.path_frame_h, kept.style.path_frame_h)
  assert_eq(kept2.style.path_frame_w, 0.0)
}

///|
test "R6 vector: path 节点 hard write 禁止 Hug（清空同批可改 Hug）" {
  let (p, ab) = vec_spec_project("h1", Rect, 100.0, 100.0)
  match
    p.edit_node(
      artboard=ab,
      node_id="h1",
      kvs=[("path", "M 0 0 L 100 0 L 100 50 Z")],
    ) {
    Ok(_) => ()
    Err(e) => fail("准备 path 失败：" + e)
  }
  match p.edit_node(artboard=ab, node_id="h1", kvs=[("height_mode", "hug")]) {
    Ok(_) => fail("path 节点不应接受 Hug")
    Err(e) => assert_eq(e, "path_size_unsupported:hug")
  }
  match
    p.edit_node(artboard=ab, node_id="h1", kvs=[("path", "none"), ("height_mode", "hug")]) {
    Ok(_) => ()
    Err(e) => fail("同批清空 path 后应可改 Hug：" + e)
  }
  let n = vec_spec_node(p, ab, "h1")
  assert_eq(n.style.path, "")
  match n.height {
    Hug => ()
    _ => fail("height 应为 Hug")
  }
  // w=hug / h=hug 简写与 width_mode/height_mode=hug 同权，且与 k=v 顺序无关
  let (q, ab2) = vec_spec_project("h2", Rect, 100.0, 100.0)
  match
    q.edit_node(
      artboard=ab2,
      node_id="h2",
      kvs=[("path", "M 0 0 L 100 0 L 100 50 Z")],
    ) {
    Ok(_) => ()
    Err(e) => fail("准备 path 失败：" + e)
  }
  match q.edit_node(artboard=ab2, node_id="h2", kvs=[("w", "hug")]) {
    Ok(_) => fail("w=hug 简写不应绕过 path+Hug 拒绝")
    Err(e) => assert_eq(e, "path_size_unsupported:hug")
  }
  match
    q.edit_node(
      artboard=ab2,
      node_id="h2",
      kvs=[("w", "hug"), ("path", "M 0 0 L 50 0")],
    ) {
    Ok(_) => fail("同批 w=hug + path 不应成功（无论顺序）")
    Err(e) => assert_eq(e, "path_size_unsupported:hug")
  }
  match
    q.edit_node(
      artboard=ab2,
      node_id="h2",
      kvs=[("path", "M 0 0 L 50 0"), ("w", "hug")],
    ) {
    Ok(_) => fail("同批 path + w=hug 不应成功（无论顺序）")
    Err(e) => assert_eq(e, "path_size_unsupported:hug")
  }
  // 最终状态无 path 时允许 Hug：path=none 与 w=hug 同批
  match
    q.edit_node(
      artboard=ab2,
      node_id="h2",
      kvs=[("path", "none"), ("w", "hug")],
    ) {
    Ok(_) => ()
    Err(e) => fail("最终无 path 时应可改 Hug：" + e)
  }
  let cleared = vec_spec_node(q, ab2, "h2")
  assert_eq(cleared.style.path, "")
  match cleared.width {
    Hug => ()
    _ => fail("width 应为 Hug")
  }
  // legacy Hug+path 节点：任何 path 写入仍拒绝（最终状态仍为 Hug+path）
  let (r, ab3) = vec_spec_project("h3", Rect, 100.0, 100.0)
  match r.artboards.get(ab3) {
    Some(a) => {
      let _ = a.doc.update_node("h3", fn(m) {
        {
          ..m,
          height: Hug,
          style: { ..m.style, path: "M 0 0 L 10 0" },
        }
      })
    }
    None => abort("画板缺失")
  }
  match
    r.edit_node(
      artboard=ab3,
      node_id="h3",
      kvs=[("path", "M 0 0 L 20 0")],
    ) {
    Ok(_) => fail("legacy Hug+path 不应接受新的 path 写入")
    Err(e) => assert_eq(e, "path_size_unsupported:hug")
  }
}

///|
test "R7 constraints: resize_canvas 0/负/非有限整次失败且原文档不变" {
  let (p, ab) = vec_spec_project("rz", Rect, 100.0, 50.0)
  match
    p.edit_node(
      artboard=ab,
      node_id="rz",
      kvs=[("path", "M 0 0 L 100 0 L 100 50 Z")],
    ) {
    Ok(_) => ()
    Err(e) => fail("准备 path 失败：" + e)
  }
  let before = vec_spec_node(p, ab, "rz")
  let before_seq = match p.artboards.get(ab) {
    Some(a) => a.doc.content_seq
    None => abort("画板缺失")
  }
  let before_rev = p.revision
  let inf = 1.0 / 0.0
  let cases : Array[Double] = [0.0, -10.0, inf]
  for w in cases.iter() {
    match p.resize_canvas(artboard=ab, width=w, height=100.0) {
      Ok(_) => fail("非法画板宽度不应成功：" + w.to_string())
      Err(e) =>
        assert_true(e.has_prefix("invalid_resize_size:"), msg="实际 " + e)
    }
  }
  let after = vec_spec_node(p, ab, "rz")
  assert_eq(after.style.path, before.style.path)
  assert_eq(vec_spec_fixed_w(after), 100.0)
  assert_eq(vec_spec_fixed_h(after), 50.0)
  match p.artboards.get(ab) {
    Some(a) => assert_eq(a.doc.content_seq, before_seq)
    None => abort("画板缺失")
  }
  assert_eq(p.revision, before_rev)
}

///|
test "R7 constraints: __free__ Fixed(0) 与非 path 0 合法、path 0 报 invalid_resize_size" {
  // 自由层 Fixed(0) 与非 path Fixed(0) 不得整次失败
  let (p, ab) = vec_spec_project("zero", Rect, 0.0, 0.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let free = {
        ..Node::make("__free__", Group),
        width: Fixed(0.0),
        height: Fixed(0.0),
      }
      let _ = a.doc.insert_node(free, "root")
    }
    None => abort("画板缺失")
  }
  match p.resize_canvas(artboard=ab, width=400.0, height=400.0) {
    Ok(_) => ()
    Err(e) => fail("free/非 path 的 0 不应失败：" + e)
  }
  // path 节点 solved 尺寸 0 → 整次失败并点名节点。
  // R6：edit_node 写路径拒绝 0 尺寸节点，改用低层 update_node 构造 legacy 0×0 fixture
  let (q, ab2) = vec_spec_project("pz", Rect, 0.0, 0.0)
  match q.artboards.get(ab2) {
    Some(a) => {
      let _ = a.doc.update_node("pz", fn(n) {
        { ..n, style: { ..n.style, path: "M 0 0 L 10 0" } }
      })
    }
    None => abort("画板缺失")
  }
  match q.resize_canvas(artboard=ab2, width=400.0, height=400.0) {
    Ok(_) => fail("path 节点 solved 0 不应成功")
    Err(e) => assert_eq(e, "invalid_resize_size:pz")
  }
  // 失败后 path 与尺寸未变
  let kept = vec_spec_node(q, ab2, "pz")
  assert_eq(kept.style.path, "M 0 0 L 10 0")
  assert_eq(vec_spec_fixed_w(kept), 0.0)
  // R6：edit_node 对 0×0 path 节点写 path 被拒 invalid_number:w 且零变更
  let (z, abz) = vec_spec_project("zw", Rect, 0.0, 100.0)
  match z.edit_node(artboard=abz, node_id="zw", kvs=[("path", "M 0 0 L 10 0")]) {
    Ok(_) => fail("0 宽节点写 path 应被拒")
    Err(e) => assert_eq(e, "invalid_number:w")
  }
  assert_eq(vec_spec_node(z, abz, "zw").style.path, "")
}

///|
test "R6 vector: path 节点 w=0/h=0 写入被拒且文档零变更" {
  let (p, ab) = vec_spec_project("p0", Rect, 100.0, 100.0)
  let before_rev = p.revision
  // 同批 w=0 + path → invalid_number:w，尺寸/path/frame 零变更
  match
    p.edit_node(
      artboard=ab,
      node_id="p0",
      kvs=[("w", "0"), ("path", "M 0 0 L 10 0")],
    ) {
    Ok(_) => fail("w=0 的 path 批不应成功")
    Err(e) => assert_eq(e, "invalid_number:w")
  }
  let n0 = vec_spec_node(p, ab, "p0")
  assert_eq(vec_spec_fixed_w(n0), 100.0)
  assert_eq(n0.style.path, "")
  assert_eq(n0.style.path_frame_w, 0.0)
  assert_eq(n0.style.path_frame_h, 0.0)
  assert_eq(p.revision, before_rev)
  // 同批 h=0 + path → invalid_number:h
  match
    p.edit_node(
      artboard=ab,
      node_id="p0",
      kvs=[("path", "M 0 0 L 10 0"), ("h", "0")],
    ) {
    Ok(_) => fail("h=0 的 path 批不应成功")
    Err(e) => assert_eq(e, "invalid_number:h")
  }
  assert_eq(vec_spec_node(p, ab, "p0").style.path, "")
  // 已有 path 节点：同批 w=0 未清空 path → invalid_number:w 零变更
  match
    p.edit_node(
      artboard=ab,
      node_id="p0",
      kvs=[("path", "M 0 0 L 100 0 L 100 50 Z")],
    ) {
    Ok(_) => ()
    Err(e) => fail("准备 path 失败：" + e)
  }
  let before = vec_spec_node(p, ab, "p0")
  match p.edit_node(artboard=ab, node_id="p0", kvs=[("w", "0")]) {
    Ok(_) => fail("已有 path 改 w=0 不应成功")
    Err(e) => assert_eq(e, "invalid_number:w")
  }
  let after = vec_spec_node(p, ab, "p0")
  assert_eq(vec_spec_fixed_w(after), 100.0)
  assert_eq(after.style.path, before.style.path)
  assert_eq(after.style.path_frame_w, before.style.path_frame_w)
  // 同批清空 path 允许 w=0（最终无 path）
  match
    p.edit_node(
      artboard=ab,
      node_id="p0",
      kvs=[("path", "none"), ("w", "0")],
    ) {
    Ok(_) => ()
    Err(e) => fail("同批清空 path 后 w=0 应合法：" + e)
  }
  let cleared = vec_spec_node(p, ab, "p0")
  assert_eq(cleared.style.path, "")
  assert_eq(cleared.style.path_frame_w, 0.0)
  assert_eq(cleared.style.path_frame_h, 0.0)
}

///|
test "R6 vector: 非 path 节点改宽不写 path_frame 且 canonical 字节不变" {
  let (p, ab) = vec_spec_project("np", Rect, 100.0, 50.0)
  let before = vec_spec_node(p, ab, "np")
  match p.edit_node(artboard=ab, node_id="np", kvs=[("w", "200"), ("h", "80")]) {
    Ok(_) => ()
    Err(e) => fail("非 path 节点改尺寸失败：" + e)
  }
  let after = vec_spec_node(p, ab, "np")
  assert_eq(vec_spec_fixed_w(after), 200.0)
  assert_eq(vec_spec_fixed_h(after), 80.0)
  assert_eq(after.style.path_frame_w, 0.0)
  assert_eq(after.style.path_frame_h, 0.0)
  assert_eq(after.style.path, "")
  assert_eq(before.style.path_frame_w, 0.0)
}

///|
/// R5：Project::lint / critique 接线 vector_issues；9 条越界诊断不被
/// norm_issues 的 8 条上限截断，critique 用独立 vector_issues 数组。
test "R5: lint/critique 接线 vector_issues 且不截断" {
  let p = Project::new()
  let ab = p.create_artboard(name="vl", width=300.0, height=300.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let mut i = 0
      while i < 9 {
        let n = {
          ..Node::make("vp" + i.to_string(), Rect),
          width: Fixed(100.0),
          height: Fixed(50.0),
          x: Fixed(0.0),
          y: Fixed(0.0),
          style: { ..NodeStyle::default(), path: "M 0 0 L 200 0" },
        }
        let _ = a.doc.insert_node(n, "root")
        i = i + 1
      }
    }
    None => abort("画板缺失")
  }
  let lint = match p.lint(artboard=ab) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_eq(count_occurrences(lint, "vector_path_out_of_frame"), 9)
  let crit = match p.critique(artboard=ab) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_true(crit.contains("\"vector_issues\":["), msg=crit)
  assert_eq(count_occurrences(crit, "vector_path_out_of_frame"), 9)
  assert_true(crit.contains("\"principles\":10"), msg=crit)
}
