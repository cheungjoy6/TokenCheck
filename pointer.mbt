///|
/// Index individual value nodes to distinguish a property-level dependency from
/// an entire token. This avoids false cycles from references to sibling literals.
priv struct ValueNode {
  owner : String
  value : Json
  children : Array[String]
}

///|
fn pointer_escape(s : String) -> String {
  s.replace_all(old="~", new="~0").replace_all(old="/", new="~1")
}

///|
fn token_pointer(path : String) -> String {
  let mut out = "#"
  for part in path.split(".") {
    out = out + "/" + pointer_escape(part.to_owned())
  }
  out + "/$value"
}

///|
fn index_value(
  value : Json,
  owner : String,
  pointer : String,
  nodes : Map[String, ValueNode],
) -> Unit {
  let children : Array[String] = []
  match value {
    Object(fields) =>
      for name, child in fields {
        let p = pointer + "/" + pointer_escape(name)
        children.push(p)
        index_value(child, owner, p, nodes)
      }
    Array(values) =>
      for i, child in values {
        let p = pointer + "/" + i.to_string()
        children.push(p)
        index_value(child, owner, p, nodes)
      }
    _ => ()
  }
  nodes.set(pointer, { owner, value, children, })
}

///|
fn value_index(tokens : Map[String, Token]) -> Map[String, ValueNode] {
  let nodes : Map[String, ValueNode] = Map([])
  for path, token in tokens {
    index_value(token.value, path, token_pointer(path), nodes)
  }
  nodes
}

///|
fn pointer_ref(value : Json) -> Json? {
  match value {
    Object(fields) => fields.get("$ref")
    _ => None
  }
}

///|
fn node_edges(
  node : ValueNode,
  nodes : Map[String, ValueNode],
) -> Array[String] {
  match pointer_ref(node.value) {
    Some(String(dest)) => if nodes.contains(dest) { [dest] } else { [] }
    Some(_) => []
    None =>
      match alias_target(node.value) {
        Some(token) => {
          let dest = token_pointer(token)
          if nodes.contains(dest) {
            [dest]
          } else {
            []
          }
        }
        None => node.children
      }
  }
}

///|
fn reaches(
  start : String,
  target : String,
  nodes : Map[String, ValueNode],
) -> Bool {
  let queue : Array[String] = [start]
  let seen : Map[String, Bool] = Map([])
  seen.set(start, true)
  let mut i = 0
  while i < queue.length() {
    let next = queue[i]
    i = i + 1
    if next == target {
      return true
    }
    match nodes.get(next) {
      None => ()
      Some(node) =>
        for dest in node_edges(node, nodes) {
          if !seen.contains(dest) {
            seen.set(dest, true)
            queue.push(dest)
          }
        }
    }
  }
  false
}

///|
/// Check local JSON Pointer reference objects that point within indexed token
/// values. Remote pointers, URI percent encodings and non-value targets
/// are outside this version's explicit profile.
fn check_pointers(tokens : Map[String, Token], out : Array[Diagnostic]) -> Unit {
  let nodes = value_index(tokens)
  for path, node in nodes {
    match pointer_ref(node.value) {
      None => ()
      Some(String(dest)) =>
        if !dest.has_prefix("#/") || dest.contains("%") {
          report(out, "unsupported_pointer", path, dest)
        } else if !nodes.contains(dest) {
          report(out, "invalid_pointer_target", path, dest)
        } else if reaches(dest, path, nodes) {
          report(out, "pointer_cycle", path, dest)
        }
      Some(_) =>
        report(
          out, "invalid_pointer", path, "$ref must be a local JSON Pointer string",
        )
    }
  }
}

///|
fn add_pointer_dependencies(
  tokens : Map[String, Token],
  reverse : Map[String, Array[String]],
) -> Unit {
  let nodes = value_index(tokens)
  for _, node in nodes {
    match pointer_ref(node.value) {
      Some(String(dest)) =>
        match nodes.get(dest) {
          Some(target) if target.owner != node.owner =>
            match reverse.get(target.owner) {
              Some(paths) =>
                if !paths.contains(node.owner) {
                  paths.push(node.owner)
                }
              None => reverse.set(target.owner, [node.owner])
            }
          _ => ()
        }
      _ => ()
    }
  }
}

///|
/// Mark every existing child when a complete branch changes shape/type.
fn seed_subtree(
  p : String,
  nodes : Map[String, ValueNode],
  seeds : Map[String, Bool],
) -> Unit {
  if seeds.contains(p) {
    return
  }
  if nodes.get(p) is Some(n) {
    seeds.set(p, true)
    for child in n.children {
      seed_subtree(child, nodes, seeds)
    }
  }
}

///|
/// Mark source properties, not every consuming token. A change of color alpha,
/// for instance, must not flag an unchanged reference to a red channel.
fn diff_value_nodes(
  p : String,
  old_nodes : Map[String, ValueNode],
  new_nodes : Map[String, ValueNode],
  old_seeds : Map[String, Bool],
  new_seeds : Map[String, Bool],
) -> Unit {
  match (old_nodes.get(p), new_nodes.get(p)) {
    (Some(a), Some(b)) => {
      if a.value.equal(b.value) {
        return
      }
      if pointer_ref(a.value) is None && pointer_ref(b.value) is None {
        let like_containers = match (a.value, b.value) {
          (Object(_), Object(_)) | (Array(_), Array(_)) => true
          _ => false
        }
        if like_containers {
          old_seeds.set(p, true)
          new_seeds.set(p, true)
          for c in a.children {
            diff_value_nodes(c, old_nodes, new_nodes, old_seeds, new_seeds)
          }
          for c in b.children {
            if !old_nodes.contains(c) {
              seed_subtree(c, new_nodes, new_seeds)
            }
          }
          return
        }
      }
      seed_subtree(p, old_nodes, old_seeds)
      seed_subtree(p, new_nodes, new_seeds)
    }
    (Some(_), None) => seed_subtree(p, old_nodes, old_seeds)
    (None, Some(_)) => seed_subtree(p, new_nodes, new_seeds)
    _ => ()
  }
}

///|
/// Walk reverse property, alias and JSON Pointer edges once per release.
fn reverse_reachable_values(
  nodes : Map[String, ValueNode],
  seeds : Map[String, Bool],
) -> Map[String, Bool] {
  let reverse : Map[String, Array[String]] = Map([])
  for p, node in nodes {
    for target in node_edges(node, nodes) {
      match reverse.get(target) {
        Some(users) => users.push(p)
        None => reverse.set(target, [p])
      }
    }
  }
  let marked : Map[String, Bool] = Map([])
  let todo : Array[String] = []
  for p, _ in seeds {
    marked.set(p, true)
    todo.push(p)
  }
  let mut i = 0
  while i < todo.length() {
    let p = todo[i]
    i = i + 1
    if reverse.get(p) is Some(users) {
      for u in users {
        if !marked.contains(u) {
          marked.set(u, true)
          todo.push(u)
        }
      }
    }
  }
  marked
}
