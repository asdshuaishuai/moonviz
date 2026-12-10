/// 统一设备类标准（docs/13 v3.1）。
///
/// 设计标准不再按 iOS/Android/HarmonyOS/macOS/Windows 分化，而是按五类
/// 设备能力落地：wear / mobile / wide / pc / web；mobile+wide+pc 同时出现时
/// 启用 2in1 跨类自适应标准。品牌差异走主题，不进遵从性硬门。
///
/// §1.11 画板尺寸一致性是 hard 底线：同设备类/同形态的独立页面画板必须
/// 逐值同尺寸，组内出现第二个 (width,height) 即 artboard_size_inconsistent。

///|
pub(all) enum DeviceClass {
  Wear
  Mobile
  Wide
  PC
  Web
}

impl Eq for DeviceClass with equal(self, other) {
  match (self, other) {
    (Wear, Wear) => true
    (Mobile, Mobile) => true
    (Wide, Wide) => true
    (PC, PC) => true
    (Web, Web) => true
    _ => false
  }
}

///|
/// 设备类档案：只描述能力差异（画布/输入/安全区/导航/密度），
/// 视觉令牌与设计原则在 docs/13 统一章节。
pub(all) struct DeviceProfile {
  key : String
  label : String
  canvas_w : Double
  canvas_h : Double
  touch_min : Double
  touch_comfort : Double
  pointer_min : Double
  text_floor : Double
  body_size : Double
  safe_top : Double
  safe_bottom : Double
  margin : Double
  grid_base : Int
  columns : Int
  nav : String
  panes : Int
  radius : String
  breakpoints : String
  motion : String
}

///|
/// 统一计划：声明了哪些设备类，是否启用 2in1。
pub(all) struct PlatformPlan {
  classes : Array[DeviceClass]
  two_in_one : Bool
  /// "2in1" | "independent"
  standard : String
}

///|
fn platform_trim(s : String) -> String {
  s.trim().to_owned()
}

///|
fn device_contains(arr : Array[DeviceClass], c : DeviceClass) -> Bool {
  for x in arr.iter() {
    if x == c {
      return true
    }
  }
  false
}

///|
pub fn device_class_key(c : DeviceClass) -> String {
  match c {
    Wear => "wear"
    Mobile => "mobile"
    Wide => "wide"
    PC => "pc"
    Web => "web"
  }
}

///|
pub fn device_class_label(c : DeviceClass) -> String {
  match c {
    Wear => "穿戴"
    Mobile => "移动"
    Wide => "宽屏（pad / 折叠）"
    PC => "桌面"
    Web => "Web"
  }
}

///|
fn device_class_parse_one(s : String) -> DeviceClass? {
  match s {
    "wear" | "穿戴" | "手表" | "watch" | "wearable" => Some(Wear)
    "mobile" | "移动" | "手机" | "phone" | "ios" | "android" | "harmony" |
    "harmonyos" | "app" => Some(Mobile)
    "wide" | "宽屏" | "pad" | "tablet" | "折叠" | "fold" | "foldable" =>
      Some(Wide)
    "pc" | "桌面" | "desktop" | "mac" | "macos" | "win" | "windows" |
    "harmony_pc" => Some(PC)
    "web" | "浏览器" | "browser" => Some(Web)
    _ => None
  }
}

///|
/// 解析 `platform_class=`（逗号分隔；兼容 all 与旧平台名）。
fn device_class_parse_list(s : String) -> Result[Array[DeviceClass], String] {
  let raw : Array[DeviceClass] = []
  for part in s.split(",").iter() {
    let item = platform_trim(part.to_owned()).to_lower()
    if item == "" {
      continue
    }
    if item == "all" || item == "全平台" {
      raw.push(Wear)
      raw.push(Mobile)
      raw.push(Wide)
      raw.push(PC)
      continue
    }
    match device_class_parse_one(item) {
      Some(c) =>
        if !device_contains(raw, c) {
          raw.push(c)
        }
      None => return Err("invalid_platform_class:" + item)
    }
  }
  if raw.length() == 0 {
    return Err("platform_class_empty")
  }
  // 固定顺序，保证存储/信封稳定
  let out : Array[DeviceClass] = []
  for c in [Wear, Mobile, Wide, PC, Web] {
    if device_contains(raw, c) {
      out.push(c)
    }
  }
  Ok(out)
}

///|
fn parse_standard(s : String) -> Result[(Bool, String), String] {
  let v = platform_trim(s).to_lower()
  if v == "" || v == "auto" {
    return Ok((true, "auto"))
  }
  if v == "2in1" || v == "2 in 1" || v == "二合一" {
    return Ok((true, "2in1"))
  }
  if v == "independent" || v == "separate" || v == "独立" {
    return Ok((false, "independent"))
  }
  Err("invalid_standard:" + v)
}

///|
/// 构建计划（不询问）。
pub fn platform_plan(
  classes : Array[DeviceClass],
  standard~ : String = "auto",
) -> Result[PlatformPlan, String] {
  let parsed = parse_standard(standard)
  let (_, std) = match parsed {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let has_mobile = device_contains(classes, Mobile)
  let has_wide = device_contains(classes, Wide)
  let has_pc = device_contains(classes, PC)
  let eligible = has_mobile && has_wide && has_pc
  if std == "2in1" && !eligible {
    return Err("two_in_one_requires_mobile_wide_pc")
  }
  let two_in_one = eligible && std != "independent"
  Ok({
    classes,
    two_in_one,
    standard: if two_in_one { "2in1" } else { "independent" },
  })
}

///|
/// 意图推断（推荐设备类）。推荐只是建议，必须显式回答。
pub fn platform_infer(intent : String) -> Array[DeviceClass] {
  let lower = intent.to_lower()
  let has = fn(kws : Array[String]) -> Bool {
    for k in kws.iter() {
      if lower.contains(k) {
        return true
      }
    }
    false
  }
  if has(["手表", "表盘", "watch", "wearable", "手环", "穿戴", "wear os"]) {
    return [Wear]
  }
  if has(["折叠", "fold", "展开屏", "平板", "pad", "tablet", "绘图板", "ipad"]) {
    return [Mobile, Wide]
  }
  if has(["落地页", "官网", "landing", "marketing", "博客", "blog"]) {
    return [Web]
  }
  if has(["后台", "管理台", "dashboard", "admin", "saas", "控制台", "桌面", "desktop", "客户端", "ide", "工具"]) {
    return [PC]
  }
  if has(["全平台", "多端", "跨端", "2in1", "2 in 1", "桌面+移动"]) {
    return [Mobile, Wide, PC]
  }
  if has(["鸿蒙", "harmony", "harmonyos"]) {
    return [Mobile, Wide, PC]
  }
  if has(["移动", "app", "手机应用", "安卓", "ios", "小程序", "微信"]) {
    return [Mobile]
  }
  [Mobile]
}

///|
fn platform_infer_reason(intent : String) -> String {
  let lower = intent.to_lower()
  let has = fn(kws : Array[String]) -> Bool {
    for k in kws.iter() {
      if lower.contains(k) {
        return true
      }
    }
    false
  }
  if has(["手表", "表盘", "watch", "wearable", "手环", "穿戴", "wear os"]) {
    return "意图含穿戴语义（手表/表盘/watch）"
  }
  if has(["折叠", "fold", "展开屏", "平板", "pad", "tablet", "绘图板", "ipad"]) {
    return "意图含宽屏/折叠语义（平板/pad/折叠）"
  }
  if has(["落地页", "官网", "landing", "marketing", "博客", "blog"]) {
    return "意图是 Web 内容形态（落地页/官网/博客）"
  }
  if has(["后台", "管理台", "dashboard", "admin", "saas", "控制台", "桌面", "desktop", "客户端", "ide", "工具"]) {
    return "意图是桌面生产力形态（后台/桌面客户端）"
  }
  if has(["全平台", "多端", "跨端", "2in1", "2 in 1", "桌面+移动"]) {
    return "意图声明多端覆盖（移动+宽屏+桌面）"
  }
  if has(["鸿蒙", "harmony", "harmonyos"]) {
    return "意图含鸿蒙生态语义（统一设备类，不单独分平台）"
  }
  if has(["移动", "app", "手机应用", "安卓", "ios", "小程序", "微信"]) {
    return "意图是移动应用形态"
  }
  "意图未命中特定设备类信号，原型设计默认移动"
}

///|
/// Q1 追问信封。只有设备类缺失才追问；不再询问具体平台、折叠/pad 或
/// 鸿蒙 2in1——wide 已涵盖 pad/折叠，2in1 满足 mobile+wide+pc 自动启用。
pub fn platform_class_ask_json(intent : String) -> String {
  let recs : Array[String] = []
  for c in platform_infer(intent).iter() {
    recs.push("\"" + device_class_key(c) + "\"")
  }
  "{\"ok\":false,\"error\":\"platform_class_ask\"," +
  "\"question\":\"该设计应适配哪些设备类？\"," +
  "\"options\":[\"wear\",\"mobile\",\"wide\",\"pc\",\"web\"]," +
  "\"multi_select\":true,\"recommended\":[" +
  recs.join(",") +
  "],\"reason\":\"" +
  json_escape(platform_infer_reason(intent)) +
  "\",\"rules\":{\"mobile\":\"移动触控基线；宽屏同选时按宽屏适配\"," +
  "\"wide\":\"pad/折叠/宽屏统一，不单独追问\"," +
  "\"pc\":\"桌面单套标准，不再分 mac/win/harmony\"," +
  "\"wear\":\"穿戴单套标准，圆屏按内切检查\"," +
  "\"web\":\"浏览器单套，仅显式声明进入\"," +
  "\"2in1\":\"同时声明 mobile+wide+pc 时自动启用（standard=independent 可退出）\"}," +
  "\"next\":\"platform_class=<wear|mobile|wide|pc|web[,..]>&standard=<auto|2in1|independent>\"}"
}

///|
/// 询问树主入口：只问设备类；`standard` 缺省 auto。
/// Err 时载荷是可直接输出的 ask JSON（前缀为错误码）。
pub fn platform_plan_or_ask(
  intent : String,
  platform_class : String,
  standard : String,
) -> Result[PlatformPlan, String] {
  if platform_trim(platform_class) == "" {
    return Err("platform_class_ask:" + platform_class_ask_json(intent))
  }
  let classes = match device_class_parse_list(platform_class) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  platform_plan(classes, standard~)
}

///|
pub fn platform_ask_payload(e : String) -> String? {
  let prefix = "platform_class_ask:"
  if e.has_prefix(prefix) {
    Some(e[prefix.length():].to_owned())
  } else {
    None
  }
}

///|
fn device_profile(c : DeviceClass) -> DeviceProfile {
  match c {
    Wear => {
      key: "wear",
      label: "穿戴",
      canvas_w: 396.0,
      canvas_h: 484.0,
      touch_min: 44.0,
      touch_comfort: 48.0,
      pointer_min: 0.0,
      text_floor: 12.0,
      body_size: 15.0,
      safe_top: 0.0,
      safe_bottom: 0.0,
      margin: 12.0,
      grid_base: 8,
      columns: 4,
      nav: "vertical_pages",
      panes: 1,
      radius: "4 / 8 / 12 / 16 / 24 / 999",
      breakpoints: "600",
      motion: "100 / 200 / 300 / 500",
    }
    Mobile => {
      key: "mobile",
      label: "移动",
      canvas_w: 390.0,
      canvas_h: 844.0,
      touch_min: 44.0,
      touch_comfort: 48.0,
      pointer_min: 0.0,
      text_floor: 11.0,
      body_size: 15.0,
      safe_top: 44.0,
      safe_bottom: 24.0,
      margin: 16.0,
      grid_base: 8,
      columns: 4,
      nav: "bottom_tabs",
      panes: 1,
      radius: "4 / 8 / 12 / 16 / 24 / 999",
      breakpoints: "600 / 840 / 1200 / 1600",
      motion: "100 / 200 / 300 / 500",
    }
    Wide => {
      key: "wide",
      label: "宽屏（pad / 折叠）",
      canvas_w: 834.0,
      canvas_h: 1194.0,
      touch_min: 44.0,
      touch_comfort: 48.0,
      pointer_min: 24.0,
      text_floor: 11.0,
      body_size: 15.0,
      safe_top: 24.0,
      safe_bottom: 20.0,
      margin: 24.0,
      grid_base: 8,
      columns: 8,
      nav: "rail_sidebar",
      panes: 2,
      radius: "4 / 8 / 12 / 16 / 24 / 999",
      breakpoints: "600 / 840 / 1200 / 1600",
      motion: "100 / 200 / 300 / 500",
    }
    PC => {
      key: "pc",
      label: "桌面",
      canvas_w: 1440.0,
      canvas_h: 900.0,
      touch_min: 44.0,
      touch_comfort: 48.0,
      pointer_min: 24.0,
      text_floor: 10.0,
      body_size: 13.0,
      safe_top: 0.0,
      safe_bottom: 0.0,
      margin: 24.0,
      grid_base: 8,
      columns: 12,
      nav: "sidebar_toolbar",
      panes: 3,
      radius: "4 / 6 / 8 / 12 / 16 / 24",
      breakpoints: "600 / 840 / 1200 / 1600",
      motion: "100 / 200 / 300 / 500",
    }
    Web => {
      key: "web",
      label: "Web",
      canvas_w: 1440.0,
      canvas_h: 900.0,
      touch_min: 44.0,
      touch_comfort: 48.0,
      pointer_min: 24.0,
      text_floor: 12.0,
      body_size: 16.0,
      safe_top: 0.0,
      safe_bottom: 0.0,
      margin: 24.0,
      grid_base: 8,
      columns: 12,
      nav: "top_nav",
      panes: 2,
      radius: "4 / 8 / 12 / 16 / 24 / 999",
      breakpoints: "600 / 840 / 1200 / 1600",
      motion: "100 / 200 / 300 / 500",
    }
  }
}

///|
pub fn device_profiles() -> Array[DeviceProfile] {
  let out : Array[DeviceProfile] = []
  for c in [Wear, Mobile, Wide, PC, Web] {
    out.push(device_profile(c))
  }
  out
}

///|
pub fn platform_canvas(c : DeviceClass) -> (Double, Double) {
  let p = device_profile(c)
  (p.canvas_w, p.canvas_h)
}

///|
/// 逐设备类设计说明（设计文档 `## 设备适配` 节内容）。
pub fn platform_sections_md(plan : PlatformPlan) -> String {
  let sb = StringBuilder()
  sb.write_string("## 设备适配\n\n")
  for c in plan.classes.iter() {
    let p = device_profile(c)
    sb.write_string("### " + p.label + "（" + p.key + "）\n")
    sb.write_string(
      "- 画布：" +
      p.canvas_w.to_int().to_string() +
      "×" +
      p.canvas_h.to_int().to_string() +
      "（组内所有页面画板必须同尺寸）\n",
    )
    sb.write_string(
      "- 字号阶：Display 32 / Title 24 / Body " +
      p.body_size.to_int().to_string() +
      " / Caption " +
      p.text_floor.to_int().to_string() +
      "（正文 " +
      p.body_size.to_int().to_string() +
      "，最小 " +
      p.text_floor.to_int().to_string() +
      "）\n",
    )
    let pointer_note = if p.pointer_min > 0.0 {
      "；指针 " + p.pointer_min.to_int().to_string()
    } else {
      ""
    }
    sb.write_string(
      "- 触控/指针：触控 " +
      p.touch_min.to_int().to_string() +
      " / 舒适 " +
      p.touch_comfort.to_int().to_string() +
      pointer_note +
      "\n",
    )
    sb.write_string("- 圆角：" + p.radius + "\n")
    sb.write_string(
      "- 栅格：" +
      p.columns.to_string() +
      " 列 / 边距 " +
      p.margin.to_int().to_string() +
      "\n",
    )
    sb.write_string("- 断点：" + p.breakpoints + "\n")
    sb.write_string(
      "- 安全区：顶部 " +
      p.safe_top.to_int().to_string() +
      " / 底部 " +
      p.safe_bottom.to_int().to_string() +
      "\n",
    )
    sb.write_string("- 导航：" + p.nav + "\n")
    sb.write_string("- 动效：" + p.motion + " ms\n\n")
  }
  if plan.two_in_one {
    sb.write_string("### 2in1（mobile+wide+pc）\n")
    sb.write_string("- 窗口尺寸类：Compact <600 / Medium 600–839 / Expanded 840–1199 / Large 1200–1599 / XLarge ≥1600\n")
    sb.write_string("- 分栏：1 / 1 / 2 / 3 / 3\n")
    sb.write_string("- 输入：触控 / 触控 / 触控+键盘 / 键鼠 / 键鼠\n")
    sb.write_string("- 连续性：滚动位、表单草稿、选中项、播放进度、导航语义在断点切换时保持\n")
    sb.write_string("- 窗口化：标题栏 32–48；最小窗口 320×480；窄窗口模态降级为 sheet\n")
    sb.write_string("- 画板尺寸：同一窗口尺寸类的所有页面画板必须同尺寸\n\n")
  }
  sb.to_string()
}

///|
fn platform_doc_has_heading(doc : String, aliases : Array[String]) -> Bool {
  for line in doc.split("\n").iter() {
    let t = platform_trim(line.to_owned())
    if !t.has_prefix("#") {
      continue
    }
    let lower = t.to_lower()
    for a in aliases.iter() {
      if lower.contains(a) {
        return true
      }
    }
  }
  false
}

///|
/// 设计文档逐设备类节缺失检测（docs §5.4）。
pub fn design_doc_platform_gaps(
  doc : String,
  plan : PlatformPlan,
) -> Array[String] {
  let gaps : Array[String] = []
  if !doc.contains("## 设备适配") && !doc.contains("## 平台适配") {
    gaps.push("设备适配伞节缺失：需要 `## 设备适配` 与每设备类 `###` 小节")
  }
  for c in plan.classes.iter() {
    let aliases = match c {
      Wear => ["wear", "穿戴", "手表"]
      Mobile => ["mobile", "移动", "手机"]
      Wide => ["wide", "宽屏", "pad", "平板", "折叠", "tablet"]
      PC => ["pc", "桌面", "desktop"]
      Web => ["web", "浏览器", "browser"]
    }
    if !platform_doc_has_heading(doc, aliases) {
      gaps.push(
        "设备类节缺失：" +
        device_class_key(c) +
        "（" +
        device_class_label(c) +
        "）",
      )
    }
  }
  if plan.two_in_one &&
    !platform_doc_has_heading(doc, ["2in1", "2 in 1", "二合一", "two in one"]) {
    gaps.push("2in1 节缺失：需要 `### 2in1`（窗口尺寸类/分栏/输入切换/状态连续）")
  }
  gaps
}

///|
/// 从设计文档剥离设备适配伞节，避免设备数值污染全局 spec。
pub fn design_doc_strip_platform_sections(doc : String) -> String {
  let sb = StringBuilder()
  let mut skipping = false
  let mut first = true
  for line in doc.split("\n").iter() {
    let t = platform_trim(line.to_owned())
    if t.has_prefix("## ") &&
      (t.contains("设备适配") || t.contains("平台适配")) {
      skipping = true
      continue
    }
    if skipping && t.has_prefix("## ") {
      skipping = false
    }
    if skipping {
      continue
    }
    if !first {
      sb.write_string("\n")
    }
    first = false
    sb.write_string(line.to_owned())
  }
  sb.to_string()
}

///|
pub fn device_profile_json(c : DeviceClass) -> String {
  let p = device_profile(c)
  "{\"key\":\"" +
  p.key +
  "\",\"label\":\"" +
  json_escape(p.label) +
  "\",\"canvas\":{\"width\":" +
  p.canvas_w.to_string() +
  ",\"height\":" +
  p.canvas_h.to_string() +
  "},\"input\":{\"touch_min\":" +
  p.touch_min.to_string() +
  ",\"touch_comfortable\":" +
  p.touch_comfort.to_string() +
  ",\"pointer_min\":" +
  p.pointer_min.to_string() +
  "},\"type\":{\"body\":" +
  p.body_size.to_string() +
  ",\"min\":" +
  p.text_floor.to_string() +
  "},\"safe\":{\"top\":" +
  p.safe_top.to_string() +
  ",\"bottom\":" +
  p.safe_bottom.to_string() +
  "},\"margin\":" +
  p.margin.to_string() +
  ",\"grid\":{\"base\":" +
  p.grid_base.to_string() +
  ",\"columns\":" +
  p.columns.to_string() +
  "},\"nav\":\"" +
  p.nav +
  "\",\"panes\":" +
  p.panes.to_string() +
  ",\"radius\":\"" +
  p.radius +
  "\",\"breakpoints\":\"" +
  p.breakpoints +
  "\",\"motion\":\"" +
  p.motion +
  "\"}"
}

///|
/// 全设备类档案 JSON（CLI `platform-standards`）。
pub fn platform_profiles_json() -> String {
  let items : Array[String] = []
  for c in [Wear, Mobile, Wide, PC, Web] {
    items.push("\"" + device_class_key(c) + "\":" + device_profile_json(c))
  }
  "{\"schema\":\"moonviz-device-profiles\",\"version\":3," +
  "\"model\":\"unified-device-classes\",\"device_classes\":{" +
  items.join(",") +
  "},\"two_in_one\":{\"requires\":[\"mobile\",\"wide\",\"pc\"]," +
  "\"default\":\"auto\",\"opt_out\":\"independent\"," +
  "\"size_classes\":[" +
  "{\"key\":\"compact\",\"max\":599,\"panes\":1,\"nav\":\"bottom_tabs\"}," +
  "{\"key\":\"medium\",\"min\":600,\"max\":839,\"panes\":1,\"nav\":\"rail\"}," +
  "{\"key\":\"expanded\",\"min\":840,\"max\":1199,\"panes\":2,\"nav\":\"sidebar\"}," +
  "{\"key\":\"large\",\"min\":1200,\"max\":1599,\"panes\":3,\"nav\":\"sidebar_toolbar\"}," +
  "{\"key\":\"xlarge\",\"min\":1600,\"panes\":3,\"nav\":\"sidebar_toolbar_inspector\"}" +
  "]},\"inquiry\":{\"options\":[\"wear\",\"mobile\",\"wide\",\"pc\",\"web\"]," +
  "\"multi_select\":true,\"ask_error\":\"platform_class_ask\"," +
  "\"no_platform_questions\":true}," +
  "\"rules\":{\"artboard_consistency\":{\"scope\":\"same device class + same form factor/orientation\"," +
  "\"rule\":\"all independent page artboards must have exactly equal width and height\"," +
  "\"baseline\":\"first declared board or device-class canvas; project baseline overrides\"," +
  "\"exceptions\":[\"modal\",\"sheet\",\"overlay\",\"component preview\"]," +
  "\"violation\":\"artboard_size_inconsistent\",\"severity\":\"hard\"," +
  "\"group_key\":\"device_class + form_factor\"}}}"
}

///|
/// 计划摘要（生成信封字段）。
pub fn platform_envelope_summary(plan : PlatformPlan) -> String {
  let cs : Array[String] = []
  for c in plan.classes.iter() {
    cs.push("\"" + device_class_key(c) + "\"")
  }
  "\"platform_class\":[" +
  cs.join(",") +
  "],\"two_in_one\":" +
  (if plan.two_in_one { "true" } else { "false" }) +
  ",\"platform_standard\":\"" +
  plan.standard +
  "\""
}

///|
/// 会话态存储（随 Project.platform_spec）：
/// `platform_class=mobile,wide,pc;standard=2in1`
pub fn platform_store(plan : PlatformPlan) -> String {
  let cs : Array[String] = []
  for c in plan.classes.iter() {
    cs.push(device_class_key(c))
  }
  "platform_class=" +
  cs.join(",") +
  ";standard=" +
  (if plan.two_in_one { "2in1" } else { "independent" })
}

///|
pub fn platform_from_store(s : String) -> PlatformPlan? {
  if platform_trim(s) == "" {
    return None
  }
  let mut platform_class = ""
  let mut standard = ""
  for part in s.split(";").iter() {
    let item = platform_trim(part.to_owned())
    if item.has_prefix("platform_class=") {
      platform_class = item[15:].to_owned()
    } else if item.has_prefix("standard=") {
      standard = item[9:].to_owned()
    }
  }
  match platform_plan_or_ask("", platform_class, standard) {
    Ok(plan) => Some(plan)
    Err(_) => None
  }
}

///|
fn platform_is_interactive(comp : String) -> Bool {
  comp == "button" ||
  comp == "chip" ||
  comp == "fab" ||
  comp == "tab_bar" ||
  comp == "list_item" ||
  comp == "switch" ||
  comp == "slider" ||
  comp == "search_bar" ||
  comp == "text_input" ||
  comp == "icon_button" ||
  comp == "checkbox" ||
  comp == "radio" ||
  comp == "segmented_control"
}

///|
fn platform_is_caption(comp : String) -> Bool {
  comp.contains("caption") ||
  comp.contains("footnote") ||
  comp.contains("overline") ||
  comp == "badge" ||
  comp == "tag"
}

///|
fn platform_size_fixed(s : SizeSpec) -> Double? {
  match s {
    Fixed(v) => Some(v)
    _ => None
  }
}

///|
fn platform_board_class(
  name : String,
  plan : PlatformPlan,
  width : Double,
) -> (DeviceClass, Bool) {
  let lower = name.to_lower()
  let tags : Array[(String, DeviceClass)] = [
    ("[wear]", Wear),
    ("[穿戴]", Wear),
    ("[mobile]", Mobile),
    ("[手机]", Mobile),
    ("[wide]", Wide),
    ("[宽屏]", Wide),
    ("[平板]", Wide),
    ("[pc]", PC),
    ("[桌面]", PC),
    ("[web]", Web),
    ("[浏览器]", Web),
  ]
  for pair in tags.iter() {
    if lower.contains(pair.0) {
      return (pair.1, true)
    }
  }
  if lower.contains("[2in1") || lower.contains("[二合一]") {
    if width < 840.0 {
      return (Mobile, true)
    }
    if width < 1200.0 {
      return (Wide, true)
    }
    return (PC, true)
  }
  if plan.classes.length() > 0 {
    return (plan.classes[0], false)
  }
  (Mobile, false)
}

///|
fn platform_has_component(ab : ArtboardMeta, names : Array[String]) -> Bool {
  for id in ab.doc.nodes.keys() {
    match ab.doc.nodes.get(id) {
      None => ()
      Some(n) =>
        for want in names.iter() {
          if n.component == want {
            return true
          }
        }
    }
  }
  false
}

///|
/// 设备维度遵从校验（design_compliance 第 5 项）：
/// 1. 输入闸：触控类按 44，桌面/Web 按指针 24（触屏模式另按 44）；
/// 2. 字号下限：正文 < 设备类下限（caption/footnote 例外）；
/// 3. 安全区：整宽 app_bar 落在顶部安全区内；
/// 4. 2in1 分栏：≥840 的 2in1 板缺侧栏/分栏容器时给提示。
/// 只报不修，首 16 条截断。
pub fn platform_compliance_violations(
  ab : ArtboardMeta,
  plan : PlatformPlan,
) -> Array[String] {
  let out : Array[String] = []
  if plan.classes.length() == 0 {
    return out
  }
  let pair = platform_board_class(ab.name, plan, ab.width)
  let cls = pair.0
  let tagged = pair.1
  let p = device_profile(cls)
  let pointer_class = cls == PC || cls == Web
  let min_target = if pointer_class { p.pointer_min } else { p.touch_min }
  for id in ab.doc.nodes.keys() {
    if out.length() >= 16 {
      break
    }
    match ab.doc.nodes.get(id) {
      None => ()
      Some(n) => {
        if platform_is_interactive(n.component) {
          let w = match platform_size_fixed(n.width) {
            Some(v) => v
            None => 0.0
          }
          let h = match platform_size_fixed(n.height) {
            Some(v) => v
            None => 0.0
          }
          if w > 0.0 && h > 0.0 {
            let small = if w < h { w } else { h }
            if small < min_target - 0.5 {
              out.push(
                "touch: " +
                id +
                " 可点尺寸 " +
                small.to_int().to_string() +
                " < 设备闸 " +
                min_target.to_int().to_string() +
                "（" +
                p.label +
                "）",
              )
            }
          }
        }
        let is_text = match n.kind {
          Text => true
          _ => false
        }
        if is_text &&
          n.text != "" &&
          n.style.font_size > 0.0 &&
          !platform_is_caption(n.component) &&
          n.style.font_size < p.text_floor - 0.5 {
          out.push(
            "type_floor: " +
            id +
            " 字号 " +
            n.style.font_size.to_int().to_string() +
            " < 设备可读下限 " +
            p.text_floor.to_int().to_string() +
            "（" +
            p.label +
            "）",
          )
        }
        if (n.component == "app_bar" || n.component == "nav_bar") &&
          p.safe_top > 0.0 {
          if platform_size_fixed(n.width) is Some(w) && w >= ab.width - 1.0 {
            match n.y {
              Fixed(y) =>
                if y < p.safe_top - 0.5 {
                  out.push(
                    "safe_area: " +
                    id +
                    " 顶部条落在安全区内（" +
                    p.label +
                    " 顶部安全区 " +
                    p.safe_top.to_int().to_string() +
                    "）",
                  )
                }
              _ => ()
            }
          }
        }
      }
    }
  }
  if tagged &&
    ab.width >= 840.0 &&
    (ab.name.to_lower().contains("[2in1") ||
      ab.name.to_lower().contains("[二合一]")) &&
    !platform_has_component(ab, [
      "sidebar",
      "side_nav",
      "navigation_view",
      "split_view",
      "list_detail",
    ]) {
    out.push("panes: 2in1 板宽 ≥840 但缺侧栏/分栏容器（sidebar/split_view）")
  }
  out
}

// ---------------------------------------------------------------------------
// §1.11 画板尺寸一致性（hard）
// ---------------------------------------------------------------------------

///|
pub(all) struct ArtboardSizeIssue {
  group : String
  artboard : String
  width : Double
  height : Double
  baseline_width : Double
  baseline_height : Double
}

///|
fn platform_is_aux_board(name : String) -> Bool {
  let lower = name.to_lower()
  lower.contains("[modal]") ||
  lower.contains("[sheet]") ||
  lower.contains("[overlay]") ||
  lower.contains("[component]") ||
  lower.contains("[preview]") ||
  lower.contains("modal") ||
  lower.contains("sheet") ||
  lower.contains("overlay") ||
  lower.contains("component") ||
  lower.contains("preview") ||
  lower.contains("弹窗") ||
  lower.contains("浮层") ||
  lower.contains("组件") ||
  lower.contains("预览")
}

///|
fn platform_2in1_group(name : String, width : Double) -> String? {
  let lower = name.to_lower()
  if !lower.contains("[2in1") && !lower.contains("[二合一]") {
    return None
  }
  // [2in1:840] / [2in1 840] / [2in1]：显式宽度优先，否则按窗口类分桶
  let mut bucket = ""
  let start = match lower.find("[2in1") {
    Some(i) => i + 5
    None => return Some("2in1:" + platform_size_bucket(width))
  }
  let rest = lower[start:].to_owned()
  let stop = match rest.find("]") {
    Some(i) => i
    None => rest.length()
  }
  let inside = rest[0:stop].to_owned()
  if inside.contains(":") {
    let pair = inside.split(":").collect()
    if pair.length() >= 2 {
      bucket = platform_trim(pair[1].to_owned())
    }
  }
  if bucket == "" {
    bucket = platform_size_bucket(width)
  }
  Some("2in1:" + bucket)
}

///|
fn platform_size_bucket(width : Double) -> String {
  if width < 600.0 {
    "compact"
  } else if width < 840.0 {
    "medium"
  } else if width < 1200.0 {
    "expanded"
  } else if width < 1600.0 {
    "large"
  } else {
    "xlarge"
  }
}

///|
fn platform_board_group(name : String, width : Double, height : Double) -> String {
  match platform_2in1_group(name, width) {
    Some(g) => g
    None => {
      let lower = name.to_lower()
      let cls = if lower.contains("[wear]") || lower.contains("[穿戴]") {
        "wear"
      } else if lower.contains("[mobile]") || lower.contains("[手机]") {
        "mobile"
      } else if lower.contains("[wide]") ||
        lower.contains("[宽屏]") ||
        lower.contains("[平板]") {
        "wide"
      } else if lower.contains("[pc]") || lower.contains("[桌面]") {
        "pc"
      } else if lower.contains("[web]") || lower.contains("[浏览器]") {
        "web"
      } else if width >= 1200.0 {
        "pc"
      } else if width >= 840.0 {
        "wide"
      } else {
        "mobile"
      }
      let orientation = if height >= width { "portrait" } else { "landscape" }
      cls + ":" + orientation
    }
  }
}

///|
/// 画板尺寸一致性检查：同设备类/同形态的独立页面画板必须逐值同尺寸。
/// 返回全部偏离板；空数组 = 通过。
pub fn Project::artboard_size_consistency_issues(
  self : Project,
) -> Array[ArtboardSizeIssue] {
  let ids : Array[String] = []
  for k in self.artboards.keys() {
    ids.push(k)
  }
  // 稳定排序，保证基线与报告可复现
  let n = ids.length()
  for a in 0..<n {
    for b in 0..<(n - 1 - a) {
      if ids[b] > ids[b + 1] {
        let tmp = ids[b]
        ids[b] = ids[b + 1]
        ids[b + 1] = tmp
      }
    }
  }
  // group -> [(id, w, h)]
  let groups : Map[String, Array[(String, Double, Double)]] = Map([])
  for id in ids.iter() {
    match self.artboards.get(id) {
      None => ()
      Some(ab) => {
        if platform_is_aux_board(ab.name) {
          continue
        }
        let key = platform_board_group(ab.name, ab.width, ab.height)
        let list = match groups.get(key) {
          Some(v) => v
          None => {
            let fresh : Array[(String, Double, Double)] = []
            groups.set(key, fresh)
            fresh
          }
        }
        list.push((ab.id, ab.width, ab.height))
      }
    }
  }
  let out : Array[ArtboardSizeIssue] = []
  for key in groups.keys() {
    match groups.get(key) {
      None => ()
      Some(list) => {
        if list.length() <= 1 {
          continue
        }
        // 基线 = 组内出现次数最多的尺寸（并列取先出现）
        let mut best_w = list[0].1
        let mut best_h = list[0].2
        let mut best_count = 0
        for cand in list.iter() {
          let mut count = 0
          for other in list.iter() {
            if other.1 == cand.1 && other.2 == cand.2 {
              count = count + 1
            }
          }
          if count > best_count {
            best_count = count
            best_w = cand.1
            best_h = cand.2
          }
        }
        for item in list.iter() {
          let (id, w, h) = item
          if w != best_w || h != best_h {
            out.push({
              group: key,
              artboard: id,
              width: w,
              height: h,
              baseline_width: best_w,
              baseline_height: best_h,
            })
          }
        }
      }
    }
  }
  out
}

///|
pub fn Project::artboard_consistency_json(self : Project) -> String {
  let issues = self.artboard_size_consistency_issues()
  let parts : Array[String] = []
  for i in issues.iter() {
    parts.push(
      "{\"code\":\"artboard_size_inconsistent\",\"group\":\"" +
      json_escape(i.group) +
      "\",\"artboard\":\"" +
      json_escape(i.artboard) +
      "\",\"width\":" +
      i.width.to_int().to_string() +
      ",\"height\":" +
      i.height.to_int().to_string() +
      ",\"baseline_width\":" +
      i.baseline_width.to_int().to_string() +
      ",\"baseline_height\":" +
      i.baseline_height.to_int().to_string() +
      "}",
    )
  }
  let checked = self.artboards.length()
  "{\"ok\":" +
  (if issues.length() == 0 { "true" } else { "false" }) +
  ",\"checked\":" +
  checked.to_string() +
  ",\"issues\":[" +
  parts.join(",") +
  "],\"count\":" +
  issues.length().to_string() +
  ",\"hard\":" +
  issues.length().to_string() +
  "}"
}

///|
pub fn Project::artboard_consistency_hard_summary(self : Project) -> Array[String] {
  let out : Array[String] = []
  for i in self.artboard_size_consistency_issues().iter() {
    out.push(
      "artboard_size_inconsistent: " +
      i.artboard +
      " " +
      i.width.to_int().to_string() +
      "×" +
      i.height.to_int().to_string() +
      "（组 " +
      i.group +
      " 基线 " +
      i.baseline_width.to_int().to_string() +
      "×" +
      i.baseline_height.to_int().to_string() +
      "）",
    )
  }
  out
}

// ---------------------------------------------------------------------------
// 设备类变体
// ---------------------------------------------------------------------------

///|
fn device_variant_family(c : DeviceClass) -> String {
  match c {
    Wear => "wear"
    Mobile => "mobile"
    Wide => "mobile"
    PC => "desktop"
    Web => "desktop"
  }
}

///|
fn pv_scale_size(s : SizeSpec, f : Double) -> SizeSpec {
  match s {
    Fixed(v) => Fixed(v * f)
    _ => s
  }
}

///|
fn pv_scale_pos_x(p : PosSpec, f : Double) -> PosSpec {
  match p {
    Fixed(v) => Fixed(v * f)
    AlignStart(v) => AlignStart(v * f)
    _ => p
  }
}

///|
fn pv_scale_pos_y(p : PosSpec, f : Double) -> PosSpec {
  match p {
    Fixed(v) => Fixed(v * f)
    AlignStart(v) => AlignStart(v * f)
    _ => p
  }
}

///|
fn pv_copy_subtree(
  src : Document,
  dst : Document,
  id : String,
  parent_id : String,
) -> Unit {
  match src.nodes.get(id) {
    None => ()
    Some(n) => {
      let _ = dst.insert_node({ ..n, children: [] }, parent_id)
      for cid in n.children.iter() {
        pv_copy_subtree(src, dst, cid, id)
      }
    }
  }
}

///|
/// 只缩放几何相关的描边/模糊；font_size 与 corner_radius 必须与源板
/// 逐值一致——乘缩放因子会让 24→48.94、999→2037.1，comply 的
/// type/radius 维度随即违规。
fn pv_scale_styles(doc : Document, f : Double) -> Unit {
  if f <= 0.0 || (f - 1.0).abs() < 0.001 {
    return
  }
  for id in doc.nodes.keys() {
    if id == doc.root_id {
      continue
    }
    let _ = doc.update_node(id, fn(n) {
      let st = n.style
      {
        ..n,
        style: {
          ..st,
          stroke_width: st.stroke_width * f,
          blur: st.blur * f,
        },
      }
    })
  }
}

///|
fn pv_src_class(src : ArtboardMeta) -> DeviceClass? {
  let lower = src.name.to_lower()
  let tags : Array[(String, DeviceClass)] = [
    ("[wear]", Wear),
    ("[穿戴]", Wear),
    ("[mobile]", Mobile),
    ("[手机]", Mobile),
    ("[wide]", Wide),
    ("[宽屏]", Wide),
    ("[平板]", Wide),
    ("[pc]", PC),
    ("[桌面]", PC),
    ("[web]", Web),
    ("[浏览器]", Web),
  ]
  for pair in tags.iter() {
    if lower.contains(pair.0) {
      return Some(pair.1)
    }
  }
  if src.width >= 1200.0 {
    Some(PC)
  } else if src.width >= 840.0 {
    Some(Wide)
  } else if src.width <= 500.0 && src.height <= 600.0 {
    Some(Wear)
  } else {
    Some(Mobile)
  }
}

///|
fn pv_src_family(src : ArtboardMeta) -> String {
  let lower = src.name.to_lower()
  let tags : Array[(String, DeviceClass)] = [
    ("[wear]", Wear),
    ("[穿戴]", Wear),
    ("[mobile]", Mobile),
    ("[手机]", Mobile),
    ("[wide]", Wide),
    ("[宽屏]", Wide),
    ("[平板]", Wide),
    ("[pc]", PC),
    ("[桌面]", PC),
    ("[web]", Web),
    ("[浏览器]", Web),
  ]
  for pair in tags.iter() {
    if lower.contains(pair.0) {
      return device_variant_family(pair.1)
    }
  }
  if src.width >= 1000.0 {
    "desktop"
  } else if src.width >= 600.0 {
    "mobile"
  } else if src.height <= 600.0 {
    "wear"
  } else {
    "mobile"
  }
}

///|
/// 方括号内是否为设备类标签（变体命名去重用）。
fn pv_is_device_tag(inside : String) -> Bool {
  match inside {
    "wear" | "穿戴" | "mobile" | "手机" | "wide" | "宽屏" | "平板" | "pc" |
    "桌面" | "web" | "浏览器" | "二合一" | "2 in 1" => true
    _ => inside.has_prefix("2in1")
  }
}

///|
/// 剥离源板名里的设备类标签：`home [mobile]` → `home`。
/// 变体名必须只保留一组方括号——`home [mobile] [wide]` 会让 §1.11
/// 先命中旧标签，把宽屏板误分到 mobile:portrait。
fn pv_base_name(name : String) -> String {
  let sb = StringBuilder()
  let n = name.length()
  let mut i = 0
  while i < n {
    let c = char_at2(name, i)
    if c == "[" {
      let rest = name[i:].to_owned()
      let close = match rest.find("]") {
        Some(k) => i + k
        None => -1
      }
      if close >= 0 &&
        pv_is_device_tag(name[i + 1:close].to_owned().to_lower()) {
        i = close + 1
        continue
      }
    }
    sb.write_string(c)
    i = i + 1
  }
  sb.to_string().trim().to_owned()
}

///|
/// 复制源树到按目标画布适配的暂存文档；返回该变体的布局 hard 数。
/// 只有 hard == 0 才写入项目——hard>0 时同 id 旧板原样保留（不先删后写）。
pub fn pv_make_variant(
  proj : Project,
  src : ArtboardMeta,
  vid : String,
  display_name : String,
  tw : Double,
  th : Double,
) -> Int {
  let vdoc = Document::new({ width: tw, height: th, })
  match src.doc.nodes.get(src.doc.root_id) {
    None => ()
    Some(r) =>
      for cid in r.children.iter() {
        pv_copy_subtree(src.doc, vdoc, cid, vdoc.root_id)
      }
  }
  let _ = vdoc.update_node(vdoc.root_id, fn(n) {
    { ..n, width: Fixed(tw), height: Fixed(th) }
  })
  let root_layout = match vdoc.nodes.get(vdoc.root_id) {
    Some(rn) => rn.layout
    None => None
  }
  match root_layout {
    None => {
      let bp : Breakpoint = {
        name: "device",
        width: tw,
        height: th,
        columns: 12,
        description: "",
      }
      let layout = solve(vdoc)
      let mut min_x = 1.0e18
      let mut min_y = 1.0e18
      let mut max_x = -1.0e18
      let mut max_y = -1.0e18
      let mut has = false
      for id in vdoc.nodes.keys() {
        if id != vdoc.root_id {
          match layout.rect_of(id) {
            Some(r) => {
              has = true
              if r.x < min_x {
                min_x = r.x
              }
              if r.y < min_y {
                min_y = r.y
              }
              if r.x + r.width > max_x {
                max_x = r.x + r.width
              }
              if r.y + r.height > max_y {
                max_y = r.y + r.height
              }
            }
            None => ()
          }
        }
      }
      if has && max_x > min_x && max_y > min_y {
        let sx = (tw - 48.0) / (max_x - min_x)
        let sy = (th - 48.0) / (max_y - min_y)
        let mut f = if sx < sy { sx } else { sy }
        if f > 3.0 {
          f = 3.0
        }
        adapt_absolute(vdoc, bp)
        pv_scale_styles(vdoc, f)
      }
    }
    Some(_) => {
      let sx = if src.width > 0.0 { tw / src.width } else { 1.0 }
      let sy = if src.height > 0.0 { th / src.height } else { 1.0 }
      let mut f = if sx < sy { sx } else { sy }
      if f > 1.5 {
        f = 1.5
      }
      for id in vdoc.nodes.keys() {
        if id == vdoc.root_id {
          continue
        }
        let _ = vdoc.update_node(id, fn(n) {
          {
            ..n,
            width: pv_scale_size(n.width, sx),
            height: pv_scale_size(n.height, sy),
            x: pv_scale_pos_x(n.x, sx),
            y: pv_scale_pos_y(n.y, sy),
          }
        })
      }
      pv_scale_styles(vdoc, f)
    }
  }
  let audit = layout_audit_document(vid, vdoc)
  let mut hard = 0
  for i in audit.iter() {
    if i.severity == "hard" {
      hard = hard + 1
    }
  }
  if hard == 0 {
    proj.artboards.set(
      vid,
      { id: vid, name: display_name, width: tw, height: th, doc: vdoc },
    )
    proj.revision = proj.revision + 1
  }
  hard
}

///|
/// 源板名是否带指定设备类的标签：英文 key 与中文别名同权。
/// 用于「源板自身设备类不重复生成变体」的跳过判定——只匹配显式标签，
/// 2in1 窗口标签不参与（它有自己的窗口尺寸变体通道）。
fn pv_has_class_tag(name : String, cls : DeviceClass) -> Bool {
  let lower = name.to_lower()
  match cls {
    Wear => lower.contains("[wear]") || lower.contains("[穿戴]")
    Mobile => lower.contains("[mobile]") || lower.contains("[手机]")
    Wide =>
      lower.contains("[wide]") ||
      lower.contains("[宽屏]") ||
      lower.contains("[平板]")
    PC => lower.contains("[pc]") || lower.contains("[桌面]")
    Web => lower.contains("[web]") || lower.contains("[浏览器]")
  }
}

///|
/// 生成设备类变体：同族画布适配 + `[设备类]` 板名 + 几何适配
/// （字号/圆角保持源板值，hard>0 的变体不写入项目）。
/// 跨族不自动克隆（手机内容不能直接当 PC/穿戴设计），在 skipped 列出。
/// 变体仍逐板布局审计，hard 数与 discarded 随信封上报。
pub fn Project::generate_platform_variants(
  self : Project,
  source~ : String,
  plan~ : PlatformPlan,
) -> Result[String, String] {
  let src = match self.artboards.get(source) {
    None => return Err("unknown_artboard:" + source)
    Some(a) => a
  }
  let src_family = pv_src_family(src)
  let variants : Array[String] = []
  let skipped : Array[String] = []
  let src_lower = src.name.to_lower()
  let src_class = pv_src_class(src)
  // 变体名 = 去重后的基名 + 一组 [设备类]；源板旧标签先剥离
  let base_name = {
    let b = pv_base_name(src.name)
    if b == "" {
      source
    } else {
      b
    }
  }
  let mut src_has_tag = false
  for tag in [
    "[wear]", "[穿戴]", "[mobile]", "[手机]", "[wide]", "[宽屏]", "[平板]",
    "[pc]", "[桌面]", "[web]", "[浏览器]", "[2in1", "[二合一]",
  ] {
    if src_lower.contains(tag) {
      src_has_tag = true
    }
  }
  for cls in plan.classes.iter() {
    let fam = device_variant_family(cls)
    let key = device_class_key(cls)
    if fam != src_family {
      skipped.push("\"" + key + "\"")
      continue
    }
    // 源板未打标签时，它本身就是该设备类的页面：不再复制一份同名板；
    // 只生成其它同族类（如 mobile 源 → wide）。
    if !src_has_tag && src_class is Some(c) && c == cls {
      skipped.push("\"" + key + "\"")
      continue
    }
    // 源板已打设备类标签（英文或中文别名）时，同类不再重复生成
    if pv_has_class_tag(src.name, cls) {
      skipped.push("\"" + key + "\"")
      continue
    }
    let (tw, th) = platform_canvas(cls)
    let display_name = base_name + " [" + key + "]"
    let vid = sanitize_id(source + "_" + key)
    let hard = pv_make_variant(self, src, vid, display_name, tw, th)
    variants.push(
      "{\"artboard\":\"" +
      json_escape(vid) +
      "\",\"device_class\":\"" +
      key +
      "\",\"width\":" +
      tw.to_int().to_string() +
      ",\"height\":" +
      th.to_int().to_string() +
      ",\"hard\":" +
      hard.to_string() +
      ",\"discarded\":" +
      (if hard > 0 { "true" } else { "false" }) +
      "}",
    )
  }
  // 2in1 窗口尺寸变体：600 / 840 / 1200 / 1600 宽，每类独立分组
  let two_variants : Array[String] = []
  if plan.two_in_one {
    let widths : Array[(String, Double)] = [
      ("600", 600.0),
      ("840", 840.0),
      ("1200", 1200.0),
      ("1600", 1600.0),
    ]
    for pair in widths.iter() {
      let (label, tw) = pair
      let th = 900.0
      let vid = sanitize_id(source + "_2in1_" + label)
      let display_name = base_name + " [2in1:" + label + "]"
      let hard = pv_make_variant(self, src, vid, display_name, tw, th)
      two_variants.push(
        "{\"artboard\":\"" +
        json_escape(vid) +
        "\",\"window_class\":\"" +
        label +
        "\",\"width\":" +
        tw.to_int().to_string() +
        ",\"height\":" +
        th.to_int().to_string() +
        ",\"hard\":" +
        hard.to_string() +
        ",\"discarded\":" +
        (if hard > 0 { "true" } else { "false" }) +
        "}",
      )
    }
  }
  if variants.length() == 0 && two_variants.length() == 0 {
    return Err("platform_variants_empty:同族设备类不在 plan 内")
  }
  Ok(
    "{\"ok\":true,\"source\":\"" +
    json_escape(source) +
    "\",\"family\":\"" +
    src_family +
    "\",\"two_in_one\":" +
    (if plan.two_in_one { "true" } else { "false" }) +
    ",\"variants\":[" +
    variants.join(",") +
    "],\"two_in_one_variants\":[" +
    two_variants.join(",") +
    "],\"skipped\":[" +
    skipped.join(",") +
    "]}",
  )
}
