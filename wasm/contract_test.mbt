///|
/// wasm 导出契约测试（issues #2/#3/#4/#1 回归锚）。
///
/// 每条都源自真实下游问题：
/// - #2 session_apply_agent 必须走 AgentGate（此前逐字复制 human 版本，
///   越界节点 ok:true 落库、Agent 硬门被架空）
/// - #3 export_html 错误信封缺引号 → 非法 JSON
/// - #4A 已关句柄必须报 invalid_session_handle 而非域错误
/// - #4B session_save 输出必须能回灌 session_open_project_json
/// - #4C 只读导出统一 {ok:true,data:...} 信封
/// - #1 session_count 可观测泄漏（open 配对 close）
const SEED : String = "---\nmoonviz:\n  backend: native\nmoonviz:\n  format: visual-document\n  revision: 2\n  title: T\n  entry: w\n  artboards:\n    - w\n---\n\n# T\n\n<!-- moonviz:artboard w -->\n```mbt\n///| @moonviz:visual w\nfn visual_w() -> @decl.Prototype {\n  let page = @decl.prototype(name=\"w\", width=390.0, height=844.0)\n  page.add(@decl.button(id=\"btn\", width=@decl.fixed(120.0), height=@decl.fixed(44.0), x=20.0, y=20.0, label=\"OK\"))\n  page\n}\n```\n"

///|
/// issue #24：契约测试用最小 design spec（生成必须带 spec）。
const SPEC_MIN : String = "{\"v\":1,\"palette\":{\"primary\":\"#4B6BFB\"}}"

///|
test "契约：全部导出 × 非法输入 → 合法 JSON（issue #3）" {
  let bad_inputs = ["not a doc", "", "{\"x\":1"]
  for bad in bad_inputs {
    for
      export_fn in [
        "render_mbt", "validate_mbt", "apply_agent_op", "apply_human_op", "export_html",
      ] {
      let out = match export_fn {
        "render_mbt" => render_mbt(bad)
        "validate_mbt" => validate_mbt(bad)
        "apply_agent_op" => apply_agent_op(bad, "create x")
        "apply_human_op" => apply_human_op(bad, "create x")
        "export_html" => export_html(bad)
        _ => "{}"
      }
      // 合法性近似判定：成功信封或 {"ok":false,"error":"..."} 形态
      // （此前 export_html 错误分支输出 error 值缺引号，非法 JSON）
      let ok_shape = out.contains("\"ok\":false,\"error\":\"") ||
        out.contains("\"ok\":true")
      assert_true(
        ok_shape,
        msg="export \{export_fn} 非法输入返回非法 JSON: \{out}",
      )
    }
    // issue #27：零视觉块文本（空串/纯文本/JSON 片段）都是合法空文档——
    // literate 语义下「没有画板」不是错误。真正的非法文档（结构错误）
    // 在下面单独锚定（entry 漂移），此处只验证空态可开可关。
    let h = session_open(bad)
    let _ = assert_true(
      h >= 0,
      msg="零视觉块输入应视为合法空文档（issue #27）：\{bad}",
    )
    let _ = session_close(h)
  }
  // 真非法文档（entry 指向不存在的画板，且有视觉块）必须拒绝开会话。
  let invalid_doc = "---\nmoonviz:\n  entry: ghost\n  artboards:\n    - w\n---\n\n# T\n\n<!-- moonviz:artboard w -->\n```mbt\n///| @moonviz:visual w\nfn visual_w() -> @decl.Prototype {\n  let page = @decl.prototype(name=\"w\", width=390.0, height=844.0)\n  page\n}\n```\n"
  let _ = assert_true(
    session_open(invalid_doc) < 0,
    msg="entry 漂移的文档必须拒绝开会话",
  )
  // session_history 纳入模糊面（issue #3 同类回归）：画板名/rev 含引号
  // 或反斜杠时，错误信封值必须转义（此前裸插值输出非法 JSON）
  let h = session_open(SEED)
  assert_true(h >= 0)
  let r1 = session_history(h, "init a\"b")
  assert_true(
    r1.contains("unknown_artboard: a\\\"b"),
    msg="artboard 名含引号必须转义: \{r1}",
  )
  let r2 = session_history(h, "init b\\c")
  assert_true(
    r2.contains("unknown_artboard: b\\\\c"),
    msg="artboard 名含反斜杠必须转义: \{r2}",
  )
  // checkout 的 invalid_revision 路径要求历史已注册（否则先撞
  // history_not_initialized）——先 init 真实画板 w
  let _ = session_history(h, "init w")
  let r3 = session_history(h, "checkout \"r")
  assert_true(
    r3.contains("invalid_revision: \\\"r"),
    msg="rev 含引号必须转义: \{r3}",
  )
  let _ = session_close(h)
}

///|
test "契约：session_apply_agent 走 AgentGate（issue #2）" {
  let h = session_open(SEED)
  assert_true(h >= 0)
  // 越界节点：x=380 + 宽 120 > 390 → AgentGate 必须整体拒绝
  let op = "place w button huge_b - 380 806"
  let agentless = apply_agent_op(SEED, op)
  assert_false(
    agentless.contains("\"ok\":true"),
    msg="无状态 agent 面应拒绝越界",
  )
  let r = session_apply_agent(h, op)
  assert_true(
    r.contains("mbt_gate_block") || r.contains("\"ok\":false"),
    msg="session_apply_agent 必须拒绝违规（issue #2）: \{r}",
  )
  // 节点不得落库
  let q = session_query_nodes(h, "w")
  assert_false(q.contains("huge_b"), msg="被拒节点不应存在")
  let _ = session_close(h)
}

///|
test "契约：已关句柄报 invalid_session_handle（issue #4A）" {
  let h = session_open(SEED)
  assert_true(session_close(h))
  // 关后再用：统一 invalid_session_handle，而不是空项目上的域错误
  let r = session_lint(h, "w")
  assert_true(
    r.contains("invalid_session_handle"),
    msg="已关句柄应报 invalid_session_handle: \{r}",
  )
  let _ = assert_false(session_close(h), msg="重复 close 应返回 false")
}

///|
test "契约：save → open_project_json 回灌（issue #4B）" {
  let h = session_open(SEED)
  let _ = session_apply_human(h, "update w btn text=持久化")
  // 统一信封 {ok:true,data:"<project_json>"}——data 是转义后的 JSON 字符串
  let save = session_save(h)
  let h2 = session_open_project_json(extract_data(save))
  assert_true(h2 >= 0, msg="project_json 应回灌打开会话")
  let nodes = session_query_nodes(h2, "w")
  assert_true(
    nodes.contains("持久化") || nodes.contains("btn"),
    msg="快照应还原节点",
  )
}

///|
test "契约：session_count 可观测泄漏（issue #1）" {
  let before = session_count()
  let h1 = session_open(SEED)
  let h2 = session_open(SEED)
  assert_eq(session_count(), before + 2)
  let _ = session_close(h1)
  assert_eq(session_count(), before + 1)
  let _ = session_close(h2)
  assert_eq(session_count(), before)
}

///|
/// 从 session_save 统一信封 {ok,data:"..."} 剥出 data 值（测试辅助）。
fn extract_data(envelope : String) -> String {
  let marker = "\"data\":\""
  let i = match envelope.find(marker) {
    Some(x) => x + marker.length()
    None => return ""
  }
  let rest = envelope[i:].to_owned()
  // json_escape 后的值：扫描到未转义的 " 为止
  let sb = StringBuilder()
  let chars : Array[Char] = []
  for c in rest.iter() {
    chars.push(c)
  }
  let mut j = 0
  while j < chars.length() {
    let c = chars[j]
    if c == '\\' {
      // 反斜杠：跳过转义符，取下一字符原样
      if j + 1 < chars.length() {
        sb.write_char(chars[j + 1])
      }
      j = j + 2
      continue
    }
    if c == '"' {
      break
    }
    sb.write_char(c)
    j = j + 1
  }
  sb.to_string()
}

///|
/// 写路径（issue：P0-2）：分块字符串槽 → *_in 变体与对应无状态导出等价。
/// 槽是全公开 API 的 UTF-8 分块压入（GC 分配原语不可达）。
test "契约：字符串槽写路径与无状态导出等价" {
  // 越界 n（<1）必须 no-op——此前钳到 1 会压入垃圾字节静默污染槽
  arg_reset()
  arg_push(0x41, 0)
  arg_push(0x41, -3)
  assert_eq(arg_len(), 0)
  let seed = "---\nmoonviz:\n  backend: native\nmoonviz:\n  format: visual-document\n  revision: 2\n  title: T\n  entry: w\n  artboards:\n    - w\n---\n\n# T\n\n<!-- moonviz:artboard w -->\n```mbt\n///| @moonviz:visual w\nfn visual_w() -> @decl.Prototype {\n  let page = @decl.prototype(name=\"w\", width=390.0, height=844.0)\n  page.add(@decl.button(id=\"btn\", width=@decl.fixed(120.0), height=@decl.fixed(44.0), x=20.0, y=20.0, label=\"OK\"))\n  page\n}\n```\n"
  // 分块压入（4 字节小端一块）
  in_reset()
  let chars = seed.to_array()
  let mut i = 0
  while i < chars.length() {
    // 简化：逐字符 charcode 压入，n=4 时一次塞 4 字节
    let c = chars[i].to_int()
    in_push(c, 1)
    i = i + 1
  }
  assert_true(in_len() > 0)
  let v = render_mbt_in()
  assert_true(v.contains("\"ok\":true"), msg="render_mbt_in 应成功: \{v}")
  assert_true(v.contains("\"w\""), msg="render_mbt_in 应含画板 w")
  // apply_agent_op_in：主槽 MBT + 辅槽 op
  in_reset()
  for c in seed.to_array() {
    in_push(c.to_int(), 1)
  }
  arg_reset()
  // ASCII op：逐字节压入（n=1），与宿主 4 字节分块等价但更简单
  let op = "update w btn text=slot-protocol"
  for c in op.to_array() {
    arg_push(c.to_int(), 1)
  }
  let r = apply_agent_op_in()
  assert_true(
    r.contains("\"ok\":true"),
    msg="apply_agent_op_in 应成功: \{r}",
  )
  assert_true(
    r.contains("slot-protocol"),
    msg="apply_agent_op_in 应含新文字: \{r}",
  )
  // session_open_in + session_apply_human_in
  in_reset()
  for c in seed.to_array() {
    in_push(c.to_int(), 1)
  }
  let h = session_open_in()
  assert_true(h >= 0, msg="session_open_in 应成功")
  arg_reset()
  let fill_op = "update w btn fill=#123456"
  for c in fill_op.to_array() {
    arg_push(c.to_int(), 1)
  }
  let sr = session_apply_human_in(h)
  assert_true(
    sr.contains("\"ok\":true"),
    msg="session_apply_human_in 应成功",
  )
  assert_true(sr.contains("#123456"))
  // validate_mbt_in / export_html_in
  in_reset()
  for c in seed.to_array() {
    in_push(c.to_int(), 1)
  }
  assert_true(validate_mbt_in().contains("\"ok\":true"))
  assert_true(export_html_in().contains("\"ok\":true"))
}

///|
test "契约：protest 畸形断言计 FAIL 不假 PASS" {
  let seed = "---\nmoonviz:\n  backend: native\nmoonviz:\n  format: visual-document\n  revision: 2\n  title: T\n  entry: w\n  artboards:\n    - w\n---\n\n# T\n\n<!-- moonviz:artboard w -->\n```mbt\n///| @moonviz:visual w\nfn visual_w() -> @decl.Prototype {\n  let page = @decl.prototype(name=\"w\", width=390.0, height=844.0)\n  page\n}\n```\n"
  let r = @core.run_protest_script(
    session_get_project_for_test(),
    "w",
    "nvoiol; tap:1:2",
  )
  assert_true(r.contains("\"failed\":2"), msg="畸形断言应计 failed: \{r}")
  assert_true(r.contains("\"status\":\"FAIL\""))
}

///|
/// 测试辅助：取共享 seed 的会话 Project（run_protest_script 需要 Project）。
fn session_get_project_for_test() -> @core.Project {
  let p = @core.Project::new()
  let seed = "---\nmoonviz:\n  backend: native\nmoonviz:\n  format: visual-document\n  revision: 2\n  title: T\n  entry: w\n  artboards:\n    - w\n---\n\n# T\n\n<!-- moonviz:artboard w -->\n```mbt\n///| @moonviz:visual w\nfn visual_w() -> @decl.Prototype {\n  let page = @decl.prototype(name=\"w\", width=390.0, height=844.0)\n  page\n}\n```\n"
  match @decl.load_mbt_project(seed) {
    Ok(m) => {
      p.replace_with(m.project)
      p
    }
    Err(_) => p
  }
}

///|
test "契约：空集合信封路径全部输出合法空数组（issue #10）" {
  let h = session_open(SEED)
  // auto_fix 无违规 → detail:[]（此前空 join 输出 "detail":}}，
  // 宿主 JSON.parse 直接抛异常）
  let out = session_auto_fix(h, "w")
  assert_true(out.contains("\"fixes\":0,\"detail\":[]"), msg=out)
  assert_true(out.contains("\"ok\":true"), msg=out)
  // wasm 自有 join 点 1：空用户组件库 → components:[]
  let lib = session_library_snapshot(h)
  assert_true(lib.contains("\"components\":[]"), msg=lib)
  // wasm 自有 join 点 2：无 ⚡ 节点画板 tap → changes:[]
  let tap = session_tap(h, "w", 10.0, 10.0)
  assert_true(tap.contains("\"changes\":[]"), msg=tap)
  let _ = session_close(h)
}

///|
/// 从改文档会话面信封剥出 mbt 值（与 extract_data 同一反转义扫描）。
fn extract_mbt(envelope : String) -> String {
  let marker = "\"mbt\":\""
  let i = match envelope.find(marker) {
    Some(x) => x + marker.length()
    None => return ""
  }
  let rest = envelope[i:].to_owned()
  let sb = StringBuilder()
  let chars : Array[Char] = []
  for c in rest.iter() {
    chars.push(c)
  }
  let mut j = 0
  while j < chars.length() {
    let c = chars[j]
    if c == '\\' {
      // json_escape 的转义集：\" \\ \n \r \t——必须还原成原字符，
      // 否则多行 mbt 会变成字面 n/r/t 而无法重开（extract_data 只处理
      // 单行 project JSON 才可取下一字符原样）
      if j + 1 < chars.length() {
        let n = chars[j + 1]
        if n == 'n' {
          sb.write_char('\n')
        } else if n == 'r' {
          sb.write_char('\r')
        } else if n == 't' {
          sb.write_char('\t')
        } else {
          sb.write_char(n)
        }
      }
      j = j + 2
      continue
    }
    if c == '"' {
      break
    }
    sb.write_char(c)
    j = j + 1
  }
  sb.to_string()
}

///|
test "契约：改文档会话面成功信封回传 canonical mbt（issue #19）" {
  let h = session_open(SEED)
  // constrain：issue 本体——成功后宿主必须零额外往返拿到新 canonical
  let rc = session_constrain(h, "w", "居中")
  assert_true(rc.contains("\"ok\":true"), msg="constrain 应成功: " + rc)
  assert_true(
    rc.contains("\"mbt\":\""),
    msg="constrain 成功信封应回传 mbt: " + rc,
  )
  let h2 = session_open(extract_mbt(rc))
  assert_true(h2 >= 0, msg="constrain 回传的 mbt 应可重开会话")
  let q2 = session_query_nodes(h2, "w")
  assert_true(q2.contains("btn"), msg="重开后节点应在: " + q2)
  let _ = session_close(h2)
  // auto_fix（fixes=0 也回 mbt——变更闭环不依赖 fixes 计数）
  let ra = session_auto_fix(h, "w")
  assert_true(ra.contains("\"ok\":true"), msg="auto_fix 应成功: " + ra)
  assert_true(
    ra.contains("\"mbt\":\""),
    msg="auto_fix 成功信封应回传 mbt: " + ra,
  )
  assert_true(
    session_open(extract_mbt(ra)) >= 0,
    msg="auto_fix 回传的 mbt 应可重开",
  )
  // generate_responsive：新建画板，宿主必须拿到新键
  let rg = session_generate_responsive(h, "w")
  assert_true(rg.contains("\"ok\":true"), msg="responsive 应成功: " + rg)
  assert_true(
    rg.contains("\"mbt\":\""),
    msg="responsive 成功信封应回传 mbt: " + rg,
  )
  let h3 = session_open(extract_mbt(rg))
  assert_true(h3 >= 0, msg="responsive 回传的 mbt 应可重开")
  let l3 = session_list_artboards(h3)
  assert_true(l3.contains("w_tablet"), msg="重开后变体画板应在: " + l3)
  let _ = session_close(h3)
  // tap：⚡ set_text 写穿会话文档时同样闭环
  let _ = session_apply_agent(h, "interact w btn tap set_text:btn:\"tapped\"")
  let rt = session_tap(h, "w", 80.0, 42.0)
  assert_true(rt.contains("\"ok\":true"), msg="tap 应成功: " + rt)
  assert_true(
    rt.contains("\"mbt\":\""),
    msg="tap 成功信封应回传 mbt: " + rt,
  )
  let h4 = session_open(extract_mbt(rt))
  assert_true(h4 >= 0, msg="tap 回传的 mbt 应可重开")
  let q4 = session_query_nodes(h4, "w")
  assert_true(q4.contains("tapped"), msg="重开后 tap 写入应在: " + q4)
  let _ = session_close(h4)
  let _ = session_close(h)
}

///|
test "契约：constrain 等宽 intent 负载是合法 JSON（#19 附带）" {
  let h = session_open(SEED)
  let r = session_constrain(h, "w", "等宽")
  assert_true(r.contains("\"ok\":true"), msg=r)
  assert_true(r.contains("\"applied\":"), msg=r)
  assert_false(r.contains("nodes}"), msg="applied 后不应有裸文本: " + r)
  let _ = session_close(h)
}

///|
test "契约：session_history init/commit/undo/redo/checkout（issue #11）" {
  let h = session_open(SEED)
  // init
  let r0 = session_history(h, "init w")
  assert_true(r0.contains("\"op\":\"history-init\""), msg=r0)
  // commit 一版
  let r1 = session_apply_agent(h, "update w btn text=V2")
  assert_true(r1.contains("\"ok\":true"), msg="agent op 应过门: " + r1)
  let rc = session_history(h, "commit agent-edit")
  assert_true(
    rc.contains("\"op\":\"history-commit\"") && rc.contains("\"rev\":1"),
    msg=rc,
  )
  // undo → 应回到初版（btn 文案还原）
  let ru = session_history(h, "undo")
  assert_true(ru.contains("\"op\":\"history-undo\""), msg=ru)
  // 宿主持久化契约：undo/redo/checkout 必须回传 canonical mbt
  // （与 session_apply_* 同形），否则按 apply 契约存盘的宿主会丢时间旅行
  assert_true(ru.contains("\"mbt\":\""), msg="undo 应回传 mbt: " + ru)
  let q1 = session_query_nodes(h, "w")
  assert_true(
    q1.contains("OK"),
    msg="undo 后 btn 应回到初始文案 OK: " + q1,
  )
  // redo
  let rr = session_history(h, "redo")
  assert_true(rr.contains("\"op\":\"history-redo\""), msg=rr)
  let q2 = session_query_nodes(h, "w")
  assert_true(q2.contains("V2"), msg="redo 后 btn 应为 V2: " + q2)
  // checkout rev0
  let rk = session_history(h, "checkout 0")
  assert_true(rk.contains("\"op\":\"history-checkout\""), msg=rk)
  let q3 = session_query_nodes(h, "w")
  assert_true(q3.contains("OK"), msg="checkout 0 应回初版: " + q3)
  // log / diff
  let rl = session_history(h, "log")
  assert_true(rl.contains("\"op\":\"history-log\""), msg=rl)
  let rd = session_history(h, "diff 0 1")
  assert_true(rd.contains("\"op\":\"history-diff\""), msg=rd)
  let _ = session_close(h)
}

///|
test "契约：session_history 已关句柄拒绝（issue #11 × #4A）" {
  let h = session_open(SEED)
  let _ = session_history(h, "init w")
  let _ = session_close(h)
  let r = session_history(h, "undo")
  assert_true(r.contains("invalid_session_handle"), msg=r)
}

///|
test "契约：unflow 经 agent 门可达（issue #12）" {
  let h = session_open(SEED)
  let _ = session_apply_agent(h, "create detail")
  let r1 = session_apply_agent(h, "flow w detail btn")
  assert_true(r1.contains("\"ok\":true"), msg="flow 应过门: " + r1)
  let r2 = session_apply_agent(h, "unflow w detail btn")
  assert_true(r2.contains("\"ok\":true"), msg="unflow 应过门: " + r2)
  let f = session_flows(h)
  assert_true(f.contains("detail") == false, msg="边应已删: " + f)
  let _ = session_close(h)
}

///|
test "契约：全部内置模板 × AgentGate 零债（issue #14 回归锚）" {
  let tpl = [
    "login", "signup", "dashboard", "profile", "settings", "list_detail", "onboarding",
    "empty_state", "web_landing", "web_login", "web_dashboard", "pc_app", "adaptive_landing",
    "login_v2",
  ]
  let seed_mbt = SEED
  for t in tpl {
    let out = apply_agent_op(seed_mbt, "template \{t} __t_\{t}")
    assert_true(
      out.contains("\"ok\":true"),
      msg="模板 \{t} 被 AgentGate 拒绝: \{out}",
    )
  }
  // normalize_nesting 树结构锚：仅靠 #15 全包含豁免也能过门，若收编逻辑
  // 被删这里会静默全绿——抽查 web_landing 的卡片子节点归属防回归
  let h = session_open(seed_mbt)
  let _ = session_apply_agent(h, "template web_landing __t_wl_nest")
  let q = session_query_nodes(h, "__t_wl_nest")
  assert_true(
    q.contains("\"id\":\"feat_body0\",\"parent\":\"feat_card0\""),
    msg="feat_body0 应回到 feat_card0 下（normalize_nesting 树结构）: " +
      q,
  )
  let _ = session_close(h)
}

///|
test "契约：place 一步最终尺寸——门在最终 bbox 评估（issue #18）" {
  let h = session_open(SEED)
  // b1 位于 (150,20,120,44)，与种子 btn(20,20) 不相交
  let r1 = session_apply_agent(h, "place w button b1 - 150 20")
  assert_true(r1.contains("\"ok\":true"), msg=r1)
  // bg 默认 200×100 与 b1 部分相交会被拒；最终尺寸 375×812 全包含 → 过
  let r2 = session_apply_agent(h, "place w rect bg - 0 0 375 812")
  assert_true(
    r2.contains("\"ok\":true"),
    msg="最终尺寸 place 应过门: " + r2,
  )
  // 同一节点：默认尺寸(200×100)与 btn/b1 部分相交 → 门拒（真实 LLM run
  // 里 111 次拒绝的形态）；带最终尺寸重放一次即过——旧流程是
  // 「被拒 place + update w/h」两次往返，现在一步到位。
  let r3 = session_apply_agent(h, "place w rect bg2 - 120 50")
  assert_true(
    r3.contains("mbt_gate_block"),
    msg="默认尺寸 place 应被门拒: " + r3,
  )
  let r4 = session_apply_agent(h, "place w rect bg2 - 120 80 150 30")
  assert_true(
    r4.contains("\"ok\":true"),
    msg="最终尺寸 place 应过门: " + r4,
  )
  let _ = session_close(h)
}

///|
const SEED_H21 : String = "---\nmoonviz:\n  backend: native\nmoonviz:\n  format: visual-document\n  revision: 2\n  title: T\n  entry: w\n  artboards:\n    - w\n---\n\n# T\n\n<!-- moonviz:artboard w -->\n```mbt\n///| @moonviz:visual w\nfn visual_w() -> @decl.Prototype {\n  let page = @decl.prototype(name=\"w\", width=390.0, height=844.0)\n  page\n}\n```\n"

///|
test "契约：history 跨 apply 累积——apply 后不重 init 直接 commit + 逐级 undo（issue #21）" {
  let h = session_open(SEED_H21)
  let r0 = session_apply_human(h, "template login wl 390 844")
  assert_true(r0.contains("\"ok\":true"), msg=r0)
  let r1 = session_history(h, "init wl")
  assert_true(
    r1.contains("\"ok\":true") && r1.contains("\"kept\":false"),
    msg=r1,
  )
  let r2 = session_history(h, "commit base")
  assert_true(r2.contains("\"rev\":1"), msg="commit1 应 rev1: " + r2)
  // apply 之后不重 init 直接 commit——历史注册必须存活（issue #21 失败路径 1）
  let r3 = session_apply_human(h, "update wl welcome_title text_color=#007aff")
  assert_true(r3.contains("\"ok\":true"), msg=r3)
  let r4 = session_history(h, "commit colored")
  assert_true(r4.contains("\"rev\":2"), msg="apply 后 commit 应 rev2: " + r4)
  // 逐级 undo：颜色回退 → 模板仍在 → 再 undo 空转（栈底）
  let u1 = session_history(h, "undo")
  assert_true(
    u1.contains("\"rev\":1") && !u1.contains("#007aff"),
    msg="undo1 应回退颜色: " + u1,
  )
  let u2 = session_history(h, "undo")
  assert_true(u2.contains("\"rev\":0"), msg="undo2 应到基线 rev0: " + u2)
  let u3 = session_history(h, "undo")
  assert_true(
    u3.contains("\"ok\":false"),
    msg="栈底再 undo 应拒绝: " + u3,
  )
  // redo 恢复
  let d1 = session_history(h, "redo")
  assert_true(
    d1.contains("\"rev\":1") && !d1.contains("#007aff"),
    msg="redo1 应回 rev1: " + d1,
  )
  let _ = session_close(h)
}

///|
test "契约：history init 幂等——重 init 不重基线（issue #21 失败路径 2）" {
  let h = session_open(SEED_H21)
  let _ = session_apply_human(h, "template login wl 390 844")
  let _ = session_history(h, "init wl")
  let _ = session_history(h, "commit base")
  let _ = session_apply_human(h, "update wl welcome_title text_color=#007aff")
  let _ = session_history(h, "commit colored")
  // 宿主「init-all」模式：重复 init 必须保留既有栈（kept:true），而非重基线
  let ri = session_history(h, "init wl")
  assert_true(ri.contains("\"kept\":true"), msg="重 init 应幂等: " + ri)
  let c = session_history(h, "commit third")
  assert_true(
    c.contains("\"rev\":3"),
    msg="重 init 后 commit 应继续累积 rev3: " + c,
  )
  let u = session_history(h, "undo")
  assert_true(
    u.contains("\"rev\":2") && u.contains("#007aff"),
    msg="undo 应回 rev2（含颜色版）: " + u,
  )
  // 多板并存：init 另一板不摧毁当前板注册，切回仍可用
  let _ = session_history(h, "init w")
  let cw = session_history(h, "commit boardw")
  assert_true(cw.contains("\"rev\":1"), msg="板 w 独立栈: " + cw)
  let _ = session_history(h, "init wl")
  let back = session_history(h, "log")
  assert_true(
    back.contains("\"rev\":2"),
    msg="切回 wl 应看到自己的栈（rev2）: " + back,
  )
  let _ = session_close(h)
}

///|
test "契约：canonical 透传宿主批注注释——写路径往返不丢（issue #20）" {
  // 板前注释锚定到后续节；文末注释为文档级。两者都必须跨写路径存活。
  let doc = "---\nmoonviz:\n  backend: native\nmoonviz:\n  format: visual-document\n  revision: 2\n  title: T\n  entry: w\n  artboards:\n    - w\n---\n\n# T\n\n<!-- deepdesign:ink {\"strokes\":3,\"color\":\"#ff0044\"} -->\n\n## w\n\n<!-- moonviz:artboard w -->\n```mbt\n///| @moonviz:visual w\nfn visual_w() -> @decl.Prototype {\n  let page = @decl.prototype(name=\"w\", width=390.0, height=844.0)\n  page.add(@decl.button(id=\"btn\", width=@decl.fixed(120.0), height=@decl.fixed(44.0), x=20.0, y=20.0, label=\"OK\"))\n  page\n}\n```\n\n<!-- host:footer-note 文档级尾注 -->\n"
  // 键用引擎面词汇 text（label 是 decl 面参数名；update 未识别键现在
  // 显式报 mbt_operation_unknown_key——本测试锚定的是批注透传）
  let r = apply_agent_op(doc, "update w btn text=改")
  assert_true(r.contains("\"ok\":true"), msg=r)
  assert_true(
    r.contains("deepdesign:ink"),
    msg="板前批注必须透传: " + r,
  )
  assert_true(
    r.contains("host:footer-note"),
    msg="文档级尾注必须透传: " + r,
  )
  // 二次写路径幂等——批注各恰好一份
  let h2 = session_open(doc)
  let r2 = session_apply_human(h2, "update w btn text=再改")
  assert_true(r2.contains("\"ok\":true"), msg=r2)
  assert_true(
    r2.contains("deepdesign:ink") && r2.contains("host:footer-note"),
    msg="会话路径批注也须透传: " + r2,
  )
  assert_true(
    r2.split("deepdesign:ink").count() == 2,
    msg="批注应恰好一份（不翻倍）: " + r2,
  )
  let _ = session_close(h2)
}

///|
test "契约：锚定板被删后批注降级文末——原文不丢（issue #20）" {
  let doc = "---\nmoonviz:\n  backend: native\nmoonviz:\n  format: visual-document\n  revision: 2\n  title: T\n  entry: w\n  artboards:\n    - w\n---\n\n# T\n\n<!-- deepdesign:keepme 注释正文 -->\n\n## w\n\n<!-- moonviz:artboard w -->\n```mbt\n///| @moonviz:visual w\nfn visual_w() -> @decl.Prototype {\n  let page = @decl.prototype(name=\"w\", width=390.0, height=844.0)\n  page.add(@decl.button(id=\"btn\", width=@decl.fixed(120.0), height=@decl.fixed(44.0), x=20.0, y=20.0, label=\"OK\"))\n  page\n}\n```\n"
  let h = session_open(doc)
  assert_true(h >= 0)
  // 删除唯一画板被拒（至少保留一个），改成先建后删：锚定注释随 w 消失后降级文末
  let _ = session_apply_human(h, "create second 100 100")
  let d = session_apply_human(h, "delete-artboard w")
  assert_true(d.contains("\"ok\":true"), msg=d)
  assert_true(
    d.contains("deepdesign:keepme"),
    msg="板删除后批注必须降级保留: " + d,
  )
  let _ = session_close(h)
}

///|
test "契约：history 裸 commit 兼容 + 删板不复活旧栈（issue #21 审查）" {
  let h = session_open(SEED_H21)
  let _ = session_apply_human(h, "template login wl 390 844")
  let _ = session_history(h, "init wl")
  // 裸 commit（无 msg）必须保持旧行为：默认 msg="commit"
  let r1 = session_history(h, "commit")
  assert_true(
    r1.contains("\"rev\":1") && r1.contains("\"msg\":\"commit\""),
    msg=r1,
  )
  // 删板 → 同 id 重建 → init 必须重基线（kept:false），undo 不得回退到死板内容
  let _ = session_apply_human(h, "create tmp2 100 100")
  let d = session_apply_human(h, "delete-artboard wl")
  assert_true(d.contains("\"ok\":true"), msg=d)
  let rc = session_apply_human(h, "template login wl 390 844")
  assert_true(rc.contains("\"ok\":true"), msg=rc)
  let ri = session_history(h, "init wl")
  assert_true(
    ri.contains("\"kept\":false"),
    msg="重建板的 init 应重基线: " + ri,
  )
  let c2 = session_history(h, "commit fresh")
  assert_true(
    c2.contains("\"rev\":1"),
    msg="重建板栈应从 rev1 重新开始: " + c2,
  )
  let u = session_history(h, "undo")
  assert_true(
    u.contains("\"rev\":0"),
    msg="undo 应回到重建后的基线: " + u,
  )
  assert_false(u.contains("rev1内容"), msg="sanity")
  let _ = session_close(h)
}

///|
/// 契约：session_generate 一句话生成——新画板变更必须回传 canonical mbt
/// （sess_mut 语义，issue #19 同类），报告带 autofix/missing/score。
test "契约：session_generate 生成即变更回传 canonical mbt" {
  let h = session_open(SEED)
  assert_true(h >= 0)
  // issue #24：生成必须带 spec（缺 spec 返回 design_spec_required + 草案）
  let missing = session_generate(h, "登录页", "gen_login")
  assert_true(
    missing.contains("design_spec_required") &&
    missing.contains("design_spec_draft"),
    msg="缺 spec 必须显式要求并给草案: \{missing}",
  )
  let r = session_generate_spec(h, "登录页", "gen_login", SPEC_MIN)
  assert_true(r.contains("\"ok\":true"), msg="generate 应成功: \{r}")
  assert_true(
    r.contains("\"mbt\":\""),
    msg="变更信封必须回传 canonical mbt: \{r}",
  )
  assert_true(r.contains("\"template\":\"login\""))
  assert_true(r.contains("\"score\""))
  // 新画板真实入库（后续会话操作可见）
  let boards = session_list_artboards(h)
  assert_true(
    boards.contains("gen_login"),
    msg="gen_login 应在画板清单: \{boards}",
  )
  let _ = session_close(h)
}

///|
/// 契约：session_generate_in 槽变体——辅槽（arg）= intent，三槽（arg2）= name
/// （槽语义表唯一特例）。intent 必须按真实 UTF-8 字节压槽：此前按码点
/// 低字节压入，中文被破坏成 "{Uu"，靠 generate 兜底假绿，未真锚定
/// intent 槽传输。
test "契约：session_generate_in 槽变体（UTF-8 intent 真传输）" {
  let h = session_open(SEED)
  assert_true(h >= 0)
  // issue #24：主槽（in_）承载 design spec
  in_reset()
  for b in @utf8.encode(SPEC_MIN).iter() {
    in_push(b.to_int(), 1)
  }
  arg_reset()
  let intent = "登录页"
  for b in @utf8.encode(intent).iter() {
    arg_push(b.to_int(), 1)
  }
  arg2_reset()
  let name = "gen_login_in"
  for c in name.to_array() {
    arg2_push(c.to_int(), 1)
  }
  let r = session_generate_in(h)
  assert_true(r.contains("\"ok\":true"), msg="generate_in 应成功: \{r}")
  assert_true(
    r.contains("gen_login_in"),
    msg="槽变体应使用三槽 name: \{r}",
  )
  // 真锚定 intent 槽传输：登录意图必须被识别为 login 模板产物——
  // 被破坏的 intent 只会得到兜底空板，不会带 template:login
  assert_true(
    r.contains("\"template\":\"login\""),
    msg="槽内 UTF-8 intent 应识别为 login 模板: \{r}",
  )
  let _ = session_close(h)
}

///|
test "契约：session_constrain 成功信封回传 canonical mbt（issue #19）" {
  let h = session_open(SEED)
  assert_true(h >= 0)
  let out = session_constrain(h, "w", "垂直居中")
  assert_true(
    out.contains("\"ok\":true"),
    msg="constrain 成功信封必须有 ok：\{out}",
  )
  assert_true(
    out.contains("\"mbt\":"),
    msg="constrain 成功信封必须回传 canonical mbt（issue #19）：\{out}",
  )
  assert_true(
    out.contains("visual_w"),
    msg="回传的 mbt 必须是文档源码：\{out}",
  )
  let _ = session_close(h)
}

///|
test "契约：session_snapshot 原子快照——seq 单调 + delta 差分（issue #28）" {
  let h = session_open(SEED)
  assert_true(h >= 0)
  let s1 = session_snapshot(h)
  assert_true(
    s1.contains("\"ok\":true"),
    msg="快照必须是成功信封：\{s1}",
  )
  assert_true(
    s1.contains("\"canonical\":\""),
    msg="快照必须回传 canonical：\{s1}",
  )
  assert_true(
    s1.contains("\"render\":{"),
    msg="快照必须回传 render：\{s1}",
  )
  assert_true(s1.contains("\"seq\":0"), msg="首帧 seq 从 0 开始：\{s1}")
  assert_true(s1.contains("\"delta\":{"), msg="快照必须带 delta：\{s1}")
  assert_true(s1.contains("\"w/btn\""), msg="首帧 added 必须包含 w/btn")
  // 一次改文档 → seq +1；同一节点位移后进 changed
  let mut_ = session_constrain(h, "w", "垂直居中")
  assert_true(mut_.contains("\"ok\":true"), msg="constrain 应成功：\{mut_}")
  let s2 = session_snapshot(h)
  assert_true(
    s2.contains("\"seq\":1"),
    msg="改文档后 seq 必须 +1：\{s2}",
  )
  assert_true(
    s2.contains("\"changed\":[\"w/btn\"]"),
    msg="位移节点必须进 changed",
  )
  // 快照本身不推进 seq（只更新签名基线）；未变更 → delta 为空（增量快路径）
  let s3 = session_snapshot(h)
  assert_true(s3.contains("\"seq\":1"), msg="快照不得推进 seq：\{s3}")
  assert_true(
    s3.contains("\"delta\":{\"added\":[],\"changed\":[],\"removed\":[]}"),
    msg="未变更时 delta 必须为空（O(变更) 快路径）",
  )
  // 动画定义随帧（issue #28：动画流与设计稿流同一 seq）
  assert_true(
    s3.contains("\"animations\":{\"presets\":"),
    msg="快照必须携带 animations.presets",
  )
  assert_true(
    s3.contains("\"motion_css\":\""),
    msg="快照必须携带 motion_css",
  )
  // 删除节点 → removed 定位
  let _ = session_apply_human(h, "delete w btn")
  let s4 = session_snapshot(h)
  assert_true(
    s4.contains("\"removed\":[\"w/btn\"]"),
    msg="删除节点必须进 removed：\{s4}",
  )
  let _ = session_close(h)
}

///|
/// 动效声明面 seed：frontmatter `tokens: motion.base: 320` + 节点 motion=fade_in。
/// 快照必须同时反映「项目令牌刻度」与「节点级绑定表」。
const MOTION_SEED : String = "---\nmoonbit:\n  backend: native\nmoonviz:\n  format: visual-document\n  revision: 2\n  title: M\n  entry: w\n  artboards:\n    - w\n  tokens:\n    motion.base: 320\n    motion.tick: 200\n---\n\n# M\n\n<!-- moonviz:artboard w -->\n```mbt\n///| @moonviz:visual w\nfn visual_w() -> @decl.Prototype {\n  let page = @decl.prototype(name=\"w\", width=390.0, height=844.0)\n  page.add(@decl.generic_node(id=\"hero\", component=\"rect\", kind=\"rect\", width=@decl.fixed(100.0), height=@decl.fixed(100.0), fill=\"#FFFFFF\", motion=\"fade_in\"))\n  page\n}\n```\n"

///|
/// 动效声明面进快照：motion_css 走项目令牌（frontmatter motion.base/tick），
/// animations.bound 逐条列出节点级 motion（artboard/node/preset）。
test "契约：session_snapshot 携带节点 motion 绑定与项目动效令牌" {
  let h = session_open(MOTION_SEED)
  assert_true(h >= 0, msg="motion seed 必须可加载")
  let s = session_snapshot(h)
  assert_true(
    s.contains("--mv-dur:320ms"),
    msg="快照 motion_css 必须走项目令牌（base=320）：\{s}",
  )
  assert_true(
    s.contains("--mv-dur-tick:200ms"),
    msg="快照 motion_css 必须走项目令牌（tick=200）：\{s}",
  )
  assert_true(
    s.contains(
      "\"bound\":[{\"artboard\":\"w\",\"node\":\"hero\",\"preset\":\"fade_in\"}]",
    ),
    msg="快照必须携带动画绑定表：\{s}",
  )
  let _ = session_close(h)
}

///|
/// 主输入槽压入 ASCII 字符串（session_event_in 测试用）。
fn push_event_in(s : String) -> Unit {
  in_reset()
  for c in s.to_array() {
    in_push(c.to_int(), 1)
  }
}

///|
/// 辅输入槽压入 ASCII 字符串（artboard 名）。
fn push_event_arg(s : String) -> Unit {
  arg_reset()
  for c in s.to_array() {
    arg_push(c.to_int(), 1)
  }
}

///|
/// 手势事件导出：session_event 送 long_press 驱动标记导航；session_event_in
/// 走字符串槽等价；非法 spec 返回 unknown_event（不改会话、不抛）。
test "契约：session_event 手势事件与非法 spec" {
  let h = session_open(SEED)
  assert_true(h >= 0, msg="session_open 应成功")
  // SEED 的 btn 在 (20,20) 120×44；注册 long_press → 自导航标记
  let op = session_apply_human(h, "interact w btn long_press navigate_to:w")
  assert_true(op.contains("\"ok\":true"), msg="interact 应成功：\{op}")
  let ev = session_event(h, "w", "long_press:80:42:800")
  assert_true(
    ev.contains("\"ok\":true"),
    msg="long_press 事件应成功：\{ev}",
  )
  assert_true(
    ev.contains("\"changes\":[\""),
    msg="changes 应为非空数组：\{ev}",
  )
  assert_true(ev.contains("nav_push:w"), msg="应产生导航变更：\{ev}")
  // classic 入口：主槽 spec + 辅槽 artboard
  push_event_arg("w")
  push_event_in("long_press:80:42:800")
  let ev2 = session_event_in(h)
  assert_true(
    ev2.contains("\"ok\":true"),
    msg="session_event_in 应成功：\{ev2}",
  )
  assert_true(ev2.contains("nav_push:w"), msg=ev2)
  // 非法 spec：unknown_event，会话不变
  let bad = session_event(h, "w", "nonsense:1")
  assert_true(bad.contains("unknown_event"), msg=bad)
  let bad2 = session_event(h, "w", "long_press:80:42:0")
  assert_true(
    bad2.contains("unknown_event"),
    msg="0ms 长按应判非法：\{bad2}",
  )
  // tap 仍可走同一入口
  let tap = session_event(h, "w", "tap:80:42")
  assert_true(tap.contains("\"ok\":true"), msg=tap)
  let _ = session_close(h)
}

///|
/// R2：session_event 非法数值 spec 返回 unknown_event 且会话不变。
test "R2: session_event 非法数值 spec 返回 unknown_event 且会话不变" {
  let h = session_open(SEED)
  assert_true(h >= 0)
  let before = session_query_nodes(h, "w")
  let ev = session_event(h, "w", "tap:12x:42")
  assert_true(ev.contains("unknown_event"), msg=ev)
  let ev2 = session_event(h, "w", "tap:80:abc")
  assert_true(ev2.contains("unknown_event"), msg=ev2)
  let after = session_query_nodes(h, "w")
  assert_eq(before, after)
  let _ = session_close(h)
}

///|
/// R2：session_apply_agent op 数值 12x 走 invalid_number。
test "R2: session_apply_agent op 数值 12x 走 invalid_number" {
  let h = session_open(SEED)
  assert_true(h >= 0)
  let r = session_apply_agent(h, "create tmp 12x 600")
  assert_true(r.contains("invalid_number:width"), msg=r)
  let r2 = session_apply_agent(h, "move w btn 12x 30")
  assert_true(r2.contains("invalid_number:x"), msg=r2)
  let _ = session_close(h)
}

///|
/// wasm 会话面：collab / animation / protest / variants（P0-1 搁浅模块出井）。
/// 直传入口与 classic 槽变体都要通，且只读面写操作边界与 mbt 回传契约一致。
test "契约：会话面 collab/animation/protest/variants 直传与槽变体" {
  let h = session_open(SEED)
  assert_true(h >= 0, msg="session_open 应成功")
  // collab：两 Agent 改不同节点无冲突
  let cm = session_collab_merge(h, "1 a=fill:btn:#000:#111 b=gap:btn:8:16")
  assert_true(cm.contains("\"ok\":true"), msg="collab 合并应成功：\{cm}")
  assert_true(cm.contains("\"sessions\":2"), msg=cm)
  let cm_bad = session_collab_merge(h, "garbage")
  assert_true(cm_bad.contains("\"ok\":false"), msg="非法规格应拒绝：\{cm_bad}")
  assert_true(cm_bad.contains("collab_spec"), msg=cm_bad)
  // 无效句柄统一 invalid_session_handle
  let ghost = session_collab_merge(-1, "1 a=fill:btn:#000:#111 b=gap:btn:8:16")
  assert_true(ghost.contains("invalid_session_handle"), msg=ghost)
  // animation：预设清单 + 单节点 CSS
  let ap = session_animation_presets(h)
  assert_true(ap.contains("\"ok\":true"), msg=ap)
  assert_true(ap.contains("fade_in"), msg=ap)
  let ac = session_animation_css(h, "btn", "fade_in")
  assert_true(ac.contains("\"ok\":true"), msg=ac)
  assert_true(ac.contains("fade_in"), msg=ac)
  let ac_bad = session_animation_css(h, "btn", "nope")
  assert_true(ac_bad.contains("\"ok\":false"), msg=ac_bad)
  assert_true(ac_bad.contains("unknown_preset"), msg=ac_bad)
  // animation 引号转义：node_id 含引号不破坏 JSON
  let ac_esc = session_animation_css(h, "a\"b", "fade_in")
  assert_true(ac_esc.contains("a\\\"b"), msg=ac_esc)
  // protest：脚本通过 / 失败如实 FAIL
  let pt = session_protest(h, "w", "render")
  assert_true(pt.contains("\"ok\":true"), msg="protest 应通过：\{pt}")
  assert_true(pt.contains("\"status\":\"PASS\""), msg=pt)
  let pt_fail = session_protest(h, "w", "tap:1:1>ghost")
  assert_true(pt_fail.contains("\"status\":\"FAIL\""), msg=pt_fail)
  let pt_ghost = session_protest(-1, "w", "noviol")
  assert_true(pt_ghost.contains("invalid_session_handle"), msg=pt_ghost)
  // variants：fork 回 mbt 且新板入库；score 只读；merge 改文档回 mbt
  let vf = session_variants(h, "fork w v1,v2")
  assert_true(vf.contains("\"ok\":true"), msg="variants fork 应成功：\{vf}")
  assert_true(vf.contains("\"v1\",\"v2\""), msg=vf)
  assert_true(vf.contains("\"mbt\":\""), msg="fork 增板必须回传 mbt：\{vf}")
  let boards = session_list_artboards(h)
  assert_true(boards.contains("v1") && boards.contains("v2"), msg=boards)
  let vs = session_variants(h, "score")
  assert_true(vs.contains("\"ok\":true"), msg=vs)
  assert_true(vs.contains("\"scores\":["), msg=vs)
  let vs_bad = session_variants(h, "fork w v1")
  assert_true(vs_bad.contains("\"ok\":false"), msg=vs_bad)
  assert_true(vs_bad.contains("variant_exists"), msg=vs_bad)
  let vm = session_variants(h, "merge v1 w")
  assert_true(vm.contains("\"ok\":true"), msg=vm)
  assert_true(vm.contains("\"mbt\":\""), msg="merge 改板必须回传 mbt：\{vm}")
  let v_ghost = session_variants(-1, "score")
  assert_true(v_ghost.contains("invalid_session_handle"), msg=v_ghost)
  let _ = session_close(h)

  // classic 槽变体：arg / arg2 / in 槽组合
  let h2 = session_open(SEED)
  assert_true(h2 >= 0)
  arg_reset()
  for c in "1 a=fill:btn:#000:#111 b=gap:btn:8:16".to_array() {
    arg_push(c.to_int(), 1)
  }
  let cm_in = session_collab_merge_in(h2)
  assert_true(cm_in.contains("\"ok\":true"), msg=cm_in)
  arg_reset()
  for c in "btn".to_array() {
    arg_push(c.to_int(), 1)
  }
  arg2_reset()
  for c in "fade_in".to_array() {
    arg2_push(c.to_int(), 1)
  }
  let ac_in = session_animation_css_in(h2)
  assert_true(ac_in.contains("\"ok\":true"), msg=ac_in)
  assert_true(ac_in.contains("fade_in"), msg=ac_in)
  arg_reset()
  for c in "w".to_array() {
    arg_push(c.to_int(), 1)
  }
  in_reset()
  for c in "render".to_array() {
    in_push(c.to_int(), 1)
  }
  let pt_in = session_protest_in(h2)
  assert_true(pt_in.contains("\"status\":\"PASS\""), msg=pt_in)
  arg_reset()
  for c in "fork w v9".to_array() {
    arg_push(c.to_int(), 1)
  }
  let vf_in = session_variants_in(h2)
  assert_true(vf_in.contains("\"ok\":true"), msg=vf_in)
  assert_true(vf_in.contains("v9"), msg=vf_in)
  let _ = session_close(h2)
}

///|
/// 空集合路径：variants score 在零画板会话也必须是合法 JSON 空数组。
test "契约：variants score 零画板输出合法空 scores 数组" {
  let h = session_open("")
  assert_true(h >= 0, msg="空文档应可开会话")
  let vs = session_variants(h, "score")
  assert_true(vs.contains("\"ok\":true"), msg=vs)
  assert_true(vs.contains("\"scores\":[]"), msg=vs)
  let _ = session_close(h)
}
