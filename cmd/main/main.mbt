///|
async fn main {
  let args = @env.args()
  if args.length() != 2 && args.length() != 4 {
    println(
      "Usage: tokencheck <design-tokens.json> [--impact <token-path> | --diff <new.json>]",
    )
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
