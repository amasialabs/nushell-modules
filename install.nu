const repo = "https://github.com/amasialabs/nushell-modules"
# Support both nu < 0.110 (home-path) and nu >= 0.110 (home-dir)
let nu_home_field   = (if ("home-dir" in ($nu | columns)) { "home-dir" } else { "home-path" })
let nu_home         = ($nu | get $nu_home_field)
let cfg_dir         = ($nu_home | path join ".amasia" "nushell")
let mods            = ($cfg_dir | path join "modules")

try { ^git --version | ignore } catch { error make { msg: "git not found in PATH" } }

if not ($mods | path exists) { mkdir $mods }

mut updated = true

if ([$mods ".git"] | path join | path exists) {
    # Refuse to hard-reset a repo that isn't the amasialabs one so we
    # don't wipe a user's unrelated clone sitting at this path.
    let current_origin = (try { ^git -C $mods remote get-url origin | str trim } catch { "" })
    if ($current_origin != $repo and $current_origin != $"($repo).git") {
        error make { msg: $"Refusing to install into ($mods): existing git repository has origin '($current_origin)', expected '($repo)'. Move or remove the directory before re-running." }
    }
    let before = (^git -C $mods rev-parse HEAD | str trim)
    ^git -C $mods fetch --quiet --depth 1 origin main
    ^git -C $mods reset --quiet --hard FETCH_HEAD
    let after = (^git -C $mods rev-parse HEAD | str trim)

     if $before == $after {
        $updated = false
        print "✔ Already up to date"
     }

} else {
    ^git clone --quiet --depth 1 --single-branch --branch main $repo $mods
}

let cfg_file        = ($cfg_dir | path join "config.nu")
let source_line     = $"source '($cfg_file)'"

if not ($cfg_dir | path exists) { mkdir $cfg_dir }

let snipx_taken = (try { (which snipx | length) > 0 } catch { false })
let alias_line = (if $snipx_taken { "# alias snipx skipped: already exists" } else { "alias snipx = snip pick -r" })

let cfg_block = ([
  "# --- Amasia Nushell config ---",
  $"const mods = \($nu.($nu_home_field) | path join '.amasia' 'nushell' 'modules'\)",
  "source $\"($mods)/amasia/mod.nu\"",
  $alias_line,
  "",
  "$env.NU_LIB_DIRS = ($env.NU_LIB_DIRS? | default [] | append $mods | uniq)",
] | str join "\n")
 
$cfg_block | save -f $cfg_file

mut config_text = (open --raw $nu.config-path)

# Remove old source line with double quotes if it exists (migration from v0.5.0)
let old_source_line = $"source \"($cfg_file)\""
if ($config_text | str contains $old_source_line) {
    # Remove the line and any trailing newline
    $config_text = ($config_text | str replace --all $"($old_source_line)\n" "" | str replace --all $old_source_line "")
    $config_text | save -f $nu.config-path
}

# Add new source line with single quotes if not present
$config_text = (open --raw $nu.config-path)
if not ($config_text | str contains $source_line) {

    if (($config_text | str length) > 0 and not ($config_text | str ends-with "\n")) {
        "\n" | save --append $nu.config-path
    }

    $source_line | save --append $nu.config-path
    "\n" | save --append $nu.config-path
}

if $updated {
    print $"  Modules deployed. Run the command below or restart your shell to apply the changes:\n"
    print $"   ($source_line)\n"    
    print $"   use amasia/snip; alias snipx = snip pick -r\n"   
    print $"   use amasia/remind; # Experimental!\n"   
    print $"Then try:\n   snip --version\n   snipx\n   remind --version"
}
