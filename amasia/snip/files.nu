use storage.nu [ensure-snip-paths list-sources snip-source-path validate-source-name read-source-text]
use history.nu [commit-changes get-sources-at-commit]
use completions.nu "nu-complete snip sources"

# Remove a source file by name.
export def "source rm" [
  name: string@"nu-complete snip sources"
  --yes(-y)  # Skip confirmation
] {
  let stem = (validate-source-name $name)
  let path = (snip-source-path $stem)
  let default = (ensure-snip-paths | get default_file)
  if ($path | path expand) == ($default | path expand) {
    error make {msg: "Cannot remove the default source"}
  }
  let before = (read-source-text $path)
  if $before == null { error make {msg: $"Source '($stem)' not found"} }
  if not $yes {
    let reply = (input $"Remove source '($stem)'? [y/N]: ")
    if ($reply | str trim) not-in [y Y] { print "Removal cancelled"; return }
  }
  commit-changes $"Remove source: ($stem)" [{path: $path before: $before after: null}]
  print $"Removed source '($stem)'"
}

# Create a new, empty source file.
export def "source new" [name: string] {
  let stem = (validate-source-name $name)
  ensure-snip-paths | ignore
  let path = (snip-source-path $stem)
  if ($path | path exists) {
    error make {msg: $"Source '($stem)' already exists at ($path)"}
  }
  commit-changes $"Add source: ($stem)" [{path: $path before: null after: "[]\n"}]
  print $"Created snip source '($stem)' at '($path)'."
}

# List available sources.
export def "source ls" [
  --from-hash: string = ""  # Read sources at a Git revision
] {
  let sources = if $from_hash == "" { list-sources } else { get-sources-at-commit $from_hash }
  $sources | each {|s| {source: $s.name} }
}
