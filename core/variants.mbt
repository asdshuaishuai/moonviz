///|
/// 变体探索：Agent 并行尝试多个设计方案，评审后选最优。
///
/// 设计师的工作流是"做几版然后挑最好的"。
/// Agent 的等价体验：`fork_variants(project, base, ["v1","v2","v3"])`
/// → 引擎为每个变体创建独立的画板分支
/// → Agent 分别修改每个变体
/// → `score_variants(project)` 对所有画板跑 lint + 谓词 + 对齐建议
/// → Agent 据此选出最优方案并合并
pub(all) struct VariantScore {
  artboard : String
  violations : Int32 // 不崩谓词违规数
  lint_issues : Int32 // 设计 lint 问题数
  alignment_hints : Int32 // 对齐建议数
  node_count : Int32
  score : Int32 // 综合评分（越高越好）
}

///|
/// 从基础画板 fork 出多个变体（原子：先全部校验再创建）。
///
/// - 名字经 `sanitize_id` 归一为画板 id；重复/已存在画板返回 `variant_exists:<name>`
/// - 整棵节点树按父子关系深拷贝（`Document::clone`），并重建节点名里的状态标记
/// - 任一名字非法/冲突时项目零变更（不在失败前留下半个变体）
pub fn Project::fork_variants(
  self : Project,
  base~ : String,
  names~ : Array[String],
) -> Result[String, String] {
  match self.artboards.get(base) {
    None => Err("unknown_artboard: \{base}")
    Some(base_ab) => {
      if names.length() == 0 {
        return Err("variant_names_empty")
      }
      // 预检：归一后的 id 不能为空、不能重复、不能撞已有画板
      let planned : Array[String] = []
      for name in names.iter() {
        let id = sanitize_id(name)
        if id == "" {
          return Err("variant_name_invalid: " + name)
        }
        if self.artboards.contains(id) {
          return Err("variant_exists: " + name)
        }
        for prev in planned.iter() {
          if prev == id {
            return Err("variant_duplicate: " + name)
          }
        }
        planned.push(id)
      }
      // 创建：每个变体都是基础画板的完整深拷贝
      for id in planned.iter() {
        let copied = base_ab.doc.clone()
        let copy : ArtboardMeta = {
          id,
          name: id,
          width: base_ab.width,
          height: base_ab.height,
          doc: copied,
        }
        self.artboards.set(id, copy)
        // 节点名里的 [state:...] 标记随拷贝带过来，按新画板键重建状态表
        self.rebuild_node_states(artboard=id)
      }
      self.revision = self.revision + 1
      let created : Array[String] = []
      for id in planned.iter() {
        created.push("\"\{json_escape(id)}\"")
      }
      let j = jstr11(created)
      Ok("{\"ok\":true,\"base\":\"\{json_escape(base)}\",\"variants\":[\{j}]}")
    }
  }
}

///|
/// 对所有画板评分（violations 越少越好）。
/// 返回 JSON 数组（按 `artboards.keys()` 顺序），id 经 json_escape。
pub fn Project::score_variants(self : Project) -> String {
  let scores : Array[String] = []
  for id in self.artboards.keys() {
    match self.artboards.get(id) {
      Some(ab) => {
        let violations = validate(ab.doc).length()
        let lint_count = match self.lint(artboard=id) {
          Ok(json) => count_occurrences(json, "\"severity\"")
          Err(_) => 0
        }
        let align_count = match self.suggest_alignment(artboard=id) {
          Ok(json) => count_occurrences(json, "\"type\"")
          Err(_) => 0
        }
        let nodes = ab.doc.nodes.length() - 1 // 减 root
        // 评分：节点多（丰富）+ 违规少 + lint 少 = 高分
        let score = nodes * 10 -
          violations * 50 -
          lint_count * 10 -
          align_count * 5
        scores.push(
          "{\"artboard\":\"\{json_escape(id)}\",\"violations\":\{violations},\"lint\":\{lint_count},\"alignment_hints\":\{align_count},\"nodes\":\{nodes},\"score\":\{score}}",
        )
      }
      None => ()
    }
  }
  let j = jstr11(scores)
  "[\{j}]"
}

///|
/// 合并变体：把源画板的内容深度拷贝替换到目标画板（原子）。
///
/// - 源/目标同一画板返回 `same_artboard`
/// - 目标文档整体替换为源文档的 clone（不共享节点数组/子列表）
/// - 目标画板尺寸与源对齐；节点状态表按源文档名标记重建
pub fn Project::merge_variant(
  self : Project,
  source~ : String,
  target~ : String,
) -> Result[String, String] {
  if source == target {
    return Err("same_artboard: " + source)
  }
  match (self.artboards.get(source), self.artboards.get(target)) {
    (Some(src), Some(_tgt)) => {
      let merged_doc = src.doc.clone()
      self.artboards.set(target, {
        id: target,
        name: target,
        width: src.width,
        height: src.height,
        doc: merged_doc,
      })
      // 目标板旧状态全部作废，按拷贝过来的节点名标记重建
      self.purge_artboard_states(artboard=target)
      self.rebuild_node_states(artboard=target)
      if self.entry_board == source {
        self.entry_board = target
      }
      self.revision = self.revision + 1
      Ok(
        "{\"ok\":true,\"source\":\"\{json_escape(source)}\",\"target\":\"\{json_escape(target)}\"}",
      )
    }
    (None, _) => Err("unknown_artboard: " + source)
    (_, None) => Err("unknown_artboard: " + target)
  }
}

///|
fn count_occurrences(s : String, sub : String) -> Int32 {
  let mut count = 0
  let mut pos = 0
  let sub_len = sub.length()
  while pos < s.length() {
    match s[pos:].to_owned().find(sub) {
      Some(idx) => {
        count = count + 1
        pos = pos + idx + sub_len
      }
      None => break
    }
  }
  count
}

///|
fn jstr11(parts : Array[String]) -> String {
  let sb = StringBuilder()
  for i in 0..<parts.length() {
    if i > 0 {
      sb.write_string(",")
    }
    sb.write_string(parts[i])
  }
  sb.to_string()
}

// ---------------------------------------------------------------------------
// 变体边界（CLI / MCP / WASM 共用，单一实现）
// ---------------------------------------------------------------------------

///|
/// 变体命令的文本规格 → 调度结果（CLI 命令与 MCP 工具共用）：
/// - `fork <base> <name>[,<name>...]`（也接受空格分隔的多个名字）
/// - `score`
/// - `merge <source> <target>`
/// 语法错误返回 `{"ok":false,"error":"variant_usage: ..."}`；未知子命令
/// 返回 `unknown_variant_sub: <sub>`。
pub fn variants_command(p : Project, line : String) -> String {
  let parts : Array[String] = []
  for seg in line.split(" ") {
    let t = seg.trim().to_owned()
    if t != "" {
      parts.push(t)
    }
  }
  let sub = if parts.length() > 0 { parts[0] } else { "" }
  match sub {
    "fork" => {
      if parts.length() < 3 {
        return "{\"ok\":false,\"error\":\"variant_usage: fork <base> <name>[,<name>...]\"}"
      }
      let base = parts[1]
      let names : Array[String] = []
      for i in 2..<parts.length() {
        for n in parts[i].split(",").iter() {
          let name = n.trim().to_owned()
          if name != "" {
            names.push(name)
          }
        }
      }
      if names.length() == 0 {
        return "{\"ok\":false,\"error\":\"variant_usage: fork <base> <name>[,<name>...]\"}"
      }
      match p.fork_variants(base~, names~) {
        Ok(json) => json
        Err(e) => "{\"ok\":false,\"error\":\"\{json_escape(e)}\"}"
      }
    }
    "score" => "{\"ok\":true,\"scores\":" + p.score_variants() + "}"
    "merge" => {
      if parts.length() < 3 {
        return "{\"ok\":false,\"error\":\"variant_usage: merge <source> <target>\"}"
      }
      match p.merge_variant(source=parts[1], target=parts[2]) {
        Ok(json) => json
        Err(e) => "{\"ok\":false,\"error\":\"\{json_escape(e)}\"}"
      }
    }
    "" => "{\"ok\":false,\"error\":\"variant_usage: fork <base> <name>[,<name>...] | score | merge <source> <target>\"}"
    other =>
      "{\"ok\":false,\"error\":\"unknown_variant_sub: \{json_escape(other)}\"}"
  }
}
