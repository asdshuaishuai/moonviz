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
