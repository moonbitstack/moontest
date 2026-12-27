///|
test "extended formal laws" {
  assert_true(@laws.quorum_intersection(2, 2, 3))
  assert_true(@laws.quorum_intersection(3, 3, 4))
  assert_true(@laws.shortlex_decreases(1, 2, 99, 0))
  assert_true(@laws.shortlex_decreases(2, 2, 1, 2))
  assert_false(@laws.shortlex_decreases(2, 2, 2, 2))
  assert_true(@laws.normalizer_transitive(7, 7, 7))
  assert_true(@laws.sim_clock_monotonic(10, 15, 5))
}
