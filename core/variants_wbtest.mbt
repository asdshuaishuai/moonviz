///|
/// 变体探索：fork 必须深拷贝整棵节点树（含 children），预检失败零变更。
test "variants：fork 深拷贝层级且互不影响；预检失败不留半成品" {
  let p = Project::new()
  let base = p.create_artboard(name="base_a")
  let _ = p.place_component(
    artboard=base,
    component_id="button",
    instance_id="cta",
  )
  let before_nodes = match p.artboards.get(base) {
    Some(ab) => ab.doc.nodes.length()
    None => 0
  }
  assert_true(before_nodes > 1)
  // 类型错误的名字先不创建：["ok_v", "bad!"] 归一后都是合法 id；
  // 用已存在的画板名制造冲突，必须在创建 ok_v 之前失败
  let existing = p.create_artboard(name="taken")
  assert_eq(existing, "taken")
  match p.fork_variants(base=base, names=["ok_v", "taken"]) {
    Ok(_) => assert_true(false, msg="撞已有画板应失败")
    Err(e) => assert_true(e.contains("variant_exists: taken"), msg=e)
  }
  assert_true(!p.artboards.contains("ok_v"), msg="失败不能创建半成品")
  // 空名/重复名（归一后）
  match p.fork_variants(base=base, names=[]) {
    Ok(_) => assert_true(false)
    Err(e) => assert_eq(e, "variant_names_empty")
  }
  match p.fork_variants(base=base, names=[""]) {
    Ok(_) => assert_true(false)
    Err(e) => assert_true(e.contains("variant_name_invalid"), msg=e)
  }
  match p.fork_variants(base=base, names=["Foo", "foo"]) {
    Ok(_) => assert_true(false)
    Err(e) => assert_true(e.contains("variant_duplicate: foo"), msg=e)
  }
  assert_true(!p.artboards.contains("foo"))
  // 未知基础画板
  match p.fork_variants(base="nope", names=["v1"]) {
    Ok(_) => assert_true(false)
    Err(e) => assert_true(e.contains("unknown_artboard: nope"), msg=e)
  }
  // 成功 fork：树深拷贝 + 节点状态随名字标记重建
  match p.fork_variants(base=base, names=["v1", "v2"]) {
    Ok(json) => {
      assert_true(json.contains("\"ok\":true"))
      assert_true(json.contains("\"base\":\"base_a\""))
      assert_true(json.contains("\"v1\",\"v2\""))
    }
    Err(e) => assert_true(false, msg=e)
  }
  assert_true(p.artboards.contains("v1") && p.artboards.contains("v2"))
  // 修改源节点不得影响变体拷贝（children 数组独立）
  let _ = p.edit_node(artboard=base, node_id="cta", kvs=[("text", "BASE")])
  match p.artboards.get("v1") {
    Some(ab) =>
      match ab.doc.get("cta") {
        Some(n) => assert_true(n.text != "BASE", msg="变体应保有拷贝前的文字")
        None => assert_true(false)
      }
    None => assert_true(false)
  }
  // root 也存在，节点数量一致
  let src_n = match p.artboards.get(base) {
    Some(ab) => ab.doc.nodes.length()
    None => 0
  }
  let var_n = match p.artboards.get("v2") {
    Some(ab) => ab.doc.nodes.length()
    None => 0
  }
  assert_eq(src_n, var_n)
}

///|
/// 变体状态：fork 出来的画板也要能从节点名标记重建状态表，源/变体互不覆盖。
test "variants：fork 后状态按新画板键独立重建" {
  let p = Project::new()
  let base = p.create_artboard(name="st_base")
  let _ = p.place_component(
    artboard=base,
    component_id="button",
    instance_id="cta",
  )
  match
    p.define_component_state(artboard=base, node_id="cta", state_name="pressed", patch={
      ..NodePatch::empty(),
      fill: Some("#111111"),
    }) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  match p.fork_variants(base=base, names=["st_var"]) {
    Ok(_) => ()
    Err(e) => assert_true(false, msg=e)
  }
  match p.node_states.get(state_key("st_var", "cta")) {
    Some(def) => assert_true(def.states.contains("pressed"), msg="变体应重建状态")
    None => assert_true(false, msg="变体状态表缺席")
  }
  // 源板状态仍在自己的键下
  assert_true(p.node_states.contains(state_key("st_base", "cta")))
  match p.node_states.get(state_key("st_base", "cta")) {
    Some(def) => assert_true(def.states.contains("pressed"))
    None => assert_true(false)
  }
}

///|
/// merge：目标整体替换为源深拷贝、尺寸对齐、旧状态清空后按源重建、入口板迁移。
test "variants：merge 深拷贝、尺寸对齐、状态重建与入口板迁移" {
  let p = Project::new()
  let _ = p.create_artboard(name="target_a")
  let _ = p.place_component(
    artboard="target_a",
    component_id="button",
    instance_id="old_btn",
  )
  let _ = p.define_component_state(
    artboard="target_a",
    node_id="old_btn",
    state_name="pressed",
    patch={ ..NodePatch::empty(), fill: Some("#222222") },
  )
  let _ = p.create_artboard(name="source_b", width=800.0, height=600.0)
  let _ = p.place_component(
    artboard="source_b",
    component_id="button",
    instance_id="new_btn",
  )
  let _ = p.define_component_state(
    artboard="source_b",
    node_id="new_btn",
    state_name="disabled",
    patch={ ..NodePatch::empty(), fill: Some("#999999") },
  )
  match p.merge_variant(source="source_b", target="target_a") {
    Ok(json) => {
      assert_true(json.contains("\"ok\":true"), msg=json)
      assert_true(json.contains("\"source\":\"source_b\""), msg=json)
      assert_true(json.contains("\"target\":\"target_a\""), msg=json)
    }
    Err(e) => assert_true(false, msg=e)
  }
  match p.artboards.get("target_a") {
    Some(ab) => {
      assert_eq(ab.width, 800.0)
      assert_eq(ab.height, 600.0)
      assert_true(ab.doc.has("new_btn"))
      assert_true(!ab.doc.has("old_btn"))
    }
    None => assert_true(false)
  }
  // 旧状态清空、源状态标记重建到目标键
  assert_true(!p.node_states.contains(state_key("target_a", "old_btn")))
  match p.node_states.get(state_key("target_a", "new_btn")) {
    Some(def) => assert_true(def.states.contains("disabled"))
    None => assert_true(false)
  }
  // 深拷贝：改源不影响目标
  let _ = p.edit_node(artboard="source_b", node_id="new_btn", kvs=[("text", "SRC")])
  match p.artboards.get("target_a") {
    Some(ab) =>
      match ab.doc.get("new_btn") {
        Some(n) => assert_true(n.text != "SRC", msg="merge 后目标应独立于源")
        None => assert_true(false)
      }
    None => assert_true(false)
  }
  // 入口板指向源时迁到目标；同板/未知板报错
  let p2 = Project::new()
  let _ = p2.create_artboard(name="e_src")
  let _ = p2.create_artboard(name="e_tgt")
  p2.entry_board = "e_src"
  let _ = p2.merge_variant(source="e_src", target="e_tgt")
  assert_eq(p2.entry_board, "e_tgt")
  match p2.merge_variant(source="e_tgt", target="e_tgt") {
    Ok(_) => assert_true(false)
    Err(e) => assert_true(e.contains("same_artboard: e_tgt"), msg=e)
  }
  match p2.merge_variant(source="ghost", target="e_tgt") {
    Ok(_) => assert_true(false)
    Err(e) => assert_true(e.contains("unknown_artboard: ghost"), msg=e)
  }
  match p2.merge_variant(source="e_tgt", target="ghost") {
    Ok(_) => assert_true(false)
    Err(e) => assert_true(e.contains("unknown_artboard: ghost"), msg=e)
  }
}

///|
/// score：每个画板一行评分（含 score/artboard/nodes），id 引号转义不破坏 JSON。
test "variants：score 评分信封与 id 转义" {
  let p = Project::new()
  let a = p.create_artboard(name="sc_a")
  let _ = p.place_component(
    artboard=a,
    component_id="button",
    instance_id="sc_btn",
  )
  let scores = p.score_variants()
  assert_true(scores.contains("\"artboard\":\"sc_a\""))
  assert_true(scores.contains("\"violations\":"))
  assert_true(scores.contains("\"lint\":"))
  assert_true(scores.contains("\"alignment_hints\":"))
  assert_true(scores.contains("\"nodes\":"))
  assert_true(scores.contains("\"score\":"))
  // 手工注入带引号的 id（绕过 sanitize）：必须转义而非裸拼
  let doc = Document::new({ width: 100.0, height: 100.0, })
  p.artboards.set("q\"id", { id: "q\"id", name: "q\"id", width: 100.0, height: 100.0, doc, })
  let escaped = p.score_variants()
  assert_true(escaped.contains("\"artboard\":\"q\\\"id\""), msg=escaped)
  assert_false(escaped.contains("\"artboard\":\"q\"id\""))
}

///|
/// variants_command（CLI / MCP 共用文本规格）：fork/score/merge/用法/未知子命令。
test "variants_command：fork/score/merge 与错误信封" {
  let p = Project::new()
  let _ = p.create_artboard(name="cmd_base")
  let _ = p.place_component(
    artboard="cmd_base",
    component_id="button",
    instance_id="cmd_btn",
  )
  let r1 = variants_command(p, "fork cmd_base v1,v2")
  assert_true(r1.contains("\"ok\":true"), msg=r1)
  assert_true(r1.contains("\"v1\",\"v2\""), msg=r1)
  assert_true(p.artboards.contains("v1") && p.artboards.contains("v2"))
  // 空格分隔多名字
  let r2 = variants_command(p, "fork cmd_base v3 v4")
  assert_true(r2.contains("\"v3\",\"v4\""), msg=r2)
  // 错误：缺参数 / 空规格 / 未知子命令 / 冲突
  assert_true(variants_command(p, "fork").contains("variant_usage"))
  assert_true(variants_command(p, "").contains("variant_usage"))
  assert_true(variants_command(p, "merge cmd_base").contains("variant_usage"))
  assert_true(
    variants_command(p, "wat x").contains("unknown_variant_sub: wat"),
  )
  let r3 = variants_command(p, "fork cmd_base v1")
  assert_true(r3.contains("\"ok\":false"), msg=r3)
  assert_true(r3.contains("variant_exists: v1"), msg=r3)
  // score 返回 ok 信封，scores 为评分数组
  let sc = variants_command(p, "score")
  assert_true(sc.contains("\"ok\":true"), msg=sc)
  assert_true(sc.contains("\"scores\":["), msg=sc)
  assert_true(sc.contains("\"artboard\":\"cmd_base\""), msg=sc)
  // merge 成功与错误
  let m1 = variants_command(p, "merge v1 cmd_base")
  assert_true(m1.contains("\"ok\":true"), msg=m1)
  let m2 = variants_command(p, "merge nope cmd_base")
  assert_true(m2.contains("\"ok\":false"), msg=m2)
  assert_true(m2.contains("unknown_artboard: nope"), msg=m2)
}
