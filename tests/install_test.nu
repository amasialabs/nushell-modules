use std/assert
const repo_root = (path self ..)
let root = $env.AMASIA_TEST_ROOT
let home = ($nu | get (if "home-dir" in $nu { "home-dir" } else { "home-path" }))
assert equal $home $root
assert ($nu.config-path | str starts-with $root)
let upstream = ($root | path join upstream)
let mods = ($root | path join .amasia nushell modules)
let managed = ($root | path join .amasia nushell config.nu)
let profile = $nu.config-path
let source_line = $"source '($managed)'"
let old_line = $"source \"($managed)\""
let url = $"file://($upstream)"
let installer = (open --raw ($repo_root | path join install.nu)
  | str replace "https://github.com/amasialabs/nushell-modules" $url)

def install [script: string] {
  let r = (^$nu.current-exe -n -c $script | complete)
  if $r.exit_code != 0 { error make {msg: $r.stderr} }
  $r.stdout
}

^git init -q -b main $upstream
^git -C $upstream config user.name fixture
^git -C $upstream config user.email test@local
cp -r ($repo_root | path join amasia) $upstream
let readme = ($upstream | path join README.md)
"first" | save -r $readme
^git -C $upstream add .
^git -C $upstream commit -q -m first

assert not ($profile | path exists)
install $installer | ignore
assert equal (open -r $profile) $"($source_line)\n"
assert equal (open -r ($mods | path join README.md)) "first"
let verify = ($source_line + "\nsnip --version | print; remind --version | print; snip ls | get name | print")
let loaded = (^$nu.current-exe -n -c $verify | complete)
if $loaded.exit_code != 0 { error make {msg: $loaded.stderr} }
assert ($loaded.stdout | str contains "hello-world")
let startup = (^$nu.current-exe --config $profile -c "print (snip --version); print (remind --version); print (which snipx | get command)" | complete)
if $startup.exit_code != 0 { error make {msg: $startup.stderr} }
assert ($startup.stdout | str contains "snipx")
assert ((install $installer) | str contains "Already up to date")
assert equal (open -r $profile) $"($source_line)\n"
let block = (open -r $managed)
let extra = "\n# My local settings\n"
let legacy = ($block | str replace "const NU_LIB_DIRS = [...$NU_LIB_DIRS $mods]\n" "")
($legacy + $extra) | save --raw -f $managed
install $installer | ignore
assert equal (open -r $managed) ($block + $extra)
let custom_block = ($block | str replace "alias snipx" "alias mysnips")
$custom_block | save --raw -f $managed
install $installer | ignore
assert equal (open -r $managed) $custom_block
let custom = $"# ($source_line)\r\n# ($old_line)\r\nlet x = 42"
$custom | save --raw -f $profile
install $installer | ignore
assert equal (open -r $profile) $"($custom)\r\n($source_line)\r\n"
$"($custom)\n($old_line)\n" | save --raw -f $profile
install $installer | ignore
assert equal (open -r $profile) $"($custom)\n($source_line)\n"
if $nu.os-info.name != "windows" {
  let linked = ($root | path join linked.nu)
  "let z = 1" | save --raw $linked
  rm --permanent $profile
  ^ln -s $linked $profile
  install $installer | ignore
  assert equal ($profile | path type) symlink
  assert equal (open -r $linked) $"let z = 1\n($source_line)\n"
}

let file = ($mods | path join README.md)
"mine" | save -f -r $file
assert error {|| install $installer }
assert equal (open -r $file) mine
^git -C $mods add README.md
assert error {|| install $installer }
assert equal (open -r $file) mine
"first" | save -f -r $file
^git -C $mods add README.md
let note = ($mods | path join local.txt)
"keep" | save -r $note
assert error {|| install $installer }
assert equal (open -r $note) keep
rm --permanent $note
"second" | save -r -f $readme
^git -C $upstream commit -qam second
"third" | save -r -f $readme
^git -C $upstream commit -qam third
install $installer | ignore
assert equal (open -r $file) third
^git -C $mods remote set-url origin "file:///wrong"
assert error {|| install $installer }
^git -C $mods remote set-url origin $url
"local commit" | save -f -r $file
^git -C $mods -c user.name=fixture -c user.email=test@local commit -qam mine
let head = (^git -C $mods rev-parse HEAD)
assert error {|| install $installer }
assert equal (^git -C $mods rev-parse HEAD) $head
"remote commit" | save -r -f $readme
^git -C $upstream commit -qam remote
assert error {|| install $installer }
assert equal (^git -C $mods rev-parse HEAD) $head
assert equal (open -r $file) "local commit"
