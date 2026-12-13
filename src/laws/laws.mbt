///|
#proof_pure
pub fn quorum_threshold(total : Int32) -> Int32 {
  total / 2 + 1
}

///|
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
