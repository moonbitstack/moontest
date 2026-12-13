///|
test "expand_test_attr covers all supported #test.* annotations" {
  assert_true(
    expand_test_attr("test.fixture", "db_conn").contains("fixture hook"),
  )
  assert_true(
    expand_test_attr("test.parametrize", "add_cases").contains("parametrized"),
  )
  assert_true(expand_test_attr("test.bare_entry", "uart_boot").contains("QEMU"))
}
