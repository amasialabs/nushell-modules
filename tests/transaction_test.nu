use std/assert
let root = $env.AMASIA_TEST_ROOT
use ../amasia/snip/storage.nu *
use ../amasia/snip/history.nu *
let paths = (ensure-snip-paths)
let dir = $paths.snip_dir
"notes" | save -r ($dir | path join notes.txt)
mkdir ($dir | path join nested)
"[]" | save -r ($dir | path join nested ignored.nuon)
let other = ($root | path join other)
^git init -q $other
^git -C $other config user.name fixture
with-env {GIT_DIR: ($other | path join .git) GIT_WORK_TREE: $other} {
  assert (init-git-repo)
  assert ((current-head) | is-not-empty)
  assert equal $env.GIT_WORK_TREE $other
}
assert equal (^git -C $other config user.name | str trim) fixture
assert equal (^git -C $dir ls-tree -r --name-only HEAD | lines) [default.nuon]

let a = (read-source default)
let b = (read-source work --allow-new)
let add = (source-change $b [{name: sample commands: ["print 123"]}])
let clear = (source-change $a [])
let lock = ($dir | path join .snip.lock)
mkdir $lock
assert error {|| commit-changes race [$clear] }
assert equal (read-source-text $a.path) $a.raw
assert ($lock | path exists)
rm --permanent $lock

# Simulate another writer between the prompt and the write.
commit-changes concurrent [$add]
let backup = (read-source-text $b.path)
assert error {|| commit-changes conflict [$clear $add] }
assert equal (read-source-text $a.path) $a.raw
assert equal (read-source-text $b.path) $backup
assert not ($lock | path exists)

let remove = {path: $b.path before: $backup after: null}
let head = (^git -C $dir rev-parse HEAD)
if $nu.os-info.name != "windows" {
  let hook = ($dir | path join .git hooks pre-commit)
  "#!/bin/sh\nexit 1\n" | save --raw $hook
  ^chmod +x $hook
  assert error {|| commit-changes rejected [$clear $remove] }
  assert equal (read-source-text $a.path) $a.raw
  assert equal (read-source-text $b.path) $backup
  assert equal (^git -C $dir rev-parse HEAD) $head
  assert equal (^git -C $dir diff --cached --name-only | lines) []
  assert not ($lock | path exists)
  rm --permanent $hook
}

# Malformed data in a historical source must fail before touching other files.
"[" | save -f --raw $a.path
^git -C $dir add default.nuon
^git -C $dir commit -m invalid --quiet
let broken = (^git -C $dir rev-parse HEAD | str trim)
$a.raw | save -f --raw $a.path
^git -C $dir add default.nuon
^git -C $dir commit -m repair --quiet
commit-changes remove [$remove]
assert error {|| revert-to-commit $broken }
assert equal (read-source-text $a.path) $a.raw
assert not ($b.path | path exists)
revert-to-commit ($head | str trim)
assert equal (read-source-text $b.path) $backup
