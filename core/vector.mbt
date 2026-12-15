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

///|
/// 读一个 SVG 数值（符号/小数/指数）。返回 (值, 新位置)；非数值返回 None。
fn vec_read_number(s : String, pos : Int32) -> (Double, Int32)? {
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
  let mut frac = 0.0
  let mut div = 10.0
  let mut seen_digit = false
  let mut seen_dot = false
  let mut go = true
  while go && p < n {
    match s.get_char(p) {
      Some(c) => {
        let code = c.to_int()
        if code >= 48 && code <= 57 {
          let d = (code - 48).to_double()
          if seen_dot {
            frac = frac + d / div
            div = div * 10.0
          } else {
            value = value * 10.0 + d
          }
          seen_digit = true
          p = p + 1
        } else if code == 46 && !seen_dot {
          seen_dot = true
          p = p + 1
        } else {
          go = false
        }
      }
      None => go = false
    }
  }
  if !seen_digit {
    return None
  }
  let mut v = value + frac
  // 指数（SVG 数字允许 1e-3；导入产出的规范化文本不会用，但手写 path 可读）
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
                  exp = exp * 10 + (code - 48)
                  edig = true
                  q = q + 1
                } else {
                  ego = false
                }
              }
              None => ego = false
            }
          }
          if edig {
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
        }
      None => ()
    }
  }
  Some((if neg { -v } else { v }, p))
}

///|
/// 从 pos 起连续读 count 个数值（允许逗号/空白分隔）。
fn vec_take_nums(
  s : String,
  pos : Int32,
  count : Int32,
) -> (Array[Double], Int32)? {
  let vals : Array[Double] = []
  let mut p = pos
  let mut i = 0
  while i < count {
    p = vec_skip_sep(s, p)
    match vec_read_number(s, p) {
      Some((v, np)) => {
        vals.push(v)
        p = np
      }
      None => return None
    }
    i = i + 1
  }
  Some((vals, p))
}

///|
fn vec_read_pair(s : String, pos : Int32) -> (Double, Double, Int32)? {
  match vec_take_nums(s, pos, 2) {
    Some((vals, p)) => Some((vals[0], vals[1], p))
    None => None
  }
}

///|
fn vec_read_six(
  s : String,
  pos : Int32,
) -> (Double, Double, Double, Double, Double, Double, Int32)? {
  match vec_take_nums(s, pos, 6) {
    Some((vals, p)) => Some((vals[0], vals[1], vals[2], vals[3], vals[4], vals[5], p))
    None => None
  }
}

///|
fn vec_read_four(
  s : String,
  pos : Int32,
) -> (Double, Double, Double, Double, Int32)? {
  match vec_take_nums(s, pos, 4) {
    Some((vals, p)) => Some((vals[0], vals[1], vals[2], vals[3], p))
    None => None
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
  let mut rx = if rx0 < 0.0 { -rx0 } else { rx0 }
  let mut ry = if ry0 < 0.0 { -ry0 } else { ry0 }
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
/// 解析 SVG path data（M/L/H/V/C/S/Q/T/A/Z）。未知命令/参数不足返回
/// None；圆弧转三次后与其余段统一为直线/三次两种。
pub fn vec_path_parse(d : String) -> Array[VecSubpath]? {
  let n = d.length()
  let subs : Array[VecSubpath] = []
  let mut segs : Array[VecSeg] = []
  let mut has_sub = false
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
      cmd = c
      p = p + 1
    } else if !vec_is_num_start(code) {
      return None
    } else if cmd == ' ' {
      return None
    }
    let upper = vec_upper_char(cmd)
    let rel = cmd.to_int() >= 97 && cmd.to_int() <= 122
    if upper == 'M' {
      match vec_read_pair(d, p) {
        Some((x0, y0, np)) => {
          let x = if rel { cx + x0 } else { x0 }
          let y = if rel { cy + y0 } else { y0 }
          if has_sub {
            subs.push({ start_x, start_y, segs, closed: false })
          }
          segs = []
          start_x = x
          start_y = y
          cx = x
          cy = y
          has_sub = true
          p = np
          prev_kind = 0
          // 后续裸坐标对按 lineto 处理（SVG 的隐式 L）
          cmd = if rel { 'l' } else { 'L' }
        }
        None => return None
      }
    } else if upper == 'L' {
      match vec_read_pair(d, p) {
        Some((x0, y0, np)) => {
          let x = if rel { cx + x0 } else { x0 }
          let y = if rel { cy + y0 } else { y0 }
          segs.push(VecLine(x, y))
          cx = x
          cy = y
          p = np
          prev_kind = 0
        }
        None => return None
      }
    } else if upper == 'H' {
      match vec_take_nums(d, p, 1) {
        Some((vals, np)) => {
          let x = if rel { cx + vals[0] } else { vals[0] }
          segs.push(VecLine(x, cy))
          cx = x
          p = np
          prev_kind = 0
        }
        None => return None
      }
    } else if upper == 'V' {
      match vec_take_nums(d, p, 1) {
        Some((vals, np)) => {
          let y = if rel { cy + vals[0] } else { vals[0] }
          segs.push(VecLine(cx, y))
          cy = y
          p = np
          prev_kind = 0
        }
        None => return None
      }
    } else if upper == 'C' {
      match vec_read_six(d, p) {
        Some((x1, y1, x2, y2, x3, y3, np)) => {
          let (ax1, ay1, ax2, ay2, ax3, ay3) = if rel {
            (cx + x1, cy + y1, cx + x2, cy + y2, cx + x3, cy + y3)
          } else {
            (x1, y1, x2, y2, x3, y3)
          }
          segs.push(VecCubic(ax1, ay1, ax2, ay2, ax3, ay3))
          cx = ax3
          cy = ay3
          last_c2x = ax2
          last_c2y = ay2
          prev_kind = 1
          p = np
        }
        None => return None
      }
    } else if upper == 'S' {
      match vec_read_four(d, p) {
        Some((x2, y2, x3, y3, np)) => {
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
          segs.push(VecCubic(ax1, ay1, ax2, ay2, ax3, ay3))
          cx = ax3
          cy = ay3
          last_c2x = ax2
          last_c2y = ay2
          prev_kind = 1
          p = np
        }
        None => return None
      }
    } else if upper == 'Q' {
      match vec_read_four(d, p) {
        Some((qx, qy, x3, y3, np)) => {
          let (aqx, aqy, ax3, ay3) = if rel {
            (cx + qx, cy + qy, cx + x3, cy + y3)
          } else {
            (qx, qy, x3, y3)
          }
          let c1x = cx + (aqx - cx) * 2.0 / 3.0
          let c1y = cy + (aqy - cy) * 2.0 / 3.0
          let c2x = ax3 + (aqx - ax3) * 2.0 / 3.0
          let c2y = ay3 + (aqy - ay3) * 2.0 / 3.0
          segs.push(VecCubic(c1x, c1y, c2x, c2y, ax3, ay3))
          cx = ax3
          cy = ay3
          last_qx = aqx
          last_qy = aqy
          last_c2x = c2x
          last_c2y = c2y
          prev_kind = 2
          p = np
        }
        None => return None
      }
    } else if upper == 'T' {
      match vec_read_pair(d, p) {
        Some((x3, y3, np)) => {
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
          segs.push(VecCubic(c1x, c1y, c2x, c2y, ax3, ay3))
          cx = ax3
          cy = ay3
          last_qx = aqx
          last_qy = aqy
          last_c2x = c2x
          last_c2y = c2y
          prev_kind = 2
          p = np
        }
        None => return None
      }
    } else if upper == 'Z' {
      if has_sub {
        subs.push({ start_x, start_y, segs, closed: true })
        segs = []
        has_sub = false
        cx = start_x
        cy = start_y
      }
      prev_kind = 0
      cmd = ' '
      // Z 之后只允许新命令；裸数字视为非法
      p = vec_skip_sep(d, p)
      if p < n {
        match d.get_char(p) {
          Some(nc) =>
            if !vec_is_command(nc.to_int()) {
              return None
            }
          None => ()
        }
      }
    } else if upper == 'A' {
      match vec_take_nums(d, p, 7) {
        Some((vals, np)) => {
          let rx = vals[0]
          let ry = vals[1]
          let rot = vals[2]
          let large = vals[3] != 0.0
          let sweep = vals[4] != 0.0
          let ex = if rel { cx + vals[5] } else { vals[5] }
          let ey = if rel { cy + vals[6] } else { vals[6] }
          for seg in vec_arc_segs(cx, cy, rx, ry, rot, large, sweep, ex, ey).iter() {
            segs.push(seg)
          }
          cx = ex
          cy = ey
          prev_kind = 0
          p = np
        }
        None => return None
      }
    } else {
      return None
    }
  }
  if has_sub {
    subs.push({ start_x, start_y, segs, closed: false })
  }
  if subs.length() == 0 {
    return None
  }
  Some(subs)
}

///|
/// VecSubpath → 规范化 SVG d（M/L/C/Z，数值 4 位小数裁尾零）。
pub fn vec_subpaths_to_d(subs : Array[VecSubpath]) -> String {
  let sb = StringBuilder()
  let mut first_sub = true
  for sub in subs.iter() {
    if !first_sub {
      sb.write_char(' ')
    }
    first_sub = false
    sb.write_string("M " + paint_num(sub.start_x) + " " + paint_num(sub.start_y))
    for seg in sub.segs.iter() {
      match seg {
        VecLine(x, y) =>
          sb.write_string(" L " + paint_num(x) + " " + paint_num(y))
        VecCubic(x1, y1, x2, y2, x, y) =>
          sb.write_string(
            " C " +
            paint_num(x1) +
            " " +
            paint_num(y1) +
            " " +
            paint_num(x2) +
            " " +
            paint_num(y2) +
            " " +
            paint_num(x) +
            " " +
            paint_num(y),
          )
      }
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
/// 按比例缩放路径（resize 时保持矢量与节点框一致）。
pub fn vec_scale_path(d : String, sx : Double, sy : Double) -> String {
  match vec_path_parse(d) {
    Some(subs) => {
      let out : Array[VecSubpath] = []
      for sub in subs.iter() {
        let segs : Array[VecSeg] = []
        for seg in sub.segs.iter() {
          match seg {
            VecLine(x, y) => segs.push(VecLine(x * sx, y * sy))
            VecCubic(x1, y1, x2, y2, x, y) =>
              segs.push(
                VecCubic(x1 * sx, y1 * sy, x2 * sx, y2 * sy, x * sx, y * sy),
              )
          }
        }
        out.push({
          start_x: sub.start_x * sx,
          start_y: sub.start_y * sy,
          segs,
          closed: sub.closed,
        })
      }
      vec_subpaths_to_d(out)
    }
    None => d
  }
}

///|
/// 路径是否存在可绘制几何（用于渲染分支与空值判断）。
pub fn vec_path_has_geometry(d : String) -> Bool {
  let t = d.trim()
  t != "" && t != "none"
}
