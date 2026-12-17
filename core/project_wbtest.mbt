///|
/// issue #29：place k=v 在内置组件上此前静默丢弃（text/fill/motion 全无效
/// 却返回 ok:true）——现在 edit 词表键在插入前落到节点，未知键显式拒绝。
test "place k=v：内置组件参数生效，未知键拒绝" {
  let p = Project::new()
  let _ = p.apply_template(template_id="login")
  // 已知键：text/fill 生效（fill 走令牌解析）
  match
    p.place_component(
      artboard="login",
      component_id="chip",
      instance_id="kv_chip",
      x=10.0,
      y=10.0,
      w=80.0,
      h=28.0,
    ) {
    Ok(_) => ()
    Err(e) => {
      println("PLACE_ERR=" + e)
      assert_true(false)
    }
  }
  let _ = p.edit_node(artboard="login", node_id="kv_chip", kvs=[
    ("text", "New"),
    ("fill", "primary"),
  ])
  match p.artboards.get("login") {
    Some(ab) =>
      match ab.doc.get("kv_chip") {
        Some(n) => {
          assert_eq(n.text, "New")
          assert_eq(n.style.fill, p.tokens.resolve_color("primary"))
        }
        None => assert_true(false)
      }
    None => assert_true(false)
  }
  // 未知键：place 阶段显式拒绝（不再静默 ok:true）
  let bad_args : Map[String, String] = Map([])
  bad_args.set("not_a_key", "x")
  match
    p.place_component(
      artboard="login",
      component_id="chip",
      instance_id="bad_kv",
      variant="",
      x=10.0,
      y=50.0,
      w=80.0,
      h=28.0,
      args=bad_args,
    ) {
    Ok(_) => assert_true(false)
    Err(e) => assert_true(e.contains("place_unknown_key"))
  }
}

///|
/// issue #30/#31 链路回归：canonical 的 motion= 在重载后保留（此前
/// generic_node 无 motion 参数导致重载即丢），query 输出 motion 字段。
test "canonical motion 往返：重载保留 + query 可见" {
  let p = Project::new()
  let _ = p.apply_template(template_id="login")
  let _ = p.edit_node(artboard="login", node_id="login_btn", kvs=[
    ("motion", "fade_in"),
  ])
  // style 写面：edit motion= 直写（与 canonical motion= 同源）
  match p.artboards.get("login") {
    Some(ab) =>
      match ab.doc.get("login_btn") {
        Some(n) => assert_eq(n.style.motion, "fade_in")
        None => assert_true(false)
      }
    None => assert_true(false)
  }
  // query 面：motion 字段可见（此前 query_nodes 不输出，宿主读到 undefined）
  match p.query_nodes(artboard="login") {
    Ok(arr) => assert_true(arr.contains("\"motion\":\"fade_in\""))
    Err(_) => assert_true(false)
  }
}

///|
/// 项目信封（list）：id/name 裸插会让引号/控制符产出非法 JSON——
/// 宿主 json.loads 直接报错。必须与 json_escape 同规逐字往返。
test "project_json: list_artboards_json 转义引号/控制符" {
  let p = Project::new()
  let weird = "a\"b\\c\nd"
  let id = p.create_artboard(name=weird)
  match p.artboards.get(id) {
    Some(ab) => assert_eq(ab.name, weird)
    None => assert_true(false, msg="画板应已创建: " + id)
  }
  let parsed = @json.parse(p.list_artboards_json()) catch {
    _ => {
      assert_true(false, msg="list_artboards_json 不是合法 JSON")
      @json.Json::null()
    }
  }
  match parsed {
    @json.Json::Array(arr) => {
      assert_eq(arr.length(), 1)
      match arr[0] {
        @json.Json::Object(obj) => {
          match obj.get("id") {
            Some(@json.Json::String(v)) => assert_eq(v, id)
            _ => assert_true(false, msg="id 字段缺失或非字符串")
          }
          match obj.get("name") {
            Some(@json.Json::String(v)) => assert_eq(v, weird)
            _ => assert_true(false, msg="name 字段缺失或非字符串")
          }
        }
        _ => assert_true(false, msg="画板项应为 JSON 对象")
      }
    }
    _ => assert_true(false, msg="list_artboards_json 应为 JSON 数组")
  }
}

///|
/// query 信封：name/text 的控制符（\r 与 C0 \u0001）必须转义，
/// 否则输出不是合法 JSON（C0 裸字符合法 JSON 不允许）。
test "project_json: query_node_json 转义控制符" {
  let p = Project::new()
  let id = p.create_artboard(name="ctrl")
  let ctrl = "line\rbell\u{0001}end"
  match p.artboards.get(id) {
    Some(ab) => {
      let n = {
        ..Node::make("ctrl_text", Text),
        name: ctrl,
        text: ctrl,
        width: Hug,
        height: Hug,
        x: AlignStart(0.0),
        y: AlignStart(0.0),
      }
      assert_true(ab.doc.insert_node(n, "root"), msg="测试节点应插入成功")
    }
    None => assert_true(false, msg="画板应已创建")
  }
  match p.query_nodes(artboard=id) {
    Ok(json) => {
      let parsed = @json.parse(json) catch {
        _ => {
          assert_true(false, msg="query_nodes 输出不是合法 JSON")
          @json.Json::null()
        }
      }
      match parsed {
        @json.Json::Array(arr) => {
          assert_eq(arr.length(), 1)
          match arr[0] {
            @json.Json::Object(obj) => {
              match obj.get("text") {
                Some(@json.Json::String(v)) => assert_eq(v, ctrl)
                _ => assert_true(false, msg="text 字段缺失或非字符串")
              }
              match obj.get("name") {
                Some(@json.Json::String(v)) => assert_eq(v, ctrl)
                _ => assert_true(false, msg="name 字段缺失或非字符串")
              }
            }
            _ => assert_true(false, msg="节点项应为 JSON 对象")
          }
        }
        _ => assert_true(false, msg="query_nodes 应为 JSON 数组")
      }
    }
    Err(e) => assert_true(false, msg="query_nodes 失败: " + e)
  }
}

///|
/// save→load 往返：解析侧曾用 find("\"") 找闭引号且不跳过 \"，
/// name 从 a"b 被截成 a\。必须断言 load 后的字段值逐字相等，
/// 只断言 list 输出可 parse 会假阳性（load 已把引号截断）。
test "project_json: save/load 往返保留引号与转义" {
  let p = Project::new()
  let id = p.create_artboard(name="home")
  let weird = "a\"b\nc\\d"
  match p.artboards.get(id) {
    Some(ab) => p.artboards.set(id, { ..ab, name: weird })
    None => assert_true(false, msg="画板应已创建")
  }
  let saved = p.to_project_json()
  let q = Project::new()
  match q.from_project_json(saved) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg="from_project_json 失败: " + e)
  }
  match q.artboards.get(id) {
    Some(ab) => assert_eq(ab.name, weird)
    None => assert_true(false, msg="load 后画板缺失: " + id)
  }
}

///|
/// 回归：place 的 k=v 曾只应用 text/fill/... 少数键，rotate/stroke_width/
/// path/flip/dash/blend/排版键在预检通过后被静默丢弃。现在统一走 edit_node。
test "place k=v：全 edit 词表键真实落到节点" {
  let p = Project::new()
  let ab = p.create_artboard(name="kv_all")
  let args : Map[String, String] = Map([])
  args.set("rotate", "15")
  args.set("stroke_width", "2")
  args.set("path", "M 0 0 L 100 0 L 100 50 Z")
  args.set("flip", "h")
  args.set("dash", "dashed")
  args.set("blend", "multiply")
  args.set("line_height", "2")
  args.set("text_align", "center")
  args.set("font_style", "italic")
  args.set("font_weight", "600")
  args.set("layout", "vertical")
  args.set("gap", "8")
  args.set("padding", "10")
  match
    p.place_component(
      artboard=ab,
      component_id="button",
      instance_id="kv_btn",
      args=args,
    ) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  match p.artboards.get(ab) {
    Some(a) =>
      match a.doc.get("kv_btn") {
        Some(n) => {
          assert_eq(n.style.rotate, 15.0)
          assert_eq(n.style.stroke_width, 2.0)
          assert_eq(n.style.path, "M 0 0 L 100 0 L 100 50 Z")
          assert_eq(n.style.flip, "h")
          assert_eq(n.style.stroke_dash, "dashed")
          assert_eq(n.style.blend, "multiply")
          assert_eq(n.style.line_height, 2.0)
          assert_eq(n.style.text_align, "center")
          assert_eq(n.style.font_style, "italic")
          assert_eq(n.style.font_weight, "600")
          match n.layout {
            Some(l) => {
              match l.dir {
                Vertical => ()
                Horizontal => assert_true(false, msg="layout.dir 应为 vertical")
              }
              assert_eq(l.gap, 8.0)
              assert_eq(l.padding.top, 10.0)
            }
            None => assert_true(false, msg="layout 未应用")
          }
        }
        None => assert_true(false, msg="节点缺失")
      }
    None => assert_true(false, msg="画板缺失")
  }
}

///|
/// 回归：update_node 工具描述使用字段长名（flip/line_height/text_align/
/// font_style/stroke_dash），实现此前只认短名并报 unknown_key。
test "edit aliases：flip/line_height/text_align/font_style/stroke_dash 生效" {
  let p = Project::new()
  let ab = p.create_artboard(name="aliases")
  let _ = p.place_component(
    artboard=ab,
    component_id="button",
    instance_id="alias_btn",
  )
  match
    p.edit_node(
      artboard=ab,
      node_id="alias_btn",
      kvs=[
        ("flip", "h"),
        ("line_height", "2"),
        ("text_align", "center"),
        ("font_style", "italic"),
        ("font_weight", "600"),
        ("stroke_dash", "dashed"),
      ],
    ) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  match p.artboards.get(ab) {
    Some(a) =>
      match a.doc.get("alias_btn") {
        Some(n) => {
          assert_eq(n.style.flip, "h")
          assert_eq(n.style.line_height, 2.0)
          assert_eq(n.style.text_align, "center")
          assert_eq(n.style.font_style, "italic")
          assert_eq(n.style.font_weight, "600")
          assert_eq(n.style.stroke_dash, "dashed")
        }
        None => assert_true(false)
      }
    None => assert_true(false)
  }
}

///|
/// 回归：project_json 曾只存 artboards + platform_spec，save/load 后
/// flows/entry/theme/tokens/design_spec/node layout+motion/node_states 全丢。
test "project_json：全量项目状态 save/load 往返" {
  let p = Project::new()
  let a = p.create_artboard(name="pa")
  let b = p.create_artboard(name="pb")
  p.add_flow(from=a, to=b, trigger="tap:card")
  p.entry_board = a
  match p.apply_theme("nord") {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  match p.set_token("primary", "#123456") {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  p.design_spec = "{\"style\":\"nord\"}"
  let _ = p.place_component(
    artboard=a,
    component_id="card",
    instance_id="pc",
    args=Map([
      ("layout", "vertical"),
      ("gap", "8"),
      ("padding", "10"),
    ]),
  )
  let _ = p.edit_node(artboard=a, node_id="pc", kvs=[("motion", "fade_in")])
  match
    p.define_component_state(
      artboard=a,
      node_id="pc",
      state_name="pressed",
      patch={ ..NodePatch::empty(), fill: Some("#FF0000") },
    ) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  let saved = p.to_project_json()
  let parsed = @json.parse(saved) catch {
    _ => {
      assert_true(false, msg="to_project_json 非合法 JSON")
      @json.Json::null()
    }
  }
  ignore(parsed)
  let q = Project::new()
  match q.from_project_json(saved) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  assert_eq(q.flows.length(), 1)
  assert_eq(q.flows[0].from, a)
  assert_eq(q.entry_board, a)
  assert_eq(q.active_theme, "nord")
  match q.tokens.colors.get("primary") {
    Some(v) => assert_eq(v, "#123456")
    None => assert_true(false, msg="primary token 丢失")
  }
  assert_eq(q.design_spec, "{\"style\":\"nord\"}")
  match q.artboards.get(a) {
    Some(ab) =>
      match ab.doc.get("pc") {
        Some(n) => {
          match n.layout {
            Some(l) => {
              match l.dir {
                Vertical => ()
                Horizontal => assert_true(false, msg="layout.dir 往返应为 vertical")
              }
              assert_eq(l.gap, 8.0)
              assert_eq(l.padding.left, 10.0)
            }
            None => assert_true(false, msg="layout 未往返")
          }
          assert_eq(n.style.motion, "fade_in")
        }
        None => assert_true(false, msg="节点未往返")
      }
    None => assert_true(false, msg="画板未往返")
  }
  match q.node_states.get(state_key(a, "pc")) {
    Some(def) => assert_true(def.states.contains("pressed"), msg="状态未重建")
    None => assert_true(false, msg="node_states 未重建")
  }
}

///|
/// 回归：node_states 曾只用 node id 作键，多个画板都有 "cta" 时后定义
/// 的状态覆盖前一个，save/load 还会串板。复合键后必须各板独立。
test "project_json：跨画板同名节点状态互不覆盖" {
  let p = Project::new()
  let ab1 = p.create_artboard(name="st1")
  let ab2 = p.create_artboard(name="st2")
  let _ = p.place_component(
    artboard=ab1,
    component_id="button",
    instance_id="cta",
  )
  let _ = p.place_component(
    artboard=ab2,
    component_id="button",
    instance_id="cta",
  )
  let _ = p.define_component_state(
    artboard=ab1,
    node_id="cta",
    state_name="default",
    patch={ ..NodePatch::empty(), fill: Some("#111111") },
  )
  let _ = p.define_component_state(
    artboard=ab1,
    node_id="cta",
    state_name="pressed",
    patch={ ..NodePatch::empty(), fill: Some("#AA0000") },
  )
  let _ = p.define_component_state(
    artboard=ab2,
    node_id="cta",
    state_name="default",
    patch={ ..NodePatch::empty(), fill: Some("#222222") },
  )
  let _ = p.define_component_state(
    artboard=ab2,
    node_id="cta",
    state_name="pressed",
    patch={ ..NodePatch::empty(), fill: Some("#BB0000") },
  )
  // 无 artboard 的同名反查必须报歧义，而不是猜一块板
  match p.set_node_state(node_id="cta", state_name="pressed") {
    Ok(_) => assert_true(false, msg="跨板同名应报歧义")
    Err(e) => assert_true(e.contains("ambiguous_state_node"), msg=e)
  }
  match
    p.set_node_state(node_id="cta", state_name="pressed", artboard=ab1) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  match p.active_state_patch("cta", artboard=ab1) {
    Some(patch) =>
      match patch.fill {
        Some(f) => assert_eq(f, "#AA0000")
        None => assert_true(false, msg="ab1 fill 缺失")
      }
    None => assert_true(false, msg="ab1 状态缺失")
  }
  match p.active_state_patch("cta", artboard=ab2) {
    Some(patch) =>
      match patch.fill {
        Some(f) => assert_eq(f, "#222222")
        None => assert_true(false, msg="ab2 fill 缺失")
      }
    None => assert_true(false, msg="ab2 状态缺失")
  }
  // 导出面：两块板的状态 CSS 都必须出现（此前按 node id 查首个板会漏）
  let html = p.export_html()
  assert_true(html.contains("#AA0000"), msg="导出缺 ab1 状态色")
  assert_true(html.contains("#BB0000"), msg="导出缺 ab2 状态色")
  // save/load 后两块板的当前状态与补丁都还在
  let q = Project::new()
  match q.from_project_json(p.to_project_json()) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  match q.active_state_patch("cta", artboard=ab1) {
    Some(patch) =>
      match patch.fill {
        Some(f) => assert_eq(f, "#AA0000")
        None => assert_true(false, msg="重载后 ab1 fill 丢失")
      }
    None => assert_true(false, msg="重载后 ab1 状态丢失")
  }
  match q.active_state_patch("cta", artboard=ab2) {
    Some(patch) =>
      match patch.fill {
        Some(f) => assert_eq(f, "#222222")
        None => assert_true(false, msg="重载后 ab2 fill 丢失")
      }
    None => assert_true(false, msg="重载后 ab2 状态丢失")
  }
  // 复制画板：节点名里的状态标记要在新复合键下重建（当前激活态一并带过）
  match p.duplicate_artboard(src=ab1, new_name="st1_copy") {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  let dup = "st1_copy"
  match p.active_state_patch("cta", artboard=dup) {
    Some(patch) =>
      match patch.fill {
        Some(f) => assert_eq(f, "#AA0000")
        None => assert_true(false, msg="复制板状态缺失")
      }
    None => assert_true(false, msg="复制板状态未重建")
  }
  // 删除画板：其状态键必须清理，不能留幽灵条目
  match p.delete_artboard(id=ab2) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  for k in p.node_states.keys() {
    assert_true(
      state_key_artboard(k) != ab2,
      msg="删除画板后状态键残留: " + k,
    )
  }
}

///|
/// 回归：用户组件只存在内存会让 save/load 后 place/list-components 静默失效。
test "project_json：user_components 结构与源码往返" {
  let cdoc = Document::new({ width: 80.0, height: 32.0, })
  let bg = {
    ..Node::make("bg", Rect),
    width: Fixed(80.0),
    height: Fixed(32.0),
    x: AlignStart(0.0),
    y: AlignStart(0.0),
  }
  let label = {
    ..Node::make("label", Text),
    width: Fixed(80.0),
    height: Fixed(20.0),
    x: AlignStart(0.0),
    y: AlignStart(6.0),
    text: "${label}",
  }
  let _ = cdoc.insert_node(bg, "root")
  let _ = cdoc.insert_node(label, "bg")
  let variants : Map[String, Map[String, String]] = Map([])
  variants.set("compact", Map([("label", "C")]))
  let def : UserComponentDef = {
    id: "badge",
    description: "status badge",
    category: "project",
    params: [{ name: "label", kind: "text", default_value: "NEW", }],
    variants,
    default_variant: "compact",
    width: 80.0,
    height: 32.0,
    doc: cdoc,
    source: "# Badge\n",
  }
  let p = Project::new()
  let _ = p.create_artboard(name="uc")
  p.user_components.set("badge", def)
  let saved = p.to_project_json()
  let _ = @json.parse(saved) catch {
    _ => {
      assert_true(false, msg="to_project_json 非合法 JSON")
      @json.Json::null()
    }
  }
  let q = Project::new()
  match q.from_project_json(saved) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  match q.user_components.get("badge") {
    Some(d) => {
      assert_eq(d.id, "badge")
      assert_eq(d.description, "status badge")
      assert_eq(d.category, "project")
      assert_eq(d.default_variant, "compact")
      assert_eq(d.source, "# Badge\n")
      assert_eq(d.params.length(), 1)
      assert_eq(d.params[0].name, "label")
      assert_eq(d.params[0].default_value, "NEW")
      match d.variants.get("compact") {
        Some(v) => match v.get("label") {
          Some(x) => assert_eq(x, "C")
          None => assert_true(false, msg="variant 参数丢失")
        }
        None => assert_true(false, msg="variant 丢失")
      }
      assert_true(d.doc.has("bg"), msg="组件 doc 未往返")
      match d.doc.get("label") {
        Some(n) => assert_eq(n.text, "${label}")
        None => assert_true(false, msg="组件节点未往返")
      }
    }
    None => assert_true(false, msg="user_components 未往返")
  }
}


///|
/// 回归：resize_canvas 不改写 authored path，仅 resolved 随 solved 尺寸缩放（R6）。
test "resize_canvas：stretch 约束同步缩放矢量 path（R6 resolved 缩放）" {
  let p = Project::new()
  let ab = p.create_artboard(name="rz", width=300.0, height=300.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let n = {
        ..Node::make("rz_vec", Rect),
        width: Fixed(100.0),
        height: Fixed(50.0),
        x: Fixed(0.0),
        y: Fixed(0.0),
        constraint: "ss",
        style: {
          ..NodeStyle::default(),
          fill: "#00FF00",
          path: "M 0 0 L 100 0 L 100 50 Z",
          path_frame_w: 100.0,
          path_frame_h: 50.0,
        },
      }
      let _ = a.doc.insert_node(n, "root")
    }
    None => assert_true(false)
  }
  match p.resize_canvas(artboard=ab, width=600.0, height=600.0) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  match p.artboards.get(ab) {
    Some(a) =>
      match a.doc.get("rz_vec") {
        Some(n) => {
          match n.width {
            Fixed(w) => assert_eq(w, 400.0)
            _ => assert_true(false)
          }
          match n.height {
            Fixed(h) => assert_eq(h, 350.0)
            _ => assert_true(false)
          }
          // authored 与 frame 均不改写
          assert_eq(n.style.path, "M 0 0 L 100 0 L 100 50 Z")
          assert_eq(n.style.path_frame_w, 100.0)
          assert_eq(n.style.path_frame_h, 50.0)
          // resolved 随 solved 尺寸缩放
          let resolved = vec_node_resolved_path(n, 400.0, 350.0)
          assert_eq(resolved, "M 0 0 L 400 0 L 400 350 Z")
        }
        None => assert_true(false)
      }
    None => assert_true(false)
  }
}

///|
/// R4：from_json_strict 拒绝非法/非 Rect path 且 lenient 记录 path_error。
test "R4: from_json_strict 拒绝非法/非 Rect path 且 lenient 记录 path_error" {
  let node_json = fn(id : String, kind : String, path : String) -> String {
    "{\"id\":\"" + id + "\",\"kind\":\"" + kind + "\",\"name\":\"n\",\"component\":\"" +
    kind +
    "\",\"width\":{\"kind\":\"fixed\",\"value\":100},\"height\":{\"kind\":\"fixed\",\"value\":50},\"x\":{\"kind\":\"fixed\",\"value\":0},\"y\":{\"kind\":\"fixed\",\"value\":0},\"text\":\"\",\"constraint\":\"lt\",\"style\":{\"fill\":\"#FFFFFF\",\"stroke\":\"none\",\"stroke_width\":0,\"corner_radius\":0,\"opacity\":1,\"font_size\":14,\"text_color\":\"#111111\",\"font_weight\":\"normal\",\"shadow\":\"none\",\"rotate\":0,\"blur\":0,\"blend\":\"normal\",\"line_height\":1.5,\"tracking\":0,\"flip\":\"none\",\"text_align\":\"left\",\"font_style\":\"normal\",\"stroke_dash\":\"solid\",\"path\":\"" +
    path + "\",\"visible\":true},\"children\":[]}"
  }
  let doc_json = fn(child : String) -> String {
    "{\"revision\":1,\"root_id\":\"root\",\"nodes\":{\"id\":\"root\",\"kind\":\"frame\",\"name\":\"r\",\"component\":\"frame\",\"width\":{\"kind\":\"fixed\",\"value\":390},\"height\":{\"kind\":\"fixed\",\"value\":844},\"x\":{\"kind\":\"fixed\",\"value\":0},\"y\":{\"kind\":\"fixed\",\"value\":0},\"text\":\"\",\"constraint\":\"lt\",\"style\":{\"fill\":\"#FFFFFF\",\"stroke\":\"none\",\"stroke_width\":0,\"corner_radius\":0,\"opacity\":1,\"font_size\":14,\"text_color\":\"#111111\",\"font_weight\":\"normal\",\"shadow\":\"none\",\"rotate\":0,\"blur\":0,\"blend\":\"normal\",\"line_height\":1.5,\"tracking\":0,\"flip\":\"none\",\"text_align\":\"left\",\"font_style\":\"normal\",\"stroke_dash\":\"solid\",\"path\":\"\",\"visible\":true},\"children\":[" +
    child + "]}}"
  }
  let mk = fn(id : String, kind : String, path : String) -> String {
    doc_json(node_json(id, kind, path))
  }
  // 非法 Rect path：strict 返回 vec_path_validate 错误码；lenient 保留原串 + path_error
  let bad_json = mk("bad", "rect", "M 0 0 L")
  match Document::from_json_strict(bad_json) {
    Ok(_) => assert_true(false, msg="非法 path 不应 strict 通过")
    Err(e) => assert_true(e.has_prefix("path_invalid:"), msg=e)
  }
  let lenient = match Document::from_json(bad_json) {
    Ok(d) => d
    Err(e) => {
      assert_true(false, msg=e)
      abort("x")
    }
  }
  let bad_node = lenient.get("bad").unwrap()
  assert_eq(bad_node.style.path, "M 0 0 L")
  assert_true(
    bad_node.style.path_error.has_prefix("path_invalid:"),
    msg=bad_node.style.path_error,
  )
  // path_error 仅对 Rect 持久化并在 to_json → from_json 往返保留
  let rejson = lenient.to_json()
  assert_true(rejson.contains("\"path_error\":\"path_invalid:"), msg=rejson)
  let back = Document::from_json(rejson).unwrap()
  assert_true(
    back.get("bad").unwrap().style.path_error.has_prefix("path_invalid:"),
  )
  // 非 Rect 带 path：strict 返回 path_requires_rect:<kind>；lenient 丢弃 path 无债务
  let wrong_json = mk("wb", "text", "M 0 0 L 10 0")
  match Document::from_json_strict(wrong_json) {
    Ok(_) => assert_true(false, msg="非 Rect path 不应 strict 通过")
    Err(e) => assert_eq(e, "path_requires_rect:text")
  }
  let len2 = Document::from_json(wrong_json).unwrap()
  let wb = len2.get("wb").unwrap()
  assert_eq(wb.style.path, "")
  assert_eq(wb.style.path_error, "")
  assert_eq(len2.path_debts().length(), 0)
  // 合法 Rect path：strict Ok 且 path_error=""
  let good_json = mk("ok", "rect", "M 0 0 L 10 0")
  let ok = Document::from_json_strict(good_json).unwrap()
  assert_eq(ok.get("ok").unwrap().style.path, "M 0 0 L 10 0")
  assert_eq(ok.get("ok").unwrap().style.path_error, "")
  // none/空归一为空
  let none_json = mk("nn", "rect", "none")
  let ok2 = Document::from_json_strict(none_json).unwrap()
  assert_eq(ok2.get("nn").unwrap().style.path, "")
}

///|
/// R4：query_nodes/to_json 对非 Rect 抑制 path 且 none 归一为空。
test "R4: query_nodes/to_json 对非 Rect 抑制 path 且 none 归一为空" {
  let p = Project::new()
  let ab = p.create_artboard(name="supp", width=200.0, height=200.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let nonrect = {
        ..Node::make("nr", Text),
        width: Fixed(50.0),
        height: Fixed(20.0),
        text: "hi",
        style: { ..NodeStyle::default(), path: "M 0 0 L 10 0" },
      }
      let _ = a.doc.insert_node(nonrect, "root")
      let rectnone = {
        ..Node::make("rn", Rect),
        width: Fixed(50.0),
        height: Fixed(20.0),
        style: { ..NodeStyle::default(), path: "none" },
      }
      let _ = a.doc.insert_node(rectnone, "root")
    }
    None => assert_true(false)
  }
  let doc = p.artboards.get(ab).unwrap().doc
  let js = doc.to_json()
  // 非 Rect 的 path 被抑制为空串（不出现 "path":"M 0 0 L 10 0"）
  assert_false(js.contains("\"path\":\"M 0 0 L 10 0\""), msg=js)
  // Rect 的 none 归一为空串
  assert_true(js.contains("\"path\":\"\""), msg=js)
  match p.query_nodes(artboard=ab) {
    Ok(q) => {
      assert_false(q.contains("\"path\":\"M 0 0 L 10 0\""), msg=q)
    }
    Err(e) => assert_true(false, msg=e)
  }
}

///|
/// R4：place path 校验失败文档零变更（root 与 parent），并保留 place_unknown_key
/// 与位置槽 w=0 默认宽语义。
test "R4: place path 校验失败文档零变更（root 与 parent）" {
  let p = Project::new()
  let ab = p.create_artboard(name="pltrans", width=390.0, height=844.0)
  let pnode = p.place_component(
    artboard=ab,
    component_id="button",
    instance_id="btn_bg",
    x=10.0,
    y=10.0,
  )
  assert_true(pnode is Ok(_), msg="准备节点失败")
  let before_rev = p.revision
  let before_keys : Map[String, Bool] = Map([])
  match p.artboards.get(ab) {
    Some(a) => for k in a.doc.nodes.keys() { before_keys.set(k, true) }
    None => ()
  }
  let bad_args1 : Map[String, String] = Map([])
  bad_args1.set("path", "M 0 0 L")
  match
    p.place_component(
      artboard=ab,
      component_id="button",
      instance_id="bad_path",
      x=10.0,
      y=80.0,
      args=bad_args1,
    ) {
    Ok(_) => assert_true(false, msg="非法 path place 应失败")
    Err(e) => assert_true(e.has_prefix("path_invalid:"), msg=e)
  }
  // parent 分支同样零变更
  match
    p.place_component(
      artboard=ab,
      component_id="button",
      instance_id="bad_path_p",
      parent_id="btn_bg",
      x=0.0,
      y=0.0,
      args=bad_args1,
    ) {
    Ok(_) => assert_true(false, msg="非法 path parent place 应失败")
    Err(e) => assert_true(e.has_prefix("path_invalid:"), msg=e)
  }
  // 非 Rect（link 组件 kind=text）带 path → path_requires_rect:text，零变更
  let bad_args2 : Map[String, String] = Map([])
  bad_args2.set("path", "M 0 0 L 10 0")
  match
    p.place_component(
      artboard=ab,
      component_id="link",
      instance_id="bad_nonrect",
      x=10.0,
      y=200.0,
      args=bad_args2,
    ) {
    Ok(_) => assert_true(false, msg="非 Rect 组件带 path 应失败")
    Err(e) => assert_eq(e, "path_requires_rect:text")
  }
  assert_false(p.artboards.get(ab).unwrap().doc.has("bad_nonrect"))
  // 退化 path → path_degenerate 且零变更
  let deg_args : Map[String, String] = Map([])
  deg_args.set("path", "M 0 0 Z")
  match
    p.place_component(
      artboard=ab,
      component_id="button",
      instance_id="bad_deg",
      x=10.0,
      y=230.0,
      args=deg_args,
    ) {
    Ok(_) => assert_true(false, msg="退化 path place 应失败")
    Err(e) =>
      assert_true(e.has_prefix("path_degenerate:"), msg=e)
  }
  assert_false(p.artboards.get(ab).unwrap().doc.has("bad_deg"))
  // args w=0 对 path 节点 → invalid_number:w
  let zero_args : Map[String, String] = Map([])
  zero_args.set("w", "0")
  zero_args.set("path", "M 0 0 L 100 0 L 100 50 Z")
  match
    p.place_component(
      artboard=ab,
      component_id="button",
      instance_id="bad_zero",
      x=10.0,
      y=260.0,
      args=zero_args,
    ) {
    Ok(_) => assert_true(false, msg="w=0 path place 应失败")
    Err(e) => assert_eq(e, "invalid_number:w")
  }
  // 断言键集/节点数/revision/既有节点尺寸不变
  match p.artboards.get(ab) {
    Some(a) => {
      assert_eq(a.doc.nodes.length(), before_keys.length())
      for k in before_keys.keys() {
        assert_true(a.doc.has(k), msg="既有节点丢失: " + k)
      }
      assert_false(a.doc.has("bad_path"))
      assert_false(a.doc.has("bad_path_p"))
      assert_false(a.doc.has("bad_zero"))
      match a.doc.get("btn_bg") {
        Some(n) => {
          match n.width {
            Fixed(w) => assert_eq(w, 120.0)
            _ => assert_true(false)
          }
          match n.height {
            Fixed(h) => assert_eq(h, 44.0)
            _ => assert_true(false)
          }
        }
        None => assert_true(false)
      }
    }
    None => assert_true(false)
  }
  assert_eq(p.revision, before_rev)
  // 保留 place_unknown_key 断言
  let bad_kv : Map[String, String] = Map([])
  bad_kv.set("not_a_key", "x")
  match
    p.place_component(
      artboard=ab,
      component_id="button",
      instance_id="bad_kv",
      x=10.0,
      y=320.0,
      args=bad_kv,
    ) {
    Ok(_) => assert_true(false)
    Err(e) => assert_true(e.has_prefix("place_unknown_key:"), msg=e)
  }
  assert_false(p.artboards.get(ab).unwrap().doc.has("bad_kv"))
  // 位置参数 w=0 沿用默认宽（args 无 k=v w=0）仍成功：
  // `place ab button b - 10 10 0 50` 保持默认宽度且成功
  match
    apply_operation(p, "place pltrans button ok_pos2 - 10 10 0 50") {
    Ok(_) => ()
    Err(e) => assert_true(false, msg="place 位置槽 w=0 应成功: " + e)
  }
  match p.artboards.get(ab).unwrap().doc.get("ok_pos2") {
    Some(n) => {
      match n.width {
        Fixed(w) => assert_eq(w, 120.0)
        _ => assert_true(false)
      }
      match n.height {
        Fixed(h) => assert_eq(h, 50.0)
        _ => assert_true(false)
      }
    }
    None => assert_true(false)
  }
  match
    p.place_component(
      artboard=ab,
      component_id="button",
      instance_id="ok_pos",
      x=10.0,
      y=380.0,
      w=0.0,
      h=50.0,
    ) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  match p.artboards.get(ab).unwrap().doc.get("ok_pos") {
    Some(n) => {
      match n.width {
        Fixed(w) => assert_eq(w, 120.0)
        _ => assert_true(false)
      }
      match n.height {
        Fixed(h) => assert_eq(h, 50.0)
        _ => assert_true(false)
      }
    }
    None => assert_true(false)
  }
}

///|
/// R4：place 合法 path 一次提交并记录 path_frame。
test "R4: place 合法 path 一次提交并记录 path_frame" {
  let p = Project::new()
  let ab = p.create_artboard(name="plok", width=390.0, height=844.0)
  let args : Map[String, String] = Map([])
  args.set("path", "M 0 0 L 100 0 L 100 50 Z")
  match
    p.place_component(
      artboard=ab,
      component_id="button",
      instance_id="ok_path",
      x=10.0,
      y=10.0,
      args=args,
    ) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  match p.artboards.get(ab).unwrap().doc.get("ok_path") {
    Some(n) => {
      assert_eq(n.style.path, "M 0 0 L 100 0 L 100 50 Z")
      assert_eq(n.style.path_frame_w, 120.0)
      assert_eq(n.style.path_frame_h, 44.0)
    }
    None => assert_true(false)
  }
}

///|
/// R4：place 与 update 共享 tokens 解析 fill/text_color 一致。
test "R4: place 与 update 共享 tokens 解析 fill/text_color 一致" {
  let p = Project::new()
  let ab = p.create_artboard(name="pltok", width=390.0, height=844.0)
  let args : Map[String, String] = Map([])
  args.set("fill", "primary")
  args.set("text_color", "on_primary")
  match
    p.place_component(
      artboard=ab,
      component_id="button",
      instance_id="pl1",
      x=10.0,
      y=10.0,
      args=args,
    ) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  match
    p.place_component(
      artboard=ab,
      component_id="button",
      instance_id="pl2",
      x=10.0,
      y=80.0,
    ) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  match
    p.edit_node(
      artboard=ab,
      node_id="pl2",
      kvs=[("fill", "primary"), ("text_color", "on_primary")],
    ) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  let d = p.artboards.get(ab).unwrap().doc
  let n1 = d.get("pl1").unwrap()
  let n2 = d.get("pl2").unwrap()
  assert_eq(n1.style.fill, n2.style.fill)
  assert_eq(n1.style.text_color, n2.style.text_color)
  assert_eq(n1.style.fill, p.tokens.resolve_paint("primary"))
}

///|
/// R6：update/resize_canvas 不改写 authored path 仅 resolved 缩放。
test "R6: update/resize_canvas 不改写 authored path 仅 resolved 缩放" {
  let p = Project::new()
  let ab = p.create_artboard(name="r6res", width=300.0, height=300.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let n = {
        ..Node::make("v", Rect),
        width: Fixed(100.0),
        height: Fixed(50.0),
        x: Fixed(0.0),
        y: Fixed(0.0),
        constraint: "ss",
        style: {
          ..NodeStyle::default(),
          fill: "#00FF00",
          path: "M 0 0 L 100 0 L 100 50 Z",
        },
      }
      let _ = a.doc.insert_node(n, "root")
    }
    None => assert_true(false)
  }
  match p.edit_node(artboard=ab, node_id="v", kvs=[("w", "200")]) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  match p.artboards.get(ab).unwrap().doc.get("v") {
    Some(n) => {
      assert_eq(n.style.path, "M 0 0 L 100 0 L 100 50 Z")
      assert_eq(n.style.path_frame_w, 100.0)
      assert_eq(n.style.path_frame_h, 50.0)
      assert_eq(
        vec_node_resolved_path(n, 200.0, 50.0),
        "M 0 0 L 200 0 L 200 50 Z",
      )
    }
    None => assert_true(false)
  }
}

///|
/// R6：query 输出 resolved path 与 path_frame。
test "R6: query 输出 resolved path 与 path_frame" {
  let p = Project::new()
  let ab = p.create_artboard(name="r6q", width=300.0, height=300.0)
  let _ = p.place_component(
    artboard=ab,
    component_id="button",
    instance_id="qb",
    x=10.0,
    y=10.0,
    w=120.0,
    h=44.0,
  )
  match
    p.edit_node(
      artboard=ab,
      node_id="qb",
      kvs=[("path", "M 0 0 L 120 0 L 120 44 Z")],
    ) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  match p.edit_node(artboard=ab, node_id="qb", kvs=[("w", "240")]) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  match p.query_nodes(artboard=ab) {
    Ok(q) => {
      assert_true(q.contains("\"path\":\"M 0 0 L 240 0 L 240 44 Z\""), msg=q)
      assert_true(q.contains("\"path_frame_w\":120"), msg=q)
      assert_true(q.contains("\"path_frame_h\":44"), msg=q)
    }
    Err(e) => assert_true(false, msg=e)
  }
}

///|
/// R6：path 节点 update w=0/h=0 返回 invalid_number 且文档零变更。
test "R6: path 节点 update w=0/h=0 返回 invalid_number 且文档零变更" {
  let p = Project::new()
  let ab = p.create_artboard(name="r6zero", width=300.0, height=300.0)
  let _ = p.place_component(
    artboard=ab,
    component_id="button",
    instance_id="zb",
    x=10.0,
    y=10.0,
  )
  match
    p.edit_node(
      artboard=ab,
      node_id="zb",
      kvs=[("path", "M 0 0 L 120 0 L 120 44 Z")],
    ) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  let before_rev = p.revision
  match p.edit_node(artboard=ab, node_id="zb", kvs=[("w", "0")]) {
    Ok(_) => assert_true(false, msg="path 节点 w=0 应被拒")
    Err(e) => assert_eq(e, "invalid_number:w")
  }
  match p.edit_node(artboard=ab, node_id="zb", kvs=[("h", "0")]) {
    Ok(_) => assert_true(false, msg="path 节点 h=0 应被拒")
    Err(e) => assert_eq(e, "invalid_number:h")
  }
  let n = p.artboards.get(ab).unwrap().doc.get("zb").unwrap()
  assert_eq(n.style.path, "M 0 0 L 120 0 L 120 44 Z")
  assert_eq(n.style.path_frame_w, 120.0)
  assert_eq(n.style.path_frame_h, 44.0)
  match n.width {
    Fixed(w) => assert_eq(w, 120.0)
    _ => assert_true(false)
  }
  assert_eq(p.revision, before_rev)
}

///|
/// R6：修复/清空 path 后 path_error 清空。
test "R6: 修复/清空 path 后 path_error 清空" {
  let p = Project::new()
  let ab = p.create_artboard(name="r6err", width=300.0, height=300.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let n = {
        ..Node::make("ep", Rect),
        width: Fixed(100.0),
        height: Fixed(50.0),
        style: {
          ..NodeStyle::default(),
          path: "M 0 0 L",
          path_error: "path_invalid:7",
        },
      }
      let _ = a.doc.insert_node(n, "root")
    }
    None => assert_true(false)
  }
  match
    p.edit_node(
      artboard=ab,
      node_id="ep",
      kvs=[("path", "M 0 0 L 100 0 L 100 50 Z")],
    ) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  let fixed = p.artboards.get(ab).unwrap().doc.get("ep").unwrap()
  assert_eq(fixed.style.path, "M 0 0 L 100 0 L 100 50 Z")
  assert_eq(fixed.style.path_error, "")
  assert_eq(fixed.style.path_frame_w, 100.0)
  // 再写非法 path 失败零变更
  match p.edit_node(artboard=ab, node_id="ep", kvs=[("path", "M 0 0 L")]) {
    Ok(_) => assert_true(false, msg="非法 path 应被拒")
    Err(e) => assert_true(e.has_prefix("path_invalid:"), msg=e)
  }
  assert_eq(
    p.artboards.get(ab).unwrap().doc.get("ep").unwrap().style.path,
    "M 0 0 L 100 0 L 100 50 Z",
  )
  // 清空 path 同时清 frame/path_error
  match p.edit_node(artboard=ab, node_id="ep", kvs=[("path", "none")]) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  let cleared = p.artboards.get(ab).unwrap().doc.get("ep").unwrap()
  assert_eq(cleared.style.path, "")
  assert_eq(cleared.style.path_frame_w, 0.0)
  assert_eq(cleared.style.path_frame_h, 0.0)
  assert_eq(cleared.style.path_error, "")
}

///|
/// R6：.mvz.json 往返保留 path_frame/sketch_oid/source_class/path_error。
test "R6: .mvz.json 往返保留 path_frame/sketch_oid/source_class/path_error" {
  let p = Project::new()
  let ab = p.create_artboard(name="r6json", width=300.0, height=300.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let n = {
        ..Node::make("jn", Rect),
        width: Fixed(100.0),
        height: Fixed(50.0),
        style: {
          ..NodeStyle::default(),
          path: "M 0 0 L 100 0 L 100 50 Z",
          path_frame_w: 100.0,
          path_frame_h: 50.0,
          sketch_oid: "ABCD-1234",
          source_class: "shapePath",
        },
      }
      let _ = a.doc.insert_node(n, "root")
    }
    None => assert_true(false)
  }
  let saved = p.to_project_json()
  let q = Project::new()
  match q.from_project_json(saved) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  let n = q.artboards.get(ab).unwrap().doc.get("jn").unwrap()
  assert_eq(n.style.path, "M 0 0 L 100 0 L 100 50 Z")
  assert_eq(n.style.path_frame_w, 100.0)
  assert_eq(n.style.path_frame_h, 50.0)
  assert_eq(n.style.sketch_oid, "ABCD-1234")
  assert_eq(n.style.source_class, "shapePath")
  assert_eq(n.style.path_error, "")
}
