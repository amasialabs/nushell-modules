use std/assert
$env.AMASIA_NU_DATA_DIR = ($env.AMASIA_TEST_ROOT | path join "data [work]")
use ../amasia/snip
let dir = ($env.AMASIA_NU_DATA_DIR | path join snip)
snip new a "print A" --source work
snip new b "print B" --source " work "
assert equal (snip ls | where source == work | get name) [a b]
if ($dir | path join Work.nuon | path exists) {
  try { snip new c "print C" --source Work } catch { null }
  assert equal (snip show a --source work | get commands) ["print A"]
}
snip new keep "print KEEP"
assert error {|| snip source rm " default " --yes }
if ($dir | path join DEFAULT.nuon | path exists) {
  assert error {|| snip source rm DEFAULT --yes }
}
assert equal (snip show keep | get source) default
snip source new other
assert error {|| snip show a --source other }
assert error {|| snip rm a --source other --yes }
assert error {|| snip rm 0 --source work --yes }
assert error {|| snip show "1.5" }
assert error {|| snip rm "1.5" --yes }
assert equal (snip show 0 | get name) hello-world
assert error {|| snip rm a missing --yes }
assert equal (snip show a | get source) work
snip new a "print another" --source other
assert error {|| snip show a }
assert equal (snip prepare a --source work) "print A"
snip rm a --source other --yes
assert equal (snip show a | get source) work
let file = ($dir | path join sample.nuon)
'[{name: " spaced " commands: ["print {{{x}}}"] tags: [one two]}]' | save --raw $file
assert error {|| snip new spaced "print duplicate" --source sample }
snip params add spaced x=yes --source sample
assert equal (open $file | get 0.tags) [one two]
'[{name: foo commands: ["print foo"]} {name: " foo " commands: ["print DUP"]}]' | save --raw -f $file
assert error {|| snip ls | collect }
assert error {|| snip params ls foo --source sample }
let bad = '[{name: foo commands: ["print {{{x}}}"]} {name: malformed commands: "oops"}]'
$bad | save -f --raw $file
assert error {|| snip params add foo x=1 --source sample }
assert equal (open -r $file) $bad
"[" | save -f --raw $file
assert equal (snip prepare a --source work) "print A"
snip update a "print OK" --source work
snip rename a done --source work -y
snip rm done --source work --yes
assert equal (snip prepare b --source work) "print B"

# Numeric names from legacy sources win over global indexes. Fractional
# strings are legitimate names, but never implicit indexes.
let numeric = ($dir | path join numeric.nuon)
"[]" | save -f -r $file
'[{name: 0 commands: ["print NAME"]} {name: "1.5" commands: ["print FRACTION"]}]' | save -r $numeric
assert equal (snip prepare 0) "print NAME"
assert equal (snip prepare "1.5" --source numeric) "print FRACTION"
assert error {|| snip rm 0 --source default --yes }
assert error {|| snip new 123 "print BAD" }
let index = (snip ls | enumerate | where item.name == b | first | get index)
assert equal (snip prepare ($index | into string) --source work) "print B"
snip rm 0 "1.5" --source numeric --yes
assert equal (snip show 0 | get name) hello-world

# Regular use is still possible without Git or any clipboard tools.
if $nu.os-info.name != "windows" {
  $env.AMASIA_NU_DATA_DIR = ($env.AMASIA_TEST_ROOT | path join plain)
  $env.PATH = []
  snip new plain "print offline"
  assert equal (snip prepare plain) "print offline"
  assert not (snip config | get git.available)
  assert not (snip config | get git.repo)
  assert error {|| snip history }
  snip rm plain --yes
}
