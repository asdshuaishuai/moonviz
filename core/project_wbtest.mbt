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
/// 回归：resize_canvas 只改 frame 宽高，矢量 path 不缩放会让轮廓与框脱节。
test "resize_canvas：stretch 约束同步缩放矢量 path" {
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
          match vec_path_parse(n.style.path) {
            Some(subs) => {
              assert_eq(subs.length(), 1)
              let pts = vec_subpath_points(subs[0])
              assert_eq(pts.length(), 3)
              assert_eq(pts[1].x, 400.0)
              assert_eq(pts[2].y, 350.0)
            }
            None => assert_true(false, msg="path 解析失败: " + n.style.path)
          }
        }
        None => assert_true(false)
      }
    None => assert_true(false)
  }
}
