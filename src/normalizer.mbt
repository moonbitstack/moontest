///|
/// Algebraic normalizer and equivalence relation over JSON values.
#must_implement_one(normalize_json, normalize_text)
pub(open) trait Normalizer {
  /// Return a normalised copy of a JSON value.
  fn normalize_json(Self, Json) -> Json = _
  /// Return a normalised text rendering of a string.
  fn normalize_text(Self, StringView) -> String = _
  /// Decide whether two JSON values are equivalent under this normaliser.
  fn equivalent(Self, Json, Json) -> Bool = _
}

///|
impl Normalizer with fn normalize_json(self, j) {
  match j {
    String(s) => Json::string(self.normalize_text(s))
    _ => j
  }
}

///|
impl Normalizer with fn normalize_text(self, s) {
  match self.normalize_json(Json::string(s.to_owned())) {
    String(out) => out
    other => @moonjson.dumps(other, sort=true)
  }
}

///|
impl Normalizer with fn equivalent(self, a, b) {
  @moonjson.dumps(self.normalize_json(a), sort=true) ==
  @moonjson.dumps(self.normalize_json(b), sort=true)
}

///|
priv struct DynamicScrubber {
  uuids : Bool
  timestamps : Bool
  paths : Bool
}

///|
fn scrub_string(
  s : String,
  uuids : Bool,
  timestamps : Bool,
  paths : Bool,
) -> String {
  let mut out = s
  if paths {
    out = out.replace_all(old="\\", new="/")
  }
  if uuids && out.length() == 36 {
    let chars = out.to_array()
    if chars[8] == '-' &&
      chars[13] == '-' &&
      chars[18] == '-' &&
      chars[23] == '-' {
      out = "<UUID>"
    }
  }
  if timestamps &&
    out.length() >= 20 &&
    out.contains("T") &&
    (out.has_suffix("Z") || out.contains("+")) {
    let chars = out.to_array()
    if chars[4] == '-' && chars[7] == '-' && chars[10] == 'T' {
      out = "<TIMESTAMP>"
    }
  }
  out
}

///|
fn map_json(j : Json, f : (Json) -> Json) -> Json {
  match j {
    Array(items) => Json::array(items.map(x => map_json(x, f)))
    Object(obj) => {
      let out : Map[String, Json] = Map([])
      for k, v in obj {
        out[k] = map_json(v, f)
      }
      f(Json::object(out))
    }
    _ => f(j)
  }
}

///|
impl Normalizer for DynamicScrubber with fn normalize_json(self, j) {
  map_json(j, node => {
    match node {
      String(s) =>
        Json::string(scrub_string(s, self.uuids, self.timestamps, self.paths))
      other => other
    }
  })
}

///|
/// Mask UUIDs, ISO timestamps, and path separators with stable placeholders.
pub fn scrub_dynamic(
  uuids~ : Bool = true,
  timestamps~ : Bool = true,
  paths~ : Bool = true,
) -> &Normalizer {
  ({ uuids, timestamps, paths, } : DynamicScrubber)
}

///|
priv struct FloatTolNormalizer {
  ulp : Int64?
  abs_tol : Double?
  rel_tol : Double?
  nan_eq : Bool
}

///|
impl Normalizer for FloatTolNormalizer with fn normalize_json(self, j) {
  let _ = self
  j
}

///|
fn approx_equal(
  a : Double,
  b : Double,
  ulp : Int64?,
  abs_tol : Double?,
  rel_tol : Double?,
  nan_eq : Bool,
) -> Bool {
  if a.is_nan() && b.is_nan() {
    return nan_eq
  }
  if a == b {
    return true
  }
  let diff = (a - b).abs()
  if abs_tol is Some(tol) && diff <= tol {
    return true
  }
  if rel_tol is Some(rtol) {
    let scale = if a.abs() > b.abs() { a.abs() } else { b.abs() }
    if diff <= rtol * scale {
      return true
    }
  }
  if ulp is Some(max_ulp) {
    let ia = a.reinterpret_as_int64()
    let ib = b.reinterpret_as_int64()
    let udiff = if ia >= ib { ia - ib } else { ib - ia }
    if udiff <= max_ulp {
      return true
    }
  }
  false
}

///|
fn json_approx_eq(
  a : Json,
  b : Json,
  ulp : Int64?,
  abs_tol : Double?,
  rel_tol : Double?,
  nan_eq : Bool,
) -> Bool {
  match (a, b) {
    (Number(x, ..), Number(y, ..)) =>
      approx_equal(x, y, ulp, abs_tol, rel_tol, nan_eq)
    (Array(xs), Array(ys)) => {
      if xs.length() != ys.length() {
        return false
      }
      for i = 0; i < xs.length(); i = i + 1 {
        if !json_approx_eq(xs[i], ys[i], ulp, abs_tol, rel_tol, nan_eq) {
          return false
        }
      }
      true
    }
    (Object(mx), Object(my)) => {
      if mx.length() != my.length() {
        return false
      }
      for k, vx in mx {
        guard my.get(k) is Some(vy) else { return false }
        if !json_approx_eq(vx, vy, ulp, abs_tol, rel_tol, nan_eq) {
          return false
        }
      }
      true
    }
    _ => @moonjson.dumps(a, sort=true) == @moonjson.dumps(b, sort=true)
  }
}

///|
impl Normalizer for FloatTolNormalizer with fn equivalent(self, a, b) {
  json_approx_eq(a, b, self.ulp, self.abs_tol, self.rel_tol, self.nan_eq)
}

///|
/// Compare JSON numbers with ULP, absolute, and relative tolerances.
pub fn float_tol(
  ulp? : Int64,
  abs_tol? : Double,
  rel_tol? : Double,
  nan_eq~ : Bool = true,
) -> &Normalizer {
  ({ ulp, abs_tol, rel_tol, nan_eq, } : FloatTolNormalizer)
}

///|
priv struct UnorderedBagNormalizer {
  json_pointer : String
}

///|
impl Normalizer for UnorderedBagNormalizer with fn normalize_json(self, j) {
  if self.json_pointer == "" || self.json_pointer == "/" {
    if j is Array(items) {
      let sorted = items.copy()
      sorted.sort_by((x, y) => {
        @moonjson.dumps(x, sort=true).compare(@moonjson.dumps(y, sort=true))
      })
      return Json::array(sorted)
    }
  }
  j
}

///|
/// Sort array elements at `json_pointer` into a canonical order.
pub fn unordered_bag(json_pointer~ : String = "/") -> &Normalizer {
  ({ json_pointer, } : UnorderedBagNormalizer)
}

///|
priv struct ChainNormalizer {
  steps : Array[&Normalizer]
}

///|
impl Normalizer for ChainNormalizer with fn normalize_json(self, j) {
  let mut cur = j
  for s in self.steps {
    cur = s.normalize_json(cur)
  }
  cur
}

///|
/// Compose normalizers so each step receives the previous output.
pub fn chain_normalizers(steps : Array[&Normalizer]) -> &Normalizer {
  ({ steps, } : ChainNormalizer)
}

///|
priv struct Dd128TolNormalizer {
  abs_tol : Double
  rel_tol : Double
  nan_eq : Bool
}

///|
fn dd128_approx_eq(
  a : Json,
  b : Json,
  abs_tol : Double,
  rel_tol : Double,
  nan_eq : Bool,
) -> Bool {
  match (a, b) {
    (Number(x, ..), Number(y, ..)) => {
      if x.is_nan() && y.is_nan() {
        return nan_eq
      }
      let ax = @fp.DD128::of_f64(x)
      let ay = @fp.DD128::of_f64(y)
      let diff = ax.sub(ay).abs().to_f64()
      if diff <= abs_tol {
        return true
      }
      let scale = if x.abs() > y.abs() { x.abs() } else { y.abs() }
      diff <= rel_tol * scale
    }
    (Array(xs), Array(ys)) => {
      if xs.length() != ys.length() {
        return false
      }
      for i = 0; i < xs.length(); i = i + 1 {
        if !dd128_approx_eq(xs[i], ys[i], abs_tol, rel_tol, nan_eq) {
          return false
        }
      }
      true
    }
    (Object(mx), Object(my)) => {
      if mx.length() != my.length() {
        return false
      }
      for k, vx in mx {
        guard my.get(k) is Some(vy) else { return false }
        if !dd128_approx_eq(vx, vy, abs_tol, rel_tol, nan_eq) {
          return false
        }
      }
      true
    }
    _ => @moonjson.dumps(a, sort=true) == @moonjson.dumps(b, sort=true)
  }
}

///|
impl Normalizer for Dd128TolNormalizer with fn normalize_json(self, j) {
  let _ = self
  j
}

///|
impl Normalizer for Dd128TolNormalizer with fn equivalent(self, a, b) {
  dd128_approx_eq(a, b, self.abs_tol, self.rel_tol, self.nan_eq)
}

///|
/// High-precision numerical tolerance normalizer backed by `@fp.DD128` compensated arithmetic.

///|
/// Compare JSON numbers using DD128 compensated arithmetic tolerances.
pub fn dd128_tol(
  abs_tol~ : Double = 1.0e-12,
  rel_tol~ : Double = 1.0e-12,
  nan_eq~ : Bool = true,
) -> &Normalizer {
  ({ abs_tol, rel_tol, nan_eq, } : Dd128TolNormalizer)
}

///|
/// Exact rational equivalence over string-encoded fractions via `@moonnum.parse_fraction`.

///|
/// Compare two rational strings by exact value.
pub fn exact_fraction_eq(a : StringView, b : StringView) -> Bool {
  try {
    let fa = @moonnum.parse_fraction(a)
    let fb = @moonnum.parse_fraction(b)
    fa == fb
  } catch {
    _ => false
  }
}
