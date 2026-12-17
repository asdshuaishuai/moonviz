///|
/// 组件规范（norms）测试：检测、修复、critique 第 9 维三端同一判据。
/// 场景取自真实弱模型产出（demo.ddp 类）：按钮刚好卡住文案、圆角混乱、
/// 全宽条带圆角顶出屏幕边缘。

///|
/// 构造规范偏差画板：紧按钮 + 方硬圆角 + 全宽 tab_bar 带圆角
fn norms_make_dirty_project() -> Project {
  let p = Project::new()
  let _ = p.create_artboard(name="norms_test", width=390.0, height=844.0)
  // 卡文案的按钮：文案 2 个汉字 ≈ 28px + 24 留白 = 52，故意给 40×24
  let _ = p.place_component(
    artboard="norms_test",
    component_id="button",
    instance_id="tight_btn",
    variant="primary",
    x=20.0,
    y=100.0,
    w=40.0,
    h=24.0,
  )
  let _ = apply_operation(p, "update norms_test tight_btn text=发送")
  // 方硬圆角的 select（radius 0 < 8 档）
  let _ = p.place_component(
    artboard="norms_test",
    component_id="select",
    instance_id="hard_select",
    x=20.0,
    y=160.0,
    w=200.0,
    h=40.0,
  )
  let _ = apply_operation(p, "update norms_test hard_select radius=0")
  // 全宽 tab_bar 带圆角
  let _ = p.place_component(
    artboard="norms_test",
    component_id="tab_bar",
    instance_id="round_tabbar",
    y=788.0,
    w=390.0,
    h=56.0,
  )
  let _ = apply_operation(p, "update norms_test round_tabbar radius=10")
  p
}

///|
test "norms：检测按钮卡文案 / 方硬圆角 / 全宽条圆角" {
  let p = norms_make_dirty_project()
  match p.artboards.get("norms_test") {
    None => assert_true(false)
    Some(ab) => {
      let layout = solve(ab.doc)
      let issues = norm_issues(ab.doc, layout)
      assert_true(issues.length() >= 3)
      // 每条建议都带具体尺寸（Agent 读到即可改）
      let mut has_size_advice = false
      let mut has_radius_advice = false
      let mut has_fullbleed_advice = false
      for s in issues.iter() {
        if s.contains("文案需 ≥") {
          has_size_advice = true
        }
        if s.contains("radius 8") {
          has_radius_advice = true
        }
        if s.contains("radius 0") {
          has_fullbleed_advice = true
        }
      }
      assert_true(has_size_advice)
      assert_true(has_radius_advice)
      assert_true(has_fullbleed_advice)
    }
  }
}

///|
test "norms：auto_fix 一键修复组件规范" {
  let p = norms_make_dirty_project()
  match p.auto_fix(artboard="norms_test") {
    Ok(json) => {
      assert_true(json.contains("component_norm"))
      assert_true(
        json.contains("文案留白") ||
        json.contains("圆角") ||
        json.contains("全宽条"),
      )
    }
    Err(_) => assert_true(false)
  }
  // 修复后：规范清零（norm_issues 无偏差），且不引入新的硬视觉债
  match p.artboards.get("norms_test") {
    None => assert_true(false)
    Some(ab) => {
      let layout = solve(ab.doc)
      assert_eq(norm_issues(ab.doc, layout).length(), 0)
      // 按钮文案不再卡边：宽 ≥ 文案宽 + 24
      match ab.doc.nodes.get("tight_btn") {
        None => assert_true(false)
        Some(n) =>
          match layout.rect_of("tight_btn") {
            None => assert_true(false)
            Some(r) => {
              let ts = text_intrinsic(n.text, n.style.font_size)
              assert_true(r.width >= ts.width + 24.0 - 0.5)
              assert_true(r.height >= n.style.font_size + 20.0 - 0.5)
            }
          }
      }
      // 方正圆润：select 圆角归档 8
      match ab.doc.nodes.get("hard_select") {
        None => assert_true(false)
        Some(n) => assert_true(n.style.corner_radius >= 8.0)
      }
      // 全宽条直角
      match ab.doc.nodes.get("round_tabbar") {
        None => assert_true(false)
        Some(n) => assert_eq(n.style.corner_radius, 0.0)
      }
    }
  }
}

///|
test "norms：critique 第 9 维 norms 在场且计分" {
  let p = norms_make_dirty_project()
  match p.critique(artboard="norms_test") {
    Ok(json) => {
      assert_true(json.contains("\"principle\":\"norms\""))
      // 脏画板的 norms 维度必须给出偏差数
      assert_true(json.contains(" 处规范偏差"))
    }
    Err(_) => assert_true(false)
  }
  // 修复后 norms v1 维度走满分路径（v2 新增触控/字号/密度规则可能仍报——
  // v2 是比 v1 更严的规范，auto_fix 只修 v1 可修项）
  let _ = p.auto_fix(artboard="norms_test")
  match p.critique(artboard="norms_test") {
    Ok(json) =>
      // v2 新增规则可能仍报（auto_fix 只修 v1 可修项），norms 维度应存在
      assert_true(json.contains("norms"), msg="norms 维度应存在")
    Err(_) => assert_true(false)
  }
}

///|
test "norms：合规文档零偏差（模板不产生新债）" {
  let p = Project::new()
  let _ = p.apply_template(template_id="login")
  match p.artboards.get("login") {
    None => assert_true(false)
    Some(ab) => {
      let layout = solve(ab.doc)
      // 内置模板是规范基线：不允许被新规范判出偏差（否则发版即债）
      assert_eq(norm_issues(ab.doc, layout).length(), 0)
    }
  }
}

///|
test "norms：list_components 下发 norm 字段" {
  let j = list_components_json(builtin_components())
  assert_true(j.contains("\"norm\":\"宽 ≥ 文案宽+24"))
  assert_true(j.contains("全宽顶边条"))
}

///|
/// 回归（评审 R1）：norm_fix_pass 的 update 闭包曾无条件写 Fixed(new_w/new_h)，
/// 圆角-only 路径会把 w=fill 的组件静默降级为定宽（报告还显示宽高不变）。
test "norms：圆角-only 修复不把 Fill 宽降级为 Fixed" {
  let p = Project::new()
  let _ = p.create_artboard(name="norms_fill", width=390.0, height=844.0)
  let _ = p.place_component(
    artboard="norms_fill",
    component_id="button",
    instance_id="fill_btn",
    variant="primary",
    x=20.0,
    y=100.0,
    w=350.0,
    h=40.0,
  )
  // h=40：高满足文案底线；radius=24 超 高/2=20 → 只收敛圆角
  let _ = apply_operation(p, "update norms_fill fill_btn w=fill radius=24")
  match p.artboards.get("norms_fill") {
    None => assert_true(false)
    Some(ab) => {
      let layout = solve(ab.doc)
      let fixes = norm_fix_pass(ab.doc, layout)
      assert_eq(fixes.length(), 1)
      match ab.doc.nodes.get("fill_btn") {
        None => assert_true(false)
        Some(n) => {
          match n.width {
            Fill => ()
            _ => assert_true(false)
          }
          match n.height {
            Fixed(h) => assert_eq(h, 40.0)
            _ => assert_true(false)
          }
          assert_eq(n.style.corner_radius, 20.0)
        }
      }
    }
  }
}

///|
/// 回归（评审 R1）：高度-only 路径同样不得覆写未变化的 Fill 宽。
test "norms：高度-only 修复不把 Fill 宽降级为 Fixed" {
  let p = Project::new()
  let _ = p.create_artboard(name="norms_fill2", width=390.0, height=844.0)
  let _ = p.place_component(
    artboard="norms_fill2",
    component_id="button",
    instance_id="short_btn",
    variant="primary",
    x=20.0,
    y=100.0,
    w=200.0,
    h=24.0,
  )
  // 文案 2 字（宽足），h=24 < 34 → 只抬高度；Fill 宽保持
  let _ = apply_operation(p, "update norms_fill2 short_btn text=发送 w=fill")
  match p.artboards.get("norms_fill2") {
    None => assert_true(false)
    Some(ab) => {
      let layout = solve(ab.doc)
      let fixes = norm_fix_pass(ab.doc, layout)
      assert_eq(fixes.length(), 1)
      match ab.doc.nodes.get("short_btn") {
        None => assert_true(false)
        Some(n) => {
          match n.width {
            Fill => ()
            _ => assert_true(false)
          }
          match n.height {
            Fixed(h) => assert_eq(h, 34.0)
            _ => assert_true(false)
          }
        }
      }
    }
  }
}

///|
/// 回归（评审 R3）：chip/tag 有 component_norm 下发的独立高度档
/// （28~32 / 22~26），通用「字号+20」底线曾把档内合规件抬到 34——
/// list_components 刚下发的合规尺寸会被自己的 auto_fix 改坏。
test "norms：chip/tag 档内高度不误报（对齐 component_norm 档位）" {
  let p = Project::new()
  let _ = p.create_artboard(name="norms_band", width=390.0, height=844.0)
  let _ = p.place_component(
    artboard="norms_band",
    component_id="chip",
    instance_id="band_chip",
    x=20.0,
    y=100.0,
    w=120.0,
    h=28.0,
  )
  let _ = apply_operation(p, "update norms_band band_chip text=全部")
  let _ = p.place_component(
    artboard="norms_band",
    component_id="tag",
    instance_id="band_tag",
    x=20.0,
    y=150.0,
    w=100.0,
    h=24.0,
  )
  // radius=8 中和圆角维度（tag 自身 4~6 档与方正圆润 8 档的张力不在本轮范围）
  let _ = apply_operation(p, "update norms_band band_tag text=新 radius=8")
  match p.artboards.get("norms_band") {
    None => assert_true(false)
    Some(ab) => {
      let layout = solve(ab.doc)
      assert_eq(norm_issues(ab.doc, layout).length(), 0)
      assert_eq(norm_fix_pass(ab.doc, layout).length(), 0)
      // Norms v2 触控规则同判据：档内 chip/tag 不被 44×44 判违规、不触发修复
      assert_eq(norm_touch_issues(ab.doc, layout).length(), 0)
      assert_eq(norm_touch_fix_pass(ab.doc, layout).length(), 0)
      // auto_fix 后高度仍在档内（曾被 touch_fix_pass 静默抬到 44，
      // 推翻 list_components 刚下发的合规口径）
      let _ = p.auto_fix(artboard="norms_band")
      match p.artboards.get("norms_band") {
        None => assert_true(false)
        Some(ab2) => {
          let layout2 = solve(ab2.doc)
          match layout2.rect_of("band_chip") {
            None => assert_true(false)
            Some(r) =>
              assert_true(
                r.height <= 32.0,
                msg="chip 高度应留在 28~32 档内",
              )
          }
          match layout2.rect_of("band_tag") {
            None => assert_true(false)
            Some(r) =>
              assert_true(
                r.height <= 32.0,
                msg="tag 高度应留在 22~26 档内",
              )
          }
          assert_eq(norm_touch_issues(ab2.doc, layout2).length(), 0)
        }
      }
    }
  }
}

///|
/// 回归（评审 R5）：need_h 曾只用 font_size+20，双行文案按行数要高度。
test "norms：多行文案按行数要高度" {
  let p = Project::new()
  let _ = p.create_artboard(name="norms_multi", width=390.0, height=844.0)
  let _ = p.place_component(
    artboard="norms_multi",
    component_id="button",
    instance_id="multi_btn",
    variant="primary",
    x=20.0,
    y=100.0,
    w=300.0,
    h=36.0,
  )
  // op 层把 \n 还原为真实换行（split_cmd 保留原文，unescape_value 统一还原）
  let _ = apply_operation(
    p, "update norms_multi multi_btn text=确认提交\\n并返回",
  )
  match p.artboards.get("norms_multi") {
    None => assert_true(false)
    Some(ab) => {
      let layout = solve(ab.doc)
      let issues = norm_issues(ab.doc, layout)
      assert_eq(issues.length(), 1)
      // 2 行 × 14 × 1.5 = 42，+ 上下留白 20 → 62（36 高曾误判合规）
      assert_true(issues[0].contains("×62"))
      let _ = norm_fix_pass(ab.doc, layout)
      let layout2 = solve(ab.doc)
      match layout2.rect_of("multi_btn") {
        None => assert_true(false)
        Some(r) => assert_eq(r.height, 62.0)
      }
    }
  }
}

///|
/// 回归（评审 R2）：norm_issues 裸嵌 id/文案曾把反斜杠/引号原样带进
/// critique JSON——响应行 JSON.parse 失败，损坏直达传输信封。
test "norms：问题串与 critique JSON 对 id/文案转义" {
  let p = Project::new()
  let _ = p.create_artboard(name="norms_esc", width=390.0, height=844.0)
  let _ = p.place_component(
    artboard="norms_esc",
    component_id="button",
    instance_id="esc_btn",
    variant="primary",
    x=20.0,
    y=100.0,
    w=80.0,
    h=40.0,
  )
  // op 层 \\ → 单个反斜杠：文案 = C:\Users\note（\\n 不会变成换行）
  let _ = apply_operation(
    p, "update norms_esc esc_btn text=C:\\\\Users\\\\note",
  )
  match p.artboards.get("norms_esc") {
    None => assert_true(false)
    Some(ab) => {
      // 直改文档补引号（op 解析器会剥引号）：文案 = 他说"hi"C:\Users\note
      let _ = ab.doc.update_node("esc_btn", fn(n) {
        { ..n, text: "他说\"hi\"C:\\Users\\note", }
      })
      let layout = solve(ab.doc)
      let issues = norm_issues(ab.doc, layout)
      assert_eq(issues.length(), 1)
      // 问题串内引号必须是转义形状 \"（裸引号会破坏下游 JSON 拼接）
      assert_true(issues[0].contains("\\\""))
      match p.critique(artboard="norms_esc") {
        Ok(json) =>
          // 转义后形状：\" 与 \\
          assert_true(json.contains("他说\\\"hi\\\"C:\\\\Users\\\\note"))
        Err(_) => assert_true(false)
      }
      // 引擎自己的 JSON 消费端（extract_scores）也必须能吃下
      match p.critique_summary(artboard="norms_esc") {
        Ok(_) => ()
        Err(_) => assert_true(false)
      }
    }
  }
}

///|
/// 构造齐缝菜单列表（无分割线）：app_bar + n×56 list_item 齐缝堆叠 + tab_bar
fn norms_make_menu_project(row_count : Int32) -> Project {
  let p = Project::new()
  let _ = p.create_artboard(name="norms_menu", width=390.0, height=844.0)
  let _ = p.place_component(
    artboard="norms_menu",
    component_id="app_bar",
    instance_id="bar",
    y=0.0,
    h=44.0,
  )
  for i in 0..<row_count {
    let _ = p.place_component(
      artboard="norms_menu",
      component_id="list_item",
      instance_id="row_" + i.to_string(),
      y=44.0 + i.to_double() * 56.0,
      w=390.0,
      h=56.0,
    )
    let _ = apply_operation(
      p,
      "update norms_menu row_" +
      i.to_string() +
      " text=菜单项" +
      i.to_string(),
    )
  }
  let _ = p.place_component(
    artboard="norms_menu",
    component_id="tab_bar",
    instance_id="tabs",
    y=788.0,
    h=56.0,
  )
  p
}

///|
test "norms：齐缝列表无分割线被判偏差" {
  let p = norms_make_menu_project(4)
  match p.artboards.get("norms_menu") {
    None => assert_true(false)
    Some(ab) => {
      let issues = norm_issues(ab.doc, solve(ab.doc))
      let mut flagged = false
      for s in issues.iter() {
        if s.contains("行间无分割线") {
          flagged = true
        }
      }
      assert_true(flagged)
      // 建议里给出修复路径（divider / 分组 / auto_fix）
      let mut actionable = false
      for s in issues.iter() {
        if s.contains("1px divider") && s.contains("auto_fix") {
          actionable = true
        }
      }
      assert_true(actionable)
    }
  }
}

///|
test "norms：auto_fix 为列表行插入行底分割线" {
  let p = norms_make_menu_project(4)
  let before_debt = match p.artboards.get("norms_menu") {
    Some(ab) => validate(ab.doc).length()
    None => 0
  }
  match p.auto_fix(artboard="norms_menu") {
    Ok(json) => assert_true(json.contains("list_divider"))
    Err(_) => assert_true(false)
  }
  match p.artboards.get("norms_menu") {
    None => assert_true(false)
    Some(ab) => {
      // 前 3 行行底各有一条 divider 子节点；最后一行没有
      for i in 0..<3 {
        match ab.doc.nodes.get("row_" + i.to_string()) {
          None => assert_true(false)
          Some(row) => {
            let mut has = false
            for cid in row.children.iter() {
              match ab.doc.nodes.get(cid) {
                Some(c) => if c.component == "divider" { has = true }
                None => ()
              }
            }
            assert_true(has)
          }
        }
      }
      match ab.doc.nodes.get("row_3") {
        None => assert_true(false)
        Some(row) => {
          let mut has = false
          for cid in row.children.iter() {
            match ab.doc.nodes.get(cid) {
              Some(c) => if c.component == "divider" { has = true }
              None => ()
            }
          }
          assert_false(has)
        }
      }
      // 修复后不再判偏差
      let issues = norm_issues(ab.doc, solve(ab.doc))
      for s in issues.iter() {
        assert_false(s.contains("行间无分割线"))
      }
      // 不引入新视觉债
      assert_eq(validate(ab.doc).length(), before_debt)
    }
  }
}

///|
test "norms：已有分割线的列表不误报" {
  let p = norms_make_menu_project(4)
  // 每行行底放 divider 子节点（上一轮修复后的形态）
  for i in 0..<3 {
    let _ = p.place_component(
      artboard="norms_menu",
      component_id="divider",
      instance_id="row_" + i.to_string() + "_sep",
      parent_id="row_" + i.to_string(),
      x=16.0,
      y=55.0,
      w=358.0,
      h=1.0,
    )
  }
  match p.artboards.get("norms_menu") {
    None => assert_true(false)
    Some(ab) => {
      let issues = norm_issues(ab.doc, solve(ab.doc))
      for s in issues.iter() {
        assert_false(s.contains("行间无分割线"))
      }
    }
  }
}

///|
test "norms：两行列表不误报（run 下限 3）" {
  let p = norms_make_menu_project(2)
  match p.artboards.get("norms_menu") {
    None => assert_true(false)
    Some(ab) => {
      let issues = norm_issues(ab.doc, solve(ab.doc))
      for s in issues.iter() {
        assert_false(s.contains("行间无分割线"))
      }
    }
  }
}

///|
/// 撞色/横平竖直测试：复刻真实弱模型产出的事故形态
/// （用户 2026-10-10 文档：discover 黑底黑字 list_item、conversation 黑底黑字
/// 与白底白字 chat_bubble）。
fn norms_make_color_project() -> Project {
  let p = Project::new()
  let _ = p.create_artboard(name="norms_color", width=390.0, height=844.0)
  // 黑底黑字：fill #000000 + text #111111
  let _ = p.place_component(
    artboard="norms_color",
    component_id="list_item",
    instance_id="dark_row",
    y=72.0,
    w=390.0,
    h=56.0,
  )
  let _ = apply_operation(p, "update norms_color dark_row text=朋友圈")
  let _ = apply_operation(p, "update norms_color dark_row fill=#000000")
  let _ = apply_operation(p, "update norms_color dark_row text_color=#111111")
  // 白底白字
  let _ = p.place_component(
    artboard="norms_color",
    component_id="chat_bubble",
    instance_id="white_bubble",
    x=170.0,
    y=160.0,
    w=120.0,
    h=40.0,
  )
  let _ = apply_operation(
    p, "update norms_color white_bubble text=好啊几点",
  )
  let _ = apply_operation(p, "update norms_color white_bubble fill=#FFFFFF")
  let _ = apply_operation(
    p, "update norms_color white_bubble text_color=#FFFFFF",
  )
  // 斜置组件
  let _ = p.place_component(
    artboard="norms_color",
    component_id="button",
    instance_id="tilted_btn",
    x=20.0,
    y=300.0,
  )
  let _ = apply_operation(p, "update norms_color tilted_btn rotate=15")
  p
}

///|
test "norms：撞色检测（黑底黑字 / 白底白字）" {
  let p = norms_make_color_project()
  match p.artboards.get("norms_color") {
    None => assert_true(false)
    Some(ab) => {
      let issues = norm_issues(ab.doc, solve(ab.doc))
      let mut dark_hit = false
      let mut white_hit = false
      for s in issues.iter() {
        if s.contains("dark_row") && s.contains("撞色") {
          dark_hit = true
        }
        if s.contains("white_bubble") && s.contains("撞色") {
          white_hit = true
        }
      }
      assert_true(dark_hit)
      assert_true(white_hit)
    }
  }
}

///|
test "norms：撞色修复——文字色按背景亮度翻转" {
  let p = norms_make_color_project()
  let _ = p.auto_fix(artboard="norms_color")
  match p.artboards.get("norms_color") {
    None => assert_true(false)
    Some(ab) => {
      // 黑底 → 文字翻白
      match ab.doc.nodes.get("dark_row") {
        None => assert_true(false)
        Some(n) => assert_eq(n.style.text_color, "#FFFFFF")
      }
      // 白底 → 文字翻黑
      match ab.doc.nodes.get("white_bubble") {
        None => assert_true(false)
        Some(n) => assert_eq(n.style.text_color, "#1A1C1E")
      }
      // 修复后零偏差
      assert_eq(norm_issues(ab.doc, solve(ab.doc)).length(), 0)
      // 不引入新视觉债
      assert_eq(validate(ab.doc).length(), 0)
    }
  }
}

///|
test "norms：rotate 非 90° 倍数归零（横平竖直）" {
  let p = norms_make_color_project()
  match p.artboards.get("norms_color") {
    None => assert_true(false)
    Some(ab) => {
      let mut tilted = false
      for s in norm_issues(ab.doc, solve(ab.doc)).iter() {
        if s.contains("非直角倍数") {
          tilted = true
        }
      }
      assert_true(tilted)
    }
  }
  let _ = p.auto_fix(artboard="norms_color")
  match p.artboards.get("norms_color") {
    None => assert_true(false)
    Some(ab) =>
      match ab.doc.nodes.get("tilted_btn") {
        None => assert_true(false)
        Some(n) => assert_eq(n.style.rotate, 0.0)
      }
  }
}

///|
test "norms：品牌绿白字不误撞色（正常设计不受影响）" {
  let p = Project::new()
  let _ = p.create_artboard(name="norms_brand", width=390.0, height=844.0)
  let _ = p.place_component(
    artboard="norms_brand",
    component_id="button",
    instance_id="brand_btn",
    x=20.0,
    y=100.0,
  )
  let _ = apply_operation(p, "update norms_brand brand_btn text=登录")
  let _ = apply_operation(p, "update norms_brand brand_btn fill=#07C160")
  let _ = apply_operation(p, "update norms_brand brand_btn text_color=#FFFFFF")
  match p.artboards.get("norms_brand") {
    None => assert_true(false)
    Some(ab) => {
      let issues = norm_issues(ab.doc, solve(ab.doc))
      for s in issues.iter() {
        assert_false(s.contains("撞色"))
      }
    }
  }
}

///|
/// 返回交互测试：runtime 内置返回兜底 + 校验（返回交互是必须的）
fn norms_make_back_project() -> Project {
  let p = Project::new()
  let _ = p.create_artboard(name="home", width=390.0, height=844.0)
  let _ = p.create_artboard(name="detail", width=390.0, height=844.0)
  let _ = p.place_component(
    artboard="home",
    component_id="button",
    instance_id="btn_open",
    x=20.0,
    y=100.0,
  )
  let _ = apply_operation(p, "update home btn_open text=打开详情")
  let _ = apply_operation(p, "flow home detail btn_open")
  let _ = p.place_component(
    artboard="detail",
    component_id="button",
    instance_id="back_btn",
    x=20.0,
    y=72.0,
    w=88.0,
    h=44.0,
  )
  let _ = apply_operation(p, "update detail back_btn text=返回")
  p
}

///|
test "back：tap 返回类节点强制返回上一层（无 flow 兜底）" {
  let p = norms_make_back_project()
  let rt = match MoonVizRT::create(p, initial_artboard="home") {
    Ok(rt) => rt
    Err(e) => {
      println("rt err: " + e)
      assert_true(false)
      return
    }
  }
  // home 上点击打开按钮（btn_open 20,100 120×44 → 中心 80,122）→ 推入 detail
  let _ = rt.handle_event(TapEvent(80.0, 122.0))
  assert_eq(rt.current_artboard(), "detail")
  // detail 上点击返回按钮（back_btn 20,72 88×44 → 中心 64,94）——
  // 无 flow 接管，runtime 内置返回兜底弹栈回 home
  let _ = rt.handle_event(TapEvent(64.0, 94.0))
  assert_eq(rt.current_artboard(), "home")
}

///|
test "back：校验——无出口画板被判 / 有出边豁免" {
  let p = Project::new()
  let _ = p.create_artboard(name="entry", width=390.0, height=844.0)
  let _ = p.create_artboard(name="dead_end", width=390.0, height=844.0)
  // 入口给出边 flow（现实场景：首页至少有 tab/CTA 出口）
  let _ = p.place_component(
    artboard="entry",
    component_id="button",
    instance_id="btn_go",
    x=20.0,
    y=100.0,
  )
  let _ = apply_operation(p, "flow entry dead_end btn_go")
  // dead_end：无出边、无返回类节点 → 卡死，必须判
  let issues = p.norm_back_issues(artboard="dead_end")
  let mut flagged = false
  for s in issues.iter() {
    if s.contains("无任何返回/离开交互") {
      flagged = true
    }
  }
  assert_true(flagged)
  // 入口有出边 → 豁免
  assert_eq(p.norm_back_issues(artboard="entry").length(), 0)
}

///|
test "back：校验——出边 flow 豁免 / 返回类节点豁免" {
  // 出边 flow 豁免
  let p1 = norms_make_back_project()
  assert_eq(p1.norm_back_issues(artboard="detail").length(), 0)
  // 返回类节点豁免：无出边 flow 但有 back 按钮
  let p2 = Project::new()
  let _ = p2.create_artboard(name="entry2", width=390.0, height=844.0)
  let _ = p2.create_artboard(name="leaf", width=390.0, height=844.0)
  let _ = p2.place_component(
    artboard="leaf",
    component_id="button",
    instance_id="btn_back_leaf",
    x=20.0,
    y=72.0,
  )
  assert_eq(p2.norm_back_issues(artboard="leaf").length(), 0)
}

///|
test "norm_issues_v2：smoke——可调用且返回数组" {
  let doc = Document::new({ width: 400.0, height: 900.0, })
  let layout = solve(doc)
  let issues = norm_issues_v2(doc, layout)
  assert_true(issues.length() >= 0)
}

///|
test "norms v2: auto_fix enlarges sub-44 interactive targets (Fixed dims only)" {
  let p = Project::new()
  let _ = p.create_artboard(name="touch")
  let _ = p.place_component(
    artboard="touch",
    component_id="button",
    instance_id="tiny",
    x=20.0,
    y=20.0,
    w=40.0,
    h=30.0,
  )
  let _ = p.auto_fix(artboard="touch")
  match p.artboards.get("touch") {
    None => assert_true(false)
    Some(meta) => {
      let layout = solve(meta.doc)
      match layout.rect_of("tiny") {
        Some(r) => {
          assert_true(r.width >= 43.5)
          assert_true(r.height >= 43.5)
        }
        None => assert_true(false)
      }
    }
  }
}

///|
test "norms v2: chip/tag 档内件不被 44×44 触控规则判违规（分档后可清零）" {
  let p = Project::new()
  let _ = p.create_artboard(name="touch_band", width=390.0, height=844.0)
  // chip 库内默认尺寸 72×30（component_norm 档 28~32）
  let _ = p.place_component(
    artboard="touch_band",
    component_id="chip",
    instance_id="default_chip",
    x=20.0,
    y=100.0,
    w=72.0,
    h=30.0,
  )
  match p.artboards.get("touch_band") {
    None => assert_true(false)
    Some(ab) => {
      let layout = solve(ab.doc)
      assert_eq(norm_touch_issues(ab.doc, layout).length(), 0)
    }
  }
}

///|
/// 回归（评审 F39）：critique norms 建议按来源区分——v2 不可修项
/// （字号阶/密度/gap 网格）不再宣称「auto_fix 可一键修复」，给具体改法。
test "norms：critique 建议 v2 检测项给具体改法而非 auto_fix" {
  let p = Project::new()
  let _ = p.create_artboard(name="norms_grid", width=390.0, height=844.0)
  // 惰性 card 直改 layout：gap=5 非 4pt 网格 → 唯一的 norms 检测项
  let _ = p.place_component(
    artboard="norms_grid",
    component_id="card",
    instance_id="grid_card",
    x=20.0,
    y=20.0,
    w=200.0,
    h=120.0,
  )
  match p.artboards.get("norms_grid") {
    None => assert_true(false)
    Some(ab) => {
      let _ = ab.doc.update_node("grid_card", fn(n) {
        {
          ..n,
          layout: Some({
            dir: Vertical,
            gap: 5.0,
            justify: Start,
            padding: Padding::uniform(0.0),
          }),
        }
      })
      match p.critique(artboard="norms_grid") {
        Ok(json) => {
          assert_true(json.contains("not on 4pt grid"))
          // v2 检测项给具体改法，不再宣称 auto_fix 可修
          assert_true(json.contains("4 的倍数"))
          assert_false(json.contains("auto_fix 可一键修复"))
        }
        Err(_) => assert_true(false)
      }
    }
  }
  // 对照：v1 可修项仍给 auto_fix 指引（建议路径与执行手一致）
  let p2 = norms_make_dirty_project()
  match p2.critique(artboard="norms_test") {
    Ok(json) => assert_true(json.contains("auto_fix 可一键修复"))
    Err(_) => assert_true(false)
  }
}

///|
/// 返回交互链宿主契约（此前三条均无断言）①：back-like 节点随
/// list_interactions / interactions_json 导出（v1 "builtin":"back" /
/// v2 source:builtin + action.kind:back）——宿主热区直接消费，
/// 无 back-like 节点的画板不产出。
test "back：back-like 热区导出 builtin:back（宿主契约）" {
  let p = norms_make_back_project()
  match p.list_interactions(artboard="detail") {
    Ok(j) => {
      assert_true(j.contains("\"builtin\":\"back\""))
      assert_true(j.contains("back_btn"))
    }
    Err(_) => assert_true(false)
  }
  match p.interactions_json(artboard="detail") {
    Ok(j) =>
      assert_true(
        j.contains("\"source\":\"builtin\"") &&
        j.contains("\"trigger\":\"tap\"") &&
        j.contains("\"kind\":\"back\""),
      )
    Err(_) => assert_true(false)
  }
  // home 无返回类节点、无 ⚡ 标记 → 不产出 builtin 热区
  match p.interactions_json(artboard="home") {
    Ok(j) => assert_false(j.contains("\"builtin\":\"back\""))
    Err(_) => assert_true(false)
  }
}

///|
/// 返回交互链宿主契约 ②：has_word 词边界判别——backdrop/dashboard
/// 不误判（AGENTS.md 点名行为），词边界命中与文本判定正向成立。
test "back：词边界判别——backdrop/dashboard 不误判" {
  assert_false(is_back_like_node(Node::make("backdrop", Frame)))
  assert_false(is_back_like_node(Node::make("dashboard", Frame)))
  assert_false(is_back_like_node(Node::make("toolbar", Frame)))
  // 词边界正向：前缀/后缀/两侧分隔线均命中
  assert_true(is_back_like_node(Node::make("back_btn", Frame)))
  assert_true(is_back_like_node(Node::make("btn-back", Frame)))
  assert_true(is_back_like_node(Node::make("prev_page", Frame)))
  assert_true(is_back_like_node(Node::make("return", Frame)))
  // 文本判定：返回类文案命中，普通文案不命中
  assert_true(is_back_like_node({ ..Node::make("t1", Text), text: "返回", }))
  assert_true(is_back_like_node({ ..Node::make("t2", Text), text: "←", }))
  assert_false(is_back_like_node({ ..Node::make("t3", Text), text: "确认", }))
}

///|
test "norms：可读性硬标准——低对比正文/大字号豁免/不可见/纯黑底（issue #23）" {
  let p = Project::new()
  let _ = p.create_artboard(name="read", width=390.0, height=600.0)
  // 低对比正文：白底 #777777 ≈ 4.48 < 4.5（14px 正文）
  let _ = p.place_component(
    artboard="read",
    component_id="body_text",
    instance_id="low_text",
    x=20.0,
    y=40.0,
  )
  let _ = apply_operation(p, "update read low_text text=低对比正文")
  let _ = apply_operation(p, "update read low_text text_color=#777777")
  // 同样式大字号：>=24px 走 3.0 阈值，不报
  let _ = p.place_component(
    artboard="read",
    component_id="heading",
    instance_id="big_text",
    x=20.0,
    y=100.0,
  )
  let _ = apply_operation(p, "update read big_text text=大标题")
  let _ = apply_operation(p, "update read big_text text_color=#777777")
  let _ = apply_operation(p, "update read big_text font_size=28")
  // 不可见叶子：白填白底、无描边无文本
  let _ = p.place_component(
    artboard="read",
    component_id="rect",
    instance_id="ghost_rect",
    x=20.0,
    y=200.0,
    w=100.0,
    h=40.0,
  )
  let _ = apply_operation(p, "update read ghost_rect fill=#FFFFFF")
  // 纯黑底容器（frame 类）
  let _ = p.place_component(
    artboard="read",
    component_id="card",
    instance_id="dark_card",
    x=20.0,
    y=260.0,
    w=200.0,
    h=100.0,
  )
  let _ = apply_operation(p, "update read dark_card fill=#000000")
  match p.artboards.get("read") {
    None => assert_true(false)
    Some(ab) => {
      let issues = norm_readability_issues(ab.doc, solve(ab.doc))
      let mut joined = ""
      for s in issues.iter() {
        joined = joined + s + "\n"
      }
      assert_true(
        joined.contains("low_text"),
        msg="低对比正文必须被报：\{joined}",
      )
      assert_true(
        !joined.contains("big_text"),
        msg="大字号 >=24px 走 3.0 阈值不应报：\{joined}",
      )
      assert_true(
        joined.contains("ghost_rect"),
        msg="不可见组件必须被报：\{joined}",
      )
      assert_true(
        joined.contains("dark_card"),
        msg="纯黑背景必须被报：\{joined}",
      )
    }
  }
}

///|
test "norms：选中态可辨识与选中色禁令（issue #23）" {
  let p = Project::new()
  let _ = p.create_artboard(name="sel", width=390.0, height=300.0)
  let _ = p.place_component(
    artboard="sel",
    component_id="chip",
    instance_id="chip_a",
    x=20.0,
    y=40.0,
  )
  // 选中态无任何视觉字段 → 不可辨识
  let states : Map[String, NodePatch] = Map([])
  states.set("default", NodePatch::empty())
  states.set("selected", NodePatch::empty())
  p.node_states.set(state_key("sel", "chip_a"), { node_id: "chip_a", states, current: "default", })
  let issues = p.norm_selected_state_issues(artboard="sel")
  let mut joined = ""
  for s in issues.iter() {
    joined = joined + s + "\n"
  }
  assert_true(
    joined.contains("无差异"),
    msg="空选中态必须被报：\{joined}",
  )
  // 有视觉差异 → 不再报「无差异」
  let states2 : Map[String, NodePatch] = Map([])
  states2.set("default", NodePatch::empty())
  states2.set("selected", { ..NodePatch::empty(), fill: Some("#4B6BFB"), })
  p.node_states.set(state_key("sel", "chip_a"), {
    node_id: "chip_a",
    states: states2,
    current: "default",
  })
  let issues2 = p.norm_selected_state_issues(artboard="sel")
  let mut joined2 = ""
  for s in issues2.iter() {
    joined2 = joined2 + s + "\n"
  }
  assert_true(
    !joined2.contains("无差异"),
    msg="有视觉差异不应报无差异：\{joined2}",
  )
  assert_true(
    !joined2.contains("纯黑"),
    msg="品牌色选中不应报纯黑：\{joined2}",
  )
  // 纯黑选中色 → 报
  let states3 : Map[String, NodePatch] = Map([])
  states3.set("default", NodePatch::empty())
  states3.set("selected", { ..NodePatch::empty(), fill: Some("#111111"), })
  p.node_states.set(state_key("sel", "chip_a"), {
    node_id: "chip_a",
    states: states3,
    current: "default",
  })
  let issues3 = p.norm_selected_state_issues(artboard="sel")
  let mut joined3 = ""
  for s in issues3.iter() {
    joined3 = joined3 + s + "\n"
  }
  assert_true(
    joined3.contains("纯黑"),
    msg="纯黑选中色必须被报：\{joined3}",
  )
}

///|
/// R5：矢量诊断独立于 norm_issues（8 条上限、文本串）；rule/severity 固定，
/// 空集合 envelope 为 []。
test "R5: vector_issues 规则/严重度独立于 norm_issues" {
  let p = Project::new()
  let ab = p.create_artboard(name="vec", width=200.0, height=200.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let bad = {
        ..Node::make("v_bad", Rect),
        width: Fixed(80.0),
        height: Fixed(40.0),
        style: { ..NodeStyle::default(), path: "M 0 0 L" },
      }
      let _ = a.doc.insert_node(bad, "root")
      let deg = {
        ..Node::make("v_deg", Rect),
        width: Fixed(80.0),
        height: Fixed(40.0),
        style: { ..NodeStyle::default(), path: "M 0 0 Z" },
      }
      let _ = a.doc.insert_node(deg, "root")
      let out = {
        ..Node::make("v_out", Rect),
        width: Fixed(60.0),
        height: Fixed(40.0),
        style: {
          ..NodeStyle::default(),
          path: "M -20 0 L 100 0 L 100 50 Z",
        },
      }
      let _ = a.doc.insert_node(out, "root")
      let comp = {
        ..Node::make("v_comp", Rect),
        width: Fixed(120.0),
        height: Fixed(120.0),
        style: {
          ..NodeStyle::default(),
          path: "M 0 0 L 100 0 L 100 100 L 0 100 Z M 20 20 L 80 20 L 80 80 L 20 80 Z",
        },
      }
      let _ = a.doc.insert_node(comp, "root")
      let hug = {
        ..Node::make("v_hug", Rect),
        width: Hug,
        height: Fixed(40.0),
        style: {
          ..NodeStyle::default(),
          path: "M 0 0 L 40 0 L 40 40 Z",
        },
      }
      let _ = a.doc.insert_node(hug, "root")
    }
    None => assert_true(false)
  }
  let doc = p.artboards.get(ab).unwrap().doc
  let layout = solve(doc)
  let issues = vector_issues(doc, layout)
  let rules : Map[String, String] = {}
  for it in issues.iter() {
    rules.set(it.rule, it.severity)
  }
  assert_eq(rules.get("vector_path_invalid"), Some("error"))
  assert_eq(rules.get("vector_path_degenerate"), Some("debt"))
  assert_eq(rules.get("vector_path_out_of_frame"), Some("warning"))
  assert_eq(rules.get("vector_path_compound_same_winding"), Some("info"))
  assert_eq(rules.get("vector_path_size_unsupported"), Some("debt"))
  // path 不并入 norm_issues
  for s in norm_issues(doc, layout).iter() {
    assert_false(s.contains("vector_path"), msg=s)
  }
  let json = vector_issues_json(doc, layout)
  assert_true(json.contains("\"rule\":\"vector_path_invalid\""), msg=json)
  assert_true(json.contains("\"severity\":\"warning\""), msg=json)
  // 空集合 envelope 合法：[] 而不是裸 join
  let empty = Project::new()
  let eid = empty.create_artboard(name="empty")
  match empty.artboards.get(eid) {
    Some(a) => {
      let el = solve(a.doc)
      assert_eq(vector_issues_json(a.doc, el), "[]")
    }
    None => assert_true(false)
  }
}

///|
/// R5：vector_issues 不受 norm_issues 8 条上限约束（独立数组/JSON）。
test "R5: vector_issues 不截断到 8 条" {
  let p = Project::new()
  let ab = p.create_artboard(name="vec8", width=200.0, height=400.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let mut i = 0
      while i < 10 {
        let id = "v8_" + i.to_string()
        let n = {
          ..Node::make(id, Rect),
          width: Fixed(20.0),
          height: Fixed(20.0),
          y: Fixed(i.to_double() * 24.0),
          style: { ..NodeStyle::default(), path: "M 0 0 L" },
        }
        let _ = a.doc.insert_node(n, "root")
        i = i + 1
      }
    }
    None => assert_true(false)
  }
  let doc = p.artboards.get(ab).unwrap().doc
  let layout = solve(doc)
  assert_eq(vector_issues(doc, layout).length(), 10)
  let json = vector_issues_json(doc, layout)
  assert_eq(count_needle(json, "vector_path_invalid"), 10)
}


///|
/// R6：零尺寸 legacy path 由 vector_issues 报 out_of_frame。
test "R6: 零尺寸 legacy path 由 vector_issues 报 out_of_frame" {
  let p = Project::new()
  let ab = p.create_artboard(name="r6zero", width=200.0, height=200.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let z = {
        ..Node::make("zp", Rect),
        width: Fixed(0.0),
        height: Fixed(0.0),
        style: { ..NodeStyle::default(), path: "M 0 0 L 10 0" },
      }
      let _ = a.doc.insert_node(z, "root")
    }
    None => assert_true(false)
  }
  let doc = p.artboards.get(ab).unwrap().doc
  let layout = solve(doc)
  let issues = vector_issues(doc, layout)
  let mut found = false
  for it in issues.iter() {
    if it.rule == "vector_path_out_of_frame" && it.node_id == "zp" {
      found = true
    }
  }
  assert_true(found, msg=vector_issues_json(doc, layout))
}

///|
/// R1：Document::path_debts 逐节点返回错误码且合法路径为空。
test "R1: Document::path_debts 逐节点返回错误码且合法路径为空" {
  let p = Project::new()
  let ab = p.create_artboard(name="r1debt", width=200.0, height=200.0)
  match p.artboards.get(ab) {
    Some(a) => {
      let bad = {
        ..Node::make("bad", Rect),
        width: Fixed(100.0),
        height: Fixed(50.0),
        style: { ..NodeStyle::default(), path: "M 0 0 L" },
      }
      let _ = a.doc.insert_node(bad, "root")
      let deg = {
        ..Node::make("deg", Rect),
        width: Fixed(100.0),
        height: Fixed(50.0),
        style: { ..NodeStyle::default(), path: "M 0 0 Z" },
      }
      let _ = a.doc.insert_node(deg, "root")
      let ok = {
        ..Node::make("ok", Rect),
        width: Fixed(100.0),
        height: Fixed(50.0),
        style: { ..NodeStyle::default(), path: "M 0 0 L 100 0 L 100 50 Z" },
      }
      let _ = a.doc.insert_node(ok, "root")
      let none = {
        ..Node::make("nn", Rect),
        width: Fixed(100.0),
        height: Fixed(50.0),
        style: { ..NodeStyle::default(), path: "none" },
      }
      let _ = a.doc.insert_node(none, "root")
      let empty = {
        ..Node::make("em", Rect),
        width: Fixed(100.0),
        height: Fixed(50.0),
        style: { ..NodeStyle::default(), path: "" },
      }
      let _ = a.doc.insert_node(empty, "root")
    }
    None => assert_true(false)
  }
  let doc = p.artboards.get(ab).unwrap().doc
  let debts = doc.path_debts()
  assert_eq(debts.length(), 2)
  let mut bad_err = ""
  let mut deg_err = ""
  for d in debts.iter() {
    if d.node_id == "bad" {
      bad_err = d.error
    }
    if d.node_id == "deg" {
      deg_err = d.error
    }
  }
  assert_true(bad_err.has_prefix("path_invalid:"), msg=bad_err)
  assert_eq(deg_err, "path_degenerate:no_drawable_segment")
  // 空文档返回 []
  let empty_doc = Document::new({ width: 100.0, height: 100.0, })
  assert_eq(empty_doc.path_debts().length(), 0)
  // 数值越界（1e300 → path_numeric_range）与内存残留非 Rect path 的防御性债务
  let p2 = Project::new()
  let ab2 = p2.create_artboard(name="r1debt2", width=200.0, height=200.0)
  match p2.artboards.get(ab2) {
    Some(a) => {
      let range = {
        ..Node::make("rng", Rect),
        width: Fixed(100.0),
        height: Fixed(50.0),
        style: { ..NodeStyle::default(), path: "M 1e300 0 L 10 10" },
      }
      let _ = a.doc.insert_node(range, "root")
      let nr = {
        ..Node::make("nt", Text),
        width: Fixed(100.0),
        height: Fixed(50.0),
        style: { ..NodeStyle::default(), path: "M 0 0 L 10 0" },
      }
      let _ = a.doc.insert_node(nr, "root")
    }
    None => assert_true(false)
  }
  let d2 = p2.artboards.get(ab2).unwrap().doc
  let debts2 = d2.path_debts()
  assert_eq(debts2.length(), 2)
  let mut rng_err = ""
  let mut nr_err = ""
  for d in debts2.iter() {
    if d.node_id == "rng" {
      rng_err = d.error
    }
    if d.node_id == "nt" {
      nr_err = d.error
    }
  }
  assert_true(rng_err.has_prefix("path_numeric_range:"), msg=rng_err)
  assert_eq(nr_err, "path_requires_rect:text")
  // 经 JSON 往返后非 Rect path 被丢弃，债务归零
  let back = Document::from_json(d2.to_json()).unwrap()
  assert_eq(back.get("nt").unwrap().style.path, "")
  assert_eq(back.path_debts().length(), 1)
}

///|
/// R6：`vector_path_paint_invalid` 正例——path 节点可见 paint 含非有限值
/// （宽松载入的 JSON/宿主直接构造可携带；文本 DSL 写面会拒绝并被 canon 化）。
test "R6: vector_path_paint_invalid 正例（非有限 angle）" {
  let p = Project::new()
  let ab = p.create_artboard(name="r6paint", width=200.0, height=200.0)
  let huge = "1" + "0".repeat(400)
  let fill = "linear:#FFFFFF:#000000@" + huge
  match p.artboards.get(ab) {
    Some(a) => {
      let n = {
        ..Node::make("badpaint", Rect),
        width: Fixed(100.0),
        height: Fixed(50.0),
        style: { ..NodeStyle::default(), fill, path: "M 0 0 L 100 0 L 100 50 Z" },
      }
      let _ = a.doc.insert_node(n, "root")
      // 非 path 节点同 fill 不报 vector_path_paint_invalid
      let plain = {
        ..Node::make("plainpaint", Rect),
        width: Fixed(20.0),
        height: Fixed(20.0),
        style: { ..NodeStyle::default(), fill },
      }
      let _ = a.doc.insert_node(plain, "root")
    }
    None => assert_true(false)
  }
  let doc = p.artboards.get(ab).unwrap().doc
  let layout = solve(doc)
  let issues = vector_issues(doc, layout)
  let mut bad_found = false
  let mut plain_flagged = false
  for it in issues.iter() {
    if it.rule == "vector_path_paint_invalid" && it.node_id == "badpaint" {
      bad_found = true
    }
    if it.node_id == "plainpaint" {
      plain_flagged = true
    }
  }
  assert_true(bad_found, msg=vector_issues_json(doc, layout))
  assert_false(plain_flagged, msg="非 path 节点不应报 vector_path_paint_invalid")
}
