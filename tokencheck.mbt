///|
/// Diagnostic from the reference-integrity checker. Not a full DTCG validator.
#derive(Eq, Debug, ToJson)
pub(all) struct Diagnostic {
  code : String
  path : String
  detail : String
}

///|
priv struct Token {
  kind : String?
  value : Json
}

///|
fn report(
  out : Array[Diagnostic],
  code : String,
  path : String,
  detail : String,
) -> Unit {
  out.push({ code, path, detail, })
}

///|
fn child_path(parent : String, child : String) -> String {
  if parent == "" {
    child
  } else {
    parent + "." + child
  }
}

///|
fn kind_at(
  fields : Map[String, Json],
  inherited : String?,
  path : String,
  out : Array[Diagnostic],
) -> String? {
  match fields.get("$type") {
    None => inherited
    Some(String(s)) => {
      let types = [
        "color", "dimension", "fontFamily", "fontWeight", "duration", "cubicBezier",
        "number", "strokeStyle", "border", "transition", "shadow", "gradient", "typography",
      ]
      if !types.contains(s) {
        report(out, "unknown_type", path, s)
      }
      Some(s)
    }
    Some(_) => {
      report(out, "invalid_type", path, "$type must be a string")
      None
    }
  }
}

///|
fn alias_target(v : Json) -> String? {
  match v {
    String(s) if s.has_prefix("{") && s.has_suffix("}") && s.length() > 2 => {
      let inside = s[1:s.length() - 1].to_owned()
      if inside.contains("{") ||
        inside.contains("}") ||
        inside.has_prefix(".") ||
        inside.has_suffix(".") ||
        inside.contains("..") {
        None
      } else {
        Some(inside)
      }
    }
    _ => None
  }
}

///|
fn collect(
  node : Json,
  path : String,
  inherited : String?,
  tokens : Map[String, Token],
  out : Array[Diagnostic],
) -> Unit {
  match node {
    Object(fields) => {
      let group_kind = kind_at(fields, inherited, path, out)
      if fields.contains("$extends") {
        report(
          out, "unsupported_extends", path, "$extends is outside the current checker profile",
        )
      }
      // The format also defines node-level references. They are outside this
      // value-reference profile; never silently discard them as empty groups.
      if fields.contains("$ref") {
        report(
          out, "unsupported_node_ref", path, "Node-level $ref is outside this profile; references inside $value are supported",
        )
      }
      match fields.get("$value") {
        Some(value) => {
          // Per DTCG 5.2.2, a reference determines type before group inheritance,
          // unless the token declares its own $type.
          let kind = if alias_target(value) is Some(_) &&
            !fields.contains("$type") {
            None
          } else {
            group_kind
          }
          if path == "" {
            report(out, "invalid_root_token", path, "Root must be a group")
          }
          if kind is None && alias_target(value) is None {
            report(
              out, "missing_type", path, "Non-alias token needs a declared or inherited type",
            )
          }
          if tokens.contains(path) {
            report(out, "duplicate_path", path, "Token path is ambiguous")
          }
          tokens.set(path, { kind, value, })
          for name, _ in fields {
            if !name.has_prefix("$") {
              report(
                out,
                "token_group_mixed",
                child_path(path, name),
                "Token cannot also be a group",
              )
            }
          }
        }
        None =>
          for name, value in fields {
            if name == "$root" || !name.has_prefix("$") {
              let p = child_path(path, name)
              if name.contains(".") ||
                name.contains("{") ||
                name.contains("}") ||
                name == "" {
                report(
                  out, "invalid_name", p, "Name cannot contain dot, braces or be empty",
                )
              } else {
                collect(value, p, group_kind, tokens, out)
              }
            }
          }
      }
    }
    _ => report(out, "invalid_group", path, "A token/group must be an object")
  }
}

///|
fn collect_refs(
  value : Json,
  refs : Array[String],
  path : String,
  out : Array[Diagnostic],
) -> Unit {
  match alias_target(value) {
    Some(target) => refs.push(target)
    None =>
      match value {
        Array(values) =>
          for v in values {
            collect_refs(v, refs, path, out)
          }
        Object(fields) =>
          for _, v in fields {
            collect_refs(v, refs, path, out)
          }
        String(s) if s.has_prefix("{") || s.has_suffix("}") =>
          report(out, "malformed_alias", path, "Invalid whole-token reference")
        _ => ()
      }
  }
}

///|
fn resolve_kind(path : String, tokens : Map[String, Token]) -> String? {
  let seen : Map[String, Bool] = Map([])
  let mut current = path
  while !seen.contains(current) {
    seen.set(current, true)
    match tokens.get(current) {
      None => return None
      Some(token) =>
        match token.kind {
          Some(k) => return Some(k)
          None =>
            match alias_target(token.value) {
              Some(target) => current = target
              None => return None
            }
        }
    }
  }
  None
}

///|
fn visit(
  path : String,
  tokens : Map[String, Token],
  states : Map[String, Int32],
  out : Array[Diagnostic],
  depth : Int32,
) -> Unit {
  if depth > 256 {
    report(
      out, "reference_depth_limit", path, "Preflight checker supports at most 256 consecutive references",
    )
    return
  }
  if states.get_or_default(path, 0) != 0 {
    return
  }
  states.set(path, 1)
  match tokens.get(path) {
    None => ()
    Some(token) => {
      let refs : Array[String] = []
      collect_refs(token.value, refs, path, out)
      for dest in refs {
        match tokens.get(dest) {
          None => report(out, "missing_reference", path, dest)
          Some(_) => {
            if alias_target(token.value) == Some(dest) {
              match (token.kind, resolve_kind(dest, tokens)) {
                (Some(a), Some(b)) if a != b =>
                  report(
                    out,
                    "type_mismatch",
                    path,
                    a + " cannot alias " + b + " at " + dest,
                  )
                _ => ()
              }
            }
            if states.get_or_default(dest, 0) == 1 {
              report(out, "alias_cycle", path, dest)
            } else {
              visit(dest, tokens, states, out, depth + 1)
            }
          }
        }
      }
    }
  }
  states.set(path, 2)
}

///|
/// Validate group/token shape and whole-token aliases in one JSON document.
/// The caller must separately validate value types and unsupported features.
pub fn lint(input : String) -> Array[Diagnostic] raise @json.ParseError {
  let data = @json.parse(input, reject_duplicate_keys=true)
  let tokens : Map[String, Token] = Map([])
  let states : Map[String, Int32] = Map([])
  let out : Array[Diagnostic] = []
  collect(data, "", None, tokens, out)
  for path, _ in tokens {
    visit(path, tokens, states, out, 0)
  }
  check_pointers(tokens, out)
  out
}

///|
/// Return existing tokens reachable through reverse whole-token references from
/// changed token paths, excluding the changed tokens themselves. This is a
/// conservative dependency impact report, not a rendered UI audit.
pub fn impacted(
  input : String,
  changes : Array[String],
) -> Array[String] raise @json.ParseError {
  let data = @json.parse(input, reject_duplicate_keys=true)
  let tokens : Map[String, Token] = Map([])
  let scratch : Array[Diagnostic] = []
  collect(data, "", None, tokens, scratch)
  let reverse : Map[String, Array[String]] = Map([])
  for path, token in tokens {
    let refs : Array[String] = []
    collect_refs(token.value, refs, path, scratch)
    for dest in refs {
      match reverse.get(dest) {
        Some(paths) => if !paths.contains(path) { paths.push(path) }
        None => reverse.set(dest, [path])
      }
    }
  }
  add_pointer_dependencies(tokens, reverse)
  let seen : Map[String, Bool] = Map([])
  let queue : Array[String] = []
  let result : Array[String] = []
  for change in changes {
    if tokens.contains(change) && !seen.contains(change) {
      seen.set(change, true)
      queue.push(change)
    }
  }
  let mut index = 0
  while index < queue.length() {
    let next = queue[index]
    index = index + 1
    match reverse.get(next) {
      None => ()
      Some(parents) =>
        for parent in parents {
          if !seen.contains(parent) {
            seen.set(parent, true)
            result.push(parent)
            queue.push(parent)
          }
        }
    }
  }
  result.sort()
  result
}

///|
/// Direct source changes and otherwise-unmodified aliases whose dependencies
/// changed between two supported-profile token files.
#derive(Eq, Debug, ToJson)
pub(all) struct Drift {
  added : Array[String]
  removed : Array[String]
  changed : Array[String]
  impacted : Array[String]
}

///|
pub(all) enum DiffResult {
  Valid(Drift)
  Invalid(Array[Diagnostic], Array[Diagnostic])
}

///|
/// Compare two DTCG JSON documents. Invalid or unsupported inputs are rejected
/// rather than producing an apparently clean release comparison.
pub fn diff(
  before : String,
  after : String,
) -> DiffResult raise @json.ParseError {
  let before_ds = lint(before)
  let after_ds = lint(after)
  if before_ds.length() > 0 || after_ds.length() > 0 {
    return Invalid(before_ds, after_ds)
  }
  let old_tokens : Map[String, Token] = Map([])
  let new_tokens : Map[String, Token] = Map([])
  collect(@json.parse(before), "", None, old_tokens, [])
  collect(@json.parse(after), "", None, new_tokens, [])
  let added : Array[String] = []
  let removed : Array[String] = []
  let changed : Array[String] = []
  for path, token in old_tokens {
    match new_tokens.get(path) {
      None => removed.push(path)
      Some(next) =>
        if token.kind != next.kind || !token.value.equal(next.value) {
          changed.push(path)
        }
    }
  }
  for path, _ in new_tokens {
    if !old_tokens.contains(path) {
      added.push(path)
    }
  }
  let old_nodes = value_index(old_tokens)
  let new_nodes = value_index(new_tokens)
  let old_seeds : Map[String, Bool] = Map([])
  let new_seeds : Map[String, Bool] = Map([])
  for path in changed + removed + added {
    let p = token_pointer(path)
    match (old_tokens.get(path), new_tokens.get(path)) {
      (Some(prev), Some(next)) if prev.kind == next.kind =>
        diff_value_nodes(p, old_nodes, new_nodes, old_seeds, new_seeds)
      _ => {
        seed_subtree(p, old_nodes, old_seeds)
        seed_subtree(p, new_nodes, new_seeds)
      }
    }
  }
  let old_hit = reverse_reachable_values(old_nodes, old_seeds)
  let new_hit = reverse_reachable_values(new_nodes, new_seeds)
  let direct : Map[String, Bool] = Map([])
  for path in changed {
    direct.set(path, true)
  }
  let affected : Array[String] = []
  for path, _ in new_tokens {
    let p = token_pointer(path)
    if old_tokens.contains(path) &&
      !direct.contains(path) &&
      (old_hit.contains(p) || new_hit.contains(p)) {
      affected.push(path)
    }
  }
  added.sort()
  removed.sort()
  changed.sort()
  affected.sort()
  Valid({ added, removed, changed, impacted: affected, })
}
