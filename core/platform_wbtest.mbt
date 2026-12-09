/// 统一设备类标准（docs/13 v3.1）：五类 + 2in1 + 画板尺寸一致性。

///|
test "device: 缺设备类追问；五类选项；mobile+wide+pc 自动 2in1" {
  match platform_plan_or_ask("登录页", "", "auto") {
    Err(e) => {
      assert_true(e.has_prefix("platform_class_ask:"))
      let payload = platform_ask_payload(e).unwrap()
      assert_true(
        payload.contains("\"options\":[\"wear\",\"mobile\",\"wide\",\"pc\",\"web\"]"),
      )
      assert_true(payload.contains("\"multi_select\":true"))
    }
    Ok(_) => fail("缺设备类必须追问")
  }
  match platform_plan_or_ask("全平台应用", "mobile,wide,pc", "auto") {
    Ok(plan) => {
      assert_true(plan.two_in_one)
      assert_eq(plan.standard, "2in1")
      assert_eq(plan.classes.length(), 3)
    }
    Err(e) => fail("mobile+wide+pc 应自动 2in1：" + e)
  }
  match platform_plan_or_ask("全平台应用", "mobile,wide,pc", "independent") {
    Ok(plan) => {
      assert_false(plan.two_in_one)
      assert_eq(plan.standard, "independent")
    }
    Err(e) => fail(e)
  }
  match platform_plan_or_ask("移动应用", "mobile,wide", "2in1") {
    Err(e) => assert_eq(e, "two_in_one_requires_mobile_wide_pc")
    Ok(_) => fail("mobile+wide 不足以启用 2in1")
  }
  for raw in ["pc", "wear", "web"] {
    match platform_plan_or_ask("任意", raw, "") {
      Ok(plan) => assert_eq(plan.classes.length(), 1)
      Err(e) => fail(raw + " 不应追问：" + e)
    }
  }
}

///|
test "device: 全平台 alias = wear+mobile+wide+pc，不含 web" {
  match platform_plan_or_ask("全平台", "all", "auto") {
    Ok(plan) => {
      assert_eq(plan.classes.length(), 4)
      let mut has_web = false
      for c in plan.classes.iter() {
        if c == Web {
          has_web = true
        }
      }
      assert_false(has_web)
      assert_true(plan.two_in_one)
    }
    Err(e) => fail(e)
  }
}

///|
test "device: 逐设备类节八项齐全，2in1 节与剥离" {
  let plan = match platform_plan_or_ask("全平台应用", "mobile,wide,pc", "auto") {
    Ok(p) => p
    Err(e) => fail(e)
  }
  let md = platform_sections_md(plan)
  assert_true(md.contains("## 设备适配"))
  assert_true(md.contains("### 移动（mobile）"))
  assert_true(md.contains("### 宽屏（pad / 折叠）（wide）"))
  assert_true(md.contains("### 桌面（pc）"))
  assert_true(md.contains("### 2in1"))
  for item in ["画布", "字号阶", "触控/指针", "圆角", "栅格", "断点", "安全区", "导航", "动效"] {
    assert_true(md.contains(item), msg="逐设备类节缺 " + item)
  }
  assert_eq(design_doc_platform_gaps(md, plan).length(), 0)
  let doc = "## 配色\n主色 #123456\n## 设备适配\n### mobile\n- 正文 99\n## 字号\n正文 15\n"
  let stripped = design_doc_strip_platform_sections(doc)
  assert_false(stripped.contains("正文 99"))
  assert_true(stripped.contains("正文 15"))
  assert_true(stripped.contains("主色 #123456"))
}

///|
test "device: 缺设备节/2in1 节给 gaps" {
  let plan = match platform_plan_or_ask("全平台", "mobile,wide,pc", "auto") {
    Ok(p) => p
    Err(e) => fail(e)
  }
  let gaps = design_doc_platform_gaps("## 配色\n主色 #123456\n", plan)
  assert_true(gaps.length() >= 4)
  let joined = gaps.join("；")
  assert_true(joined.contains("mobile"))
  assert_true(joined.contains("wide"))
  assert_true(joined.contains("pc"))
  assert_true(joined.contains("2in1"))
}

///|
test "device: store 往返保留设备类与 2in1" {
  let plan = match platform_plan_or_ask("全平台", "mobile,wide,pc", "auto") {
    Ok(p) => p
    Err(e) => fail(e)
  }
  let stored = platform_store(plan)
  match platform_from_store(stored) {
    Some(p) => {
      assert_eq(p.classes.length(), 3)
      assert_true(p.two_in_one)
      assert_eq(p.standard, "2in1")
    }
    None => fail("store 往返失败：" + stored)
  }
}

///|
test "device: 档案 JSON 五类 + 2in1 + 画板一致性规则" {
  let json = platform_profiles_json()
  for key in ["wear", "mobile", "wide", "pc", "web"] {
    assert_true(json.contains("\"" + key + "\":{"))
  }
  assert_true(json.contains("\"two_in_one\":"))
  assert_true(json.contains("\"requires\":[\"mobile\",\"wide\",\"pc\"]"))
  assert_true(json.contains("\"no_platform_questions\":true"))
  assert_true(json.contains("\"violation\":\"artboard_size_inconsistent\""))
  assert_eq(device_profiles().length(), 5)
}

///|
test "device: 触控闸/字号下限/安全区违规定位" {
  let p = Project::new()
  let ab = p.create_artboard(name="demo", width=390.0, height=844.0)
  let meta = p.artboards.get(ab).unwrap()
  let doc = meta.doc
  let _ = doc.insert_node(
    {
      ..Node::make("btn", Rect),
      component: "button",
      width: Fixed(30.0),
      height: Fixed(30.0),
      x: Fixed(20.0),
      y: Fixed(100.0),
    },
    doc.root_id,
  )
  let _ = doc.insert_node(
    {
      ..Node::make("cap", Text),
      component: "body_text",
      text: "tiny",
      width: Fixed(100.0),
      height: Fixed(20.0),
      style: { ..NodeStyle::default(), font_size: 9.0 },
    },
    doc.root_id,
  )
  let _ = doc.insert_node(
    {
      ..Node::make("bar", Rect),
      component: "app_bar",
      width: Fixed(390.0),
      height: Fixed(56.0),
      x: Fixed(0.0),
      y: Fixed(0.0),
    },
    doc.root_id,
  )
  let plan = match platform_plan_or_ask("移动", "mobile", "auto") {
    Ok(x) => x
    Err(e) => fail(e)
  }
  let v = platform_compliance_violations(meta, plan)
  let joined = v.join("\n")
  assert_true(joined.contains("touch:"))
  assert_true(joined.contains("type_floor:"))
  assert_true(joined.contains("safe_area:"))
}

///|
test "device: 画板尺寸一致性——同组混尺寸 hard，辅助板/跨组/跨方向不误报" {
  let p = Project::new()
  let _ = p.create_artboard(name="login", width=390.0, height=844.0)
  let _ = p.create_artboard(name="home", width=390.0, height=844.0)
  assert_eq(p.artboard_size_consistency_issues().length(), 0)

  // 同组第二尺寸 → 1 个偏离板（390×780）
  let _ = p.create_artboard(name="detail", width=390.0, height=780.0)
  let issues = p.artboard_size_consistency_issues()
  assert_eq(issues.length(), 1)
  assert_eq(issues[0].artboard, "detail")
  assert_eq(issues[0].group, "mobile:portrait")
  assert_eq(issues[0].baseline_width, 390.0)
  assert_eq(issues[0].baseline_height, 844.0)
  let json = p.artboard_consistency_json()
  assert_true(json.contains("artboard_size_inconsistent"))
  assert_true(json.contains("\"hard\":1"))

  // 模态/组件预览板例外
  let p2 = Project::new()
  let _ = p2.create_artboard(name="home", width=390.0, height=844.0)
  let _ = p2.create_artboard(name="[modal] dialog", width=390.0, height=600.0)
  let _ = p2.create_artboard(name="[component] button_preview", width=200.0, height=80.0)
  assert_eq(p2.artboard_size_consistency_issues().length(), 0)

  // 设备类分组：mobile / wide 各自成组
  let p3 = Project::new()
  let _ = p3.create_artboard(name="[mobile] login", width=390.0, height=844.0)
  let _ = p3.create_artboard(name="[wide] login", width=834.0, height=1194.0)
  assert_eq(p3.artboard_size_consistency_issues().length(), 0)

  // 方向单独成组
  let p4 = Project::new()
  let _ = p4.create_artboard(name="[mobile] portrait", width=390.0, height=844.0)
  let _ = p4.create_artboard(name="[mobile] landscape", width=844.0, height=390.0)
  assert_eq(p4.artboard_size_consistency_issues().length(), 0)

  // 2in1 不同窗口类各自成组
  let p5 = Project::new()
  let _ = p5.create_artboard(name="[2in1:390] home", width=390.0, height=844.0)
  let _ = p5.create_artboard(name="[2in1:1024] home", width=1024.0, height=768.0)
  assert_eq(p5.artboard_size_consistency_issues().length(), 0)
}

///|
test "device: 启动前已有异尺寸页面时 generate_from_doc 拒绝交付" {
  let p = Project::new()
  let _ = p.create_artboard(name="legacy_home", width=390.0, height=780.0)
  let doc = "## 配色\n主色 #0F766E\n背景 #F2FBF8\n卡片 #FFFFFF\n正文 #0B2A26\n## 字号\n正文 15\n## 圆角\n圆角 8 / 12 / 16\n## 设备适配\n### mobile\n- 画布 390×844\n- 触控 44\n"
  match
    p.generate_from_doc(
      intent_text="登录页",
      doc~,
      platform_class="mobile",
    ) {
    Err(e) => {
      assert_true(e.has_prefix("layout_audit_failed:"))
      assert_true(e.contains("artboard_size_inconsistent"))
    }
    Ok(_) => fail("异尺寸页面必须阻断交付")
  }
}

///|
test "device: 同族变体生成（mobile→wide），跨族跳过（mobile→pc）" {
  let p = Project::new()
  let spec = "{\"v\":1,\"palette\":{\"primary\":\"#0F766E\",\"background\":\"#F2FBF8\",\"surface\":\"#FFFFFF\",\"text_primary\":\"#0B2A26\"},\"typography\":{\"body\":15},\"radius\":{\"sm\":8,\"md\":12,\"lg\":16}}"
  match p.generate(spec~, intent_text="登录页", name="登录") {
    Err(e) => fail(e)
    Ok(_) => ()
  }
  let ids : Array[String] = []
  for k in p.artboards.keys() {
    ids.push(k)
  }
  let src = ids[0]
  let plan = match platform_plan_or_ask("移动+宽屏", "mobile,wide", "auto") {
    Ok(x) => x
    Err(e) => fail(e)
  }
  match p.generate_platform_variants(source=src, plan=plan) {
    Ok(json) => {
      assert_true(json.contains("\"variants\":["))
      assert_true(json.contains("\"device_class\":\"wide\""))
      let vid = sanitize_id(src + "_wide")
      assert_true(p.artboards.contains(vid))
    }
    Err(e) => fail("mobile→wide 同族变体失败：" + e)
  }
  let plan2 = match platform_plan_or_ask("移动+桌面", "mobile,pc", "auto") {
    Ok(x) => x
    Err(e) => fail(e)
  }
  match p.generate_platform_variants(source=src, plan=plan2) {
    Err(e) => assert_true(e.contains("platform_variants_empty"))
    Ok(json) => assert_false(json.contains("\"device_class\":\"pc\""))
  }
}

///|
test "device: platform_spec 随项目 JSON 往返" {
  let p = Project::new()
  let plan = match platform_plan_or_ask("全平台", "mobile,wide,pc", "auto") {
    Ok(x) => x
    Err(e) => fail(e)
  }
  let _ = p.create_artboard(name="demo", width=390.0, height=844.0)
  p.platform_spec = platform_store(plan)
  let json = p.to_project_json()
  let q = Project::new()
  match q.from_project_json(json) {
    Err(e) => fail("项目 JSON 回灌失败：" + e)
    Ok(_) => ()
  }
  assert_eq(q.platform_spec, p.platform_spec)
  match platform_from_store(q.platform_spec) {
    Some(loaded) => assert_true(loaded.two_in_one)
    None => fail("platform_spec 回灌后无法解析")
  }
}

///|
test "device: 2in1 窗口尺寸变体 600/840/1200/1600，分组独立" {
  let p = Project::new()
  let spec = "{\"v\":1,\"palette\":{\"primary\":\"#0F766E\",\"background\":\"#F2FBF8\",\"surface\":\"#FFFFFF\",\"text_primary\":\"#0B2A26\"},\"typography\":{\"body\":15},\"radius\":{\"sm\":8,\"md\":12,\"lg\":16}}"
  match p.generate(spec~, intent_text="全平台应用", name="app") {
    Err(e) => fail(e)
    Ok(_) => ()
  }
  let ids : Array[String] = []
  for k in p.artboards.keys() {
    ids.push(k)
  }
  let src = ids[0]
  let plan = match platform_plan_or_ask("全平台", "mobile,wide,pc", "auto") {
    Ok(x) => x
    Err(e) => fail(e)
  }
  match p.generate_platform_variants(source=src, plan=plan) {
    Ok(json) => {
      for label in ["600", "840", "1200", "1600"] {
        assert_true(json.contains("\"window_class\":\"" + label + "\""))
        assert_true(p.artboards.contains(sanitize_id(src + "_2in1_" + label)))
      }
    }
    Err(e) => fail("2in1 变体失败：" + e)
  }
  // 每个窗口类一组、组内仅一板 → 画板尺寸一致性通过
  assert_eq(p.artboard_size_consistency_issues().length(), 0)
}
