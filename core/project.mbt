///|
/// 多画板项目：真实原型有多个页面（登录→首页→详情→设置），
/// 画板之间有导航流（Flow），共享设计令牌与组件库。
pub(all) struct ArtboardMeta {
  id : String
  name : String
  width : Double
  height : Double
  mut doc : Document
}

///|
pub(all) struct FlowEdge {
  from : String // artboard id
  to : String
  /// 触发 spec（与 normalize_flow_trigger 同规）："tap:<node>" /
  /// "swipe_left" / "long_press:0.8" / "focus:<node>" / "scroll_end" /
  /// "keyboard_enter" 等
  trigger : String
  /// 分板过渡（Transition::name()）：push / pop / modal_present /
  /// modal_dismiss / sheet_present / fade / none。默认 "push"（不写
  /// frontmatter，旧文档字节稳定）
  transition : String
}

///|
pub(all) struct Project {
  mut artboards : Map[String, ArtboardMeta]
  mut flows : Array[FlowEdge]
  mut tokens : DesignTokens
  mut components : Map[String, ComponentDef]
  mut user_components : Map[String, UserComponentDef]
  /// 组件多态状态：node_id → 状态定义（default/pressed/disabled/… 的补丁集）。
  /// 存于节点名标记，会话内可变模型由此重建；作用于渲染前的节点变换。
  mut node_states : Map[String, ComponentStateDef]
  mut revision : Int32
  /// 令牌自定义覆盖（set_token 产生）：随 canonical MBT frontmatter
  /// `tokens:` 段往返；load 时在主题恢复后叠加应用。
  mut token_overrides : Map[String, String]?
  /// 当前主题名（light/dark/nord/…）：随 canonical MBT frontmatter 往返，
  /// 决定渲染层画布底色等 tokens 派生视觉。节点 fill 已是字面量，
  /// 由 apply_theme 的角色重着色负责，加载路径只恢复 tokens 不再重着色。
  mut active_theme : String
  /// 宿主批注透传（issue #20）：canonical 扫描时收集的非 moonviz 顶层
  /// HTML 注释。写路径再生 canonical 时原样回写；clone/replace_with 随行。
  mut doc_comments : Array[DocComment]
  /// frontmatter 未知键透传（issue #20 下半场）：canonical 扫描时收集的
  /// 非引擎权威键行（如顶层 extra_section / moonviz 下 deepdesign_ink），
  /// 写路径原样回写；clone/replace_with 随行。
  mut extra_front_matter : Array[String]
  /// issue #24：当前生效的 design spec（JSON 文本；空 = 未注入）。
  /// norms 的档位判定以 spec 为准（内置仅补 spec 未覆盖的项）。
  mut design_spec : String
  /// 统一设备类规范：`platform_class=...;standard=...` 的会话态存储。
  /// generate_from_doc 成功时写入；design_compliance 的 device 维度读取它。
  /// 不随 canonical MBT 序列化（文档自身携带逐设备类设计说明节）。
  mut platform_spec : String
  /// 入口画板：Sketch `isFlowHome` / MBT `entry:` 的运行时投影。
  /// 空 = 未声明（runtime 回退首板，norms 不做入口豁免）。
  mut entry_board : String
}

///|
/// 文档级宿主批注（issue #20）：引擎零语义，原文透传。
/// anchor 为其后最近的画板 id/name（None = 文档级，序列化在文末）。
pub(all) struct DocComment {
  text : String
  anchor : String?
}

///|
pub fn Project::new() -> Project {
  {
    artboards: Map([]),
    flows: [],
    tokens: DesignTokens::default(),
    components: builtin_components(),
    user_components: Map([]),
    node_states: Map([]),
    revision: 1,
    active_theme: "light",
    token_overrides: None,
    doc_comments: [],
    extra_front_matter: [],
    design_spec: "",
    platform_spec: "",
    entry_board: "",
  }
}

///|
/// 深拷贝当前项目状态（会话路径的失败回滚用：克隆上应用 op，通过门检
/// 查才 replace_with 回会话，apply 失败不污染会话）。
pub fn Project::clone(self : Project) -> Project {
  // 必须深拷贝：replace_with 是 Map 引用赋值，浅拷贝会与原 Project 共享
  // artboards 等容器——在克隆上的任何 op 会直接改到原体会话。
  let copy = Project::new()
  for k in self.artboards.keys() {
    match self.artboards.get(k) {
      Some(ab) =>
        copy.artboards.set(k, {
          id: ab.id,
          name: ab.name,
          width: ab.width,
          height: ab.height,
          doc: ab.doc.clone(),
        })
      None => ()
    }
  }
  for f in self.flows.iter() {
    copy.flows.push(f)
  }
  copy.tokens = DesignTokens::default()
  for role in self.tokens.colors.keys() {
    match self.tokens.colors.get(role) {
      Some(v) => copy.tokens.colors.set(role, v)
      None => ()
    }
  }
  for k in self.tokens.spacing.keys() {
    match self.tokens.spacing.get(k) {
      Some(v) => copy.tokens.spacing.set(k, v)
      None => ()
    }
  }
  for k in self.tokens.radii.keys() {
    match self.tokens.radii.get(k) {
      Some(v) => copy.tokens.radii.set(k, v)
      None => ()
    }
  }
  for k in self.tokens.typography.keys() {
    match self.tokens.typography.get(k) {
      Some(v) => copy.tokens.typography.set(k, v)
      None => ()
    }
  }
  for k in self.tokens.motion.keys() {
    match self.tokens.motion.get(k) {
      Some(v) => copy.tokens.motion.set(k, v)
      None => ()
    }
  }
  for cid in self.components.keys() {
    match self.components.get(cid) {
      Some(def) => copy.components.set(cid, def)
      None => ()
    }
  }
  for uid in self.user_components.keys() {
    match self.user_components.get(uid) {
      Some(def) => copy.user_components.set(uid, def)
      None => ()
    }
  }
  for nid in self.node_states.keys() {
    match self.node_states.get(nid) {
      // ComponentStateDef 值对象深拷贝：states Map 与 mut current 若共享，
      // 克隆上的 set-state op 会原地写穿原会话（别名污染）
      Some(def) => {
        let states_copy : Map[String, NodePatch] = Map([])
        for st in def.states.keys() {
          match def.states.get(st) {
            Some(patch) => states_copy.set(st, patch)
            None => ()
          }
        }
        copy.node_states.set(nid, {
          node_id: def.node_id,
          states: states_copy,
          current: def.current,
        })
      }
      None => ()
    }
  }
  copy.revision = self.revision
  copy.active_theme = self.active_theme
  match self.token_overrides {
    Some(ov) => {
      let ov_copy : Map[String, String] = Map([])
      for role in ov.keys() {
        match ov.get(role) {
          Some(v) => ov_copy.set(role, v)
          None => ()
        }
      }
      copy.token_overrides = Some(ov_copy)
    }
    None => copy.token_overrides = None
  }
  // 宿主批注随快照深拷贝（issue #20）：apply 失败回滚语义下，注释与
  // 文档状态同生共死——克隆上不带注释会让通过门检查的替换悄悄丢批注。
  copy.doc_comments = []
  for cm in self.doc_comments.iter() {
    copy.doc_comments.push({ text: cm.text, anchor: cm.anchor, })
  }
  copy.extra_front_matter = []
  for line in self.extra_front_matter.iter() {
    copy.extra_front_matter.push(line)
  }
  copy.design_spec = self.design_spec
  copy.platform_spec = self.platform_spec
  copy.entry_board = self.entry_board
  copy
}

///|
/// 用从唯一 MBT 源码重建的项目快照原子替换临时计算缓存。
///
/// Studio/CLI 不会持久化这个 Project；每次载入都应来自 `.mbt.md`，它只是
/// 当前命令批次内的可变计算模型。
pub fn Project::replace_with(self : Project, source : Project) -> Unit {
  self.artboards = source.artboards
  self.flows = source.flows
  self.tokens = source.tokens
  self.components = source.components
  // 会话级注册表同样必须随快照替换：漏掉它们会让 load 后重建的
  // 组件状态表与用户组件注册表凭空消失（前者是状态多态的行为来源）。
  self.user_components = source.user_components
  self.node_states = source.node_states
  self.revision = source.revision
  self.active_theme = source.active_theme
  self.token_overrides = source.token_overrides
  self.doc_comments = source.doc_comments
  self.extra_front_matter = source.extra_front_matter
  self.design_spec = source.design_spec
  self.platform_spec = source.platform_spec
  self.entry_board = source.entry_board
}

// ---------------------------------------------------------------------------
// 画板管理
// ---------------------------------------------------------------------------

///|
pub fn Project::create_artboard(
  self : Project,
  name~ : String,
  width~ : Double = 390.0,
  height~ : Double = 844.0,
) -> String {
  let id = sanitize_id(name)
  let doc = Document::new({ width, height, })
  self.artboards.set(id, { id, name, width, height, doc, })
  self.revision = self.revision + 1
  id
}

///|
/// 在画板上放置组件实例

///|
/// place 后尺寸直设（issue #18）：AgentGate 在最终 bbox 上评估，消除
/// 「默认尺寸 place → update 修正」的中间态拒绝（真实 LLM run 111 次
/// 拒绝的主根因）。w/h ≤ 0 表示不覆盖（沿用组件默认尺寸）。
/// 返回应用尺寸后的节点副本（不触碰文档；R4 原子 place 在提交前调用）。
fn apply_place_size_node(n : Node, w : Double, h : Double) -> Node {
  if w > 0.0 || h > 0.0 {
    {
      ..n,
      width: if w > 0.0 {
        Fixed(w)
      } else {
        n.width
      },
      height: if h > 0.0 {
        Fixed(h)
      } else {
        n.height
      },
    }
  } else {
    n
  }
}

///|
pub fn Project::place_component(
  self : Project,
  artboard~ : String,
  component_id~ : String,
  instance_id~ : String,
  variant~ : String = "",
  parent_id~ : String = "",
  x~ : Double = 0.0,
  y~ : Double = 0.0,
  w~ : Double = 0.0,
  h~ : Double = 0.0,
  args~ : Map[String, String] = Map([]),
) -> Result[String, String] {
  match self.artboards.get(artboard) {
    None => Err("unknown_artboard: \{artboard}")
    Some(ab) =>
      // 用户组件优先：自定义组件与内置同权，同名时自定义遮蔽内置
      match self.user_components.get(component_id) {
        Some(udef) =>
          match
            place_user_component(
              ab.doc,
              udef,
              instance_id,
              variant~,
              args~,
              dx=x,
              dy=y,
            ) {
            Err(error) => Err(error)
            Ok(root_id) => {
              if w > 0.0 || h > 0.0 {
                let _ = ab.doc.update_node(root_id, fn(x) {
                  apply_place_size_node(x, w, h)
                })
              }
              self.revision = self.revision + 1
              // node 透传实例真实根节点 id（instance::<cid>）：
              // 调用方据此做 move/update/query（见 usercomp.mbt 的 id 命名契约）。
              Ok(
                "{\"ok\":true,\"op\":\"place\",\"node\":\"\{root_id}\",\"instance\":\"\{instance_id}\",\"component\":\"\{component_id}\",\"source\":\"user\",\"artboard\":\"\{artboard}\"}",
              )
            }
          }
        None =>
          match self.components.get(component_id) {
            None => Err("unknown_component: \{component_id}")
            Some(def) => {
              // 未知变体与用户组件路径同权报错（usercomp.mbt 同名检查）：
              // 拼写错误不再被静默回退吞掉
              let v = if variant == "" { def.default_variant } else { variant }
              if v != def.default_variant && def.variants.contains(v) == false {
                // 错误即文档（对齐 constrain 词表先例）：真实 run 里模型最常犯的是
                // 漏写 variant 槽——坐标串滑进变体槽（如 `place ab rect id 200 100`
                // 的 "200" 被当变体名），只回 `unknown_variant:200` 模型要再烧
                // 2-3 轮试错才摸到语法。消息就地携带合法变体与语法模板。
                let mut names = ""
                for k in def.variants.keys() {
                  names = names + k + " "
                }
                return Err(
                  "unknown_variant:\{v}（组件 \{component_id} 合法变体：\{names}默认：\{def.default_variant}）——place 语法：place <板> <组件> <id> [variant|-] [x] [y] [w] [h] [k=v...]，不需要变体时该槽写 -",
                )
              }
              let node = instantiate_component(
                def,
                instance_id,
                variant~,
                tokens=self.tokens,
              )
              // issue #29 + R4：内置组件 k=v 槽与尺寸/坐标在插入前完成全部
              // 校验与暂存，一次 insert_node 提交；任一失败零变更（不留下节点）。
              // 顺序敏感键先落：layout 必须先于 gap/justify/padding。
              let kv_patch : Array[(String, String)] = []
              let ordered : Array[String] = []
              for k in [
                "layout",
                "gap",
                "justify",
                "padding",
                "width_mode",
                "height_mode",
                "x_mode",
                "y_mode",
              ] {
                if args.contains(k) {
                  ordered.push(k)
                }
              }
              for k in args.keys() {
                if !args.contains(k) {
                  continue
                }
                let mut seen = false
                for o in ordered.iter() {
                  if o == k {
                    seen = true
                  }
                }
                if !seen {
                  ordered.push(k)
                }
              }
              for k in ordered.iter() {
                match args.get(k) {
                  Some(v) => kv_patch.push((k, v))
                  None => ()
                }
              }
              let safe_x = if x < 0.0 { 0.0 } else { x }
              let safe_y = if y < 0.0 { 0.0 } else { y }
              let staged = {
                ..apply_place_size_node(node, w, h),
                x: AlignStart(safe_x),
                y: AlignStart(safe_y),
              }
              let final_node = match
                self.validate_edit_kvs(
                  staged,
                  kv_patch,
                  unknown_prefix="place_unknown_key:",
                ) {
                Err(e) => return Err(e)
                Ok(n) => n
              }
              // R4：place 写入 path（非清空）时记录最终 Fixed 尺寸为 path_frame
              let final_has_path = edit_normalize_path(final_node.style.path) != ""
              let placed = if final_has_path &&
                final_node.style.path_frame_w == 0.0 &&
                final_node.style.path_frame_h == 0.0 {
                match (final_node.width, final_node.height) {
                  (Fixed(fw), Fixed(fh)) =>
                    if fw > 0.0 && fh > 0.0 {
                      {
                        ..final_node,
                        style: {
                          ..final_node.style,
                          path_frame_w: fw,
                          path_frame_h: fh,
                        },
                      }
                    } else {
                      final_node
                    }
                  _ => final_node
                }
              } else {
                final_node
              }
              // 同批 w/h（k=v）且同批写 path：validate_edit_kvs 已按最终尺寸
              // 写 frame；若 path 为继承自组件且没有同批 path 则上面补 frame。
              let pid = if parent_id == "" { "root" } else { parent_id }
              match pid {
                "root" =>
                  match ab.doc.insert_node(placed, "root") {
                    true => {
                      self.revision = self.revision + 1
                      Ok(
                        "{\"ok\":true,\"op\":\"place\",\"node\":\"\{instance_id}\",\"x\":\{safe_x},\"y\":\{safe_y},\"artboard\":\"\{artboard}\"}",
                      )
                    }
                    false => Err("duplicate_node: \{instance_id}")
                  }
                _ =>
                  match ab.doc.insert_node(placed, pid) {
                    true => {
                      self.revision = self.revision + 1
                      Ok(
                        "{\"ok\":true,\"op\":\"place\",\"node\":\"\{instance_id}\",\"x\":\{safe_x},\"y\":\{safe_y},\"parent\":\"\{pid}\"}",
                      )
                    }
                    false => Err("unknown_parent: \{pid}")
                  }
              }
            }
          }
      }
  }
}

///|
fn size_value(spec : SizeSpec, fallback : Double) -> Double {
  match spec {
    Fixed(v) => v
    _ => fallback
  }
}

///|
/// 删除画板：至少保留一个画板；同时清理引用该画板的交互流。
/// 节点随画板 doc 整体移除，无需逐个 delete。
pub fn Project::delete_artboard(
  self : Project,
  id~ : String,
) -> Result[String, String] {
  if self.artboards.length() <= 1 {
    return Err("cannot_delete_last_artboard")
  }
  match self.artboards.get(id) {
    None => Err("unknown_artboard: \{id}")
    Some(_) => {
      self.artboards.remove(id)
      self.purge_artboard_states(artboard=id)
      if self.entry_board == id {
        self.entry_board = ""
      }
      let kept : Array[FlowEdge] = self.flows.filter(f => {
        f.from != id && f.to != id
      })
      let removed_flows = self.flows.length() - kept.length()
      self.flows = kept
      self.revision = self.revision + 1
      Ok(
        "{\"ok\":true,\"op\":\"delete_artboard\",\"artboard\":\"\{id}\",\"flows_removed\":\{removed_flows}}",
      )
    }
  }
}

///|
fn max_coord(v : Double) -> Double {
  if v < 0.0 {
    0.0
  } else {
    v
  }
}

///|
fn clamp_coord(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

// ---------------------------------------------------------------------------
// 导航流
// ---------------------------------------------------------------------------

///|
pub fn Project::add_flow(
  self : Project,
  from~ : String,
  to~ : String,
  trigger~ : String = "tap",
  transition~ : String = "push",
) -> Unit {
  // 审查修复：canonical 含 flows 段——变更必须推进 revision 以失效
  // 会话级 canon_cache（否则新导航边不出现在 canonical 里）
  self.flows.push({ from, to, trigger, transition, })
  self.revision = self.revision + 1
}

///|

///|
/// 删除单条导航边（issue #12）：画错一条边不再需要整板删除重建。
/// trigger 写法与 add_flow 的调用约定对齐（"tap:<node>"）。
pub fn Project::remove_flow(
  self : Project,
  from~ : String,
  to~ : String,
  trigger~ : String,
) -> Result[Unit, String] {
  let before = self.flows.length()
  self.flows = self.flows.filter(fn(f) {
    !(f.from == from && f.to == to && f.trigger == trigger)
  })
  if self.flows.length() == before {
    Err("unknown_flow: \{from} -> \{to} (\{trigger})")
  } else {
    self.revision = self.revision + 1
    Ok(())
  }
}

///|
pub fn Project::flow_json(self : Project) -> String {
  let parts : Array[String] = []
  for e in self.flows.iter() {
    parts.push(
      "{\"from\":\"" +
      json_escape(e.from) +
      "\",\"to\":\"" +
      json_escape(e.to) +
      "\",\"trigger\":\"" +
      json_escape(e.trigger) +
      "\",\"transition\":\"" +
      json_escape(e.transition) +
      "\"}",
    )
  }
  let j = join_str4(parts)
  "[\{j}]"
}

///|
fn join_str4(parts : Array[String]) -> String {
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
// 查询
// ---------------------------------------------------------------------------

///|
pub fn Project::list_artboards_json(self : Project) -> String {
  let parts : Array[String] = []
  for id in self.artboards.keys() {
    match self.artboards.get(id) {
      Some(ab) => {
        let nv = ab.doc.nodes.length()
        // id/name 必须与 json_escape 同规：裸插会让引号/控制符产出
        // 非法 JSON（宿主 json.loads 直接报错）
        parts.push(
          "{\"id\":\"\{json_escape(ab.id)}\",\"name\":\"\{json_escape(ab.name)}\",\"width\":\{ab.width},\"height\":\{ab.height},\"nodes\":\{nv}}",
        )
      }
      None => ()
    }
  }
  let j = join_str4(parts)
  "[\{j}]"
}

///|
/// 按条件查询画板中的节点
pub fn Project::query_nodes(
  self : Project,
  artboard~ : String,
  kind~ : String = "",
  component~ : String = "",
  text_contains~ : String = "",
) -> Result[String, String] {
  match self.artboards.get(artboard) {
    None => Err("unknown_artboard: \{artboard}")
    Some(ab) => {
      let results : Array[String] = []
      let layout = solve(ab.doc)
      for id in ab.doc.nodes.keys() {
        match ab.doc.nodes.get(id) {
          Some(n) => {
            let kind_match = kind == "" || kind_of(n) == kind
            let comp_match = component == "" || n.component == component
            let text_match = text_contains == "" ||
              n.text.contains(text_contains)
            if kind_match && comp_match && text_match && id != "root" {
              match layout.rect_of(id) {
                Some(r) => {
                  // parent 字段（issue #13）：图层树的父子关系此前在 wasm
                  // 各读面均不可达；root 顶层节点的 parent 即 "root"
                  let parent = match ab.doc.find_parent(id) {
                    Some(p) => p
                    None => ""
                  }
                  results.push(query_node_json(id, n, r, parent))
                }
                None => ()
              }
            }
          }
          None => ()
        }
      }
      Ok("[\{join_str4(results)}]")
    }
  }
}

///|
/// 单个节点的查询 JSON。
/// 必须与 NodeStyle / Node 的完整字段保持同步：Studio 属性面板、
/// 图层名与布局控件都从这里取值；漏字段会让引擎已支持的能力在界面上不可达。
fn query_node_json(id : String, n : Node, r : Rect, parent : String) -> String {
  let layout_json = match n.layout {
    Some(l) =>
      "{\"dir\":\"" +
      (match l.dir {
        Vertical => "vertical"
        Horizontal => "horizontal"
      }) +
      "\",\"gap\":" +
      l.gap.to_string() +
      ",\"justify\":\"" +
      (match l.justify {
        Start => "start"
        Center => "center"
        End => "end"
      }) +
      "\",\"padding\":" +
      l.padding.top.to_string() +
      ",\"padding_top\":" +
      l.padding.top.to_string() +
      ",\"padding_right\":" +
      l.padding.right.to_string() +
      ",\"padding_bottom\":" +
      l.padding.bottom.to_string() +
      ",\"padding_left\":" +
      l.padding.left.to_string() +
      "}"
    None => "null"
  }
  let out = StringBuilder()
  out.write_string("{\"id\":\"" + id + "\",")
  out.write_string("\"parent\":\"" + json_escape_field(parent) + "\",")
  out.write_string("\"kind\":\"" + kind_of(n) + "\",")
  out.write_string("\"component\":\"" + json_escape_field(n.component) + "\",")
  out.write_string("\"name\":\"" + json_escape_field(n.name) + "\",")
  out.write_string("\"text\":\"" + json_escape_field(n.text) + "\",")
  out.write_string(
    "\"rect\":{\"x\":" +
    r.x.to_string() +
    ",\"y\":" +
    r.y.to_string() +
    ",\"w\":" +
    r.width.to_string() +
    ",\"h\":" +
    r.height.to_string() +
    "},",
  )
  out.write_string("\"constraint\":\"" + json_escape_field(n.constraint) + "\",")
  out.write_string("\"layout\":" + layout_json + ",")
  out.write_string("\"width_mode\":\"" + size_mode(n.width) + "\",")
  out.write_string("\"height_mode\":\"" + size_mode(n.height) + "\",")
  out.write_string("\"style\":{")
  out.write_string("\"fill\":\"" + json_escape_field(n.style.fill) + "\",")
  out.write_string("\"fills\":" + PaintList::parse_load(n.style.fill).to_json_array() + ",")
  out.write_string("\"text_color\":\"" + json_escape_field(n.style.text_color) + "\",")
  out.write_string("\"stroke\":\"" + json_escape_field(n.style.stroke) + "\",")
  out.write_string("\"stroke_width\":" + n.style.stroke_width.to_string() + ",")
  out.write_string("\"radius\":" + n.style.corner_radius.to_string() + ",")
  out.write_string("\"opacity\":" + n.style.opacity.to_string() + ",")
  out.write_string("\"font_size\":" + n.style.font_size.to_string() + ",")
  out.write_string("\"weight\":\"" + json_escape_field(n.style.font_weight) + "\",")
  out.write_string("\"shadow\":\"" + json_escape_field(n.style.shadow) + "\",")
  out.write_string("\"motion\":\"" + json_escape_field(n.style.motion) + "\",")
  out.write_string("\"rotate\":" + n.style.rotate.to_string() + ",")
  out.write_string("\"blur\":" + n.style.blur.to_string() + ",")
  out.write_string("\"blend\":\"" + json_escape_field(n.style.blend) + "\",")
  out.write_string("\"line\":" + n.style.line_height.to_string() + ",")
  out.write_string("\"tracking\":" + n.style.tracking.to_string() + ",")
  out.write_string("\"align\":\"" + json_escape_field(n.style.text_align) + "\",")
  out.write_string("\"italic\":\"" + json_escape_field(n.style.font_style) + "\",")
  out.write_string("\"flip\":\"" + json_escape_field(n.style.flip) + "\",")
  out.write_string("\"dash\":\"" + json_escape_field(n.style.stroke_dash) + "\",")
  // R4：非 Rect 抑制 path；trim 空/"none" 归一为空串。
  // R6：query 输出 resolved path（target = solved rect 宽高）
  let eff_path = if node_effective_path(n) == "" {
    ""
  } else {
    vec_node_resolved_path(n, r.width, r.height)
  }
  out.write_string("\"path\":\"" + json_escape_field(eff_path) + "\",")
  // R6：path_frame_w/h 恒输出；provenance/path_error 非空时输出（固定空串占位
  // 会让旧断言/宿主读取歧义）
  out.write_string("\"path_frame_w\":" + n.style.path_frame_w.to_string() + ",")
  out.write_string("\"path_frame_h\":" + n.style.path_frame_h.to_string() + ",")
  if n.style.sketch_oid != "" {
    out.write_string(
      "\"sketch_oid\":\"" + json_escape_field(n.style.sketch_oid) + "\",",
    )
  }
  if n.style.source_class != "" {
    out.write_string(
      "\"source_class\":\"" + json_escape_field(n.style.source_class) + "\",",
    )
  }
  // R4：path_error 仅 Rect 持久化/输出（非 Rect 恒为空串）
  let q_error = match n.kind {
    Rect => n.style.path_error
    _ => ""
  }
  if q_error != "" {
    out.write_string(
      "\"path_error\":\"" + json_escape_field(q_error) + "\",",
    )
  }
  out.write_string(
    "\"visible\":" + (if n.style.visible { "true" } else { "false" }),
  )
  out.write_string("}}")
  out.to_string()
}

///|
/// 尺寸规格 → 模式名（供属性面板回显）
fn size_mode(s : SizeSpec) -> String {
  match s {
    Fixed(_) => "fixed"
    Fill => "fill"
    Hug => "hug"
  }
}

///|
fn is_frame_kind(n : Node) -> Bool {
  match n.kind {
    Frame => true
    _ => false
  }
}

///|
fn is_rect_kind(n : Node) -> Bool {
  match n.kind {
    Rect => true
    _ => false
  }
}

///|
fn is_text_kind(n : Node) -> Bool {
  match n.kind {
    Text => true
    _ => false
  }
}

///|
fn kind_of(n : Node) -> String {
  match n.kind {
    Frame => "frame"
    Group => "group"
    Rect => "rect"
    Text => "text"
    Image => "image"
  }
}

///|
/// JSON 字符串字段转义（query 输出用）。
/// 与 json_escape 同一实现：除引号/反斜杠/\n/\t 外，\r 与全部 C0
/// 控制符也必须转义（裸控字符是非法 JSON）。
fn json_escape_field(s : String) -> String {
  json_escape(s)
}

// ---------------------------------------------------------------------------
// 设计 Lint（超越不崩谓词的质量检查）
// ---------------------------------------------------------------------------

///|
pub(all) struct DesignLint {
  rule : String
  severity : String // "error" | "warning" | "info"
  node_id : String
  message : String
  suggestion : String
}

///|
/// 父节点查找（lint 背景回溯用；Document 只存 children，无 parent 指针）。
fn lint_parent_of(doc : Document, id : String) -> String? {
  for pid in doc.nodes.keys() {
    match doc.nodes.get(pid) {
      Some(p) =>
        for c in p.children.iter() {
          if c == id {
            return Some(pid)
          }
        }
      None => ()
    }
  }
  None
}

///|
/// 有效背景 paint 色：自身有可见 paint 即返回其逐 stop 采样色（渐变逐
/// stop）；image 返回 "unverified"；否则向最近可见祖先回溯，最终画布底。
fn Project::lint_effective_bg_colors(
  self : Project,
  doc : Document,
  id : String,
) -> Array[String] {
  let canvas = self.tokens.resolve_color("background")
  let mut cur : String? = Some(id)
  while true {
    match cur {
      None => break
      Some(nid) =>
        match doc.nodes.get(nid) {
          Some(n) => {
            let paints = PaintList::parse_load(n.style.fill)
            if paints.has_visible() {
              return paints.sample_colors(self.tokens, canvas)
            }
            cur = lint_parent_of(doc, nid)
          }
          None => break
        }
    }
  }
  [canvas]
}

///|
/// 设计质量检查：对比度/触控目标/间距/一致性
pub fn Project::lint(
  self : Project,
  artboard~ : String,
) -> Result[String, String] {
  match self.artboards.get(artboard) {
    None => Err("unknown_artboard: \{artboard}")
    Some(ab) => {
      let layout = solve(ab.doc)
      let lints : Array[String] = []
      for id in ab.doc.nodes.keys() {
        match ab.doc.nodes.get(id) {
          Some(n) => {
            if id == "root" {
              continue
            }
            match layout.rect_of(id) {
              Some(r) => {
                // L1: 触控目标（最小 44×44）
                if r.width < 44.0 || r.height < 44.0 {
                  if n.component == "button" ||
                    n.component == "text_input" ||
                    is_rect_kind(n) {
                    lints.push(
                      lint_json(
                        "touch_target",
                        "warning",
                        id,
                        "触控目标 \{r.width.to_int()}×\{r.height.to_int()} 小于 44×44",
                        "增大到至少 44×44 以满足无障碍标准",
                      ),
                    )
                  }
                }
                // L2: 文字对比度（逐 text paint × 逐背景 stop 取最小）
                if is_text_kind(n) || n.text != "" {
                  let fgs = PaintList::parse_load(n.style.text_color).color_entries(self.tokens)
                  let bgs = self.lint_effective_bg_colors(ab.doc, id)
                  if bgs.contains("unverified") {
                    lints.push(
                      lint_json(
                        "contrast_unverified",
                        "warning",
                        id,
                        "image fill 的对比度不可验证",
                        "在图片区域加遮罩或实底后再放文字",
                      ),
                    )
                  }
                  let mut min_ratio = 99.0
                  for (fg, _a) in fgs.iter() {
                    for bg in bgs.iter() {
                      if bg != "unverified" {
                        let ratio = contrast_ratio(fg, bg)
                        if ratio < min_ratio {
                          min_ratio = ratio
                        }
                      }
                    }
                  }
                  if min_ratio < 99.0 && min_ratio < 4.5 {
                    lints.push(
                      lint_json(
                        "contrast",
                        "error",
                        id,
                        "文字对比度 \{min_ratio.to_string()} 低于 WCAG AA 4.5:1",
                        "调整 text_color 或背景色以提高对比度",
                      ),
                    )
                  }
                }
                // L3: 间距一致性（子节点间距应统一）
                if is_frame_kind(n) && n.children.length() > 1 {
                  match n.layout {
                    Some(l) =>
                      if l.gap < 4.0 && n.children.length() > 2 {
                        lints.push(
                          lint_json(
                            "spacing",
                            "info",
                            id,
                            "容器内 \{n.children.length()} 个子元素间距仅 \{l.gap}，可能过于紧凑",
                            "建议间距 ≥ 8（令牌 md）",
                          ),
                        )
                      }
                    None => ()
                  }
                }
                // L4: 空容器
                if is_frame_kind(n) &&
                  n.children.length() == 0 &&
                  n.component != "divider" {
                  lints.push(
                    lint_json(
                      "empty_container",
                      "warning",
                      id,
                      "容器「\{n.name}」无子元素",
                      "添加内容或删除空容器",
                    ),
                  )
                }
              }
              None => ()
            }
          }
          None => ()
        }
      }
      // R5：矢量路径诊断独立于 design lint，不受 norm_issues 8 条上限；
      // rule 固定 vector_path_*，severity 见 docs/15 §6.2。只报不修。
      for it in vector_issues(ab.doc, layout).iter() {
        lints.push(vector_issue_lint_json(it))
      }
      Ok("[\{join_str4(lints)}]")
    }
  }
}

///|
/// R5：VectorIssue → lint/critique 同构 JSON（lint_json 的字段形状）。
fn vector_issue_lint_json(it : VectorIssue) -> String {
  let msg = match it.rule {
    "vector_path_invalid" => "路径语法/数值非法（\{it.detail}）"
    "vector_path_degenerate" => "路径无可绘制几何（\{it.detail}）"
    "vector_path_out_of_frame" => "路径控制点越出节点框（\{it.detail}）"
    "vector_path_compound_same_winding" => "复合路径子路径同向嵌套（洞可能被填实）"
    "vector_path_frame_unknown" => "路径节点缺少 solved rect"
    "vector_path_paint_invalid" => "路径节点的可见 paint 含非有限值"
    "vector_path_size_unsupported" => "legacy Hug+path：路径尺寸语义未定义"
    _ => it.rule
  }
  let suggestion = if it.rule == "vector_path_size_unsupported" {
    "给节点固定 w/h 或清空 path（path=none）"
  } else {
    "修正 path 或清空（path=none）；诊断只报不修"
  }
  lint_json(it.rule, it.severity, it.node_id, msg, suggestion)
}

///|
fn lint_json(
  rule : String,
  severity : String,
  node_id : String,
  msg : String,
  suggestion : String,
) -> String {
  "{\"rule\":\"\{rule}\",\"severity\":\"\{severity}\",\"node_id\":\"\{node_id}\",\"message\":\"\{msg}\",\"suggestion\":\"\{suggestion}\"}"
}

///|
/// WCAG 相对亮度
fn relative_luminance(hex : String) -> Double {
  let r = hex_val(hex, 0) / 255.0
  let g = hex_val(hex, 2) / 255.0
  let b = hex_val(hex, 4) / 255.0
  let f = fn(c : Double) -> Double {
    if c <= 0.03928 {
      c / 12.92
    } else {
      @math.pow((c + 0.055) / 1.055, 2.4)
    }
  }
  0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)
}

///|
fn hex_val(hex : String, offset : Int32) -> Double {
  let body = if hex.length() > 0 && hex.get_char(0) == Some('#') {
    hex[1:].to_owned()
  } else {
    hex
  }
  if body.length() < offset + 2 {
    return 128.0
  }
  let hi = hex_digit_val(body.get_char(offset))
  let lo = hex_digit_val(body.get_char(offset + 1))
  (hi * 16 + lo).to_double()
}

///|
fn hex_digit_val(c : Char?) -> Int32 {
  match c {
    Some(ch) => {
      let code = ch.to_int()
      if code >= 48 && code <= 57 {
        code - 48
      } else if code >= 97 && code <= 102 {
        code - 87
      } else if code >= 65 && code <= 70 {
        code - 55
      } else {
        8
      }
    }
    None => 8
  }
}

///|
/// WCAG 对比度
pub fn contrast_ratio(fg : String, bg : String) -> Double {
  let l1 = relative_luminance(fg)
  let l2 = relative_luminance(bg)
  let lighter = if l1 > l2 { l1 } else { l2 }
  let darker = if l1 > l2 { l2 } else { l1 }
  (lighter + 0.05) / (darker + 0.05)
}

// ---------------------------------------------------------------------------
// 修复建议
// ---------------------------------------------------------------------------

///|
/// 针对不崩谓词违规给出可执行的修复补丁
pub fn Project::suggest_fix(
  self : Project,
  artboard~ : String,
  node_id~ : String,
) -> Result[String, String] {
  match self.artboards.get(artboard) {
    None => Err("unknown_artboard")
    Some(ab) => {
      let violations = validate(ab.doc)
      let targeted : Array[String] = []
      for v in violations.iter() {
        if v.node_id == node_id {
          let suggestion : String = match v.predicate {
            ContainedInParent =>
              "缩小 width/height 或改用 Fill（自适应父容器），或增大父容器尺寸"
            NoSiblingOverlap =>
              "调整 x/y 位置避免与兄弟重叠，或改用栈布局自动排列"
            ConstraintSolvable =>
              "检查尺寸规格组合（Fill 需有界父容器），简化为 Fixed"
            _ => "检查节点结构"
          }
          targeted.push(
            "{\"predicate\":\"\{v.predicate.name()}\",\"node_id\":\"\{v.node_id}\",\"detail\":\"\{v.detail}\",\"fix\":\"\{suggestion}\"}",
          )
        }
      }
      if targeted.length() == 0 {
        Ok("{\"ok\":true,\"message\":\"节点 \{node_id} 无需修复\"}")
      } else {
        Ok("{\"ok\":false,\"fixes\":[\{join_str4(targeted)}]}")
      }
    }
  }
}

// ---------------------------------------------------------------------------
// 项目导出
// ---------------------------------------------------------------------------

///|
pub fn Project::export_svg(
  self : Project,
  artboard~ : String,
) -> Result[String, String] {
  match self.artboards.get(artboard) {
    None => Err("unknown_artboard")
    Some(ab) =>
      Ok(
        render_svg(
          ab.doc,
          // 画布底 = background 令牌：与 export_html（export.mbt）同一派生
          // 约定「画布 = background，卡面 = surface」——快照与导出页画布
          // 不再差一档（apple：#FFFFFF vs #F2F2F7；暗色：#2C2C2E vs #1C1C1E）
          surface=self.tokens.resolve_color("background"),
          frame=self.tokens.resolve_color("outline"),
          tokens=Some(self.tokens),
        ),
      )
  }
}

///|
fn sanitize_id(name : String) -> String {
  let sb = StringBuilder()
  for c in name.iter() {
    let code = c.to_int()
    if (code >= 97 && code <= 122) || (code >= 48 && code <= 57) || code == 95 {
      sb.write_char(c)
    } else if code >= 65 && code <= 90 {
      sb.write_char((code + 32).unsafe_to_char())
    } else {
      sb.write_char('_')
    }
  }
  sb.to_string()
}

