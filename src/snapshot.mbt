///|
/// Backend storage interface for named golden snapshots.
pub(open) trait SnapshotStore {
  /// Read the accepted golden snapshot for `name`, if present.
  fn read_snapshot(Self, String) -> String?
  /// Write the accepted golden snapshot for `name`.
  fn write_snapshot(Self, String, String) -> Unit
  /// Write a pending `.snap.new` candidate for review.
  fn write_pending(Self, String, String) -> Unit
}

///|
/// In-memory snapshot store for pure cross-target tests.
struct MemSnapshotStore {
  accepted : Map[String, String]
  pending : Map[String, String]
}

///|
/// Create an empty in-memory snapshot store.
pub fn MemSnapshotStore::new() -> MemSnapshotStore {
  { accepted: Map([]), pending: Map([]), }
}

///|
/// Preload an accepted snapshot value.
pub fn MemSnapshotStore::seed(
  self : MemSnapshotStore,
  name : String,
  content : String,
) -> Unit {
  self.accepted[name] = content
}

///|
/// Inspect a pending `.snap.new` entry if one was written.
pub fn MemSnapshotStore::pending_of(
  self : MemSnapshotStore,
  name : String,
) -> String? {
  self.pending.get(name)
}

///|
pub impl SnapshotStore for MemSnapshotStore with fn read_snapshot(self, name) {
  self.accepted.get(name)
}

///|
pub impl SnapshotStore for MemSnapshotStore with fn write_snapshot(
  self,
  name,
  content,
) {
  self.accepted[name] = content
  self.pending.remove(name)
}

///|
pub impl SnapshotStore for MemSnapshotStore with fn write_pending(
  self,
  name,
  content,
) {
  self.pending[name] = content
}

///|
/// Result of comparing a rendered value against a golden snapshot.
#derive(Eq, @debug.Debug)
pub(all) enum SnapshotOutcome {
  Matched
  Updated
  PendingNew(diff~ : String)
  Mismatch(diff~ : String)
}

///|
/// Split text into lines preserving empty lines.
fn split_lines(s : String) -> Array[String] {
  let out : Array[String] = []
  let cur = StringBuilder()
  for ch in s {
    if ch == '\n' {
      out.push(cur.to_string())
      cur.reset()
    } else if ch != '\r' {
      cur.write_char(ch)
    }
  }
  out.push(cur.to_string())
  out
}

///|
/// Render a Patience-style unified diff hunk between `expected` and `actual`.
pub fn patience_diff(expected : String, actual : String) -> String {
  if expected == actual {
    return ""
  }
  let a = split_lines(expected)
  let b = split_lines(actual)
  let m = a.length()
  let n = b.length()
  // Find unique-line anchors (Patience step) then fall back to LCS table.
  let dp : Array[Array[Int32]] = Array::makei(m + 1, _ => Array::make(n + 1, 0))
  for i = m - 1; i >= 0; i = i - 1 {
    for j = n - 1; j >= 0; j = j - 1 {
      dp[i][j] = if a[i] == b[j] {
        dp[i + 1][j + 1] + 1
      } else if dp[i + 1][j] >= dp[i][j + 1] {
        dp[i + 1][j]
      } else {
        dp[i][j + 1]
      }
    }
  }
  let sb = StringBuilder()
  sb.write_string("--- expected\n+++ actual\n@@ -1,\{m} +1,\{n} @@\n")
  let mut i = 0
  let mut j = 0
  while i < m || j < n {
    if i < m && j < n && a[i] == b[j] {
      sb.write_string(" \{a[i]}\n")
      i = i + 1
      j = j + 1
    } else if i < m && (j == n || dp[i + 1][j] >= dp[i][j + 1]) {
      sb.write_string("-\{a[i]}\n")
      i = i + 1
    } else {
      sb.write_string("+\{b[j]}\n")
      j = j + 1
    }
  }
  sb.to_string()
}

///|
fn apply_text_normalizer(raw : String, norm : &Normalizer?) -> String {
  match norm {
    Some(n) => n.normalize_text(raw)
    None => raw
  }
}

///|
/// Compare an inline value against `expected` string with optional normalization.
#callsite(autofill(args_loc, loc))
pub fn expect_inline_snapshot(
  actual : String,
  expected : String,
  normalizer? : &Normalizer,
  loc~ : SourceLoc,
  args_loc~ : ArgsLoc,
) -> Unit raise TestError {
  let _ = args_loc
  let act_n = apply_text_normalizer(actual, normalizer)
  let exp_n = apply_text_normalizer(expected, normalizer)
  if act_n != exp_n {
    let diff = patience_diff(exp_n, act_n)
    raise AssertionFailed(
      msg="inline snapshot mismatch:\n\{diff}",
      loc=loc.to_string(),
    )
  }
}

///|
/// Compare a named snapshot against `store`, applying `mode` and optional `normalizer`.
#callsite(autofill(args_loc, loc))
pub fn expect_snapshot(
  name : String,
  actual : String,
  store : &SnapshotStore,
  mode~ : SnapshotMode = Check,
  normalizer? : &Normalizer,
  loc~ : SourceLoc,
  args_loc~ : ArgsLoc,
) -> SnapshotOutcome raise TestError {
  let _ = args_loc
  let act_n = apply_text_normalizer(actual, normalizer)
  match store.read_snapshot(name) {
    None =>
      match mode {
        Update => {
          store.write_snapshot(name, act_n)
          Updated
        }
        Review => {
          store.write_pending("\{name}.snap.new", act_n)
          PendingNew(diff=patience_diff("", act_n))
        }
        Check => {
          store.write_pending("\{name}.snap.new", act_n)
          raise AssertionFailed(
            msg="missing snapshot '\{name}'; wrote \{name}.snap.new",
            loc=loc.to_string(),
          )
        }
      }
    Some(prev) => {
      let prev_n = apply_text_normalizer(prev, normalizer)
      if prev_n == act_n {
        Matched
      } else {
        let diff = patience_diff(prev_n, act_n)
        match mode {
          Update => {
            store.write_snapshot(name, act_n)
            Updated
          }
          Review => {
            store.write_pending("\{name}.snap.new", act_n)
            PendingNew(diff~)
          }
          Check => {
            store.write_pending("\{name}.snap.new", act_n)
            raise AssertionFailed(
              msg="snapshot '\{name}' mismatch:\n\{diff}",
              loc=loc.to_string(),
            )
          }
        }
      }
    }
  }
}

///|
/// Compare a JSON value against a named snapshot using canonical sorted formatting.
#callsite(autofill(args_loc, loc))
pub fn expect_json_snapshot(
  name : String,
  actual : Json,
  store : &SnapshotStore,
  mode~ : SnapshotMode = Check,
  normalizer? : &Normalizer,
  loc~ : SourceLoc,
  args_loc~ : ArgsLoc,
) -> SnapshotOutcome raise TestError {
  let norm_json = match normalizer {
    Some(n) => n.normalize_json(actual)
    None => actual
  }
  let rendered = @moonjson.dumps(norm_json, sort=true, indent=2)
  expect_snapshot(name, rendered, store, mode~, loc~, args_loc~)
}

///|
/// Compare any `@debug.Debug` value against a named snapshot.
#callsite(autofill(args_loc, loc))
pub fn[T : @debug.Debug] expect_debug_snapshot(
  name : String,
  actual : T,
  store : &SnapshotStore,
  mode~ : SnapshotMode = Check,
  normalizer? : &Normalizer,
  loc~ : SourceLoc,
  args_loc~ : ArgsLoc,
) -> SnapshotOutcome raise TestError {
  expect_snapshot(
    name,
    @debug.to_string(actual),
    store,
    mode~,
    normalizer?,
    loc~,
    args_loc~,
  )
}

///|
fn regex_match_at(
  pat : Array[Char],
  pi : Int32,
  txt : Array[Char],
  ti : Int32,
) -> Bool {
  if pi >= pat.length() {
    return true
  }
  if pat[pi] == '$' && pi + 1 == pat.length() {
    return ti == txt.length()
  }
  let atom_match = (p : Char, c : Char) => p == '.' || p == c
  if pi + 1 < pat.length() && pat[pi + 1] == '*' {
    let mut k = ti
    while true {
      if regex_match_at(pat, pi + 2, txt, k) {
        return true
      }
      if k >= txt.length() || !atom_match(pat[pi], txt[k]) {
        break
      }
      k = k + 1
    }
    return false
  }
  if pi + 1 < pat.length() && pat[pi + 1] == '?' {
    if ti < txt.length() &&
      atom_match(pat[pi], txt[ti]) &&
      regex_match_at(pat, pi + 2, txt, ti + 1) {
      return true
    }
    return regex_match_at(pat, pi + 2, txt, ti)
  }
  if ti < txt.length() && atom_match(pat[pi], txt[ti]) {
    return regex_match_at(pat, pi + 1, txt, ti + 1)
  }
  false
}

///|
/// Match a string against a lightweight regular expression (`.`, `*`, `?`, `^`, `$`).
pub fn match_regex(pattern : String, text : String) -> Bool {
  let pat = pattern.to_array()
  let txt = text.to_array()
  if pat.length() > 0 && pat[0] == '^' {
    return regex_match_at(pat, 1, txt, 0)
  }
  for start = 0; start <= txt.length(); start = start + 1 {
    if regex_match_at(pat, 0, txt, start) {
      return true
    }
  }
  false
}
