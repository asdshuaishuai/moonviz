// 布局推理 + 响应式断点 测试

///|
test "布局推理：解析中文约束" {
  assert_true(parse_layout_intent("居中对齐") is CenterNode(_))
  assert_true(parse_layout_intent("垂直排列") is VerticalStack)
  assert_true(parse_layout_intent("水平排列") is HorizontalRow)
  assert_true(parse_layout_intent("等宽") is EqualWidth)
  assert_true(parse_layout_intent("等间距") is EqualSpacing)
  assert_true(parse_layout_intent("网格 8") is GridAlign(_))
  assert_true(parse_layout_intent("放大 1.5") is ScaleAll(_))
  assert_true(parse_layout_intent("边距 16") is SetPadding(_))
  assert_true(parse_layout_intent("间距 12") is SetGap(_))
  assert_true(parse_layout_intent("hello world") is Unknown)
}

///|
test "布局推理：解析英文约束" {
  assert_true(parse_layout_intent("center the button") is CenterNode(_))
  assert_true(parse_layout_intent("vertical stack") is VerticalStack)
  assert_true(parse_layout_intent("equal width") is EqualWidth)
  assert_true(parse_layout_intent("snap to grid") is GridAlign(_))
}

///|
test "布局推理：数字提取" {
  let g = parse_layout_intent("网格 16")
  match g {
    GridAlign(v) => assert_eq(v, 16.0)
    _ => assert_true(false)
  }
  let s = parse_layout_intent("放大 2")
  match s {
    ScaleAll(f) => assert_eq(f, 2.0)
    _ => assert_true(false)
  }
}

///|
test "布局推理：执行约束" {
  let p = Project::new()
  let ab = p.create_artboard(name="reason_test")
  let _ = p.place_component(
    artboard=ab,
    component_id="button",
    instance_id="b1",
    x=10.0,
    y=10.0,
  )
  // 执行"居中"
  match p.apply_constraint("居中对齐", artboard=ab) {
    Ok(json) => assert_true(json.contains("\"ok\":true") || json.contains("x"))
    Err(_) => assert_true(false)
  }
  // 执行"垂直排列"
  match p.apply_constraint("垂直排列", artboard=ab) {
    Ok(json) => assert_true(json.contains("vertical_stack"))
    Err(_) => assert_true(false)
  }
  // 执行"等宽"
  match p.apply_constraint("等宽", artboard=ab) {
    Ok(json) => assert_true(json.contains("equal_width"))
    Err(_) => assert_true(false)
  }
}

///|
/// 回归（评审 F38）：MoveTop/MoveBottom 曾把父容器全部子节点压到同一个
/// y（顶部全 0、底部写死 700）——必然重叠违规，且 700 与画板高度无关。
/// 现按求解高度级联错开（保留相对次序），底边锚定父容器 bottom。
test "布局推理：移到顶部（级联错开，不重叠）" {
  let p = Project::new()
  let ab = p.create_artboard(name="edge_top", width=390.0, height=844.0)
  let _ = p.place_component(
    artboard=ab,
    component_id="button",
    instance_id="t1",
    x=20.0,
    y=500.0,
    w=120.0,
    h=44.0,
  )
  let _ = p.place_component(
    artboard=ab,
    component_id="button",
    instance_id="t2",
    x=20.0,
    y=300.0,
    w=120.0,
    h=44.0,
  )
  match p.apply_intent(MoveTop, artboard=ab) {
    Ok(json) => assert_true(json.contains("\"intent\":\"move_top\""))
    Err(_) => assert_true(false)
  }
  match p.artboards.get(ab) {
    None => assert_true(false)
    Some(meta) => {
      let layout = solve(meta.doc)
      match (layout.rect_of("t1"), layout.rect_of("t2")) {
        (Some(r1), Some(r2)) => {
          // 首个贴顶，次序保留，级联间距 8：t1@0 → t2@52
          assert_eq(r1.y, 0.0)
          assert_eq(r2.y, 52.0)
          // 不重叠（旧实现两个都压 y=0）
          assert_true(r2.y >= r1.y + r1.height - 0.001)
        }
        _ => assert_true(false)
      }
    }
  }
}

///|
test "布局推理：移到底部（锚定父容器 bottom，不写死 700）" {
  let p = Project::new()
  // 画板高 600 ≠ 700：写死 700 会直接把节点推出画板
  let ab = p.create_artboard(name="edge_bottom", width=390.0, height=600.0)
  let _ = p.place_component(
    artboard=ab,
    component_id="button",
    instance_id="b1",
    x=20.0,
    y=100.0,
    w=120.0,
    h=44.0,
  )
  let _ = p.place_component(
    artboard=ab,
    component_id="button",
    instance_id="b2",
    x=20.0,
    y=200.0,
    w=120.0,
    h=44.0,
  )
  match p.apply_intent(MoveBottom, artboard=ab) {
    Ok(json) => assert_true(json.contains("\"intent\":\"move_bottom\""))
    Err(_) => assert_true(false)
  }
  match p.artboards.get(ab) {
    None => assert_true(false)
    Some(meta) => {
      let layout = solve(meta.doc)
      match (layout.rect_of("b1"), layout.rect_of("b2")) {
        (Some(r1), Some(r2)) => {
          // 总高 44+8+44=96 → 起始 y = 600-96 = 504；末节点 bottom 贴父容器底
          assert_eq(r1.y, 504.0)
          assert_eq(r2.y, 556.0)
          assert_true((r2.y + r2.height - 600.0).abs() <= 0.001)
          // 全部留在画板内（旧实现写死 y=700 越界）
          assert_true(r1.y >= 0.0)
          assert_true(r2.y + r2.height <= 600.0 + 0.001)
          assert_true(r2.y >= r1.y + r1.height - 0.001)
        }
        _ => assert_true(false)
      }
    }
  }
}

///|
test "响应式断点：默认断点" {
  let bps = default_breakpoints()
  assert_eq(bps.length(), 3)
  assert_eq(bps[0].name, "mobile")
  assert_eq(bps[1].name, "tablet")
  assert_eq(bps[2].name, "desktop")
  let json = breakpoints_json()
  assert_true(json.contains("\"mobile\""))
  assert_true(json.contains("\"tablet\""))
  assert_true(json.contains("\"desktop\""))
}

///|
test "响应式：生成变体" {
  let p = Project::new()
  let ab = p.create_artboard(name="resp_test", width=390.0, height=844.0)
  let _ = p.place_component(
    artboard=ab,
    component_id="button",
    instance_id="btn1",
  )
  let _ = p.place_component(
    artboard=ab,
    component_id="card",
    instance_id="card1",
  )
  match p.generate_responsive(artboard=ab) {
    Ok(json) => {
      assert_true(json.contains("\"ok\":true"))
      assert_true(json.contains("resp_test_tablet"))
      assert_true(json.contains("resp_test_desktop"))
    }
    Err(_) => assert_true(false)
  }
  // 验证变体存在且尺寸不同
  let variants = p.list_breakpoint_variants(artboard=ab)
  assert_true(variants.contains("\"mobile\""))
  assert_true(variants.contains("\"tablet\""))
  assert_true(variants.contains("\"desktop\""))
  // 平板/桌面断点对齐五设备类基线（wide 834×1194 / pc 1440×900）
  match p.artboards.get("resp_test_tablet") {
    Some(tab) => assert_eq(tab.width, 834.0)
    None => assert_true(false)
  }
  match p.artboards.get("resp_test_desktop") {
    Some(dsk) => assert_eq(dsk.width, 1440.0)
    None => assert_true(false)
  }
}

///|
/// 回归：响应式自产变体不能触发 §1.11 画板尺寸一致性 hard。
/// tablet 834 宽低于 wide 阈值 840（core/platform.mbt 的分组逻辑），
/// 变体显示名必须带 [wide]/[pc] 显式设备标签，否则 390 基板与 tablet
/// 同落 mobile:portrait，generate-doc 被 layout_audit_failed 拒绝。
test "响应式：断点标签消除 §1.11 自产 hard（预览/列表仍按 id 可用）" {
  let p = Project::new()
  let home = p.create_artboard(name="home", width=390.0, height=844.0)
  let _ = p.place_component(
    artboard=home,
    component_id="button",
    instance_id="home_btn",
  )
  match p.generate_responsive(artboard=home) {
    Ok(_) => ()
    Err(e) => fail("生成响应式失败：" + e)
  }
  match p.artboards.get("home_tablet") {
    Some(tab) => {
      assert_eq(tab.width, 834.0)
      assert_eq(tab.height, 1194.0)
      assert_true(tab.name.contains("[wide]"))
    }
    None => fail("缺少 home_tablet")
  }
  match p.artboards.get("home_desktop") {
    Some(dsk) => {
      assert_eq(dsk.width, 1440.0)
      assert_eq(dsk.height, 900.0)
      assert_true(dsk.name.contains("[pc]"))
    }
    None => fail("缺少 home_desktop")
  }
  assert_eq(p.artboard_size_consistency_issues().length(), 0)
  assert_true(p.artboard_consistency_json().contains("\"hard\":0"))
  match p.preview_breakpoint(artboard="home", breakpoint="tablet") {
    Ok(json) => assert_true(json.contains("\"width\":834"))
    Err(e) => fail("预览 tablet 失败：" + e)
  }
  let variants = p.list_breakpoint_variants(artboard="home")
  assert_true(variants.contains("\"tablet\""))
  assert_true(variants.contains("\"desktop\""))
}

///|
test "响应式：预览断点" {
  let p = Project::new()
  let ab = p.create_artboard(name="pv_test")
  let _ = p.place_component(
    artboard=ab,
    component_id="button",
    instance_id="btn",
  )
  let _ = p.generate_responsive(artboard=ab)
  match p.preview_breakpoint(artboard=ab, breakpoint="mobile") {
    Ok(json) => assert_true(json.contains("\"mobile\""))
    Err(_) => assert_true(false)
  }
  match p.preview_breakpoint(artboard=ab, breakpoint="tablet") {
    Ok(json) => assert_true(json.contains("\"tablet\""))
    Err(_) => assert_true(false)
  }
}

///|
test "Agent 超级工作流：模板→布局推理→响应式→全链路" {
  let p = Project::new()

  // 1) 模板创建
  let login = match p.apply_template(template_id="login") {
    Ok(id) => id
    Err(_) => {
      assert_true(false)
      return
    }
  }

  // 2) 布局推理：自动优化
  match p.apply_constraint("垂直排列", artboard=login) {
    Ok(_) => ()
    Err(_) => assert_true(false)
  }
  match p.apply_constraint("等宽", artboard=login) {
    Ok(_) => ()
    Err(_) => assert_true(false)
  }

  // 3) 响应式变体
  match p.generate_responsive(artboard=login) {
    Ok(json) => assert_true(json.contains("\"ok\":true"))
    Err(_) => assert_true(false)
  }

  // 4) 预览各断点
  let _ = p.preview_breakpoint(artboard=login, breakpoint="mobile")
  let _ = p.preview_breakpoint(artboard=login, breakpoint="tablet")
  let _ = p.preview_breakpoint(artboard=login, breakpoint="desktop")

  // 5) 列出变体
  let variants = p.list_breakpoint_variants(artboard=login)
  assert_true(variants.contains("\"tablet\""))
  assert_true(variants.contains("\"desktop\""))

  // 6) 导出（含所有变体）
  let html = p.export_html()
  assert_true(html.contains(login))
}

///|
/// 回归：绝对定位画板（模板）的响应式变体必须不越界。
/// 曾经的实现把绝对定位画布强行改成横向栈布局，节点按流式依次排开导致
/// x 单调累加越界，自产变体过不了引擎自身的 contained_in_parent 门禁。
test "响应式：绝对定位画板变体不越界（门禁自洽）" {
  let p = Project::new()
  let login = match p.apply_template(template_id="login") {
    Ok(id) => id
    Err(_) => {
      assert_true(false)
      return
    }
  }
  match p.generate_responsive(artboard=login) {
    Ok(_) => ()
    Err(_) => assert_true(false)
  }
  for suffix in ["_tablet", "_desktop"] {
    let vid = login + suffix
    match p.artboards.get(vid) {
      Some(ab) => {
        let layout = solve(ab.doc)
        for id in ab.doc.nodes.keys() {
          if id == ab.doc.root_id {
            continue
          }
          match layout.rect_of(id) {
            Some(r) => {
              assert_true(r.x >= -0.001)
              assert_true(r.y >= -0.001)
              assert_true(r.x + r.width <= ab.width + 0.001)
              assert_true(r.y + r.height <= ab.height + 0.001)
            }
            None => ()
          }
        }
      }
      None => assert_true(false)
    }
  }
}
