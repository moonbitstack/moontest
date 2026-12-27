///|
/// Expand a supported `#test.*` annotation name into executable MoonBit source code.
pub fn expand_test_attr(attr : String, fn_name : String) -> String {
  match attr {
    "test.fixture" =>
      "pub fn __fixture_\{fn_name}() -> String { \"fixture:\{fn_name}\" }"
    "test.params" | "test.parametrize" =>
      "pub fn __params_\{fn_name}() -> Array[String] { [\"\{fn_name}:0\"] }"
    "test.driver_hook" =>
      "pub fn __driver_hook_\{fn_name}() -> String { \"driver:\{fn_name}\" }"
    "test.monitor_hook" =>
      "pub fn __monitor_hook_\{fn_name}() -> String { \"monitor:\{fn_name}\" }"
    "test.compile_fail" =>
      "pub fn __compile_fail_\{fn_name}() -> String { \"compile_fail:\{fn_name}\" }"
    "test.bare_entry" => "pub fn __bare_entry_\{fn_name}() -> Int32 { 0 }"
    _ => ""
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
          let code = expand_test_attr(attr_name, name)
          if code != "" {
            @gen.verify_generated_source(code)
            out.push(@quote.expr("let _ = \"\{name}:\{attr_name}\"").render())
          }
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
