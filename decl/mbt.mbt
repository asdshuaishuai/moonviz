/// `.mbt.md` 文学化 MoonBit 源文件的扫描与 Moonviz 视觉扩展。
///
/// 这里不执行任意 MoonBit 代码，也不把 Markdown 当 HTML。扫描器只识别
/// 官方代码块类型，并从显式 `moonviz:artboard` 标记后面的 `mbt` 块提取
/// Moonviz 声明；实际声明仍由 parse_decl 负责解析。

///|
pub(all) struct MbtCodeBlock {
  kind : String
  text : String
  start_line : Int32
  end_line : Int32
  artboard_id : String?
  visual : Bool
}

///|
pub(all) struct MbtDocument {
  source : String
  front_matter : String
  title : String
  revision : Int32
  entry : String
  theme : String
  blocks : Array[MbtCodeBlock]
  visual_blocks : Array[MbtCodeBlock]
  /// 非 `moonviz:` 引擎标记的顶层 HTML 注释（issue #20）：canonical 透传，
  /// 宿主侧文档级批注（deepdesign:ink 等）的持久化通道。anchor 为其后
  /// 最近的画板 id（无 → None = 文档级，序列化在文末）。
  comments : Array[@core.DocComment]
  /// frontmatter 未知键行透传（issue #20）：引擎权威字段（moonbit 段与
  /// moonviz 已知子键）由 canonical 再生，其余键及其缩进负载原样回写。
  extra_front_matter : Array[String]
}

///|
fn mbt_has_prefix(s : String, prefix : String) -> Bool {
  s.length() >= prefix.length() &&
  s[0:prefix.length()].to_owned() == prefix
}

///|
fn mbt_trim(s : String) -> String {
  let mut a = 0
  let mut b = s.length()
  while a < b {
    match s.get_char(a) {
      Some(' ') | Some('\t') | Some('\r') => a = a + 1
      _ => break
    }
  }
  while b > a {
    match s.get_char(b - 1) {
      Some(' ') | Some('\t') | Some('\r') => b = b - 1
      _ => break
    }
  }
  s[a:b].to_owned()
}

///|
fn mbt_lines(text : String) -> Array[String] {
  let out : Array[String] = []
  let mut buf = StringBuilder()
  for c in text.iter() {
    if c == '\n' {
      out.push(buf.to_string())
      buf = StringBuilder()
    } else {
      buf.write_char(c)
    }
  }
  if text.length() > 0 {
    out.push(buf.to_string())
  } else {
    out.push("")
  }
  out
}

///|
fn mbt_join(lines : Array[String], start : Int32, end : Int32) -> String {
  let out = StringBuilder()
  let mut i = start
  while i < end && i < lines.length() {
    if i > start {
      out.write_char('\n')
    }
    out.write_string(lines[i])
    i = i + 1
  }
  out.to_string()
}

///|
fn mbt_fence_length(line : String) -> Int32 {
  let t = mbt_trim(line)
  let mut count = 0
  while count < t.length() && t.get_char(count) == Some('`') {
    count = count + 1
  }
  count
}

///|
fn mbt_fence_kind(line : String) -> String? {
  let t = mbt_trim(line)
  if mbt_fence_length(t) != 3 {
    return None
  }
  let body = mbt_trim(t[3:].to_owned())
  if body == "mbt" ||
    body == "mbt check" ||
    body == "mbt nocheck" ||
    body == "moonbit" {
    Some(body)
  } else {
    // 其他 fenced code 是普通 Markdown 展示块，不能被 Moonviz 执行。
    None
  }
}

///|
fn mbt_marker_id(line : String) -> String? {
  let t = mbt_trim(line)
  let prefix = "<!-- moonviz:artboard "
  let suffix = " -->"
  if mbt_has_prefix(t, prefix) && t.length() > prefix.length() + suffix.length() {
    let end = t.length() - suffix.length()
    if t[end:t.length()].to_owned() == suffix {
      let id = mbt_trim(t[prefix.length():end].to_owned())
      if id != "" {
        return Some(id)
      }
    }
  }
  None
}

///|
fn mbt_field(front : String, key : String) -> String {
  let lines = mbt_lines(front)
  let prefix = key + ":"
  for line in lines.iter() {
    let t = mbt_trim(line)
    if mbt_has_prefix(t, prefix) {
      return mbt_trim(t[prefix.length():].to_owned())
    }
  }
  ""
}

///|
fn mbt_int(text : String) -> Int32 {
  let t = mbt_trim(text)
  let mut sign = 1
  let mut i = 0
  if t.length() > 0 && t.get_char(0) == Some('-') {
    sign = -1
    i = 1
  }
  let mut n = 0
  while i < t.length() {
    match t.get_char(i) {
      Some(c) => {
        let d = c.to_int()
        if d < 48 || d > 57 {
          break
        }
        n = n * 10 + d - 48
      }
      None => break
    }
    i = i + 1
  }
  n * sign
}

///|
/// 扫描官方 `.mbt.md` 文件，并提取显式 Moonviz visual block。
///
/// visual block 必须满足：
/// `<!-- moonviz:artboard <id> -->` 紧邻一个 ` ```mbt ` 代码块。
/// `mbt check` 仅作为 MoonBit 文档测试保留，不会被误当成页面声明。
pub fn scan_mbt(text : String) -> Result[MbtDocument, String] {
  let lines = mbt_lines(text)
  let mut front = ""
  let mut title = ""
  let mut revision = 1
  let mut entry = ""
  let mut theme = ""
  let mut body_start = 0
  if lines.length() > 0 && mbt_trim(lines[0]) == "---" {
    let mut close = -1
    let mut j = 1
    while j < lines.length() {
      if mbt_trim(lines[j]) == "---" {
        close = j
        break
      }
      j = j + 1
    }
    if close < 0 {
      return Err("mbt_front_matter_unclosed")
    }
    front = mbt_join(lines, 1, close)
    title = mbt_field(front, "title")
    revision = mbt_int(mbt_field(front, "revision"))
    if revision <= 0 {
      revision = 1
    }
    entry = mbt_field(front, "entry")
    theme = mbt_field(front, "theme")
    body_start = close + 1
  }
  let blocks : Array[MbtCodeBlock] = []
  let visual_blocks : Array[MbtCodeBlock] = []
  let comments : Array[@core.DocComment] = []
  let mut i = body_start
  while i < lines.length() {
    let fence = mbt_trim(lines[i])
    if !mbt_has_prefix(fence, "```") {
      // 代码块之外：收集非引擎标记的 HTML 注释（issue #20 透传通道）。
      // 注释可跨行；`<!-- moonviz:...` 是引擎锚标记，不属宿主数据。
      let t = mbt_trim(lines[i])
      if mbt_has_prefix(t, "<!--") {
        let raw = StringBuilder()
        raw.write_string(t)
        let mut close = t.find("-->") is Some(_)
        let mut j = i
        while !close && j + 1 < lines.length() {
          j = j + 1
          let tj = mbt_trim(lines[j])
          raw.write_string("\n")
          raw.write_string(tj)
          close = tj.find("-->") is Some(_)
        }
        let text = raw.to_string()
        if !mbt_has_prefix(text, "<!--moonviz:") &&
          !mbt_has_prefix(text, "<!-- moonviz:") {
          // 锚定：其后最近的一个画板节（`## <id>`）；无 → 文档级
          let mut anchor : String? = None
          let mut k = j + 1
          while k < lines.length() && !(anchor is Some(_)) {
            let l = mbt_trim(lines[k])
            if mbt_has_prefix(l, "## ") {
              anchor = Some(mbt_trim(l[3:].to_owned()))
              break
            }
            k = k + 1
          }
          comments.push({ text, anchor, })
        }
        i = j + 1
        continue
      }
      i = i + 1
      continue
    }
    let start = i + 1
    let opening_length = mbt_fence_length(fence)
    let mut close = -1
    let mut j = start
    while j < lines.length() {
      let candidate = mbt_trim(lines[j])
      if mbt_fence_length(candidate) >= opening_length {
        let rest = mbt_trim(candidate[opening_length:].to_owned())
        if rest == "" {
          close = j
          break
        }
      }
      j = j + 1
    }
    if close < 0 {
      return Err("mbt_fence_unclosed_line:" + (i + 1).to_string())
    }
    match mbt_fence_kind(lines[i]) {
      None =>
        // 非 MoonBit fence 是普通 Markdown 内容：整块跳过，避免块内文字
        // 意外被解释成嵌套 MoonBit fence 或视觉声明。
        i = close + 1
      Some(kind) => {
        let mut marker : String? = None
        if i > body_start {
          marker = mbt_marker_id(lines[i - 1])
        }
        let visual = kind == "mbt" && marker is Some(_)
        let block : MbtCodeBlock = {
          kind,
          text: mbt_join(lines, start, close),
          start_line: start + 1,
          end_line: close,
          artboard_id: marker,
          visual,
        }
        blocks.push(block)
        if visual {
          visual_blocks.push(block)
        }
        i = close + 1
      }
    }
  }
  if title == "" {
    title = "MoonViz 文档"
  }
  Ok({
    source: text,
    front_matter: front,
    title,
    revision,
    entry,
    theme,
    blocks,
    visual_blocks,
    comments,
    extra_front_matter: mbt_extra_front_matter(front),
  })
}

///|
pub fn MbtDocument::visual_count(self : MbtDocument) -> Int32 {
  self.visual_blocks.length()
}

///|
pub fn MbtDocument::block_kind_counts(self : MbtDocument) -> String {
  let mut mbt = 0
  let mut check = 0
  let mut nocheck = 0
  let mut moonbit = 0
  for b in self.blocks.iter() {
    match b.kind {
      "mbt" => mbt = mbt + 1
      "mbt check" => check = check + 1
      "mbt nocheck" => nocheck = nocheck + 1
      "moonbit" => moonbit = moonbit + 1
      _ => ()
    }
  }
  "{\"mbt\":" +
  mbt.to_string() +
  ",\"mbt_check\":" +
  check.to_string() +
  ",\"mbt_nocheck\":" +
  nocheck.to_string() +
  ",\"moonbit\":" +
  moonbit.to_string() +
  "}"
}

///|
pub(all) struct MbtProject {
  project : @core.Project
  document : MbtDocument
  entry : String
}

///|
/// 括号平衡增量，扫描规则与 decltext 的 split_params 一致：引号内的
/// `,()` 不计数，`\x` 转义序列整体跳过。否则节点文本含单个不配对括号
/// （decl_escape 转义为 `\(`）时会被误计数，多行语句归并提前断句或永不
/// 归并，引擎导出的 canonical .mbt.md 自己都无法重载。
fn mbt_paren_delta(line : String) -> Int32 {
  let mut delta = 0
  let mut in_quotes = false
  let mut esc = false
  for c in line.iter() {
    if esc {
      esc = false
      continue
    }
    match c {
      '\\' if in_quotes => esc = true
      '"' => in_quotes = !in_quotes
      '(' if !in_quotes => delta = delta + 1
      ')' if !in_quotes => delta = delta - 1
      _ => ()
    }
  }
  delta
}

///|
fn mbt_visual_line(line : String) -> Bool {
  mbt_has_prefix(line, "let page = @decl.prototype(") ||
  mbt_has_prefix(line, "page.set_layout(") ||
  mbt_has_prefix(line, "page.add(") ||
  mbt_has_prefix(line, "page.add_to(")
}

///|
/// 从一个已标记的 `mbt` visual block 中抽取受支持的声明 DSL。
///
/// visual block 本身是合法的 MoonBit 函数体；这里仅抽取 Moonviz 声明行，
/// 不执行其它 MoonBit 语句。多行 page.add(...) 在抽取时规范为单行。
fn mbt_visual_decl(block : MbtCodeBlock) -> Result[String, String] {
  let lines = mbt_lines(block.text)
  let out = StringBuilder()
  let mut i = 0
  let mut found = 0
  while i < lines.length() {
    let line = mbt_trim(lines[i])
    if !mbt_visual_line(line) {
      // 函数壳、MoonBit 的 top-level 分隔符、以及最终的 `page` 返回表达式
      // 只是单文件视觉声明的结构，不属于可执行的额外视觉逻辑。
      if line == "" ||
        mbt_has_prefix(line, "///|") ||
        mbt_has_prefix(line, "fn visual_") ||
        line == "page" ||
        line == "}" {
        i = i + 1
        continue
      }
      return Err(
        "not_renderable_visual_logic_line:" + (block.start_line + i).to_string(),
      )
    }
    let statement = StringBuilder()
    let mut balance = 0
    let mut started = false
    while i < lines.length() {
      let part = mbt_trim(lines[i])
      if part != "" {
        statement.write_string(part)
        balance = balance + mbt_paren_delta(part)
        started = true
      }
      i = i + 1
      if started && balance <= 0 {
        break
      }
    }
    let text = statement.to_string()
    if text == "" || balance != 0 {
      return Err(
        "not_renderable_visual_block_line:" + block.start_line.to_string(),
      )
    }
    out.write_string(text)
    out.write_char('\n')
    found = found + 1
  }
  if found == 0 {
    Err("not_renderable_visual_block_line:" + block.start_line.to_string())
  } else {
    Ok(out.to_string())
  }
}

///|
fn mbt_root_size(root : @core.Node) -> (Double, Double) {
  let width = match root.width {
    @core.Fixed(v) => v
    _ => 390.0
  }
  let height = match root.height {
    @core.Fixed(v) => v
    _ => 844.0
  }
  (width, height)
}

///|

///|
/// frontmatter `tokens:` 段解析：`  <role>: "<value>"` 两空格缩进键值对。
fn mbt_parse_token_overrides(front : String) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  let lines = mbt_lines(front)
  let mut in_tokens = false
  for raw in lines.iter() {
    let line = mbt_trim(raw)
    if mbt_has_prefix(line, "moonviz:") || mbt_has_prefix(line, "moonbit:") {
      in_tokens = false
    }
    if line == "tokens:" {
      in_tokens = true
      continue
    }
    if !in_tokens {
      continue
    }
    // 键值行：role: "#VALUE"（值可带引号）；遇到非缩进的其他段键则退出
    let colon = line.find(":")
    match colon {
      Some(idx) => {
        let key = mbt_trim(line[0:idx].to_owned())
        let mut value = mbt_trim(line[idx + 1:].to_owned())
        if value.length() >= 2 {
          let q = value[0:1].to_owned()
          if (q == "\"" || q == "'") &&
            value[value.length() - 1:].to_owned() == q {
            value = value[1:value.length() - 1].to_owned()
          }
        }
        if key != "" && value != "" && !key.contains(" ") {
          out.set(key, value)
        }
      }
      None => ()
    }
  }
  out
}

///|
fn mbt_parse_flows(front : String) -> Array[@core.FlowEdge] {
  let flows : Array[@core.FlowEdge] = []
  let lines = mbt_lines(front)
  let mut in_flows = false
  let mut from = ""
  let mut to = ""
  let mut trigger = ""
  let mut transition = ""
  for raw in lines.iter() {
    let line = mbt_trim(raw)
    if line == "flows:" {
      in_flows = true
      continue
    }
    if !in_flows {
      continue
    }
    if mbt_has_prefix(line, "- from:") {
      if from != "" && to != "" {
        flows.push({
          from,
          to,
          trigger: if trigger == "" {
            "tap"
          } else {
            trigger
          },
          transition: if transition == "" {
            "push"
          } else {
            transition
          },
        })
      }
      from = mbt_trim(line[7:].to_owned())
      to = ""
      trigger = ""
      transition = ""
    } else if mbt_has_prefix(line, "to:") {
      to = mbt_trim(line[3:].to_owned())
    } else if mbt_has_prefix(line, "trigger:") {
      trigger = mbt_trim(line[8:].to_owned())
    } else if mbt_has_prefix(line, "transition:") {
      transition = mbt_trim(line[11:].to_owned())
    } else if line != "" &&
      !mbt_has_prefix(line, "-") &&
      !mbt_has_prefix(line, " ") {
      in_flows = false
    }
  }
  if from != "" && to != "" {
    flows.push({
      from,
      to,
      trigger: if trigger == "" {
        "tap"
      } else {
        trigger
      },
      transition: if transition == "" {
        "push"
      } else {
        transition
      },
    })
  }
  flows
}

///|
pub fn mbt_validate_flows(project : @core.Project) -> Result[Unit, String] {
  for flow in project.flows.iter() {
    match (project.artboards.get(flow.from), project.artboards.get(flow.to)) {
      (Some(from), Some(_)) => {
        // 分板过渡：只认 Transition::name() 的七值（空 = 默认 push）
        match @core.normalize_transition(flow.transition) {
          Ok(_) => ()
          Err(e) => return Err("mbt_flow_" + e)
        }
        // trigger spec 走 core 的同一规范化：swipe_left / long_press:0.8 /
        // focus[:node] / scroll_end / keyboard_enter 合法；未知触发 Err
        let trigger = match @core.normalize_flow_trigger(flow.trigger) {
          Ok(t) => t
          Err(e) => return Err("mbt_flow_" + e)
        }
        // 节点级触发（tap:/focus:/blur:）必须指向存在的节点
        let node = if trigger.has_prefix("tap:") {
          Some(trigger[4:].to_owned())
        } else if trigger.has_prefix("focus:") {
          Some(trigger[6:].to_owned())
        } else if trigger.has_prefix("blur:") {
          Some(trigger[5:].to_owned())
        } else {
          None
        }
        match node {
          Some(node_id) =>
            if !from.doc.has(node_id) {
              return Err("mbt_flow_unknown_node:" + flow.from + ":" + node_id)
            }
          None => ()
        }
      }
      _ => return Err("mbt_flow_unknown_artboard:" + flow.from + ":" + flow.to)
    }
  }
  Ok(())
}

///|
/// 完整 `.mbt.md` → Moonviz Project。
///
/// 只消费显式 visual block；`mbt check`、`mbt nocheck`、`moonbit` 代码块不会
/// 生成画板。所有返回画布都是这份 MBT 文本的派生结果。
pub fn load_mbt_project(text : String) -> Result[MbtProject, String] {
  match scan_mbt(text) {
    Err(error) => Err(error)
    Ok(document) => {
      // 空态（issue #27）：零视觉块文档是合法初始态（空面板/占位文档），
      // 不再拒绝——空项目的 entry 允许为空，门与渲染对零画板是恒等操作。
      let project = @core.Project::new()
      project.doc_comments = document.comments
      project.extra_front_matter = document.extra_front_matter
      for block in document.visual_blocks.iter() {
        let artboard_id = match block.artboard_id {
          Some(id) => id
          None =>
            return Err(
              "mbt_visual_block_missing_id:" + block.start_line.to_string(),
            )
        }
        if project.artboards.contains(artboard_id) {
          return Err("mbt_duplicate_artboard:" + artboard_id)
        }
        let decl = match mbt_visual_decl(block) {
          Ok(value) => value
          Err(error) => return Err(error)
        }
        let prototype = match parse_decl(decl) {
          Ok(page) => page
          Err(error) =>
            return Err(
              "mbt_visual_parse_error:" +
              artboard_id +
              ":line:" +
              (block.start_line + error.line - 1).to_string() +
              ":" +
              error.message,
            )
        }
        let root = prototype.root
        let (width, height) = mbt_root_size(root)
        let built = prototype.build()
        // R4/R12：.mbt.md lenient 载入面与 Document::from_json 对齐——
        // Rect 非法 path 保留原串并写入 path_error（vec_path_validate 码）；
        // 非 Rect 丢弃 path；trim 空 / "none" 归一清空。
        mbt_normalize_loaded_paths(built)
        project.artboards.set(artboard_id, {
          id: artboard_id,
          name: root.name,
          width,
          height,
          doc: built,
        })
      }
      for flow in mbt_parse_flows(document.front_matter).iter() {
        project.flows.push(flow)
      }
      // 组件多态状态随节点名标记往返；内存表需在重建 Project 后回填，
      // 否则每次 load-mbt-b64 都会丢掉全部状态定义。
      for artboard_id in project.artboards.keys() {
        project.rebuild_node_states(artboard=artboard_id)
      }
      let entry = if document.entry != "" {
        document.entry
      } else if document.visual_blocks.length() > 0 {
        match document.visual_blocks[0].artboard_id {
          Some(id) => id
          None => ""
        }
      } else {
        ""
      }
      // 空态不校验 entry（issue #27）；有视觉块的文档仍强校验漂移。
      if document.visual_blocks.length() > 0 &&
        !project.artboards.contains(entry) {
        return Err("mbt_unknown_entry:" + entry)
      }
      project.revision = document.revision
      project.entry_board = entry
      if document.theme != "" {
        project.set_theme_tokens(document.theme)
      }
      // 令牌自定义覆盖最后叠加：它比主题更具体（设计者明确意图）
      let overrides = mbt_parse_token_overrides(document.front_matter)
      for role in overrides.keys() {
        match overrides.get(role) {
          Some(v) => {
            let _ = project.set_token(role, v)
          }
          None => ()
        }
      }
      match mbt_validate_flows(project) {
        Err(error) => Err(error)
        Ok(_) => Ok({ project, document, entry, })
      }
    }
  }
}

///|
/// 直接在 Project 上做门检查（不序列化、不渲染）：违规按 gate 分类，
/// 阻断项非空即 Err(mbt_gate_block:...)，放行则返回视觉债计数。
/// 会话路径（session_apply_agent/human）用它在已解析的 Project 上完成
/// 门检查——省掉「序列化→重解析」的三重往返（issue #6）。
pub fn project_gate_check(
  p : @core.Project,
  gate : @core.Gate,
) -> Result[Int32, String] {
  // issue #25-A3 / #26-A3：交互冲突硬门（仅 AgentGate）——同一节点多条
  // tap flow、可点热区相交（父子包含除外）→ 拒绝并给出定位。
  match gate {
    @core.AgentGate =>
      match p.qa_agent_conflicts() {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
    _ => ()
  }
  let mut debt_count = 0
  for artboard_id in p.artboards.keys() {
    match p.artboards.get(artboard_id) {
      None => ()
      Some(artboard) => {
        let violations = @core.validate(artboard.doc)
        match @core.decide(gate, violations) {
          @core.Allow(debt) =>
            debt_count =
              debt_count + debt.length() + artboard.doc.path_debts().length()
          @core.Reject(blocking) =>
            match blocking.get(0) {
              Some(first) =>
                return Err(
                  "mbt_gate_block:" +
                  artboard_id +
                  ":" +
                  first.predicate.name() +
                  ":" +
                  first.node_id,
                )
              None => return Err("mbt_gate_block:" + artboard_id)
            }
        }
      }
    }
  }
  Ok(debt_count)
}

///|
/// 使用指定的双路线 Gate 校验由 MBT 编译出的所有画板。
/// 返回的人类 debt 数只描述当前 MBT 的视觉债；任何结构问题都会拒绝。
pub fn MbtProject::validate_for(
  self : MbtProject,
  gate : @core.Gate,
) -> Result[Int32, String] {
  let mut debt_count = 0
  for artboard_id in self.project.artboards.keys() {
    match self.project.artboards.get(artboard_id) {
      None => ()
      Some(artboard) => {
        let violations = @core.validate(artboard.doc)
        match @core.decide(gate, violations) {
          @core.Allow(debt) =>
            debt_count =
              debt_count + debt.length() + artboard.doc.path_debts().length()
          @core.Reject(blocking) =>
            match blocking.get(0) {
              Some(first) =>
                return Err(
                  "mbt_gate_block:" +
                  artboard_id +
                  ":" +
                  first.predicate.name() +
                  ":" +
                  first.node_id,
                )
              None => return Err("mbt_gate_block:" + artboard_id)
            }
        }
      }
    }
  }
  Ok(debt_count)
}

///|
/// 将既有 Project 投影为同一份 `.mbt.md` 的临时模型。
///
/// 模板/迁移只可通过这个入口进入 MBT 主链路；后续保存和渲染均从 to_mbt()
/// 生成的文本重新加载，Project 不会成为独立的持久事实源。
pub fn project_to_mbt(
  project : @core.Project,
  title~ : String = "MoonViz 文档",
  entry~ : String = "",
) -> Result[MbtProject, String] {
  let ids : Array[String] = []
  for id in project.artboards.keys() {
    ids.push(id)
  }
  // 空态（issue #27）：零画板项目合法——entry 允许为空，序列化产出
  // 带 frontmatter 的无视觉块文档，可再次 load 闭环。
  let actual_entry = if entry != "" {
    entry
  } else if project.entry_board != "" &&
    project.artboards.contains(project.entry_board) {
    project.entry_board
  } else if ids.length() > 0 {
    ids[0]
  } else {
    ""
  }
  if actual_entry != "" && !project.artboards.contains(actual_entry) {
    return Err("mbt_unknown_entry:" + actual_entry)
  }
  let document : MbtDocument = {
    source: "",
    front_matter: "",
    title,
    revision: if project.revision > 0 {
      project.revision
    } else {
      1
    },
    entry: actual_entry,
    theme: project.active_theme,
    blocks: [],
    visual_blocks: [],
    comments: project.doc_comments,
    extra_front_matter: project.extra_front_matter,
  }
  Ok({ project, document, entry: actual_entry, })
}

///|
fn mbt_yaml_list(
  out : StringBuilder,
  values : Array[String],
  indent : String,
) -> Unit {
  for value in values.iter() {
    out.write_string(indent + "- " + value + "\n")
  }
}

///|
fn mbt_function_name(id : String) -> String {
  "visual_" + id
}

///|
/// Moonviz Project → 单一 canonical `.mbt.md`。
///
/// 多画板被规范化为多个 `mbt` visual block；每个 block 都是有效 MoonBit
/// 函数，避免多个画板在同一文学化源码文件中重复定义顶层 `page` 变量。
pub fn MbtProject::to_mbt(self : MbtProject) -> String {
  let out = StringBuilder()
  out.write_string("---\n")
  out.write_string("moonbit:\n")
  out.write_string("  backend: native\n")
  out.write_string("  import:\n")
  out.write_string("    - path: moonviz/decl\n")
  out.write_string("      alias: decl\n")
  out.write_string("moonviz:\n")
  out.write_string("  format: visual-document\n")
  out.write_string("  revision: " + self.project.revision.to_string() + "\n")
  if self.project.active_theme != "" {
    out.write_string("  theme: " + self.project.active_theme + "\n")
  }
  match self.project.token_overrides {
    Some(ov) => {
      // 与默认值相同的覆盖不序列化：set 回默认即撤销自定义，
      // canonical 里不该留下 primary: "#4B6BFB" / motion.base: 240 这类
      // 恒真条目。motion.* 是数字（ms），按 `motion.base: 320` 免引号写出，
      // 与颜色角色的引号形态区分（解析端按前缀分流）。
      let default_tokens = @core.DesignTokens::default()
      let entries : Array[(String, String)] = []
      for role in ov.keys() {
        match ov.get(role) {
          Some(v) => {
            let is_default = if role.has_prefix("motion.") {
              let key = role[7:].to_owned()
              match default_tokens.motion.get(key) {
                Some(dv) =>
                  match @core.vec_number_parse(v) {
                    Some(parsed) => parsed == dv
                    None => false
                  }
                None => false
              }
            } else {
              match default_tokens.colors.get(role) {
                Some(dv) => v == dv
                None => false
              }
            }
            if !is_default {
              entries.push((role, v))
            }
          }
          None => ()
        }
      }
      if entries.length() > 0 {
        out.write_string("  tokens:\n")
        for entry in entries.iter() {
          let (role, v) = entry
          if role.has_prefix("motion.") {
            out.write_string("    " + role + ": " + v + "\n")
          } else {
            out.write_string("    " + role + ": \"" + v + "\"\n")
          }
        }
      }
    }
    None => ()
  }
  out.write_string("  title: " + self.document.title + "\n")
  let ids : Array[String] = []
  for id in self.project.artboards.keys() {
    ids.push(id)
  }
  // entry 画板可能已被 delete-artboard 移除：序列化悬空 entry 会让下一次
  // load 直接 mbt_unknown_entry，文档就此打不开。失效时重定向到首个剩余画板。
  let entry = if self.project.artboards.contains(self.entry) {
    self.entry
  } else if ids.length() > 0 {
    // 空项目无 id 可回退（issue #27）——entry 留空，parser 端视作空态。
    ids[0]
  } else {
    ""
  }
  if entry != "" {
    out.write_string("  entry: " + entry + "\n")
  }
  out.write_string("  artboards:\n")
  mbt_yaml_list(out, ids, "    ")
  if self.project.flows.length() > 0 {
    out.write_string("  flows:\n")
    for flow in self.project.flows.iter() {
      out.write_string("    - from: " + flow.from + "\n")
      out.write_string("      to: " + flow.to + "\n")
      out.write_string("      trigger: " + flow.trigger + "\n")
      // 默认 push 不写：旧文档字节稳定，只有显式分板过渡才落 frontmatter
      if flow.transition != "push" {
        out.write_string("      transition: " + flow.transition + "\n")
      }
    }
  }
  // issue #20：frontmatter 未知键原样回写——宿主扩展通道（如
  // deepdesign_ink / extra_section）不因引擎写路径而丢失。
  for line in self.document.extra_front_matter.iter() {
    out.write_string(line + "\n")
  }
  out.write_string("---\n\n")
  out.write_string("# " + self.document.title + "\n\n")
  out.write_string(
    "这是一份 MoonBit `.mbt.md` 视觉文档。人类画布操作与 Agent 修改都必须回写到本文件；Moonviz 只从本文件重新构建和渲染画布。\n\n",
  )
  for id in ids.iter() {
    match self.project.artboards.get(id) {
      None => ()
      Some(artboard) => {
        // 宿主批注透传（issue #20）：锚定本板的注释写在本板节之前（保序）。
        // 锚匹配 id 或 name（canonical 节标题写 name）；两者都对不上视为
        // 已失锚（板被删/改名），随文档级注释写文末，原文不丢。
        for cm in self.document.comments.iter() {
          match cm.anchor {
            Some(ab) =>
              if ab == id || ab == artboard.name {
                out.write_string(cm.text + "\n\n")
              } else {
                ()
              }
            None => ()
          }
        }
        // 序列化前把根节点名对齐 ArtboardMeta.name，否则 from_document 会
        // 永远输出 Document::new 的默认名「画布」，canonical 往返丢失真实名。
        let proto = from_document(artboard.doc)
        proto.root = { ..proto.root, name: artboard.name, }
        let declaration = proto.to_decl_text()
        let function_name = mbt_function_name(id)
        // debt 快照：HumanGate 允许视觉债落盘，验收断言必须反映被接受的
        // 状态而不是硬编码 0，否则带债文档自带的 mbt check 在 moon test 下自败。
        let violations = @core.validate(artboard.doc).length()
        out.write_string("## " + artboard.name + "\n\n")
        out.write_string("<!-- moonviz:artboard " + id + " -->\n")
        out.write_string("```mbt\n")
        out.write_string("///| @moonviz:visual " + id + "\n")
        out.write_string("fn " + function_name + "() -> @decl.Prototype {\n")
        for line in mbt_lines(declaration).iter() {
          if line != "" {
            out.write_string("  " + line + "\n")
          }
        }
        out.write_string("  page\n")
        out.write_string("}\n")
        out.write_string("```\n\n")
        out.write_string("```mbt check\n")
        out.write_string("test \"" + id + " visual declaration\" {\n")
        for line in mbt_lines(declaration).iter() {
          if line != "" {
            out.write_string("  " + line + "\n")
          }
        }
        out.write_string("  assert_eq(page.check().length(), \{violations})\n")
        out.write_string("  assert_true(page.render().contains(\"<svg\"))\n")
        out.write_string("}\n")
        out.write_string("```\n\n")
      }
    }
  }
  // 文档级注释（无锚 / 锚定板已失）写文末（issue #20）
  for cm in self.document.comments.iter() {
    let anchored_live = match cm.anchor {
      None => false
      Some(ab) => {
        let mut live = false
        for id2 in ids.iter() {
          match self.project.artboards.get(id2) {
            Some(a) => if ab == id2 || ab == a.name { live = true }
            None => ()
          }
        }
        live
      }
    }
    if !anchored_live {
      out.write_string(cm.text + "\n\n")
    }
  }
  out.to_string()
}

///|

///|
/// 从当前临时 Project 写出 canonical MBT 后重新载入，再按指定 Gate 渲染。
///
/// 该方法是两条路线的提交边界：画布永远不会从操作后的内存 Project 直接
/// 渲染，必须先把变更落到唯一 `.mbt.md` 文本，再从文本重建。
pub fn MbtProject::commit_and_render(
  self : MbtProject,
  gate : @core.Gate,
) -> Result[String, String] {
  let canonical = self.to_mbt()
  match load_mbt_project(canonical) {
    Err(error) => Err(error)
    Ok(reloaded) =>
      match reloaded.validate_for(gate) {
        Err(error) => Err(error)
        Ok(debt) => {
          let rendered = reloaded.render_json()
          // R1：path_debt 数组按 project.artboards.keys 顺序串联各板
          // doc.path_debts()；path_debt_count = 数组长度；信封 debt 为
          // validate_for 返回的合并总数（基础 gate debt + path 债务）。
          let path_items : Array[String] = []
          for ab_id in reloaded.project.artboards.keys() {
            match reloaded.project.artboards.get(ab_id) {
              None => ()
              Some(ab) =>
                for d in ab.doc.path_debts().iter() {
                  path_items.push(
                    "{\"node\":\"" +
                    @core.json_escape(d.node_id) +
                    "\",\"error\":\"" +
                    @core.json_escape(d.error) +
                    "\"}",
                  )
                }
            }
          }
          let path_debt_json = "[" + path_items.join(",") + "]"
          let path_debt_count = path_items.length()
          Ok(
            "{\"ok\":true,\"debt\":" +
            debt.to_string() +
            ",\"path_debt\":" +
            path_debt_json +
            ",\"path_debt_count\":" +
            path_debt_count.to_string() +
            "," +
            rendered[11:].to_owned(),
          )
        }
      }
  }
}

///|

///|
/// 单板渲染对象（issue #28 增量快照的复用单元）：{id,name,width,height,
/// nodes,svg} 的 JSON 文本；板不存在或渲染失败返回 None。
pub fn MbtProject::render_board_json(self : MbtProject, id : String) -> String? {
  match (self.project.artboards.get(id), self.project.export_svg(artboard=id)) {
    (Some(artboard), Ok(svg)) => {
      let nodes = match self.project.query_nodes(artboard=id) {
        Ok(json) => json
        Err(_) => "[]"
      }
      Some(
        "{\"id\":\"" +
        @core.json_escape(id) +
        "\",\"name\":\"" +
        @core.json_escape(artboard.name) +
        "\",\"width\":" +
        artboard.width.to_string() +
        ",\"height\":" +
        artboard.height.to_string() +
        ",\"nodes\":" +
        nodes +
        ",\"svg\":\"" +
        @core.json_escape(svg) +
        "\"}",
      )
    }
    _ => None
  }
}

///|
pub fn MbtProject::render_json(self : MbtProject) -> String {
  let artboards : Array[String] = []
  for id in self.project.artboards.keys() {
    match self.render_board_json(id) {
      Some(board_json) => artboards.push(board_json)
      None => ()
    }
  }
  let out = StringBuilder()
  out.write_string(
    "{\"ok\":true,\"entry\":\"" + @core.json_escape(self.entry) + "\",",
  )
  out.write_string("\"revision\":" + self.project.revision.to_string() + ",")
  out.write_string("\"blockKinds\":" + self.document.block_kind_counts() + ",")
  out.write_string("\"flows\":" + self.project.flow_json() + ",")
  out.write_string(
    "\"mbt\":\"" +
    @core.json_escape(
      if self.document.source != "" {
        self.document.source
      } else {
        self.to_mbt()
      },
    ) +
    "\",\"artboards\":[",
  )
  for i in 0..<artboards.length() {
    if i > 0 {
      out.write_string(",")
    }
    out.write_string(artboards[i])
  }
  out.write_string("]}")
  out.to_string()
}

///|
/// 行首空格数（frontmatter 缩进判定用；仅 ASCII 空格）。
fn mbt_indent(s : String) -> Int32 {
  let mut i = 0
  for c in s.iter() {
    if c == ' ' {
      i = i + 1
    } else {
      break
    }
  }
  i
}

///|
/// 取冒号前的键名（trim 后）；无冒号返回整行 trim 结果。
fn mbt_key_before_colon(s : String) -> String {
  let mut key = ""
  for c in s.iter() {
    if c == ':' {
      break
    }
    key = key + "\{c}"
  }
  mbt_trim(key)
}

///|
/// issue #20：frontmatter 未知键透传。
///
/// 引擎权威字段（`moonbit:` 段整体、`moonviz:` 下的 format/revision/
/// title/entry/artboards/theme/tokens/flows）由 canonical 再生；其余键
/// （顶层未知键如 `extra_section`、moonviz 未知子键如 `deepdesign_ink`）
/// 连同其缩进负载原样收集返回——写路径据此回写，注释通道之外的宿主
/// 文档级数据由此具备持久化通道。
fn mbt_extra_front_matter(front : String) -> Array[String] {
  let out : Array[String] = []
  let known_sub = [
    "format", "revision", "title", "entry", "artboards", "theme", "tokens", "flows",
  ]
  // mode: 0=顶层 1=moonbit 段（整段再生，跳过） 2=moonviz 已知子键负载（跳过）
  //       3=顶层未知键负载（透传） 4=moonviz 未知子键负载（透传）
  let mut mode = 0
  for raw in mbt_lines(front).iter() {
    let trimmed = mbt_trim(raw)
    if trimmed == "" {
      if mode == 3 || mode == 4 {
        out.push(raw)
      }
      continue
    }
    let indent = mbt_indent(raw)
    if indent == 0 {
      if mbt_has_prefix(trimmed, "moonbit:") {
        mode = 1
      } else if mbt_has_prefix(trimmed, "moonviz:") {
        mode = 2
      } else {
        out.push(raw)
        mode = 3
      }
      continue
    }
    if mode == 2 || mode == 4 {
      if indent == 2 && !mbt_has_prefix(trimmed, "- ") {
        let key = mbt_key_before_colon(trimmed)
        let mut known = false
        for k in known_sub.iter() {
          if k == key {
            known = true
          }
        }
        if known {
          mode = 2
        } else {
          out.push(raw)
          mode = 4
        }
      } else if mode == 4 {
        out.push(raw)
      }
      continue
    }
    if mode == 3 {
      out.push(raw)
    }
  }
  out
}

///|
/// `.mbt.md` 载入面 path 归一（lenient，R4/R12）：
/// - trim 空或 `"none"`：清空 path 与 frame/path_error
/// - 非 Rect 携带 path：丢弃 path（与 `Document::from_json` 一致）
/// - Rect 非空 path：经 `vec_path_validate` 写 `path_error`（合法为 `""`）
fn mbt_normalize_loaded_paths(doc : @core.Document) -> Unit {
  for id in doc.nodes.keys() {
    match doc.nodes.get(id) {
      None => ()
      Some(n) => {
        let t = n.style.path.trim().to_owned()
        let cleared = t == "" || t == "none"
        let is_rect = match n.kind {
          @core.Rect => true
          _ => false
        }
        if cleared || !is_rect {
          doc.nodes.set(id, {
            ..n,
            style: {
              ..n.style,
              path: "",
              path_frame_w: 0.0,
              path_frame_h: 0.0,
              path_error: "",
            },
          })
        } else {
          let err = match @core.vec_path_validate(n.style.path) {
            Ok(_) => ""
            Err(e) => e
          }
          doc.nodes.set(id, {
            ..n,
            style: { ..n.style, path_error: err },
          })
        }
      }
      _ => ()
    }
  }
}
