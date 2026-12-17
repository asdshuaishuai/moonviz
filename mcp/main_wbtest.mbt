///|
/// 漂移守卫：list_tools()（core/agent_api.mbt 单一事实源）注册的每个工具
/// 都必须在 mcp execute_tool 有对应分支。此前 ops_registry_wbtest 只锚定
/// op_entries ↔ apply_operation，新增工具漏写 MCP 臂会全绿通过、运行时
/// tools/call 才炸——本测试让漏臂当场红。空参数逐个调用：已注册臂对空参
/// 统一返回各自的 missing/error 信封，唯独漏臂落 _ => unknown_tool。
test "MCP：list_tools 注册表与 execute_tool 分支对齐" {
  for t in @core.list_tools().iter() {
    let line = "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"" +
      t.name +
      "\",\"arguments\":{}}}"
    let resp = execute_tool(line, t.name)
    assert_true(
      !resp.contains("unknown_tool"),
      msg="工具 \{t.name} 未在 execute_tool 注册分支: \{resp}",
    )
  }
  // 守卫自身有效性：未注册工具名必须落 unknown_tool（否则本测试空转）
  let ghost = execute_tool(
    "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"definitely_not_a_tool\",\"arguments\":{}}}",
    "definitely_not_a_tool",
  )
  assert_true(ghost.contains("unknown_tool"))
}

///|
/// H5 契约（MCP 通道）：export_html/export_svg 的 preview 内嵌多行文本，
/// 必须过 json_escape——裸插会把真实换行写进信封 JSON 字符串（控制字符
/// 非法），宿主解析 content[0].text 即炸。断言信封单行无裸换行、且换行
/// 以 \n 转义形态在场（守卫转义真的生效而非 preview 恰好无换行）。
test "MCP：export_html/export_svg 信封为合法 JSON（preview 过转义）" {
  let _ = g_project.create_artboard(name="h5a")
  let resp_h = execute_tool(
    "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"export_html\",\"arguments\":{}}}",
    "export_html",
  )
  assert_true(resp_h.contains("\"ok\":true,\"html_length\":"))
  assert_false(
    resp_h.contains("\n"),
    msg="html 信封含裸换行（非法 JSON）",
  )
  assert_true(resp_h.contains("\\n"), msg="preview 换行应为转义形态")
  let resp_s = execute_tool(
    "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"export_svg\",\"arguments\":{\"artboard\":\"h5a\"}}}",
    "export_svg",
  )
  assert_true(resp_s.contains("\"ok\":true,\"svg_length\":"))
  // svg preview 前 100 字符可能恰好无换行，核心契约是信封内无裸换行
  //（转义形态在场已由 html 侧断言守卫）
  assert_false(
    resp_s.contains("\n"),
    msg="svg 信封含裸换行（非法 JSON）",
  )
}

///|
/// 回归：MCP 的 args 串必须按 CLI 的引号协议切分。此前直接 split(" ")
/// 会把 text="Hello There" 切成 text="Hello / There"，返回 invalid_arg。
test "MCP：update/place args 支持引号内空格" {
  let _ = g_project.create_artboard(name="mcp_quote")
  let _ = g_project.place_component(
    artboard="mcp_quote",
    component_id="button",
    instance_id="b1",
  )
  let upd = execute_tool(
    "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"update_node\",\"arguments\":{\"artboard\":\"mcp_quote\",\"node_id\":\"b1\",\"args\":\"text=\\\"Hello There\\\" fill=\\\"#123456\\\"\"}}}",
    "update_node",
  )
  assert_true(!upd.contains("invalid_arg"), msg=upd)
  assert_true(upd.contains("\"ok\":true"), msg=upd)
  let q = execute_tool(
    "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"query_nodes\",\"arguments\":{\"artboard\":\"mcp_quote\"}}}",
    "query_nodes",
  )
  assert_true(q.contains("Hello There"), msg=q)
  let placed = execute_tool(
    "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"place_component\",\"arguments\":{\"artboard\":\"mcp_quote\",\"component_id\":\"button\",\"instance_id\":\"b2\",\"x\":0,\"y\":0,\"args\":\"text=\\\"Sign In\\\"\"}}}",
    "place_component",
  )
  assert_true(placed.contains("\"ok\":true"), msg=placed)
}

///|
/// define_state 的 k=v 曾用 `_ => ()` 静默吞掉未知键：Agent 收到
/// `{"ok":true}` 却没定义任何字段。未知键与缺 "=" 的 token 都必须报错。
test "MCP：define_state 拒绝未知键与坏 token" {
  let _ = g_project.create_artboard(name="mcp_state")
  let _ = g_project.place_component(
    artboard="mcp_state",
    component_id="button",
    instance_id="st1",
  )
  let unknown = execute_tool(
    "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"define_state\",\"arguments\":{\"artboard\":\"mcp_state\",\"node_id\":\"st1\",\"state_name\":\"pressed\",\"args\":\"fill=#111111 bogus=1\"}}}",
    "define_state",
  )
  assert_true(unknown.contains("unknown_key: bogus"), msg=unknown)
  let bad = execute_tool(
    "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"define_state\",\"arguments\":{\"artboard\":\"mcp_state\",\"node_id\":\"st1\",\"state_name\":\"pressed\",\"args\":\"fill=#111111 oops\"}}}",
    "define_state",
  )
  assert_true(bad.contains("invalid_kv: oops"), msg=bad)
}

///|
/// 回归：JSON 对象键序无约束，arguments 里也可能出现 "method"/"name"。
/// 此前 handle_request 用全行 find("\"method\":")/find("\"name\":")，
/// 反序请求会把 arguments 的同名键当顶层字段（unknown_tool: not_a_tool）。
/// 解析必须只认顶层 method 与 params.name；正序请求行为不变。
test "MCP：反序请求按顶层 method 与 params.name 解析" {
  let req = "{\"jsonrpc\":\"2.0\",\"id\":7,\"params\":{\"arguments\":{\"method\":\"bogus\",\"name\":\"not_a_tool\"},\"name\":\"list_components\"},\"method\":\"tools/call\"}"
  let resp = handle_request(req)
  assert_true(resp.contains("\"id\":7"), msg=resp)
  assert_false(resp.contains("unknown_tool"), msg=resp)
  assert_true(resp.contains("button"), msg=resp)
  // 正序请求：method/params.name 在常规位置，行为不变
  let normal = "{\"jsonrpc\":\"2.0\",\"id\":8,\"method\":\"tools/call\",\"params\":{\"name\":\"list_components\",\"arguments\":{}}}"
  let resp2 = handle_request(normal)
  assert_true(resp2.contains("\"id\":8"), msg=resp2)
  assert_false(resp2.contains("unknown_tool"), msg=resp2)
  assert_true(resp2.contains("button"), msg=resp2)
}

///|
/// 协议契约（JSON 转义）：method 与字符串 id 是已解码的请求字段，回填
/// 响应前必须重新转义。此前原样插值会让 `"` / `\` 裸奔、字符串 id 在
/// 首个转义引号处截断——合法请求即可让服务端输出非法 JSON（宿主
/// json.loads 直接炸）。
test "MCP：method 与字符串 id 在响应中按 JSON 转义" {
  // method 请求形态 unknown_\"evil\\path（解码后 unknown_"evil\path）
  let bad_method = "{\"jsonrpc\":\"2.0\",\"id\":9,\"method\":\"unknown_\\\"evil\\\\path\"}"
  let resp = handle_request(bad_method)
  assert_true(resp.contains("unknown_\\\"evil\\\\path"), msg=resp)
  assert_false(resp.contains("unknown_\"evil\\path"), msg=resp)
  // 字符串 id 请求形态 a\"b：回显必须是重新转义后的 "id":"a\"b"，
  // 而不是在转义引号处截断成 "id":"a\",
  let bad_id = "{\"jsonrpc\":\"2.0\",\"id\":\"a\\\"b\",\"method\":\"ping\"}"
  let resp2 = handle_request(bad_id)
  assert_true(resp2.contains("\"id\":\"a\\\"b\""), msg=resp2)
  assert_false(resp2.contains("\"id\":\"a\\\","), msg=resp2)
  // 反斜杠 id 同样解码-再编码往返一致
  let slash_id = "{\"jsonrpc\":\"2.0\",\"id\":\"a\\\\b\",\"method\":\"ping\"}"
  let resp3 = handle_request(slash_id)
  assert_true(resp3.contains("\"id\":\"a\\\\b\""), msg=resp3)
  // 无 id 的通知仍必须静默
  assert_eq(handle_request("{\"jsonrpc\":\"2.0\",\"method\":\"ping\"}"), "")
}

///|
/// json_escape_text 必须覆盖 \r、\t 与全部 C0（core/json.mbt 的 RFC 8259
/// 契约）：裸控制字符会让信封 JSON 非法。
test "MCP：json_escape_text 覆盖 \\r \\t 与全部 C0" {
  assert_eq(json_escape_text("\r"), "\\r")
  assert_eq(json_escape_text("\t"), "\\t")
  assert_eq(json_escape_text("\u{0000}"), "\\u0000")
  assert_eq(json_escape_text("\u{0008}"), "\\u0008")
  assert_eq(json_escape_text("\u{001f}"), "\\u001f")
}

///|
/// 两板 .sketch（ART2 标 isFlowHome）的 base64，供 MCP 传输层测试。
fn mcp_sketch_b64() -> String {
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
    art("ART1", "Login", 0.0, false) +
    "," +
    art("ART2", "Home", 480.0, true) +
    "]}"
  let entries : Array[(String, Bytes)] = [
    (
      "document.json",
      @utf8.encode("{\"_class\":\"document\",\"pages\":[{\"_class\":\"MSJSONFileReference\",\"_ref_class\":\"MSImmutablePage\",\"_ref\":\"pages/PAGE1\"}]}"),
    ),
    ("meta.json", @utf8.encode("{\"version\":123,\"compatibilityVersion\":99}")),
    ("user.json", @utf8.encode("{}")),
    ("pages/PAGE1.json", @utf8.encode(page)),
  ]
  let bytes = match @core.sketch_archive_write(entries) {
    Ok(b) => b
    Err(e) => abort("合成 sketch 失败：" + e)
  }
  @base64.encode(bytes.exact_view())
}

///|
test "MCP：sketch import/export/patch 信封与 entry_board 参数" {
  let saved = g_project.clone()
  let b64 = mcp_sketch_b64()
  let imported = execute_tool(
    "{\"jsonrpc\":\"2.0\",\"id\":11,\"method\":\"tools/call\",\"params\":{\"name\":\"import_sketch\",\"arguments\":{\"data_b64\":\"" +
    b64 +
    "\"}}}",
    "import_sketch",
  )
  assert_true(imported.contains("\"ok\":true"), msg=imported)
  assert_true(imported.contains("\"entry_board\":\"sk_board_1\""), msg=imported)
  assert_true(imported.contains("\"entry_source\":\"isFlowHome\""), msg=imported)
  let exported = execute_tool(
    "{\"jsonrpc\":\"2.0\",\"id\":12,\"method\":\"tools/call\",\"params\":{\"name\":\"export_sketch\",\"arguments\":{\"entry_board\":\"sk_board_1\"}}}",
    "export_sketch",
  )
  assert_true(exported.contains("\"ok\":true"), msg=exported)
  assert_true(exported.contains("\"entry_board\":\"sk_board_1\""), msg=exported)
  assert_true(exported.contains("\"b64\":\""), msg=exported)
  let patched = execute_tool(
    "{\"jsonrpc\":\"2.0\",\"id\":13,\"method\":\"tools/call\",\"params\":{\"name\":\"patch_sketch\",\"arguments\":{\"data_b64\":\"" +
    b64 +
    "\"}}}",
    "patch_sketch",
  )
  assert_true(patched.contains("\"ok\":true"), msg=patched)
  assert_true(patched.contains("\"b64\":\""), msg=patched)
  assert_true(patched.contains("\"entry_board\":\"sk_board_1\""), msg=patched)
  let patched_entry = execute_tool(
    "{\"jsonrpc\":\"2.0\",\"id\":15,\"method\":\"tools/call\",\"params\":{\"name\":\"patch_sketch\",\"arguments\":{\"data_b64\":\"" +
    b64 +
    "\",\"entry_board\":\"sk_board_0\"}}}",
    "patch_sketch",
  )
  assert_true(patched_entry.contains("\"ok\":true"), msg=patched_entry)
  assert_true(
    patched_entry.contains("\"entry_board\":\"sk_board_0\""),
    msg=patched_entry,
  )
  let missing = execute_tool(
    "{\"jsonrpc\":\"2.0\",\"id\":14,\"method\":\"tools/call\",\"params\":{\"name\":\"import_sketch\",\"arguments\":{}}}",
    "import_sketch",
  )
  assert_true(missing.contains("missing data_b64"), msg=missing)
  g_project.replace_with(saved)
}

///|
/// R2：MCP extract_arg_num/define_state 拒绝 12x 并返回 invalid_number。
test "R2: MCP extract_arg_num/define_state 拒绝 12x 并返回 invalid_number" {
  match extract_arg_num("{\"arguments\":{\"x\":12x}}", "x") {
    Err(e) => assert_eq(e, "invalid_number:x")
    Ok(_) => assert_false(true, msg="12x 应被拒绝")
  }
  match extract_arg_num("{\"arguments\":{\"x\":12.5}}", "x") {
    Ok(Some(v)) => assert_eq(v, 12.5)
    _ => assert_false(true, msg="12.5 应解析")
  }
  match extract_arg_num("{\"arguments\":{}}", "x") {
    Ok(None) => ()
    _ => assert_false(true, msg="缺键应 Ok(None)")
  }
  let _ = g_project.create_artboard(name="r2mcp", width=390.0, height=844.0)
  let _ = g_project.place_component(
    artboard="r2mcp",
    component_id="button",
    instance_id="m1",
  )
  // place_component x 非数值 → invalid_number:x 且零变更
  let rp = execute_tool(
    "{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"tools/call\",\"params\":{\"name\":\"place_component\",\"arguments\":{\"artboard\":\"r2mcp\",\"component_id\":\"button\",\"instance_id\":\"badm\",\"x\":12x,\"y\":0}}}",
    "place_component",
  )
  assert_true(rp.contains("invalid_number:x"), msg=rp)
  assert_false(g_project.artboards.get("r2mcp").unwrap().doc.has("badm"))
  // move_node / resize_canvas
  let rm = execute_tool(
    "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"move_node\",\"arguments\":{\"artboard\":\"r2mcp\",\"node_id\":\"m1\",\"x\":12x,\"y\":0}}}",
    "move_node",
  )
  assert_true(rm.contains("invalid_number:x"), msg=rm)
  let rr = execute_tool(
    "{\"jsonrpc\":\"2.0\",\"id\":3,\"method\":\"tools/call\",\"params\":{\"name\":\"resize_canvas\",\"arguments\":{\"artboard\":\"r2mcp\",\"width\":12x,\"height\":600}}}",
    "resize_canvas",
  )
  assert_true(rr.contains("invalid_number:width"), msg=rr)
  // define_state
  let ds = execute_tool(
    "{\"jsonrpc\":\"2.0\",\"id\":4,\"method\":\"tools/call\",\"params\":{\"name\":\"define_state\",\"arguments\":{\"artboard\":\"r2mcp\",\"node_id\":\"m1\",\"state_name\":\"pressed\",\"args\":\"radius=12x\"}}}",
    "define_state",
  )
  assert_true(ds.contains("invalid_number:radius"), msg=ds)
}
