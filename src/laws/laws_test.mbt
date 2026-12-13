///|
test "moontest formal laws" {
  assert_eq(@laws.quorum_threshold(3), 2)
  assert_eq(@laws.quorum_threshold(4), 3)
  assert_true(@laws.has_quorum(2, 3))
  assert_false(@laws.has_quorum(1, 3))
  assert_eq(@laws.shrink_step(100, 0), 50)
  assert_eq(@laws.shrink_step(0, 0), 0)
}
