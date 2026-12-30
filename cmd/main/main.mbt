///|
/// Keep in sync with `version` in moon.mod.
const VERSION : String = "0.1.0"

///|
fn print_help() -> Unit {
  println(
    "tokencheck " +
    VERSION +
    " - reference-integrity checker for DTCG design-token JSON\n" +
    "\n" +
    "Usage:\n" +
    "  tokencheck <design-tokens.json>\n" +
    "  tokencheck <design-tokens.json> --impact <token-path>\n" +
    "  tokencheck <before.json> --diff <after.json>\n" +
    "  tokencheck --help\n" +
    "  tokencheck --version\n" +
    "\n" +
    "Modes:\n" +
    "  check (default)  Validate whole-token aliases and JSON Pointer\n" +
    "                   property references; prints diagnostics as JSON\n" +
    "                   ([] when the file is clean).\n" +
    "  --impact         List tokens that depend on <token-path>, following\n" +
    "                   aliases and property references.\n" +
    "  --diff           Compare two token files; separately report added,\n" +
    "                   removed and changed tokens plus unchanged tokens\n" +
    "                   impacted at property granularity.\n" +
    "\n" +
    "Exit codes:\n" +
    "  0  No problems found (or --help / --version)\n" +
    "  1  Diagnostics found, or a release diff that must be blocked\n" +
    "  2  Input or argument error\n" +
    "\n" +
    "Examples:\n" +
    "  tokencheck examples/valid.tokens.json\n" +
    "  tokencheck examples/valid.tokens.json --impact color.base\n" +
    "  tokencheck examples/palette-before.tokens.json" +
    " --diff examples/palette-after.tokens.json",
  )
}

///|
async fn main {
  let args = @env.args()
  if args.length() == 2 && (args[1] == "--help" || args[1] == "-h") {
    print_help()
    return
  }
  if args.length() == 2 && (args[1] == "--version" || args[1] == "-V") {
    println("tokencheck " + VERSION)
    return
  }
  if args.length() != 2 && args.length() != 4 {
    print_help()
    @env.exit(2)
  }
  if args.length() == 4 && args[2] != "--impact" && args[2] != "--diff" {
    println("Expected --impact or --diff")
    @env.exit(2)
  }
  try {
    let input = @fs.read_text(args[1])
    if args.length() == 4 && args[2] == "--diff" {
      match @lib.diff(input, @fs.read_text(args[3])) {
        Valid(report) => println(@json.to_json(report).stringify(indent=2))
        Invalid(before, after) => {
          println(
            Json::object({
              "before": @json.to_json(before),
              "after": @json.to_json(after),
            }).stringify(indent=2),
          )
          @env.exit(1)
        }
      }
    } else {
      let diagnostics = @lib.lint(input)
      if diagnostics.length() > 0 || args.length() == 2 {
        println(@json.to_json(diagnostics).stringify(indent=2))
        if diagnostics.length() > 0 {
          @env.exit(1)
        }
      } else {
        println(
          @json.to_json(@lib.impacted(input, [args[3]])).stringify(indent=2),
        )
      }
    }
  } catch {
    e => {
      println(e.to_string())
      @env.exit(2)
    }
  }
}
