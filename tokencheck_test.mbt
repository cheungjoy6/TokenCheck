///|
test "valid inherited type and chained alias" {
  let js =
    #|{"color":{"$type":"color","primitive":{"$value":{"colorSpace":"srgb","components":[0,0,0]}},"text":{"$value":"{color.primitive}"},"active":{"$value":"{color.text}"}}}
  assert_eq(@tokencheck.lint(js).length(), 0)
}

///|
test "dangling alias" {
  let js =
    #|{"a":{"$value":"{missing}"}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 1)
  assert_eq(ds[0].code, "missing_reference")
  assert_eq(ds[0].path, "a")
}

///|
test "cycle" {
  let js =
    #|{"a":{"$value":"{b}"},"b":{"$value":"{c}"},"c":{"$value":"{a}"}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 1)
  assert_eq(ds[0].code, "alias_cycle")
}

///|
test "type mismatch" {
  let js =
    #|{"a":{"$type":"number","$value":2},"b":{"$type":"color","$value":"{a}"}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 1)
  assert_eq(ds[0].code, "type_mismatch")
}

///|
test "unsupported pointer and extends" {
  let js =
    #|{"g":{"$extends":"{other}","a":{"$type":"color","$value":{"$ref":"#/other/$value"}}}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 2)
  assert_eq(ds[0].code, "unsupported_extends")
  assert_eq(ds[1].code, "invalid_pointer_target")
}

///|
test "nested composite includes dangling reference" {
  let js =
    #|{"a":{"$type":"typography","$value":{"fontSize":"{sizes.x}"}}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 1)
  assert_eq(ds[0].code, "missing_reference")
}

///|
test "alias type precedence over containing group" {
  let js =
    #|{"n":{"$type":"number","$value":4},"colors":{"$type":"color","alias":{"$value":"{n}"}}}
  assert_eq(@tokencheck.lint(js).length(), 0)
}

///|
test "type resolved transitively" {
  let js =
    #|{"n":{"$type":"number","$value":4},"through":{"$value":"{n}"},"w":{"$type":"color","$value":"{through}"}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 1)
  assert_eq(ds[0].code, "type_mismatch")
}

///|
test "explicit root is referenced" {
  let js =
    #|{"spacing":{"$type":"dimension","$root":{"$value":{"value":12,"unit":"px"}},"base":{"$value":"{spacing.$root}"}}}
  assert_eq(@tokencheck.lint(js).length(), 0)
}

///|
test "group is not a token" {
  let js =
    #|{"spacing":{"$type":"dimension","$root":{"$value":{"value":12,"unit":"px"}},"base":{"$value":"{spacing}"}}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 1)
  assert_eq(ds[0].code, "missing_reference")
}

///|
test "invalid group and invalid name" {
  let js =
    #|{"group":null,"bad.name":{"$value":5}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 2)
  assert_eq(ds[0].code, "invalid_group")
  assert_eq(ds[1].code, "invalid_name")
}

///|
test "unknown type" {
  let js =
    #|{"a":{"$type":"unknown","$value":4}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 1)
  assert_eq(ds[0].code, "unknown_type")
}

///|
test "impact across layers includes composite references" {
  let js =
    #|{"space":{"$type":"dimension","base":{"$value":{"value":12,"unit":"px"}},"gap":{"$value":"{space.base}"}},"label":{"$type":"typography","$value":{"fontSize":"{space.gap}"}},"other":{"$type":"number","$value":1}}
  let result = @tokencheck.impacted(js, ["space.base"])
  assert_eq(result, ["label", "space.gap"])
}

///|
test "impact handles cycle without looping" {
  let js =
    #|{"a":{"$value":"{b}"},"b":{"$value":"{a}"}}
  assert_eq(@tokencheck.impacted(js, ["a"]), ["b"])
}

///|
test "impact ignores unknown token" {
  let js =
    #|{"a":{"$type":"number","$value":1}}
  assert_eq(@tokencheck.impacted(js, ["missing"]).length(), 0)
}

///|
test "drift reports untouched semantic aliases downstream of primitive change" {
  let old =
    #|{"space":{"$type":"dimension","base":{"$value":{"value":8,"unit":"px"}},"gap":{"$value":"{space.base}"}},"a":{"$type":"number","$value":1}}
  let new =
    #|{"space":{"$type":"dimension","base":{"$value":{"value":12,"unit":"px"}},"gap":{"$value":"{space.base}"}},"b":{"$type":"number","$value":1}}
  match @tokencheck.diff(old, new) {
    Valid(d) => {
      assert_eq(d.added, ["b"])
      assert_eq(d.removed, ["a"])
      assert_eq(d.changed, ["space.base"])
      assert_eq(d.impacted, ["space.gap"])
    }
    Invalid(_, _) => abort("Unexpected invalid input")
  }
}

///|
test "drift excludes direct changes from secondary impact" {
  let old =
    #|{"a":{"$type":"number","$value":1},"b":{"$value":"{a}"},"c":{"$value":"{b}"}}
  let new =
    #|{"a":{"$type":"number","$value":2},"b":{"$type":"number","$value":3},"c":{"$value":"{b}"}}
  match @tokencheck.diff(old, new) {
    Valid(d) => {
      assert_eq(d.changed, ["a", "b"])
      assert_eq(d.impacted, ["c"])
    }
    _ => abort("Unexpected invalid input")
  }
}

///|
test "drift correctly rejects broken after file" {
  let old =
    #|{"a":{"$type":"number","$value":1}}
  let new =
    #|{"a":{"$value":"{x}"}}
  match @tokencheck.diff(old, new) {
    Invalid(a, b) => {
      assert_eq(a.length(), 0)
      assert_eq(b[0].code, "missing_reference")
    }
    _ => abort("Expected rejection")
  }
}

///|
test "property pointer permits a sibling literal without a false cycle" {
  let js =
    #|{"a":{"$type":"color","$value":{"colorSpace":"srgb","components":[0.2,{"$ref":"#/a/$value/components/0"},0]}}}
  assert_eq(@tokencheck.lint(js).length(), 0)
}

///|
test "pointer to another token property contributes to impact graph" {
  let js =
    #|{"a":{"$type":"dimension","$value":{"value":12,"unit":"px"}},"b":{"$type":"number","$value":{"$ref":"#/a/$value/value"}}}
  assert_eq(@tokencheck.lint(js).length(), 0)
  assert_eq(@tokencheck.impacted(js, ["a"]), ["b"])
}

///|
test "pointer with escaped slash in token name" {
  let js =
    #|{"a/b":{"$type":"dimension","$value":{"value":12,"unit":"px"}},"b":{"$type":"number","$value":{"$ref":"#/a~1b/$value/value"}}}
  assert_eq(@tokencheck.lint(js).length(), 0)
}

///|
test "self-referencing pointer is circular" {
  let js =
    #|{"a":{"$type":"number","$value":{"$ref":"#/a/$value"}}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 1)
  assert_eq(ds[0].code, "pointer_cycle")
}

///|
test "mixed curly-pointer cycle is found" {
  let js =
    #|{"a":{"$type":"number","$value":{"$ref":"#/b/$value"}},"b":{"$value":"{a}"}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 1)
  assert_eq(ds[0].code, "pointer_cycle")
}

///|
test "pointer array index must exist" {
  let js =
    #|{"a":{"$type":"color","$value":{"colorSpace":"srgb","components":[0.1,0.2,0.3]}},"x":{"$type":"number","$value":{"$ref":"#/a/$value/components/3"}}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 1)
  assert_eq(ds[0].code, "invalid_pointer_target")
}

///|
test "drift of alpha does not flag untouched channel, including through property chains" {
  let old =
    #|{"t":{"$type":"color","$value":{"colorSpace":"srgb","components":[1,0,0],"alpha":1}},"red":{"$type":"number","$value":{"$ref":"#/t/$value/components/0"}},"redAgain":{"$value":"{red}"},"opacity":{"$type":"number","$value":{"$ref":"#/t/$value/alpha"}},"swatch":{"$value":"{t}"}}
  let new = old.replace_all(old="\"alpha\":1", new="\"alpha\":0.5")
  match @tokencheck.diff(old, new) {
    Valid(d) => {
      assert_eq(d.changed, ["t"])
      assert_eq(d.impacted, ["swatch", "opacity"])
    }
    _ => abort("unexpected invalid input")
  }
}

///|
test "drift of one color channel reaches alias of array and its own scalar, not siblings" {
  let old =
    #|{"t":{"$type":"color","$value":{"colorSpace":"srgb","components":[0,0,0]}},"r":{"$type":"number","$value":{"$ref":"#/t/$value/components/0"}},"g":{"$type":"number","$value":{"$ref":"#/t/$value/components/1"}},"gNext":{"$value":"{g}"},"whole":{"$value":"{t}"}}
  let new = old.replace_all(old="[0,0,0]", new="[0,1,0]")
  match @tokencheck.diff(old, new) {
    Valid(d) => assert_eq(d.impacted, ["g", "gNext", "whole"])
    _ => abort("unexpected invalid input")
  }
}

///|
test "object property addition changes entire alias but does not taint existing scalar" {
  let old =
    #|{"a":{"$type":"color","$value":{"colorSpace":"srgb","components":[1,0,0]}},"red":{"$type":"number","$value":{"$ref":"#/a/$value/components/0"}},"whole":{"$value":"{a}"}}
  let new = old.replace_all(old="[1,0,0]", new="[1,0,0],\"alpha\":1")
  match @tokencheck.diff(old, new) {
    Valid(d) => assert_eq(d.impacted, ["whole"])
    _ => abort("unexpected invalid input")
  }
}

///|
test "node-level pointer explicitly rejected rather than silently losing reference" {
  let js =
    #|{"n":{"$type":"number","$value":2},"alias":{"$ref":"#/n"}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 1)
  assert_eq(ds[0].code, "unsupported_node_ref")
}

///|
test "deep alias chain resolves and impact reaches every layer" {
  let js =
    #|{"base":{"$type":"number","$value":1},"l1":{"$value":"{base}"},"l2":{"$value":"{l1}"},"l3":{"$value":"{l2}"},"l4":{"$value":"{l3}"},"l5":{"$value":"{l4}"},"l6":{"$value":"{l5}"},"l7":{"$value":"{l6}"},"l8":{"$value":"{l7}"}}
  assert_eq(@tokencheck.lint(js).length(), 0)
  assert_eq(@tokencheck.impacted(js, ["base"]), [
    "l1", "l2", "l3", "l4", "l5", "l6", "l7", "l8",
  ])
}

///|
test "self alias is a cycle" {
  let js =
    #|{"a":{"$value":"{a}"}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 1)
  assert_eq(ds[0].code, "alias_cycle")
}

///|
test "missing reference reports the full nested path" {
  let js =
    #|{"group":{"inner":{"text":{"$value":"{group.missing}"}}}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 1)
  assert_eq(ds[0].code, "missing_reference")
  assert_eq(ds[0].path, "group.inner.text")
  assert_eq(ds[0].detail, "group.missing")
}

///|
test "malformed aliases are rejected, not treated as literals" {
  let js =
    #|{"a":{"$type":"number","$value":"{b"},"b":{"$type":"number","$value":"{}"},"c":{"$type":"number","$value":"{.d}"}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 3)
  assert_eq(ds[0].code, "malformed_alias")
  assert_eq(ds[1].code, "malformed_alias")
  assert_eq(ds[2].code, "malformed_alias")
}

///|
test "non-alias token without any type is rejected" {
  let js =
    #|{"a":{"$value":5}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 1)
  assert_eq(ds[0].code, "missing_type")
}

///|
test "non-string $type is rejected" {
  let js =
    #|{"a":{"$type":5,"$value":1}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 2)
  assert_eq(ds[0].code, "invalid_type")
  assert_eq(ds[1].code, "missing_type")
}

///|
test "token cannot also be a group" {
  let js =
    #|{"a":{"$type":"number","$value":1,"child":{"$value":2}}}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 1)
  assert_eq(ds[0].code, "token_group_mixed")
  assert_eq(ds[0].path, "a.child")
}

///|
test "root must be a group, not a token" {
  let js =
    #|{"$type":"number","$value":1}
  let ds = @tokencheck.lint(js)
  assert_eq(ds.length(), 1)
  assert_eq(ds[0].code, "invalid_root_token")
}

///|
test "empty document is clean" {
  assert_eq(@tokencheck.lint("{}").length(), 0)
}

///|
test "impact with several changes is deduplicated and sorted" {
  let js =
    #|{"a":{"$type":"number","$value":1},"b":{"$type":"number","$value":2},"both":{"$type":"typography","$value":{"fontSize":"{a}","lineHeight":"{b}"}},"onlyA":{"$value":"{a}"}}
  assert_eq(@tokencheck.impacted(js, ["b", "a", "a"]), ["both", "onlyA"])
}

///|
test "diff of identical files reports nothing" {
  let js =
    #|{"a":{"$type":"number","$value":1},"b":{"$value":"{a}"}}
  match @tokencheck.diff(js, js) {
    Valid(d) => {
      assert_eq(d.added.length(), 0)
      assert_eq(d.removed.length(), 0)
      assert_eq(d.changed.length(), 0)
      assert_eq(d.impacted.length(), 0)
    }
    _ => abort("Unexpected invalid input")
  }
}
