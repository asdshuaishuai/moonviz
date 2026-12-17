///|
test "PNG 编码：签名与 IHDR 可校验" {
  let doc = @core.Document::sample_login()
  let bytes = render_png(doc, 390, 844)
  assert_true(bytes.length() > 64)
  // 8 字节签名
  assert_true(bytes.get(0) == Some(Int32::to_byte(137)))
  assert_true(bytes.get(1) == Some(Int32::to_byte(80)))
  assert_true(bytes.get(2) == Some(Int32::to_byte(78)))
  assert_true(bytes.get(3) == Some(Int32::to_byte(71)))
  // IHDR 宽高（字节 16-19 = width 390=0x186，20-23 = height 844=0x34C）
  assert_true(
    bytes.get(18) == Some(Int32::to_byte(1)) &&
    bytes.get(19) == Some(Int32::to_byte(134)),
  )
}

///|
/// R10：PNG 后端 path 节点降级为直角 bbox——不应用 corner_radius，
/// stroke=none 不补假边；非 path 节点保持既有圆角与默认描边。
test "R10: PNG path 节点直角 bbox、不吃 corner_radius、stroke=none 不补边" {
  let doc = @core.Document::new({ width: 100.0, height: 100.0, })
  let pathn = {
    ..@core.Node::make("pn", @core.Rect),
    width: @core.Fixed(60.0),
    height: @core.Fixed(40.0),
    x: @core.Fixed(10.0),
    y: @core.Fixed(10.0),
    style: {
      ..@core.NodeStyle::default(),
      fill: "#FF0000",
      stroke: "none",
      corner_radius: 20.0,
      path: "M 0 0 L 60 0 L 0 40 Z",
    },
  }
  let _ = doc.insert_node(pathn, "root")
  let rectn = {
    ..@core.Node::make("rn", @core.Rect),
    width: @core.Fixed(30.0),
    height: @core.Fixed(30.0),
    x: @core.Fixed(65.0),
    y: @core.Fixed(65.0),
    style: {
      ..@core.NodeStyle::default(),
      fill: "#00FF00",
      stroke: "none",
      corner_radius: 12.0,
    },
  }
  let _ = doc.insert_node(rectn, "root")
  let layout = @core.solve(doc)
  let buf = hires_new(100, 100)
  // 清成黑色便于区分"未绘制"与"填充"
  for i in 0..<buf.pixels.length() {
    buf.pixels[i] = 0xFF000000
  }
  render_node_hires(buf, doc, doc.root_id, layout, 2.0)
  let red = color_from_hex("#FF0000")
  let black = 0xFF000000
  // path 节点左上角（圆角会被切掉的位置）仍被直角 bbox 填满
  assert_eq(hires_get(buf, 20, 20), red)
  // path 节点 stroke=none 不补 #C8CDD6 边框：bbox 外侧相邻点保持黑
  assert_eq(hires_get(buf, 18, 20), black)
  // 非 path 节点仍应用 corner_radius：左上角点（65,65 → hi-res 130,130）不被填充
  assert_eq(hires_get(buf, 130, 130), black)
  // 非 path 节点中心仍被填充
  assert_eq(hires_get(buf, 160, 160), color_from_hex("#00FF00"))
}
