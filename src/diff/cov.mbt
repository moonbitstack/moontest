///|
/// Functional coverage group counting samples per named bin.
pub struct CovGroup {
  name : String
  priv bins : Map[String, Int32]
}

///|
/// Create an empty coverage group.
pub fn CovGroup::new(name : String) -> CovGroup {
  { name, bins: Map([]), }
}

///|
/// Record one hit for `bin_name`.
pub fn CovGroup::sample(self : CovGroup, bin_name : String) -> Unit {
  let prev = self.bins.get(bin_name).unwrap_or(0)
  self.bins[bin_name] = prev + 1
}

///|
/// Fraction of `expected_bins` that have at least one sample.
pub fn CovGroup::hit_ratio(
  self : CovGroup,
  expected_bins : Array[String],
) -> Double {
  if expected_bins.length() == 0 {
    return 1.0
  }
  let mut hit = 0
  for b in expected_bins {
    if self.bins.get(b).unwrap_or(0) > 0 {
      hit = hit + 1
    }
  }
  hit.to_double() / expected_bins.length().to_double()
}

///|
/// Bin classification for typed `CoverPoint`.
#derive(Eq, @debug.Debug)
pub(all) enum BinKind {
  Value(Int32)
  Range(lo~ : Int32, hi~ : Int32)
  Transition(from~ : Int32, to~ : Int32)
  Ignore(Int32)
  Illegal(Int32)
}

///|
/// Typed functional coverpoint supporting value, range, transition, ignore, and illegal bins.
pub struct CoverPoint {
  name : String
  priv defs : Array[(String, BinKind)]
  priv hits : Map[String, Int32]
  priv illegal : Array[String]
  priv mut prev_val : Int32?
}

///|
/// Create a coverpoint with named bin definitions.
pub fn CoverPoint::new(
  name : String,
  defs : Array[(String, BinKind)],
) -> CoverPoint {
  { name, defs, hits: Map([]), illegal: [], prev_val: None, }
}

///|
/// Sample an integer value against all bins, recording transitions and illegal hits.
pub fn CoverPoint::sample(self : CoverPoint, val : Int32) -> Array[String] {
  let matched : Array[String] = []
  for def in self.defs {
    let (bname, kind) = def
    match kind {
      Value(v) =>
        if val == v {
          self.hits[bname] = self.hits.get(bname).unwrap_or(0) + 1
          matched.push(bname)
        }
      Range(lo~, hi~) =>
        if val >= lo && val <= hi {
          self.hits[bname] = self.hits.get(bname).unwrap_or(0) + 1
          matched.push(bname)
        }
      Transition(from~, to~) =>
        if self.prev_val is Some(pv) && pv == from && val == to {
          self.hits[bname] = self.hits.get(bname).unwrap_or(0) + 1
          matched.push(bname)
        }
      Ignore(v) => {
        let _ = v
      }
      Illegal(v) =>
        if val == v {
          self.illegal.push("\{self.name}.\{bname}(\{val})")
        }
    }
  }
  self.prev_val = Some(val)
  matched
}

///|
/// Return any illegal bin hits recorded so far.
pub fn CoverPoint::illegal_hits(self : CoverPoint) -> Array[String] {
  self.illegal.copy()
}

///|
/// Return names of coverable (non-ignore, non-illegal) bins with zero hits.
pub fn CoverPoint::uncovered_bins(self : CoverPoint) -> Array[String] {
  let out : Array[String] = []
  for def in self.defs {
    match def.1 {
      Ignore(_) | Illegal(_) => ()
      _ => if self.hits.get(def.0).unwrap_or(0) == 0 { out.push(def.0) }
    }
  }
  out
}

///|
/// Ratio of coverable bins hit at least once.
pub fn CoverPoint::coverage_ratio(self : CoverPoint) -> Double {
  let mut total = 0
  let mut hit = 0
  for def in self.defs {
    match def.1 {
      Ignore(_) | Illegal(_) => ()
      _ => {
        total = total + 1
        if self.hits.get(def.0).unwrap_or(0) > 0 {
          hit = hit + 1
        }
      }
    }
  }
  if total == 0 {
    1.0
  } else {
    hit.to_double() / total.to_double()
  }
}

///|
/// Two-dimensional Cartesian cross coverage between two sets of bin labels.
pub struct Cross {
  name : String
  priv bins_a : Array[String]
  priv bins_b : Array[String]
  priv hits : Map[String, Int32]
}

///|
/// Create a cross coverage table over `bins_a x bins_b`.
pub fn Cross::new(
  name : String,
  bins_a : Array[String],
  bins_b : Array[String],
) -> Cross {
  { name, bins_a, bins_b, hits: Map([]), }
}

///|
/// Record a simultaneous hit of `(a, b)`.
pub fn Cross::sample(self : Cross, a : String, b : String) -> Unit {
  let key = "\{a}x\{b}"
  self.hits[key] = self.hits.get(key).unwrap_or(0) + 1
}

///|
/// List every Cartesian pair `(a, b)` that has not yet been hit.
pub fn Cross::uncovered_pairs(self : Cross) -> Array[String] {
  let out : Array[String] = []
  for a in self.bins_a {
    for b in self.bins_b {
      let key = "\{a}x\{b}"
      if self.hits.get(key).unwrap_or(0) == 0 {
        out.push(key)
      }
    }
  }
  out
}

///|
/// Fraction of Cartesian pairs hit at least once.
pub fn Cross::coverage_ratio(self : Cross) -> Double {
  let total = self.bins_a.length() * self.bins_b.length()
  if total == 0 {
    return 1.0
  }
  let missed = self.uncovered_pairs().length()
  (total - missed).to_double() / total.to_double()
}

///|
/// Merged dual-dimensional coverage report combining functional and line coverage.
#derive(Eq, @debug.Debug)
pub(all) struct DualCoverageReport {
  functional_ratio : Double
  line_ratio : Double
  combined_ok : Bool
}

///|
/// Evaluate whether both functional and line coverage meet their minimum thresholds.
pub fn merge_dual_coverage(
  functional_ratio : Double,
  line_ratio : Double,
  min_functional~ : Double = 0.8,
  min_line~ : Double = 0.8,
) -> DualCoverageReport {
  {
    functional_ratio,
    line_ratio,
    combined_ok: functional_ratio >= min_functional && line_ratio >= min_line,
  }
}
