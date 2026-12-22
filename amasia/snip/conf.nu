use storage.nu [ensure-snip-paths list-sources]
use tools.nu [has-external clipboard-candidates]
use history.nu current-head

# Show effective snip configuration and environment.
export def config [] {
  let paths = (ensure-snip-paths)
  let sources = (list-sources | get name)
  let git = (has-external git)
  let repo = ($paths.snip_dir | path join .git | path exists)
  let head = if $git and $repo {
    try { current-head } catch { "" }
  } else { "" }

  {
    system: {os: $nu.os-info.name}
    env: {AMASIA_NU_DATA_DIR: {
      set: ("AMASIA_NU_DATA_DIR" in $env)
      value: ($env.AMASIA_NU_DATA_DIR? | default "")
    }}
    paths: {
      data_dir: $paths.data_root
      snip_dir: $paths.snip_dir
      default_file: $paths.default_file
      exists: {
        data_dir: ($paths.data_root | path exists)
        snip_dir: ($paths.snip_dir | path exists)
        default_file: ($paths.default_file | path exists)
      }
    }
    sources: {count: ($sources | length) names: $sources}
    git: {available: $git repo: $repo head: $head}
    tools: {fzf: (has-external fzf) clipboards: (clipboard-candidates)}
  }
}
