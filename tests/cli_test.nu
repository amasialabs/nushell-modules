use std/assert
const repo_root = (path self ..)
let root = $env.AMASIA_TEST_ROOT
const NU_LIB_DIRS = [(path self . | path join fixtures "const modules")]
use ../amasia/snip
let out = ($root | path join output)
$env.TEST_OUTPUT = $out
let record = '"{{{value}}}" | save -f --raw $env.TEST_OUTPUT'
snip new ls $record --source work
snip new "-example" $record
snip new params $record
assert ((snip --version) =~ '^\d+\.\d+\.\d+')
assert equal (snip) (snip ls)
assert ("snip ls" in (scope commands | get name))
assert ("snip rm" in (scope commands | get name))
assert equal (snip source) (snip source ls)
assert equal (snip source --from-hash HEAD) (snip source ls --from-hash HEAD)
assert equal (snip SHOW ls) (snip show ls)
assert equal ("ls" | snip show | get source) work
assert equal (snip prepare ls --params {value: TEST}) '"TEST" | save -f --raw $env.TEST_OUTPUT'
snip -r ls -i --params {value: first} --source work
assert equal (open -r $out) first
"ls" | snip run --source work --params {value: second}
assert equal (open -r $out) second
"params" | snip -r --params {value: third}
assert equal (open -r $out) third
snip run "-example" --params {value: fourth}
assert equal (open -r $out) fourth
assert error {|| snip run ls --source default --params {value: wrong} }
assert error {|| snip run "1.5" --params {value: wrong} }
assert equal (open -r $out) fourth
let data = 'Jane "JJ" Doe'
snip new literal '{{{person}}} | save --raw -f $env.TEST_OUTPUT'
snip run literal --params {person: ($data | to nuon)}
assert equal (open -r $out) $data
cd $repo_root
if (version | get version | split row "." | get 1 | into int) >= 117 {
  ^$nu.current-exe -n -c "use ./amasia/snip; snip run --params {value: fifth} -- -example"
  assert equal (open -r $out) fifth
}
let env_lib = ($root | path join "env modules")
mkdir $env_lib
'export def from-env-fixture [] { "env" }' | save ($env_lib | path join env-module.nu)
$env.NU_LIB_DIRS = [$env_lib]
snip new imports 'use const-module.nu *; use env-module.nu *; [(from-const-fixture) (from-env-fixture)] | to nuon | save -f --raw $env.TEST_OUTPUT'
snip run imports
assert equal (open -r $out | from nuon) [constant env]
snip new twice ["print first" "print second"] --description "Two commands"
assert equal (snip prepare twice) "print first\nprint second"
assert equal (snip show twice | get description) "Two commands"
["print changed" "print last"] | snip update twice
assert equal ("twice" | snip prepare) "print changed\nprint last"
snip new failure "exit 7" '"too late" | save --raw -f $env.TEST_OUTPUT'
let failed = (^$nu.current-exe -n -c "use ./amasia/snip; snip run failure" | complete)
assert ($failed.exit_code != 0)
assert equal (open -r $out | from nuon) [constant env]
["twice" "ls" "ls"] | snip rm --yes
assert ("twice" not-in (snip ls | get name))
assert ("ls" not-in (snip ls | get name))
snip source rm work -y
assert ("work" not-in (snip source | get source))
