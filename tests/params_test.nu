use std/assert
const repo_root = (path self ..)
let root = $env.AMASIA_TEST_ROOT
use ../amasia/snip
use ../amasia/snip/completions.nu *
let dir = (snip config | get paths.snip_dir)
snip new "my demo" "print {{{env}}} {{{key:i}}}" --source "work pack"
snip new "my demo" "print {{{other}}}"
snip new unique "print {{{env}}} {{{x}}}"
"" | save -r ($dir | path join empty.nuon)
" \n   " | save -r ($dir | path join spaces.nuon)
snip params add unique env=dev env=prod env=prod x=1
assert equal (snip params ls unique | get 0.values.value) [dev prod]
snip params rm unique env=dev x --yes
assert equal (snip params ls unique) [[parameter values]; [env [[value description]; [prod ""]]]]
snip params upsert unique 'env=prod#"Ticket #123"' 'env=<<<HASH>>>' 'env=x=y#Query'
assert equal (snip params ls unique | get 0.values.0.description) "Ticket #123"
assert ("<<<HASH>>>" in (snip params ls unique | get 0.values.value))
assert ("x=y" in (snip params ls unique | get 0.values.value))
snip params add unique 'env=dev#Old' 'env=dev#New'
assert equal (snip params ls unique | get 0.values | where value == dev | get description) [New]
snip params add --source "work pack" "my demo" env=one 'env=one\#two#Ticket #123'
assert error {|| snip params add "my demo" --source "work pack" key=forbidden }
assert error {|| snip params add unique env=should-not-save bad=value }
assert ("should-not-save" not-in (snip params ls unique | get 0.values.value))
let add = 'snip params add --source "work pack" "my demo" '
let remove = "snip params rm 'my demo' --source 'work pack' "
assert equal (nu-complete snip names params $add ($add | str length)) ["env="]
let suggestions = (nu-complete snip params remove $remove ($remove | str length))
assert equal $suggestions ["env=one" 'env=one\#two']
if (version | get version | split row "." | get 1 | into int) >= 117 {
  # Older shells cannot parse commandline complete, even inside a dead branch.
  let code = 'use ./amasia/snip; [$env.ADD_LINE $env.REMOVE_LINE "snip run " "snip -r "] | each {|line| $line | commandline complete } | to nuon'
  let result = with-env {ADD_LINE: $add REMOVE_LINE: $remove} {
    cd $repo_root
    ^$nu.current-exe -n -c $code | complete
  }
  assert equal $result.exit_code 0
  assert equal $result.stderr ""
  let values = ($result.stdout | from nuon)
  assert equal $values.0 ["env="]
  assert equal $values.1 $suggestions
  assert ("my demo" in $values.2)
  assert ("my demo" in $values.3)
}
snip params rm "my demo" $suggestions.1 --source "work pack" -y
assert equal (snip params ls "my demo" --source "work pack" | get 0.values.value) [one]
assert not ((snip history | get message | str join "\n") | str contains "one")
snip new mixed "print {{{a}}} {{{b}}} {{{a:i}}}"
assert equal (snip prepare mixed --params {a: "{{{b}}}" b: NEW}) "print {{{b}}} NEW {{{b}}}"
assert equal (snip prepare mixed --params {b: NEW a: "{{{b}}}"}) "print {{{b}}} NEW {{{b}}}"
assert error {|| snip params add mixed a=stored }
snip new unicode "print {{{имя}}}"
snip params add unicode 'имя=два=три#Описание'
assert equal (snip show unicode | get parameters.0.values.0.value) "два=три"
snip update unique "print {{{env:i}}}" --yes
assert equal (snip params ls unique) []
^git -C $dir add empty.nuon spaces.nuon
^git -C $dir commit --quiet -m empty
assert ("unique" in (snip ls --from-hash HEAD | get name))
assert equal (snip ls --from-hash HEAD | reject from_hash) (snip ls)
