///|
test "quorum laws cover every small electorate" {
  assert_eq(@laws.quorum_threshold(1), 1)
  assert_eq(@laws.quorum_threshold(2), 2)
  assert_eq(@laws.quorum_threshold(7), 4)
  for total = 1; total <= 9; total = total + 1 {
    let threshold = @laws.quorum_threshold(total)
    assert_true(threshold > total / 2)
    assert_true(@laws.has_quorum(threshold, total))
    if threshold > 0 {
      assert_false(@laws.has_quorum(threshold - 1, total))
    }
  }
  assert_true(@laws.has_quorum(5, 9))
  assert_false(@laws.has_quorum(4, 9))
}

///|
test "shrink step stays between target and current" {
  assert_eq(@laws.shrink_step(10, 10), 10)
  assert_eq(@laws.shrink_step(10, 2), 6)
  assert_eq(@laws.shrink_step(1, 0), 0)
  let next = @laws.shrink_step(1000, 0)
  assert_true(next >= 0 && next <= 1000)
  assert_true(next < 1000)
}
