///|
/// Expand a supported `#test.*` annotation name into the source comment emitted for a function.
pub fn expand_test_attr(attr : String, fn_name : String) -> String {
  match attr {
    "test.fixture" => "// fixture hook generated for \{fn_name}"
    "test.params" | "test.parametrize" => "// parametrized cases for \{fn_name}"
    "test.driver_hook" => "// UVM driver hook for \{fn_name}"
    "test.monitor_hook" => "// UVM monitor hook for \{fn_name}"
    "test.compile_fail" => "// negative compile expectation for \{fn_name}"
    "test.bare_entry" => "// zero-OS QEMU entry for \{fn_name}"
    _ => "// unknown attr \{attr} on \{fn_name}"
  }
}

///|
priv struct TestGenerator {}

///|
impl @gen.Generator for TestGenerator with fn name(_self) {
  "moontest"
}

///|
impl @gen.Generator for TestGenerator with fn generate(_self, decls) {
  let supported = [
    "test.fixture", "test.params", "test.parametrize", "test.driver_hook", "test.monitor_hook",
    "test.compile_fail", "test.bare_entry",
  ]
  let out : Array[@quote.Code] = []
  for decl in decls {
    if decl is Func(owner=None, name~, attrs~, ..) {
      for attr_name in supported {
        if @attr.find(attrs, attr_name) is Some(_) {
          let comment = expand_test_attr(attr_name, name)
          out.push(@quote.expr("let _ = \"\{comment}\"").render())
        }
      }
    }
  }
  @quote.join(out)
}

///|
async fn main {
  @cli.run(TestGenerator::{ }, @env.args())
}
