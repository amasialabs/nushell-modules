use storage.nu [ensure-snip-paths read-source source-change]
use history.nu [commit-changes make-commit-message]
use catalog.nu [resolve-name resolve-targets edit-entry]
use params.nu parse-placeholders
use completions.nu ["nu-complete snip names" "nu-complete snip sources"]

def new-name [value: string] {
  let name = ($value | str trim)
  if $name == "" { error make {msg: "Snippet name must not be empty"} }
  if $name =~ '^\d+$' {
    error make {msg: $"Snippet name '($name)' must not be digits-only: numeric targets are treated as row indexes"}
  }
  $name
}

def parse-commands [positional: list stdin: any] {
  let raw = if ($positional | is-empty) {
    if ($stdin | describe) == "string" { [$stdin] } else { $stdin }
  } else if ($positional | length) == 1 and ($positional.0 | describe) =~ '^list' {
    $positional.0
  } else { $positional }
  if ($raw | describe) != "list<string>" {
    error make {msg: "Provide commands as strings or a list of strings via positional arguments or piped input"}
  }
  let commands = ($raw | each {|c| $c | str trim } | where $it != "")
  if ($commands | is-empty) { error make {msg: "Commands require at least one non-empty item"} }
  $commands
}

def ensure-unique [pack: record name: string] {
  if ($pack.entries | any {|e| $e.name == $name }) {
    error make {msg: $"Snippet '($name)' already exists in source '($pack.name)'"}
  }
}

# Create a snippet. A missing source is created along with its first entry.
export def new [
  name: string
  --source: string@"nu-complete snip sources" = ""
  --description: string = ""
  ...positional_commands: any  # A list or one or more command strings
] {
  let commands = (parse-commands $positional_commands $in)
  let key = (new-name $name)
  ensure-snip-paths | ignore
  let pack = (read-source (if $source == "" { "default" } else { $source }) --allow-new)
  ensure-unique $pack $key
  mut entry = {name: $key commands: $commands}
  if ($description | str trim) != "" { $entry = ($entry | upsert description ($description | str trim)) }
  let change = (source-change $pack ($pack.entries | append $entry))
  commit-changes (make-commit-message "Add snippet" $key $pack.name) [$change]
  print $"Added snippet '($key)' to source '($pack.name)'"
}

# Update a snippet, dropping stored options for removed or interactive keys.
export def update [
  name: string@"nu-complete snip names"
  --source: string@"nu-complete snip sources" = ""
  --description: string = ""
  --yes(-y)  # Skip confirmation when removing parameters
  ...positional_commands: any
] {
  let commands = (parse-commands $positional_commands $in)
  let row = (resolve-name $name $source)
  mut entry = ($row.entry | upsert commands $commands)
  if ($description | str trim) != "" { $entry = ($entry | upsert description ($description | str trim)) }
  if "parameters" in $entry {
    let keep = (parse-placeholders $commands).normal
    let removed = ($entry.parameters | columns | where {|k| $k not-in $keep })
    if ($removed | is-not-empty) {
      if not $yes {
        print $"Warning: The following parameters will be removed: ($removed | str join ', ')"
        let reply = (input "Continue? [y/N]: ")
        if ($reply | str trim) not-in [y Y] { print "Update cancelled"; return }
      }
      let remaining = ($entry.parameters | reject ...$removed)
      if ($remaining | is-empty) {
        $entry = ($entry | reject parameters)
      } else {
        $entry = ($entry | upsert parameters $remaining)
      }
    }
  }
  commit-changes (make-commit-message "Update snippet" $row.name $row.source) [(edit-entry $row $entry)]
  print $"Updated snippet '($row.name)' in source '($row.source)'"
}

# Scope this declaration so it cannot shadow the filesystem command
# while Nu parses the imports above.
module commands {
  # Remove one or more snippets by name or global row index.
  export def rm [
    --source: string@"nu-complete snip sources" = ""
    --yes(-y)
    ...targets: string@"nu-complete snip names"
  ] {
    let stdin = $in
    let args = if ($targets | is-not-empty) {
      $targets
    } else if ($stdin | describe) =~ '^list' {
      $stdin
    } else { [$stdin] }
    let names = ($args | each {|t| $t | into string | str trim } | where $it != "")
    let rows = (resolve-targets $names $source | uniq-by source name)
    if not $yes {
      let summary = ($rows | each {|r| $"($r.source)/($r.name)" } | str join ", ")
      let reply = (input $"Remove ($summary)? [y/N]: ")
      if ($reply | str trim) not-in [y Y] { print "Removal cancelled"; return }
    }
    let changes = ($rows | get source | uniq | each {|s|
      let group = ($rows | where source == $s)
      let pack = $group.0.pack
      let keep = ($pack.entries | where {|e| $e.name not-in $group.name })
      source-change $pack $keep
    })
    let message = if ($rows | length) == 1 {
      make-commit-message "Remove snippet" $rows.0.name $rows.0.source
    } else { $"Remove ($rows | length) snippets" }
    commit-changes $message $changes
    for row in $rows { print $"Removed snippet '($row.name)' from source '($row.source)'" }
  }
}
export use commands rm

# Rename a snippet within its current source.
export def rename [
  old_name: string@"nu-complete snip names"
  new_name: string
  --source: string@"nu-complete snip sources" = ""
  --yes(-y)
] {
  let key = (new-name $new_name)
  let row = (resolve-name $old_name $source)
  ensure-unique $row.pack $key
  if not $yes {
    let reply = (input $"Rename '($row.name)' to '($key)' in source '($row.source)'? [y/N]: ")
    if ($reply | str trim) not-in [y Y] { print "Rename cancelled"; return }
  }
  let change = (edit-entry $row ($row.entry | upsert name $key))
  commit-changes (make-commit-message "Rename snippet" $row.name $row.source) [$change]
  print $"Renamed '($row.name)' to '($key)' in source '($row.source)'"
}
