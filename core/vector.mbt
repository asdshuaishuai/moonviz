/// 向量路径：NodeStyle.path 的唯一事实源与转换层（0.2.1-dev）。
///
/// `path` 存 SVG path data，坐标系是节点局部像素（0..w / 0..h）。
/// Sketch 的 curvePoint（归一化坐标 + 进出控制柄）与 SVG 的
/// M/L/C/H/V/S/Q/T/Z 子集在这里互转：
/// - 导入：curvePoint → VecSubpath → 规范化 d（只产出 M/L/C/Z）
/// - 导出/补丁：d → VecSubpath → curvePoint（缺失的控制柄按端点补齐）
/// 圆弧 A 按 SVG 规范转换为三次贝塞尔（≤90° 分段），因此 d → 点集
/// 对常见图标路径（含圆角/环形）同样成立。
/// 路径是确定性文本：数值统一 4 位小数并裁尾零，同输入必得同字节。
///
/// 严格性（docs/15 核心路径）：
/// - 硬写入口用 vec_path_validate：`path_invalid:<offset>` /
///   `path_numeric_range:<offset>` / `path_degenerate:<reason>`；
///   语法为 SVG path data 子集，数值是严格十进制（指数 |e| ≤ 308、有限、
///   坐标 |v| ≤ SIZE_SANITY_LIMIT），A 的 flag 只接受 0/1（可紧凑 0110）。
/// - canonical 只产出 M/L/C/Z；Z 后绘制命令从上一子路径起点开新子路径，
///   闭合末段回起点的直线在序列化时省略，空子路径不保留。
/// - vec_path_parse 保持旧 Optional 契约（含 Sketch 导入的宽松调用点）；
///   新写面不得到此为止——必须再经 vec_path_validate 与 kind 校验。
/// - 诊断谓词（退化/越界/同向复合）只提供判定，由 lint/critique 消费；
///   render 不回传诊断，写错误与 lint rule 前缀分属两层。

///|
/// 路径点：端点为绝对坐标；in/out 为三次贝塞尔控制柄（绝对坐标）。
/// `has_in`/`has_out` 为 false 时控制柄坐标等于端点（Sketch 的写法）。
pub(all) struct VecPoint {
  x : Double
  y : Double
  in_x : Double
  in_y : Double
  has_in : Bool
  out_x : Double
  out_y : Double
  has_out : Bool
}

///|
/// 单条子路径：起点 + 段序列 + 是否闭合。
pub(all) struct VecSubpath {
  start_x : Double
  start_y : Double
  segs : Array[VecSeg]
  closed : Bool
}

///|
/// 路径段：直线到端点 / 三次贝塞尔到端点。
pub(all) enum VecSeg {
  VecLine(Double, Double)
  VecCubic(Double, Double, Double, Double, Double, Double)
}

///|
fn vec_is_sep(code : Int) -> Bool {
  code == 32 || code == 9 || code == 10 || code == 13 || code == 44
}

///|
fn vec_skip_sep(s : String, pos : Int32) -> Int32 {
  let n = s.length()
  let mut p = pos
  let mut go = true
  while go && p < n {
    match s.get_char(p) {
      Some(c) => {
        if vec_is_sep(c.to_int()) {
          p = p + 1
        } else {
          go = false
        }
      }
      None => go = false
    }
  }
  p
}

///|
fn vec_is_num_start(code : Int) -> Bool {
  (code >= 48 && code <= 57) || code == 45 || code == 43 || code == 46
}

/// 路径扫描错误：语法错误 / 数值超出规范范围，均携带源串偏移（0 基）。
/// 偏移单位与 String::length 一致（路径语法是 ASCII 子集，字符即字节）。
priv enum VecPathError {
  VecPathSyntax(Int32)
  VecPathRange(Int32)
}

///|
/// 读一个严格十进制数值（R2）：可选符号、整数/小数、e/E 指数。
/// 指数绝对值 > 308 或结果非有限时返回 VecPathRange；整串消费由调用方
/// 负责（路径扫描按 token 边界推进，vec_number_parse 校验 p == length）。
fn vec_read_number_strict(
  s : String,
  pos : Int32,
) -> Result[(Double, Int32), VecPathError] {
  let n = s.length()
  let mut p = pos
  let mut neg = false
  if p < n {
    match s.get_char(p) {
      Some(c) =>
        if c == '-' {
          neg = true
          p = p + 1
        } else if c == '+' {
          p = p + 1
        }
      None => ()
    }
  }
  let mut value = 0.0
  let mut int_digits = 0
  let mut go = true
  while go && p < n {
    match s.get_char(p) {
      Some(c) => {
        let code = c.to_int()
        if code >= 48 && code <= 57 {
          value = value * 10.0 + (code - 48).to_double()
          int_digits = int_digits + 1
          p = p + 1
        } else {
          go = false
        }
      }
      None => go = false
    }
  }
  let mut frac = 0.0
  let mut div = 10.0
  let mut frac_digits = 0
  if p < n {
    match s.get_char(p) {
      Some(c) =>
        if c == '.' {
          p = p + 1
          let mut g = true
          while g && p < n {
            match s.get_char(p) {
              Some(fc) => {
                let code = fc.to_int()
                if code >= 48 && code <= 57 {
                  frac = frac + (code - 48).to_double() / div
                  div = div * 10.0
                  frac_digits = frac_digits + 1
                  p = p + 1
                } else {
                  g = false
                }
              }
              None => g = false
            }
          }
        }
      None => ()
    }
  }
  if int_digits == 0 && frac_digits == 0 {
    return Err(VecPathSyntax(pos))
  }
  let mut v = value + frac
  if p < n {
    match s.get_char(p) {
      Some(c) =>
        if c == 'e' || c == 'E' {
          let mut q = p + 1
          let mut eneg = false
          if q < n {
            match s.get_char(q) {
              Some(sc) =>
                if sc == '-' {
                  eneg = true
                  q = q + 1
                } else if sc == '+' {
                  q = q + 1
                }
              None => ()
            }
          }
          let mut exp = 0
          let mut edig = false
          let mut ego = true
          while ego && q < n {
            match s.get_char(q) {
              Some(ec) => {
                let code = ec.to_int()
                if code >= 48 && code <= 57 {
                  // 指数累加封顶，避免超长指数串溢出 Int
                  if exp < 1000 {
                    exp = exp * 10 + (code - 48)
                  }
                  edig = true
                  q = q + 1
                } else {
                  ego = false
                }
              }
              None => ego = false
            }
          }
          if !edig {
            return Err(VecPathSyntax(p))
          }
          if exp > 308 {
            return Err(VecPathRange(pos))
          }
          let mut k = 0
          while k < exp {
            if eneg {
              v = v / 10.0
            } else {
              v = v * 10.0
            }
            k = k + 1
          }
          p = q
        }
      None => ()
    }
  }
  let out = if neg { -v } else { v }
  if out.is_nan() || out.is_inf() {
    return Err(VecPathRange(pos))
  }
  Ok((out, p))
}

///|
/// 兼容旧调用点的宽松包装（Sketch curvePoint 坐标串等流式扫描）：
/// 只消费一个数值 token，语法失败返回 None。用户面整串校验请用
/// vec_number_parse / vec_path_validate。
fn vec_read_number(s : String, pos : Int32) -> (Double, Int32)? {
  match vec_read_number_strict(s, pos) {
    Ok(t) => Some(t)
    Err(_) => None
  }
}

///|
/// 用户面数值 op 的严格入口（R2）：可选首尾空白，其余整串消费；
/// 非法 token 返回 None（`12x` 不再被前缀解析成 12）。
pub fn vec_number_parse(raw : String) -> Double? {
  let s = raw.trim().to_owned()
  if s.length() == 0 {
    return None
  }
  match vec_read_number_strict(s, 0) {
    Err(_) => None
    Ok((v, p)) => if p == s.length() { Some(v) } else { None }
  }
}

///|
/// 读一个路径坐标：严格数字 + |v| ≤ SIZE_SANITY_LIMIT（R2）。
/// 返回 (值, 新位置, token 起始偏移)。
fn vec_read_coord(
  s : String,
  pos : Int32,
) -> Result[(Double, Int32, Int32), VecPathError] {
  let off = vec_skip_sep(s, pos)
  match vec_read_number_strict(s, off) {
    Err(e) => Err(e)
    Ok((v, np)) =>
      if v.is_nan() ||
        v.is_inf() ||
        v > SIZE_SANITY_LIMIT ||
        v < -SIZE_SANITY_LIMIT {
        Err(VecPathRange(off))
      } else {
        Ok((v, np, off))
      }
  }
}

///|
/// 从 pos 起连续读 count 个坐标（允许逗号/空白分隔）。
fn vec_take_coords(
  s : String,
  pos : Int32,
  count : Int32,
) -> Result[(Array[Double], Int32), VecPathError] {
  let vals : Array[Double] = []
  let mut p = pos
  let mut i = 0
  while i < count {
    match vec_read_coord(s, p) {
      Ok((v, np, _)) => {
        vals.push(v)
        p = np
      }
      Err(e) => return Err(e)
    }
    i = i + 1
  }
  Ok((vals, p))
}

///|
fn vec_read_pair(
  s : String,
  pos : Int32,
) -> Result[(Double, Double, Int32), VecPathError] {
  match vec_take_coords(s, pos, 2) {
    Ok((vals, p)) => Ok((vals[0], vals[1], p))
    Err(e) => Err(e)
  }
}

///|
fn vec_read_six(
  s : String,
  pos : Int32,
) -> Result[(Double, Double, Double, Double, Double, Double, Int32), VecPathError] {
  match vec_take_coords(s, pos, 6) {
    Ok((vals, p)) =>
      Ok((vals[0], vals[1], vals[2], vals[3], vals[4], vals[5], p))
    Err(e) => Err(e)
  }
}

///|
fn vec_read_four(
  s : String,
  pos : Int32,
) -> Result[(Double, Double, Double, Double, Int32), VecPathError] {
  match vec_take_coords(s, pos, 4) {
    Ok((vals, p)) => Ok((vals[0], vals[1], vals[2], vals[3], p))
    Err(e) => Err(e)
  }
}

///|
fn vec_is_command(code : Int) -> Bool {
  (code >= 65 && code <= 90) || (code >= 97 && code <= 122)
}

///|
/// SVG 椭圆弧 → 三次贝塞尔段（端点参数化，SVG 规范 F.6）。
/// 弧长按 ≤90° 分段，每段 alpha=4/3*tan(delta/4)。
fn vec_arc_segs(
  x1 : Double,
  y1 : Double,
  rx0 : Double,
  ry0 : Double,
  phi_deg : Double,
  large : Bool,
  sweep : Bool,
  x2 : Double,
  y2 : Double,
) -> Array[VecSeg] {
  let out : Array[VecSeg] = []
  // R2：负半径由解析层拒绝，这里不得取绝对值掩盖非法输入
  let mut rx = rx0
  let mut ry = ry0
  if rx == 0.0 || ry == 0.0 {
    out.push(VecLine(x2, y2))
    return out
  }
  if vec_near(x1, x2) && vec_near(y1, y2) {
    return out
  }
  let pi = 3.141592653589793
  let phi = phi_deg * pi / 180.0
  let cphi = @math.cos(phi)
  let sphi = @math.sin(phi)
  let dx2 = (x1 - x2) / 2.0
  let dy2 = (y1 - y2) / 2.0
  let x1p = cphi * dx2 + sphi * dy2
  let y1p = -sphi * dx2 + cphi * dy2
  // 半径过小：按规范等比放大
  let lam = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
  if lam > 1.0 {
    let k = Double::sqrt(lam)
    rx = rx * k
    ry = ry * k
  }
  let rx2 = rx * rx
  let ry2 = ry * ry
  let num = rx2 * ry2 - rx2 * y1p * y1p - ry2 * x1p * x1p
  let den = rx2 * y1p * y1p + ry2 * x1p * x1p
  let mut coef = 0.0
  if den > 0.0 {
    let base = num / den
    coef = Double::sqrt(if base > 0.0 { base } else { 0.0 })
    if large == sweep {
      coef = -coef
    }
  }
  let cxp = coef * (rx * y1p / ry)
  let cyp = coef * (-ry * x1p / rx)
  let cx = cphi * cxp - sphi * cyp + (x1 + x2) / 2.0
  let cy = sphi * cxp + cphi * cyp + (y1 + y2) / 2.0
  let ux = (x1p - cxp) / rx
  let uy = (y1p - cyp) / ry
  let vx = (-x1p - cxp) / rx
  let vy = (-y1p - cyp) / ry
  let theta1 = @math.atan2(uy, ux)
  let theta2 = @math.atan2(vy, vx)
  let mut dtheta = theta2 - theta1
  if !sweep && dtheta > 0.0 {
    dtheta = dtheta - 2.0 * pi
  } else if sweep && dtheta < 0.0 {
    dtheta = dtheta + 2.0 * pi
  }
  let abs_d = if dtheta < 0.0 { -dtheta } else { dtheta }
  let segs_f = @math.ceil(abs_d / (pi / 2.0))
  let segs = if segs_f < 1.0 { 1 } else { segs_f.to_int() }
  let delta = dtheta / segs.to_double()
  let alpha = 4.0 / 3.0 * @math.tan(delta / 4.0)
  let mut i = 0
  while i < segs {
    let t1 = theta1 + delta * i.to_double()
    let t2 = theta1 + delta * (i + 1).to_double()
    let c1 = @math.cos(t1)
    let s1 = @math.sin(t1)
    let c2 = @math.cos(t2)
    let s2 = @math.sin(t2)
    let p1x = cx + rx * cphi * c1 - ry * sphi * s1
    let p1y = cy + rx * sphi * c1 + ry * cphi * s1
    let p2x = cx + rx * cphi * c2 - ry * sphi * s2
    let p2y = cy + rx * sphi * c2 + ry * cphi * s2
    let d1x = -rx * cphi * s1 - ry * sphi * c1
    let d1y = -rx * sphi * s1 + ry * cphi * c1
    let d2x = -rx * cphi * s2 - ry * sphi * c2
    let d2y = -rx * sphi * s2 + ry * cphi * c2
    out.push(
      VecCubic(
        p1x + alpha * d1x,
        p1y + alpha * d1y,
        p2x - alpha * d2x,
        p2y - alpha * d2y,
        p2x,
        p2y,
      ),
    )
    i = i + 1
  }
  out
}

///|
fn vec_upper_char(c : Char) -> Char {
  match c {
    'a' => 'A'
    'b' => 'B'
    'c' => 'C'
    'd' => 'D'
    'e' => 'E'
    'f' => 'F'
    'g' => 'G'
    'h' => 'H'
    'i' => 'I'
    'j' => 'J'
    'k' => 'K'
    'l' => 'L'
    'm' => 'M'
    'n' => 'N'
    'o' => 'O'
    'p' => 'P'
    'q' => 'Q'
    'r' => 'R'
    's' => 'S'
    't' => 'T'
    'u' => 'U'
    'v' => 'V'
    'w' => 'W'
    'x' => 'X'
    'y' => 'Y'
    'z' => 'Z'
    _ => c
  }
}

///|
/// R1 唯一合法命令子集：M/m L/l H/h V/v C/c S/s Q/q T/t A/a Z/z。
fn vec_is_path_command(upper : Char) -> Bool {
  match upper {
    'M' | 'L' | 'H' | 'V' | 'C' | 'S' | 'Q' | 'T' | 'A' | 'Z' => true
    _ => false
  }
}

///|
/// R2：单字符 0/1 flag（允许与后续数字紧邻的紧凑写法 0110）。
fn vec_read_flag(
  s : String,
  pos : Int32,
) -> Result[(Bool, Int32), VecPathError] {
  let p = vec_skip_sep(s, pos)
  if p >= s.length() {
    return Err(VecPathSyntax(p))
  }
  match s.get_char(p) {
    Some(c) =>
      if c == '0' {
        Ok((false, p + 1))
      } else if c == '1' {
        Ok((true, p + 1))
      } else {
        Err(VecPathSyntax(p))
      }
    None => Err(VecPathSyntax(p))
  }
}

///|
/// 圆弧参数（A/a）：rx ry rot large-arc sweep x y。
priv struct VecArcArgs {
  rx : Double
  ry : Double
  rot : Double
  large : Bool
  sweep : Bool
  ex : Double
  ey : Double
  next : Int32
}

///|
/// 读一个路径角（A 的 rot）：严格数字 + 有限值，但不做坐标 ±1e6 限制。
/// docs/15 §2.1 规则 8：旋转角可为任意有限数。
fn vec_read_angle(
  s : String,
  pos : Int32,
) -> Result[(Double, Int32), VecPathError] {
  let off = vec_skip_sep(s, pos)
  match vec_read_number_strict(s, off) {
    Err(e) => Err(e)
    Ok(t) => Ok(t)
  }
}

///|
/// 严格读圆弧参数（R2）：flags 只接受 0/1；rx/ry 为负立即报错（不取绝对值）。
fn vec_read_arc_args(
  s : String,
  pos : Int32,
) -> Result[VecArcArgs, VecPathError] {
  let (rx, p1, rx_off) = match vec_read_coord(s, pos) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  if rx < 0.0 {
    return Err(VecPathSyntax(rx_off))
  }
  let (ry, p2, ry_off) = match vec_read_coord(s, p1) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  if ry < 0.0 {
    return Err(VecPathSyntax(ry_off))
  }
  let (rot, p3) = match vec_read_angle(s, p2) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let (large, p4) = match vec_read_flag(s, p3) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let (sweep, p5) = match vec_read_flag(s, p4) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let (ex, p6, _) = match vec_read_coord(s, p5) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let (ey, p7, _) = match vec_read_coord(s, p6) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  Ok({ rx, ry, rot, large, sweep, ex, ey, next: p7 })
}

///|
/// 绝对坐标范围检查（R2）：相对坐标累加后仍须落在 ±SIZE_SANITY_LIMIT。
fn vec_check_abs(v : Double, off : Int32) -> Result[Unit, VecPathError] {
  if v.is_nan() ||
    v.is_inf() ||
    v > SIZE_SANITY_LIMIT ||
    v < -SIZE_SANITY_LIMIT {
    Err(VecPathRange(off))
  } else {
    Ok(())
  }
}

///|
fn vec_check_point(
  x : Double,
  y : Double,
  off : Int32,
) -> Result[Unit, VecPathError] {
  match vec_check_abs(x, off) {
    Err(e) => Err(e)
    Ok(_) => vec_check_abs(y, off)
  }
}

///|
/// R3：空子路径不保留（连续 M / M..Z 无段）；它们对整路径退化判定贡献 0。
fn vec_push_subpath(
  subs : Array[VecSubpath],
  start_x : Double,
  start_y : Double,
  segs : Array[VecSeg],
  closed : Bool,
) -> Unit {
  if segs.length() > 0 {
    subs.push({ start_x, start_y, segs, closed })
  }
}

///|
/// 扫描 SVG path data（R1 子集；隐式重复、S/T 反射、A 转三次贝塞尔）。
/// 成功返回子路径集合；失败携带可稳定断言的偏移语义。
fn vec_path_scan(d : String) -> Result[Array[VecSubpath], VecPathError] {
  let n = d.length()
  let subs : Array[VecSubpath] = []
  let mut segs : Array[VecSeg] = []
  let mut has_sub = false
  let mut started = false
  let mut start_x = 0.0
  let mut start_y = 0.0
  let mut cx = 0.0
  let mut cy = 0.0
  // 上一个命令族：1=三次曲线、2=二次曲线（S/T 的反射控制点依据）
  let mut prev_kind = 0
  let mut last_c2x = 0.0
  let mut last_c2y = 0.0
  let mut last_qx = 0.0
  let mut last_qy = 0.0
  let mut p = 0
  let mut cmd_pos = 0
  // 当前命令：裸数字是同一命令的参数重复（SVG 隐式重复语义）
  let mut cmd = ' '
  while true {
    p = vec_skip_sep(d, p)
    if p >= n {
      break
    }
    let c = match d.get_char(p) {
      Some(ch) => ch
      None => break
    }
    let code = c.to_int()
    if vec_is_command(code) {
      let upper = vec_upper_char(c)
      if !vec_is_path_command(upper) {
        return Err(VecPathSyntax(p))
      }
      cmd = c
      cmd_pos = p
      p = p + 1
    } else if !vec_is_num_start(code) {
      return Err(VecPathSyntax(p))
    } else if cmd == ' ' {
      // 首个命令必须是 M/m；Z 之后也不接受裸数字
      return Err(VecPathSyntax(p))
    }
    let arg_pos = p
    let upper = vec_upper_char(cmd)
    let rel = cmd.to_int() >= 97 && cmd.to_int() <= 122
    if upper == 'M' {
      let (x0, y0, np) = match vec_read_pair(d, p) {
        Ok(t) => t
        Err(e) => return Err(e)
      }
      let x = if rel { cx + x0 } else { x0 }
      let y = if rel { cy + y0 } else { y0 }
      match vec_check_point(x, y, arg_pos) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      if has_sub {
        vec_push_subpath(subs, start_x, start_y, segs, false)
      }
      segs = []
      start_x = x
      start_y = y
      cx = x
      cy = y
      has_sub = true
      started = true
      p = np
      prev_kind = 0
      // 后续裸坐标对按 lineto 处理（SVG 的隐式 L）
      cmd = if rel { 'l' } else { 'L' }
    } else if upper == 'Z' {
      // 规则 4：首个命令必须是 M/m。Z 分支同样受约束——`Z M 0 0 …`
      // 不是合法 SVG path data，不能静默接受。
      if !started {
        return Err(VecPathSyntax(cmd_pos))
      }
      if has_sub {
        vec_push_subpath(subs, start_x, start_y, segs, true)
        segs = []
        has_sub = false
        cx = start_x
        cy = start_y
      }
      prev_kind = 0
      cmd = ' '
      // Z 不接受参数；下一个 token 若是裸数字会在循环顶部报 path_invalid
    } else {
      // R3：Z 后的绘制命令（含隐式重复）从上一子路径起点开新子路径
      if !has_sub {
        if !started {
          return Err(VecPathSyntax(cmd_pos))
        }
        has_sub = true
        start_x = cx
        start_y = cy
        segs = []
      }
      if upper == 'L' {
        let (x0, y0, np) = match vec_read_pair(d, p) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        let x = if rel { cx + x0 } else { x0 }
        let y = if rel { cy + y0 } else { y0 }
        match vec_check_point(x, y, arg_pos) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        segs.push(VecLine(x, y))
        cx = x
        cy = y
        p = np
        prev_kind = 0
      } else if upper == 'H' {
        let (vals, np) = match vec_take_coords(d, p, 1) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        let x = if rel { cx + vals[0] } else { vals[0] }
        match vec_check_abs(x, arg_pos) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        segs.push(VecLine(x, cy))
        cx = x
        p = np
        prev_kind = 0
      } else if upper == 'V' {
        let (vals, np) = match vec_take_coords(d, p, 1) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        let y = if rel { cy + vals[0] } else { vals[0] }
        match vec_check_abs(y, arg_pos) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        segs.push(VecLine(cx, y))
        cy = y
        p = np
        prev_kind = 0
      } else if upper == 'C' {
        let (x1, y1, x2, y2, x3, y3, np) = match vec_read_six(d, p) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        let (ax1, ay1, ax2, ay2, ax3, ay3) = if rel {
          (cx + x1, cy + y1, cx + x2, cy + y2, cx + x3, cy + y3)
        } else {
          (x1, y1, x2, y2, x3, y3)
        }
        match vec_check_point(ax1, ay1, arg_pos) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        match vec_check_point(ax2, ay2, arg_pos) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        match vec_check_point(ax3, ay3, arg_pos) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        segs.push(VecCubic(ax1, ay1, ax2, ay2, ax3, ay3))
        cx = ax3
        cy = ay3
        last_c2x = ax2
        last_c2y = ay2
        prev_kind = 1
        p = np
      } else if upper == 'S' {
        let (x2, y2, x3, y3, np) = match vec_read_four(d, p) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        let (ax2, ay2, ax3, ay3) = if rel {
          (cx + x2, cy + y2, cx + x3, cy + y3)
        } else {
          (x2, y2, x3, y3)
        }
        let (ax1, ay1) = if prev_kind == 1 {
          (2.0 * cx - last_c2x, 2.0 * cy - last_c2y)
        } else {
          (cx, cy)
        }
        match vec_check_point(ax2, ay2, arg_pos) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        match vec_check_point(ax3, ay3, arg_pos) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        segs.push(VecCubic(ax1, ay1, ax2, ay2, ax3, ay3))
        cx = ax3
        cy = ay3
        last_c2x = ax2
        last_c2y = ay2
        prev_kind = 1
        p = np
      } else if upper == 'Q' {
        let (qx, qy, x3, y3, np) = match vec_read_four(d, p) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        let (aqx, aqy, ax3, ay3) = if rel {
          (cx + qx, cy + qy, cx + x3, cy + y3)
        } else {
          (qx, qy, x3, y3)
        }
        let c1x = cx + (aqx - cx) * 2.0 / 3.0
        let c1y = cy + (aqy - cy) * 2.0 / 3.0
        let c2x = ax3 + (aqx - ax3) * 2.0 / 3.0
        let c2y = ay3 + (aqy - ay3) * 2.0 / 3.0
        match vec_check_point(c1x, c1y, arg_pos) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        match vec_check_point(c2x, c2y, arg_pos) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        match vec_check_point(ax3, ay3, arg_pos) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        segs.push(VecCubic(c1x, c1y, c2x, c2y, ax3, ay3))
        cx = ax3
        cy = ay3
        last_qx = aqx
        last_qy = aqy
        last_c2x = c2x
        last_c2y = c2y
        prev_kind = 2
        p = np
      } else if upper == 'T' {
        let (x3, y3, np) = match vec_read_pair(d, p) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        let (ax3, ay3) = if rel {
          (cx + x3, cy + y3)
        } else {
          (x3, y3)
        }
        let (aqx, aqy) = if prev_kind == 2 {
          (2.0 * cx - last_qx, 2.0 * cy - last_qy)
        } else {
          (cx, cy)
        }
        let c1x = cx + (aqx - cx) * 2.0 / 3.0
        let c1y = cy + (aqy - cy) * 2.0 / 3.0
        let c2x = ax3 + (aqx - ax3) * 2.0 / 3.0
        let c2y = ay3 + (aqy - ay3) * 2.0 / 3.0
        match vec_check_point(c1x, c1y, arg_pos) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        match vec_check_point(c2x, c2y, arg_pos) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        match vec_check_point(ax3, ay3, arg_pos) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        segs.push(VecCubic(c1x, c1y, c2x, c2y, ax3, ay3))
        cx = ax3
        cy = ay3
        last_qx = aqx
        last_qy = aqy
        last_c2x = c2x
        last_c2y = c2y
        prev_kind = 2
        p = np
      } else if upper == 'A' {
        let a = match vec_read_arc_args(d, p) {
          Ok(t) => t
          Err(e) => return Err(e)
        }
        let ex = if rel { cx + a.ex } else { a.ex }
        let ey = if rel { cy + a.ey } else { a.ey }
        match vec_check_point(ex, ey, arg_pos) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        let arc_segs = vec_arc_segs(
          cx, cy, a.rx, a.ry, a.rot, a.large, a.sweep, ex, ey,
        )
        for seg in arc_segs.iter() {
          segs.push(seg)
        }
        cx = ex
        cy = ey
        prev_kind = 0
        p = a.next
      } else {
        return Err(VecPathSyntax(cmd_pos))
      }
    }
  }
  if has_sub {
    vec_push_subpath(subs, start_x, start_y, segs, false)
  }
  Ok(subs)
}

///|
/// 解析 SVG path data（M/L/H/V/C/S/Q/T/A/Z）。未知命令/参数不足返回 None；
/// 圆弧转三次后与其余段统一为直线/三次两种。硬写入口应改用
/// vec_path_validate 以获得稳定错误语义（R1）。
pub fn vec_path_parse(d : String) -> Array[VecSubpath]? {
  match vec_path_scan(d) {
    // 空/仅空子路径：保持旧契约（无可绘制子路径 ⇒ None）
    Ok(subs) => if subs.length() == 0 { None } else { Some(subs) }
    Err(_) => None
  }
}

///|
/// 硬写校验（R1/R2/R5）：返回
/// - path_invalid:<offset>      语法/命令/参数错误
/// - path_numeric_range:<offset> 坐标越界、指数越界或非有限
/// - path_degenerate:<reason>   无可绘制几何（no_drawable_segment / zero_length）
pub fn vec_path_validate(d : String) -> Result[Unit, String] {
  match vec_path_scan(d) {
    Err(VecPathSyntax(off)) => Err("path_invalid:" + off.to_string())
    Err(VecPathRange(off)) => Err("path_numeric_range:" + off.to_string())
    Ok(subs) => {
      let mut seg_count = 0
      let mut total = 0.0
      for sub in subs.iter() {
        seg_count = seg_count + sub.segs.length()
        total = total + vec_subpath_control_length(sub)
      }
      if seg_count == 0 {
        Err("path_degenerate:no_drawable_segment")
      } else if total <= 1.0e-6 {
        Err("path_degenerate:zero_length")
      } else {
        Ok(())
      }
    }
  }
}

///|
/// R2：路径数值序列化为 Int64 定点（4 位小数裁尾零）。路径坐标合法域
/// 是 ±1e6，paint_num 的 32 位 to_int 定点在此域会溢出，不得复用。
fn vec_fmt_num(v : Double) -> String {
  if v.is_nan() || v.is_inf() {
    return "0"
  }
  let neg = v < 0.0
  let a = if neg { -v } else { v }
  let scaled = (a * 10000.0 + 0.5).to_int64()
  let whole = scaled / 10000L
  let mut frac = (scaled % 10000L).to_int()
  let sb = StringBuilder()
  if neg && scaled != 0L {
    sb.write_char('-')
  }
  sb.write_string(whole.to_string())
  if frac != 0 {
    // 裁尾零必须同步减少小数位（dec）；否则 0.34（frac=3400→34）会按
    // 「4 位补零」写成 0.0034。补零只补前导零（如 0.0068 → "0068"）。
    let mut dec = 4
    while frac % 10 == 0 {
      frac = frac / 10
      dec = dec - 1
    }
    let digits = frac.to_string()
    sb.write_char('.')
    let mut pad = dec - digits.length()
    while pad > 0 {
      sb.write_char('0')
      pad = pad - 1
    }
    sb.write_string(digits)
  }
  sb.to_string()
}

///|
/// R3：闭合子路径末段直线回到起点（距离 ≤ 1.0e-6）时，序列化省略该段。
fn vec_close_enough(
  ax : Double,
  ay : Double,
  bx : Double,
  by : Double,
) -> Bool {
  let dx = ax - bx
  let dy = ay - by
  dx * dx + dy * dy <= 1.0e-12
}

///|
fn vec_dist(ax : Double, ay : Double, bx : Double, by : Double) -> Double {
  let dx = ax - bx
  let dy = ay - by
  Double::sqrt(dx * dx + dy * dy)
}

///|
/// R5：子路径可绘制控制多边形长度（直线一段；三次曲线三段控制多边形）。
fn vec_subpath_control_length(sub : VecSubpath) -> Double {
  let mut total = 0.0
  let mut px = sub.start_x
  let mut py = sub.start_y
  for seg in sub.segs.iter() {
    match seg {
      VecLine(x, y) => {
        total = total + vec_dist(px, py, x, y)
        px = x
        py = y
      }
      VecCubic(x1, y1, x2, y2, x, y) => {
        total = total + vec_dist(px, py, x1, y1)
        total = total + vec_dist(x1, y1, x2, y2)
        total = total + vec_dist(x2, y2, x, y)
        px = x
        py = y
      }
    }
  }
  total
}

///|
/// R5：整路径退化判据——所有子路径控制多边形总长 ≤ 1.0e-6。
/// 单点、零长直线、M 0 0 Z 退化；端点相同但控制点不同的三次曲线不退化。
pub fn vec_path_control_length(d : String) -> Double? {
  match vec_path_scan(d) {
    Err(_) => None
    Ok(subs) => {
      let mut total = 0.0
      for sub in subs.iter() {
        total = total + vec_subpath_control_length(sub)
      }
      Some(total)
    }
  }
}

///|
/// 是否为可报告的退化路径（非法语法不算退化，走 path_invalid）。
pub fn vec_path_is_degenerate(d : String) -> Bool {
  match vec_path_validate(d) {
    Ok(_) => false
    Err(e) => e.has_prefix("path_degenerate:")
  }
}

///|
/// VecSubpath → 规范化 SVG d（M/L/C/Z，4 位小数裁尾零）。
/// R3 canonical 闭合语义：闭合子路径末段若是回到起点的直线则省略；
/// 末段三次曲线即使终点回起点也保留；空子路径不输出。
pub fn vec_subpaths_to_d(subs : Array[VecSubpath]) -> String {
  let sb = StringBuilder()
  let mut first_sub = true
  for sub in subs.iter() {
    let count = sub.segs.length()
    if count == 0 {
      continue
    }
    // 若闭合末段直线会被省略且这是唯一段，整条子路径无输出（不留 M..Z）
    let mut emitted = count
    if sub.closed {
      match sub.segs[count - 1] {
        VecLine(x, y) =>
          if vec_close_enough(x, y, sub.start_x, sub.start_y) {
            emitted = emitted - 1
          }
        VecCubic(_, _, _, _, _, _) => ()
      }
    }
    if emitted == 0 {
      continue
    }
    if !first_sub {
      sb.write_char(' ')
    }
    first_sub = false
    sb.write_string("M " + vec_fmt_num(sub.start_x) + " " + vec_fmt_num(sub.start_y))
    let mut i = 0
    while i < count {
      let seg = sub.segs[i]
      let mut skip = false
      if sub.closed && i == count - 1 {
        match seg {
          VecLine(x, y) => skip = vec_close_enough(x, y, sub.start_x, sub.start_y)
          VecCubic(_, _, _, _, _, _) => ()
        }
      }
      if !skip {
        match seg {
          VecLine(x, y) =>
            sb.write_string(" L " + vec_fmt_num(x) + " " + vec_fmt_num(y))
          VecCubic(x1, y1, x2, y2, x, y) =>
            sb.write_string(
              " C " +
              vec_fmt_num(x1) +
              " " +
              vec_fmt_num(y1) +
              " " +
              vec_fmt_num(x2) +
              " " +
              vec_fmt_num(y2) +
              " " +
              vec_fmt_num(x) +
              " " +
              vec_fmt_num(y),
            )
        }
      }
      i = i + 1
    }
    if sub.closed {
      sb.write_string(" Z")
    }
  }
  sb.to_string()
}

///|
/// 单条子路径 → 路径点（Sketch curvePoint 的可导出形态）。
/// 闭合路径若末点回到起点，会合并回起点（不产生重复点）。
pub fn vec_subpath_points(sub : VecSubpath) -> Array[VecPoint] {
  let pts : Array[VecPoint] = [
    {
      x: sub.start_x,
      y: sub.start_y,
      in_x: sub.start_x,
      in_y: sub.start_y,
      has_in: false,
      out_x: sub.start_x,
      out_y: sub.start_y,
      has_out: false,
    },
  ]
  for seg in sub.segs.iter() {
    match seg {
      VecLine(x, y) => {
        pts.push({
          x,
          y,
          in_x: x,
          in_y: y,
          has_in: false,
          out_x: x,
          out_y: y,
          has_out: false,
        })
      }
      VecCubic(x1, y1, x2, y2, x, y) => {
        let last = pts.length() - 1
        let prev = pts[last]
        pts[last] = { ..prev, out_x: x1, out_y: y1, has_out: true }
        pts.push({
          x,
          y,
          in_x: x2,
          in_y: y2,
          has_in: true,
          out_x: x,
          out_y: y,
          has_out: false,
        })
      }
    }
  }
  // 闭合且末段回到起点：把末点入控制柄并回起点
  if sub.closed && pts.length() > 1 {
    let last = pts[pts.length() - 1]
    if vec_near(last.x, sub.start_x) && vec_near(last.y, sub.start_y) {
      let first = pts[0]
      pts[0] = { ..first, in_x: last.in_x, in_y: last.in_y, has_in: last.has_in }
      let _ = pts.pop()
    }
  }
  pts
}

///|
/// 路径点（绝对坐标）→ 单条子路径。相邻点之间任一控制柄存在即用三次曲线，
/// 否则用直线；闭合时补末点回起点的段。
pub fn vec_subpath_from_points(
  pts : Array[VecPoint],
  closed : Bool,
) -> VecSubpath? {
  if pts.length() == 0 {
    return None
  }
  let first = pts[0]
  let segs : Array[VecSeg] = []
  let mut i = 1
  while i < pts.length() {
    let prev = pts[i - 1]
    let cur = pts[i]
    if prev.has_out || cur.has_in {
      let c1x = if prev.has_out { prev.out_x } else { prev.x }
      let c1y = if prev.has_out { prev.out_y } else { prev.y }
      let c2x = if cur.has_in { cur.in_x } else { cur.x }
      let c2y = if cur.has_in { cur.in_y } else { cur.y }
      segs.push(VecCubic(c1x, c1y, c2x, c2y, cur.x, cur.y))
    } else {
      segs.push(VecLine(cur.x, cur.y))
    }
    i = i + 1
  }
  // 闭合边由 Z 隐式连接；只有末点出控制柄或起点入控制柄时才显式写回
  // 三次闭合段（否则 d 会多出一条冗余 L 回起点）。
  if closed && pts.length() > 1 {
    let last = pts[pts.length() - 1]
    if last.has_out || first.has_in {
      let c1x = if last.has_out { last.out_x } else { last.x }
      let c1y = if last.has_out { last.out_y } else { last.y }
      let c2x = if first.has_in { first.in_x } else { first.x }
      let c2y = if first.has_in { first.in_y } else { first.y }
      segs.push(VecCubic(c1x, c1y, c2x, c2y, first.x, first.y))
    }
  }
  Some({ start_x: first.x, start_y: first.y, segs, closed })
}

///|
fn vec_near(a : Double, b : Double) -> Bool {
  let d = a - b
  (if d < 0.0 { -d } else { d }) <= 0.001
}

///|
/// 子路径近似有向面积（端点 shoelace；控制柄只影响曲率，不改变轮廓方向）。
pub fn vec_subpath_area(sub : VecSubpath) -> Double {
  let pts = vec_subpath_points(sub)
  if pts.length() < 3 {
    return 0.0
  }
  let mut sum = 0.0
  let mut i = 0
  while i < pts.length() {
    let a = pts[i]
    let b = pts[(i + 1) % pts.length()]
    sum = sum + a.x * b.y - b.x * a.y
    i = i + 1
  }
  sum / 2.0
}

///|
/// 反转子路径方向（进出控制柄互换），用于复合路径统一 winding。
pub fn vec_subpath_reverse(sub : VecSubpath) -> VecSubpath {
  let pts = vec_subpath_points(sub)
  let rev : Array[VecPoint] = []
  let mut i = pts.length() - 1
  while i >= 0 {
    let p = pts[i]
    rev.push({
      x: p.x,
      y: p.y,
      in_x: p.out_x,
      in_y: p.out_y,
      has_in: p.has_out,
      out_x: p.in_x,
      out_y: p.in_y,
      has_out: p.has_in,
    })
    i = i - 1
  }
  match vec_subpath_from_points(rev, sub.closed) {
    Some(v) => v
    None => sub
  }
}

///|
/// R2/R7：严格缩放。解析失败或比例非法必须 Err（禁止 None ⇒ 原串）；
/// 比例必须有限且 > 0——path 缩放因子恒为正。
pub fn vec_scale_path_strict(
  d : String,
  sx : Double,
  sy : Double,
) -> Result[String, String] {
  if sx.is_nan() ||
    sx.is_inf() ||
    sx <= 0.0 ||
    sy.is_nan() ||
    sy.is_inf() ||
    sy <= 0.0 {
    return Err("invalid_scale_factor")
  }
  let subs = match vec_path_scan(d) {
    Ok(v) => v
    Err(VecPathSyntax(off)) => return Err("path_invalid:" + off.to_string())
    Err(VecPathRange(off)) =>
      return Err("path_numeric_range:" + off.to_string())
  }
  if subs.length() == 0 {
    return Err("path_degenerate:no_drawable_segment")
  }
  let out : Array[VecSubpath] = []
  for sub in subs.iter() {
    let start_x = sub.start_x * sx
    let start_y = sub.start_y * sy
    // R2/R7：缩放后的坐标仍须有限且落在 ±SIZE_SANITY_LIMIT；否则硬写面
    // 会得到合法语法但越界的 path，render 静默回退矩形。
    if !vec_scale_coord_ok(start_x) || !vec_scale_coord_ok(start_y) {
      return Err("path_numeric_range:0")
    }
    let segs : Array[VecSeg] = []
    for seg in sub.segs.iter() {
      match seg {
        VecLine(x, y) => {
          let nx = x * sx
          let ny = y * sy
          if !vec_scale_coord_ok(nx) || !vec_scale_coord_ok(ny) {
            return Err("path_numeric_range:0")
          }
          segs.push(VecLine(nx, ny))
        }
        VecCubic(x1, y1, x2, y2, x, y) => {
          let nx1 = x1 * sx
          let ny1 = y1 * sy
          let nx2 = x2 * sx
          let ny2 = y2 * sy
          let nx = x * sx
          let ny = y * sy
          if !vec_scale_coord_ok(nx1) ||
            !vec_scale_coord_ok(ny1) ||
            !vec_scale_coord_ok(nx2) ||
            !vec_scale_coord_ok(ny2) ||
            !vec_scale_coord_ok(nx) ||
            !vec_scale_coord_ok(ny) {
            return Err("path_numeric_range:0")
          }
          segs.push(VecCubic(nx1, ny1, nx2, ny2, nx, ny))
        }
      }
    }
    out.push({ start_x, start_y, segs, closed: sub.closed })
  }
  Ok(vec_subpaths_to_d(out))
}

///|
/// 缩放后的单坐标校验（与 vec_check_abs 同域，offset 未知用 0）。
fn vec_scale_coord_ok(v : Double) -> Bool {
  !v.is_nan() && !v.is_inf() && v <= SIZE_SANITY_LIMIT && v >= -SIZE_SANITY_LIMIT
}

///|
/// 旧 String 包装（兼容既有调用点/测试）：解析失败返回原串。
/// 新的 hard path 写面必须使用 vec_scale_path_strict（R2）。
pub fn vec_scale_path(d : String, sx : Double, sy : Double) -> String {
  match vec_scale_path_strict(d, sx, sy) {
    Ok(s) => s
    Err(_) => d
  }
}

///|
/// R6 解析式缩放的纯函数内核：authored path 的坐标系为 frame，按双轴
/// 映射到目标尺寸；frame 未知（≤0/非有限）时返回 authored 原串、不缩放。
/// 注：NodeStyle.path_frame_* 持久化字段不在本补丁允许的文件内，
/// 调用方需自行保存 frame；本函数只固定数学语义。
pub fn vec_path_in_frame(
  d : String,
  frame_w : Double,
  frame_h : Double,
  width : Double,
  height : Double,
) -> String {
  if frame_w.is_nan() ||
    frame_w.is_inf() ||
    frame_h.is_nan() ||
    frame_h.is_inf() ||
    frame_w <= 0.0 ||
    frame_h <= 0.0 ||
    width.is_nan() ||
    width.is_inf() ||
    height.is_nan() ||
    height.is_inf() ||
    width <= 0.0 ||
    height <= 0.0 {
    return d
  }
  // 1:1 映射不改写 authored 字符串（避免对非 canonical authored 做隐式规范化）
  if frame_w == width && frame_h == height {
    return d
  }
  match vec_scale_path_strict(d, width / frame_w, height / frame_h) {
    Ok(s) => s
    Err(_) => d
  }
}

///|
/// R4：节点对外输出/查询/序列化的有效 path：
/// 仅 Rect 且有几何（trim 非空且非 "none"）时返回 trim 后 path，否则 ""。
pub fn node_effective_path(n : Node) -> String {
  match n.kind {
    Rect => {
      let t = n.style.path.trim().to_owned()
      if t == "" || t == "none" {
        ""
      } else {
        t
      }
    }
    _ => ""
  }
}

///|
/// R6 读时 resolver：把节点 authored path 解析到目标尺寸（solved rect 宽高）。
/// - style.path 非路径（trim 空 / none）或 target ≤0 / 非有限 → authored 原串
/// - frame = path_frame_w/h（两者有限且 >0），否则 frame=target（不缩放，
///   原样返回 authored，不做 canonicalize）
/// - frame == target 时同样原样返回 authored
/// - 缩放经 vec_path_in_frame；任何失败回退 authored
pub fn vec_node_resolved_path(
  n : Node,
  target_w : Double,
  target_h : Double,
) -> String {
  let authored = n.style.path
  let t = authored.trim()
  if t == "" || t == "none" {
    return authored
  }
  if target_w.is_nan() ||
    target_w.is_inf() ||
    target_h.is_nan() ||
    target_h.is_inf() ||
    target_w <= 0.0 ||
    target_h <= 0.0 {
    return authored
  }
  let fw = n.style.path_frame_w
  let fh = n.style.path_frame_h
  if fw.is_nan() ||
    fw.is_inf() ||
    fh.is_nan() ||
    fh.is_inf() ||
    fw <= 0.0 ||
    fh <= 0.0 {
    return authored
  }
  if fw == target_w && fh == target_h {
    return authored
  }
  vec_path_in_frame(authored, fw, fh, target_w, target_h)
}

///|
/// 子路径控制点包围盒（R5 诊断用）。
fn vec_subpath_bbox(sub : VecSubpath) -> (Double, Double, Double, Double) {
  let pts : Array[(Double, Double)] = [(sub.start_x, sub.start_y)]
  for seg in sub.segs.iter() {
    match seg {
      VecLine(x, y) => pts.push((x, y))
      VecCubic(x1, y1, x2, y2, x, y) => {
        pts.push((x1, y1))
        pts.push((x2, y2))
        pts.push((x, y))
      }
    }
  }
  let mut minx = pts[0].0
  let mut miny = pts[0].1
  let mut maxx = pts[0].0
  let mut maxy = pts[0].1
  let mut i = 1
  while i < pts.length() {
    let (x, y) = pts[i]
    if x < minx {
      minx = x
    }
    if x > maxx {
      maxx = x
    }
    if y < miny {
      miny = y
    }
    if y > maxy {
      maxy = y
    }
    i = i + 1
  }
  (minx, miny, maxx, maxy)
}

///|
fn vec_bbox_contains(
  outer : (Double, Double, Double, Double),
  inner : (Double, Double, Double, Double),
) -> Bool {
  let eps = 1.0e-6
  outer.0 <= inner.0 + eps &&
  outer.1 <= inner.1 + eps &&
  outer.2 >= inner.2 - eps &&
  outer.3 >= inner.3 - eps
}

///|
/// R5：path_out_of_frame 的控制点包围盒（端点 + 控制点）。解析失败返回 None。
pub fn vec_path_control_bbox(
  d : String,
) -> (Double, Double, Double, Double)? {
  match vec_path_scan(d) {
    Err(_) => None
    Ok(subs) => {
      if subs.length() == 0 {
        return None
      }
      let first = vec_subpath_bbox(subs[0])
      let mut minx = first.0
      let mut miny = first.1
      let mut maxx = first.2
      let mut maxy = first.3
      for sub in subs.iter() {
        let b = vec_subpath_bbox(sub)
        if b.0 < minx {
          minx = b.0
        }
        if b.1 < miny {
          miny = b.1
        }
        if b.2 > maxx {
          maxx = b.2
        }
        if b.3 > maxy {
          maxy = b.3
        }
      }
      Some((minx, miny, maxx, maxy))
    }
  }
}

///|
/// R5：控制点包围盒越出 [0,w]×[0,h] 的判定，容差 stroke_width/2 + 1px。
/// 比较空间 = 传入的 frame（有 path_frame 时传 authored frame）。
/// 只报不裁剪；非法路径返回 false（由 path_invalid 单独报告）。
pub fn vec_path_out_of_frame(
  d : String,
  frame_w : Double,
  frame_h : Double,
  stroke_width : Double,
) -> Bool {
  // R6：frame 未知（≤0/非有限）视为越界（零尺寸 legacy path 可被诊断）
  if frame_w.is_nan() ||
    frame_w.is_inf() ||
    frame_h.is_nan() ||
    frame_h.is_inf() ||
    frame_w <= 0.0 ||
    frame_h <= 0.0 {
    return true
  }
  match vec_path_control_bbox(d) {
    None => false
    Some((minx, miny, maxx, maxy)) => {
      let sw = if stroke_width.is_nan() ||
        stroke_width.is_inf() ||
        stroke_width < 0.0 {
        0.0
      } else {
        stroke_width
      }
      let tol = sw / 2.0 + 1.0
      minx < -tol || miny < -tol || maxx > frame_w + tol || maxy > frame_h + tol
    }
  }
}

///|
/// R5/R8：多子路径面积同号且一个 bbox 包含另一个（同向复合路径疑似
/// 应挖空的洞）。只报不修，不并入 norms。
pub fn vec_path_compound_same_winding(d : String) -> Bool {
  match vec_path_scan(d) {
    Err(_) => false
    Ok(subs) => {
      let boxes : Array[(Double, Double, Double, Double)] = []
      let areas : Array[Double] = []
      for sub in subs.iter() {
        let a = vec_subpath_area(sub)
        if a > 1.0e-9 || a < -1.0e-9 {
          areas.push(a)
          boxes.push(vec_subpath_bbox(sub))
        }
      }
      if areas.length() < 2 {
        return false
      }
      let positive = areas[0] > 0.0
      for a in areas.iter() {
        if (a > 0.0) != positive {
          return false
        }
      }
      let mut i = 0
      while i < boxes.length() {
        let mut j = i + 1
        while j < boxes.length() {
          if vec_bbox_contains(boxes[i], boxes[j]) ||
            vec_bbox_contains(boxes[j], boxes[i]) {
            return true
          }
          j = j + 1
        }
        i = i + 1
      }
      false
    }
  }
}

///|
/// 路径是否存在可绘制几何（用于渲染分支与空值判断）。
/// R1：只有 trim 空或小写 none 清除；其他非空串一律视为有几何。
pub fn vec_path_has_geometry(d : String) -> Bool {
  let t = d.trim()
  t != "" && t != "none"
}

///|
/// 路径可否作为矢量绘制：trim 非空且非 "none"，且 `vec_path_validate` 通过
/// （语法/范围/非退化）。SVG/HTML/React 的 path 分支与 PNG/终端的 path
/// 降级判定（R10）共用同一判据。
pub fn vec_path_drawable(d : String) -> Bool {
  let t = d.trim()
  if t == "" || t == "none" {
    return false
  }
  match vec_path_validate(d) {
    Ok(_) => true
    Err(_) => false
  }
}

// ---------------------------------------------------------------------------
// R1：lenient 载入的 path 债务面（文档级、实时重算，不信任 path_error）
// ---------------------------------------------------------------------------

///|
/// 单条 path 债务：node_id 与 vec_path_validate 错误码（或非 Rect 的
/// path_requires_rect:<kind>）。
pub(all) struct PathDebt {
  node_id : String
  error : String
}

///|
fn vec_node_kind_name(kind : NodeKind) -> String {
  match kind {
    Frame => "frame"
    Group => "group"
    Rect => "rect"
    Text => "text"
    Image => "image"
  }
}

///|
/// 文档 path 债务：按 doc.nodes.keys 遍历序逐节点实时重算。
/// - trim 后空或 "none"：无债务
/// - Rect：vec_path_validate Err 产出 {node_id, error}
/// - 非 Rect（内存中残留的防御性路径）：path_requires_rect:<kind>
/// - 空文档返回 []
pub fn Document::path_debts(self : Document) -> Array[PathDebt] {
  let out : Array[PathDebt] = []
  for id in self.nodes.keys() {
    match self.nodes.get(id) {
      None => ()
      Some(n) => {
        let t = n.style.path.trim()
        if t != "" && t != "none" {
          match n.kind {
            Rect =>
              match vec_path_validate(n.style.path) {
                Ok(_) => ()
                Err(e) => out.push({ node_id: id, error: e })
              }
            _ =>
              out.push({
                node_id: id,
                error: "path_requires_rect:" + vec_node_kind_name(n.kind),
              })
          }
        }
      }
    }
  }
  out
}
