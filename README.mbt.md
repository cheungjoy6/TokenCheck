# TokenCheck

**设计规范（Design Token）引用完整性检查工具 · MoonBit 线上开源黑客松参赛项目**

TokenCheck is a MoonBit library and native CLI that checks reference integrity
in a deliberately small, strict subset of the stable
[DTCG 2025.10](https://www.designtokens.org/tr/2025.10/format/) design-token
JSON format, and analyzes the impact of token changes at **property
granularity**.

当设计系统里改了一个基础颜色，哪些组件 token 会被波及？TokenCheck
回答这个问题时精确到属性级：只改颜色的 alpha，不会误报只引用了红色通道
的 token。

## What it checks / 检查内容

- Missing whole-token aliases (`{color.missing}`) / 缺失的整 token 别名引用
- Circular alias dependencies / 别名循环依赖
- Declared alias type mismatches, including through inferred alias chains /
  别名类型不匹配（含推断链）
- Invalid token/group shape and unrecognized types / token/组结构错误与未知类型
- Document-local JSON Pointer reference objects: missing targets and cycles
  across individual properties / 文档内 JSON Pointer 引用对象的缺失目标与
  属性级循环
- Change impact: given a token path, which tokens depend on it
  (`--impact`) / 变更影响分析
- Release diff: separately reports source edits and unchanged-but-affected
  tokens, tracing individual properties (`--diff`) / 版本对比：区分源头
  修改与被波及但未修改的 token

Unsupported cases are rejected explicitly rather than silently ignored: for
example node-level reference objects outside a token's value, group
extensions, and remote / non-value / percent-encoded JSON Pointer targets.
This is a strict partial-profile checker, not a complete DTCG schema or
value validator; it does not yet validate every composite value shape,
implement resolver bundles, or measure rendered accessibility.

## Run / 运行

Install the MoonBit toolchain from
<https://www.moonbitlang.com/download/>, then:

```bash
moon check --target native --deny-warn
moon test --target native --deny-warn

# Check a token file (exit 0 = clean, 1 = diagnostics, 2 = input error)
moon run cmd/main --target native -- examples/valid.tokens.json
moon run cmd/main --target native -- examples/broken.tokens.json

# Which tokens depend on color.base?
moon run cmd/main --target native -- examples/valid.tokens.json --impact color.base

# What changed, and what is affected, between two releases?
moon run cmd/main --target native -- examples/valid.tokens.json --diff examples/updated.tokens.json

# Full usage / version (exit 0)
moon run cmd/main --target native -- --help
moon run cmd/main --target native -- --version
```

The `examples/palette-before.tokens.json` /
`examples/palette-after.tokens.json` pair demonstrates property-level
impact: only the base color's alpha changed, so the complete color alias and
two opacity consumers are impacted, while the red-channel token is not.

## Tests / 测试

- **39 unit tests** (`tokencheck_test.mbt`) covering alias resolution, cycle
  detection, type checking, JSON Pointer references, impact analysis and
  release diff.
- **128 deterministic end-to-end comparisons**
  (`tools/regression_cli.py`): synthetic documents are generated in a
  temporary directory, the compiled CLI is invoked, and reported downstream
  changes are compared against a separate literal-value evaluator
  (32 seeded alias graphs × 4 component/opacity mutations).
- **Release-gate scenario** (`tools/release_gate_benchmark.py`): synthetic
  nested catalogs of 140 / 1,040 / 3,020 tokens; one primitive color's alpha
  is edited and the exact semantic and component consumers that must be
  flagged are asserted, plus a negative fixture where a broken property
  pointer must block the release comparison with exit code 1.

```bash
moon build cmd/main --target native
python3 tools/regression_cli.py _build/native/debug/build/cmd/main/main.exe
python3 tools/release_gate_benchmark.py _build/native/debug/build/cmd/main/main.exe
```

CI (`.github/workflows/stable_check.yml`) runs `moon check`, format check
and `moon test` (debug and release) on Linux and Windows. macOS (arm64)
was temporarily removed from the matrix when hosted runner capacity was
unavailable — Intel mac has no MoonBit build — and will be re-added once
capacity allows.

## How it differs / 与已有生态的区别

Existing MoonBit design-token packages (for example
[wallll-wal6/moonbit-design-tokens](https://github.com/wallll-wal6/moonbit-design-tokens))
focus on pipe-delimited input, CSS-oriented validation, alias operations and
code generation. TokenCheck's contribution is narrower and complementary:
**stable DTCG JSON interchange checking with value-property references and
change impact at property granularity**, so a design-system release can be
gated on exactly which consumers a token edit affects. No source code or
private project data from other projects was copied.

References:

- DTCG 2025.10 format: <https://www.designtokens.org/tr/2025.10/format/>
- Demand for strict stable token interchange:
  <https://github.com/nexu-io/open-design/issues/6228>

## Project layout / 目录结构

```text
tokencheck.mbt          core checker: aliases, types, impact, diff
pointer.mbt             JSON Pointer reference indexing and cycles
cmd/main/               native CLI entry point
examples/               valid / broken / palette / pointer token files
tools/                  regression and release-gate harnesses (Python)
tokencheck_test.mbt     39 unit tests
```

## License

Apache-2.0. See [LICENSE](LICENSE).
