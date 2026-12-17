///|
/// MoonViz WASM 边界：把引擎渲染/校验管线暴露给浏览器与 Node 宿主。
///
/// 所有入口均为 String → String 的 JSON 约定：
///   render_mbt(mbt)        → 引擎 RenderResult JSON（画板 SVG + 交互流）
///   validate_mbt(mbt)      → 校验（不渲染）
///   apply_agent_op(mbt,op) → 应用一条 Agent 操作语法并提交（AgentGate），
///   apply_human_op(mbt,op) → 同一语法经 HumanGate（视觉债放行）——画布
///                            拖拽/属性编辑等人类行为走这里
///                            返回 canonical MBT + 渲染结果——与 CLI/Studio
///                            同一操作语法，playground 由此获得实时编辑能力
///   list_templates()       → 模板清单
///   version_info()         → 引擎版本 JSON

///|
pub fn render_mbt(mbt : String) -> String {
  match @decl.load_mbt_project(mbt) {
    Err(error) => "{\"ok\":false,\"error\":\"\{@core.json_escape(error)}\"}"
    Ok(model) => model.render_json()
  }
}

///|
pub fn validate_mbt(mbt : String) -> String {
  match @decl.load_mbt_project(mbt) {
    Err(error) => "{\"ok\":false,\"error\":\"\{@core.json_escape(error)}\"}"
    Ok(model) => {
      let entry = @core.json_escape(model.entry)
      let block_kinds = model.document.block_kind_counts()
      // issue #31：宿主以 validate 为闸——补画板/节点计数，让「validate ok
      // 但板空」一眼可辨，而不是渲染时才看到整板消失
      let mut board_dump = ""
      let mut board_first = true
      for ab_id in model.project.artboards.keys() {
        match model.project.artboards.get(ab_id) {
          Some(meta) => {
            if !board_first {
              board_dump += ","
            }
            board_first = false
            board_dump += "{\"id\":\"" +
              @core.json_escape(ab_id) +
              "\",\"nodes\":" +
              meta.doc.nodes.keys().count().to_string() +
              "}"
          }
          None => ()
        }
      }
      "{\"ok\":true,\"entry\":\"\{entry}\",\"revision\":\{model.project.revision},\"blockKinds\":\{block_kinds},\"artboards\":[\{board_dump}]}"
    }
  }
}

///|
pub fn version_info() -> String {
  "{\"ok\":true,\"engine\":\"moonviz\",\"version\":\"\{@core.ENGINE_VERSION}\"}"
}

///|
/// 应用一条 Agent 操作语法（与 CLI 的 apply-agent-mbt-op-b64 同一分发器），
/// 经 AgentGate 提交后返回 canonical MBT + 全量渲染结果。
pub fn apply_agent_op(mbt : String, op : String) -> String {
  match @decl.load_mbt_project(mbt) {
    Err(error) => "{\"ok\":false,\"error\":\"\{@core.json_escape(error)}\"}"
    Ok(model) =>
      match @core.apply_operation(model.project, op) {
        Err(error) => "{\"ok\":false,\"error\":\"\{@core.json_escape(error)}\"}"
        Ok(_) =>
          match model.commit_and_render(@core.AgentGate) {
            Err(error) =>
              "{\"ok\":false,\"error\":\"\{@core.json_escape(error)}\"}"
            Ok(rendered) => rendered
          }
      }
  }
}

///|
/// 导出可交互 HTML 原型（单文件自包含）：节点级 flow/⚡ 词汇表绑定、
/// 组件状态 CSS 变体、导航栈与 toast，全部由 .mbt.md 数据驱动。
pub fn export_html(mbt : String) -> String {
  match @decl.load_mbt_project(mbt) {
    Err(error) => "{\"ok\":false,\"error\":\"\{@core.json_escape(error)}\"}"
    Ok(model) => {
      let html = model.project.export_html()
      "{\"ok\":true,\"html\":\"\{@core.json_escape(html)}\"}"
    }
  }
}

///|
/// 预设组件库清单（playground 组件面板）：组件/变体计数不在此写死，
/// 单一事实源是 core 组件目录（core/agent_test.mbt 的 catalog 数量测试锚定）。
pub fn list_components() -> String {
  @core.list_components_json(@core.builtin_components())
}

///|
/// 预设主题清单：name/display_name/is_dark（前端主题切换器）。
pub fn list_themes() -> String {
  let parts : Array[String] = []
  for t in @core.builtin_themes().iter() {
    let dark = if t.is_dark { "true" } else { "false" }
    parts.push(
      "{\"name\":\"\{t.name}\",\"display_name\":\"\{t.display_name}\",\"is_dark\":\{dark}}",
    )
  }
  let joined = parts.join(",")
  "[\{joined}]"
}

///|
/// 默认设计令牌清单（颜色/间距/圆角/字号）。
pub fn list_tokens() -> String {
  @core.DesignTokens::default().to_json()
}

///|
/// 机器可读 op 面字典：全部 mutating op（usage/category/gates；条数随
/// 注册表演进，由 core/ops_registry_wbtest.mbt 锚定），与 CLI list-ops /
/// MCP list_ops 同源（core/agent_api.mbt）。
pub fn list_ops() -> String {
  @core.list_ops_json()
}

///|
/// 模板清单（playground 模板选择器）。
pub fn list_templates() -> String {
  @core.list_templates_json()
}

///|
/// 人类路线：同一操作语法，经 HumanGate 提交（结构违规拒绝、视觉债放行）。
/// 画布直接操作（拖拽移动、属性面板编辑）属于人类行为，应与 Agent 硬门槛
/// 区分——轻微重叠/越界记为视觉债而非拒绝，对齐 Studio 画布的语义。
pub fn apply_human_op(mbt : String, op : String) -> String {
  match @decl.load_mbt_project(mbt) {
    Err(error) => "{\"ok\":false,\"error\":\"\{@core.json_escape(error)}\"}"
    Ok(model) =>
      match @core.apply_operation(model.project, op) {
        Err(error) => "{\"ok\":false,\"error\":\"\{@core.json_escape(error)}\"}"
        Ok(_) =>
          match model.commit_and_render(@core.HumanGate) {
            Err(error) =>
              "{\"ok\":false,\"error\":\"\{@core.json_escape(error)}\"}"
            Ok(rendered) => rendered
          }
      }
  }
}

// ---------------------------------------------------------------------------
// 会话 API：有状态句柄，覆盖 CLI/MCP 的会话型能力（lint/critique/导出 SVG/
// 用户组件/交互运行时等）。句柄为 i32 索引（classic wasm 无法导出 GC ref，
// 索引方案双目标通用）；生产宿主应配对调用 session_close 回收。
// ---------------------------------------------------------------------------

///|
struct WasmSession {
  project : @core.Project
  /// 会话级设计历史（issue #11）：CLI `history` 子命令族的 wasm 对应面。
  /// CLI 版状态在进程全局，wasm 多会话并发，故挂在本结构上。
  /// 按板注册表（issue #21）：apply 不会使注册失效；init 对已注册板幂等
  /// （不重基线，宿主「重开 + init-all」模式才能跨 apply 累积多级撤销）。
  histories : Map[String, @core.DesignHistory]
  history_board : String
  /// 存活标记：close 置 false（tombstone，槽位不复用以保句柄稳定）。
  /// session_get 对已关槽位返回 None——宿主得到 invalid_session_handle
  /// 而不是在空项目上误操作（issue #4A）。
  alive : Bool
  /// issue #28：快照序号——每次改文档路径严格 +1（宿主按 seq 配对三视图帧）。
  seq : Int32
  /// issue #28：上一快照的节点签名表（板/节点 → 签名），delta 由此差分。
  last_sig : Map[String, String]
  /// issue #28：各板上次快照时的 doc.revision——未变板整板跳过（O(变更)）。
  sig_rev : Map[String, Int32]
  /// issue #28：单板渲染对象缓存（content_seq → board json）——未变板
  /// 复用上次渲染，快照成本不再随总节点数增长。
  render_cache : Map[String, (Int32, String)]
  /// issue #28：canonical 文本转义缓存（project.revision → escaped mbt）——
  /// 未变更快照整段复用（序列化是快照里最重的一步）。
  canon_cache : (Int32, String)
}

///|
let sessions : @ref.Ref[Array[@ref.Ref[WasmSession]]] = Ref([])

///|
fn session_store() -> Array[@ref.Ref[WasmSession]] {
  sessions.val
}

///|
/// 打开会话：从 canonical MBT 构建有状态 Project。返回句柄（<0 表示错误）。
pub fn session_open(mbt : String) -> Int32 {
  match @decl.load_mbt_project(mbt) {
    Err(_) => -1
    Ok(model) => {
      let s : Array[@ref.Ref[WasmSession]] = session_store()
      s.push(
        Ref({
          project: model.project,
          histories: Map([]),
          history_board: "",
          alive: true,
          seq: 0,
          last_sig: Map([]),
          sig_rev: Map([]),
          render_cache: Map([]),
          canon_cache: (0, ""),
        }),
      )
      s.length() - 1
    }
  }
}

///|
/// 从属不变式（issue #21）：注册表 ⊆ 现存画板。删板即清注册——同 id
/// 重建后 init 的幂等保留才不会复活死板的历史栈。原地清，返回原记录。
fn prune_session_histories(cur : WasmSession) -> WasmSession {
  for k in cur.histories.keys() {
    if !cur.project.artboards.contains(k) {
      cur.histories.remove(k)
    }
  }
  cur
}

///|
/// 会话 history 的 revision 解析（对齐 cli parse_rev：非负十进制）。
fn history_rev(text : String) -> Int32? {
  let t = text.trim().to_owned()
  if t.length() == 0 {
    return None
  }
  let mut v = 0
  let digits = "0123456789"
  let mut i = 0
  while i < t.length() {
    let c = t[i:i + 1].to_owned()
    match digits.find(c) {
      None => return None
      Some(x) => v = v * 10 + x
    }
    i = i + 1
  }
  Some(v)
}

///|
/// 会话级设计历史（issue #11）：classic wasm 面此前无任何 history 导出，
/// 桌面端「产品内撤销」无法在不绕过门的前提下实现。line 语法与 CLI
/// `history` 子命令族一致：
///   init <artboard> | commit <msg> [artboard] | log | undo | redo |
///   checkout <rev> | diff <from> <to>
/// undo/redo/checkout 的文档经 Project::set_artboard_doc 落回画板，并在
/// 响应中回传全项目 canonical mbt（与 session_apply_* 的宿主持久化契约
/// 同形——宿主应保存返回文本供下次 session_open 使用，否则时间旅行
/// 结果在重开后丢失）。undo/redo 恢复的是历史上已过门的状态，不重跑
/// 门；引入新变更仍必须走 apply_agent/apply_human。

///|
/// 全项目 canonical 文本（与 session_apply_* 的 mbt 字段同源）；
/// 失败时返回空串，信封退化为无 mbt 字段。
fn session_canonical_mbt(p : @core.Project) -> String {
  match @decl.project_to_mbt(p) {
    Ok(m) => ",\"mbt\":\"\{@core.json_escape(m.to_mbt())}\""
    Err(_) => ""
  }
}

///|
fn nd_size_sig(s : @core.SizeSpec) -> String {
  match s {
    Fixed(v) => "f" + v.to_string()
    Fill => "fill"
    Hug => "hug"
  }
}

///|
fn nd_pos_sig(p : @core.PosSpec) -> String {
  match p {
    Fixed(v) => "f" + v.to_string()
    AlignStart(v) => "s" + v.to_string()
    AlignEnd(v) => "e" + v.to_string()
    CenterInParent => "c"
  }
}

///|
fn nd_sig(n : @core.Node) -> String {
  let mut kids = ""
  for c in n.children.iter() {
    kids = kids + c + ","
  }
  nd_size_sig(n.width) +
  "|" +
  nd_size_sig(n.height) +
  "|" +
  nd_pos_sig(n.x) +
  "|" +
  nd_pos_sig(n.y) +
  "|" +
  n.component +
  "|" +
  n.text +
  "|" +
  n.style.fill +
  "|" +
  n.style.text_color +
  "|" +
  n.style.stroke +
  "|" +
  n.style.corner_radius.to_string() +
  "|" +
  n.style.font_size.to_string() +
  "|" +
  n.style.opacity.to_string() +
  "|" +
  n.style.motion +
  "|" +
  (if n.style.visible { "v" } else { "h" }) +
  "|" +
  kids
}

///|
fn nd_ids_json(ids : Array[String]) -> String {
  let items : Array[String] = []
  for id in ids.iter() {
    items.push("\"\{@core.json_escape(id)}\"")
  }
  "[" + items.join(",") + "]"
}

///|
/// 会话协作合并（wasm 对应面）：`spec` 与 CLI `collab-merge` / MCP
/// `collab_merge` 同一文本规格（`<base_rev> <agent>=<op>[+op...] ...`）。
/// 纯只读计算：不改会话文档、不递增 seq，故走只读信封。
pub fn session_collab_merge(handle : Int32, spec : String) -> String {
  sess_json(handle, fn(_p) {
    let inner = @core.merge_sessions_from_spec(spec)
    if inner.has_prefix("{\"ok\":true") {
      Ok(inner)
    } else {
      Err(extract_error_field(inner))
    }
  })
}

///|
/// 会话动画预设清单（wasm 对应面）：只读、无参数。
pub fn session_animation_presets(handle : Int32) -> String {
  sess_json(handle, fn(_p) { Ok(@core.animation_presets_json()) })
}

///|
/// 会话单节点动画 CSS（wasm 对应面）：与 MCP `animation_css` 同源。
pub fn session_animation_css(
  handle : Int32,
  node_id : String,
  preset : String,
) -> String {
  sess_json(handle, fn(_p) {
    let inner = @core.animation_css(node_id, preset)
    if inner.has_prefix("{\"ok\":true") {
      Ok(inner)
    } else {
      Err(extract_error_field(inner))
    }
  })
}

///|
/// 会话原型测试（wasm 对应面）：对会话项目副本跑断言脚本，只读——
/// 不写回会话文档（运行时 set_text 只影响测试副本）。
pub fn session_protest(
  handle : Int32,
  initial : String,
  script : String,
) -> String {
  sess_json(handle, fn(p) {
    let inner = @core.run_protest_script(p, initial, script)
    // run_protest_script 的 {"ok":false,...} 有两种：创建失败（error 字段）
    // 与断言 FAIL（result 字段）。只有前者是边界错误，后者是合法测试结果。
    if inner.has_prefix("{\"ok\":false,\"error\"") {
      Err(extract_error_field(inner))
    } else {
      Ok(inner)
    }
  })
}

///|
/// 会话变体探索（wasm 对应面）：`line` 与 CLI `variants` / MCP `variants`
/// 同一文本规格（fork/score/merge）。
/// - fork / merge 改画板集合：走 sess_mut_json，回传 canonical mbt 与 seq
/// - score 只读：走 sess_json，不递增 seq
/// 未知子命令/用法错误映射为 {"ok":false,"error":...}。
pub fn session_variants(handle : Int32, line : String) -> String {
  match session_get(handle) {
    None => "{\"ok\":false,\"error\":\"invalid_session_handle\"}"
    Some(p) => {
      let sub = variants_subcommand(line)
      if sub == "fork" || sub == "merge" {
        let inner = @core.variants_command(p, line)
        if inner.has_prefix("{\"ok\":true") {
          sess_mut_ok(handle, p, inner)
        } else {
          "{\"ok\":false,\"error\":\"\{@core.json_escape(extract_error_field(inner))}\"}"
        }
      } else if sub == "score" {
        let inner = @core.variants_command(p, line)
        if inner.has_prefix("{\"ok\":true") {
          sess_json_ok(handle, inner)
        } else {
          "{\"ok\":false,\"error\":\"\{@core.json_escape(extract_error_field(inner))}\"}"
        }
      } else {
        let inner = @core.variants_command(p, line)
        "{\"ok\":false,\"error\":\"\{@core.json_escape(extract_error_field(inner))}\"}"
      }
    }
  }
}

///|
/// variants 文本规格的第一个非空词（子命令判别用）。
fn variants_subcommand(line : String) -> String {
  for seg in line.split(" ") {
    let t = seg.trim().to_owned()
    if t != "" {
      return t
    }
  }
  ""
}

///|
/// 从 core 的 {"ok":false,"error":"<escaped>"} 信封抽 error 文本（去转义）。
/// 不依赖 @json 解析：core 边界信封的 error 字段恒在末尾且 json_escape
/// 只产 \" \\ \n \r \t 五种转义，反转义扫描即可。
fn extract_error_field(inner : String) -> String {
  let marker = "\"error\":\""
  let start = match inner.find(marker) {
    Some(i) => i + marker.length()
    None => return "unknown_error"
  }
  let rest = inner[start:].to_owned()
  let sb = StringBuilder()
  let chars : Array[Char] = []
  for c in rest.iter() {
    chars.push(c)
  }
  let mut j = 0
  while j < chars.length() {
    let c = chars[j]
    if c == '\\' {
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
/// 只读信封 {ok:true,data:<inner>}（inner 自带 ok 信封时保留在 data）。
fn sess_json_ok(handle : Int32, inner : String) -> String {
  match session_get(handle) {
    None => "{\"ok\":false,\"error\":\"invalid_session_handle\"}"
    Some(_p) => "{\"ok\":true,\"data\":\{inner}}"
  }
}

///|
/// issue #28：原子快照契约。单次调用返回
/// `{ok, revision, seq, canonical, render, delta:{added,changed,removed}}`——
/// 宿主三视图（线框/高保真/源码/动画）只消费同一帧；delta 为与上一快照的
/// 节点签名差分（id 带板前缀），首帧全部 added。seq 随改文档路径严格递增，
/// 快照本身不递增（只更新签名基线）。
pub fn session_snapshot(handle : Int32) -> String {
  let s = session_store()
  if handle < 0 || handle >= s.length() || !s[handle].val.alive {
    return "{\"ok\":false,\"error\":\"invalid_session_handle\"}"
  }
  let cur = s[handle].val
  let p = cur.project
  match @decl.project_to_mbt(p) {
    Err(e) => "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
    Ok(model) => {
      let added : Array[String] = []
      let changed : Array[String] = []
      let removed : Array[String] = []
      // 1) 已删板：清签名/渲染缓存，其节点全部进 removed
      let dead_boards : Array[String] = []
      for ab_id in cur.sig_rev.keys() {
        if !p.artboards.contains(ab_id) {
          dead_boards.push(ab_id)
        }
      }
      for ab_id in dead_boards.iter() {
        let stale : Array[String] = []
        for k in cur.last_sig.keys() {
          if k.has_prefix(ab_id + "/") {
            stale.push(k)
          }
        }
        for k in stale.iter() {
          cur.last_sig.remove(k)
          removed.push(k)
        }
        cur.sig_rev.remove(ab_id)
      }
      let render_boards : Array[String] = []
      for ab_id in p.artboards.keys() {
        match p.artboards.get(ab_id) {
          None => ()
          Some(ab) => {
            let rev_now = ab.doc.content_seq
            // 2) 板 revision 未变 → 整板跳过（delta 与渲染都复用上次结果）
            let unchanged = match cur.sig_rev.get(ab_id) {
              Some(r) => r == rev_now
              None => false
            }
            if !unchanged {
              let old_keys : Array[String] = []
              for k in cur.last_sig.keys() {
                if k.has_prefix(ab_id + "/") {
                  old_keys.push(k)
                }
              }
              let live : Map[String, Bool] = Map([])
              for nid in ab.doc.nodes.keys() {
                match ab.doc.nodes.get(nid) {
                  None => ()
                  Some(n) => {
                    let key = ab_id + "/" + nid
                    let sig = nd_sig(n)
                    live.set(key, true)
                    match cur.last_sig.get(key) {
                      None => added.push(key)
                      Some(old) => if old != sig { changed.push(key) }
                    }
                    cur.last_sig.set(key, sig)
                  }
                }
              }
              for k in old_keys.iter() {
                if !live.contains(k) {
                  cur.last_sig.remove(k)
                  removed.push(k)
                }
              }
              cur.sig_rev.set(ab_id, rev_now)
            }
            // 3) 渲染对象：缓存命中直接复用（O(1)），否则只渲染本板
            let cached = match cur.render_cache.get(ab_id) {
              Some((rev, json)) =>
                if rev == rev_now {
                  Some(json)
                } else {
                  None
                }
              None => None
            }
            let board_json = match cached {
              Some(json) => json
              None =>
                match model.render_board_json(ab_id) {
                  Some(json) => {
                    cur.render_cache.set(ab_id, (rev_now, json))
                    json
                  }
                  None => ""
                }
            }
            if board_json != "" {
              render_boards.push(board_json)
            }
          }
        }
      }
      // 4) 清理已删板的渲染缓存
      let dead : Array[String] = []
      for k in cur.render_cache.keys() {
        if !p.artboards.contains(k) {
          dead.push(k)
        }
      }
      for k in dead.iter() {
        cur.render_cache.remove(k)
      }
      // 5) canonical 转义文本：按 project.revision 缓存——未变更快照直取，
      //    变更快照重序列化一次（canonical 是全文档文本，该步不可避免）。
      let escaped_mbt = match cur.canon_cache {
        (rev, cached) =>
          if rev == p.revision && cached != "" {
            cached
          } else {
            let fresh = @core.json_escape(model.to_mbt())
            s[handle].val = {
              ..s[handle].val,
              canon_cache: (p.revision, fresh),
            }
            fresh
          }
      }
      // 6) 组信封：canonical + 增量 render + delta + 动画定义（motion 令牌
      //    与预设随同一 seq——宿主动画流与设计稿流同帧）
      let boards_json = render_boards.join(",")
      let n_boards = p.artboards.length()
      let out = StringBuilder()
      out.write_string("{\"ok\":true,\"revision\":")
      out.write_string(p.revision.to_string())
      out.write_string(",\"seq\":")
      out.write_string(cur.seq.to_string())
      out.write_string(",\"canonical\":\"")
      out.write_string(escaped_mbt)
      out.write_string("\",\"render\":{\"entry\":\"")
      out.write_string(@core.json_escape(model.entry))
      out.write_string("\",\"revision\":")
      out.write_string(p.revision.to_string())
      out.write_string(",\"blockKinds\":{\"mbt\":")
      out.write_string(n_boards.to_string())
      out.write_string(",\"mbt_check\":")
      out.write_string(n_boards.to_string())
      out.write_string(",\"mbt_nocheck\":0,\"moonbit\":0},\"flows\":")
      out.write_string(p.flow_json())
      out.write_string(",\"mbt\":\"")
      out.write_string(escaped_mbt)
      out.write_string("\",\"artboards\":[")
      out.write_string(boards_json)
      out.write_string("]},\"animations\":{\"presets\":")
      out.write_string(@core.animation_presets_json())
      // 节点级 motion 绑定表：宿主据此给热区/节点挂同一套入场动效
      out.write_string(",\"bound\":[")
      let bound : Array[String] = []
      for ab_id in p.artboards.keys() {
        match p.artboards.get(ab_id) {
          None => ()
          Some(ab) =>
            for nid in ab.doc.nodes.keys() {
              match ab.doc.nodes.get(nid) {
                Some(n) =>
                  if n.style.motion != "" {
                    bound.push(
                      "{\"artboard\":\"" +
                      @core.json_escape(ab_id) +
                      "\",\"node\":\"" +
                      @core.json_escape(nid) +
                      "\",\"preset\":\"" +
                      @core.json_escape(n.style.motion) +
                      "\"}",
                    )
                  }
                None => ()
              }
            }
        }
      }
      out.write_string(bound.join(","))
      out.write_string("]")
      out.write_string(",\"motion_css\":\"")
      out.write_string(@core.json_escape(@core.motion_tokens_css_for(p.tokens)))
      out.write_string("\"},\"delta\":{\"added\":")
      out.write_string(nd_ids_json(added))
      out.write_string(",\"changed\":")
      out.write_string(nd_ids_json(changed))
      out.write_string(",\"removed\":")
      out.write_string(nd_ids_json(removed))
      out.write_string("}}")
      out.to_string()
    }
  }
}

///|
pub fn session_history(handle : Int32, line : String) -> String {
  let s = session_store()
  if handle < 0 || handle >= s.length() || !s[handle].val.alive {
    return "{\"ok\":false,\"error\":\"invalid_session_handle\"}"
  }
  let parts : Array[String] = []
  for seg in line.split(" ") {
    let t = seg.to_owned()
    if t != "" {
      parts.push(t)
    }
  }
  let sub = if parts.length() > 0 { parts[0] } else { "" }
  let cur = s[handle].val
  // 从属不变式（issue #21 审查补充）：注册表 ⊆ 现存画板。删板后同 id
  // 重建时，init 的幂等保留绝不能复活死板的历史栈。
  let mut pruned = false
  for k in cur.histories.keys() {
    if !cur.project.artboards.contains(k) {
      cur.histories.remove(k)
      pruned = true
    }
  }
  if pruned {
    s[handle].val = { ..cur, histories: cur.histories, }
  }
  match sub {
    "init" => {
      if parts.length() < 2 {
        return "{\"ok\":false,\"error\":\"mbt_operation_usage:history init <artboard>\"}"
      }
      let ab = parts[1]
      match cur.project.artboards.get(ab) {
        None =>
          "{\"ok\":false,\"error\":\"unknown_artboard: \{@core.json_escape(ab)}\"}"
        Some(board) => {
          // 幂等（issue #21）：对已注册板 init 不重基线——宿主每 op 后重 init
          // 或「重开 + init-all」都不会静默摧毁已累积的历史栈。
          let kept = cur.histories.contains(ab)
          if !kept {
            cur.histories.set(ab, @core.DesignHistory::new(board.doc.clone()))
          }
          s[handle].val = { ..cur, history_board: ab, }
          "{\"ok\":true,\"op\":\"history-init\",\"artboard\":\"\{@core.json_escape(ab)}\",\"kept\":\{kept}}"
        }
      }
    }
    "commit" => {
      // 兼容裸 commit（msg 缺省 "commit"，与历史行为一致）
      let msg = if parts.length() >= 2 { parts[1] } else { "commit" }
      let ab = if parts.length() >= 3 { parts[2] } else { cur.history_board }
      match cur.histories.get(ab) {
        None => "{\"ok\":false,\"error\":\"history_not_initialized\"}"
        Some(h) =>
          match cur.project.artboards.get(ab) {
            None =>
              "{\"ok\":false,\"error\":\"unknown_artboard: \{@core.json_escape(ab)}\"}"
            Some(board) => {
              let rev = h.commit("agent", msg, [], board.doc.clone())
              "{\"ok\":true,\"op\":\"history-commit\",\"rev\":\{rev},\"msg\":\"\{@core.json_escape(msg)}\"}"
            }
          }
      }
    }
    "log" =>
      match cur.histories.get(cur.history_board) {
        None => "{\"ok\":false,\"error\":\"history_not_initialized\"}"
        Some(h) =>
          "{\"ok\":true,\"op\":\"history-log\",\"board\":\"\{@core.json_escape(cur.history_board)}\",\"rev\":\{h.rev()},\"log\":\"\{@core.json_escape(h.log())}\"}"
      }
    "undo" | "redo" => {
      bump_session_seq(handle)
      match cur.histories.get(cur.history_board) {
        None => "{\"ok\":false,\"error\":\"history_not_initialized\"}"
        Some(h) => {
          let result = if sub == "undo" { h.undo() } else { h.redo() }
          match result {
            Err(e) => "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
            Ok(doc) => {
              if cur.history_board == "" {
                return "{\"ok\":false,\"error\":\"history_board_missing\"}"
              }
              match
                cur.project.set_artboard_doc(artboard=cur.history_board, doc) {
                Err(e) => "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
                Ok(_) =>
                  "{\"ok\":true,\"op\":\"history-\{sub}\",\"artboard\":\"\{@core.json_escape(cur.history_board)}\",\"rev\":\{h.rev()}\{session_canonical_mbt(cur.project)}}"
              }
            }
          }
        }
      }
    }
    "checkout" => {
      bump_session_seq(handle)
      if parts.length() < 2 {
        return "{\"ok\":false,\"error\":\"mbt_operation_usage:history checkout <rev>\"}"
      }
      match cur.histories.get(cur.history_board) {
        None => "{\"ok\":false,\"error\":\"history_not_initialized\"}"
        Some(h) =>
          match history_rev(parts[1]) {
            None =>
              "{\"ok\":false,\"error\":\"invalid_revision: \{@core.json_escape(parts[1])}\"}"
            Some(rev) =>
              match h.checkout(rev) {
                Err(e) => "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
                Ok(doc) => {
                  if cur.history_board == "" {
                    return "{\"ok\":false,\"error\":\"history_board_missing\"}"
                  }
                  match
                    cur.project.set_artboard_doc(
                      artboard=cur.history_board,
                      doc,
                    ) {
                    Err(e) =>
                      "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
                    Ok(_) =>
                      "{\"ok\":true,\"op\":\"history-checkout\",\"artboard\":\"\{@core.json_escape(cur.history_board)}\",\"rev\":\{rev}\{session_canonical_mbt(cur.project)}}"
                  }
                }
              }
          }
      }
    }
    "diff" => {
      if parts.length() < 3 {
        return "{\"ok\":false,\"error\":\"mbt_operation_usage:history diff <from> <to>\"}"
      }
      match cur.histories.get(cur.history_board) {
        None => "{\"ok\":false,\"error\":\"history_not_initialized\"}"
        Some(h) => {
          let from = history_rev(parts[1])
          let to = history_rev(parts[2])
          match (from, to) {
            (Some(a), Some(b)) =>
              match h.diff(a, b) {
                Err(e) => "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
                Ok(diffjson) =>
                  "{\"ok\":true,\"op\":\"history-diff\",\"diff\":\{diffjson}}"
              }
            _ => "{\"ok\":false,\"error\":\"invalid_revision\"}"
          }
        }
      }
    }
    _ =>
      "{\"ok\":false,\"error\":\"unknown_history_sub: \{@core.json_escape(sub)}\"}"
  }
}

///|
/// 会话只读变体（line 经辅槽）：与 session_query_nodes 等一一对应。
pub fn session_history_in(handle : Int32) -> String {
  session_history(handle, slot_string(g_arg_bytes))
}

///|
/// 关闭会话：清空内容并置 tombstone（槽位下标不复用，句柄稳定）。
/// 重复 close 同一句柄返回 false。
pub fn session_close(handle : Int32) -> Bool {
  let s = session_store()
  if handle >= 0 && handle < s.length() && s[handle].val.alive {
    s[handle] = Ref({
      project: @core.Project::new(),
      histories: Map([]),
      history_board: "",
      alive: false,
      seq: 0,
      last_sig: Map([]),
      sig_rev: Map([]),
      render_cache: Map([]),
      canon_cache: (0, ""),
    })
    true
  } else {
    false
  }
}

///|
/// 当前活跃（已打开且未关闭）会话数：下游测试锁定 session 泄漏用
/// （issue #1）。
pub fn session_count() -> Int32 {
  session_store().iter().filter(fn(s) { s.val.alive }).count()
}

///|
/// 从 project JSON 快照（session_save 输出）打开会话——save/open 回灌
/// 闭环，跨进程持久化会话不再退化回无状态用法（issue #4B）。
pub fn session_open_project_json(project_json : String) -> Int32 {
  let p = @core.Project::new()
  match p.from_project_json(project_json) {
    Err(_) => -1
    Ok(_) => {
      let s : Array[@ref.Ref[WasmSession]] = session_store()
      s.push(
        Ref({
          project: p,
          histories: Map([]),
          history_board: "",
          alive: true,
          seq: 0,
          last_sig: Map([]),
          sig_rev: Map([]),
          render_cache: Map([]),
          canon_cache: (0, ""),
        }),
      )
      s.length() - 1
    }
  }
}

///|
fn session_get(handle : Int32) -> @core.Project? {
  let s = session_store()
  if handle >= 0 && handle < s.length() && s[handle].val.alive {
    Some(s[handle].val.project)
  } else {
    None
  }
}

///|
/// 统一信封：只读导出返回 {ok:true, data:<原生 JSON>}，与其它导出的
/// {ok,...} 形态一致——宿主解析不再逐个特判（issue #4C）。
fn sess_json(
  handle : Int32,
  f : (@core.Project) -> Result[String, String],
) -> String {
  match session_get(handle) {
    None => "{\"ok\":false,\"error\":\"invalid_session_handle\"}"
    Some(p) =>
      match f(p) {
        Ok(json) => "{\"ok\":true,\"data\":\{json}}"
        Err(e) => "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
      }
  }
}

///|
/// 改文档会话面的统一信封（issue #19）：core 侧 Ok 即视为「会话文档
/// 可能已变」，一律在信封里回传全项目 canonical mbt——与
/// session_apply_*/history-undo 同形，键控缓存宿主零额外往返即可接住
/// 变更。注意 auto_fix 的「部分修复」是 Ok 包着 {"ok":false,...}（已修
/// 项已落库），同样走 mbt 拼接；真正的 Err（unknown_artboard 等，文档
/// 未动）不回 mbt。
/// 内层自带 "ok" 即保留全部字段并拼接 mbt；无 ok 的裸 intent 负载包一层
/// {"ok":true,"moves":<inner>,"mbt":...}。

///|
/// issue #28：改文档路径的 seq 递增（快照契约单调序）。
fn bump_session_seq(handle : Int32) -> Unit {
  let s = session_store()
  if handle >= 0 && handle < s.length() && s[handle].val.alive {
    let cur = s[handle].val
    s[handle].val = { ..cur, seq: cur.seq + 1, }
  }
}

///|
fn sess_mut_json(
  handle : Int32,
  f : (@core.Project) -> Result[String, String],
) -> String {
  match session_get(handle) {
    None => "{\"ok\":false,\"error\":\"invalid_session_handle\"}"
    Some(p) =>
      match f(p) {
        Err(e) => "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
        Ok(inner) => sess_mut_ok(handle, p, inner)
      }
  }
}

///|
fn sess_mut_ok(handle : Int32, p : @core.Project, inner : String) -> String {
  bump_session_seq(handle)
  let mbt_frag = session_canonical_mbt(p)
  if inner.contains("\"ok\":") &&
    inner.length() > 0 &&
    inner[inner.length() - 1:].to_owned() == "}" {
    inner[0:inner.length() - 1].to_owned() + mbt_frag + "}"
  } else if inner.contains("\"ok\":") {
    "{\"ok\":true,\"moves\":\"\{@core.json_escape(inner)}\"" + mbt_frag + "}"
  } else {
    "{\"ok\":true,\"moves\":" + inner + mbt_frag + "}"
  }
}

///|
/// 应用一条 mutating op（AgentGate）。返回 { ok, mbt } —— canonical 文本随
/// 变更回写，宿主需保存供下次 session_open 使用。
pub fn session_apply_agent(handle : Int32, op : String) -> String {
  match session_get(handle) {
    None => "{\"ok\":false,\"error\":\"invalid_session_handle\"}"
    Some(p) => {
      // AgentGate 与无状态 apply_agent_op 同一门：克隆会话 Project →
      // 克隆上应用 op → project_gate_check 直接在 Project 上做门检查
      // （不序列化、不重解析、不渲染，issue #6 的三重往返优化）。
      // 通过才把克隆替换回会话槽位（apply 失败不污染会话状态）；
      // 响应的 canonical 文本复用克隆（省第二次序列化）。绕过门检查
      // 会让 Agent 硬门槛在会话面被架空（issue #2）。
      let snapshot = p.clone()
      match @core.apply_operation(snapshot, op) {
        Err(e) => "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
        Ok(_) =>
          // flow 校验必须跑在 apply 之后的新状态上：op 自身可能引入悬空
          // flow（add_flow 零校验），前置校验拦不住（审查 F1）
          match @decl.mbt_validate_flows(snapshot) {
            Err(e) => "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
            Ok(_) =>
              match @decl.project_gate_check(snapshot, @core.AgentGate) {
                Err(e) => "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
                Ok(_) => {
                  p.replace_with(snapshot)
                  // issue #28：apply 是改文档路径——seq 严格递增
                  bump_session_seq(handle)
                  // 从属不变式：apply 成功后清掉已删画板的历史注册
                  let _ = prune_session_histories(session_store()[handle].val)
                  match @decl.project_to_mbt(p) {
                    Err(e) =>
                      "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
                    Ok(final_model) =>
                      "{\"ok\":true,\"mbt\":\"\{@core.json_escape(final_model.to_mbt())}\"}"
                  }
                }
              }
          }
      }
    }
  }
}

///|
/// 应用一条 mutating op（HumanGate，视觉债放行）。
pub fn session_apply_human(handle : Int32, op : String) -> String {
  match session_get(handle) {
    None => "{\"ok\":false,\"error\":\"invalid_session_handle\"}"
    Some(p) => {
      // HumanGate：结构违规拒绝、视觉债放行并计入 debt 字段——
      // 与无状态 apply_human_op 同门（此前实现无门检查，注释失实）。
      // flow 校验与无状态路径同层：apply 之后的新状态上执行
      let snapshot = p.clone()
      match @core.apply_operation(snapshot, op) {
        Err(e) => "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
        Ok(_) => {
          let flow_check = @decl.mbt_validate_flows(snapshot)
          match flow_check {
            Err(e) => "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
            Ok(_) =>
              match @decl.project_gate_check(snapshot, @core.HumanGate) {
                Err(e) => "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
                Ok(debt) => {
                  p.replace_with(snapshot)
                  // issue #28：apply 是改文档路径——seq 严格递增
                  bump_session_seq(handle)
                  // 从属不变式：apply 成功后清掉已删画板的历史注册
                  let _ = prune_session_histories(session_store()[handle].val)
                  match @decl.project_to_mbt(p) {
                    Err(e) =>
                      "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
                    Ok(final_model) =>
                      "{\"ok\":true,\"debt\":\{debt},\"mbt\":\"\{@core.json_escape(final_model.to_mbt())}\"}"
                  }
                }
              }
          }
        }
      }
    }
  }
}

///|
/// 画板级 SVG 导出（含主题 surface/outline）。
pub fn session_export_svg(handle : Int32, artboard : String) -> String {
  sess_json(handle, fn(p) {
    match p.export_svg(artboard~) {
      Ok(svg) => Ok("{\"ok\":true,\"svg\":\"\{@core.json_escape(svg)}\"}")
      Err(e) => Err(e)
    }
  })
}

///|
/// 设计 Lint（对比度/触控/间距/一致性）。
pub fn session_lint(handle : Int32, artboard : String) -> String {
  sess_json(handle, fn(p) { p.lint(artboard~) })
}

///|
/// AI 设计批评。
pub fn session_critique(handle : Int32, artboard : String) -> String {
  sess_json(handle, fn(p) { p.critique(artboard~) })
}

///|
/// 自动修复（违规严格下降才提交）。成功信封回传 canonical mbt——
/// 与 session_apply_*/history-undo 同形，键控缓存宿主零额外往返即可
/// 接住变更（issue #19）。
pub fn session_auto_fix(handle : Int32, artboard : String) -> String {
  sess_mut_json(handle, fn(p) { p.auto_fix(artboard~) })
}

///|
/// 节点查询。
pub fn session_query_nodes(handle : Int32, artboard : String) -> String {
  sess_json(handle, fn(p) { p.query_nodes(artboard~) })
}

///|
/// 画板清单。
pub fn session_list_artboards(handle : Int32) -> String {
  sess_json(handle, fn(p) { Ok(p.list_artboards_json()) })
}

///|
/// 导航流清单。
pub fn session_flows(handle : Int32) -> String {
  sess_json(handle, fn(p) { Ok(p.flow_json()) })
}

///|
/// 交互清单（⚡ 标记解析）。
pub fn session_interactions(handle : Int32, artboard : String) -> String {
  sess_json(handle, fn(p) { p.interactions_json(artboard~) })
}

///|
/// 组件状态清单。
pub fn session_states(handle : Int32, artboard : String) -> String {
  sess_json(handle, fn(p) { p.node_states_json(artboard~) })
}

///|
/// 设计标注（开发者交接 Spec）。
pub fn session_spec(handle : Int32, artboard : String) -> String {
  sess_json(handle, fn(p) {
    match p.generate_spec(artboard~) {
      Ok(spec) => Ok("{\"ok\":true,\"spec\":\"\{@core.json_escape(spec)}\"}")
      Err(e) => Err(e)
    }
  })
}

///|
/// 自然语言布局意图（居中对齐/垂直排列/等宽/间距 N…）。成功信封回传
/// canonical mbt——键控缓存宿主要求（issue #19）。
pub fn session_constrain(
  handle : Int32,
  artboard : String,
  intent : String,
) -> String {
  sess_mut_json(handle, fn(p) {
    match p.apply_constraint(intent, artboard~) {
      // issue #19：成功信封回传 canonical mbt——按 canonical 交换的宿主
      // 无需二次 export；失败信封保持原样（错误面不背 canonical）。
      Err(e) => Err(e)
      Ok(op_env) =>
        Ok(
          "{\"ok\":true," +
          op_env[1:op_env.length() - 1].to_owned() +
          session_canonical_mbt(p) +
          "}",
        )
    }
  })
}

///|
/// 生成式 UI（执行策略第一级）：一句话意图 → 完整画板 + 报告
/// （autofix/missing/score）。新画板变更——sess_mut 语义，成功信封回传
/// canonical mbt（issue #19 同类：键控缓存宿主零额外往返接住变更）。
pub fn session_generate(
  handle : Int32,
  intent : String,
  name : String,
) -> String {
  session_generate_core(handle, intent, name, "")
}

///|
/// issue #24：规范驱动生成的直接导出（spec = design spec JSON 字符串）。
/// spec 缺失/空白 → {"ok":false,"error":"design_spec_required",
/// "design_spec_draft":{…}}，宿主落盘草案后带 spec 重试。
pub fn session_generate_spec(
  handle : Int32,
  intent : String,
  name : String,
  spec : String,
) -> String {
  session_generate_core(handle, intent, name, spec)
}

///|
fn session_generate_core(
  handle : Int32,
  intent : String,
  name : String,
  spec : String,
) -> String {
  sess_mut_json(handle, fn(p) {
    match p.generate(intent_text=intent, name~, spec~) {
      Ok(env) => Ok(env)
      // issue #24：spec 缺失是显式要求——随信封回传可编辑草案，
      // 而不是普通错误（宿主据此走「写规范 → 重试」闭环）。
      Err(e) =>
        if e == "design_spec_required" {
          Ok(
            "{\"ok\":false,\"error\":\"design_spec_required\",\"design_spec_draft\":" +
            @core.design_spec_draft_json(intent) +
            "}",
          )
        } else {
          Err(e)
        }
    }
  })
}

///|
/// classic 槽变体：主槽（in_）= design spec（issue #24，必带），
/// 辅槽（arg）= intent，三槽（arg2）= name。name 是新画板名而非画板
/// 引用，故与 constrain_in 的 arg=artboard 布局不同。
pub fn session_generate_in(handle : Int32) -> String {
  session_generate_core(
    handle,
    slot_string(g_arg_bytes),
    slot_string(g_arg2_bytes),
    slot_string(g_in_bytes),
  )
}

///|
/// 页面类型推断。
pub fn session_infer_page_type(handle : Int32, artboard : String) -> String {
  sess_json(handle, fn(p) { p.infer_page_type(artboard~) })
}

///|
/// 缺失元素推断。
pub fn session_infer_missing(handle : Int32, artboard : String) -> String {
  sess_json(handle, fn(p) { p.infer_missing(artboard~) })
}

///|
/// 设计系统反向提取。
pub fn session_extract_design_system(
  handle : Int32,
  artboard : String,
) -> String {
  sess_json(handle, fn(p) {
    match p.extract_design_system(artboard~) {
      Ok(ds) => Ok(ds.to_json())
      Err(e) => Err(e)
    }
  })
}

///|
/// 响应式断点变体生成（新建 _tablet/_desktop 画板）。成功信封回传
/// canonical mbt——变体是新画板，按 canonical 交换的宿主必须拿到新键
/// 才能继续操作（issue #19 同类）。
pub fn session_generate_responsive(handle : Int32, artboard : String) -> String {
  sess_mut_json(handle, fn(p) { p.generate_responsive(artboard~) })
}

///|
/// 性能基准。
pub fn session_benchmark(handle : Int32) -> String {
  sess_json(handle, fn(p) { Ok(p.benchmark().to_json()) })
}

///|
/// 项目 JSON 快照（save 语义；回灌用 session_open_project_json）。
pub fn session_save(handle : Int32) -> String {
  // 统一信封 {ok:true,data:"<project_json 字符串>"}；session_open_project_json
  // 接收 data 里的 project_json 文本
  sess_json(handle, fn(p) {
    Ok("\"\{@core.json_escape(p.to_project_json())}\"")
  })
}

///|
/// 用户组件：编译注册（声明为 base64 utf8 文本）。注册表是会话级状态，
/// 不进 canonical mbt（与 session_library_snapshot 配对持久化）；成功
/// 信封仍带 mbt 字段（与改文档面同形），宿主无需逐面特判（issue #19）。
pub fn session_component_compile_b64(
  handle : Int32,
  decl_b64 : String,
) -> String {
  match session_get(handle) {
    None => "{\"ok\":false,\"error\":\"invalid_session_handle\"}"
    Some(p) => {
      let decoded = Ok(@base64.decode(decl_b64)) catch { e => Err(e) }
      match decoded {
        Err(_) => "{\"ok\":false,\"error\":\"invalid_base64\"}"
        Ok(bytes) => {
          let text = Ok(@utf8.decode(bytes)) catch { e => Err(e) }
          match text {
            Err(_) => "{\"ok\":false,\"error\":\"invalid_utf8\"}"
            Ok(txt) =>
              match @decl.parse_user_component(txt) {
                Err(e) => "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
                Ok(def) => {
                  p.user_components.set(def.id, def)
                  sess_mut_ok(
                    handle,
                    p,
                    "{\"ok\":true,\"component\":\"\{@core.json_escape(def.id)}\",\"params_count\":\{def.params.length()}}",
                  )
                }
              }
          }
        }
      }
    }
  }
}

///|
/// 用户组件库快照（source_b64 列表，持久化用）。
pub fn session_library_snapshot(handle : Int32) -> String {
  match session_get(handle) {
    None => "{\"ok\":false,\"error\":\"invalid_session_handle\"}"
    Some(p) => {
      let items : Array[String] = []
      for id in p.user_components.keys() {
        match p.user_components.get(id) {
          Some(def) =>
            items.push(
              "{\"id\":\"\{@core.json_escape(id)}\",\"source_b64\":\"\{encode_mbt_b64(def.source)}\"}",
            )
          None => ()
        }
      }
      let joined = items.join(",")
      "{\"ok\":true,\"op\":\"library-snapshot\",\"count\":\{items.length()},\"components\":[\{joined}]}"
    }
  }
}

///|
/// 交互运行时命中：tap <x> <y> → 状态变更/导航（原型播放语义）。
/// ⚡ set_text/set_state 会写穿会话文档（运行时直接持有 Project 引用），
/// 故成功信封同样回传 canonical mbt——与 #19 同一闭环要求。
pub fn session_tap(
  handle : Int32,
  artboard : String,
  x : Double,
  y : Double,
) -> String {
  match session_get(handle) {
    None => "{\"ok\":false,\"error\":\"invalid_session_handle\"}"
    Some(p) =>
      match @core.MoonVizRT::create(p, initial_artboard=artboard) {
        Err(e) => "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
        Ok(rt) => {
          let changes = rt.handle_event(@core.TapEvent(x, y))
          let items : Array[String] = []
          for c in changes.iter() {
            items.push("\"\{@core.json_escape(c.describe())}\"")
          }
          let joined = items.join(",")
          sess_mut_ok(
            handle,
            p,
            "{\"ok\":true,\"changes\":[\{joined}],\"current\":\"\{@core.json_escape(rt.nav.current)}\"}",
          )
        }
      }
  }
}

///|
/// 手势事件入口：`<kind>[:args]` 单行 spec → 运行时事件。宿主不再只能
/// 送 tap——long_press/focus/blur/scroll_end/swipe/keyboard 都能驱动原型。
///   tap:<x>:<y> | long_press:<x>:<y>:<ms> | scroll_end |
///   swipe:left|right|up|down（也接受 swipe_left 单 token）|
///   focus:<node> | blur:<node> | key:<key> | key_enter|keyboard_enter
/// 非法 spec → {"ok":false,"error":"unknown_event"}（不抛、不改会话）。
pub fn session_event(
  handle : Int32,
  artboard : String,
  spec : String,
) -> String {
  let event : @core.VizEvent = match parse_viz_event(spec) {
    Some(e) => e
    None => return "{\"ok\":false,\"error\":\"unknown_event\"}"
  }
  match session_get(handle) {
    None => "{\"ok\":false,\"error\":\"invalid_session_handle\"}"
    Some(p) =>
      match @core.MoonVizRT::create(p, initial_artboard=artboard) {
        Err(e) => "{\"ok\":false,\"error\":\"\{@core.json_escape(e)}\"}"
        Ok(rt) => {
          let changes = rt.handle_event(event)
          let items : Array[String] = []
          for c in changes.iter() {
            items.push("\"\{@core.json_escape(c.describe())}\"")
          }
          let joined = items.join(",")
          sess_mut_ok(
            handle,
            p,
            "{\"ok\":true,\"changes\":[\{joined}],\"current\":\"\{@core.json_escape(rt.nav.current)}\"}",
          )
        }
      }
  }
}

///|
/// 事件 spec → VizEvent。数字段严格校验（非数字/空 → None，不静默当 0）。
fn parse_viz_event(spec : String) -> @core.VizEvent? {
  let parts : Array[String] = []
  for seg in spec.split(":") {
    parts.push(seg.to_owned().trim().to_owned())
  }
  if parts.length() == 0 {
    return None
  }
  let kind = parts[0]
  match kind {
    "tap" =>
      if parts.length() != 3 {
        None
      } else {
        match (viz_num(parts[1]), viz_num(parts[2])) {
          (Some(x), Some(y)) => Some(@core.TapEvent(x, y))
          _ => None
        }
      }
    "long_press" =>
      // long_press:<x>:<y>:<ms>
      if parts.length() != 4 {
        None
      } else {
        match (viz_num(parts[1]), viz_num(parts[2]), viz_num(parts[3])) {
          (Some(x), Some(y), Some(ms)) =>
            if ms > 0.0 {
              Some(@core.LongPressEvent(x, y, ms / 1000.0))
            } else {
              None
            }
          _ => None
        }
      }
    "scroll_end" => Some(@core.ScrollEndEvent)
    "swipe" =>
      if parts.length() != 2 || !is_swipe_dir(parts[1]) {
        None
      } else {
        Some(@core.SwipeEvent(parts[1]))
      }
    "swipe_left" => Some(@core.SwipeEvent("left"))
    "swipe_right" => Some(@core.SwipeEvent("right"))
    "swipe_up" => Some(@core.SwipeEvent("up"))
    "swipe_down" => Some(@core.SwipeEvent("down"))
    "focus" =>
      if parts.length() != 2 || parts[1] == "" {
        None
      } else {
        Some(@core.FocusEvent(parts[1]))
      }
    "blur" =>
      if parts.length() != 2 || parts[1] == "" {
        None
      } else {
        Some(@core.BlurEvent(parts[1]))
      }
    "key" =>
      if parts.length() != 2 || parts[1] == "" {
        None
      } else {
        Some(@core.KeyEvent(parts[1]))
      }
    "key_enter" | "keyboard_enter" => Some(@core.KeyEvent("enter"))
    _ => None
  }
}

///|
fn is_swipe_dir(dir : String) -> Bool {
  dir == "left" || dir == "right" || dir == "up" || dir == "down"
}

///|
/// R2：严格十进制数字段（保持既有字符白名单：数字/单个小数点/前导负号，
/// 必须有数字），再经 @core.vec_number_parse 整串解析（12x/abc 不再前缀
/// 解析成 12/0）。
fn viz_num(s : String) -> Double? {
  if s == "" {
    return None
  }
  let mut seen_digit = false
  let mut seen_dot = false
  for i in 0..<s.length() {
    match s.get_char(i) {
      Some(c) =>
        if c >= '0' && c <= '9' {
          seen_digit = true
        } else if c == '.' && !seen_dot {
          seen_dot = true
        } else if c == '-' && i == 0 {
          ()
        } else {
          return None
        }
      None => return None
    }
  }
  if !seen_digit {
    return None
  }
  @core.vec_number_parse(s)
}

///|
fn encode_mbt_b64(text : String) -> String {
  @base64.encode(@utf8.encode(text))
}

// ---------------------------------------------------------------------------
// 写路径：分块字符串槽（classic wasm 双向调用）
//
// classic wasm 无法导出 GC 内部的字符串分配原语（unsafe_make_string_raw
// 不可达），宿主也没有 FFI 写引擎堆的通道。本协议用全公开 API 打通：
//   1. in_reset() / arg_reset()           清空输入槽
//   2. in_push(chunk, n) / arg_push(...)  小端 4 字节小块压入（n=有效字节 1-4，
//                                         n<1 忽略——no-op，不产生字节）
//   3. render_mbt_in() 等 *_in 变体       用槽内字符串调用既有入口
// UTF-8 解码失败时槽内字符串为空（宿主应保证 in_len 与预期一致）。
// ---------------------------------------------------------------------------

///|
let g_in_bytes : Ref[Array[Byte]] = Ref([])

///|
let g_arg_bytes : Ref[Array[Byte]] = Ref([])

///|
fn slot_push(slot : Ref[Array[Byte]], chunk : Int32, n : Int32) -> Unit {
  // 契约外 n（<1）视为宿主误用：no-op（此前钳到 1 会压入 1 个垃圾字节，
  // 静默污染输入槽——越界 n 必须不产生任何字节）。
  if n < 1 {
    return
  }
  let count = if n > 4 { 4 } else { n }
  let mut i = 0
  while i < count {
    let b = ((chunk >> (i * 8)) & 0xFF).to_byte()
    slot.val.push(b)
    i = i + 1
  }
}

///|
fn slot_string(slot : Ref[Array[Byte]]) -> String {
  @utf8.decode(Bytes::from_iter(slot.val.iter())) catch {
    _ => ""
  }
}

///|
/// 主输入槽：重置（render/validate/apply/session_open 的 MBT 文本）。
pub fn in_reset() -> Unit {
  g_in_bytes.val = []
}

///|
/// 主输入槽：压入一小块（chunk 小端 4 字节，n 为有效字节数 1-4）。
pub fn in_push(chunk : Int32, n : Int32) -> Unit {
  slot_push(g_in_bytes, chunk, n)
}

///|
/// 主输入槽当前字节数。
pub fn in_len() -> Int32 {
  g_in_bytes.val.length()
}

///|
/// 辅输入槽：重置（apply_*_op 的 op 文本 / session_* 的 artboard 文本）。
pub fn arg_reset() -> Unit {
  g_arg_bytes.val = []
}

///|
/// 辅输入槽：压入一小块（chunk 小端 4 字节，n 为有效字节数 1-4）。
pub fn arg_push(chunk : Int32, n : Int32) -> Unit {
  slot_push(g_arg_bytes, chunk, n)
}

///|
/// 辅输入槽当前字节数。
pub fn arg_len() -> Int32 {
  g_arg_bytes.val.length()
}

///|
/// 用主输入槽渲染（等价 render_mbt）。
pub fn render_mbt_in() -> String {
  render_mbt(slot_string(g_in_bytes))
}

///|
/// 用主输入槽校验（等价 validate_mbt）。
pub fn validate_mbt_in() -> String {
  validate_mbt(slot_string(g_in_bytes))
}

///|
/// 用主输入槽导出交互 HTML（等价 export_html）。
pub fn export_html_in() -> String {
  export_html(slot_string(g_in_bytes))
}

///|
/// Agent 路线操作：主槽 = MBT，辅槽 = op（等价 apply_agent_op）。
pub fn apply_agent_op_in() -> String {
  apply_agent_op(slot_string(g_in_bytes), slot_string(g_arg_bytes))
}

///|
/// Human 路线操作：主槽 = MBT，辅槽 = op（等价 apply_human_op）。
pub fn apply_human_op_in() -> String {
  apply_human_op(slot_string(g_in_bytes), slot_string(g_arg_bytes))
}

///|
/// 用主输入槽打开会话（等价 session_open）。
pub fn session_open_in() -> Int32 {
  session_open(slot_string(g_in_bytes))
}

///|
/// 会话 Agent 操作：辅槽 = op（等价 session_apply_agent）。
pub fn session_apply_agent_in(handle : Int32) -> String {
  session_apply_agent(handle, slot_string(g_arg_bytes))
}

///|
/// 会话 Human 操作：辅槽 = op（等价 session_apply_human）。
pub fn session_apply_human_in(handle : Int32) -> String {
  session_apply_human(handle, slot_string(g_arg_bytes))
}

///|
/// 会话只读变体（artboard 经辅槽）：与 session_query_nodes 等一一对应，
/// 供 classic wasm 宿主（无 String 传参能力）调用。
pub fn session_export_svg_in(handle : Int32) -> String {
  session_export_svg(handle, slot_string(g_arg_bytes))
}

///|
pub fn session_lint_in(handle : Int32) -> String {
  session_lint(handle, slot_string(g_arg_bytes))
}

///|
pub fn session_query_nodes_in(handle : Int32) -> String {
  session_query_nodes(handle, slot_string(g_arg_bytes))
}

///|
pub fn session_interactions_in(handle : Int32) -> String {
  session_interactions(handle, slot_string(g_arg_bytes))
}

///|
pub fn session_states_in(handle : Int32) -> String {
  session_states(handle, slot_string(g_arg_bytes))
}

///|
pub fn session_spec_in(handle : Int32) -> String {
  session_spec(handle, slot_string(g_arg_bytes))
}

///|
pub fn session_infer_page_type_in(handle : Int32) -> String {
  session_infer_page_type(handle, slot_string(g_arg_bytes))
}

///|
pub fn session_infer_missing_in(handle : Int32) -> String {
  session_infer_missing(handle, slot_string(g_arg_bytes))
}

///|
pub fn session_extract_design_system_in(handle : Int32) -> String {
  session_extract_design_system(handle, slot_string(g_arg_bytes))
}

///|
pub fn session_generate_responsive_in(handle : Int32) -> String {
  session_generate_responsive(handle, slot_string(g_arg_bytes))
}

///|
pub fn session_component_compile_b64_in(handle : Int32) -> String {
  session_component_compile_b64(handle, slot_string(g_arg_bytes))
}

///|
/// 第三槽（intent/value 等自由文本）。
let g_arg2_bytes : Ref[Array[Byte]] = Ref([])

///|
pub fn arg2_reset() -> Unit {
  g_arg2_bytes.val = []
}

///|
pub fn arg2_push(chunk : Int32, n : Int32) -> Unit {
  slot_push(g_arg2_bytes, chunk, n)
}

///|
pub fn session_constrain_in(handle : Int32) -> String {
  session_constrain(handle, slot_string(g_arg_bytes), slot_string(g_arg2_bytes))
}

///|
pub fn session_tap_in(handle : Int32, x : Double, y : Double) -> String {
  session_tap(handle, slot_string(g_arg_bytes), x, y)
}

///|
/// 手势事件的 classic 入口：辅槽 = artboard，主槽 = 事件 spec。
/// （如主槽压 "long_press:20:20:800"、辅槽压 "home"。）
pub fn session_event_in(handle : Int32) -> String {
  session_event(handle, slot_string(g_arg_bytes), slot_string(g_in_bytes))
}

///|
pub fn session_critique_in(handle : Int32) -> String {
  session_critique(handle, slot_string(g_arg_bytes))
}

///|
pub fn session_auto_fix_in(handle : Int32) -> String {
  session_auto_fix(handle, slot_string(g_arg_bytes))
}

///|
/// 协作合并 classic 入口：辅槽 = spec。
pub fn session_collab_merge_in(handle : Int32) -> String {
  session_collab_merge(handle, slot_string(g_arg_bytes))
}

///|
/// 动画 CSS classic 入口：辅槽 = node_id，三槽 = preset。
pub fn session_animation_css_in(handle : Int32) -> String {
  session_animation_css(
    handle,
    slot_string(g_arg_bytes),
    slot_string(g_arg2_bytes),
  )
}

///|
/// 原型测试 classic 入口：辅槽 = 初始画板，主槽 = 脚本。
pub fn session_protest_in(handle : Int32) -> String {
  session_protest(
    handle,
    slot_string(g_arg_bytes),
    slot_string(g_in_bytes),
  )
}

///|
/// 变体探索 classic 入口：辅槽 = variants 文本规格（fork/score/merge）。
pub fn session_variants_in(handle : Int32) -> String {
  session_variants(handle, slot_string(g_arg_bytes))
}

///|
/// save→open 回灌的 classic 入口：主槽压 project_json 字符串后调用。
pub fn session_open_project_json_in() -> Int32 {
  session_open_project_json(slot_string(g_in_bytes))
}
