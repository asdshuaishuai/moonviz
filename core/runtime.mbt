///|
/// 嵌入式运行时 SDK：其他项目加载 .moonviz → 动态渲染 + 事件处理。
///
/// 宿主应用（编辑器 / Web 应用 / 桌面工具 / Agent 工作台）通过这个 SDK：
/// 1. `MoonVizRT::create(project)` → 创建运行时实例
/// 2. `rt.handle_event(event)` → 处理交互事件，返回状态变更列表
/// 3. `rt.render_plan()` → 获取后端无关的渲染指令（RenderPlan）
/// 4. `rt.hot_reload_doc(doc)` → 替换画板文档，保留导航栈与输入值
///
/// RenderPlan 是一个 **显示列表**（display list）：
/// 任何渲染后端（Canvas / Skia / SVG / 终端 / OpenGL）都能消费。

// ---------------------------------------------------------------------------
// 事件
// ---------------------------------------------------------------------------

pub(all) enum VizEvent {
  TapEvent(Double, Double) // (x, y)
  LongPressEvent(Double, Double, Double) // (x, y, duration 秒)——0.8s 与 0.5s 可区分
  ScrollEndEvent // 滚动到底（画板级，无坐标）
  SwipeEvent(String) // "left" | "right" | "up" | "down"
  KeyEvent(String) // "enter" | "escape" | ...
  FocusEvent(String) // node_id
  BlurEvent(String) // node_id
}

///|
pub fn VizEvent::describe(self : VizEvent) -> String {
  match self {
    TapEvent(x, y) => "tap(\{x.to_int()}, \{y.to_int()})"
    LongPressEvent(x, y, dur) =>
      "long_press(\{x.to_int()}, \{y.to_int()}, \{dur}s)"
    ScrollEndEvent => "scroll_end"
    SwipeEvent(dir) => "swipe_\{dir}"
    KeyEvent(key) => "key_\{key}"
    FocusEvent(id) => "focus(\{id})"
    BlurEvent(id) => "blur(\{id})"
  }
}

// ---------------------------------------------------------------------------
// 状态变更（事件处理后返回）
// ---------------------------------------------------------------------------

///|
pub(all) enum StateChange {
  ArtboardChanged(String) // 当前画板变了
  NodeUpdated(String) // 某个节点更新了
  NavigationPushed(String) // 导航栈压入
  NavigationPopped(String) // 导航栈弹出
  ToastShown(String) // 显示 toast
  FormSubmitted(Map[String, String]) // 表单提交 (node_id → text)
}

///|
pub fn StateChange::describe(self : StateChange) -> String {
  match self {
    ArtboardChanged(ab) => "artboard_changed:\{ab}"
    NodeUpdated(id) => "node_updated:\{id}"
    NavigationPushed(ab) => "nav_push:\{ab}"
    NavigationPopped(ab) => "nav_pop:\{ab}"
    ToastShown(msg) => "toast:\"\{msg}\""
    FormSubmitted(data) => "form_submitted(\{data.length()} fields)"
  }
}

// ---------------------------------------------------------------------------
// 渲染计划（后端无关的显示列表）
// ---------------------------------------------------------------------------

///|
pub(all) enum RenderCommand {
  CmdRect(Double, Double, Double, Double, String, Double) // x,y,w,h,fill,radius
  CmdText(Double, Double, String, Double, String) // x,y,content,font_size,color
  CmdLine(Double, Double, Double, Double, String) // x1,y1,x2,y2,color
  CmdClipPush(Double, Double, Double, Double) // clip rect
  CmdClipPop
}

///|
pub(all) struct RenderPlan {
  artboard : String
  width : Double
  height : Double
  commands : Array[RenderCommand]
}

///|
/// R10：RenderPlan 能力报告——附加在既有显示列表之上的降级边界，
/// 不改动 `RenderPlan` / `RenderCommand` 结构（不新增 `CmdPath`，不做路径光栅化）。
/// - `plan`：与 `render_plan()` 同源的显示列表（path 节点发直角 bbox `CmdRect`）
/// - `unsupported`：按树遍历序列出的无法表达项，当前仅 path 节点
///   （`render_plan_unsupported:<node_id>`）；无 path 节点时恒为 `[]`
/// - `protocol`：固定 `render_plan_report:v1`
pub(all) struct RenderPlanReport {
  plan : RenderPlan
  unsupported : Array[String]
  protocol : String
}

///|
const RENDER_PLAN_REPORT_PROTOCOL : String = "render_plan_report:v1"

// ---------------------------------------------------------------------------
// 运行时
// ---------------------------------------------------------------------------

///|
pub(all) struct MoonVizRT {
  project : Project
  nav : NavigationState
  mut overlay_toast : String? // 当前显示的 toast
  mut input_values : Map[String, String] // 输入框值 (node_id → text)
  listeners : Array[(StateChange) -> Unit] // 状态变更回调
}

///|
/// 创建运行时实例
pub fn MoonVizRT::create(
  project : Project,
  initial_artboard~ : String = "",
) -> Result[MoonVizRT, String] {
  let first : String = if initial_artboard == "" {
    if project.entry_board != "" &&
      project.artboards.contains(project.entry_board) {
      project.entry_board
    } else {
      // 未声明入口：回退第一个画板
      let mut first_id = ""
      for id in project.artboards.keys() {
        if first_id == "" {
          first_id = id
        }
      }
      if first_id == "" {
        return Err("no_artboards")
      }
      first_id
    }
  } else {
    if !project.artboards.contains(initial_artboard) {
      return Err("unknown_artboard: \{initial_artboard}")
    }
    initial_artboard
  }
  Ok({
    project,
    nav: NavigationState::new(first),
    overlay_toast: None,
    input_values: Map([]),
    listeners: [],
  })
}

// ---------------------------------------------------------------------------
// 事件处理
// ---------------------------------------------------------------------------

///|
/// 处理一个交互事件，返回状态变更列表
pub fn MoonVizRT::handle_event(
  self : MoonVizRT,
  event : VizEvent,
) -> Array[StateChange] {
  let changes : Array[StateChange] = []
  match event {
    TapEvent(x, y) =>
      // 命中检测：找到当前画板中被点击的节点
      match self.project.artboards.get(self.nav.current) {
        Some(ab) => {
          let layout = solve(ab.doc)
          let hit = pick_node(ab.doc, layout, x, y)
          match hit {
            Some(node_id) => {
              // 查找该节点是否有交互定义（通过 flow）
              let flow_target = self.find_flow_target(node_id)
              match flow_target {
                Some(target) => {
                  // 导航
                  let _ = self.nav.navigate(target)
                  changes.push(NavigationPushed(target))
                  changes.push(ArtboardChanged(target))
                }
                None =>
                  // 无导航流：尝试节点交互标记（⚡trigger→action）；再退到内置
                  // 返回语义——tap 命中形似返回的节点（back/prev/返回/< 等）
                  // 时强制返回上一层（返回交互是必须的：原型绝不因漏接 flow
                  // 而无路可退；与宿主端 isBackish 同语义，2026-10-11 下沉引擎）。
                  // 栈底再返回 = 原地不动；都不是才报状态更新
                  if !self.run_marker(node_id, "tap", changes) {
                    let node = ab.doc.nodes.get(node_id)
                    let back_like = match node {
                      Some(n) => is_back_like_node(n)
                      None => false
                    }
                    if back_like {
                      match self.nav.go_back() {
                        Some(prev) => {
                          changes.push(NavigationPopped(prev))
                          changes.push(ArtboardChanged(prev))
                        }
                        None => changes.push(NodeUpdated(node_id))
                      }
                    } else {
                      changes.push(NodeUpdated(node_id))
                    }
                  }
              }
            }
            None => ()
          }
        }
        None => ()
      }
    LongPressEvent(x, y, duration) => {
      // 手势闭环：flow 优先（long_press / long_press:<秒>，事件时长 ≥ 阈值），
      // 否则命中节点的 long_press 标记执行——此前该事件落 `_ => ()` 被吞
      let hit = match self.project.artboards.get(self.nav.current) {
        Some(ab) => pick_node(ab.doc, solve(ab.doc), x, y)
        None => None
      }
      if !self.run_long_press_flow(duration, changes) {
        match hit {
          Some(node_id) => {
            let _ = self.run_marker(node_id, "long_press", changes)
          }
          None => ()
        }
      }
    }
    ScrollEndEvent =>
      // 滚动到底：画板级 flow，其次画板内 scroll_end 标记
      if !self.run_flow("scroll_end", changes) {
        let _ = self.run_markers_for_trigger("scroll_end", changes)
      }
    KeyEvent(key) =>
      if key == "escape" || key == "back" {
        // 返回上一页
        match self.nav.go_back() {
          Some(prev) => {
            changes.push(NavigationPopped(prev))
            changes.push(ArtboardChanged(prev))
          }
          None => ()
        }
      } else {
        // 键盘导航流：flow <from> <to> - key_<key>；回车额外接受
        // keyboard_enter / key_enter 规范名，再退到画板内同名标记
        let mut fired = self.run_flow("key_" + key, changes)
        if !fired && key == "enter" {
          fired = self.run_flow("keyboard_enter", changes) ||
            self.run_flow("key_enter", changes)
          if !fired {
            fired = self.run_markers_for_trigger("keyboard_enter", changes)
          }
        }
        let _ = fired
      }
    SwipeEvent(dir) => {
      // 滑动也可能触发导航。与 KeyEvent 臂同语义：命中首条即停——
      // 同画板多条同 trigger 的 swipe flow 只执行第一条，否则导航栈
      // 连推多个画板、成串状态变更（此前漏 break，与 tap/key 不一致）。
      // 无 flow 时退到画板内 swipe_<dir> 标记。
      let trigger = "swipe_" + dir
      let fired = self.run_flow(trigger, changes) ||
        self.run_flow("swipe:" + dir, changes)
      if !fired {
        let _ = self.run_markers_for_trigger(trigger, changes)
      }
    }
    FocusEvent(id) =>
      // 焦点事件：节点级 flow（focus:<node>）优先，其次画板级 focus，
      // 再退到该节点的 focus 标记
      if !self.run_flow("focus:" + id, changes) &&
        !self.run_flow("focus", changes) {
        let _ = self.run_marker(id, "focus", changes)
      }
    BlurEvent(id) =>
      if !self.run_flow("blur:" + id, changes) &&
        !self.run_flow("blur", changes) {
        let _ = self.run_marker(id, "blur", changes)
      }
  }
  // 通知监听器
  for c in changes.iter() {
    for l in self.listeners.iter() {
      l(c)
    }
  }
  changes
}

///|
/// 执行当前画板匹配 trigger 的第一条 flow（导航）；返回是否命中。
fn MoonVizRT::run_flow(
  self : MoonVizRT,
  trigger : String,
  changes : Array[StateChange],
) -> Bool {
  for e in self.project.flows.iter() {
    if e.from == self.nav.current && e.trigger == trigger {
      let _ = self.nav.navigate(e.to)
      changes.push(NavigationPushed(e.to))
      changes.push(ArtboardChanged(e.to))
      return true
    }
  }
  false
}

///|
/// 长按 flow 匹配：long_press（任意时长）或 long_press:<秒>（事件时长 ≥ 阈值）。
fn MoonVizRT::run_long_press_flow(
  self : MoonVizRT,
  duration : Double,
  changes : Array[StateChange],
) -> Bool {
  for e in self.project.flows.iter() {
    if e.from != self.nav.current {
      continue
    }
    let t = e.trigger
    let mut matched = t == "long_press"
    if !matched && t.has_prefix("long_press:") && t.length() > 11 {
      // R2：严格整串解析——legacy 非法 spec（如 long_press:0.8x）不前缀落值
      match vec_number_parse(t[11:t.length()].to_owned()) {
        Some(sec) => if sec > 0.0 && duration >= sec { matched = true }
        None => ()
      }
    }
    if matched {
      let _ = self.nav.navigate(e.to)
      changes.push(NavigationPushed(e.to))
      changes.push(ArtboardChanged(e.to))
      return true
    }
  }
  false
}

///|
/// 画板级标记派发：执行当前画板中 trigger 同族的第一条标记，返回是否命中。
/// 用于没有命中坐标/节点的事件（scroll_end、keyboard_enter、swipe）。
fn MoonVizRT::run_markers_for_trigger(
  self : MoonVizRT,
  trigger : String,
  changes : Array[StateChange],
) -> Bool {
  let ids : Array[String] = []
  match self.project.artboards.get(self.nav.current) {
    None => ()
    Some(ab) =>
      for id in ab.doc.nodes.keys() {
        match ab.doc.nodes.get(id) {
          Some(n) =>
            match parse_interaction_marker(n.name) {
              Some((mt, _)) => {
                let mt = if mt == "key_enter" { "keyboard_enter" } else { mt }
                if mt == trigger {
                  ids.push(id)
                }
              }
              None => ()
            }
          None => ()
        }
      }
  }
  for id in ids.iter() {
    if self.run_marker(id, trigger, changes) {
      return true
    }
  }
  false
}

///|
/// 查找节点的导航流目标。
/// 必须同时匹配 from == 当前画板：node id 在不同画板间会重名，
/// 仅按 trigger 匹配会让 A 画板的点击触发 B 画板的跳转。
fn MoonVizRT::find_flow_target(self : MoonVizRT, node_id : String) -> String? {
  let trigger = "tap:\{node_id}"
  for e in self.project.flows.iter() {
    if e.from == self.nav.current && e.trigger == trigger {
      return Some(e.to)
    }
  }
  None
}

///|
/// 把节点当前状态的补丁应用到文档（渲染/命中前调用）。
/// 状态补丁是渲染期变换：不改写 canonical MBT，只在当前会话视图上生效。
fn MoonVizRT::apply_active_state(self : MoonVizRT, node_id : String) -> Unit {
  match self.project.active_state_patch(node_id, artboard=self.nav.current) {
    None => ()
    Some(p) =>
      match self.project.artboards.get(self.nav.current) {
        Some(ab) => {
          let _ = ab.doc.update_node(node_id, fn(n) { apply_node_patch(n, p) })
        }
        None => ()
      }
  }
}

///|
/// 执行节点上的交互标记（无 flow 时的回落路径），返回是否已处理。
/// 标记由 add_interaction 写入节点名；此前只写不读（write-only API），
/// 本函数让 Trigger/Action 词汇表在运行时真正生效。
fn MoonVizRT::run_marker(
  self : MoonVizRT,
  node_id : String,
  event_trigger : String,
  changes : Array[StateChange],
) -> Bool {
  let node_name = match self.project.artboards.get(self.nav.current) {
    Some(ab) =>
      match ab.doc.nodes.get(node_id) {
        Some(n) => n.name
        None => return false
      }
    None => return false
  }
  let (trigger, spec) = match parse_interaction_marker(node_name) {
    Some(t) => t
    None => return false
  }
  // 事件矩阵闸门：标记只在同族事件上执行——tap 标记不吃 long_press，
  // long_press/focus/blur/scroll_end/keyboard_enter 标记也不再被统一丢弃。
  // key_enter 是 keyboard_enter 的旧写法别名。
  let marker_trigger = if trigger == "key_enter" {
    "keyboard_enter"
  } else {
    trigger
  }
  if marker_trigger != event_trigger {
    return false
  }
  match action_from_spec(spec) {
    None => false
    Some(act) =>
      match act {
        NavigateTo(target) =>
          if self.project.artboards.contains(target) {
            let _ = self.nav.navigate(target)
            changes.push(NavigationPushed(target))
            changes.push(ArtboardChanged(target))
            true
          } else {
            false
          }
        Back =>
          match self.nav.go_back() {
            Some(prev) => {
              changes.push(NavigationPopped(prev))
              changes.push(ArtboardChanged(prev))
              true
            }
            None => false
          }
        ShowToast(msg) => {
          self.overlay_toast = Some(msg)
          changes.push(ToastShown(msg))
          true
        }
        SetText(id, text) =>
          match self.project.artboards.get(self.nav.current) {
            Some(ab) =>
              if ab.doc.update_node(id, fn(n) { { ..n, text, } }) {
                changes.push(NodeUpdated(id))
                true
              } else {
                false
              }
            None => false
          }
        SetState(id, state) =>
          match
            self.project.set_node_state(
              node_id=id,
              state_name=state,
              artboard=self.nav.current,
            ) {
            Ok(_) => {
              self.apply_active_state(id)
              changes.push(NodeUpdated(id))
              true
            }
            Err(_) => false
          }
        ToggleState(id, _) =>
          // 在 default 与最近定义的非 default 状态间切换
          match
            self.project.node_states.get(state_key(self.nav.current, id)) {
            None => false
            Some(def) => {
              let mut target = ""
              for s in def.states.keys() {
                if s != "default" {
                  target = s
                  break
                }
              }
              if target == "" {
                return false
              }
              match
                self.project.set_node_state(
                  node_id=id,
                  state_name=target,
                  artboard=self.nav.current,
                  toggle=true,
                ) {
                Ok(_) => {
                  self.apply_active_state(id)
                  changes.push(NodeUpdated(id))
                  true
                }
                Err(_) => false
              }
            }
          }
        SubmitForm(ids) => {
          // 收集字段当前输入值（未填字段记空串）→ FormSubmitted 携完整
          // 键值——此前 FormSubmitted 只定义未构造，submit_form 标记在
          // 运行时落到 `_ => false`，点提交毫无反馈
          let data : Map[String, String] = Map([])
          for id in ids.iter() {
            data.set(id, self.get_input(id))
          }
          changes.push(FormSubmitted(data))
          true
        }
        _ => false
      }
  }
}

// ---------------------------------------------------------------------------
// 渲染计划生成
// ---------------------------------------------------------------------------

///|
/// 当前状态 → 后端无关的渲染指令列表（legacy 入口；含 path 的文档仍静默发
/// bbox `CmdRect`，需要识别降级面的宿主走 `render_plan_report()`）。
pub fn MoonVizRT::render_plan(self : MoonVizRT) -> Result[RenderPlan, String] {
  self.rt_build_plan([])
}

///|
/// R10：当前状态 → 显示列表 + 降级报告。`plan` 与 `render_plan()` 完全同源；
/// `unsupported` 按树遍历序收集（无 path 节点时为 `[]`）；protocol 固定
/// `render_plan_report:v1`。
pub fn MoonVizRT::render_plan_report(
  self : MoonVizRT,
) -> Result[RenderPlanReport, String] {
  let unsupported : Array[String] = []
  match self.rt_build_plan(unsupported) {
    Ok(plan) =>
      Ok({ plan, unsupported, protocol: RENDER_PLAN_REPORT_PROTOCOL })
    Err(e) => Err(e)
  }
}

///|
/// 显示列表构建的单一实现：`render_plan` 与 `render_plan_report` 共用，
/// 保证两条路径的命令序列逐条一致。`unsupported` 由调用方传入数组承接
/// （legacy `render_plan` 传入一次性丢弃的局部数组，`render_plan_report`
/// 返回给宿主）；两条路径均逐节点写入，无「空壳跳过」分支。
fn MoonVizRT::rt_build_plan(
  self : MoonVizRT,
  unsupported : Array[String],
) -> Result[RenderPlan, String] {
  match self.project.artboards.get(self.nav.current) {
    None => Err("unknown_artboard")
    Some(ab) => {
      let layout = solve(ab.doc)
      let plan : RenderPlan = {
        artboard: self.nav.current,
        width: ab.width,
        height: ab.height,
        commands: [],
      }
      // 树序遍历生成渲染指令（路径节点降级为直角 bbox，并登记 unsupported）
      rt_walk(plan, ab.doc, ab.doc.root_id, layout, unsupported)
      // toast 覆盖层
      match self.overlay_toast {
        Some(msg) => {
          plan.commands.push(
            CmdRect(
              ab.width * 0.1,
              ab.height * 0.85,
              ab.width * 0.8,
              44.0,
              "#333333",
              22.0,
            ),
          )
          plan.commands.push(
            CmdText(
              ab.width * 0.5 - msg.length().to_double() * 4.0,
              ab.height * 0.85 + 28.0,
              msg,
              14.0,
              "#FFFFFF",
            ),
          )
        }
        None => ()
      }
      Ok(plan)
    }
  }
}

///|
/// R10：path 节点判定——仅 `Rect` 宿主且 `style.path` trim 后非空且非 `"none"`。
/// legacy 非法/退化 path 同样计入（只报告不校验，不代改）。
fn rt_node_is_path(n : Node) -> Bool {
  match n.kind {
    Rect => vec_path_has_geometry(n.style.path)
    _ => false
  }
}

///|
fn rt_walk(
  plan : RenderPlan,
  doc : Document,
  id : String,
  layout : SolvedLayout,
  unsupported : Array[String],
) -> Unit {
  match (doc.nodes.get(id), layout.rect_of(id)) {
    (Some(n), Some(r)) if !n.style.visible => ()
    (Some(n), Some(r)) => {
      let is_path = rt_node_is_path(n)
      if is_path {
        unsupported.push("render_plan_unsupported:" + id)
      }
      match n.kind {
        Text =>
          plan.commands.push(
            CmdText(
              r.x,
              r.y + r.height * 0.7,
              n.text,
              n.style.font_size,
              PaintList::parse_load(n.style.text_color).representative_color(),
            ),
          )
        _ => {
          let paints = PaintList::parse_load(n.style.fill)
          let fill = if !paints.has_visible() {
            "transparent"
          } else {
            paints.representative_color()
          }
          // R10：path 节点直角 bbox（radius=0.0，不吃 corner_radius）；
          // 非 path 节点保持既有 corner_radius。
          let radius = if is_path { 0.0 } else { n.style.corner_radius }
          plan.commands.push(
            CmdRect(r.x, r.y, r.width, r.height, fill, radius),
          )
          if n.text != "" {
            plan.commands.push(
              CmdText(
                r.x + 8.0,
                r.y + r.height * 0.6,
                n.text,
                n.style.font_size,
                PaintList::parse_load(n.style.text_color).representative_color(),
              ),
            )
          }
        }
      }
      for cid in n.children.iter() {
        rt_walk(plan, doc, cid, layout, unsupported)
      }
    }
    _ => ()
  }
}

///|
/// JSON 数值编码：非有限值（legacy 文档可能携带 NaN/inf）不能进合法 JSON，
/// 降级为 0；有限值沿用引擎既定 `Double::to_string` 口径（与 query_node_json 一致）。
fn rt_json_num(v : Double) -> String {
  if v.is_nan() || v.is_inf() {
    "0"
  } else {
    v.to_string()
  }
}

///|
/// 单条 RenderCommand → JSON 对象文本（R10 协议：字段名/次序固定）。
fn rt_write_command_json(sb : StringBuilder, cmd : RenderCommand) -> Unit {
  match cmd {
    CmdRect(x, y, w, h, fill, radius) =>
      sb.write_string(
        "{\"cmd\":\"rect\",\"x\":" +
        rt_json_num(x) +
        ",\"y\":" +
        rt_json_num(y) +
        ",\"w\":" +
        rt_json_num(w) +
        ",\"h\":" +
        rt_json_num(h) +
        ",\"fill\":\"" +
        json_escape(fill) +
        "\",\"radius\":" +
        rt_json_num(radius) +
        "}",
      )
    CmdText(x, y, text, font_size, color) =>
      sb.write_string(
        "{\"cmd\":\"text\",\"x\":" +
        rt_json_num(x) +
        ",\"y\":" +
        rt_json_num(y) +
        ",\"text\":\"" +
        json_escape(text) +
        "\",\"font_size\":" +
        rt_json_num(font_size) +
        ",\"color\":\"" +
        json_escape(color) +
        "\"}",
      )
    CmdLine(x1, y1, x2, y2, color) =>
      sb.write_string(
        "{\"cmd\":\"line\",\"x1\":" +
        rt_json_num(x1) +
        ",\"y1\":" +
        rt_json_num(y1) +
        ",\"x2\":" +
        rt_json_num(x2) +
        ",\"y2\":" +
        rt_json_num(y2) +
        ",\"color\":\"" +
        json_escape(color) +
        "\"}",
      )
    CmdClipPush(x, y, w, h) =>
      sb.write_string(
        "{\"cmd\":\"clip_push\",\"x\":" +
        rt_json_num(x) +
        ",\"y\":" +
        rt_json_num(y) +
        ",\"w\":" +
        rt_json_num(w) +
        ",\"h\":" +
        rt_json_num(h) +
        "}",
      )
    CmdClipPop => sb.write_string("{\"cmd\":\"clip_pop\"}")
  }
}

///|
/// R10：报告 → 规范 JSON 文本：
/// `{"protocol":"render_plan_report:v1","unsupported":[...],"plan":{"artboard":"...","width":W,"height":H,"commands":[...]}}`
/// 空集合一律输出 `[]`（issue #10 纪律）。
pub fn RenderPlanReport::to_json(self : RenderPlanReport) -> String {
  let sb = StringBuilder()
  sb.write_string("{\"protocol\":\"")
  sb.write_string(json_escape(self.protocol))
  sb.write_string("\",\"unsupported\":")
  // json_string_array：空数组恒输出 `[]`，逐项 json_escape
  sb.write_string(json_string_array(self.unsupported))
  sb.write_string(",\"plan\":{\"artboard\":\"")
  sb.write_string(json_escape(self.plan.artboard))
  sb.write_string("\",\"width\":")
  sb.write_string(rt_json_num(self.plan.width))
  sb.write_string(",\"height\":")
  sb.write_string(rt_json_num(self.plan.height))
  sb.write_string(",\"commands\":[")
  for i in 0..<self.plan.commands.length() {
    if i > 0 {
      sb.write_string(",")
    }
    rt_write_command_json(sb, self.plan.commands[i])
  }
  sb.write_string("]}}")
  sb.to_string()
}

// ---------------------------------------------------------------------------
// 热重载（Agent 修改声明后，运行时无刷新更新）
// ---------------------------------------------------------------------------

///|
/// 热重载：用新的文档替换当前画板内容，保留导航栈与仍存在的输入值。
///
/// 声明文本解析属于 decl 包，core 不依赖 decl——故本原语接收已解析好的 Document。
/// 旧版接收字符串却仅校验非空就返回 hot_reloaded:true，是结构性假成功（core 永远
/// 无法真正解析声明文本），已移除，避免调用方误信变更已生效。
pub fn MoonVizRT::hot_reload_doc(
  self : MoonVizRT,
  doc : Document,
) -> Result[String, String] {
  let ab = match self.project.artboards.get(self.nav.current) {
    Some(a) => a
    None => return Err("unknown_artboard: \{self.nav.current}")
  }
  if doc.nodes.length() == 0 {
    return Err("empty_document")
  }
  if !doc.nodes.contains(doc.root_id) {
    return Err("document_missing_root")
  }
  ab.doc.nodes = doc.nodes
  ab.doc.root_id = doc.root_id
  ab.doc.revision = ab.doc.revision + 1
  // 输入值只保留仍然存在的节点，避免残留指向已删除控件的值
  let kept : Map[String, String] = Map([])
  for k in self.input_values.keys() {
    match self.input_values.get(k) {
      Some(v) => if ab.doc.nodes.contains(k) { kept.set(k, v) }
      None => ()
    }
  }
  self.input_values = kept
  let n = (ab.doc.nodes.length() - 1).to_string()
  Ok(
    "{\"ok\":true,\"artboard\":\"\{self.nav.current}\",\"hot_reloaded\":true,\"nodes\":\{n}}",
  )
}

// ---------------------------------------------------------------------------
// 输入值管理
// ---------------------------------------------------------------------------

///|
pub fn MoonVizRT::set_input(
  self : MoonVizRT,
  node_id : String,
  value : String,
) -> Unit {
  self.input_values.set(node_id, value)
}

///|
pub fn MoonVizRT::get_input(self : MoonVizRT, node_id : String) -> String {
  match self.input_values.get(node_id) {
    Some(v) => v
    None => ""
  }
}

///|
pub fn MoonVizRT::get_all_inputs(self : MoonVizRT) -> Map[String, String] {
  self.input_values
}

// ---------------------------------------------------------------------------
// 状态监听
// ---------------------------------------------------------------------------

///|
pub fn MoonVizRT::on_change(
  self : MoonVizRT,
  listener : (StateChange) -> Unit,
) -> Unit {
  self.listeners.push(listener)
}

// ---------------------------------------------------------------------------
// 导航查询
// ---------------------------------------------------------------------------

///|
pub fn MoonVizRT::current_artboard(self : MoonVizRT) -> String {
  self.nav.current
}

///|
pub fn MoonVizRT::nav_stack(self : MoonVizRT) -> Array[String] {
  self.nav.stack.copy()
}

///|
pub fn MoonVizRT::can_go_back(self : MoonVizRT) -> Bool {
  self.nav.stack.length() > 1
}

// ---------------------------------------------------------------------------
// 辅助
// ---------------------------------------------------------------------------

///|
fn pick_node(
  doc : Document,
  layout : SolvedLayout,
  x : Double,
  y : Double,
) -> String? {
  let mut best : String? = None
  let mut best_area : Double = 1000000000000000000.0
  for id in layout.rects.keys() {
    match layout.rect_of(id) {
      Some(r) =>
        match doc.nodes.get(id) {
          Some(n) if n.style.visible &&
            x >= r.x &&
            y >= r.y &&
            x < r.x + r.width &&
            y < r.y + r.height => {
            let area = r.width * r.height
            if area < best_area && id != "root" {
              best = Some(id)
              best_area = area
            }
          }
          _ => ()
        }
      None => ()
    }
  }
  best
}

// ---------------------------------------------------------------------------
// 输入值管理
// ---------------------------------------------------------------------------
