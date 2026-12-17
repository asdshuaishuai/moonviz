///|
/// MoonViz CLI：Agent 命令行接口。
///
/// 用法（stdin 逐行命令，输出 JSON）：
/// ```bash
/// echo "list-templates" | moon run --target native cli
/// echo "create login" | moon run --target native cli
/// echo "place login button submit primary 24 400" | moon run --target native cli
/// echo "lint login" | moon run --target native cli
/// ```
///
/// Agent（或 shell 脚本）可以管道组合多个命令。
extern "c" fn getchar() -> Int32 = "getchar"

///|
fn read_line() -> String {
  let bytes : Array[Int32] = []
  let mut on = true
  while on {
    let c = getchar()
    if c == 10 {
      on = false
    } else if c == -1 {
      // stdin EOF：直接返回退出哨兵，避免主循环对空行无限自旋。
      if bytes.length() == 0 {
        return ":exit"
      }
      on = false
    } else if c == 13 {
      // 跳过 \r
    } else {
      bytes.push(c)
    }
  }
  utf8_from_bytes(bytes)
}

///|
/// stdin 是 UTF-8 字节流：逐字节收集后解码（getchar 逐字节返回，
/// 直接用 Int::to_char 会按 Latin-1 拼坏非 ASCII 文本）
fn utf8_from_bytes(bytes : Array[Int32]) -> String {
  let sb = StringBuilder()
  let mut i = 0
  let n = bytes.length()
  while i < n {
    let b0 = bytes[i]
    if b0 < 0x80 {
      sb.write_char(Int32::to_char(b0).unwrap_or('?'))
      i = i + 1
    } else if b0 < 0xE0 && i + 1 < n {
      let cp = ((b0 - 0xC0) << 6) + (bytes[i + 1] - 0x80)
      sb.write_char(Int32::to_char(cp).unwrap_or('?'))
      i = i + 2
    } else if b0 < 0xF0 && i + 2 < n {
      let cp = ((b0 - 0xE0) << 12) +
        ((bytes[i + 1] - 0x80) << 6) +
        (bytes[i + 2] - 0x80)
      sb.write_char(Int32::to_char(cp).unwrap_or('?'))
      i = i + 3
    } else if i + 3 < n {
      let cp = ((b0 - 0xF0) << 18) +
        ((bytes[i + 1] - 0x80) << 12) +
        ((bytes[i + 2] - 0x80) << 6) +
        (bytes[i + 3] - 0x80)
      sb.write_char(Int32::to_char(cp).unwrap_or('?'))
      i = i + 4
    } else {
      i = i + 1
    }
  }
  sb.to_string()
}

///|
/// 设计版本历史（会话级）：init 时绑定目标画板，undo/redo/checkout 一律
/// 落回该画板——此前用 keys().next() 取第一个画板，多画板项目会静默写错。
// 按板历史注册表（issue #21）：apply 不会使注册失效；init 幂等不重基线，
// 「重开 + init-all」宿主模式可跨 apply 累积多级撤销。
let g_histories : @ref.Ref[Map[String, @core.DesignHistory]] = @ref.Ref(
  Map([]),
)

///|
let g_history_board : @ref.Ref[String] = @ref.Ref("")

///|
/// history 子命令族（CLI 侧薄分发；状态在 g_history）。
fn cli_history(p : @core.Project, parts : Array[String]) -> String {
  let sub = if parts.length() >= 2 { parts[1] } else { "" }
  // 从属不变式（issue #21 审查补充）：注册表 ⊆ 现存画板
  for k in g_histories.val.keys() {
    if !p.artboards.contains(k) {
      let _ = g_histories.val.remove(k)
    }
  }
  match sub {
    "init" =>
      if parts.length() < 3 {
        cli_err("usage: history init <artboard>")
      } else {
        match p.artboards.get(parts[2]) {
          None => cli_err("unknown_artboard: " + parts[2])
          Some(ab) => {
            // 幂等（issue #21）：已注册板 init 不重基线，保留已累积历史栈
            let kept = g_histories.val.contains(parts[2])
            if !kept {
              g_histories.val.set(
                parts[2],
                @core.DesignHistory::new(ab.doc.clone()),
              )
            }
            g_history_board.val = parts[2]
            "{\"ok\":true,\"op\":\"history-init\",\"artboard\":\"\{parts[2]}\",\"kept\":\{kept}}"
          }
        }
      }
    "commit" => {
      if parts.length() < 3 {
        return cli_err("usage: history commit <msg> [artboard]")
      }
      let msg = parts[2]
      let target = if parts.length() >= 4 {
        parts[3]
      } else {
        g_history_board.val
      }
      match g_histories.val.get(target) {
        None => cli_err("history_not_initialized: 先 history init <artboard>")
        Some(h) =>
          match p.artboards.get(target) {
            None => cli_err("unknown_artboard: " + target)
            Some(ab) => {
              let _ = h.commit("cli", msg, [], ab.doc.clone())
              "{\"ok\":true,\"op\":\"history-commit\",\"rev\":\{h.rev()},\"msg\":\"\{@core.json_escape(msg)}\"}"
            }
          }
      }
    }
    "log" =>
      match g_histories.val.get(g_history_board.val) {
        None => cli_err("history_not_initialized")
        Some(h) =>
          "{\"ok\":true,\"op\":\"history-log\",\"rev\":\{h.rev()},\"log\":\"\{@core.json_escape(h.log())}\"}"
      }
    "undo" | "redo" | "checkout" =>
      match g_histories.val.get(g_history_board.val) {
        None => cli_err("history_not_initialized")
        Some(h) => {
          let want_rev = if sub == "checkout" && parts.length() >= 3 {
            parse_rev(parts[2])
          } else {
            None
          }
          let doc = if sub == "undo" {
            h.undo()
          } else if sub == "redo" {
            h.redo()
          } else {
            match want_rev {
              Some(v) => h.checkout(v)
              None => return cli_err("usage: history checkout <rev>")
            }
          }
          match doc {
            Err(e) => cli_err(e)
            Ok(d) => {
              let target = g_history_board.val
              match p.set_artboard_doc(artboard=target, d) {
                Err(e) => cli_err(e)
                Ok(_) => {
                  let shown = match want_rev {
                    Some(v) => v
                    None => h.rev()
                  }
                  "{\"ok\":true,\"op\":\"history-\{sub}\",\"rev\":\{shown},\"artboard\":\"\{target}\"}"
                }
              }
            }
          }
        }
      }
    "diff" =>
      if parts.length() < 4 {
        cli_err("usage: history diff <revA> <revB>")
      } else {
        match g_histories.val.get(g_history_board.val) {
          None => cli_err("history_not_initialized")
          Some(h) =>
            match (parse_rev(parts[2]), parse_rev(parts[3])) {
              (Some(a), Some(b)) =>
                match h.diff(a, b) {
                  Err(e) => cli_err(e)
                  Ok(json) =>
                    "{\"ok\":true,\"op\":\"history-diff\",\"diff\":\{json}}"
                }
              _ => cli_err("bad_revision")
            }
        }
      }
    _ => cli_err("usage: history init|commit|log|undo|redo|checkout|diff ...")
  }
}

///|
fn parse_rev(text : String) -> Int32? {
  let t = text.trim().to_owned()
  if t.length() == 0 {
    return None
  }
  let mut v = 0
  let mut i = 0
  while i < t.length() {
    let c = t[i:i + 1].to_owned()
    let d = "0123456789".find(c)
    match d {
      None => return None
      Some(x) => v = v * 10 + x
    }
    i = i + 1
  }
  Some(v)
}

///|
fn main {
  let p = @core.Project::new()
  let mut running = true
  println("{\"moonviz\":\"cli\",\"version\":\"\{@core.ENGINE_VERSION}\"}")
  while running {
    let line = read_line()
    // read_line 在 stdin EOF 时返回 ":exit" 哨兵；用户命令 "exit"/"quit"
    // 则由 cli_exec 返回同一哨兵。两条退出路径都必须在这里终止主循环。
    if line == ":exit" {
      running = false
    } else {
      let output = cli_exec(p, line)
      if output == ":exit" {
        running = false
      } else {
        println(output)
      }
    }
  }
}

///|
/// 将一行 Base64 传输载荷严格还原为 UTF-8 MBT 源码。
///
/// CLI 是换行分帧协议，完整 `.mbt.md` 必须经 Base64 传输；这只是传输编码，
/// 不是 DDP 格式，也不是另一份事实源。
fn decode_mbt_b64(payload : String) -> Result[String, String] {
  let bytes = @base64.decode(payload) catch {
    _ => return Err("mbt_transport_invalid_base64")
  }
  let text = @utf8.decode(bytes) catch {
    _ => return Err("mbt_transport_invalid_utf8")
  }
  Ok(text)
}

///|
fn encode_mbt_b64(text : String) -> String {
  @base64.encode(@utf8.encode(text))
}

///|
/// 判断操作是否为引擎修复（还债）操作。
fn mbt_op_is_fix(operation : String) -> Bool {
  mbt_has_cmd_prefix(operation, "fix")
}

///|
/// fix 的还债语义需要前缀匹配："fix"、"fix <artboard>"。
fn mbt_has_cmd_prefix(operation : String, prefix : String) -> Bool {
  let op = mbt_trim_ws(operation)
  if op == prefix {
    return true
  }
  let head = prefix + " "
  op.length() > head.length() &&
  op[0:head.length()].to_owned() == head
}

///|
/// 去除首尾空白（CLI 操作行可能带换行）。
fn mbt_trim_ws(s : String) -> String {
  let ws = [" ", "\t", "\n", "\r"]
  let mut start = 0
  let mut ended = s.length()
  let mut trimming = true
  while trimming && start < ended {
    let c = s[start:start + 1].to_owned()
    if ws.contains(c) {
      start = start + 1
    } else {
      trimming = false
    }
  }
  let mut trimming2 = true
  while trimming2 && ended > start {
    let c = s[ended - 1:ended].to_owned()
    if ws.contains(c) {
      ended = ended - 1
    } else {
      trimming2 = false
    }
  }
  s[start:ended].to_owned()
}

///|
/// 全项目谓词违规总数（跨画板求和）。
fn project_total_violations(project : @core.Project) -> Int32 {
  let mut total = 0
  for id in project.artboards.keys() {
    match project.artboards.get(id) {
      Some(artboard) => total = total + @core.validate(artboard.doc).length()
      None => ()
    }
  }
  total
}

///|
/// 执行一条 CLI 命令，返回 JSON 结果
pub fn cli_exec(p : @core.Project, line : String) -> String {
  let parts = split_cmd(line)
  if parts.length() == 0 {
    return ""
  }
  match parts[0] {
    "help" => cli_help()
    "list-templates" => @core.list_templates_json()
    "component-compile-b64" => cmd_component_compile(p, parts)
    "component-describe" => cmd_component_describe(p, parts)
    "component-delete" => cmd_component_delete(p, parts)
    "component-export" => cmd_component_export(p, parts)
    "component-import" => cmd_component_import(p, parts)
    "library-snapshot" => cmd_library_snapshot(p)
    "library-restore-b64" => cmd_library_restore(p, parts)
    "list-components" => {
      // 合并视图：内置 + 用户自定义（同权，source 标注来源）
      let builtin = @core.list_components_json(p.components)
      let user_items : Array[String] = []
      for id in p.user_components.keys() {
        match p.user_components.get(id) {
          Some(def) => {
            let vs : Array[String] = []
            for v in def.variants.keys() {
              vs.push("\"\{@core.json_escape(v)}\"")
            }
            user_items.push(
              "{\"id\":\"\{@core.json_escape(id)}\",\"kind\":\"user-component\",\"category\":\"\{@core.json_escape(def.category)}\",\"variants\":[\{join_arr(vs)}],\"source\":\"user\",\"description\":\"\{@core.json_escape(def.description)}\"}",
            )
          }
          None => ()
        }
      }
      if user_items.length() == 0 {
        builtin
      } else {
        // builtin 是 [ ... ]：剥掉首尾括号拼接
        let inner = builtin[1:builtin.length() - 1].to_owned()
        let sep = if inner == "" { "" } else { "," }
        "[\{inner}\{sep}\{join_arr(user_items)}]"
      }
    }
    "list-tools" => @core.list_tools_json()
    "list-ops" => @core.list_ops_json()
    // 交互词表 manifest（CI 产出 moonviz-interactions.json 的单一来源）
    "interaction-manifest" => @core.interaction_manifest_json()
    "list-tokens" => p.tokens.to_json()
    "list-themes" => {
      let themes = @core.builtin_themes()
      let items : Array[String] = []
      for t in themes.iter() {
        items.push("\"" + t.name + "\"")
      }
      let j = join_arr(items)
      "[\{j}]"
    }
    "render-mbt-b64" =>
      if parts.length() < 2 {
        cli_err("usage: render-mbt-b64 <utf8_base64_mbt>")
      } else {
        match decode_mbt_b64(parts[1]) {
          Err(error) => cli_err(error)
          Ok(text) =>
            match @decl.load_mbt_project(text) {
              Err(error) => cli_err(error)
              Ok(model) => model.render_json()
            }
        }
      }
    "validate-mbt-b64" =>
      if parts.length() < 2 {
        cli_err("usage: validate-mbt-b64 <utf8_base64_mbt>")
      } else {
        match decode_mbt_b64(parts[1]) {
          Err(error) => cli_err(error)
          Ok(text) =>
            match @decl.load_mbt_project(text) {
              Err(error) => cli_err(error)
              Ok(model) => {
                let entry = @core.json_escape(model.entry)
                let block_kinds = model.document.block_kind_counts()
                "{\"ok\":true,\"entry\":\"\{entry}\",\"revision\":\{model.project.revision},\"blockKinds\":\{block_kinds}}"
              }
            }
        }
      }
    "canonical-mbt-b64" =>
      if parts.length() < 2 {
        cli_err("usage: canonical-mbt-b64 <utf8_base64_mbt>")
      } else {
        match decode_mbt_b64(parts[1]) {
          Err(error) => cli_err(error)
          Ok(text) =>
            match @decl.load_mbt_project(text) {
              Err(error) => cli_err(error)
              Ok(model) => {
                let canonical_b64 = encode_mbt_b64(model.to_mbt())
                "{\"ok\":true,\"mbt_b64\":\"\{canonical_b64}\"}"
              }
            }
        }
      }
    "sketch-import-b64" => {
      if parts.length() < 2 {
        cli_err("usage: sketch-import-b64 <base64(.sketch)>")
      } else {
        let bytes = @base64.decode(parts[1]) catch {
          _ => return cli_err("sketch_transport_invalid_base64")
        }
        match @core.sketch_import(bytes) {
          Err(e) => cli_err(e)
          Ok(result) => {
            p.replace_with(result.project)
            let summary = @core.sketch_import_summary_json(result)
            "{\"revision\":" +
            p.revision.to_string() +
            "," +
            summary[1:].to_owned()
          }
        }
      }
    }
    "sketch-inspect-b64" => {
      if parts.length() < 2 {
        cli_err("usage: sketch-inspect-b64 <base64(.sketch)>")
      } else {
        let bytes = @base64.decode(parts[1]) catch {
          _ => return cli_err("sketch_transport_invalid_base64")
        }
        match @core.sketch_import(bytes) {
          Err(e) => cli_err(e)
          Ok(result) => @core.sketch_import_summary_json(result)
        }
      }
    }
    "sketch-export-b64" => {
      let entry = if parts.length() >= 2 { parts[1] } else { "" }
      let exported = if entry == "" {
        @core.sketch_export(p)
      } else {
        @core.sketch_export(p, entry_board=entry)
      }
      match exported {
        Err(e) => cli_err(e)
        Ok(result) => {
          let summary = @core.sketch_export_summary_json(result)
          "{\"b64\":\"" +
          @base64.encode(result.bytes.exact_view()) +
          "\"," +
          summary[1:].to_owned()
        }
      }
    }
    "sketch-patch-b64" => {
      if parts.length() < 2 {
        cli_err("usage: sketch-patch-b64 <base64(original .sketch)> [entry_board]")
      } else {
        let bytes = @base64.decode(parts[1]) catch {
          _ => return cli_err("sketch_transport_invalid_base64")
        }
        let entry = if parts.length() >= 3 { parts[2] } else { "" }
        let patched = if entry == "" {
          @core.sketch_patch_export(bytes, p)
        } else {
          @core.sketch_patch_export(bytes, p, entry_board=entry)
        }
        match patched {
          Err(e) => cli_err(e)
          Ok(result) => {
            let summary = @core.sketch_patch_summary_json(result)
            "{\"b64\":\"" +
            @base64.encode(result.bytes.exact_view()) +
            "\"," +
            summary[1:].to_owned()
          }
        }
      }
    }
    "load-mbt-b64" =>
      if parts.length() < 2 {
        cli_err("usage: load-mbt-b64 <utf8_base64_mbt>")
      } else {
        match decode_mbt_b64(parts[1]) {
          Err(error) => cli_err(error)
          Ok(text) =>
            match @decl.load_mbt_project(text) {
              Err(error) => cli_err(error)
              Ok(model) => {
                let entry = @core.json_escape(model.entry)
                p.replace_with(model.project)
                "{\"ok\":true,\"entry\":\"\{entry}\",\"revision\":\{p.revision}}"
              }
            }
        }
      }
    "export-mbt-human" =>
      match @decl.project_to_mbt(p) {
        Err(error) => cli_err(error)
        Ok(model) =>
          match model.commit_and_render(@core.HumanGate) {
            Err(error) => cli_err(error)
            Ok(rendered) => rendered
          }
      }
    "export-mbt-agent" =>
      match @decl.project_to_mbt(p) {
        Err(error) => cli_err(error)
        Ok(model) =>
          match model.commit_and_render(@core.AgentGate) {
            Err(error) => cli_err(error)
            Ok(rendered) => rendered
          }
      }
    "apply-agent-mbt-b64" =>
      if parts.length() < 2 {
        cli_err("usage: apply-agent-mbt-b64 <utf8_base64_mbt>")
      } else {
        match decode_mbt_b64(parts[1]) {
          Err(error) => cli_err(error)
          Ok(text) =>
            match @decl.load_mbt_project(text) {
              Err(error) => cli_err(error)
              Ok(model) =>
                match model.commit_and_render(@core.AgentGate) {
                  Err(error) => cli_err(error)
                  Ok(rendered) => rendered
                }
            }
        }
      }
    "apply-human-mbt-op-b64" | "apply-agent-mbt-op-b64" =>
      if parts.length() < 3 {
        cli_err(
          "usage: apply-<human|agent>-mbt-op-b64 <utf8_base64_mbt> <utf8_base64_operation>",
        )
      } else {
        let gate = if parts[0] == "apply-human-mbt-op-b64" {
          @core.HumanGate
        } else {
          @core.AgentGate
        }
        match (decode_mbt_b64(parts[1]), decode_mbt_b64(parts[2])) {
          (Ok(text), Ok(operation)) =>
            match @decl.load_mbt_project(text) {
              Err(error) => cli_err(error)
              Ok(model) => {
                // fix 是引擎的还债操作：AgentGate 阻断时，若总违规数相对
                // 操作前严格下降，允许以 HumanGate 提交（剩余记为视觉债），
                // 否则自动修复对带债项目永远不可用。
                let is_fix = mbt_op_is_fix(operation)
                let before = if is_fix {
                  project_total_violations(model.project)
                } else {
                  0
                }
                // 用户组件注册表是会话级状态（component-compile/library-restore
                // 写入 CLI 全局 p）；apply-op 从 MBT 重建的 project 需要注入，
                // 否则该路径 place 用户组件恒 unknown_component。
                for uid in p.user_components.keys() {
                  match p.user_components.get(uid) {
                    Some(udef) => model.project.user_components.set(uid, udef)
                    None => ()
                  }
                }
                match @core.apply_operation(model.project, operation) {
                  Err(error) => cli_err(error)
                  Ok(_) =>
                    match model.commit_and_render(gate) {
                      Err(error) => {
                        let repaid = is_fix &&
                          project_total_violations(model.project) < before
                        if repaid {
                          match model.commit_and_render(@core.HumanGate) {
                            Err(_) => cli_err(error)
                            Ok(rendered) => rendered
                          }
                        } else {
                          cli_err(error)
                        }
                      }
                      Ok(rendered) => rendered
                    }
                }
              }
            }
          (Err(error), _) => cli_err(error)
          (_, Err(error)) => cli_err(error)
        }
      }
    "create" =>
      if parts.length() < 2 {
        cli_err("usage: create <name> [width] [height]")
      } else {
        let wr = if parts.length() >= 3 {
          cli_num(parts[2], "width")
        } else {
          Ok(390.0)
        }
        let hr = if parts.length() >= 4 {
          cli_num(parts[3], "height")
        } else {
          Ok(844.0)
        }
        match (wr, hr) {
          (Err(e), _) => cli_err(e)
          (_, Err(e)) => cli_err(e)
          (Ok(w), Ok(h)) => {
            let name = parts[1]
            let id = p.create_artboard(name~, width=w, height=h)
            "{\"ok\":true,\"artboard\":\"\{id}\",\"w\":\{w},\"h\":\{h}}"
          }
        }
      }
    "template" =>
      if parts.length() < 3 {
        cli_err("usage: template <template_id> <name> [width] [height]")
      } else {
        let wr = if parts.length() >= 4 {
          cli_num(parts[3], "width")
        } else {
          Ok(0.0)
        }
        let hr = if parts.length() >= 5 {
          cli_num(parts[4], "height")
        } else {
          Ok(0.0)
        }
        match (wr, hr) {
          (Err(e), _) => cli_err(e)
          (_, Err(e)) => cli_err(e)
          (Ok(w), Ok(h)) =>
            match
              p.apply_template(
                template_id=parts[1],
                name=parts[2],
                width=w,
                height=h,
              ) {
              Ok(id) => "{\"ok\":true,\"artboard\":\"\{id}\"}"
              Err(e) => cli_err(e)
            }
        }
      }
    "place" =>
      if parts.length() < 4 {
        cli_err(
          "usage: place <artboard> <component> <id> [variant|-] [x] [y] [w] [h] [k=v ...]",
        )
      } else {
        // 参数解析走 @core.parse_place_args——与 op 面（apply_operation
        // 的 place 臂）同一实现，「双路线解析必须一致」结构性兑现
        let pa = @core.parse_place_args(parts)
        if pa.error != "" {
          cli_err(pa.error)
        } else {
          match
            p.place_component(
              artboard=parts[1],
              component_id=parts[2],
              instance_id=parts[3],
              variant=pa.variant,
              x=pa.x,
              y=pa.y,
              w=pa.w,
              h=pa.h,
              args=pa.args,
            ) {
            Ok(msg) => msg
            Err(e) => cli_err(e)
          }
        }
      }
    "query" =>
      if parts.length() < 2 {
        cli_err("usage: query <artboard> [kind] [component]")
      } else {
        match p.query_nodes(artboard=parts[1]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "lint" =>
      if parts.length() < 2 {
        cli_err("usage: lint <artboard>")
      } else {
        match p.lint(artboard=parts[1]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "critique" =>
      if parts.length() < 2 {
        cli_err("usage: critique <artboard>")
      } else {
        match p.critique(artboard=parts[1]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "benchmark" => {
      let b = p.benchmark()
      b.to_json()
    }
    "fix" =>
      if parts.length() < 2 {
        cli_err("usage: fix <artboard>")
      } else {
        match p.auto_fix(artboard=parts[1]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "generate" =>
      // 生成式 UI 入口（执行策略第一级）：一句话意图 → 引擎生成完整画板
      // + 报告信封。意图支持引号包裹（split_cmd 还原）；未加引号时把余下
      // token 空格拼接；仅行尾 "as <name>" 指定画板名（真尾部语义）——
      // 居中的 as 是意图内容（"login as hero page"），按普通词并入意图，
      // 否则意图被截断且 "as" 之后的 token 被整体劫持为画板名。
      if parts.length() < 2 {
        cli_err("usage: generate <意图一句话> [spec=<b64>] [as <name>]")
      } else {
        let mut intent = parts[1]
        let mut artboard_name = ""
        let mut spec_json = ""
        let mut i = 2
        while i < parts.length() {
          // 真尾部语义：仅 "as" 是倒数第二个 token（"as <name>" 恰好占满
          // 行尾两个 token）才消费为画板名分隔符，与 usage 声明一致
          if parts[i] == "as" && i + 2 == parts.length() {
            artboard_name = parts[i + 1]
            i = i + 2
          } else if parts[i].has_prefix("spec=") && parts[i].length() > 5 {
            // issue #24：spec=<base64(design spec JSON)>（行协议内避免引号/空格）
            match decode_mbt_b64(parts[i][5:].to_owned()) {
              Ok(text) => spec_json = text
              Err(e) => return cli_err(e)
            }
            i = i + 1
          } else {
            intent = intent + " " + parts[i]
            i = i + 1
          }
        }
        match
          p.generate(intent_text=intent, name=artboard_name, spec=spec_json) {
          Ok(json) => json
          Err(e) =>
            if e == "design_spec_required" {
              "{\"ok\":false,\"error\":\"design_spec_required\",\"design_spec_draft\":" +
              @core.design_spec_draft_json(intent) +
              "}"
            } else {
              cli_err(e)
            }
        }
      }
    "spec-extract" =>
      // 设计文档 → 设计规范提取（0.2 规范流程入口）：doc=<b64(markdown)>
      if parts.length() < 2 ||
        !parts[1].has_prefix("doc=") ||
        parts[1].length() <= 4 {
        cli_err("usage: spec-extract doc=<base64(设计文档 markdown)>")
      } else {
        match decode_mbt_b64(parts[1][4:].to_owned()) {
          Err(e) => cli_err(e)
          Ok(md) => {
            let ex = @core.design_doc_extract(md)
            let parts_e : Array[String] = []
            for x in ex.extracted.iter() {
              parts_e.push("\"" + @core.json_escape(x) + "\"")
            }
            let parts_g : Array[String] = []
            for g in ex.gaps.iter() {
              parts_g.push("\"" + @core.json_escape(g) + "\"")
            }
            "{\"ok\":true,\"spec\":" +
            ex.spec_json +
            ",\"extracted\":[" +
            parts_e.join(",") +
            "],\"gaps\":[" +
            parts_g.join(",") +
            "]}"
          }
        }
      }
    "generate-doc" =>
      // 强制规范流程：只从设计文档生成（缺关键项拒绝）。多词意图与
      // generate 同款拼接（未加引号的「web 落地页」不能静默截成一词）
      if parts.length() < 3 {
        cli_err(
          "usage: generate-doc <意图一句话> doc=<base64(设计文档)> [as <name>] platform_class=<wear|mobile|wide|pc|web[,..]> [standard=auto|2in1|independent]",
        )
      } else {
        let mut intent = parts[1]
        let mut doc_md = ""
        let mut artboard_name = ""
        let mut platform_class = ""
        let mut standard = ""
        let mut i = 2
        while i < parts.length() {
          if parts[i] == "as" && i + 1 < parts.length() {
            artboard_name = parts[i + 1]
            i = i + 2
          } else if parts[i].has_prefix("doc=") && parts[i].length() > 4 {
            match decode_mbt_b64(parts[i][4:].to_owned()) {
              Ok(text) => doc_md = text
              Err(e) => return cli_err(e)
            }
            i = i + 1
          } else if parts[i].has_prefix("platform_class=") &&
            parts[i].length() > 15 {
            platform_class = parts[i][15:].to_owned()
            i = i + 1
          } else if parts[i].has_prefix("standard=") && parts[i].length() > 9 {
            standard = parts[i][9:].to_owned()
            i = i + 1
          } else {
            intent = intent + " " + parts[i]
            i = i + 1
          }
        }
        match
          p.generate_from_doc(
            intent_text=intent,
            doc=doc_md,
            name=artboard_name,
            platform_class=platform_class,
            standard=standard,
          ) {
          Ok(json) => json
          Err(e) =>
            // 缺口信封与 MCP 同形：结构化 {ok:false,error,gaps,spec_draft}
            //（此前是 {"error":"design_doc_spec_gaps:<分号串>"}，gaps 非
            // 数组、无草案，宿主无法机读）
            if e.has_prefix("design_doc_spec_gaps:") {
              let ex = @core.design_doc_extract(doc_md)
              let parts_g : Array[String] = []
              for g in ex.gaps.iter() {
                parts_g.push("\"" + @core.json_escape(g) + "\"")
              }
              "{\"ok\":false,\"error\":\"design_doc_spec_gaps\",\"gaps\":[" +
              parts_g.join(",") +
              "],\"spec_draft\":" +
              ex.spec_json +
              "}"
            } else if e.has_prefix("platform_class_ask:") {
              e[19:].to_owned()
            } else if e.has_prefix("design_doc_platform_gaps:") {
              let raw = e[25:].to_owned()
              let gaps : Array[String] = []
              for g in raw.split("；").iter() {
                gaps.push("\"" + @core.json_escape(g.to_owned()) + "\"")
              }
              "{\"ok\":false,\"error\":\"design_doc_platform_gaps\",\"gaps\":[" +
              gaps.join(",") +
              "]}"
            } else if e.has_prefix("layout_audit_failed:") {
              e[20:].to_owned()
            } else {
              cli_err(e)
            }
        }
      }
    "platform-standards" => @core.platform_profiles_json()
    "artboard-consistency" => p.artboard_consistency_json()
    "layout-audit" => {
      let ab = if parts.length() >= 2 { parts[1] } else { "" }
      p.layout_audit_json(artboard=ab)
    }
    "platform-variants" => {
      if parts.length() < 3 {
        cli_err(
          "usage: platform-variants <artboard> platform_class=<wear|mobile|wide|pc|web[,..]> [standard=auto|2in1|independent]",
        )
      } else {
        let mut platform_class = ""
        let mut standard = "auto"
        let mut j = 2
        while j < parts.length() {
          if parts[j].has_prefix("platform_class=") &&
            parts[j].length() > 15 {
            platform_class = parts[j][15:].to_owned()
          } else if parts[j].has_prefix("standard=") && parts[j].length() > 9 {
            standard = parts[j][9:].to_owned()
          }
          j = j + 1
        }
        match @core.platform_plan_or_ask("", platform_class, standard) {
          Err(e) => cli_err(e)
          Ok(plan) =>
            match
              p.generate_platform_variants(source=parts[1], plan=plan) {
              Ok(json) => json
              Err(e) => cli_err(e)
            }
        }
      }
    }
    "comply" =>
      if parts.length() < 2 {
        cli_err(
          "usage: comply <artboard>  （设计规范遵从校验：颜色/字号/圆角/动效）",
        )
      } else {
        p.design_spec_compliance(artboard=parts[1])
      }
    "ops-batch-b64" =>
      // 执行策略第二级：确定的多条精修一次提交（base64(换行分隔 ops)）。
      // 顺序执行、遇错即停（index 随错误返回，供断点续批）。
      if parts.length() < 2 {
        cli_err("usage: ops-batch-b64 <utf8_base64_of_newline_separated_ops>")
      } else {
        match decode_mbt_b64(parts[1]) {
          Err(error) => cli_err(error)
          Ok(block) => {
            let ops : Array[String] = []
            for line in block.split("\n").iter() {
              let trimmed = mbt_trim_ws(line.to_owned())
              if trimmed.length() > 0 {
                ops.push(trimmed)
              }
            }
            if ops.length() == 0 {
              cli_err("ops_batch_empty")
            } else {
              match @core.apply_operations(p, ops) {
                Ok(applied) =>
                  "{\"ok\":true,\"op\":\"batch_apply\",\"applied\":\{applied}}"
                Err((index, error)) => {
                  // applied 语义是已应用条数；超限拒绝时 index=-1 是哨兵
                  // 而非条数，信封层与 index 解耦（不可能值会误导断点续批
                  // 逻辑）。op 用工具字典规范名 batch_apply（与 MCP 臂/
                  // list_tools 同名，两臂信封同构）。
                  let applied = if index < 0 { 0 } else { index }
                  "{\"ok\":false,\"op\":\"batch_apply\",\"applied\":\{applied},\"index\":\{index},\"error\":\"\{@core.json_escape(error)}\"}"
                }
              }
            }
          }
        }
      }
    "autofill" =>
      if parts.length() < 2 {
        cli_err("usage: autofill <artboard>")
      } else {
        match p.autofill_missing(artboard=parts[1]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "theme" =>
      if parts.length() < 2 {
        cli_err("usage: theme <name>")
      } else {
        match p.apply_theme(parts[1]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "infer" =>
      if parts.length() < 2 {
        cli_err("usage: infer <artboard>")
      } else {
        match p.infer_page_type(artboard=parts[1]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "missing" =>
      if parts.length() < 2 {
        cli_err("usage: missing <artboard>")
      } else {
        match p.infer_missing(artboard=parts[1]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "export-html" => {
      let html = p.export_html()
      "{\"ok\":true,\"html_length\":\{html.length()},\"html\":\"\{@core.json_escape(html)}\"}"
    }
    "token" =>
      if parts.length() < 3 {
        cli_err("usage: token <name> <value>")
      } else {
        match p.set_token(parts[1], parts[2]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "export-svg" =>
      if parts.length() < 2 {
        cli_err("usage: export-svg <artboard>")
      } else {
        match p.export_svg(artboard=parts[1]) {
          Ok(svg) =>
            "{\"ok\":true,\"svg_length\":\{svg.length()},\"svg\":\"\{@core.json_escape(svg)}\"}"
          Err(e) => cli_err(e)
        }
      }
    "move" =>
      if parts.length() < 5 {
        cli_err("usage: move <artboard> <node_id> <x> <y>")
      } else {
        match cli_num(parts[3], "x") {
          Err(e) => cli_err(e)
          Ok(x) =>
            match cli_num(parts[4], "y") {
              Err(e) => cli_err(e)
              Ok(y) =>
                match
                  p.move_node(
                    artboard=parts[1],
                    node_id=parts[2],
                    x~,
                    y~,
                  ) {
                  Ok(json) => json
                  Err(e) => cli_err(e)
                }
            }
        }
      }
    "update" =>
      if parts.length() < 4 {
        cli_err("usage: update <artboard> <node_id> k=v [k=v ...]")
      } else {
        let kvs : Array[(String, String)] = []
        let mut i = 3
        while i < parts.length() {
          let kv = parts[i]
          let eq = index_of_str(kv, "=")
          if eq > 0 {
            let k = kv[0:eq].to_owned()
            let v = @decl.unescape_value(
              kv[eq + 1:kv.length()].to_owned(),
            )
            kvs.push((k, v))
          }
          i = i + 1
        }
        if kvs.length() == 0 {
          cli_err("no k=v pairs given")
        } else {
          match p.edit_node(artboard=parts[1], node_id=parts[2], kvs~) {
            Ok(json) => json
            Err(e) => cli_err(e)
          }
        }
      }
    "delete" =>
      if parts.length() < 3 {
        cli_err("usage: delete <artboard> <node_id>")
      } else {
        match p.delete_node(artboard=parts[1], node_id=parts[2]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "responsive" =>
      if parts.length() < 2 {
        cli_err(
          "usage: responsive <artboard> （生成 _tablet/_desktop 变体）",
        )
      } else {
        match p.generate_responsive(artboard=parts[1]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "save" => p.to_project_json()
    "load" => {
      // 从原始行截取载荷：split_cmd 的引号支持会剥掉 JSON 的双引号，
      // 必须在分词前截取 "load " 之后的原文
      let raw = line[4:line.length()].to_owned().trim().to_owned()
      if raw.length() == 0 {
        cli_err("usage: load <project_json> （JSON 需单行）")
      } else {
        match p.from_project_json(raw) {
          Ok(_) => "{\"ok\":true,\"artboards\":\{p.artboards.length()}}"
          Err(e) => cli_err(e)
        }
      }
    }
    "export-decl" =>
      if parts.length() < 2 {
        cli_err("usage: export-decl <artboard> （.mbt.md 声明文本）")
      } else {
        match p.artboards.get(parts[1]) {
          None => cli_err("unknown_artboard: \{parts[1]}")
          Some(ab) => {
            let proto = @decl.from_document(ab.doc)
            let t = proto.to_decl_text()
            "{\"ok\":true,\"decl\":\"\{@core.json_escape(t)}\"}"
          }
        }
      }
    "doc-json" =>
      if parts.length() < 2 {
        cli_err("usage: doc-json <artboard>")
      } else {
        match p.artboards.get(parts[1]) {
          None => cli_err("unknown_artboard: \{parts[1]}")
          Some(ab) =>
            "{\"ok\":true,\"json\":\"\{@core.json_escape(ab.doc.to_json())}\"}"
        }
      }
    "duplicate" =>
      if parts.length() < 3 {
        cli_err("usage: duplicate <src> <new_name>")
      } else {
        match p.duplicate_artboard(src=parts[1], new_name=parts[2]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "delete-artboard" =>
      if parts.length() < 2 {
        cli_err("usage: delete-artboard <artboard>")
      } else {
        match p.delete_artboard(id=parts[1]) {
          Ok(json) => {
            // 从属不变式（issue #21）：删板即清历史注册，同 id 重建不复活旧栈
            let _ = g_histories.val.remove(parts[1])
            json
          }
          Err(e) => cli_err(e)
        }
      }
    "flow" =>
      // 建立导航流：flow <from_ab> <to_ab> <trigger|node> [transition]
      // 裸节点 id 兼容为 tap:<node>；手势词（swipe_left/long_press[:秒]/
      // focus[:node]/scroll_end/keyboard_enter）经 normalize_flow_trigger 校验；
      // 可选分板过渡缺省 push，未知 Err(unknown_transition)
      if parts.length() < 4 {
        cli_err(
          "usage: flow <from_artboard> <to_artboard> <trigger|node_id> [push|pop|modal_present|modal_dismiss|sheet_present|fade|none]",
        )
      } else {
        let tr = if parts.length() >= 5 { parts[4] } else { "" }
        match @core.normalize_transition(tr) {
          Err(e) => cli_err(e)
          Ok(transition) =>
            match @core.normalize_flow_trigger(parts[3]) {
              Err(e) => cli_err(e)
              Ok(trigger) => {
                p.add_flow(from=parts[1], to=parts[2], trigger~, transition~)
                "{\"ok\":true,\"flow\":\"\{parts[1]} --\{trigger}/\{transition}--> \{parts[2]}\"}"
              }
            }
        }
      }
    "flows" => p.flow_json()
    "unflow" =>
      // 撤销单条导航流：unflow <from_ab> <to_ab> <trigger|node>（op_entries
      // 注册表宣告的 CLI op 面，缺臂会让按 list-ops 逐字发令的 Agent
      // 撞 unknown_command——与 flow 臂对称）
      if parts.length() < 4 {
        cli_err("usage: unflow <from_artboard> <to_artboard> <trigger|node_id>")
      } else {
        match @core.normalize_flow_trigger(parts[3]) {
          Err(e) => cli_err(e)
          Ok(trigger) =>
            match p.remove_flow(from=parts[1], to=parts[2], trigger~) {
              Ok(_) =>
                "{\"ok\":true,\"unflow\":\"\{parts[1]} --\{trigger}--> \{parts[2]}\"}"
              Err(e) => cli_err(e)
            }
        }
      }
    "group" =>
      if parts.length() < 5 {
        cli_err("usage: group <artboard> <group_id> <n1> <n2> [n3 ...]")
      } else {
        let ids : Array[String] = []
        let mut i = 3
        while i < parts.length() {
          ids.push(parts[i])
          i = i + 1
        }
        match
          p.group_nodes(artboard=parts[1], node_ids=ids, group_id=parts[2]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "ungroup" =>
      if parts.length() < 3 {
        cli_err("usage: ungroup <artboard> <group_id>")
      } else {
        match p.ungroup_node(artboard=parts[1], group_id=parts[2]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "align" =>
      if parts.length() < 5 {
        cli_err("usage: align <artboard> <mode> <n1> <n2> [n3 ...]")
      } else {
        let ids : Array[String] = []
        let mut i = 3
        while i < parts.length() {
          ids.push(parts[i])
          i = i + 1
        }
        match p.align_nodes(artboard=parts[1], mode=parts[2], node_ids=ids) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "flip" =>
      if parts.length() < 4 {
        cli_err("usage: flip <artboard> <node> h|v|both|none")
      } else {
        match p.flip_node(artboard=parts[1], node_id=parts[2], axis=parts[3]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "copy" =>
      if parts.length() < 4 {
        cli_err("usage: copy <artboard> <src> <new_id> [dx] [dy]")
      } else {
        let dxr = if parts.length() >= 5 {
          cli_num(parts[4], "dx")
        } else {
          Ok(24.0)
        }
        let dyr = if parts.length() >= 6 {
          cli_num(parts[5], "dy")
        } else {
          Ok(24.0)
        }
        match (dxr, dyr) {
          (Err(e), _) => cli_err(e)
          (_, Err(e)) => cli_err(e)
          (Ok(dx), Ok(dy)) =>
            match
              p.copy_node(
                artboard=parts[1],
                node_id=parts[2],
                new_id=parts[3],
                dx~,
                dy~,
              ) {
              Ok(json) => json
              Err(e) => cli_err(e)
            }
        }
      }
    "resize-canvas" =>
      // Figma Constraints：画板尺寸变更 + 按约束智能重排
      if parts.length() < 4 {
        cli_err("usage: resize-canvas <artboard> <width> <height>")
      } else {
        match cli_num(parts[2], "width") {
          Err(e) => cli_err(e)
          Ok(width) =>
            match cli_num(parts[3], "height") {
              Err(e) => cli_err(e)
              Ok(height) =>
                match p.resize_canvas(artboard=parts[1], width~, height~) {
                  Ok(json) => json
                  Err(e) => cli_err(e)
                }
            }
        }
      }
    "reorder" =>
      // Z 序：reorder <ab> <node> front|back|up|down
      if parts.length() < 4 {
        cli_err("usage: reorder <artboard> <node_id> front|back|up|down")
      } else {
        match
          p.reorder_node(artboard=parts[1], node_id=parts[2], order=parts[3]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "restyle" =>
      // 主组件传播：restyle <ab> <component_id> k=v ...
      if parts.length() < 4 {
        cli_err("usage: restyle <artboard> <component_id> k=v [k=v ...]")
      } else {
        let kvs : Array[(String, String)] = []
        let mut i = 3
        while i < parts.length() {
          let kv = parts[i]
          let eq = index_of_str(kv, "=")
          if eq > 0 {
            kvs.push(
              (
                kv[0:eq].to_owned(),
                kv[eq + 1:kv.length()].to_owned(),
              ),
            )
          }
          i = i + 1
        }
        if kvs.length() == 0 {
          cli_err("no k=v pairs")
        } else {
          match
            p.restyle_component(artboard=parts[1], component_id=parts[2], kvs~) {
            Ok(json) => json
            Err(e) => cli_err(e)
          }
        }
      }
    "tap" =>
      // 播放模式命中：tap <ab> <x> <y> → 状态变更 JSON
      if parts.length() < 4 {
        cli_err("usage: tap <artboard> <x> <y>")
      } else {
        match cli_num(parts[2], "x") {
          Err(e) => cli_err(e)
          Ok(tx) =>
            match cli_num(parts[3], "y") {
              Err(e) => cli_err(e)
              Ok(ty) =>
                match @core.MoonVizRT::create(p, initial_artboard=parts[1]) {
                  Err(e) => cli_err(e)
                  Ok(rt) => {
                    let changes = rt.handle_event(@core.TapEvent(tx, ty))
                    let items : Array[String] = []
                    for c in changes.iter() {
                      let d = c.describe()
                      let (typ, val) = split_change(d)
                      items.push("{\"type\":\"\{typ}\",\"value\":\"\{val}\"}")
                    }
                    "{\"ok\":true,\"artboard\":\"\{parts[1]}\",\"changes\":[\{join_arr(items)}]}"
                  }
                }
            }
        }
      }
    "export-artifact" => p.export_artifact(agent_id="cli")
    "interact" =>
      // interact <ab> <node> <trigger> <action_spec> ：注册节点交互（写入标记）
      if parts.length() < 5 {
        cli_err(
          "usage: interact <artboard> <node> <trigger> <action_spec>  (trigger: tap|long_press|swipe_left|swipe_right|swipe_up|swipe_down|scroll_end|key_enter|focus|blur；action: back|haptic|navigate_to:<ab>|show_toast:\\\"msg\\\"|set_text:<node>:\\\"txt\\\"|set_state:<node>:<st>|toggle_state:<node>|play_sound:<name>|submit_form:<field>,<field>)",
        )
      } else {
        match
          p.attach_interaction(
            artboard=parts[1],
            node_id=parts[2],
            trigger=parts[3],
            action_spec=parts[4],
          ) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "uninteract" =>
      if parts.length() < 3 {
        cli_err("usage: uninteract <artboard> <node>")
      } else {
        match p.detach_interaction(artboard=parts[1], node_id=parts[2]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "interactions" =>
      if parts.length() < 2 {
        cli_err("usage: interactions <artboard>")
      } else {
        match p.interactions_json(artboard=parts[1]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "state" =>
      // state <ab> <node> <state_name> k=v ... ：定义组件多态状态补丁
      if parts.length() < 5 {
        cli_err(
          "usage: state <artboard> <node> <state_name> k=v [k=v ...]  (k 同 update: fill/text_color/radius/w/h/...)",
        )
      } else {
        let mut fill : String? = None
        let mut text_color : String? = None
        let mut stroke : String? = None
        let mut text : String? = None
        let mut nm : String? = None
        let mut radius : Double? = None
        let mut font_size : Double? = None
        let mut gap : Double? = None
        let mut i = 4
        let mut bad = ""
        while i < parts.length() {
          let eq = index_of_str(parts[i], "=")
          if eq <= 0 {
            if bad == "" {
              bad = "state_invalid_arg:" + parts[i]
            }
          } else {
            let k = parts[i][0:eq].to_owned()
            let v = @decl.unescape_value(parts[i][eq + 1:].to_owned())
            match k {
              "fill" => fill = Some(v)
              "text_color" => text_color = Some(v)
              "stroke" => stroke = Some(v)
              "text" => text = Some(v)
              "name" => nm = Some(v)
              "radius" =>
                match cli_num(v, "radius") {
                  Ok(d) => radius = Some(d)
                  Err(e) => bad = e
                }
              "font_size" =>
                match cli_num(v, "font_size") {
                  Ok(d) => font_size = Some(d)
                  Err(e) => bad = e
                }
              "gap" =>
                match cli_num(v, "gap") {
                  Ok(d) => gap = Some(d)
                  Err(e) => bad = e
                }
              _ => ()
            }
          }
          i = i + 1
        }
        if bad != "" {
          cli_err(bad)
        } else {
          let patch : @core.NodePatch = {
            ..@core.NodePatch::empty(),
            fill,
            text_color,
            stroke,
            text,
            name: nm,
            corner_radius: radius,
            font_size,
            layout_gap: gap,
          }
          match
            p.define_component_state(
              artboard=parts[1],
              node_id=parts[2],
              state_name=parts[3],
              patch~,
            ) {
            Ok(json) => json
            Err(e) => cli_err(e)
          }
        }
      }
    "states" =>
      if parts.length() < 2 {
        cli_err("usage: states <artboard>")
      } else {
        match p.node_states_json(artboard=parts[1]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "set-state" =>
      // 文法 set-state <node> <state_name> [toggle]：最小合法输入是 3 段
      // （此前 <4 双重 off-by-one：最小形式被拒、toggle 永远打不开），
      // 与 core/ops.mbt set-state 臂逐字对齐
      if parts.length() < 3 {
        cli_err("usage: set-state <node> <state_name> [toggle]")
      } else {
        let toggle = parts.length() >= 4 && parts[3] == "toggle"
        match p.set_node_state(node_id=parts[1], state_name=parts[2], toggle~) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "constrain" =>
      // constrain <ab> <text> ：自然语言布局意图（居中对齐 / 垂直排列 / 等宽 / 间距 N）
      if parts.length() < 3 {
        cli_err("usage: constrain <artboard> <intent_text>")
      } else {
        let raw = line[10:line.length()].to_owned().trim().to_owned()
        let sp = index_of_str(raw, " ")
        if sp <= 0 {
          cli_err("usage: constrain <artboard> <intent_text>")
        } else {
          let ab = raw[0:sp].to_owned()
          let intent = raw[sp + 1:raw.length()].to_owned()
          match p.apply_constraint(intent, artboard=ab) {
            Ok(json) => json
            Err(e) => cli_err(e)
          }
        }
      }
    "spec" =>
      if parts.length() < 2 {
        cli_err("usage: spec <artboard>")
      } else {
        match p.generate_spec(artboard=parts[1]) {
          Ok(spec) => "{\"ok\":true,\"spec_length\":\{spec.length()}}"
          Err(e) => cli_err(e)
        }
      }
    "export-design-system" =>
      if parts.length() < 2 {
        cli_err("usage: export-design-system <artboard>")
      } else {
        match p.export_design_system(artboard=parts[1]) {
          Ok(json) => json
          Err(e) => cli_err(e)
        }
      }
    "list" => p.list_artboards_json()
    "exit" | "quit" => ":exit"
    "anim-list" => @core.animation_presets_json()
    "history" => cli_history(p, parts)
    "protest" =>
      match line.find(" ") {
        None =>
          cli_err(
            "usage: protest <artboard> <script>（tap:x:y>board; back>board; noviol; render）",
          )
        Some(sp) => {
          let rest = line[sp + 1:].to_owned().trim().to_owned()
          let sp2 = match rest.find(" ") {
            Some(i) => i
            None => return cli_err("usage: protest <artboard> <script>")
          }
          let artboard = rest[0:sp2].to_owned().to_string()
          let script = rest[sp2 + 1:].to_owned().trim().to_owned()
          @core.run_protest_script(p, artboard, script)
        }
      }
    "anim-css" =>
      if parts.length() < 3 {
        cli_err("usage: anim-css <node_id> <preset>")
      } else {
        @core.animation_css(parts[1], parts[2])
      }
    // 多 Agent 协作：collab-merge <base_rev> <agent>=<op>[+op...] ...
    "collab-merge" =>
      match line.find(" ") {
        None =>
          cli_err("usage: collab-merge <base_rev> <agent>=<op>[+op...] ...")
        Some(sp) => {
          let rest = line[sp + 1:].to_owned().trim().to_owned()
          @core.merge_sessions_from_spec(rest)
        }
      }
    // 变体探索：variants fork <base> <name>[,<name>...] | score | merge <src> <tgt>
    "variants" =>
      match line.find(" ") {
        None => @core.variants_command(p, "")
        Some(sp) => {
          let rest = line[sp + 1:].to_owned().trim().to_owned()
          @core.variants_command(p, rest)
        }
      }
    other => cli_err("unknown_command: " + other)
  }
}

///|
/// 以下为 core/ops.mbt 的薄委托：cli_exec 等既有调用点无需改动。
/// （place 参数解析已整体上移为 @core.parse_place_args，place 臂直接
/// 调用；本地的 place_token_is_number 副本随之删除。）
fn split_cmd(line : String) -> Array[String] {
  @core.split_cmd(line)
}

///|
fn index_of_str(s : String, sub : String) -> Int32 {
  @core.index_of_str(s, sub)
}

///|
/// R2：用户面数值参数的严格整串解析（委托 @core.vec_number_parse）：
/// 非法 token 直接返回 CLI 错误信封 invalid_number:<field>，不触碰项目。
fn cli_num(s : String, field : String) -> Result[Double, String] {
  match @core.vec_number_parse(s) {
    Some(v) => Ok(v)
    None => Err("invalid_number:" + field)
  }
}

///|
fn cli_help() -> String {
  "Commands:\n" +
  "  list-templates       List all page templates\n" +
  "  component-compile-b64 <b64>  Compile & register a user component\n" +
  "  component-describe <id>       Describe a user component (params/usage)\n" +
  "  component-delete <id>         Remove a user component\n" +
  "  component-export <id>         Export as MCF (proprietary format)\n" +
  "  component-import <b64>        Import MCF (full re-validation)\n" +
  "  library-snapshot              Dump user library (host persists)\n" +
  "  library-restore-b64 <b64>...  Restore user library at session start\n" +
  "  list-components      List all UI components (builtin + user)\n" +
  "  list-tools           List all agent tools\n" +
  "  list-tokens          List design tokens\n" +
  "  list-themes          List available themes\n" +
  "  platform-standards  Dump unified device profiles JSON (mirrors docs/platform-profiles.json)\n" +
  "  artboard-consistency Check artboard-size consistency (same device class/form factor; hard)\n" +
  "  layout-audit [ab]    Recursive layout audit JSON (text overflow/image-text collision/overlap/out-of-bounds)\n" +
  "  platform-variants <ab> platform_class=...  Generate same-family device-class variants\n" +
  "  render-mbt-b64 <b64> Render one complete .mbt.md source\n" +
  "  validate-mbt-b64 <b64> Validate one complete .mbt.md source\n" +
  "  canonical-mbt-b64 <b64> Normalize one complete .mbt.md source\n" +
  "  load-mbt-b64 <b64> Load a complete .mbt.md into the temporary engine cache\n" +
  "  sketch-import-b64 <b64> Import a .sketch archive into the session (docs/14)\n" +
  "  sketch-inspect-b64 <b64> Recognize a .sketch archive without loading it\n" +
  "  sketch-export-b64 [board] Export the current project as a .sketch archive (base64);\n" +
  "                       optional board id is written as isFlowHome\n" +
  "  sketch-patch-b64 <b64> [board] Patch the original .sketch archive with the session\n" +
  "                       project; optional board is written as isFlowHome\n" +
  "  export-mbt-human      Canonical MBT after HumanGate validation\n" +
  "  export-mbt-agent      Canonical MBT after AgentGate validation\n" +
  "  apply-agent-mbt-b64 <b64> Validate and commit Agent MBT source\n" +
  "  apply-human-mbt-op-b64 <mbt> <op> Commit a human MBT operation\n" +
  "  apply-agent-mbt-op-b64 <mbt> <op> Commit an Agent MBT operation\n" +
  "  list                 List all artboards\n" +
  "  create <name>        Create empty artboard\n" +
  "  template <id> <name> Apply page template\n" +
  "  place <ab> <comp> <id> [variant|-] [x] [y] [w] [h] [k=v ...]  Place at final size\n" +
  "  query <ab>           Query nodes in artboard\n" +
  "  lint <ab>            Run design lint\n" +
  "  critique <ab>        Run 10-principle critique\n" +
  "  benchmark            Run performance benchmark\n" +
  "  fix <ab>             Auto-fix violations\n" +
  "  theme <name>         Switch theme\n" +
  "  export-svg <ab>      Export artboard as SVG\n" +
  "  export-artifact      Export .moonviz artifact\n" +
  "  spec <ab>            Generate design spec\n" +
  "\n" +
  "Generative (execution ladder, always start from the top):\n" +
  "  generate <意图一句话> [spec=<b64>] [as <name>]  One-sentence intent → full artboard + report (autofix/missing/score); \"a+b\" composite → multi-artboard + auto nav flows (max 4)\n" +
  "  generate-doc <意图一句话> doc=<b64(设计文档)> [as <name>]  Enforced spec workflow: extract spec from a design document, missing key items refuse with design_doc_spec_gaps\n" +
  "  spec-extract doc=<b64(设计文档)>  Extract design spec JSON from a design document (palette/typography/radius/motion/touch), gaps reported\n" +
  "  comply <ab>          Design-spec compliance check (color/type/radius/motion) — the UI must fully obey the spec\n" +
  "  ops-batch-b64 <b64>  Apply newline-separated ops in ONE call (base64; aborts at first error with index)\n" +
  "  export-design-system <ab>  Export extracted design system (tokens JSON + CSS custom properties)\n" +
  "  autofill <ab>        Materialize the infer_missing report as real nodes, then auto_fix settles layout\n" +
  "\n" +
  "Node editing (both gates share this grammar):\n" +
  "  move <ab> <node> <x> <y>          Move node\n" +
  "  update <ab> <node> k=v [k=v ...]  Edit properties; keys:\n" +
  "      w h text fill text_color stroke stroke_width radius opacity font_size\n" +
  "      weight shadow rotate blur blend line tracking constraint align italic\n" +
  "      dash visible layout gap justify padding width_mode height_mode\n" +
  "      x_mode y_mode name path flip motion\n" +
  "      aliases: line_height text_align font_style font_weight stroke_dash\n" +
  "      (align left|center|right; dash solid|dashed|dotted; visible true|false;\n" +
  "       layout vertical|horizontal|none; width_mode/height_mode hug|fill;\n" +
  "       x_mode/y_mode center|start; w/h also accept fill|hug)\n" +
  "  delete <ab> <node>                Delete subtree\n" +
  "  copy <ab> <node> <new_id> [dx] [dy]   Clone subtree\n" +
  "  reorder <ab> <node> front|back|up|down   Z-order\n" +
  "  flip <ab> <node> h|v|both|none    Mirror\n" +
  "\n" +
  "Structure:\n" +
  "  group <ab> <group_id> <n1> <n2> ...   Group nodes\n" +
  "  ungroup <ab> <group_id>               Ungroup\n" +
  "  align <ab> <mode> <n1> <n2> ...       mode: left|right|top|bottom|hcenter|vcenter\n" +
  "  resize-canvas <ab> <w> <h>            Resize + reflow by constraints\n" +
  "  responsive <ab>                       Generate _tablet/_desktop variants\n" +
  "  restyle <ab> <component_id> k=v ...   Propagate to component instances\n" +
  "  duplicate <ab> <new_name>             Duplicate artboard\n" +
  "  delete-artboard <ab>                  Remove artboard\n" +
  "\n" +
  "Interaction (registered markers are executed by the runtime):\n" +
  "  interact <ab> <node> <trigger> <action_spec>\n" +
  "      triggers: tap long_press swipe_left swipe_right swipe_up swipe_down\n" +
  "                scroll_end key_enter focus blur\n" +
  "      actions:  back | haptic | navigate_to:<board> | show_toast:<msg>\n" +
  "                | set_text:<node>:<text> | set_state:<node>:<state>\n" +
  "                | toggle_state:<node> | play_sound:<name>\n" +
  "                | submit_form:<field>,<field>…\n" +
  "  uninteract <ab> <node>            Clear node interactions\n" +
  "  interactions <ab>                 List v2 (node/trigger/action{kind,params})\n" +
  "  interaction-manifest              Print the trigger/action vocabulary JSON\n" +
  "  flow <from> <to> <trigger|node> [transition]  Add navigation edge (trigger: swipe_left/long_press[:秒]/focus[:node]/scroll_end/keyboard_enter；裸节点 id = tap:<node>；transition 缺省 push)\n" +
  "  unflow <from> <to> <trigger|node>  Remove a navigation edge\n" +
  "  flows                             List navigation edges\n" +
  "  tap <ab> <x> <y>                  Simulate a tap, return state changes\n" +
  "\n" +
  "Component states:\n" +
  "  state <ab> <node> <state_name> k=v ...   Define a state patch\n" +
  "  states <ab>                              List registered states\n" +
  "  set-state <node> <state_name> [toggle]   Activate/toggle a state\n" +
  "\n" +
  "Layout reasoning:\n" +
  "  constrain <ab> <intent_text>      布局意图：居中|垂直居中|垂直排列|水平排列|等宽|等高|等间距|网格 N|顶部|底部|放大 N|缩小 N|边距 N|间距 N\n" +
  "\n" +
  "Variant exploration:\n" +
  "  variants fork <base> <name>[,<name>...]  Fork an artboard into variants (deep copy + state rebuild, atomic precheck)\n" +
  "  variants score                           Score every artboard (violations / lint / alignment hints / nodes)\n" +
  "  variants merge <source> <target>         Replace target with a deep copy of source\n" +
  "\n" +
  "Session tools:\n" +
  "  history ...          Design history (init/commit/log/undo/redo/checkout/diff)\n" +
  "  protest <ab> <script>  Prototype assertion script (tap/back/swipe/set/noviol/render)\n" +
  "  anim-list            Animation preset list\n" +
  "  anim-css <node> <preset>  Node CSS @keyframes for a preset\n" +
  "  collab-merge <base_rev> <agent>=<op>[+op...] ...  Multi-agent merge (conflicts + auto-resolution)\n" +
  "  exit                 Exit CLI"
}

///|
/// 错误信封统一出口：msg 必须经 JSON 转义——错误串携带原始用户 token
/// （template/history 的画板名、state 的 k=v 等），含反斜杠/引号时裸
/// 插值会产出非法 JSON；与 batch_apply 臂的 @core.json_escape、MCP 臂
/// err_json（json_escape_text）同构。调用方一律传原文，不预转义。
fn cli_err(msg : String) -> String {
  "{\"error\":\"\{@core.json_escape(msg)}\"}"
}

///|
/// 把 StateChange.describe 输出（"type:value"）拆成两段
fn split_change(d : String) -> (String, String) {
  let mut i = 0
  let n = d.length()
  while i < n {
    if char_at_str(d, i) == ":" {
      return (d[0:i].to_owned(), d[i + 1:n].to_owned())
    }
    i = i + 1
  }
  (d, "")
}

///|
fn char_at_str(s : String, i : Int32) -> String {
  s[i:i + 1].to_owned()
}

// JSON 字符串转义直接复用 @core.json_escape（core/json.mbt：引号/反斜杠/
// \n\r\t + C0 控制符 \u00xx 小写 hex，逐字节同语义）——不再维护 cli 本地副本。

///|
fn join_arr(parts : Array[String]) -> String {
  let sb = StringBuilder()
  for i in 0..<parts.length() {
    if i > 0 {
      sb.write_string(",")
    }
    sb.write_string(parts[i])
  }
  sb.to_string()
}
