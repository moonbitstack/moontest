///|
test "expand_test_attr emits executable MoonBit functions for all #test.* attrs" {
  assert_true(
    expand_test_attr("test.fixture", "db_conn").contains(
      "pub fn __fixture_db_conn()",
    ),
  )
  assert_true(
    expand_test_attr("test.parametrize", "add_cases").contains(
      "pub fn __params_add_cases()",
    ),
  )
  assert_true(
    expand_test_attr("test.driver_hook", "axi").contains(
      "pub fn __driver_hook_axi()",
    ),
  )
  assert_true(
    expand_test_attr("test.monitor_hook", "axi").contains(
      "pub fn __monitor_hook_axi()",
    ),
  )
  assert_true(
    expand_test_attr("test.compile_fail", "ro_write").contains(
      "pub fn __compile_fail_ro_write()",
    ),
  )
  assert_true(
    expand_test_attr("test.bare_entry", "uart_boot").contains(
      "pub fn __bare_entry_uart_boot() -> Int32",
    ),
  )
  assert_eq(expand_test_attr("test.unknown", "foo"), "")
}
