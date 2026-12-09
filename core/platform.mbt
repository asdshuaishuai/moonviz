///|
/// 平台设计标准层（0.3）：设备类询问 → 平台档案 → 美学解析 → 遵从校验。
///
/// 单一事实源：`docs/13-platform-standards.md`（v2.1）与
/// `docs/platform-profiles.json`。本文件是 §3–§6 的可执行落地。
///
/// 询问层级（docs §3，顺序固定，不可跳步）：
///   设备类 →（含移动）折叠/pad →（全平台或移动+PC）鸿蒙 2in1
///   →（含移动）设计标准 → 输出文档
///
/// 三条需求方规则（不可回退）：
/// 1. PC 三标准（mac/win/harmony_pc）独立成文，选定 PC 不再追问；
/// 2. 移动三标准（ios/android/harmony_phone）默认统一 apple 美学，
///    强制声明才独立；交互始终按平台档案；
/// 3. 穿戴/折叠/pad 不声明不做独立适配；全平台默认不含 web。
pub(all) enum PlatformKind {
  IOS
  Android
  HarmonyPhone
  Mac
  Win
  HarmonyPC
  Web
  WatchApple
  WatchAndroid
  HarmonyWatch
  Foldable
  Tablet
}

///|
/// 设备类（询问树 Q1 的选项）。`All` 表示全平台 = 移动 + PC + 穿戴，
/// **不含 web**（web 只能显式选）。
pub(all) enum DeviceClass {
  ClassAll
  ClassWeb
  ClassMobile
  ClassWear
  ClassPC
}

///|
/// 平台序号（MoonBit 枚举无内建 ==；等值判定走序号）。
fn platform_index(k : PlatformKind) -> Int {
  match k {
    IOS => 0
    Android => 1
    HarmonyPhone => 2
    Mac => 3
    Win => 4
    HarmonyPC => 5
    Web => 6
    WatchApple => 7
    WatchAndroid => 8
    HarmonyWatch => 9
    Foldable => 10
    Tablet => 11
  }
}

///|
fn device_class_index(c : DeviceClass) -> Int {
  match c {
    ClassAll => 0
    ClassWeb => 1
    ClassMobile => 2
    ClassWear => 3
    ClassPC => 4
  }
}

///|
/// 平台档案：交互标准（设计闸门）的静态声明。
pub(all) struct PlatformProfile {
  kind : PlatformKind
  /// 稳定键（CLI/MCP/信封/画板标签用）
  key : String
  label : String
  /// 设备档：mobile / desktop / wearable / foldable / tablet / web
  family : String
  /// 声明独立标准时的美学族：apple/material/fluent/harmony
  aesthetic : String
  /// 字号阶（档名 → 尺寸）
  type_scale : Array[(String, Double)]
  /// 最小可点尺寸（逻辑像素）
  touch_min : Double
  /// 正文可读性下限（caption/footnote 档可例外）
  text_floor : Double
  /// 顶部安全区
  safe_top : Double
  /// 底部安全区
  safe_bottom : Double
  /// 主导航范式
  nav : String
  /// 断点口径
  breakpoints : String
  /// 栅格口径
  grid : String
  /// 圆角口径
  radius : String
  /// 动效口径
  motion : String
}

///|
/// 全部平台档案（注册表唯一列表）。顺序稳定：移动 → PC → web → 穿戴 →
/// 折叠 → 平板；信封 options 与 CLI 输出均按此序。
pub fn platform_profiles() -> Array[PlatformProfile] {
  [
    {
      kind: IOS,
      key: "ios",
      label: "iOS / iPhone",
      family: "mobile",
      aesthetic: "apple",
      type_scale: [
        ("large_title", 34.0),
        ("title1", 28.0),
        ("title2", 22.0),
        ("title3", 20.0),
        ("headline", 17.0),
        ("body", 17.0),
        ("callout", 16.0),
        ("subhead", 15.0),
        ("footnote", 13.0),
        ("caption1", 12.0),
        ("caption2", 11.0),
      ],
      touch_min: 44.0,
      text_floor: 11.0,
      safe_top: 59.0,
      safe_bottom: 34.0,
      nav: "Tab Bar（≤5）+ 导航栈 push/pop",
      breakpoints: "compact <600 / regular ≥600 pt",
      grid: "4 列（compact）/ 8 列（regular），8pt 网格，页边距 16–20",
      radius: "控件 8–10 / 卡片 12–16 / Sheet 16–24 / 胶囊 高÷2",
      motion: "系统默认；页面过渡 300–500ms，尊重 Reduce Motion",
    },
    {
      kind: Android,
      key: "android",
      label: "Android",
      family: "mobile",
      aesthetic: "material",
      type_scale: [
        ("display", 57.0),
        ("headline", 32.0),
        ("title", 22.0),
        ("body_large", 16.0),
        ("body", 14.0),
        ("body_small", 12.0),
        ("label", 14.0),
      ],
      touch_min: 48.0,
      text_floor: 11.0,
      safe_top: 24.0,
      safe_bottom: 48.0,
      nav: "Navigation Bar（3–5）+ 系统返回手势/返回键",
      breakpoints: "compact <600 / medium 600–839 / expanded 840–1199 dp",
      grid: "4/8/12 列，4dp 网格，页边距 16/24",
      radius: "none 0 / xs 4 / sm 8 / md 12 / lg 16 / xl 28 / full 9999",
      motion: "Material 3 时长令牌 50–1000ms；标准/强调曲线",
    },
    {
      kind: HarmonyPhone,
      key: "harmony_phone",
      label: "HarmonyOS Phone",
      family: "mobile",
      aesthetic: "harmony",
      type_scale: [
        ("display", 40.0),
        ("title", 30.0),
        ("subtitle", 22.0),
        ("body_large", 18.0),
        ("body", 16.0),
        ("caption", 12.0),
        ("overline", 10.0),
      ],
      touch_min: 48.0,
      text_floor: 10.0,
      safe_top: 32.0,
      safe_bottom: 24.0,
      nav: "底部 Tab + 分栏（lg 断点双栏）",
      breakpoints: "xs <320 / sm 320–599 / md 600–839 / lg ≥840 vp",
      grid: "sm 4 列 / md 8 列 / lg 12 列，8vp 网格，页边距 16/24/32",
      radius: "8 / 16 / 24 vp；Button 20/14vp，卡片 16–24",
      motion: "100–350ms；标准/减速曲线；弹簧 stiffness 128",
    },
    {
      kind: Mac,
      key: "mac",
      label: "macOS",
      family: "desktop",
      aesthetic: "apple",
      type_scale: [
        ("large_title", 26.0),
        ("title1", 22.0),
        ("title2", 17.0),
        ("title3", 15.0),
        ("headline", 13.0),
        ("body", 13.0),
        ("callout", 12.0),
        ("subheadline", 11.0),
        ("footnote", 10.0),
        ("caption1", 10.0),
      ],
      touch_min: 28.0,
      text_floor: 10.0,
      safe_top: 28.0,
      safe_bottom: 0.0,
      nav: "菜单栏 + 侧边栏 + 工具栏 + 多窗口",
      breakpoints: "窗口自由缩放；分栏阈值 600 / 840 pt",
      grid: "12 列，8pt 网格，页边距 20",
      radius: "连续圆角：控件 6–8 / 卡片 12–16 / Sheet 16–24",
      motion: "系统默认；尊重 Reduce Motion",
    },
    {
      kind: Win,
      key: "win",
      label: "Windows 11",
      family: "desktop",
      aesthetic: "fluent",
      type_scale: [
        ("display", 68.0),
        ("title_large", 40.0),
        ("title", 28.0),
        ("subtitle", 20.0),
        ("body_large", 18.0),
        ("body_strong", 14.0),
        ("body", 14.0),
        ("caption", 12.0),
      ],
      touch_min: 40.0,
      text_floor: 12.0,
      safe_top: 32.0,
      safe_bottom: 0.0,
      nav: "NavigationView 左栏 + 命令栏 + 多窗口",
      breakpoints: "small <640 / medium 641–1007 / large ≥1008 px",
      grid: "12 列，4px 网格（8px 节奏），页边距 24",
      radius: "0/2/4/6/8/12/16/24/32/circular；控件 4 / 浮层 8",
      motion: "167/250/333ms；强调曲线 cubic-bezier(0.2,0,0,1)",
    },
    {
      kind: HarmonyPC,
      key: "harmony_pc",
      label: "HarmonyOS PC (2in1)",
      family: "desktop",
      aesthetic: "harmony",
      type_scale: [
        ("display", 48.0),
        ("title", 36.0),
        ("subtitle", 24.0),
        ("body_large", 20.0),
        ("body", 16.0),
        ("caption", 12.0),
        ("overline", 10.0),
      ],
      touch_min: 48.0,
      text_floor: 10.0,
      safe_top: 32.0,
      safe_bottom: 0.0,
      nav: "侧边栏 + 分栏 + 多窗口（键鼠优先）",
      breakpoints: "sm 320–599 / md 600–839 / lg ≥840 vp",
      grid: "12 列，8vp 网格，页边距 32；内容最大 1280",
      radius: "8 / 16 / 24 vp",
      motion: "100–350ms；标准/减速曲线",
    },
    {
      kind: Web,
      key: "web",
      label: "Web",
      family: "web",
      aesthetic: "apple",
      type_scale: [
        ("display", 48.0),
        ("h1", 32.0),
        ("h2", 24.0),
        ("h3", 20.0),
        ("body", 16.0),
        ("caption", 12.0),
      ],
      touch_min: 44.0,
      text_floor: 12.0,
      safe_top: 0.0,
      safe_bottom: 0.0,
      nav: "顶部导航/侧边栏；键盘可达 + focus ring 2px",
      breakpoints: "<640 / 641–1008 / 1008–1366 / >1366 px",
      grid: "12 列，8px 网格，内容最大宽度 1200（阅读区 700）",
      radius: "控件 8 / 卡片 12–16 / 胶囊 高÷2",
      motion: "150–300ms；缓动进出",
    },
    {
      kind: WatchApple,
      key: "watch_apple",
      label: "Apple Watch",
      family: "wearable",
      aesthetic: "apple",
      type_scale: [
        ("large_title", 36.0),
        ("title1", 34.0),
        ("title2", 28.0),
        ("title3", 19.0),
        ("headline", 16.0),
        ("body", 16.0),
        ("caption1", 15.0),
        ("caption2", 14.0),
        ("footnote1", 13.0),
        ("footnote2", 12.0),
      ],
      touch_min: 44.0,
      text_floor: 12.0,
      safe_top: 0.0,
      safe_bottom: 0.0,
      nav: "垂直分页 + Digital Crown + 表盘复杂功能",
      breakpoints: "单列；40/41/45/49mm，无窗口尺寸类",
      grid: "单列，4pt 网格，页边距 8–16，每屏 1 个主任务",
      radius: "胶囊/正圆为主，卡片 12–16",
      motion: "系统固定 easing，不可自定义；尊重 Reduce Motion",
    },
    {
      kind: WatchAndroid,
      key: "watch_android",
      label: "Wear OS",
      family: "wearable",
      aesthetic: "material",
      type_scale: [
        ("display_large", 40.0),
        ("display_medium", 30.0),
        ("title_large", 18.0),
        ("title_medium", 16.0),
        ("body_large", 16.0),
        ("body_medium", 14.0),
        ("body_small", 12.0),
        ("label_large", 20.0),
        ("label_medium", 15.0),
      ],
      touch_min: 48.0,
      text_floor: 12.0,
      safe_top: 0.0,
      safe_bottom: 24.0,
      nav: "Tiles（固定高度）+ 垂直列表 + 表冠/边框手势",
      breakpoints: "圆屏/方屏；单列",
      grid: "单列，4dp 网格，圆屏内切安全方形（外层 15/内层 5）",
      radius: "4/8/18/26/36/9999；Card 26",
      motion: "弹簧为主（stiffness 500/1400/260）；≤200ms 省电建议",
    },
    {
      kind: HarmonyWatch,
      key: "harmony_watch",
      label: "HarmonyOS Watch",
      family: "wearable",
      aesthetic: "harmony",
      type_scale: [
        ("title", 18.0),
        ("body_large", 16.0),
        ("body", 15.0),
        ("caption", 14.0),
        ("footnote", 12.0),
      ],
      touch_min: 48.0,
      text_floor: 12.0,
      safe_top: 0.0,
      safe_bottom: 0.0,
      nav: "单列 + 表冠/手势 + 底部 Tab（2–5）",
      breakpoints: "单列；常见 466×466",
      grid: "单列，4vp 网格，页边距 8–16",
      radius: "胶囊/正圆；卡片 16",
      motion: "100–250ms；短促、少动效",
    },
    {
      kind: Foldable,
      key: "foldable",
      label: "折叠屏",
      family: "foldable",
      aesthetic: "apple",
      type_scale: [
        ("title", 22.0),
        ("body", 16.0),
        ("caption", 12.0),
      ],
      touch_min: 44.0,
      text_floor: 11.0,
      safe_top: 32.0,
      safe_bottom: 24.0,
      nav: "折叠态单栏 → 展开态双栏（列表-详情）；状态连续不重置",
      breakpoints: "折叠 <600 / 展开 600–840+ vp；铰链区避让",
      grid: "展开态 8 列 + 双栏；铰链区不落内容",
      radius: "跟随宿主手机族",
      motion: "随宿主；姿态切换不做独立动画",
    },
    {
      kind: Tablet,
      key: "tablet",
      label: "平板 / 宽屏 Pad",
      family: "tablet",
      aesthetic: "apple",
      type_scale: [
        ("large_title", 34.0),
        ("title1", 28.0),
        ("title2", 22.0),
        ("body", 17.0),
        ("caption", 12.0),
      ],
      touch_min: 44.0,
      text_floor: 11.0,
      safe_top: 24.0,
      safe_bottom: 20.0,
      nav: "侧边栏 + 内容区（≥840 三栏）；分屏 1/2、1/3、2/3",
      breakpoints: "compact 320–599 / regular 600–840 / expanded 841–1366 pt",
      grid: "8–12 列，页边距 24，内容最大宽度 1200",
      radius: "控件 8–10 / 卡片 12–16",
      motion: "随宿主；分栏过渡短促",
    },
  ]
}

///|
/// 按稳定键查平台。未知键返回 None。
pub fn platform_of_key(key : String) -> PlatformKind? {
  for p in platform_profiles().iter() {
    if p.key == key {
      return Some(p.kind)
    }
  }
  None
}

///|
pub fn platform_profile(kind : PlatformKind) -> PlatformProfile {
  let all = platform_profiles()
  for p in all.iter() {
    if platform_index(p.kind) == platform_index(kind) {
      return p
    }
  }
  all[0]
}

///|
pub fn platform_key(kind : PlatformKind) -> String {
  platform_profile(kind).key
}

///|
pub fn platform_label(kind : PlatformKind) -> String {
  platform_profile(kind).label
}

///|
pub fn platform_family(kind : PlatformKind) -> String {
  platform_profile(kind).family
}

///|
/// 设备类归属（docs/platform-profiles.json 的 device_class）：
/// 折叠/pad 归 mobile；PC/wear/web 各自成类。
pub fn platform_device_class(kind : PlatformKind) -> String {
  if platform_is_pc(kind) {
    "pc"
  } else if platform_is_wear(kind) {
    "wear"
  } else if platform_index(kind) == platform_index(Web) {
    "web"
  } else {
    "mobile"
  }
}

///|
pub fn platform_is_pc(kind : PlatformKind) -> Bool {
  let i = platform_index(kind)
  i == platform_index(Mac) ||
  i == platform_index(Win) ||
  i == platform_index(HarmonyPC)
}

///|
pub fn platform_is_mobile(kind : PlatformKind) -> Bool {
  let i = platform_index(kind)
  i == platform_index(IOS) ||
  i == platform_index(Android) ||
  i == platform_index(HarmonyPhone)
}

///|
pub fn platform_is_wear(kind : PlatformKind) -> Bool {
  let i = platform_index(kind)
  i == platform_index(WatchApple) ||
  i == platform_index(WatchAndroid) ||
  i == platform_index(HarmonyWatch)
}

///|
pub fn platform_is_fold_pad(kind : PlatformKind) -> Bool {
  let i = platform_index(kind)
  i == platform_index(Foldable) || i == platform_index(Tablet)
}

///|
pub fn device_class_key(c : DeviceClass) -> String {
  match c {
    ClassAll => "all"
    ClassWeb => "web"
    ClassMobile => "mobile"
    ClassWear => "wear"
    ClassPC => "pc"
  }
}

///|
pub fn device_class_label(c : DeviceClass) -> String {
  match c {
    ClassAll => "全平台"
    ClassWeb => "Web"
    ClassMobile => "移动"
    ClassWear => "穿戴"
    ClassPC => "PC"
  }
}

///|
/// 设备类列表（询问树 Q1）：逗号分隔，支持中英文别名。
pub fn device_class_parse_list(
  spec : String,
) -> Result[Array[DeviceClass], String] {
  let out : Array[DeviceClass] = []
  let unknown : Array[String] = []
  for raw in spec.split(",").iter() {
    let k = platform_trim(raw.to_owned()).to_lower()
    if k == "" {
      continue
    }
    let dc = if k == "all" || k == "全平台" || k == "全部" {
      Some(ClassAll)
    } else if k == "web" || k == "浏览器" {
      Some(ClassWeb)
    } else if k == "mobile" || k == "移动" || k == "手机" {
      Some(ClassMobile)
    } else if k == "wear" || k == "穿戴" || k == "可穿戴" {
      Some(ClassWear)
    } else if k == "pc" || k == "桌面" {
      Some(ClassPC)
    } else {
      None
    }
    match dc {
      Some(c) => if !device_contains(out, c) {
        out.push(c)
      }
      None => unknown.push(k)
    }
  }
  if unknown.length() > 0 {
    return Err("unknown_device_class:" + unknown.join(","))
  }
  if out.length() == 0 {
    return Err("platform_class_empty")
  }
  Ok(out)
}

///|
fn platform_trim(s : String) -> String {
  let chars = s.to_array()
  let mut start = 0
  let mut end = chars.length()
  while start < end && (chars[start] == ' ' || chars[start] == '\t') {
    start = start + 1
  }
  while end > start && (chars[end - 1] == ' ' || chars[end - 1] == '\t') {
    end = end - 1
  }
  s[start:end].to_owned()
}

///|
fn platform_contains(arr : Array[PlatformKind], k : PlatformKind) -> Bool {
  for x in arr.iter() {
    if platform_index(x) == platform_index(k) {
      return true
    }
  }
  false
}

///|
fn device_contains(arr : Array[DeviceClass], c : DeviceClass) -> Bool {
  for x in arr.iter() {
    if device_class_index(x) == device_class_index(c) {
      return true
    }
  }
  false
}

///|
/// 设备类计划：询问树解析后的最终产出。
pub(all) struct PlatformPlan {
  classes : Array[DeviceClass]
  kinds : Array[PlatformKind]
  /// none | fold | pad | both
  include_fold_pad : String
  harmony_2in1 : Bool
  /// 移动统一/独立；PC、穿戴恒为 independent，web 单套
  mobile_standard : String
  /// 原始 standard 规格（支持逐平台覆盖）
  standard_spec : String
}

///|
/// 解析 `include_fold_pad=`；空串表示尚未回答。
fn parse_fold_pad(v : String) -> Result[String, String] {
  let s = platform_trim(v).to_lower()
  if s == "" {
    return Err("fold_pad_missing")
  }
  if s == "none" || s == "fold" || s == "pad" || s == "both" {
    return Ok(s)
  }
  Err("invalid_fold_pad:" + s)
}

///|
/// 解析 `harmony_2in1=`；空串表示尚未回答。
fn parse_2in1(v : String) -> Result[Bool, String] {
  let s = platform_trim(v).to_lower()
  if s == "" {
    return Err("harmony_2in1_missing")
  }
  if s == "true" || s == "1" || s == "yes" {
    return Ok(true)
  }
  if s == "false" || s == "0" || s == "no" {
    return Ok(false)
  }
  Err("invalid_harmony_2in1:" + s)
}

///|
/// 解析 `standard=`：返回 (移动统一/独立, 原始规格)。
/// PC/穿戴不参与此问（恒独立），web 单套。
fn parse_mobile_standard(v : String) -> Result[(String, String), String] {
  let s = platform_trim(v)
  if s == "" {
    return Err("standard_missing")
  }
  // 逐平台覆盖时，只有移动平台相关项改变移动档；其余保留给 aesthetic。
  let mut mobile_independent = false
  let mut saw_global = false
  let mut saw_mobile_local = false
  for raw in s.split(",").iter() {
    let item = platform_trim(raw.to_owned()).to_lower()
    if item == "" {
      continue
    }
    if item == "independent" {
      mobile_independent = true
      saw_global = true
    } else if item == "unified" {
      mobile_independent = false
      saw_global = true
    } else if item.contains(":") {
      let pair = item.split(":").collect()
      if pair.length() == 2 {
        let pk = platform_trim(pair[0].to_owned())
        let pv = platform_trim(pair[1].to_owned())
        if pk == "ios" || pk == "android" || pk == "harmony_phone" {
          saw_mobile_local = true
          if pv == "independent" {
            mobile_independent = true
          } else if pv == "unified" {
            mobile_independent = false
          }
        }
      }
    } else {
      return Err("invalid_standard:" + item)
    }
  }
  if !saw_global && !saw_mobile_local {
    return Err("standard_no_mobile_item:" + s)
  }
  Ok((if mobile_independent { "independent" } else { "unified" }, s))
}

///|
/// 标准规格是否对该平台启用独立美学（逐平台覆盖优先）。
pub fn platform_standard_for(kind : PlatformKind, spec : String) -> Bool {
  let mut global = false
  let mut local_override : Bool? = None
  let key = platform_key(kind)
  for raw in spec.split(",").iter() {
    let item = platform_trim(raw.to_owned())
    if item == "" {
      continue
    }
    if item == "independent" {
      global = true
    } else if item == "unified" {
      global = false
    } else if item.contains(":") {
      let pair = item.split(":").collect()
      if pair.length() == 2 {
        let pk = platform_trim(pair[0].to_owned())
        let pv = platform_trim(pair[1].to_owned())
        if pk == key {
          local_override = Some(pv == "independent")
        }
      }
    }
  }
  match local_override {
    Some(v) => v
    None => global
  }
}

///|
/// 展开设备类 → 平台列表（全平台 = 移动 + PC + 穿戴，不含 web）。
fn expand_kinds(
  classes : Array[DeviceClass],
  fold_pad : String,
) -> Array[PlatformKind] {
  let kinds : Array[PlatformKind] = []
  let add = fn(k : PlatformKind) -> Unit {
    if !platform_contains(kinds, k) {
      kinds.push(k)
    }
  }
  let has_mobile = device_contains(classes, ClassAll) ||
    device_contains(classes, ClassMobile)
  let has_pc = device_contains(classes, ClassAll) ||
    device_contains(classes, ClassPC)
  let has_wear = device_contains(classes, ClassAll) ||
    device_contains(classes, ClassWear)
  let has_web = device_contains(classes, ClassWeb)
  if has_mobile {
    add(IOS)
    add(Android)
    add(HarmonyPhone)
  }
  if has_pc {
    add(Mac)
    add(Win)
    add(HarmonyPC)
  }
  if has_web {
    add(Web)
  }
  if has_wear {
    add(WatchApple)
    add(WatchAndroid)
    add(HarmonyWatch)
  }
  if has_mobile && (fold_pad == "fold" || fold_pad == "both") {
    add(Foldable)
  }
  if has_mobile && (fold_pad == "pad" || fold_pad == "both") {
    add(Tablet)
  }
  kinds
}

///|
/// 构建计划（不做询问；调用方保证四项已齐）。
fn build_plan(
  classes : Array[DeviceClass],
  fold_pad : String,
  two_in_one : Bool,
  mobile_standard : String,
  standard_spec : String,
) -> PlatformPlan {
  {
    classes,
    kinds: expand_kinds(classes, fold_pad),
    include_fold_pad: fold_pad,
    harmony_2in1: two_in_one,
    mobile_standard,
    standard_spec,
  }
}

///|
/// 询问树主入口（文档 §3.1，顺序固定）：
/// 设备类 → 折叠/pad → 鸿蒙 2in1 → 设计标准。
/// 返回 Err 时，载荷是可直接输出的 ask JSON（前缀为错误码）。
pub fn platform_plan_or_ask(
  intent : String,
  platform_class : String,
  include_fold_pad : String,
  harmony_2in1 : String,
  standard : String,
) -> Result[PlatformPlan, String] {
  // Q1 设备类
  if platform_trim(platform_class) == "" {
    return Err("platform_class_ask:" + platform_class_ask_json(intent))
  }
  let classes = match device_class_parse_list(platform_class) {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let has_mobile = device_contains(classes, ClassAll) ||
    device_contains(classes, ClassMobile)
  let has_pc = device_contains(classes, ClassAll) ||
    device_contains(classes, ClassPC)
  let has_wear = device_contains(classes, ClassAll) ||
    device_contains(classes, ClassWear)
  let has_web = device_contains(classes, ClassWeb)
  // Q2a 折叠/pad（仅含移动）
  let mut fold_pad = "none"
  if has_mobile {
    if platform_trim(include_fold_pad) == "" {
      return Err("fold_pad_ask:" + fold_pad_ask_json(intent))
    }
    fold_pad = match parse_fold_pad(include_fold_pad) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
  } else if platform_trim(include_fold_pad) != "" {
    fold_pad = match parse_fold_pad(include_fold_pad) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
  }
  // Q2b 鸿蒙 2in1（全平台 或 移动+PC）
  let ask_2in1 = device_contains(classes, ClassAll) ||
    (device_contains(classes, ClassMobile) && device_contains(classes, ClassPC))
  let mut two_in_one = false
  if ask_2in1 {
    if platform_trim(harmony_2in1) == "" {
      return Err("harmony_2in1_ask:" + harmony_2in1_ask_json())
    }
    two_in_one = match parse_2in1(harmony_2in1) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
  }
  // Q3 设计标准（仅含移动时问；PC/穿戴/唯一 web 不问）
  let mut mobile_standard = "independent"
  let mut standard_spec = standard
  if has_mobile {
    if platform_trim(standard) == "" {
      return Err("standard_ask:" + standard_ask_json())
    }
    let parsed = match parse_mobile_standard(standard) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    mobile_standard = parsed.0
    standard_spec = parsed.1
  } else if platform_trim(standard) == "" {
    // PC/穿戴固定独立；web 单套。写 independent 便于审计。
    mobile_standard = "independent"
    standard_spec = "independent"
  } else {
    mobile_standard = "independent"
  }
  // 闭环校验：仅 PC/穿戴/web 时不允许出现折叠/pad 设备（未声明移动）
  if !has_mobile && (fold_pad == "fold" || fold_pad == "pad" || fold_pad == "both") {
    return Err("fold_pad_without_mobile")
  }
  // 至少一个平台类
  if !has_mobile && !has_pc && !has_wear && !has_web {
    return Err("platform_class_empty")
  }
  Ok(build_plan(classes, fold_pad, two_in_one, mobile_standard, standard_spec))
}

///|
/// 平台美学解析（§4.2）：
/// - PC：三套独立，按平台档案；
/// - 穿戴：三套独立；
/// - 移动：统一 apple；声明独立才用平台美学族；
/// - 2in1：鸿蒙手机/PC 归 harmony；
/// - 折叠/pad：跟随移动标准（默认 apple）。
pub fn platform_aesthetic_for(plan : PlatformPlan, kind : PlatformKind) -> String {
  let i = platform_index(kind)
  if plan.harmony_2in1 &&
    (i == platform_index(HarmonyPhone) ||
      i == platform_index(HarmonyPC) ||
      i == platform_index(Tablet)) {
    return "harmony"
  }
  if platform_is_pc(kind) || platform_is_wear(kind) {
    return platform_profile(kind).aesthetic
  }
  if i == platform_index(Web) {
    return platform_profile(kind).aesthetic
  }
  if platform_is_mobile(kind) || platform_is_fold_pad(kind) {
    if plan.mobile_standard == "independent" &&
      platform_standard_for(kind, plan.standard_spec) {
      return platform_profile(kind).aesthetic
    }
    return "apple"
  }
  platform_profile(kind).aesthetic
}

///|
/// 平台标准标签：独立 / 统一 / 单套 / 2in1。
pub fn platform_standard_label(plan : PlatformPlan, kind : PlatformKind) -> String {
  let i = platform_index(kind)
  if plan.harmony_2in1 &&
    (i == platform_index(HarmonyPhone) ||
      i == platform_index(HarmonyPC) ||
      i == platform_index(Tablet)) {
    return "2in1"
  }
  if i == platform_index(Web) {
    return "single"
  }
  if platform_is_pc(kind) || platform_is_wear(kind) {
    return "independent"
  }
  if plan.mobile_standard == "independent" &&
    platform_standard_for(kind, plan.standard_spec) {
    return "independent"
  }
  "unified"
}

///|
/// 意图推断结果。
pub(all) struct PlatformInference {
  classes : Array[DeviceClass]
  fold_pad : String
  reason : String
}

///|
/// 意图 → 推荐设备类（§3.3）。推荐只是建议，必须显式回答。
pub fn platform_infer(intent : String) -> PlatformInference {
  let lower = intent.to_lower()
  let has = fn(kws : Array[String]) -> Bool {
    for k in kws.iter() {
      if lower.contains(k) {
        return true
      }
    }
    false
  }
  if has(["手表", "表盘", "watch", "wearable", "手环", "wear os", "穿戴"]) {
    return {
      classes: [ClassWear],
      fold_pad: "none",
      reason: "意图含穿戴语义（手表/表盘/watch）",
    }
  }
  if has(["折叠", "fold", "展开屏", "折叠屏"]) {
    return {
      classes: [ClassMobile],
      fold_pad: "fold",
      reason: "意图含折叠语义（折叠/fold）",
    }
  }
  if has(["平板", "pad", "tablet", "绘图板", "ipad"]) {
    return {
      classes: [ClassMobile],
      fold_pad: "pad",
      reason: "意图含平板语义（平板/pad/tablet）",
    }
  }
  if has(["落地页", "官网", "landing", "marketing", "博客", "blog"]) {
    return {
      classes: [ClassWeb],
      fold_pad: "none",
      reason: "意图是 Web 内容形态（落地页/官网/博客）",
    }
  }
  if has(["后台", "管理台", "dashboard", "admin", "saas", "控制台"]) {
    return {
      classes: [ClassPC],
      fold_pad: "none",
      reason: "意图是后台/管理台形态（桌面生产力）",
    }
  }
  if has(["鸿蒙", "harmony", "harmonyos"]) {
    return {
      classes: [ClassMobile, ClassPC],
      fold_pad: "none",
      reason: "意图含鸿蒙生态语义（移动 + PC）",
    }
  }
  if has(["桌面", "desktop", "客户端", "ide", "工具"]) {
    return {
      classes: [ClassPC],
      fold_pad: "none",
      reason: "意图是桌面客户端形态",
    }
  }
  if has(["移动", "app", "手机应用", "安卓", "ios", "小程序", "微信"]) {
    return {
      classes: [ClassMobile],
      fold_pad: "none",
      reason: "意图是移动应用形态",
    }
  }
  {
    classes: [ClassMobile],
    fold_pad: "none",
    reason: "意图未命中特定设备类信号，原型设计默认移动",
  }
}

///|
/// Q1 信封（§3.4）。
pub fn platform_class_ask_json(intent : String) -> String {
  let inf = platform_infer(intent)
  let recs : Array[String] = []
  for c in inf.classes.iter() {
    recs.push("\"" + device_class_key(c) + "\"")
  }
  "{\"ok\":false,\"error\":\"platform_class_ask\"," +
  "\"question\":\"该设计应适配哪些设备类？\"," +
  "\"options\":[\"all\",\"web\",\"mobile\",\"wear\",\"pc\"]," +
  "\"multi_select\":true,\"recommended\":[" +
  recs.join(",") +
  "],\"recommended_include_fold_pad\":\"" +
  inf.fold_pad +
  "\",\"reason\":\"" +
  json_escape(inf.reason) +
  "\",\"rules\":{\"all\":\"移动+PC+穿戴，不含 web\",\"pc\":\"三套独立，不追问\"," +
  "\"mobile\":\"默认统一 apple 美学，强制声明才独立\",\"wear\":\"三套独立\"," +
  "\"web\":\"仅显式声明进入\"}," +
  "\"next\":\"platform_class=<all|web|mobile|wear|pc[,..]>&include_fold_pad=<none|fold|pad|both>&harmony_2in1=<true|false>&standard=<unified|independent>\"}"
}

///|
/// Q2a 信封。
pub fn fold_pad_ask_json(intent : String) -> String {
  let inf = platform_infer(intent)
  "{\"ok\":false,\"error\":\"fold_pad_ask\"," +
  "\"question\":\"该设计是否包含折叠屏和 pad 类设备？\"," +
  "\"options\":[\"none\",\"fold\",\"pad\",\"both\"]," +
  "\"recommended\":\"" +
  inf.fold_pad +
  "\",\"note\":\"未声明不做独立适配；声明折叠产出双画板/双栏，声明 pad 产出平板断点/分栏\"," +
  "\"next\":\"include_fold_pad=<none|fold|pad|both>\"}"
}

///|
/// Q2b 信封。
pub fn harmony_2in1_ask_json() -> String {
  "{\"ok\":false,\"error\":\"harmony_2in1_ask\"," +
  "\"question\":\"鸿蒙是否遵循 2in1 标准（移动 pad+手机 与 PC 统一）？\"," +
  "\"options\":[true,false],\"recommended\":false," +
  "\"note\":\"官方 2in1 = PC 设备类型（多窗口/多任务/键鼠）；本引擎口径 = 移动（pad+手机）+ PC 统一。仅全平台或移动+PC 时询问\"," +
  "\"next\":\"harmony_2in1=<true|false>\"}"
}

///|
/// Q3 信封（仅移动）。
pub fn standard_ask_json() -> String {
  "{\"ok\":false,\"error\":\"standard_ask\"," +
  "\"question\":\"移动端采用统一设计标准还是独立标准？\"," +
  "\"options\":[\"unified\",\"independent\"],\"recommended\":\"unified\"," +
  "\"families\":{\"ios\":\"apple\",\"android\":\"material\",\"harmony_phone\":\"harmony\"}," +
  "\"note\":\"unified = 统一 apple 美学 + 各平台交互档案；independent = 各平台独立美学族。PC/穿戴固定独立，不参与此问\"," +
  "\"next\":\"standard=<unified|independent|[ios:independent,android:independent,...]>\"}"
}

///|
/// 从 Err 字符串提取 ask JSON 载荷（无匹配返回 None）。
pub fn platform_ask_payload(e : String) -> String? {
  for prefix in [
    "platform_class_ask:",
    "fold_pad_ask:",
    "harmony_2in1_ask:",
    "standard_ask:",
  ] {
    if e.has_prefix(prefix) {
      return Some(e[prefix.length():].to_owned())
    }
  }
  None
}

///|
/// 2in1 说明（逐平台节用）。
fn platform_2in1_note(kind : PlatformKind, plan : PlatformPlan) -> String {
  if !plan.harmony_2in1 {
    return ""
  }
  let i = platform_index(kind)
  if i == platform_index(HarmonyPhone) ||
    i == platform_index(HarmonyPC) ||
    i == platform_index(Tablet) {
    "- 2in1：与鸿蒙 pad/PC 共用一套窗口化/分栏/键鼠标准；手机保留触控交互档案\n"
  } else {
    ""
  }
}

///|
/// 逐平台设计说明（§5）：每个声明平台一节，八项齐全。
pub fn platform_sections_md(plan : PlatformPlan) -> String {
  let sb = StringBuilder()
  sb.write_string("## 平台适配\n\n")
  for k in plan.kinds.iter() {
    let p = platform_profile(k)
    let std = platform_standard_label(plan, k)
    let auth = platform_aesthetic_for(plan, k)
    sb.write_string(
      "### " +
      p.label +
      "（" +
      p.family +
      " · " +
      std +
      " · " +
      auth +
      "）\n",
    )
    sb.write_string("- 字号阶：")
    let mut first = true
    for (name, size) in p.type_scale.iter() {
      if !first {
        sb.write_string(" / ")
      }
      first = false
      sb.write_string(name + " " + size.to_int().to_string())
    }
    sb.write_string("\n")
    sb.write_string(
      "- 触控闸：" +
      p.touch_min.to_int().to_string() +
      "×" +
      p.touch_min.to_int().to_string() +
      "\n",
    )
    sb.write_string("- 圆角：" + p.radius + "\n")
    sb.write_string("- 栅格：" + p.grid + "\n")
    sb.write_string("- 断点：" + p.breakpoints + "\n")
    sb.write_string(
      "- 安全区：顶部 " +
      p.safe_top.to_int().to_string() +
      " / 底部 " +
      p.safe_bottom.to_int().to_string() +
      "\n",
    )
    sb.write_string("- 导航：" + p.nav + "\n")
    sb.write_string("- 动效：" + p.motion + "\n")
    sb.write_string(platform_2in1_note(k, plan))
    sb.write_string("\n")
  }
  sb.to_string()
}

///|
/// 逐平台节缺失检测（§5）。先要求 `## 平台适配` 伞节，再逐平台标题。
pub fn design_doc_platform_gaps(
  doc : String,
  plan : PlatformPlan,
) -> Array[String] {
  let gaps : Array[String] = []
  if !doc.contains("平台适配") {
    gaps.push("平台适配伞节缺失：需要 `## 平台适配` 与每平台 `###` 小节")
  }
  for k in plan.kinds.iter() {
    if !platform_doc_has_section(doc, k) {
      gaps.push("平台节缺失：" + platform_key(k) + "（" + platform_label(k) + "）")
    }
  }
  gaps
}

///|
/// 平台标题别名（只匹配标题行，避免正文提及误判）。
fn platform_doc_aliases(k : PlatformKind) -> Array[String] {
  match k {
    IOS => ["ios", "iphone", "苹果手机"]
    Android => ["android", "安卓"]
    HarmonyPhone => [
      "harmony_phone",
      "harmony phone",
      "harmonyos phone",
      "harmonyos 手机",
      "鸿蒙手机",
    ]
    Mac => ["macos", "mac os", "mac"]
    Win => ["windows", "win11", "win 11"]
    HarmonyPC => ["harmony_pc", "鸿蒙 pc", "鸿蒙pc", "harmony pc", "harmonyos pc"]
    Web => ["web", "浏览器"]
    WatchApple => ["watch_apple", "watchos", "apple watch", "苹果手表"]
    WatchAndroid => ["watch_android", "wear os", "wearos", "安卓手表"]
    HarmonyWatch => ["harmony_watch", "harmonyos watch", "鸿蒙手表", "鸿蒙穿戴"]
    Foldable => ["foldable", "折叠", "折叠屏"]
    Tablet => ["tablet", "平板", "ipad", "pad"]
  }
}

///|
fn platform_doc_has_section(doc : String, k : PlatformKind) -> Bool {
  let aliases = platform_doc_aliases(k)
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
/// 从设计文档剥离 `## 平台适配` 伞节（含所有 `###` 子节），避免逐平台
/// 数值污染全局 spec（§6.5 #6）。遇到下一个 `## ` 标题恢复。
pub fn design_doc_strip_platform_sections(doc : String) -> String {
  let sb = StringBuilder()
  let mut skipping = false
  let mut first = true
  for line in doc.split("\n").iter() {
    let t = platform_trim(line.to_owned())
    if t.has_prefix("## ") && t.contains("平台适配") {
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
/// 平台档案 JSON（CLI / 信封用）。
pub fn platform_profile_json(kind : PlatformKind) -> String {
  let p = platform_profile(kind)
  let scale : Array[String] = []
  for (name, size) in p.type_scale.iter() {
    scale.push("{\"name\":\"" + name + "\",\"size\":" + size.to_string() + "}")
  }
  "{\"key\":\"" +
  p.key +
  "\",\"label\":\"" +
  json_escape(p.label) +
  "\",\"family\":\"" +
  p.family +
  "\",\"device_class\":\"" +
  platform_device_class(kind) +
  "\",\"independent_aesthetic\":\"" +
  p.aesthetic +
  "\",\"touch_min\":" +
  p.touch_min.to_string() +
  ",\"text_floor\":" +
  p.text_floor.to_string() +
  ",\"safe_top\":" +
  p.safe_top.to_string() +
  ",\"safe_bottom\":" +
  p.safe_bottom.to_string() +
  ",\"nav\":\"" +
  json_escape(p.nav) +
  "\",\"breakpoints\":\"" +
  json_escape(p.breakpoints) +
  "\",\"grid\":\"" +
  json_escape(p.grid) +
  "\",\"radius\":\"" +
  json_escape(p.radius) +
  "\",\"motion\":\"" +
  json_escape(p.motion) +
  "\",\"type_scale\":[" +
  scale.join(",") +
  "]}"
}

///|
/// 全平台档案 JSON。
pub fn platform_profiles_json() -> String {
  let items : Array[String] = []
  for p in platform_profiles().iter() {
    items.push(platform_profile_json(p.kind))
  }
  "{\"platforms\":[" +
  items.join(",") +
  "],\"device_classes\":[\"all\",\"web\",\"mobile\",\"wear\",\"pc\"]," +
  "\"rules\":{\"all\":\"mobile+pc+wear，不含 web\",\"pc\":\"mac/win/harmony_pc 三套独立，不追问\"," +
  "\"mobile\":\"默认统一 apple 美学 + 逐平台交互档案；强制声明才独立\"," +
  "\"wear\":\"watch_apple/watch_android/harmony_watch 三套独立\"," +
  "\"fold_pad\":\"未声明不做独立适配\",\"web\":\"仅显式声明进入\"}}"
}

///|
/// 画板 → 平台：优先读画板名里的 `[key]` 标签；无标签时按计划取第一个
/// 移动平台（移动优先），再退第一个平台。返回 (平台, 是否有标签)。
fn platform_for_board(name : String, plan : PlatformPlan) -> (PlatformKind, Bool) {
  let lower = name.to_lower()
  for k in plan.kinds.iter() {
    let tag = "[" + platform_key(k) + "]"
    if lower.contains(tag) {
      return (k, true)
    }
  }
  // 常见别名标签
  let alias_pairs : Array[(String, PlatformKind)] = [
    ("[iphone]", IOS),
    ("[安卓]", Android),
    ("[鸿蒙手机]", HarmonyPhone),
    ("[macos]", Mac),
    ("[windows]", Win),
    ("[鸿蒙pc]", HarmonyPC),
    ("[watchos]", WatchApple),
    ("[wear]", WatchAndroid),
    ("[鸿蒙手表]", HarmonyWatch),
    ("[折叠]", Foldable),
    ("[平板]", Tablet),
  ]
  for pair in alias_pairs.iter() {
    if lower.contains(pair.0) && platform_contains(plan.kinds, pair.1) {
      return (pair.1, true)
    }
  }
  for k in plan.kinds.iter() {
    if platform_is_mobile(k) {
      return (k, false)
    }
  }
  (plan.kinds[0], false)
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
fn plat_size_fixed(s : SizeSpec) -> Double? {
  match s {
    Fixed(v) => Some(v)
    _ => None
  }
}

///|
fn plat_pos_fixed(p : PosSpec) -> Double? {
  match p {
    Fixed(v) => Some(v)
    _ => None
  }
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
/// 平台维度遵从校验（design_compliance 第 5 项）：
/// 1. 触控闸：可交互组件 Fixed 尺寸最小边 < touch_min；
/// 2. 字号下限：正文 < text_floor（caption/footnote 例外）；
/// 3. 安全区：整宽 app_bar 落在顶部安全区内；
/// 4. 导航一致性：仅对带 `[平台]` 标签的画板检查。
/// 只报不修，首 16 条截断。
pub fn platform_compliance_violations(
  ab : ArtboardMeta,
  plan : PlatformPlan,
) -> Array[String] {
  let out : Array[String] = []
  if plan.kinds.length() == 0 {
    return out
  }
  let pair = platform_for_board(ab.name, plan)
  let kind = pair.0
  let tagged = pair.1
  let p = platform_profile(kind)
  for id in ab.doc.nodes.keys() {
    if out.length() >= 16 {
      break
    }
    match ab.doc.nodes.get(id) {
      None => ()
      Some(n) => {
        let comp = n.component
        if platform_is_interactive(comp) {
          let w = match plat_size_fixed(n.width) {
            Some(v) => v
            None => 0.0
          }
          let h = match plat_size_fixed(n.height) {
            Some(v) => v
            None => 0.0
          }
          if w > 0.0 && h > 0.0 {
            let small = if w < h { w } else { h }
            if small < p.touch_min - 0.5 {
              out.push(
                "touch: " +
                id +
                " 可点尺寸 " +
                small.to_int().to_string() +
                " < 平台闸 " +
                p.touch_min.to_int().to_string() +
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
          !platform_is_caption(comp) &&
          n.style.font_size < p.text_floor - 0.5 {
          out.push(
            "type_floor: " +
            id +
            " 字号 " +
            n.style.font_size.to_int().to_string() +
            " < 平台可读下限 " +
            p.text_floor.to_int().to_string() +
            "（" +
            p.label +
            "）",
          )
        }
        if comp == "app_bar" && p.safe_top > 0.0 {
          if plat_size_fixed(n.width) is Some(w) && w >= ab.width - 1.0 {
            if plat_pos_fixed(n.y) is Some(y) && y < p.safe_top - 0.5 {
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
          }
        }
      }
    }
  }
  if tagged {
    let nav = p.nav.to_lower()
    if nav.contains("tab") &&
      !platform_has_component(ab, ["tab_bar", "bottom_nav", "tab"]) {
      out.push("nav: 画板声明 " + p.label + " 但缺 tab_bar/bottom_nav 容器")
    }
    if nav.contains("侧边栏") &&
      !platform_has_component(ab, ["sidebar", "side_nav", "navigation_view"]) {
      out.push("nav: 画板声明 " + p.label + " 但缺侧边栏容器")
    }
  }
  out
}

///|
/// 平台适配摘要（信封字段）。
pub fn platform_envelope_summary(plan : PlatformPlan) -> String {
  let cs : Array[String] = []
  for c in plan.classes.iter() {
    cs.push("\"" + device_class_key(c) + "\"")
  }
  let ps : Array[String] = []
  let aes : Array[String] = []
  let stds : Array[String] = []
  for k in plan.kinds.iter() {
    let key = platform_key(k)
    ps.push("\"" + key + "\"")
    aes.push("\"" + key + "\":\"" + platform_aesthetic_for(plan, k) + "\"")
    stds.push("\"" + key + "\":\"" + platform_standard_label(plan, k) + "\"")
  }
  "\"platform_class\":[" +
  cs.join(",") +
  "],\"platforms\":[" +
  ps.join(",") +
  "],\"include_fold_pad\":\"" +
  plan.include_fold_pad +
  "\",\"harmony_2in1\":" +
  (if plan.harmony_2in1 { "true" } else { "false" }) +
  ",\"platform_aesthetics\":{" +
  aes.join(",") +
  "},\"platform_standards\":{" +
  stds.join(",") +
  "}"
}

///|
/// 会话态存储编码（随 Project.platform_spec，不随 canonical MBT）：
/// `platform_class=mobile,pc;include_fold_pad=both;harmony_2in1=true;standard=unified`
pub fn platform_store(plan : PlatformPlan) -> String {
  let cs : Array[String] = []
  for c in plan.classes.iter() {
    cs.push(device_class_key(c))
  }
  "platform_class=" +
  cs.join(",") +
  ";include_fold_pad=" +
  plan.include_fold_pad +
  ";harmony_2in1=" +
  (if plan.harmony_2in1 { "true" } else { "false" }) +
  ";standard=" +
  plan.standard_spec
}

///|
/// 会话态解码；解析失败返回 None（comply 降级为不判平台维）。
pub fn platform_from_store(s : String) -> PlatformPlan? {
  if platform_trim(s) == "" {
    return None
  }
  let mut platform_class = ""
  let mut fold_pad = ""
  let mut two = ""
  let mut standard = ""
  for part in s.split(";").iter() {
    let item = platform_trim(part.to_owned())
    if item.has_prefix("platform_class=") {
      platform_class = item[15:].to_owned()
    } else if item.has_prefix("include_fold_pad=") {
      fold_pad = item[17:].to_owned()
    } else if item.has_prefix("harmony_2in1=") {
      two = item[13:].to_owned()
    } else if item.has_prefix("standard=") {
      standard = item[9:].to_owned()
    }
  }
  match
    platform_plan_or_ask("", platform_class, fold_pad, two, standard) {
    Ok(plan) => Some(plan)
    Err(_) => None
  }
}

///|
/// 平台典型画板尺寸（宽×高）：逐平台产物的画布基准。
pub fn platform_canvas(kind : PlatformKind) -> (Double, Double) {
  match kind {
    IOS => (390.0, 844.0)
    Android => (360.0, 800.0)
    HarmonyPhone => (360.0, 780.0)
    Mac => (1440.0, 900.0)
    Win => (1280.0, 800.0)
    HarmonyPC => (1280.0, 800.0)
    Web => (1440.0, 900.0)
    WatchApple => (396.0, 484.0)
    WatchAndroid => (454.0, 454.0)
    HarmonyWatch => (466.0, 466.0)
    Foldable => (884.0, 1104.0)
    Tablet => (768.0, 1024.0)
  }
}

///|
/// 变体族：跨族不自动克隆（手机内容不能直接当 PC 设计），只做同族
/// 平台间的画布/尺寸适配；跨族由 Agent 重设计。
fn platform_variant_family(kind : PlatformKind) -> String {
  if platform_is_pc(kind) {
    "pc"
  } else if platform_is_wear(kind) {
    "wear"
  } else if platform_index(kind) == platform_index(Web) {
    "web"
  } else {
    "mobile"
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
/// 递归复制子树（保持父子层级；节点 id 在各自 Document 内唯一即可）。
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
/// 样式随几何等比缩放：字号/圆角/描边/模糊跟着走，避免「盒缩字不缩」
/// 造成文本裁切（布局审计 hard）。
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
          font_size: st.font_size * f,
          corner_radius: st.corner_radius * f,
          stroke_width: st.stroke_width * f,
          blur: st.blur * f,
        },
      }
    })
  }
}

///|
/// 从 source 板生成同族平台变体：正确画布尺寸 + `[平台标签]` 板名 +
/// 几何/样式等比适配。跨族（手机→PC）不生成，留给 Agent 重设计。
/// 变体仍走递归布局审计，hard 数随信封上报（不阻断：这是待精修稿）。
pub fn Project::generate_platform_variants(
  self : Project,
  source~ : String,
  plan~ : PlatformPlan,
) -> Result[String, String] {
  let src = match self.artboards.get(source) {
    None => return Err("unknown_artboard:" + source)
    Some(a) => a
  }
  // 源族：优先读板名 [key] 标签，否则按画布宽度猜（>=1000 → pc）
  let mut src_family = if src.width >= 1000.0 { "pc" } else { "mobile" }
  let lower = src.name.to_lower()
  for k in plan.kinds.iter() {
    let tag = "[" + platform_key(k) + "]"
    if lower.contains(tag) {
      src_family = platform_variant_family(k)
    }
  }
  let variants : Array[String] = []
  let skipped : Array[String] = []
  for kind in plan.kinds.iter() {
    let fam = platform_variant_family(kind)
    if fam != src_family {
      skipped.push("\"" + platform_key(kind) + "\"")
      continue
    }
    let (tw, th) = platform_canvas(kind)
    let display_name = src.name + " [" + platform_key(kind) + "]"
    let vid = sanitize_id(source + "_" + platform_key(kind))
    if self.artboards.contains(vid) {
      // 重跑幂等：先删旧板再建
      self.artboards.remove(vid)
    }
    let legacy = sanitize_id(display_name)
    if legacy != vid && self.artboards.contains(legacy) {
      self.artboards.remove(legacy)
    }
    let ab = self.create_artboard(name=vid, width=tw, height=th)
    match self.artboards.get(ab) {
      None => ()
      Some(vab) => {
        // 板名带 [平台] 标签（comply 按标签选档案），id 保持稳定短名
        self.artboards.set(ab, { ..vab, name: display_name })
        // 复制源树
        match src.doc.nodes.get(src.doc.root_id) {
          None => ()
          Some(r) =>
            for cid in r.children.iter() {
              pv_copy_subtree(src.doc, vab.doc, cid, vab.doc.root_id)
            }
        }
        // 根尺寸
        let _ = vab.doc.update_node(vab.doc.root_id, fn(n) {
          { ..n, width: Fixed(tw), height: Fixed(th) }
        })
        let root_layout = match vab.doc.nodes.get(vab.doc.root_id) {
          Some(rn) => rn.layout
          None => None
        }
        match root_layout {
          None => {
            // 绝对定位：复用响应式等比缩放 + 居中
            let bp : Breakpoint = {
              name: "platform",
              width: tw,
              height: th,
              columns: 12,
              description: "",
            }
            // 先算缩放因子（与 adapt_absolute 同口径：margin 24 / cap 3）
            let layout = solve(vab.doc)
            let mut min_x = 1.0e18
            let mut min_y = 1.0e18
            let mut max_x = -1.0e18
            let mut max_y = -1.0e18
            let mut has = false
            for id in vab.doc.nodes.keys() {
              if id != vab.doc.root_id {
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
              adapt_absolute(vab.doc, bp)
              pv_scale_styles(vab.doc, f)
            }
          }
          Some(_) => {
            // 栈布局：根改尺寸即重排；宽高/字号按比例缩放
            let sx = if src.width > 0.0 { tw / src.width } else { 1.0 }
            let sy = if src.height > 0.0 { th / src.height } else { 1.0 }
            let mut f = if sx < sy { sx } else { sy }
            if f > 1.5 {
              f = 1.5
            }
            for id in vab.doc.nodes.keys() {
              if id == vab.doc.root_id {
                continue
              }
              let _ = vab.doc.update_node(id, fn(n) {
                {
                  ..n,
                  width: pv_scale_size(n.width, sx),
                  height: pv_scale_size(n.height, sy),
                  x: pv_scale_pos_x(n.x, sx),
                  y: pv_scale_pos_y(n.y, sy),
                }
              })
            }
            pv_scale_styles(vab.doc, f)
          }
        }
        // 变体审计（只报不阻断）
        let audit = layout_audit_document(vid, vab.doc)
        let mut hard = 0
        for i in audit.iter() {
          if i.severity == "hard" {
            hard = hard + 1
          }
        }
        variants.push(
          "{\"artboard\":\"" +
          json_escape(vid) +
          "\",\"platform\":\"" +
          platform_key(kind) +
          "\",\"width\":" +
          tw.to_int().to_string() +
          ",\"height\":" +
          th.to_int().to_string() +
          ",\"hard\":" +
          hard.to_string() +
          "}",
        )
      }
    }
  }
  if variants.length() == 0 {
    return Err("platform_variants_empty:同族平台不在 plan 内")
  }
  Ok(
    "{\"ok\":true,\"source\":\"" +
    json_escape(source) +
    "\",\"family\":\"" +
    src_family +
    "\",\"harmony_2in1\":" +
    (if plan.harmony_2in1 { "true" } else { "false" }) +
    ",\"variants\":[" +
    variants.join(",") +
    "],\"skipped\":[" +
    skipped.join(",") +
    "]}",
  )
}
