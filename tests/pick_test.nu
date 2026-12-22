use std/assert
let root = $env.AMASIA_TEST_ROOT
use ../amasia/snip
use ../amasia/snip/tools.nu choose-option
let bin = ($root | path join tools)
mkdir $bin
let dir = (snip config | get paths.snip_dir)
let out = ($root | path join executed)
let clipboard = ($root | path join clipboard)
let menu = ($root | path join menu)
$env.TEST_OUTPUT = $out
$env.TEST_MENU = $menu
$env.TEST_CLIPBOARD = $clipboard
let old = '"OLD" | save -f --raw $env.TEST_OUTPUT'
let new = '"NEW" | save -f --raw $env.TEST_OUTPUT'
snip new "a demo" $old --source work
let original = (snip ls --from-hash HEAD | where name == "a demo")
let stale = (snip ls | where name == "a demo")
snip update "a demo" $new
snip new zzz "print last"
let git = (which -a git | where type == external | first | get path)
$env.PATH = [$bin]
assert equal (snip config | get tools.clipboards) []
assert not (snip config | get tools.fzf)
snip paste "a demo" -c
snip ls | where name == absent | snip pick -r
assert not ($out | path exists)
if $nu.os-info.name == "windows" { exit 0 }

# Only the temporary tools below are visible. Never use the system clipboard.
^/bin/ln -s $git ($bin | path join git)
let fzf = ($bin | path join fzf)
let copy = ($bin | path join wl-copy)
let picker = '#!/bin/sh
/bin/cat > "$TEST_MENU"
if [ -n "$TEST_FZF_CODE" ]; then exit "$TEST_FZF_CODE"; fi
/usr/bin/head -n 1 "$TEST_MENU"
'
$picker | save -r $fzf
'#!/bin/sh
/bin/cat > "$TEST_CLIPBOARD"
' | save -r $copy
^/bin/chmod +x $fzf $copy
assert equal (snip config | get tools.clipboards) [wl-copy]
if $nu.os-info.name == "macos" {
  let pbcopy = ($bin | path join pbcopy)
  "#!/bin/sh\nexit 1\n" | save -r $pbcopy
  ^/bin/chmod +x $pbcopy
  assert equal (snip config | get tools.clipboards) [pbcopy wl-copy]
}
[] | snip pick -r
snip ls | where name == missing | snip pick -r
assert not ($menu | path exists)
$original | snip pick -r
assert equal (open -r $out) OLD
assert ((open -r $menu) | str contains "OLD")
$original | snip pick -c
assert equal (open -r $clipboard) $old
assert error {|| $stale | snip pick -r }
assert error {|| $stale | snip pick -c }
assert equal (open -r $out) OLD
assert equal (open -r $clipboard) $old
snip pick -r --source work
assert equal (open -r $out) NEW
snip ls | where name == "a demo" | snip pick -c
assert equal (open -r $clipboard) $new
let tampered = ($original | update 0.commands ["print fake"])
assert error {|| $tampered | snip pick -r }
for code in ["130" "1"] {
  $env.TEST_FZF_CODE = $code
  $original | snip pick -r
  assert equal (choose-option [a b] ">" "test") null
  assert equal (open -r $out) NEW
}
$env.TEST_FZF_CODE = "2"
assert error {|| snip pick -r }
assert equal (open -r $out) NEW
