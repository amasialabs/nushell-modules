const repo = "https://github.com/amasialabs/nushell-modules"

def git-checked [args: list<string>] {
  let result = (^git ...$args | complete)
  if $result.exit_code != 0 {
    error make {msg: $"Git failed: ($result.stderr | str trim) ($result.stdout | str trim)"}
  }
  $result.stdout | str trim
}

def install-modules [mods: string] {
  hide-env -i GIT_DIR GIT_COMMON_DIR GIT_INDEX_FILE GIT_WORK_TREE GIT_OBJECT_DIRECTORY GIT_NAMESPACE
  if (which -a git | where type == external | is-empty) {
    error make {msg: "git not found in PATH"}
  }
  if not ($mods | path join .git | path exists) {
    git-checked [clone --quiet --depth "1" --single-branch --branch main $repo $mods] | ignore
    return
  }
  let origin = (git-checked [-C $mods remote get-url origin])
  if $origin not-in [$repo $"($repo).git"] {
    error make {msg: $"Refusing to update ($mods): unexpected origin. Expected ($repo)."}
  }
  let dirty = (git-checked [-C $mods status --porcelain --untracked-files=all])
  if ($dirty | is-not-empty) {
    error make {msg: $"Local changes in ($mods). Commit, stash or move them before updating.\n($dirty)"}
  }
  let branch = (git-checked [-C $mods rev-parse --abbrev-ref HEAD])
  if $branch != "main" {
    error make {msg: $"Refusing to update branch '($branch)' in ($mods). Switch to main first."}
  }
  let before = (git-checked [-C $mods rev-parse HEAD])
  # Do not truncate ancestry when fetching into an existing shallow clone.
  git-checked [-C $mods fetch --quiet origin main] | ignore
  let target = (git-checked [-C $mods rev-parse FETCH_HEAD])
  if $before == $target {
    print "Already up to date"
    return
  }
  let check = (^git -C $mods merge-base --is-ancestor $before $target | complete)
  if $check.exit_code != 0 {
    error make {msg: $"Cannot fast-forward ($mods). Check local commits and origin/main before updating."}
  }
  git-checked [-C $mods merge --quiet --ff-only --no-overwrite-ignore $target] | ignore
}

def read-config [path: string] {
  if ($path | path type) == "symlink" and not ($path | path exists) {
    error make {msg: $"Cannot update a dangling configuration link: ($path)"}
  }
  if ($path | path exists) { open --raw $path } else { "" }
}

def write-config [path: string before: string after: string] {
  if $before == $after { return }
  # Resolve an existing symlink so a dotfiles-managed config stays linked.
  let target = ($path | path expand)
  let parent = ($target | path dirname)
  mkdir $parent
  let tmp = (mktemp -p $parent ".amasia.XXXXXXXX")
  try {
    $after | save -f --raw $tmp
    if (read-config $target) != $before {
      error make {msg: $"Configuration changed while installing: ($path). Retry the installation."}
    }
    mv -f $tmp $target
  } catch {|err|
    rm --permanent --force $tmp
    error make $err
  }
}

# Match whole source statements. Leave commented examples and unrelated
# config text intact, including CRLF line endings and trailing comments.
def connect-config [text: string line: string old: string] {
  let newline = if ($text | str contains "\r\n") { "\r\n" } else { "\n" }
  let lines = ($text | split row "\n")
  mut found = false
  mut result = []
  for original in $lines {
    let trimmed = ($original | str trim | str replace -r '^source[ \t]+' 'source ')
    let active = [$line $old] | any {|prefix|
      ($trimmed | str starts-with $prefix) and ($trimmed | str replace $prefix "" | str trim | str replace -r '^#.*$' '' | is-empty)
    }
    if $active {
      if not $found {
        let normalized = ($original | str replace -r 'source[ \t]+' 'source ')
        $result = ($result | append ($normalized | str replace $old $line))
      }
      $found = true
    } else {
      $result = ($result | append $original)
    }
  }
  if $found { return ($result | str join "\n") }
  let sep = if $text == "" or ($text | str ends-with "\n") { "" } else { $newline }
  $text + $sep + $line + $newline
}

# Upgrade only a known generated prefix. Preserve appended user settings
# and leave a custom config alone instead of replacing it on every update.
def managed-config [text: string block: string path: string] {
  if $text == "" { return $block }
  if ($text | str starts-with $block) { return $text }
  let legacy = ($block | str replace "const NU_LIB_DIRS = [...$NU_LIB_DIRS $mods]\n" "")
  for field in [home-dir home-path] {
    for template in [$legacy $block] {
      let prefix = ($template | str replace -r 'home-(dir|path)' $field)
      if ($text | str starts-with $prefix) {
        return ($text | str replace $prefix $block)
      }
    }
  }
  print -e $"Keeping customized ($path). Check the module imports there after updating."
  $text
}

# Nu renamed home-path to home-dir in 0.110.
let home_field = if "home-dir" in $nu { "home-dir" } else { "home-path" }
let cfg_dir = ($nu | get $home_field | path join ".amasia" "nushell")
let cfg_file = ($cfg_dir | path join config.nu)
let mods = ($cfg_dir | path join modules)
let quoted = if ($cfg_file | str contains "'") { $cfg_file | to nuon } else { $"'($cfg_file)'" }
let source_line = $"source ($quoted)"
let old_line = $"source \"($cfg_file)\""
let alias_line = if (which snipx | is-empty) { "alias snipx = snip pick -r" } else { "# alias snipx skipped: already exists" }
let cfg_block = ([
  "# --- Amasia Nushell config ---"
  $"const mods = \($nu.($home_field) | path join '.amasia' 'nushell' 'modules'\)"
  "const NU_LIB_DIRS = [...$NU_LIB_DIRS $mods]"
  'source $"($mods)/amasia/mod.nu"'
  $alias_line
  ""
  "$env.NU_LIB_DIRS = ($env.NU_LIB_DIRS? | default [] | append $mods | uniq)"
] | str join "\n")

let existing = (read-config $cfg_file)
let config = (read-config $nu.config-path)
let connected = (connect-config $config $source_line $old_line)
let updated = (managed-config $existing $cfg_block $cfg_file)
install-modules $mods
write-config $cfg_file $existing $updated
write-config $nu.config-path $config $connected
print $"Modules installed. Restart Nu or run:\n  ($source_line)\nThen try snip --version and remind --version."
