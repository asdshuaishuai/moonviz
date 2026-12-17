/// 项目持久化：MoonViz Studio 文档格式（.mvz.json）。
///
/// 格式 = 多画板文档集合，每画板内嵌 Document::to_json 树。
/// 与 .mbt.md（声明文本）互为投影：save 存结构真相，export-decl 存声明视图。

///|
/// 整个项目序列化为 JSON（save 用）
pub fn Project::to_project_json(self : Project) -> String {
  let sb = StringBuilder()
  sb.write_string("{\"moonviz\":\"studio\",\"version\":4,\"artboards\":[")
  let mut first = true
  for id in self.artboards.keys() {
    match self.artboards.get(id) {
      Some(ab) => {
        if !first {
          sb.write_string(",")
        }
        first = false
        sb.write_string(
          "{\"id\":\"\{json_escape(ab.id)}\",\"name\":\"\{json_escape(ab.name)}\",\"width\":\{ab.width},\"height\":\{ab.height},\"doc\":\{ab.doc.to_json()}}",
        )
      }
      None => ()
    }
  }
  sb.write_string("],\"flows\":[")
  for i in 0..<self.flows.length() {
    if i > 0 {
      sb.write_string(",")
    }
    let f = self.flows[i]
    sb.write_string(
      "{\"from\":\"\{json_escape(f.from)}\",\"to\":\"\{json_escape(f.to)}\",\"trigger\":\"\{json_escape(f.trigger)}\",\"transition\":\"\{json_escape(f.transition)}\"}",
    )
  }
  sb.write_string("],\"entry_board\":\"\{json_escape(self.entry_board)}\",")
  sb.write_string("\"active_theme\":\"\{json_escape(self.active_theme)}\",")
  match self.token_overrides {
    Some(ov) => {
      sb.write_string("\"token_overrides\":{")
      let mut first_ov = true
      for k in ov.keys() {
        match ov.get(k) {
          Some(v) => {
            if !first_ov {
              sb.write_string(",")
            }
            first_ov = false
            sb.write_string(
              "\"\{json_escape(k)}\":\"\{json_escape(v)}\"",
            )
          }
          None => ()
        }
      }
      sb.write_string("},")
    }
    None => sb.write_string("\"token_overrides\":null,")
  }
  sb.write_string("\"tokens\":" + self.tokens.to_json() + ",")
  sb.write_string("\"design_spec\":\"\{json_escape(self.design_spec)}\",")
  sb.write_string("\"platform_spec\":\"\{json_escape(self.platform_spec)}\",")
  sb.write_string("\"doc_comments\":[")
  for i in 0..<self.doc_comments.length() {
    if i > 0 {
      sb.write_string(",")
    }
    let c = self.doc_comments[i]
    sb.write_string("{\"text\":\"\{json_escape(c.text)}\"")
    match c.anchor {
      Some(anchor) =>
        sb.write_string(",\"anchor\":\"\{json_escape(anchor)}\"}")
      None => sb.write_string(",\"anchor\":null}")
    }
  }
  sb.write_string("],\"extra_front_matter\":[")
  for i in 0..<self.extra_front_matter.length() {
    if i > 0 {
      sb.write_string(",")
    }
    sb.write_string("\"\{json_escape(self.extra_front_matter[i])}\"")
  }
  sb.write_string("],\"user_components\":[")
  let mut first_uc = true
  for uid in self.user_components.keys() {
    match self.user_components.get(uid) {
      Some(def) => {
        if !first_uc {
          sb.write_string(",")
        }
        first_uc = false
        sb.write_string(
          "{\"id\":\"\{json_escape(def.id)}\",\"description\":\"\{json_escape(def.description)}\",\"category\":\"\{json_escape(def.category)}\",\"params\":[",
        )
        for i in 0..<def.params.length() {
          if i > 0 {
            sb.write_string(",")
          }
          let p = def.params[i]
          sb.write_string(
            "{\"name\":\"\{json_escape(p.name)}\",\"kind\":\"\{json_escape(p.kind)}\",\"default_value\":\"\{json_escape(p.default_value)}\"}",
          )
        }
        sb.write_string("],\"variants\":{")
        let mut first_var = true
        for vk in def.variants.keys() {
          match def.variants.get(vk) {
            Some(vmap) => {
              if !first_var {
                sb.write_string(",")
              }
              first_var = false
              sb.write_string("\"\{json_escape(vk)}\":{")
              let mut first_param = true
              for pk in vmap.keys() {
                match vmap.get(pk) {
                  Some(pv) => {
                    if !first_param {
                      sb.write_string(",")
                    }
                    first_param = false
                    sb.write_string(
                      "\"\{json_escape(pk)}\":\"\{json_escape(pv)}\"",
                    )
                  }
                  None => ()
                }
              }
              sb.write_string("}")
            }
            None => ()
          }
        }
        sb.write_string("},\"default_variant\":\"\{json_escape(def.default_variant)}\",")
        sb.write_string("\"width\":\{def.width},\"height\":\{def.height},")
        sb.write_string("\"source\":\"\{json_escape(def.source)}\",")
        sb.write_string("\"doc\":" + def.doc.to_json() + "}")
      }
      None => ()
    }
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
/// 从项目 JSON 重建 Project（替换当前内容；load 用）
///
/// 事务模式（对齐 replace_with）：先全部解析进暂存表，全部成功才原子替换
/// 现有画板——单板失败不再被静默吞掉，也不会出现「项目已被清空才报错」
/// 的失败半态；任何 LoadErr 都汇总进 Err，现状保持不变。
pub fn Project::from_project_json(
  self : Project,
  text : String,
) -> Result[Unit, String] {
  let art_marker = "\"artboards\":["
  let arr_start = match text.find(art_marker) {
    Some(i) => i + art_marker.length() - 1 // 指向 '['
    None => return Err("missing_artboards")
  }
  let arr_end = array_end(text, arr_start)
  let staged : Map[String, ArtboardMeta] = Map([])
  let errors : Array[String] = []
  let body = if arr_end > arr_start + 1 {
    text[arr_start + 1:arr_end - 1].to_owned()
  } else {
    ""
  }
  let mut pos = 0
  let n = body.length()
  while pos < n {
    let obj_start = find_obj_start(body, pos)
    match obj_start {
      -1 => break
      os => {
        let end = skip_object2(body, os)
        if end <= os {
          break
        }
        let obj = body[os:end].to_owned()
        match load_one_artboard(obj) {
          LoadOk(id, meta) => staged.set(id, meta)
          LoadErr(e) => errors.push(e)
        }
        pos = end
      }
    }
  }
  if errors.length() > 0 {
    return Err("artboard_load_failed: " + jstr8(errors, "; "))
  } else if staged.length() == 0 {
    return Err("no_artboards_loaded")
  }
  // 解析顶层元数据（失败按缺省处理：artboards 仍可加载，兼容旧载荷）。
  let root = @json.parse(text, max_nesting_depth=2048) catch {
    _ => @json.Json::null()
  }
  let flows = parse_project_flows(root)
  let tokens_opt = parse_project_tokens(root)
  let overrides_opt = parse_project_overrides(root)
  let entries = parse_project_strings(root)
  let comments = parse_project_comments(root)
  let extras = parse_project_extra_front_matter(root)
  let user_comps = match parse_project_user_components(root) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  // 全部成功：原子替换
  let ids : Array[String] = []
  for k in self.artboards.keys() {
    ids.push(k)
  }
  for k in ids.iter() {
    self.artboards.remove(k)
  }
  for id in staged.keys() {
    match staged.get(id) {
      Some(meta) => self.artboards.set(id, meta)
      None => ()
    }
  }
  self.flows = flows
  self.entry_board = match entries.get("entry_board") {
    Some(v) => v
    None => ""
  }
  self.design_spec = match entries.get("design_spec") {
    Some(v) => v
    None => ""
  }
  self.platform_spec = match entries.get("platform_spec") {
    Some(v) => v
    None => ""
  }
  let active_theme = match entries.get("active_theme") {
    Some(v) => v
    None => ""
  }
  match tokens_opt {
    Some(t) => self.tokens = t
    None => {
      self.tokens = DesignTokens::default()
      if active_theme != "" {
        self.set_theme_tokens(active_theme)
      }
    }
  }
  self.active_theme = if active_theme != "" {
    active_theme
  } else {
    "light"
  }
  match overrides_opt {
    Some(ov) => {
      if ov.length() > 0 {
        self.token_overrides = Some(ov)
        if tokens_opt is None {
          apply_token_overrides(self.tokens, ov)
        }
      } else {
        self.token_overrides = None
      }
    }
    None => self.token_overrides = None
  }
  self.doc_comments = comments
  self.extra_front_matter = extras
  self.user_components = user_comps
  // 状态定义存于节点名标记：文档载入后由标记重建（此前 save/load 后
  // node_states 为空，运行时光态失效）。
  self.node_states = Map([])
  for id in self.artboards.keys() {
    self.rebuild_node_states(artboard=id)
  }
  self.revision = self.revision + 1
  Ok(())
}

///|
enum LoadOutcome {
  LoadOk(String, ArtboardMeta)
  LoadErr(String)
}

///|
fn load_one_artboard(obj : String) -> LoadOutcome {
  let id = jstr_field(obj, "id")
  let name = jstr_field(obj, "name")
  let w = jnum_field(obj, "width")
  let h = jnum_field(obj, "height")
  if id == "" {
    return LoadErr("missing_id")
  }
  // 提取 "doc":{...}
  let dm = "\"doc\":"
  let dpos = match obj.find(dm) {
    Some(i) => i + dm.length()
    None => return LoadErr("missing_doc")
  }
  let dstart = match find_obj_from(obj, dpos) {
    Some(i) => i
    None => return LoadErr("missing_doc_obj")
  }
  let dend = skip_object2(obj, dstart)
  let doc_json = obj[dstart:dend].to_owned()
  match Document::from_json(doc_json) {
    Ok(doc) => LoadOk(id, { id, name, width: w, height: h, doc, })
    Err(e) => LoadErr(e)
  }
}

///|
/// 提取 "key":"value" 的 value（已反转义）。
/// 不能用 find("\"") 找闭引号——value 内的 \" 会被误当结尾
/// （name `a"b` 被截成 `a\`）。pattern 末尾就是值的开引号，交给
/// doc_load 的完整 JSON 字符串解码器（\\ \" \uXXXX 等一并还原）。
fn jstr_field(obj : String, key : String) -> String {
  let pattern = "\"" + key + "\":\""
  match obj.find(pattern) {
    Some(i) => {
      let (value, _) = parse_string(obj, i + pattern.length() - 1)
      value
    }
    None => ""
  }
}

///|
/// 提取 "key":N 数值
fn jnum_field(obj : String, key : String) -> Double {
  let pattern = "\"" + key + "\":"
  match obj.find(pattern) {
    Some(i) => {
      let rest = obj[i + pattern.length():].to_owned()
      let mut num = 0.0
      let mut frac = 0.1
      let mut dot = false
      for c in rest.iter() {
        let code = c.to_int()
        if code >= 48 && code <= 57 {
          let d = (code - 48).to_double()
          if dot {
            num = num + d * frac
            frac = frac * 0.1
          } else {
            num = num * 10.0 + d
          }
        } else if code == 46 && !dot {
          dot = true
        } else {
          break
        }
      }
      num
    }
    None => 0.0
  }
}

///|
/// 从 from 起（含）找第一个 '{'
fn find_obj_from(s : String, from : Int32) -> Int32? {
  let n = s.length()
  let mut i = from
  while i < n {
    if char_at2(s, i) == "{" {
      return Some(i)
    }
    i = i + 1
  }
  None
}

///|
fn find_obj_start(s : String, from : Int32) -> Int32 {
  match find_obj_from(s, from) {
    Some(i) => i
    None => -1
  }
}

///|
/// 跳过完整对象文本（含字符串内转义），返回结束下标（不含）
fn skip_object2(s : String, start : Int32) -> Int32 {
  let mut depth = 0
  let mut pos = start
  let mut in_str = false
  let n = s.length()
  while pos < n {
    let c = char_at2(s, pos)
    if in_str {
      if c == "\\" {
        pos = pos + 2
        continue
      }
      if c == "\"" {
        in_str = false
      }
    } else if c == "\"" {
      in_str = true
    } else if c == "{" {
      depth = depth + 1
    } else if c == "}" {
      depth = depth - 1
      if depth == 0 {
        return pos + 1
      }
    }
    pos = pos + 1
  }
  n
}

///|
/// 从 start（指向 '['）匹配到对应 ']'，返回结束下标（不含）；字符串内
/// 的括号与转义不参与计数。
fn array_end(s : String, start : Int32) -> Int32 {
  let mut depth = 0
  let mut pos = start
  let mut in_str = false
  let n = s.length()
  while pos < n {
    let c = char_at2(s, pos)
    if in_str {
      if c == "\\" {
        pos = pos + 2
        continue
      }
      if c == "\"" {
        in_str = false
      }
    } else if c == "\"" {
      in_str = true
    } else if c == "[" {
      depth = depth + 1
    } else if c == "]" {
      depth = depth - 1
      if depth == 0 {
        return pos + 1
      }
    }
    pos = pos + 1
  }
  n
}

///|
fn parse_project_flows(root : @json.Json) -> Array[FlowEdge] {
  let out : Array[FlowEdge] = []
  match root.value("flows") {
    Some(v) =>
      match v.as_array() {
        Some(arr) =>
          for item in arr.iter() {
            match item.as_object() {
              Some(_) => {
                let from = proj_json_str(item, "from")
                let to = proj_json_str(item, "to")
                if from != "" && to != "" {
                  let trigger = proj_json_str(item, "trigger")
                  let transition = proj_json_str(item, "transition")
                  out.push({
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
              }
              None => ()
            }
          }
        None => ()
      }
    None => ()
  }
  out
}

///|
fn proj_json_str(j : @json.Json, key : String) -> String {
  match j.value(key) {
    Some(v) =>
      match v.as_string() {
        Some(s) => s
        None => ""
      }
    None => ""
  }
}

///|
fn proj_json_map_str(obj : @json.Json, key : String) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  match obj.value(key) {
    Some(v) =>
      match v.as_array() {
        Some(arr) =>
          for item in arr.iter() {
            let k = proj_json_str(item, "k")
            if k != "" {
              match item.value("v") {
                Some(x) =>
                  match x.as_string() {
                    Some(s) => out.set(k, s)
                    None => ()
                  }
                None => ()
              }
            }
          }
        None => ()
      }
    None => ()
  }
  out
}

///|
fn proj_json_map_num(obj : @json.Json, key : String) -> Map[String, Double] {
  let out : Map[String, Double] = Map([])
  match obj.value(key) {
    Some(v) =>
      match v.as_array() {
        Some(arr) =>
          for item in arr.iter() {
            let k = proj_json_str(item, "k")
            if k != "" {
              match item.value("v") {
                Some(x) =>
                  match x.as_number() {
                    Some(num) => out.set(k, num)
                    None => ()
                  }
                None => ()
              }
            }
          }
        None => ()
      }
    None => ()
  }
  out
}

///|
fn parse_project_tokens(root : @json.Json) -> DesignTokens? {
  match root.value("tokens") {
    Some(v) =>
      match v.as_object() {
        Some(_) => {
          let t : DesignTokens = {
            colors: proj_json_map_str(v, "colors"),
            spacing: proj_json_map_num(v, "spacing"),
            radii: proj_json_map_num(v, "radii"),
            typography: proj_json_map_num(v, "typography"),
            motion: proj_json_map_num(v, "motion"),
          }
          Some(t)
        }
        None => None
      }
    None => None
  }
}

///|
fn parse_project_overrides(root : @json.Json) -> Map[String, String]? {
  match root.value("token_overrides") {
    Some(v) =>
      match v.as_object() {
        Some(_) => {
          let out : Map[String, String] = Map([])
          for k in v.as_object().unwrap().keys() {
            match v.as_object().unwrap().get(k) {
              Some(x) =>
                match x.as_string() {
                  Some(s) => out.set(k, s)
                  None =>
                    match x.as_number() {
                      Some(n) => out.set(k, proj_num_text(n))
                      None => ()
                    }
                }
              None => ()
            }
          }
          Some(out)
        }
        None => Some(Map([]))
      }
    None => None
  }
}

///|
fn proj_num_text(n : Double) -> String {
  if n == n.floor() && n >= -9007199254740992.0 &&
    n <= 9007199254740992.0 {
    n.to_int().to_string()
  } else {
    n.to_string()
  }
}

///|
fn apply_token_overrides(tokens : DesignTokens, ov : Map[String, String]) -> Unit {
  for role in ov.keys() {
    match ov.get(role) {
      Some(v) =>
        if role.has_prefix("motion.") {
          let key = role[7:].to_owned()
          // R2：严格整串；非法 legacy 覆盖 token 丢弃（不前缀落值）
          match vec_number_parse(v) {
            Some(ms) => if ms > 0.0 { tokens.motion.set(key, ms) }
            None => ()
          }
        } else {
          tokens.colors.set(role, v)
        }
      None => ()
    }
  }
}

///|
fn parse_project_strings(root : @json.Json) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  for key in ["entry_board", "active_theme", "design_spec", "platform_spec"] {
    match root.value(key) {
      Some(v) =>
        match v.as_string() {
          Some(s) => out.set(key, s)
          None => ()
        }
      None => ()
    }
  }
  out
}

///|
fn parse_project_comments(root : @json.Json) -> Array[DocComment] {
  let out : Array[DocComment] = []
  match root.value("doc_comments") {
    Some(v) =>
      match v.as_array() {
        Some(arr) =>
          for item in arr.iter() {
            let text = proj_json_str(item, "text")
            if text != "" {
              let anchor = match item.value("anchor") {
                Some(a) =>
                  match a.as_string() {
                    Some(s) => Some(s)
                    None => None
                  }
                None => None
              }
              out.push({ text, anchor, })
            }
          }
        None => ()
      }
    None => ()
  }
  out
}

///|
fn parse_project_extra_front_matter(root : @json.Json) -> Array[String] {
  let out : Array[String] = []
  match root.value("extra_front_matter") {
    Some(v) =>
      match v.as_array() {
        Some(arr) =>
          for item in arr.iter() {
            match item.as_string() {
              Some(s) => out.push(s)
              None => ()
            }
          }
        None => ()
      }
    None => ()
  }
  out
}

///|
/// 用户组件表：完整结构 + 声明源码一起往返。用户组件是项目内容的一部分，
/// 只存在内存会让 save/load 后 place/list-components 静默失效。
fn parse_project_user_components(
  root : @json.Json,
) -> Result[Map[String, UserComponentDef], String] {
  let out : Map[String, UserComponentDef] = Map([])
  match root.value("user_components") {
    None => Ok(out)
    Some(v) =>
      match v.as_array() {
        None => Err("user_components_not_array")
        Some(arr) => {
          for item in arr.iter() {
            let id = proj_json_str(item, "id")
            if id == "" {
              return Err("user_component_missing_id")
            }
            let params : Array[UserParam] = []
            match item.value("params") {
              Some(pv) =>
                match pv.as_array() {
                  Some(parr) =>
                    for p in parr.iter() {
                      let name = proj_json_str(p, "name")
                      if name == "" {
                        return Err("user_component_param_missing_name: " + id)
                      }
                      params.push({
                        name,
                        kind: proj_json_str(p, "kind"),
                        default_value: proj_json_str(p, "default_value"),
                      })
                    }
                  None => return Err("user_component_params_not_array: " + id)
                }
              None => ()
            }
            let variants : Map[String, Map[String, String]] = Map([])
            match item.value("variants") {
              Some(vv) =>
                match vv.as_object() {
                  Some(vobj) =>
                    for vk in vobj.keys() {
                      let vmap : Map[String, String] = Map([])
                      match vobj.get(vk) {
                        Some(vo) =>
                          match vo.as_object() {
                            Some(pobj) =>
                              for pk in pobj.keys() {
                                match pobj.get(pk) {
                                  Some(x) =>
                                    match x.as_string() {
                                      Some(s) => vmap.set(pk, s)
                                      None => ()
                                    }
                                  None => ()
                                }
                              }
                            None =>
                              return Err(
                                "user_component_variant_not_object: " + id + "/" + vk,
                              )
                          }
                        None => ()
                      }
                      variants.set(vk, vmap)
                    }
                  None => return Err("user_component_variants_not_object: " + id)
                }
              None => ()
            }
            let width = match item.value("width") {
              Some(x) =>
                match x.as_number() {
                  Some(n) => n
                  None => 0.0
                }
              None => 0.0
            }
            let height = match item.value("height") {
              Some(x) =>
                match x.as_number() {
                  Some(n) => n
                  None => 0.0
                }
              None => 0.0
            }
            let doc = match item.value("doc") {
              Some(dv) =>
                match dv.as_object() {
                  Some(_) =>
                    match Document::from_json(dv.stringify()) {
                      Ok(d) => d
                      Err(e) => return Err("user_component_doc_failed: " + id + ": " + e)
                    }
                  None => return Err("user_component_doc_not_object: " + id)
                }
              None => return Err("user_component_missing_doc: " + id)
            }
            let default_variant = proj_json_str(item, "default_variant")
            out.set(id, {
              id,
              description: proj_json_str(item, "description"),
              category: proj_json_str(item, "category"),
              params,
              variants,
              default_variant: if default_variant == "" {
                "default"
              } else {
                default_variant
              },
              width,
              height,
              doc,
              source: proj_json_str(item, "source"),
            })
          }
          Ok(out)
        }
      }
  }
}

///|
/// 画板复制（Studio 的 ⌘D）：深拷贝文档并重命名
pub fn Project::duplicate_artboard(
  self : Project,
  src~ : String,
  new_name~ : String,
) -> Result[String, String] {
  match self.artboards.get(src) {
    None => Err("unknown_artboard: \{src}")
    Some(ab) => {
      if self.artboards.contains(new_name) {
        return Err("artboard_exists: \{new_name}")
      }
      let copied = ab.doc.clone()
      let copy : ArtboardMeta = {
        id: new_name,
        name: new_name,
        width: ab.width,
        height: ab.height,
        doc: copied,
      }
      self.artboards.set(new_name, copy)
      // 复制画板的节点名里带着 [state:...] 标记；状态表按画板复合键，
      // 必须从标记重建，否则复制板在内存/导出里没有状态。
      self.rebuild_node_states(artboard=new_name)
      self.revision = self.revision + 1
      Ok("{\"ok\":true,\"artboard\":\"\{new_name}\",\"from\":\"\{src}\"}")
    }
  }
}
