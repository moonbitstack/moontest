///|
/// Minimum majority threshold for `total` voters: `total / 2 + 1`.
#proof_pure
pub fn quorum_threshold(total : Int32) -> Int32 {
  total / 2 + 1
}

///|
/// Return whether `agree` of `total` votes reaches quorum.
pub fn has_quorum(
  agree : Int32,
  total : Int32,
) -> Bool where {
  proof_require: total >= 1 && agree >= 0 && agree <= total,
  proof_ensure: r => {
    valid_quorum(agree, total) && r == (agree >= quorum_threshold(total))
  },
} {
  agree >= quorum_threshold(total)
}

///|
/// Any two strict majority quorums overlap (their sum strictly exceeds `total`).
pub fn quorum_intersection(
  q1 : Int32,
  q2 : Int32,
  total : Int32,
) -> Bool where {
  proof_require: total >= 1 &&
  total <= 1_000_000_000 &&
  q1 >= total / 2 + 1 &&
  q2 >= total / 2 + 1 &&
  q1 <= total &&
  q2 <= total,
  proof_ensure: r => r && q1 + q2 > total,
} {
  q1 + q2 > total
}

///|
/// Bisect `current` toward `target`, never crossing below `target`.
pub fn shrink_step(
  current : Int32,
  target : Int32,
) -> Int32 where {
  proof_require: current >= target && target >= 0,
  proof_ensure: r => r >= target && r <= current,
} {
  if current == target {
    target
  } else {
    target + (current - target) / 2
  }
}

///|
/// Conjecture shortlex shrink strictly decreases length or preserves length with smaller head.
pub fn shortlex_decreases(
  cand_len : Int32,
  best_len : Int32,
  cand_head : Int32,
  best_head : Int32,
) -> Bool where {
  proof_require: cand_len >= 0 && best_len >= 0,
  proof_ensure: r => {
    r ==
    (cand_len < best_len || (cand_len == best_len && cand_head < best_head))
  },
} {
  cand_len < best_len || (cand_len == best_len && cand_head < best_head)
}

///|
/// Canonical normalizer equivalence is transitive over integer canonical codes.
pub fn normalizer_transitive(
  a : Int32,
  b : Int32,
  c : Int32,
) -> Bool where {
  proof_require: a == b && b == c,
  proof_ensure: r => r && a == c,
} {
  a == c
}

///|
/// SimClock advances monotonically for any non-negative tick delta.
pub fn sim_clock_monotonic(
  t0 : Int32,
  t1 : Int32,
  delta : Int32,
) -> Bool where {
  proof_require: t0 >= 0 &&
  t1 >= t0 &&
  delta >= 0 &&
  t1 <= 1_000_000_000 &&
  delta <= 1_000_000_000,
  proof_ensure: r => r && t1 + delta >= t0,
} {
  t1 + delta >= t0
}
