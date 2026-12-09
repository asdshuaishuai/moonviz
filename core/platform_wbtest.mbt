///|
/// 设备类询问树（docs §3）：顺序固定，缺一步返回对应 ask。
test "platform: 询问顺序 设备类 → 折叠/pad → 2in1 → 标准" {
  match platform_plan_or_ask("登录页", "", "", "", "") {
    Err(e) => assert_true(e.has_prefix("platform_class_ask:"))
    Ok(_) => fail("缺设备类必须追问")
  }
  match platform_plan_or_ask("登录页", "mobile", "", "", "") {
    Err(e) => assert_true(e.has_prefix("fold_pad_ask:"))
    Ok(_) => fail("含移动未答折叠/pad 必须追问")
  }
  // 全平台先问折叠/pad，再问 2in1
  match platform_plan_or_ask("登录页", "all", "none", "", "") {
    Err(e) => assert_true(e.has_prefix("harmony_2in1_ask:"))
    Ok(_) => fail("全平台未答 2in1 必须追问")
  }
  match platform_plan_or_ask("登录页", "all", "none", "false", "") {
    Err(e) => assert_true(e.has_prefix("standard_ask:"))
    Ok(_) => fail("含移动未答设计标准必须追问")
  }
  // 仅 PC：不追问标准
  match platform_plan_or_ask("后台", "pc", "", "", "") {
    Ok(plan) => {
      assert_eq(plan.kinds.length(), 3)
      assert_eq(plan.include_fold_pad, "none")
      assert_eq(plan.mobile_standard, "independent")
    }
    Err(e) => fail("仅 PC 不应追问：" + e)
  }
  // 仅穿戴：不追问
  match platform_plan_or_ask("手表", "wear", "", "", "") {
    Ok(plan) => assert_eq(plan.kinds.length(), 3)
    Err(e) => fail("仅穿戴不应追问：" + e)
  }
  // 仅 Web：不追问
  match platform_plan_or_ask("官网", "web", "", "", "") {
    Ok(plan) => {
      assert_eq(plan.kinds.length(), 1)
      assert_eq(platform_key(plan.kinds[0]), "web")
    }
    Err(e) => fail("仅 Web 不应追问：" + e)
  }
}

///|
/// 设备类展开：全平台 = 移动+PC+穿戴（不含 web）；折叠/pad 只在声明后加入。
test "platform: 全平台展开与折叠/pad 声明" {
  match platform_plan_or_ask("登录页", "all", "both", "true", "unified") {
    Ok(plan) => {
      // 3 移动 + 3 PC + 3 穿戴 + 折叠 + 平板 = 11
      assert_eq(plan.kinds.length(), 11)
      let mut has_web = false
      for k in plan.kinds.iter() {
        if platform_key(k) == "web" {
          has_web = true
        }
      }
      assert_false(has_web, msg="全平台不得包含 web")
      // 移动统一：android 也用 apple 美学（交互档案仍按 material）
      assert_eq(platform_aesthetic_for(plan, Android), "apple")
      // PC 恒独立
      assert_eq(platform_aesthetic_for(plan, Win), "fluent")
      assert_eq(platform_standard_label(plan, Mac), "independent")
      // 2in1：鸿蒙手机/PC 归 harmony
      assert_eq(platform_aesthetic_for(plan, HarmonyPhone), "harmony")
      assert_eq(platform_aesthetic_for(plan, HarmonyPC), "harmony")
      assert_eq(platform_standard_label(plan, HarmonyPhone), "2in1")
    }
    Err(e) => fail("全平台计划失败：" + e)
  }
  // 移动 + 折叠：4 平台；移动 + pad：4 平台
  match platform_plan_or_ask("列表", "mobile", "fold", "", "unified") {
    Ok(plan) => {
      assert_eq(plan.kinds.length(), 4)
      assert_eq(plan.mobile_standard, "unified")
    }
    Err(e) => fail(e)
  }
  match platform_plan_or_ask("列表", "mobile", "pad", "", "independent") {
    Ok(plan) => {
      assert_eq(plan.kinds.length(), 4)
      assert_eq(platform_aesthetic_for(plan, HarmonyPhone), "harmony")
      assert_eq(platform_aesthetic_for(plan, IOS), "apple")
    }
    Err(e) => fail(e)
  }
}

///|
/// 逐平台设计说明：每平台一节，八项齐全；平台节不污染全局 spec。
test "platform: 逐平台节八项与平台节剥离" {
  match platform_plan_or_ask("登录页", "mobile", "none", "", "unified") {
    Ok(plan) => {
      let md = platform_sections_md(plan)
      assert_true(md.contains("## 平台适配"))
      assert_true(md.contains("### iOS"))
      assert_true(md.contains("字号阶"))
      assert_true(md.contains("触控闸"))
      assert_true(md.contains("圆角"))
      assert_true(md.contains("栅格"))
      assert_true(md.contains("断点"))
      assert_true(md.contains("安全区"))
      assert_true(md.contains("导航"))
      assert_true(md.contains("动效"))
      let gaps = design_doc_platform_gaps(md, plan)
      assert_eq(gaps.length(), 0)
    }
    Err(e) => fail(e)
  }
  let doc = "## 配色\n主色 #123456\n## 平台适配\n### iOS\n- 正文 99\n## 字号\n正文 15\n"
  let stripped = design_doc_strip_platform_sections(doc)
  assert_false(stripped.contains("正文 99"))
  assert_true(stripped.contains("正文 15"))
  assert_true(stripped.contains("主色 #123456"))
}

///|
/// 会话态 store 往返：comply 的平台维度依赖它，切片偏移错一位即静默失效。
test "platform: store 往返保留设备类/折叠/2in1/标准" {
  match platform_plan_or_ask("登录页", "all", "both", "true", "unified") {
    Ok(plan) => {
      let s = platform_store(plan)
      match platform_from_store(s) {
        Some(p) => {
          assert_eq(p.kinds.length(), plan.kinds.length())
          assert_eq(p.include_fold_pad, "both")
          assert_true(p.harmony_2in1)
          assert_eq(p.mobile_standard, "unified")
        }
        None => fail("store 往返失败：" + s)
      }
    }
    Err(e) => fail(e)
  }
}

///|
/// 平台遵从：触控闸 / 字号下限 / 安全区。
test "platform: 触控闸与字号下限违规定位" {
  let doc = Document::new({ width: 390.0, height: 844.0 })
  let btn = {
    ..Node::make("btn", Frame),
    component: "button",
    width: Fixed(30.0),
    height: Fixed(30.0),
    x: Fixed(20.0),
    y: Fixed(100.0),
  }
  let _ = doc.insert_node(btn, doc.root_id)
  let txt = {
    ..Node::make("txt", Text),
    text: "正文",
    component: "text",
    width: Fixed(100.0),
    height: Fixed(20.0),
    x: Fixed(20.0),
    y: Fixed(140.0),
    style: { ..NodeStyle::default(), font_size: 9.0 },
  }
  let _ = doc.insert_node(txt, doc.root_id)
  let ab : ArtboardMeta = {
    id: "login",
    name: "login",
    width: 390.0,
    height: 844.0,
    doc,
  }
  match platform_plan_or_ask("登录页", "mobile", "none", "", "unified") {
    Ok(plan) => {
      let vs = platform_compliance_violations(ab, plan)
      let joined = vs.join(" | ")
      assert_true(joined.contains("touch:"))
      assert_true(joined.contains("type_floor:"))
    }
    Err(e) => fail(e)
  }
}

///|
/// platform_spec 随项目 JSON 往返（宿主保存/恢复；canonical MBT 不承载）。
test "platform: platform_spec 项目 JSON 往返" {
  let p = Project::new()
  let _ = p.create_artboard(name="a")
  p.platform_spec = "platform_class=mobile;include_fold_pad=none;harmony_2in1=false;standard=unified"
  let js = p.to_project_json()
  let q = Project::new()
  match q.from_project_json(js) {
    Ok(_) => assert_eq(q.platform_spec, p.platform_spec)
    Err(e) => fail("项目 JSON 载入失败：" + e)
  }
}

///|
/// 平台变体：同族克隆 + 画布尺寸 + [平台] 标签；跨族跳过。
test "platform: 同族平台变体生成（移动/PC）" {
  let p = Project::new()
  let base = match p.apply_template(template_id="login", width=390.0, height=844.0) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  match platform_plan_or_ask("登录页", "mobile", "none", "", "unified") {
    Ok(plan) => {
      let j = match p.generate_platform_variants(source=base, plan~) {
        Ok(x) => x
        Err(e) => fail(e)
      }
      assert_true(j.contains("\"login_ios\""))
      assert_true(j.contains("\"login_android\""))
      assert_true(j.contains("\"login_harmony_phone\""))
      assert_true(j.contains("\"hard\":0"))
      let ios = match p.artboards.get(base + "_ios") {
        Some(a) => a
        None => fail("缺 t_ios")
      }
      assert_eq(ios.width, 390.0)
      assert_true(ios.name.contains("[ios]"))
    }
    Err(e) => fail(e)
  }
  // PC 三套独立画布
  let p2 = Project::new()
  let base2 = match p2.apply_template(template_id="pc_app", width=1280.0, height=800.0) {
    Ok(a) => a
    Err(e) => fail(e)
  }
  match platform_plan_or_ask("后台", "pc", "", "", "") {
    Ok(plan) => {
      let j = match p2.generate_platform_variants(source=base2, plan~) {
        Ok(x) => x
        Err(e) => fail(e)
      }
      assert_true(j.contains("\"pc_app_mac\""))
      assert_true(j.contains("\"pc_app_win\""))
      assert_true(j.contains("\"pc_app_harmony_pc\""))
      assert_eq(p2.artboards.get(base2 + "_mac").unwrap().width, 1440.0)
    }
    Err(e) => fail(e)
  }
}
