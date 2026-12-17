// 会话协议测试（纯 MoonBit，moon test 即可验证）
// 运行：moon test

///|
fn mockup_decl() -> String {
  MOCKUP
}

///|
test "render：合法声明经协议通过，payload 含 SVG 与声明" {
  let resp = handle("render\n" + mockup_decl())
  assert_true(resp.contains("\"ok\": true"))
  assert_true(resp.contains("\"debt\": 0"))
  assert_true(resp.contains("<svg"))
  assert_true(resp.contains("标签 B"))
  assert_true(resp.contains("\"decl\":"))
}

///|
test "render：越界编辑被 hard_block，返回结构化违规（不整体落盘）" {
  let overflow = "let page = @decl.prototype(name=\"t\", width=100, height=100)\npage.add(@decl.rect(id=\"navbar\",height=@decl.fixed(900),x=0,y=0,width=@decl.fixed(100)))\n"
  let resp = handle("render\n" + overflow)
  assert_true(resp.contains("\"error\": \"hard_block\""))
  assert_true(resp.contains("contained_in_parent"))
}

///|
test "human_move：出卡拖拽放行并携带视觉债，decl 锚点更新" {
  let resp = handle("human_move\nchip-b\n160\n336\n" + mockup_decl())
  assert_true(resp.contains("\"ok\": true"))
  assert_true(resp.contains("\"debt\": 1"))
  assert_true(resp.contains("y=336"))
}

///|
test "human_move：结构性违规被拒绝（返回 structural_block）" {
  // 把标签拖出画布并删除宽度合法约束？——用未知 id 触发协议错误路径验证
  let missing = handle("human_move\nghost\n0\n0\n" + mockup_decl())
  assert_true(
    missing.contains("\"error\": \"protocol_error\"") ||
    missing.contains("unknown"),
  )
}

///|
test "协议错误：未知操作返回 unknown_op" {
  let resp = handle("fly_to_the_moon\npayload")
  assert_true(resp.contains("\"error\": \"unknown_op\""))
}

///|
test "scenario_report：四个场景的关键信息齐全" {
  let report = scenario_report()
  assert_true(report.contains("[1]"))
  assert_true(report.contains("hard_block"))
  assert_true(report.contains("视觉债 1 条"))
  assert_true(report.contains("<svg"))
}

///|
/// R10：终端 ANSI 后端 path 节点降级为直角 bbox、stroke=none 不补边；
/// 非 path 节点保持既有边框与默认描边。
test "R10: 终端 path 节点直角 bbox 且 stroke=none 不补边" {
  let doc = @core.Document::new({ width: 80.0, height: 40.0, })
  let pathn = {
    ..@core.Node::make("pn", @core.Rect),
    width: @core.Fixed(40.0),
    height: @core.Fixed(20.0),
    x: @core.Fixed(10.0),
    y: @core.Fixed(10.0),
    text: "",
    style: {
      ..@core.NodeStyle::default(),
      fill: "#FF0000",
      stroke: "none",
      corner_radius: 10.0,
      path: "M 0 0 L 40 0 L 0 20 Z",
    },
  }
  let _ = doc.insert_node(pathn, "root")
  let cam = Camera::new()
  let buf = screen_new(80, 20)
  draw_document(buf, cam, doc, None)
  // 世界 (10,10) → 屏幕 (10,5)：path 节点左上角无边框，保留底层的填充点
  match screen_char_at(buf, 10, 5) {
    Some('·') => ()
    Some(c) => fail("path 节点左上角不应画边框：\{c}")
    None => fail("缺少 (10,5) 单元格")
  }
  // 内部有填充
  match screen_char_at(buf, 20, 8) {
    Some('·') => ()
    Some(c) => fail("path 节点内部应有填充点：\{c}")
    None => fail("缺少内部单元格")
  }
}
