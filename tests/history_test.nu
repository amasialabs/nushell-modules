use std/assert
let root = $env.AMASIA_TEST_ROOT
let dir = ($env.AMASIA_NU_DATA_DIR | path join snip)
mkdir $dir
let file = ($dir | path join default.nuon)
let old = '[{name: first commands: ["print OLD"]}]'
$old | save --raw $file
use ../amasia
amasia snip update first "print NEW"
assert equal (^git -C $dir show HEAD~1:default.nuon | str trim) $old
use ../amasia/snip
snip new demo "print original" --source работа
let original = (^git -C $dir rev-parse HEAD | str trim)
assert equal (snip source ls --from-hash $original | get source) [default работа]
assert equal (snip prepare demo --from-hash $original) "print original"
snip history revert HEAD
assert equal (^git -C $dir rev-parse HEAD | str trim) $original
"unrelated" | save ($dir | path join notes.txt)
"index" | save ($dir | path join staged.txt)
^git -C $dir add staged.txt
snip update demo "print updated"
assert equal (^git -C $dir diff --cached --name-only | str trim) "staged.txt"
assert equal (^git -C $dir ls-tree -z --name-only HEAD | split row (char nul) | where $it != "") [default.nuon работа.nuon]
snip history revert $original --message "restore"
assert equal (snip prepare demo) "print original"
assert equal (^git -C $dir diff --cached --name-only | str trim) "staged.txt"
let saved = (open --raw $file)
for flag in [assume-unchanged skip-worktree] {
  ^git -C $dir update-index $"--($flag)" default.nuon
  "[]" | save -f --raw $file
  assert error {|| snip history revert HEAD }
  assert equal (open --raw $file) "[]"
  assert error {|| snip new hidden "print ignored" }
  $saved | save -f --raw $file
  ^git -C $dir update-index $"--no-($flag)" default.nuon
}
"[]" | save -f --raw $file
assert error {|| snip history revert HEAD }
assert equal (open --raw $file) "[]"
^git -C $dir add default.nuon
assert error {|| snip history revert HEAD }
assert error {|| snip new staged "print STAGED" }
assert equal (open --raw $file) "[]"
$saved | save -f --raw $file
^git -C $dir add default.nuon
let scratch = ($dir | path join scratch.nuon)
"[]" | save --raw $scratch
assert error {|| snip history revert HEAD }
assert equal (open --raw $scratch) "[]"
"scratch.nuon" | save ($dir | path join .gitignore)
assert error {|| snip history revert HEAD }
assert equal (open --raw $scratch) "[]"
rm --permanent $scratch
assert error {|| snip history revert badhash }
assert equal (open --raw $file) $saved
if $nu.os-info.name != "windows" {
  let external = ($root | path join external.nuon)
  let link = ($dir | path join link.nuon)
  $old | save --raw $external
  ^ln -s $external $link
  assert ("link" not-in (snip source ls | get source))
  assert error {|| snip new via --source link "print VIA" }
  assert error {|| snip params ls first --source link }
  ^git -C $dir add link.nuon
  ^git -C $dir commit --quiet --only -m symlink -- link.nuon
  assert ("link" not-in (snip source ls --from-hash HEAD | get source))
  assert error {|| snip history revert HEAD }
  assert equal (open --raw $external) $old
  let dangling = ($dir | path join dangling.nuon)
  let absent = ($root | path join missing.nuon)
  ^ln -s $absent $dangling
  assert error {|| snip new blocked --source dangling "print BAD" }
  assert not ($absent | path exists)
}
