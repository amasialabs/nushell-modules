# Run each file in a fresh shell so module imports cannot see the user's data.
def main [...only: string] {
  let base = ($env.FILE_PWD | path expand)
  let targets = if ($only | is-empty) {
    ls $base | where name =~ '_(test|tests)\.nu$' | get name | sort
  } else {
    $only | each {|name| $base | path join $name }
  }
  if ($targets | is-empty) { error make {msg: "No tests found"} }
  mut failed = []
  for test in $targets {
    let root = (mktemp -t -d)
    let name = ($test | path basename)
    let result = with-env {
      HOME: $root
      XDG_CONFIG_HOME: ($root | path join config)
      XDG_DATA_HOME: ($root | path join local)
      XDG_CACHE_HOME: ($root | path join cache)
      AMASIA_TEST_ROOT: $root
      AMASIA_NU_DATA_DIR: ($root | path join data)
      GIT_CONFIG_GLOBAL: ($root | path join gitconfig)
      GIT_CONFIG_NOSYSTEM: "1"
      GIT_ALLOW_PROTOCOL: file
      PATH: ($env.PATH | prepend ($nu.current-exe | path dirname))
    } {
      hide-env -i GIT_DIR GIT_COMMON_DIR GIT_INDEX_FILE GIT_WORK_TREE GIT_OBJECT_DIRECTORY GIT_NAMESPACE AMASIA_REMINDERS
      ^$nu.current-exe -n $test | complete
    }
    if $result.exit_code == 0 {
      print $"PASS ($name)"
    } else {
      print -e $"FAIL ($name)\n($result.stdout)\n($result.stderr)"
      $failed = ($failed | append $name)
    }
    rm --recursive --permanent $root
  }
  if not ($failed | is-empty) {
    error make {msg: $"Failed tests: ($failed | str join ', ')"}
  }
}
