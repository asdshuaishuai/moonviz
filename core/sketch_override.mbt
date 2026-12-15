/// Sketch symbol 实例 override（docs/14 §7.2.5）：路径感知解析、shared style
/// 查找、swap 与守卫。只在导入侧生效；补丁/导出不重建 symbol（见 sketch_patch.mbt）。
///
/// 归一化：`sk_oid_norm` 是全模块唯一入口（trim + 大写）。索引键、canonical
/// path、override key、swap/blocked/delegated 键、shared style id、master 根
/// 比较都只走它；小写 do_objectID/路径/样式 id 的归档才能命中。

///|
const SK_OVERRIDE_MAX_PATH : Int = 32

///|
const SK_OVERRIDE_MAX_ITEMS : Int = 1024

///|
const SK_OVERRIDE_INDEX_MAX_NODES : Int = 20000

///|
fn sk_oid_norm(s : String) -> String {
  s.trim().to_upper().to_owned()
}

///|
/// 单条 override 的解析结果：路径段（已归一化）、属性、part、原始值、原文。
priv struct SkOv {
  segs : Array[String]
  attr : String
  part : String
  value : @json.Json
  raw : String
}

///|
/// 单节点已合并的 override 属性。分层存储保证与文档顺序无关的优先级：
/// `style_*`（layerStyle）→ `ts_*`（textStyle）→ 显式字段。
priv struct SkOvAttrs {
  mut text : String?
  mut visible : Bool?
  mut image_data : String?
  mut fill : String?
  mut stroke : String?
  mut text_color : String?
  /// 显式颜色 override 的 alpha（textColor/fillColor/color:fill-0）；
  /// color:border-0 无 alpha 字段，仍按 partial 丢弃。
  mut color_alpha : Double
  mut style_fill : String?
  mut style_stroke : String?
  mut style_stroke_width : Double?
  mut style_stroke_dash : String?
  mut style_blend : String?
  mut style_opacity : Double?
  mut ts_font_size : Double?
  mut ts_font_weight : String?
  mut ts_font_style : String?
  mut ts_text_align : String?
  mut ts_text_color : String?
  mut stroke_requires_border : Bool
  raws : Array[String]
}

///|
fn SkOvAttrs::default() -> SkOvAttrs {
  {
    text: None,
    visible: None,
    image_data: None,
    fill: None,
    stroke: None,
    text_color: None,
    color_alpha: 1.0,
    style_fill: None,
    style_stroke: None,
    style_stroke_width: None,
    style_stroke_dash: None,
    style_blend: None,
    style_opacity: None,
    ts_font_size: None,
    ts_font_weight: None,
    ts_font_style: None,
    ts_text_align: None,
    ts_text_color: None,
    stroke_requires_border: false,
    raws: [],
  }
}

///|
/// 字段占用者：同一目标字段可能被不同属性（textColor/fillColor/color:fill-0）
/// 或不同层级（layerStyle/textStyle/显式字段）写入。explicit 表示该写入来自
/// 外层实例委托（delegated），整体高于本帧 own；同来源按 tier 再按 seq
/// （后写覆盖）。
priv struct SkOvOwner {
  explicit : Bool
  tier : Int
  seq : Int
}

///|
/// 单帧 override 作用域（引用容器：SkSymCtx 按值拷贝不会切断共享）：
/// - `local`：canonical path → 已接受属性（applied plan）
/// - `seen`：已接受的 (path|attr|part)，keep-first duplicate 判定
/// - `consumed`：遍历到达目标节点时置 true
/// - `swaps`：本帧内嵌套实例换主
/// - `blocked`：换主失败的实例路径（其下 override 不得硬套旧 master）
/// - `delegated`：跨 symbolInstance 边界的余段，交给子帧解析
/// - `field_owner`：目标字段 → 当前占用者（跨属性/跨层级优先级）
/// - `seq`：字段占用序号（Array 引用共享，后写覆盖同 tier）
priv struct SkOvScope {
  local : Map[String, SkOvAttrs]
  seen : Map[String, Bool]
  consumed : Map[String, Bool]
  swaps : Map[String, String]
  blocked : Map[String, Bool]
  delegated : Map[String, Array[SkOv]]
  field_owner : Map[String, SkOvOwner]
  seq : Array[Int]
}

///|
fn SkOvScope::default() -> SkOvScope {
  {
    local: Map([]),
    seen: Map([]),
    consumed: Map([]),
    swaps: Map([]),
    blocked: Map([]),
    delegated: Map([]),
    field_owner: Map([]),
    seq: [0],
  }
}

///|
/// 字段写入优先级：explicit（外层 delegated）压倒本帧 own；同来源按
/// tier（0=layerStyle、1=textStyle、2=显式字段）再按 seq。
fn sk_ov_prio(explicit : Bool, tier : Int, seq : Int) -> Int {
  (if explicit { 100000000 } else { 0 }) + tier * 1000000 + seq
}

///|
/// 字段占用判定：
/// - 0 = 允许写入（更高优先级或空闲）
/// - 1 = 被外层 explicit 挡住（应上报 higher-priority override）
/// - 2 = 被同帧更高 tier 挡住（节点内声明优先级，静默）
fn sk_ov_claim(
  scope : SkOvScope,
  path : String,
  field : String,
  explicit : Bool,
  tier : Int,
) -> Int {
  let key = path + "|" + field
  let seq = scope.seq[0]
  scope.seq[0] = seq + 1
  let cand = { explicit, tier, seq }
  match scope.field_owner.get(key) {
    None => {
      scope.field_owner.set(key, cand)
      0
    }
    Some(old) => {
      if sk_ov_prio(cand.explicit, cand.tier, cand.seq) >
        sk_ov_prio(old.explicit, old.tier, old.seq) {
        scope.field_owner.set(key, cand)
        0
      } else if old.explicit && !explicit {
        1
      } else {
        2
      }
    }
  }
}

///|
fn sk_ov_duplicate_note(
  lossy : Array[String],
  name : String,
  raw : String,
  detail : String,
) -> Unit {
  sk_ov_note(
    lossy,
    "sketch_symbol_override_duplicate",
    name,
    raw,
    detail,
  )
}

///|
/// master 后代索引。键全部是 `sk_oid_norm` 后的 do_objectID；canonical path
/// 从 master 直接子层开始，不含 master 自身。
priv struct SkOvIndex {
  class_of : Map[String, String]
  parent_of : Map[String, String]
  children_of : Map[String, Array[String]]
  path_of : Map[String, String]
  sid_of : Map[String, String]
  dup : Map[String, Bool]
  has_border : Map[String, Bool]
}

///|
fn SkOvIndex::default() -> SkOvIndex {
  {
    class_of: Map([]),
    parent_of: Map([]),
    children_of: Map([]),
    path_of: Map([]),
    sid_of: Map([]),
    dup: Map([]),
    has_border: Map([]),
  }
}

///|
/// 文档级共享样式容器（layerStyles / layerTextStyles / foreign 镜像）。
priv struct SkSharedStyles {
  layer : Map[String, @json.Json]
  text : Map[String, @json.Json]
  layer_dup : Map[String, Bool]
  text_dup : Map[String, Bool]
}

///|
fn SkSharedStyles::default() -> SkSharedStyles {
  {
    layer: Map([]),
    text: Map([]),
    layer_dup: Map([]),
    text_dup: Map([]),
  }
}

///|
/// 路径解析结果；`OvDelegate` 表示在实例边界切开，余段交给子帧。
priv enum SkOvWalk {
  OvHit(String)
  OvDelegate(String, Array[String])
  OvMissing
  OvAmbiguous
  OvMasterRoot
  OvNotContainer
}

///|
fn sk_ov_note(
  lossy : Array[String],
  key : String,
  name : String,
  raw : String,
  detail : String,
) -> Unit {
  let mut line = key + ": " + name
  let r = raw.trim().to_owned()
  if r != "" {
    line = line + " " + r
  }
  if detail != "" {
    line = line + " (" + detail + ")"
  }
  lossy.push(line)
}

///|
fn sk_ov_seen_key(path : String, attr : String, part : String) -> String {
  path + "|" + attr + "|" + part
}

///|
fn sk_ov_seen_has(scope : SkOvScope, path : String, attr : String, part : String) -> Bool {
  scope.seen.get(sk_ov_seen_key(path, attr, part)).unwrap_or(false)
}

///|
fn sk_ov_seen_mark(scope : SkOvScope, path : String, attr : String, part : String) -> Unit {
  scope.seen.set(sk_ov_seen_key(path, attr, part), true)
}

///|
fn sk_ov_local(scope : SkOvScope, path : String) -> SkOvAttrs {
  match scope.local.get(path) {
    Some(a) => a
    None => {
      let a = SkOvAttrs::default()
      scope.local.set(path, a)
      a
    }
  }
}

///|
fn sk_ov_delegate(scope : SkOvScope, inst : String, it : SkOv) -> Unit {
  match scope.delegated.get(inst) {
    Some(arr) => arr.push(it)
    None => {
      let arr : Array[SkOv] = []
      arr.push(it)
      scope.delegated.set(inst, arr)
    }
  }
}

///|
/// canonical path 的末段（目标节点的 oid）。索引的 class_of/sid_of/has_border
/// 按 oid 建键，路径查询必须先取末段。
fn sk_ov_path_oid(path : String) -> String {
  match path.rev_find("/") {
    Some(i) => path[i + 1:].to_owned()
    None => path
  }
}

///|
fn sk_ov_contains(arr : Array[String], v : String) -> Bool {
  for x in arr.iter() {
    if x == v {
      return true
    }
  }
  false
}

///|
/// override 路径段字符集：`[A-Za-z0-9_-]`（归一化后大写）。
/// 不强制 UUID：仓库 fixture 与野生文件的 do_objectID 可能是短标识。
fn sk_ov_seg_ok(s : String) -> Bool {
  if s == "" {
    return false
  }
  for c in s.iter() {
    let code = c.to_int()
    if !(code >= 48 && code <= 57) &&
      !(code >= 65 && code <= 90) &&
      !(code >= 97 && code <= 122) &&
      code != 95 &&
      code != 45 {
      return false
    }
  }
  true
}

///|
/// 路径化 overrideName：`path/seg_attr[:part]`。从最后一个下划线切 path 与
/// attrTail，attrTail 再按第一个冒号切 attr/part。
priv struct SkOvName {
  segs : Array[String]
  attr : String
  part : String
}

///|
fn sk_override_split_name(raw : String) -> Result[SkOvName, String] {
  let key = raw.trim().to_owned()
  if key == "" {
    return Err("empty key")
  }
  let cut = match key.rev_find("_") {
    Some(i) => i
    None => return Err("missing underscore")
  }
  let path_part = key[0:cut].to_owned()
  let attr_part = key[cut + 1:].to_owned()
  if path_part == "" {
    return Err("empty path")
  }
  let colon = attr_part.find(":")
  let attr_raw = match colon {
    Some(i) => attr_part[0:i].to_owned()
    None => attr_part
  }
  let part = match colon {
    Some(i) => attr_part[i + 1:].to_owned()
    None => ""
  }
  if attr_raw == "" {
    return Err("empty attribute")
  }
  let raw_segs = path_part.split("/").collect()
  if raw_segs.length() > SK_OVERRIDE_MAX_PATH {
    return Err("path > " + SK_OVERRIDE_MAX_PATH.to_string())
  }
  let segs : Array[String] = []
  for seg in raw_segs.iter() {
    let n = sk_oid_norm(seg.to_owned())
    if !sk_ov_seg_ok(n) {
      return Err("bad path segment")
    }
    segs.push(n)
  }
  Ok({ segs, attr: attr_raw.to_lower(), part: part.to_lower() })
}

///|
/// 收集实例自身的 overrideValues（document 顺序）。空 key 也计入
/// name_invalid；超过 1024 条记一次 limit_exceeded 后停止。
fn sk_override_collect(
  layer : @json.Json,
  name : String,
  lossy : Array[String],
) -> Array[SkOv] {
  let out : Array[SkOv] = []
  let vals = sk_jarr(layer, "overrideValues")
  let mut i = 0
  for ov in vals.iter() {
    if i >= SK_OVERRIDE_MAX_ITEMS {
      sk_ov_note(
        lossy,
        "sketch_symbol_override_limit_exceeded",
        name,
        "",
        "items > " + SK_OVERRIDE_MAX_ITEMS.to_string(),
      )
      break
    }
    i = i + 1
    let raw = sk_jstr(ov, "overrideName")
    if raw.trim().to_owned() == "" {
      sk_ov_note(
        lossy,
        "sketch_symbol_override_name_invalid",
        name,
        "",
        "empty key",
      )
      continue
    }
    match sk_override_split_name(raw) {
      Err(reason) =>
        sk_ov_note(
          lossy,
          "sketch_symbol_override_name_invalid",
          name,
          raw,
          reason,
        )
      Ok(nm) => {
        let value = match ov.value("value") {
          Some(v) => v
          None => @json.Json::null()
        }
        out.push({
          segs: nm.segs,
          attr: nm.attr,
          part: nm.part,
          value,
          raw,
        })
      }
    }
  }
  out
}

///|
fn sk_ov_index_child(
  idx : SkOvIndex,
  layer : @json.Json,
  parent_oid : String,
  parent_path : String,
  counter : Array[Int],
  lossy : Array[String],
  name : String,
) -> Unit {
  if counter[1] == 1 {
    return
  }
  if counter[0] >= SK_OVERRIDE_INDEX_MAX_NODES {
    sk_ov_note(
      lossy,
      "sketch_symbol_override_limit_exceeded",
      name,
      "",
      "index > " + SK_OVERRIDE_INDEX_MAX_NODES.to_string(),
    )
    counter[1] = 1
    return
  }
  let oid = sk_oid_norm(sk_jstr(layer, "do_objectID"))
  if oid == "" || !sk_ov_seg_ok(oid) {
    // 空/含路径分隔符等非法 oid 不可寻址：跳过该节点与子树，避免
    // `A/B` 这类直系 oid 与 group A 下的 B 共用同一 canonical path。
    return
  }
  counter[0] = counter[0] + 1
  let path = if parent_path == "" { oid } else { parent_path + "/" + oid }
  if idx.class_of.contains(oid) {
    idx.dup.set(oid, true)
  } else {
    idx.class_of.set(oid, sk_jclass(layer))
    idx.sid_of.set(oid, sk_oid_norm(sk_jstr(layer, "symbolID")))
    idx.parent_of.set(oid, parent_oid)
    idx.path_of.set(oid, path)
    let border = match sk_jobj(layer, "style") {
      Some(style) => {
        let (color, _) = sk_border(style)
        color != "none"
      }
      None => false
    }
    idx.has_border.set(oid, border)
  }
  match idx.children_of.get(parent_oid) {
    Some(kids) => kids.push(oid)
    None => {
      let kids : Array[String] = []
      kids.push(oid)
      idx.children_of.set(parent_oid, kids)
    }
  }
  // symbolInstance 的 layers 是展开结果而非定义：不下钻。
  if sk_jclass(layer) != "symbolInstance" {
    for child in sk_jarr(layer, "layers").iter() {
      sk_ov_index_child(idx, child, oid, path, counter, lossy, name)
    }
  }
}

///|
fn sk_override_index_master(
  master : @json.Json,
  lossy : Array[String],
  name : String,
) -> SkOvIndex {
  let idx = SkOvIndex::default()
  let counter = [0, 0]
  for child in sk_jarr(master, "layers").iter() {
    sk_ov_index_child(idx, child, "", "", counter, lossy, name)
  }
  idx
}

///|
fn sk_override_index_cached(
  master : @json.Json,
  cache : Map[String, SkOvIndex],
  lossy : Array[String],
  name : String,
) -> SkOvIndex {
  let sid = sk_oid_norm(sk_jstr(master, "symbolID"))
  let key = if sid != "" {
    sid
  } else {
    sk_oid_norm(sk_jstr(master, "do_objectID"))
  }
  if key != "" {
    match cache.get(key) {
      Some(idx) => return idx
      None => ()
    }
  }
  let idx = sk_override_index_master(master, lossy, name)
  if key != "" {
    cache.set(key, idx)
  }
  idx
}

///|
fn sk_ov_is_container(cls : String) -> Bool {
  cls == "group" ||
  cls == "artboard" ||
  cls == "symbolMaster" ||
  cls == "page"
}

///|
/// 路径解析。单段是隐式唯一匹配（全 master 后代查 oid，命中规范化到祖先链）；
/// 多段必须是从 master 直接子层开始的连续祖先链，每段先查 dup。
/// 中段遇 symbolInstance 即 Delegate；非容器且非末段 unresolved。
fn sk_override_walk(
  idx : SkOvIndex,
  segs : Array[String],
  root_oid : String,
  root_sid : String,
) -> SkOvWalk {
  let n = segs.length()
  if n == 0 {
    return OvMissing
  }
  let first = segs[0]
  if (root_oid != "" && first == root_oid) ||
    (root_sid != "" && first == root_sid) {
    return OvMasterRoot
  }
  if n == 1 {
    if idx.dup.get(first).unwrap_or(false) {
      return OvAmbiguous
    }
    match idx.path_of.get(first) {
      Some(path) => OvHit(path)
      None => OvMissing
    }
  } else {
    let mut parent = ""
    let mut i = 0
    while i < n {
      let seg = segs[i]
      if idx.dup.get(seg).unwrap_or(false) {
        return OvAmbiguous
      }
      if i == 0 {
        match idx.children_of.get("") {
          Some(kids) =>
            if !sk_ov_contains(kids, seg) {
              return OvMissing
            }
          None => return OvMissing
        }
      } else {
        match idx.parent_of.get(seg) {
          Some(p) =>
            if p != parent {
              return OvMissing
            }
          None => return OvMissing
        }
      }
      if i == n - 1 {
        match idx.path_of.get(seg) {
          Some(path) => return OvHit(path)
          None => return OvMissing
        }
      }
      let cls = idx.class_of.get(seg).unwrap_or("")
      if cls == "symbolInstance" {
        let rest : Array[String] = []
        let mut j = i + 1
        while j < n {
          rest.push(segs[j])
          j = j + 1
        }
        match idx.path_of.get(seg) {
          Some(path) => return OvDelegate(path, rest)
          None => return OvMissing
        }
      }
      if !sk_ov_is_container(cls) {
        return OvNotContainer
      }
      parent = seg
      i = i + 1
    }
    OvMissing
  }
}

///|
/// 颜色值：`#rrggbb` 字符串或 Sketch color 对象。渐变对象单独分类。
fn sk_ov_color_of(value : @json.Json) -> Result[String, String] {
  match value.as_string() {
    Some(s) => {
      let t = s.trim().to_owned()
      match sk_hex_rgb(t) {
        Some(_) => Ok(t.to_lower())
        None => Err("color")
      }
    }
    None => {
      let cls = sk_jclass(value).to_lower()
      if sk_jarr(value, "stops").length() > 0 || cls.contains("gradient") {
        return Err("gradient")
      }
      match (value.value("red"), value.value("green"), value.value("blue")) {
        (Some(r), Some(g), Some(b)) =>
          match (r.as_number(), g.as_number(), b.as_number()) {
            (Some(_), Some(_), Some(_)) => Ok(sk_color_hex(value))
            _ => Err("color")
          }
        _ => Err("color")
      }
    }
  }
}

///|
fn sk_ov_color_alpha(value : @json.Json) -> Double {
  match value.as_object() {
    Some(_) => sk_color_alpha(value)
    None => 1.0
  }
}

///|
fn sk_ov_visible_of(value : @json.Json) -> Bool? {
  match value.as_bool() {
    Some(b) => return Some(b)
    None => ()
  }
  match value.as_string() {
    Some(s) => {
      let t = s.trim().to_lower()
      if t == "true" || t == "1" {
        Some(true)
      } else if t == "false" || t == "0" {
        Some(false)
      } else {
        None
      }
    }
    None =>
      match value.as_number() {
        Some(n) =>
          if n == 1.0 {
            Some(true)
          } else if n == 0.0 {
            Some(false)
          } else {
            None
          }
        None => None
      }
  }
}

///|
fn sk_ov_image_ext_of_bytes(bytes : Bytes) -> String {
  if bytes.length() >= 12 {
    let b0 = bytes.at(0).to_char().to_int()
    let b1 = bytes.at(1).to_char().to_int()
    let b2 = bytes.at(2).to_char().to_int()
    let b3 = bytes.at(3).to_char().to_int()
    if b0 == 137 && b1 == 80 && b2 == 78 && b3 == 71 {
      return "png"
    }
    if b0 == 255 && b1 == 216 {
      return "jpeg"
    }
    if b0 == 82 && b1 == 73 && b2 == 70 && b3 == 70 {
      return "webp"
    }
  }
  "png"
}

///|
/// image override 值：file-ref `_ref`、data-ref `data._data`、归档条目名
/// （自动尝试 `images/` 前缀）或 data URL。
fn sk_ov_image_of(
  value : @json.Json,
  archive : SketchArchive,
) -> Result[String, String] {
  match value.as_string() {
    Some(s) => {
      let t = s.trim().to_owned()
      if t == "" {
        return Err("image")
      }
      if t.starts_with("data:") {
        match sk_data_url(t) {
          Some(_) => return Ok(t)
          None => return Err("image_missing")
        }
      }
      match archive.bytes(t) {
        Some(bytes) => Ok(sk_image_data_url_of_bytes(t, bytes))
        None => {
          if !t.starts_with("images/") {
            let alt = "images/" + t
            match archive.bytes(alt) {
              Some(bytes) => return Ok(sk_image_data_url_of_bytes(alt, bytes))
              None => ()
            }
          }
          Err("image_missing")
        }
      }
    }
    None => {
      let ref = sk_jstr(value, "_ref")
      if ref != "" {
        match archive.bytes(ref) {
          Some(bytes) => return Ok(sk_image_data_url_of_bytes(ref, bytes))
          None => return Err("image_missing")
        }
      }
      match sk_jobj(value, "data") {
        Some(d) => {
          let b64 = sk_jstr(d, "_data").trim().to_owned()
          if b64 != "" {
            let bytes = @base64.decode(b64) catch {
              _ => return Err("image_missing")
            }
            return Ok(
              "data:image/" +
              sk_ov_image_ext_of_bytes(bytes) +
              ";base64," +
              b64,
            )
          }
          Err("image")
        }
        None => Err("image")
      }
    }
  }
}

// ---------------------------------------------------------------------------
// 共享样式（document.json）
// ---------------------------------------------------------------------------

///|
fn sk_shared_entry_key(entry : @json.Json) -> String {
  // 镜像可能只复制 style value（wrapper 元数据不同）：优先比较 value。
  match sk_jobj(entry, "value") {
    Some(v) => v.stringify()
    None => entry.stringify()
  }
}

///|
fn sk_shared_add(
  map : Map[String, @json.Json],
  dup : Map[String, Bool],
  key : String,
  entry : @json.Json,
) -> Unit {
  if key == "" {
    return
  }
  match map.get(key) {
    Some(prev) =>
      // foreign 镜像可能复制同一 shared style：内容相等视为同一命中。
      if sk_shared_entry_key(prev) != sk_shared_entry_key(entry) {
        dup.set(key, true)
      }
    None => map.set(key, entry)
  }
}

///|
fn sk_shared_styles_build(document : @json.Json) -> SkSharedStyles {
  let out = SkSharedStyles::default()
  match sk_jobj(document, "layerStyles") {
    Some(ls) =>
      for o in sk_jarr(ls, "objects").iter() {
        sk_shared_add(
          out.layer,
          out.layer_dup,
          sk_oid_norm(sk_jstr(o, "do_objectID")),
          o,
        )
      }
    None => ()
  }
  match sk_jobj(document, "layerTextStyles") {
    Some(ls) =>
      for o in sk_jarr(ls, "objects").iter() {
        sk_shared_add(out.text, out.text_dup, sk_oid_norm(sk_jstr(o, "do_objectID")), o)
      }
    None => ()
  }
  for f in sk_jarr(document, "foreignLayerStyles").iter() {
    match sk_jobj(f, "localSharedStyle") {
      Some(ls) => {
        sk_shared_add(
          out.layer,
          out.layer_dup,
          sk_oid_norm(sk_jstr(ls, "do_objectID")),
          ls,
        )
        let rid_local = sk_oid_norm(sk_jstr(ls, "remoteStyleID"))
        let rid_foreign = sk_oid_norm(sk_jstr(f, "remoteStyleID"))
        if rid_local != "" {
          sk_shared_add(out.layer, out.layer_dup, rid_local, ls)
        }
        if rid_foreign != "" {
          sk_shared_add(out.layer, out.layer_dup, rid_foreign, ls)
        }
      }
      None => ()
    }
  }
  for f in sk_jarr(document, "foreignTextStyles").iter() {
    match sk_jobj(f, "localSharedStyle") {
      Some(ls) => {
        sk_shared_add(
          out.text,
          out.text_dup,
          sk_oid_norm(sk_jstr(ls, "do_objectID")),
          ls,
        )
        let rid_local = sk_oid_norm(sk_jstr(ls, "remoteStyleID"))
        let rid_foreign = sk_oid_norm(sk_jstr(f, "remoteStyleID"))
        if rid_local != "" {
          sk_shared_add(out.text, out.text_dup, rid_local, ls)
        }
        if rid_foreign != "" {
          sk_shared_add(out.text, out.text_dup, rid_foreign, ls)
        }
      }
      None => ()
    }
  }
  out
}

///|
/// shared style 容器查找：`missing` / `ambiguous`。
fn sk_shared_lookup(
  map : Map[String, @json.Json],
  dup : Map[String, Bool],
  id : String,
) -> Result[@json.Json, String] {
  if dup.get(id).unwrap_or(false) {
    return Err("ambiguous")
  }
  match map.get(id) {
    Some(v) => Ok(v)
    None => Err("missing")
  }
}

///|
/// 共享样式 fills → canonical paint-list（无归档上下文：图案降级并记 partial）。
fn sk_shared_paint_list(value : @json.Json, partial : Array[Bool]) -> String {
  let paints : Array[Paint] = []
  for fill in sk_jarr(value, "fills").iter() {
    let enabled = sk_jbool(fill, "isEnabled", fallback=true)
    let ft = sk_jnum(fill, "fillType", fallback=0.0)
    let ctx = match sk_jobj(fill, "contextSettings") {
      Some(c) => c
      None => @json.Json::null()
    }
    let alpha = sk_clamp01(sk_jnum(ctx, "opacity", fallback=1.0))
    let blend = match sk_blend_name(sk_jnum(ctx, "blendMode", fallback=0.0)) {
      Some(b) => b
      None => {
        partial[0] = true
        "normal"
      }
    }
    if ft == 0.0 {
      match fill.value("color") {
        Some(c) =>
          paints.push({
            kind: PaintSolid,
            enabled,
            color: sk_color_hex(c),
            stops: [],
            angle: 0.0,
            cx: 0.0,
            cy: 0.0,
            radius: 0.0,
            fit: "",
            src: "",
            alpha: alpha * sk_color_alpha(c),
            blend,
            legacy: "",
          })
        None => partial[0] = true
      }
    } else if ft == 1.0 {
      match sk_jobj(fill, "gradient") {
        Some(g) => {
          let raw_stops = sk_jarr(g, "stops")
          let stops : Array[PaintStop] = []
          for st in raw_stops.iter() {
            match st.value("color") {
              Some(c) =>
                stops.push({
                  offset: sk_clamp01(sk_jnum(st, "position", fallback=0.0)),
                  color: sk_color_hex(c),
                  alpha: sk_color_alpha(c),
                })
              None => ()
            }
          }
          if stops.length() < 2 {
            // 单 stop 不能构成可解析渐变；与直接导入的 single_stop 同一口径。
            partial[0] = true
          } else {
            let gtype = sk_jnum(g, "gradientType", fallback=0.0).to_int()
            if gtype == 2 || gtype == 3 {
              partial[0] = true
            }
            let from = match sk_jobj(g, "from") {
              Some(v) => v
              None => @json.Json::null()
            }
            let to = match sk_jobj(g, "to") {
              Some(v) => v
              None => @json.Json::null()
            }
            let fx = sk_jnum(from, "x", fallback=0.0)
            let fy = sk_jnum(from, "y", fallback=0.0)
            let tx = sk_jnum(to, "x", fallback=1.0)
            let ty = sk_jnum(to, "y", fallback=0.0)
            let dx = tx - fx
            let dy = ty - fy
            let radius = Double::sqrt(dx * dx + dy * dy)
            paints.push({
              kind: if gtype == 1 { PaintRadial } else { PaintLinear },
              enabled,
              color: "",
              stops,
              angle: sk_gradient_angle(from, to),
              cx: fx,
              cy: fy,
              radius: if radius > 0.0 { radius } else { 0.5 },
              fit: "",
              src: "",
              alpha,
              blend,
              legacy: "",
            })
          }
        }
        None => partial[0] = true
      }
    } else {
      // 图案需要归档图片：共享样式的 pattern 记 partial 并跳过。
      partial[0] = true
    }
  }
  PaintList::{ paints }.to_text()
}

///|
/// shared layer style → `style_*` 字段。返回 (applied, partial)。
/// Sketch 共享样式语义：`fills`/`borders` 数组存在即整体替换（空数组 =
/// 无填充/无描边），键缺席才保留原值。填充 alpha 并入节点 opacity；
/// 逐 fill 的 blendMode / 边框受 fill alpha 影响等无法表达项记 partial。
fn sk_shared_layer_fields(
  entry : @json.Json,
  out : SkOvAttrs,
) -> Result[(Bool, Bool), String] {
  let value = match sk_jobj(entry, "value") {
    Some(v) => v
    None => return Err("value")
  }
  match value.as_object() {
    Some(_) => ()
    None => return Err("value")
  }
  let mut applied = false
  let mut partial = false
  let fills_present = value.value("fills") is Some(_)
  let fill_list = sk_jarr(value, "fills")
  let mut enabled_fills = 0
  let mut fill_blend = false
  for fill in fill_list.iter() {
    match sk_jobj(fill, "contextSettings") {
      Some(fctx) =>
        if sk_jnum(fctx, "blendMode", fallback=0.0) != 0.0 {
          fill_blend = true
        }
      None => ()
    }
    if !sk_jbool(fill, "isEnabled", fallback=true) {
      continue
    }
    enabled_fills = enabled_fills + 1
    let ft = sk_jnum(fill, "fillType", fallback=0.0)
    if ft == 4.0 {
      partial = true
    }
  }
  if fill_blend {
    // 每层 blend 已进 paint 栈，不再降级。
  }
  if fills_present {
    if enabled_fills == 0 {
      out.style_fill = Some("none")
      applied = true
    } else {
      let flag = [false]
      let fill_text = sk_shared_paint_list(value, flag)
      out.style_fill = Some(fill_text)
      applied = true
      if flag[0] {
        partial = true
      }
    }
  }
  let borders_present = value.value("borders") is Some(_)
  let mut enabled_borders = 0
  let mut first_border_dash = "solid"
  for b in sk_jarr(value, "borders").iter() {
    if sk_jbool(b, "isEnabled", fallback=true) {
      if enabled_borders == 0 {
        first_border_dash = sk_dash_of_border(b)
      }
      enabled_borders = enabled_borders + 1
      // 边框颜色 alpha 无对应字段：丢弃即报 partial。
      match b.value("color") {
        Some(c) =>
          if sk_color_alpha(c) != 1.0 {
            partial = true
          }
        None => ()
      }
    }
  }
  if enabled_borders > 1 {
    partial = true
  }
  if borders_present {
    if enabled_borders == 0 {
      out.style_stroke = Some("none")
      out.style_stroke_width = Some(0.0)
      out.style_stroke_dash = Some("solid")
      applied = true
    } else {
      let (stroke, w) = sk_border(value)
      out.style_stroke = Some(stroke)
      out.style_stroke_width = Some(w)
      out.style_stroke_dash = Some(first_border_dash)
      applied = true
      if stroke == "none" {
        partial = true
      }
    }
  }
  // fill alpha 已进 paint 栈，不再并入节点 opacity。
  match sk_jobj(value, "contextSettings") {
    Some(ctx) => {
      let op = match ctx.value("opacity") {
        Some(v) =>
          match v.as_number() {
            Some(n) => n
            None => {
              partial = true
              1.0
            }
          }
        None => 1.0
      }
      out.style_opacity = Some(sk_clamp01(op, fallback=1.0))
      applied = true
      let mode = sk_jnum(ctx, "blendMode", fallback=0.0)
      if mode != 0.0 {
        match sk_blend_name(mode) {
          Some(b) => out.style_blend = Some(b)
          None => partial = true
        }
      }
    }
    None =>
      // 无 contextSettings 但 fill 自带 alpha：仍要落 opacity，否则半透明
      // 填充会被静默导入为不透明。
      ()
  }
  for shadow in sk_jarr(value, "shadows").iter() {
    if sk_jbool(shadow, "isEnabled", fallback=true) {
      partial = true
      break
    }
  }
  if sk_jarr(value, "innerShadows").length() > 0 {
    partial = true
  }
  match sk_jobj(value, "blur") {
    Some(b) =>
      if sk_jbool(b, "isEnabled", fallback=false) {
        partial = true
      }
    None => ()
  }
  Ok((applied, partial))
}

///|
/// shared text style → `ts_*` 字段。返回 (applied, partial)。
fn sk_shared_text_fields(
  entry : @json.Json,
  out : SkOvAttrs,
) -> Result[(Bool, Bool), String] {
  let value = match sk_jobj(entry, "value") {
    Some(v) => v
    None => return Err("value")
  }
  let attrs = match sk_text_attrs_from_style(value) {
    Some(a) => a
    None => return Err("text_style")
  }
  let mut applied = false
  let mut partial = false
  match sk_attrs_font_size(attrs) {
    Some(v) => {
      out.ts_font_size = Some(v)
      applied = true
    }
    None => ()
  }
  match sk_attrs_font_name(attrs) {
    Some(n) =>
      if n.trim().to_owned() != "" {
        out.ts_font_weight = Some(sk_text_weight_of_name(n))
        out.ts_font_style = Some(sk_font_style_of_name(n))
        applied = true
      }
    None => ()
  }
  match sk_attrs_color(attrs) {
    Some(v) => {
      out.ts_text_color = Some(v)
      applied = true
    }
    None => ()
  }
  match sk_attrs_color_alpha(attrs) {
    Some(a) =>
      if a != 1.0 {
        partial = true
      }
    None => ()
  }
  match sk_attrs_align(attrs) {
    Some(v) => {
      out.ts_text_align = Some(v)
      applied = true
    }
    None => ()
  }
  if sk_attrs_align_lossy(attrs) {
    partial = true
  }
  // 未映射的顶层字体属性（kerning/lineHeight/textBehaviour 等）记 partial，
  // 不静默丢弃。
  match attrs.as_object() {
    Some(obj) =>
      for k in obj.keys() {
        if k != "MSAttributedStringFontAttribute" &&
          k != "MSAttributedStringColorAttribute" &&
          k != "paragraphStyle" {
          partial = true
        }
      }
    None => ()
  }
  // paragraphStyle 只映射 alignment；行高/段距/缩进等统一记 partial，
  // 不再整体跳过。
  match sk_jobj(attrs, "paragraphStyle") {
    Some(p) =>
      if p is Object(pm) {
        for k in pm.keys() {
          if k != "alignment" && k != "_class" {
            partial = true
          }
        }
      }
    None => ()
  }
  Ok((applied, partial))
}

///|
/// 把临时提取结果并入 local：逐字段先 claim 再写。返回被外层 explicit
/// 挡住的字段数（调用方合并成一条 duplicate 上报）。同帧低 tier 的写入
/// 静默跳过（节点内声明优先级：layerStyle → textStyle → 显式字段）。
fn sk_ov_merge(
  scope : SkOvScope,
  path : String,
  dst : SkOvAttrs,
  src : SkOvAttrs,
  cls : String,
  explicit : Bool,
  tier : Int,
) -> Int {
  let mut blocked = 0
  let claim = fn(field : String) -> Bool {
    let r = sk_ov_claim(scope, path, field, explicit, tier)
    if r == 1 {
      blocked = blocked + 1
    }
    r == 0
  }
  match src.text {
    Some(v) => if claim("text") { dst.text = Some(v) }
    None => ()
  }
  match src.visible {
    Some(v) => if claim("visible") { dst.visible = Some(v) }
    None => ()
  }
  match src.image_data {
    Some(v) => if claim("image") { dst.image_data = Some(v) }
    None => ()
  }
  match src.fill {
    Some(v) => if claim("fill") { dst.fill = Some(v) }
    None => ()
  }
  match src.stroke {
    // color:border-0 只改颜色，不占用边框存在性（stroke 字段由
    // style_stroke/显式字段建立），否则同帧 layerStyle 的边框会被挡住。
    Some(v) => if claim("stroke_color") { dst.stroke = Some(v) }
    None => ()
  }
  match src.text_color {
    Some(v) => if claim("text_color") { dst.text_color = Some(v) }
    None => ()
  }
  match src.style_fill {
    Some(v) => {
      let field = if cls == "text" { "text_color" } else { "fill" }
      if claim(field) {
        dst.style_fill = Some(v)
      }
    }
    None => ()
  }
  match src.style_stroke {
    Some(v) => {
      // stroke 存在性与颜色分开占用：border-0 只改色时不能反过来挡住
      // layerStyle 建立边框；最终颜色由 apply 顺序（显式字段后写）决定。
      let ok = claim("stroke")
      let _ = claim("stroke_color")
      if ok {
        dst.style_stroke = Some(v)
      }
    }
    None => ()
  }
  match src.style_stroke_width {
    Some(v) => if claim("stroke_width") { dst.style_stroke_width = Some(v) }
    None => ()
  }
  match src.style_stroke_dash {
    Some(v) => if claim("stroke_dash") { dst.style_stroke_dash = Some(v) }
    None => ()
  }
  match src.style_blend {
    Some(v) => if claim("blend") { dst.style_blend = Some(v) }
    None => ()
  }
  match src.style_opacity {
    Some(v) => if claim("opacity") { dst.style_opacity = Some(v) }
    None => ()
  }
  match src.ts_font_size {
    Some(v) => if claim("font_size") { dst.ts_font_size = Some(v) }
    None => ()
  }
  match src.ts_font_weight {
    Some(v) => if claim("font_weight") { dst.ts_font_weight = Some(v) }
    None => ()
  }
  match src.ts_font_style {
    Some(v) => if claim("font_style") { dst.ts_font_style = Some(v) }
    None => ()
  }
  match src.ts_text_align {
    Some(v) => if claim("text_align") { dst.ts_text_align = Some(v) }
    None => ()
  }
  match src.ts_text_color {
    Some(v) => if claim("text_color") { dst.ts_text_color = Some(v) }
    None => ()
  }
  blocked
}

///|
fn sk_ov_apply_shared_text(
  scope : SkOvScope,
  path : String,
  cls : String,
  entry : @json.Json,
  it : SkOv,
  explicit : Bool,
  name : String,
  lossy : Array[String],
) -> Unit {
  let tmp = SkOvAttrs::default()
  match sk_shared_text_fields(entry, tmp) {
    Ok((applied, partial)) =>
      if !applied {
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unsupported",
          name,
          it.raw,
          "text style fields",
        )
      } else {
        let a = sk_ov_local(scope, path)
        let blocked = sk_ov_merge(scope, path, a, tmp, cls, explicit, 1)
        a.raws.push(it.raw)
        if blocked > 0 {
          sk_ov_duplicate_note(lossy, name, it.raw, "higher-priority override")
        }
        if partial {
          sk_ov_note(
            lossy,
            "sketch_symbol_override_partial",
            name,
            it.raw,
            "unmapped text fields",
          )
        }
        sk_ov_seen_mark(scope, path, it.attr, it.part)
      }
    Err(_) =>
      sk_ov_note(
        lossy,
        "sketch_symbol_override_unsupported",
        name,
        it.raw,
        "text style shape",
      )
  }
}

///|
fn sk_ov_apply_shared_layer(
  scope : SkOvScope,
  path : String,
  cls : String,
  entry : @json.Json,
  it : SkOv,
  explicit : Bool,
  name : String,
  lossy : Array[String],
) -> Unit {
  let tmp = SkOvAttrs::default()
  match sk_shared_layer_fields(entry, tmp) {
    Ok((applied, partial)) =>
      if !applied {
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unsupported",
          name,
          it.raw,
          "layer style fields",
        )
      } else {
        // Text 的空 fills 翻译成 text_color=none 会让文字不可见：
        // 明确 no-op 并上报，不占用 text_color 槽。
        match tmp.style_fill {
          Some(v) =>
            if cls == "text" && v == "none" {
              tmp.style_fill = None
              sk_ov_note(
                lossy,
                "sketch_symbol_override_unsupported",
                name,
                it.raw,
                "text fill none",
              )
            }
          None => ()
        }
        let a = sk_ov_local(scope, path)
        let blocked = sk_ov_merge(scope, path, a, tmp, cls, explicit, 0)
        a.raws.push(it.raw)
        if blocked > 0 {
          sk_ov_duplicate_note(lossy, name, it.raw, "higher-priority override")
        }
        if partial {
          sk_ov_note(
            lossy,
            "sketch_symbol_override_partial",
            name,
            it.raw,
            "unmapped layer fields",
          )
        }
        sk_ov_seen_mark(scope, path, it.attr, it.part)
      }
    Err(_) =>
      sk_ov_note(
        lossy,
        "sketch_symbol_override_unsupported",
        name,
        it.raw,
        "layer style shape",
      )
  }
}

// ---------------------------------------------------------------------------
// 应用
// ---------------------------------------------------------------------------

///|
/// 把已解析属性落到 NodeStyle：`style_*` → `ts_*` → 显式字段。
/// `text_alpha` 保留基础文本颜色的 alpha（style_opacity 覆盖时不被丢掉）；
/// `base_fill_alpha` 是基础填充 alpha（非 Text 清除旧基色 alpha 用）；
/// `base_ctx_opacity` 是原稿 contextSettings.opacity（基色 alpha=0 时
/// 无法从 style.opacity 反推，显式颜色需用它恢复上下文透明度）。
/// Bitmap 没有 fill/border：相关字段合并为一条 unsupported，opacity 照常。
fn sk_override_apply_style(
  attrs : SkOvAttrs,
  style : NodeStyle,
  text_alpha : Double,
  base_fill_alpha : Double,
  base_ctx_opacity : Double,
  cls : String,
  name : String,
  lossy : Array[String],
) -> NodeStyle {
  let mut s = style
  let bitmap = cls == "bitmap"
  let mut bitmap_gated = false
  match attrs.style_fill {
    // Text 只读 text_color；layerStyle 的 fill 对 Text 按文本颜色落位。
    Some(v) => if cls == "text" {
      // 空 fills 已在 merge 前 no-op；这里再兜底一次，绝不写 text_color=none。
      if v != "none" {
        s = { ..s, text_color: v }
      }
    } else if bitmap {
      bitmap_gated = true
    } else {
      s = { ..s, fill: v }
    }
    None => ()
  }
  match attrs.style_stroke {
    Some(v) => if cls == "text" {
      if v != "none" {
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unsupported",
          name,
          attrs.raws.join(","),
          "text has no stroke",
        )
      }
    } else if bitmap {
      bitmap_gated = true
    } else {
      s = { ..s, stroke: v }
    }
    None => ()
  }
  match attrs.style_stroke_width {
    Some(v) => if cls != "text" {
      if bitmap {
        bitmap_gated = true
      } else {
        s = { ..s, stroke_width: v }
      }
    }
    None => ()
  }
  match attrs.style_stroke_dash {
    Some(v) =>
      if cls != "text" {
        s = { ..s, stroke_dash: v }
      }
    None => ()
  }
  match attrs.style_blend {
    Some(v) => s = { ..s, blend: v }
    None => ()
  }
  match attrs.style_opacity {
    Some(v) => {
      s = { ..s, opacity: sk_clamp01(v * text_alpha, fallback=1.0) }
    }
    None => ()
  }
  match attrs.ts_font_size {
    Some(v) => s = { ..s, font_size: v }
    None => ()
  }
  match attrs.ts_font_weight {
    Some(v) => s = { ..s, font_weight: v }
    None => ()
  }
  match attrs.ts_font_style {
    Some(v) => s = { ..s, font_style: v }
    None => ()
  }
  match attrs.ts_text_align {
    Some(v) => s = { ..s, text_align: v }
    None => ()
  }
  match attrs.ts_text_color {
    Some(v) => s = { ..s, text_color: v }
    None => ()
  }
  match attrs.fill {
    Some(v) => if cls == "text" {
      s = { ..s, text_color: v }
    } else if bitmap {
      bitmap_gated = true
    } else {
      s = { ..s, fill: v }
    }
    None => ()
  }
  match attrs.stroke {
    Some(v) =>
      // Text 不渲染描边；border-0 在 Text 上无可落字段，明确上报。
      if cls == "text" {
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unsupported",
          name,
          attrs.raws.join(","),
          "text has no border",
        )
      } else if bitmap {
        bitmap_gated = true
      } else if attrs.stroke_requires_border && s.stroke == "none" {
        // border-0 只改色：有效样式（含 layerStyle）没有边框时不做无源改色。
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unsupported",
          name,
          attrs.raws.join(","),
          "no border to recolor",
        )
      } else {
        s = { ..s, stroke: v }
      }
    None => ()
  }
  match attrs.text_color {
    Some(v) => s = { ..s, text_color: v }
    None => ()
  }
  match attrs.visible {
    Some(v) => s = { ..s, visible: v }
    None => ()
  }
  // 显式颜色 alpha：Text 无边框，alpha 可完整落到节点 opacity；非 Text
  // 仅在 alpha=1 时清除旧基色 alpha，alpha≠1 无对应字段（partial）。
  let has_color = match (attrs.fill, attrs.style_fill, attrs.text_color) {
    (Some(_), _, _) => true
    (_, Some(_), _) => true
    (_, _, Some(_)) => true
    _ => false
  }
  if has_color && !bitmap {
    if cls == "text" {
      if text_alpha > 0.0 {
        s = {
          ..s,
          opacity: sk_clamp01(
            s.opacity / text_alpha * attrs.color_alpha,
            fallback=1.0,
          ),
        }
      } else {
        // 基色 alpha=0 时 style.opacity 已归零，无法反推 ctx；用原稿
        // contextSettings.opacity × 基础 fill alpha 恢复上下文透明度。
        let base_op = match attrs.style_opacity {
          Some(v) => sk_clamp01(v, fallback=1.0)
          None =>
            sk_clamp01(
              base_ctx_opacity * base_fill_alpha,
              fallback=1.0,
            )
        }
        s = {
          ..s,
          opacity: sk_clamp01(base_op * attrs.color_alpha, fallback=1.0),
        }
        sk_ov_note(
          lossy,
          "sketch_symbol_override_partial",
          name,
          attrs.raws.join(","),
          "base alpha 0, context opacity unknown",
        )
      }
    } else if attrs.style_opacity is Some(_) {
      if attrs.color_alpha != 1.0 {
        sk_ov_note(
          lossy,
          "sketch_symbol_override_partial",
          name,
          attrs.raws.join(","),
          "alpha dropped",
        )
      }
    } else if base_fill_alpha > 0.0 {
      if attrs.color_alpha == 1.0 {
        s = {
          ..s,
          opacity: sk_clamp01(s.opacity / base_fill_alpha, fallback=1.0),
        }
      } else {
        sk_ov_note(
          lossy,
          "sketch_symbol_override_partial",
          name,
          attrs.raws.join(","),
          "alpha dropped",
        )
      }
    } else {
      // 基色 fill alpha=0 时 style.opacity 无法反推 ctx；显式填充替换旧
      // 填充后，有效透明度 = 原稿 ctx × override alpha。
      s = {
        ..s,
        opacity: sk_clamp01(
          base_ctx_opacity * attrs.color_alpha,
          fallback=1.0,
        ),
      }
      sk_ov_note(
        lossy,
        "sketch_symbol_override_partial",
        name,
        attrs.raws.join(","),
        "base alpha 0, context opacity unknown",
      )
    }
  }
  if bitmap_gated {
    sk_ov_note(
      lossy,
      "sketch_symbol_override_unsupported",
      name,
      attrs.raws.join(","),
      "bitmap has no fill/border",
    )
  }
  s
}

// ---------------------------------------------------------------------------
// 解析
// ---------------------------------------------------------------------------

///|
fn sk_ov_apply_item(
  scope : SkOvScope,
  idx : SkOvIndex,
  shared : SkSharedStyles,
  archive : SketchArchive,
  path : String,
  it : SkOv,
  explicit : Bool,
  name : String,
  lossy : Array[String],
) -> Unit {
  let cls = idx.class_of.get(sk_ov_path_oid(path)).unwrap_or("")
  if sk_ov_seen_has(scope, path, it.attr, it.part) {
    sk_ov_note(
      lossy,
      "sketch_symbol_override_duplicate",
      name,
      it.raw,
      "",
    )
    return
  }
  // 字段写入统一入口：先 claim 再写。同属性重复已被 seen 拦成 keep-first；
  // 不同属性落到同一目标字段时按 (explicit,tier,seq) 决定后写是否覆盖。
  let claim = fn(field : String) -> Bool {
    let r = sk_ov_claim(scope, path, field, explicit, 2)
    if r == 1 {
      sk_ov_duplicate_note(lossy, name, it.raw, "higher-priority override")
    }
    r == 0
  }
  match it.attr {
    "stringvalue" =>
      if cls != "text" {
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unresolved",
          name,
          it.raw,
          "target is not text",
        )
      } else {
        match it.value.as_string() {
          Some(s) => {
            if claim("text") {
              let a = sk_ov_local(scope, path)
              a.text = Some(s)
              a.raws.push(it.raw)
            }
            sk_ov_seen_mark(scope, path, it.attr, it.part)
          }
          None =>
            sk_ov_note(
              lossy,
              "sketch_symbol_override_unresolved",
              name,
              it.raw,
              "value is not a string",
            )
        }
      }
    "isvisible" =>
      match sk_ov_visible_of(it.value) {
        Some(b) => {
          if claim("visible") {
            let a = sk_ov_local(scope, path)
            a.visible = Some(b)
            a.raws.push(it.raw)
          }
          sk_ov_seen_mark(scope, path, it.attr, it.part)
        }
        None =>
          sk_ov_note(
            lossy,
            "sketch_symbol_override_unresolved",
            name,
            it.raw,
            "value is not boolean",
          )
      }
    "image" =>
      if cls != "bitmap" {
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unresolved",
          name,
          it.raw,
          "target is not a bitmap",
        )
      } else {
        match sk_ov_image_of(it.value, archive) {
          Ok(data) => {
            if claim("image") {
              let a = sk_ov_local(scope, path)
              a.image_data = Some(data)
              a.raws.push(it.raw)
            }
            sk_ov_seen_mark(scope, path, it.attr, it.part)
          }
          Err(reason) =>
            if reason == "image_missing" {
              sk_ov_note(
                lossy,
                "sketch_symbol_override_image_missing",
                name,
                it.raw,
                "",
              )
            } else {
              sk_ov_note(
                lossy,
                "sketch_symbol_override_unresolved",
                name,
                it.raw,
                "image value",
              )
            }
        }
      }
    "textcolor" =>
      if cls != "text" {
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unresolved",
          name,
          it.raw,
          "target is not text",
        )
      } else {
        match sk_ov_color_of(it.value) {
          Ok(hex) => {
            if claim("text_color") {
              let a = sk_ov_local(scope, path)
              a.text_color = Some(hex)
              a.color_alpha = sk_ov_color_alpha(it.value)
              a.raws.push(it.raw)
            }
            sk_ov_seen_mark(scope, path, it.attr, it.part)
          }
          Err(reason) =>
            if reason == "gradient" {
              sk_ov_note(
                lossy,
                "sketch_symbol_override_unsupported",
                name,
                it.raw,
                "gradient color",
              )
            } else {
              sk_ov_note(
                lossy,
                "sketch_symbol_override_unresolved",
                name,
                it.raw,
                "color value",
              )
            }
        }
      }
    "fillcolor" =>
      if cls == "bitmap" {
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unsupported",
          name,
          it.raw,
          "bitmap has no fill",
        )
        sk_ov_seen_mark(scope, path, it.attr, it.part)
      } else {
        match sk_ov_color_of(it.value) {
          Ok(hex) => {
            let field = if cls == "text" { "text_color" } else { "fill" }
            if claim(field) {
              let a = sk_ov_local(scope, path)
              // 非官方 fillColor 别名在 Text 上写 style.fill 不会进入渲染/导出
              // （Text 只读 text_color），按文本颜色落位，避免静默无效。
              if cls == "text" {
                a.text_color = Some(hex)
              } else {
                a.fill = Some(hex)
              }
              a.color_alpha = sk_ov_color_alpha(it.value)
              a.raws.push(it.raw)
            }
            sk_ov_seen_mark(scope, path, it.attr, it.part)
          }
          Err(reason) =>
            if reason == "gradient" {
              sk_ov_note(
                lossy,
                "sketch_symbol_override_unsupported",
                name,
                it.raw,
                "gradient color",
              )
            } else {
              sk_ov_note(
                lossy,
                "sketch_symbol_override_unresolved",
                name,
                it.raw,
                "color value",
              )
            }
        }
      }
    "color" =>
      if it.part != "fill-0" && it.part != "border-0" {
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unsupported",
          name,
          it.raw,
          "color part",
        )
      } else if cls == "bitmap" {
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unsupported",
          name,
          it.raw,
          if it.part == "fill-0" {
            "bitmap has no fill"
          } else {
            "bitmap has no border"
          },
        )
        sk_ov_seen_mark(scope, path, it.attr, it.part)
      } else {
        match sk_ov_color_of(it.value) {
          Ok(hex) => {
            if it.part == "fill-0" {
              let field = if cls == "text" { "text_color" } else { "fill" }
              if claim(field) {
                let a = sk_ov_local(scope, path)
                // 官方 Sketch 转换器对 text 图层用 `_color:fill-0` 表达
                // 文本颜色；Text 渲染/导出只认 text_color，不能写 fill。
                if cls == "text" {
                  a.text_color = Some(hex)
                } else {
                  a.fill = Some(hex)
                }
                a.color_alpha = sk_ov_color_alpha(it.value)
                a.raws.push(it.raw)
              }
            } else {
              // border-0 只改颜色；stroke 存在性由 layerStyle/显式字段
              // 单独占用，避免挡住同帧的边框建立。
              if claim("stroke_color") {
                let a = sk_ov_local(scope, path)
                a.stroke = Some(hex)
                a.stroke_requires_border = true
                a.raws.push(it.raw)
              }
              if sk_ov_color_alpha(it.value) != 1.0 {
                sk_ov_note(
                  lossy,
                  "sketch_symbol_override_partial",
                  name,
                  it.raw,
                  "alpha dropped",
                )
              }
            }
            sk_ov_seen_mark(scope, path, it.attr, it.part)
          }
          Err(reason) =>
            if reason == "gradient" {
              sk_ov_note(
                lossy,
                "sketch_symbol_override_unsupported",
                name,
                it.raw,
                "gradient color",
              )
            } else {
              sk_ov_note(
                lossy,
                "sketch_symbol_override_unresolved",
                name,
                it.raw,
                "color value",
              )
            }
        }
      }
    "textstyle" =>
      if cls != "text" {
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unresolved",
          name,
          it.raw,
          "target is not text",
        )
      } else {
        match it.value.as_string() {
          Some(id) => {
            let sid = sk_oid_norm(id)
            if sid == "" {
              sk_ov_note(
                lossy,
                "sketch_symbol_override_unresolved",
                name,
                it.raw,
                "empty style id",
              )
            } else {
              match sk_shared_lookup(shared.text, shared.text_dup, sid) {
                Ok(entry) =>
                  sk_ov_apply_shared_text(
                    scope,
                    path,
                    cls,
                    entry,
                    it,
                    explicit,
                    name,
                    lossy,
                  )
                Err(reason) =>
                  if reason == "ambiguous" {
                    sk_ov_note(
                      lossy,
                      "sketch_symbol_override_style_ambiguous",
                      name,
                      it.raw,
                      "",
                    )
                  } else {
                    sk_ov_note(
                      lossy,
                      "sketch_symbol_override_style_missing",
                      name,
                      it.raw,
                      "",
                    )
                  }
              }
            }
          }
          None =>
            sk_ov_note(
              lossy,
              "sketch_symbol_override_unresolved",
              name,
              it.raw,
              "style id is not a string",
            )
        }
      }
    "layerstyle" =>
      match it.value.as_string() {
        Some(id) => {
          let sid = sk_oid_norm(id)
          if sid == "" {
            sk_ov_note(
              lossy,
              "sketch_symbol_override_unresolved",
              name,
              it.raw,
              "empty style id",
            )
          } else if shared.layer.contains(sid) {
            match sk_shared_lookup(shared.layer, shared.layer_dup, sid) {
              Ok(entry) =>
                sk_ov_apply_shared_layer(
                  scope,
                  path,
                  cls,
                  entry,
                  it,
                  explicit,
                  name,
                  lossy,
                )
              Err(reason) =>
                if reason == "ambiguous" {
                  sk_ov_note(
                    lossy,
                    "sketch_symbol_override_style_ambiguous",
                    name,
                    it.raw,
                    "",
                  )
                } else {
                  sk_ov_note(
                    lossy,
                    "sketch_symbol_override_style_missing",
                    name,
                    it.raw,
                    "",
                  )
                }
            }
          } else if shared.text.contains(sid) {
            // layerStyle 也可引用 text 容器：仅文本目标可映射。
            if cls != "text" {
              sk_ov_note(
                lossy,
                "sketch_symbol_override_style_missing",
                name,
                it.raw,
                "text style on non-text target",
              )
            } else {
              match sk_shared_lookup(shared.text, shared.text_dup, sid) {
                Ok(entry) =>
                  sk_ov_apply_shared_text(
                    scope,
                    path,
                    cls,
                    entry,
                    it,
                    explicit,
                    name,
                    lossy,
                  )
                Err(reason) =>
                  if reason == "ambiguous" {
                    sk_ov_note(
                      lossy,
                      "sketch_symbol_override_style_ambiguous",
                      name,
                      it.raw,
                      "",
                    )
                  } else {
                    sk_ov_note(
                      lossy,
                      "sketch_symbol_override_style_missing",
                      name,
                      it.raw,
                      "",
                    )
                  }
              }
            }
          } else {
            sk_ov_note(
              lossy,
              "sketch_symbol_override_style_missing",
              name,
              it.raw,
              "",
            )
          }
        }
        None =>
          sk_ov_note(
            lossy,
            "sketch_symbol_override_unresolved",
            name,
            it.raw,
            "style id is not a string",
          )
      }
    "blendmode" | "opacity" | "imageresizebehavior" =>
      sk_ov_note(
        lossy,
        "sketch_symbol_override_unsupported",
        name,
        it.raw,
        it.attr,
      )
    _ =>
      sk_ov_note(
        lossy,
        "sketch_symbol_override_unsupported",
        name,
        it.raw,
        "unknown attribute",
      )
  }
}

///|
/// 解析一帧的 pending（本实例 own + 父帧 delegated）。顺序有语义：
/// 先跑 symbolID 项生成本帧 swaps/blocked，再跑其余项；同 key keep-first。
/// `explicit_count` 是 pending 前缀中来自外层实例（delegated）的条数：
/// 这些项在字段冲突时整体高于本帧 own。
fn sk_override_resolve(
  items : Array[SkOv],
  master : @json.Json,
  masters : Map[String, @json.Json],
  idx_cache : Map[String, SkOvIndex],
  shared : SkSharedStyles,
  archive : SketchArchive,
  name : String,
  lossy : Array[String],
  explicit_count~ : Int = 0,
) -> SkOvScope {
  let scope = SkOvScope::default()
  if items.length() == 0 {
    return scope
  }
  let idx = sk_override_index_cached(master, idx_cache, lossy, name)
  let root_oid = sk_oid_norm(sk_jstr(master, "do_objectID"))
  let root_sid = sk_oid_norm(sk_jstr(master, "symbolID"))
  let swap_delegated : Array[(String, SkOv)] = []
  // 第一趟：symbolID（换主）。
  for it in items.iter() {
    if it.attr != "symbolid" {
      continue
    }
    match sk_override_walk(idx, it.segs, root_oid, root_sid) {
      OvHit(path) =>
        if idx.class_of.get(sk_ov_path_oid(path)).unwrap_or("") != "symbolInstance" {
          sk_ov_note(
            lossy,
            "sketch_symbol_override_unresolved",
            name,
            it.raw,
            "target is not a symbolInstance",
          )
        } else if sk_ov_seen_has(scope, path, it.attr, it.part) {
          sk_ov_note(
            lossy,
            "sketch_symbol_override_duplicate",
            name,
            it.raw,
            "",
          )
        } else {
          let target_sid = match it.value.as_string() {
            Some(s) => sk_oid_norm(s)
            None => ""
          }
          if target_sid == "" {
            scope.blocked.set(path, true)
            sk_ov_note(
              lossy,
              "sketch_symbol_override_unresolved",
              name,
              it.raw,
              "symbolID value",
            )
            sk_ov_seen_mark(scope, path, it.attr, it.part)
          } else if target_sid == idx.sid_of.get(sk_ov_path_oid(path)).unwrap_or("") {
            // 换成自身 = 合法 no-op；不写 swaps，尺寸校验仍按原路径。
            sk_ov_seen_mark(scope, path, it.attr, it.part)
          } else if masters.contains(target_sid) {
            scope.swaps.set(path, target_sid)
            sk_ov_seen_mark(scope, path, it.attr, it.part)
          } else {
            scope.blocked.set(path, true)
            sk_ov_note(
              lossy,
              "sketch_symbol_override_swap_master_missing",
              name,
              it.raw,
              target_sid,
            )
            sk_ov_seen_mark(scope, path, it.attr, it.part)
          }
        }
      OvDelegate(inst, rest) => {
        let d : SkOv = {
          segs: rest,
          attr: it.attr,
          part: it.part,
          value: it.value,
          raw: it.raw,
        }
        swap_delegated.push((inst, d))
      }
      OvAmbiguous =>
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unresolved",
          name,
          it.raw,
          "ambiguous target",
        )
      OvMasterRoot =>
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unresolved",
          name,
          it.raw,
          "master root",
        )
      OvMissing =>
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unresolved",
          name,
          it.raw,
          "missing target",
        )
      OvNotContainer =>
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unresolved",
          name,
          it.raw,
          "target is not a container",
        )
    }
  }
  // 跨边界的 symbolID 项等本帧 blocked 全部就绪后再决定去留，避免
  // “先委托、后换主失败”导致余段硬套旧 master。
  for pair in swap_delegated.iter() {
    let (inst, d) = pair
    if scope.blocked.get(inst).unwrap_or(false) {
      sk_ov_note(
        lossy,
        "sketch_symbol_override_unresolved",
        name,
        d.raw,
        "swap not applied",
      )
    } else {
      sk_ov_delegate(scope, inst, d)
    }
  }
  // 第二趟：其余属性。前 explicit_count 条是父帧 delegated。
  let mut item_index = 0
  for it in items.iter() {
    let explicit = item_index < explicit_count
    item_index = item_index + 1
    if it.attr == "symbolid" {
      continue
    }
    match sk_override_walk(idx, it.segs, root_oid, root_sid) {
      OvHit(path) =>
        sk_ov_apply_item(
          scope,
          idx,
          shared,
          archive,
          path,
          it,
          explicit,
          name,
          lossy,
        )
      OvDelegate(inst, rest) => {
        if scope.blocked.get(inst).unwrap_or(false) {
          sk_ov_note(
            lossy,
            "sketch_symbol_override_unresolved",
            name,
            it.raw,
            "swap not applied",
          )
        } else {
          let d : SkOv = {
            segs: rest,
            attr: it.attr,
            part: it.part,
            value: it.value,
            raw: it.raw,
          }
          sk_ov_delegate(scope, inst, d)
        }
      }
      OvAmbiguous =>
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unresolved",
          name,
          it.raw,
          "ambiguous target",
        )
      OvMasterRoot =>
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unresolved",
          name,
          it.raw,
          "master root",
        )
      OvMissing =>
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unresolved",
          name,
          it.raw,
          "missing target",
        )
      OvNotContainer =>
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unresolved",
          name,
          it.raw,
          "target is not a container",
        )
    }
  }
  scope
}

///|
/// 实例未展开时：每条 own/delegated override 恰好一条 unresolved。
fn sk_override_report_unexpanded(
  items : Array[SkOv],
  name : String,
  lossy : Array[String],
) -> Unit {
  for it in items.iter() {
    sk_ov_note(
      lossy,
      "sketch_symbol_override_unresolved",
      name,
      it.raw,
      "instance not expanded",
    )
  }
}

///|
/// 克隆结束：未到达的 local 目标逐条报 target not reached。预算耗尽时跳过
/// 以免刷屏（全局已有 `sketch_symbol_budget_exceeded`）。
fn sk_override_report_unreached(
  scope : SkOvScope,
  name : String,
  budget : Array[Int],
  lossy : Array[String],
) -> Unit {
  if budget[0] < 0 {
    return
  }
  for path in scope.local.keys() {
    if scope.consumed.get(path).unwrap_or(false) {
      continue
    }
    match scope.local.get(path) {
      Some(a) =>
        sk_ov_note(
          lossy,
          "sketch_symbol_override_unresolved",
          name,
          a.raws.join(","),
          "target not reached",
        )
      None => ()
    }
  }
}
