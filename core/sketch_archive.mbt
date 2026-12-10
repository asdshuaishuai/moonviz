/// Sketch 归档层（docs/14）：ZIP 读写、限额、JSON 解析与路径校验。
///
/// `.sketch` 是 ZIP + JSON + 图片资源。这里只做「字节 ↔ 条目表」，
/// 不解释设计语义；语义映射在 sketch_json.mbt。纯 MoonBit core 实现，
/// 零宿主 import，classic wasm 与 native 同路径。

///|
/// 单个 Sketch 归档的内存表示。条目按归档顺序保留（导出时固定顺序）。
pub(all) struct SketchArchive {
  entries : Map[String, Bytes]
  names : Array[String]
  /// meta.json 的 format version（缺失按 0 记，导入侧告警）
  format_version : Int
  /// 不参与语义映射、但被保留下来的条目数（fonts/previews/未知）
  ignored_entries : Int
}

///|
pub const SKETCH_MAX_PACKAGE_BYTES : Int = 64 * 1024 * 1024

///|
pub const SKETCH_MAX_ENTRY_BYTES : Int = 64 * 1024 * 1024

///|
pub const SKETCH_MAX_TOTAL_BYTES : Int = 256 * 1024 * 1024

///|
pub const SKETCH_MAX_ENTRIES : Int = 2048

///|
pub const SKETCH_JSON_DEPTH : Int = 64

///|
fn sketch_safe_entry_name(name : String) -> Bool {
  if name.length() == 0 {
    return false
  }
  if name[0:1].to_owned() == "/" || name.contains("\\") {
    return false
  }
  for seg in name.split("/") {
    if seg == ".." {
      return false
    }
  }
  true
}

///|
fn sketch_is_json_entry(name : String) -> Bool {
  name == "document.json" ||
  name == "meta.json" ||
  name == "user.json" ||
  name.starts_with("pages/")
}

///|
fn sketch_is_known_entry(name : String) -> Bool {
  sketch_is_json_entry(name) ||
  name.starts_with("images/") ||
  name.starts_with("fonts/") ||
  name.starts_with("previews/")
}

///|
/// 打开归档。只解压一次，所有后续读取走内存条目表。
pub fn SketchArchive::open(data : Bytes) -> Result[SketchArchive, String] {
  if data.length() > SKETCH_MAX_PACKAGE_BYTES {
    return Err("sketch_zip_too_large")
  }
  let limits = @zip.ReadLimits::ReadLimits(
    max_package_bytes=SKETCH_MAX_PACKAGE_BYTES,
    max_entries=SKETCH_MAX_ENTRIES,
    max_entry_uncompressed_bytes=SKETCH_MAX_ENTRY_BYTES,
    max_total_uncompressed_bytes=SKETCH_MAX_TOTAL_BYTES,
  )
  let archive = @zip.read_all(data.exact_view(), limits=limits) catch {
    @zip.ZipError(kind, message) => {
      // ZIP 层已按同一组限额拦截：把机器可读的 LimitKind 映射成稳定的
      // sketch_zip_* 错误码，而不是让调用方解析诊断文案。
      let code = match kind {
        @zip.LimitExceeded(kind=@zip.PackageBytes, limit=_, observed=_) =>
          "sketch_zip_too_large"
        @zip.LimitExceeded(kind=@zip.Entries, limit=_, observed=_) =>
          "sketch_zip_too_many_entries"
        @zip.LimitExceeded(
          kind=@zip.EntryUncompressedBytes,
          limit=_,
          observed=_,
        ) => "sketch_zip_entry_too_large"
        @zip.LimitExceeded(kind=@zip.TotalUncompressedBytes, limit=_, observed=_) =>
          "sketch_zip_total_too_large"
        _ => "sketch_zip_error: " + message
      }
      return Err(code)
    }
  }
  let entries : Map[String, Bytes] = Map([])
  let names : Array[String] = []
  let mut ignored = 0
  for entry in archive.entries() {
    let name = entry.name()
    if !sketch_safe_entry_name(name) {
      return Err("sketch_path_traversal: " + name)
    }
    let payload = entry.data().to_owned()
    names.push(name)
    entries.set(name, payload)
    if !sketch_is_known_entry(name) {
      ignored = ignored + 1
    }
  }
  if !entries.contains("document.json") || !entries.contains("meta.json") {
    return Err("sketch_missing_manifest")
  }
  let mut version = 0
  match entries.get("meta.json") {
    Some(bytes) => {
      let text = @utf8.decode(bytes.exact_view()) catch {
        _ => return Err("sketch_meta_invalid_utf8")
      }
      let meta = @json.parse(text, max_nesting_depth=SKETCH_JSON_DEPTH) catch {
        _ => return Err("sketch_meta_invalid_json")
      }
      match meta.value("version") {
        Some(v) =>
          match v.as_number() {
            Some(n) => version = n.to_int()
            None => ()
          }
        None => ()
      }
    }
    None => ()
  }
  Ok({
    entries,
    names,
    format_version: version,
    ignored_entries: ignored,
  })
}

///|
pub fn SketchArchive::has(self : SketchArchive, name : String) -> Bool {
  self.entries.contains(name)
}

///|
pub fn SketchArchive::bytes(self : SketchArchive, name : String) -> Bytes? {
  self.entries.get(name)
}

///|
/// 读取 UTF-8 JSON 文本条目。
pub fn SketchArchive::text(self : SketchArchive, name : String) -> Result[String, String] {
  match self.entries.get(name) {
    None => Err("sketch_missing_entry: " + name)
    Some(bytes) => {
      let text = @utf8.decode(bytes.exact_view()) catch {
        _ => return Err("sketch_invalid_utf8: " + name)
      }
      Ok(text)
    }
  }
}

///|
/// 解析条目为 JSON（深度受限）。
pub fn SketchArchive::json(self : SketchArchive, name : String) -> Result[@json.Json, String] {
  match self.text(name) {
    Err(error) => Err(error)
    Ok(text) => {
      let value = @json.parse(text, max_nesting_depth=SKETCH_JSON_DEPTH) catch {
        _ => return Err("sketch_invalid_json: " + name)
      }
      Ok(value)
    }
  }
}

///|
/// 按给定顺序写 ZIP。条目序固定 → 同输入字节稳定。
pub fn sketch_archive_write(entries : Array[(String, Bytes)]) -> Result[Bytes, String] {
  let archive = @zip.Archive()
  for pair in entries {
    let (name, data) = pair
    if !sketch_safe_entry_name(name) {
      return Err("sketch_path_traversal: " + name)
    }
    archive.add(name, data.exact_view())
  }
  let bytes = @zip.write(archive) catch {
    @zip.ZipError(_, message) => return Err("sketch_zip_error: " + message)
  }
  Ok(bytes)
}
