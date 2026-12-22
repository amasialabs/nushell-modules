# A source carries both parsed entries and the original text used to detect
# concurrent edits. Only read other sources if the request needs a global view.
use storage.nu [ensure-snip-paths list-sources validate-source-name read-source source-change]
use history.nu [get-sources-at-commit read-at-commit]

export def load-sources [source: string = "" hash: string = ""] {
  let name = if $source == "" { "" } else { validate-source-name $source }
  if $hash == "" {
    if $name != "" {
      ensure-snip-paths | ignore
      return [(read-source $name)]
    }
    return (list-sources | each {|s| read-source $s.name })
  }
  let files = (get-sources-at-commit $hash | where {|s| $name == "" or $s.name == $name })
  if $name != "" and ($files | is-empty) {
    error make {msg: $"Source '($name)' not found at ($hash)"}
  }
  $files | each {|s| read-at-commit $s }
}

def catalog-rows [sources: list<record>] {
  $sources | each {|s|
    $s.entries | enumerate | each {|row|
      {source: $s.name name: $row.item.name index: $row.index entry: $row.item}
    }
  } | flatten
}

def commands [entry: record] {
  $entry.commands | each {|cmd| $cmd | str trim } | where $it != ""
}

export def list-snippets [source: string = "" hash: string = ""] {
  let sources = (load-sources $source $hash)
  catalog-rows $sources | each {|r|
    let row = {name: $r.name source: $r.source commands: (commands $r.entry)}
    if $hash == "" { $row } else { $row | insert from_hash $sources.0.commit }
  }
}

def choose-row [rows: list<record> name: string source: string allow_index: bool] {
  # Even numeric names in legacy packs take precedence over row indexes.
  let exact = ($rows | where name == $name)
  let candidates = if ($exact | is-empty) and $allow_index and $name =~ '^[0-9]+$' {
    let index = ($name | into int --radix 10)
    if $index >= ($rows | length) { error make {msg: $"Index ($name) out of range"} }
    [($rows | get $index)]
  } else { $exact }
  let matches = ($candidates | where {|r| $source == "" or $r.source == $source })
  if ($matches | is-empty) {
    let context = if $source == "" { "" } else { $" in source '($source)'" }
    error make {msg: $"Snippet '($name)' not found($context)"}
  }
  if ($matches | length) > 1 {
    error make {msg: $"Multiple snippets found with name '($name)'. Use --source to disambiguate."}
  }
  $matches | first
}

export def resolve-targets [
  targets: list<string>
  source: string = ""
  hash: string = ""
  --name-only
] {
  let names = ($targets | each {|t| $t | str trim })
  if ($names | is-empty) or "" in $names { error make {msg: "Snippet name or index is required"} }
  let scope = if $source == "" { "" } else { validate-source-name $source }
  let global = (not $name_only) and ($names | any {|t| $t =~ '^[0-9]+$' })
  let packs = (load-sources (if $global { "" } else { $scope }) $hash)
  let rows = (catalog-rows $packs)
  $names | each {|name|
    let row = (choose-row $rows $name $scope (not $name_only))
    $row | insert pack ($packs | where name == $row.source | first)
  }
}

export def resolve-name [name: string source: string = ""] {
  resolve-targets [$name] $source --name-only | first
}

export def edit-entry [selected: record replacement: record] {
  let entries = ($selected.pack.entries | upsert $selected.index $replacement)
  source-change $selected.pack $entries
}

export def get-snippet [target: string source: string = "" hash: string = "" --name-only] {
  let row = (resolve-targets [$target] $source $hash --name-only=$name_only | first)
  let desc = ($row.entry.description? | default "")
  let result = {
    name: $row.name
    commands: (commands $row.entry)
    description: (if ($desc | describe) == "string" { $desc } else { $desc | str join " " })
    source: $row.source
  }
  if "parameters" in $row.entry {
    $result | insert parameters $row.entry.parameters
  } else { $result }
}
