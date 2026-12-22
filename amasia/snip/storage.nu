# Filesystem and NUON boundary shared by the editor, history and runner.
export const amasia_root_dirname = ".amasia"
export const amasia_shell_dirname = "nushell"
export const data_root_dirname = "data"
export const snip_dirname = "snip"
export const default_snip_file_name = "default.nuon"

const default_snip_template = "[\n  {\n    name: hello-world\n    description: \"Quick greeting snippet\"\n    commands: [\n      \"print 'Hello, world!'\"\n    ]\n  }\n]\n"

export def snip-data-dir [] {
  let override = ($env.AMASIA_NU_DATA_DIR? | default "")
  if ($override | is-not-empty) { return ($override | path expand --no-symlink) }
  let home = (if "home-dir" in $nu { $nu.home-dir } else { $nu.home-path })
  $home | path join $amasia_root_dirname $amasia_shell_dirname $data_root_dirname
}

export def snip-dir [] {
  snip-data-dir | path join $snip_dirname
}

export def snip-default-name [] { "default" }

export def validate-source-name [name: string] {
  let trimmed = ($name | str trim)
  if ($trimmed | is-empty) { error make {msg: "Source name must not be empty"} }
  if $trimmed in ["." ".."] or $trimmed =~ '[/\\\x00]' {
    error make {msg: $"Invalid source name '($name)'"}
  }
  $trimmed
}

# Only names that can be reconstructed exactly are valid in either catalogue.
export def source-stem [filename: string] {
  if not ($filename | str ends-with ".nuon") { return null }
  let stem = ($filename | path parse | get stem)
  let valid = (try { (validate-source-name $stem) == $stem } catch { false })
  if $valid and $"($stem).nuon" == $filename { $stem }
}

# path exists follows links, including dangling ones. Check the entry itself.
export def check-source-path [path: string] {
  let kind = ($path | path type | default "")
  if $kind not-in ["" "file"] {
    error make {msg: $"Refusing to use ($kind) as a snippet source: ($path)"}
  }
  if $kind == "file" {
    let actual = ($path | path expand | path basename)
    if $actual != ($path | path basename) {
      error make {msg: $"Source path ($path) refers to '($actual)'. Use its exact spelling."}
    }
  }
}

export def snip-source-path [name: string] {
  let safe = (validate-source-name $name)
  let path = (snip-dir | path join $"($safe).nuon")
  check-source-path $path
  $path
}

# Use an exclusive directory creation on all supported Nu versions. The built-in
# mkdir in 0.104 silently succeeds when another process owns the directory.
def acquire-lock [dir: string] {
  cd $dir
  let result = if $nu.os-info.name == "windows" {
    ^cmd.exe /d /c "mkdir .snip.lock" | complete
  } else if ("/bin/mkdir" | path exists) {
    ^/bin/mkdir .snip.lock | complete
  } else {
    ^mkdir .snip.lock | complete
  }
  if $result.exit_code != 0 {
    error make {msg: $"Cannot lock ($dir)/.snip.lock. Check for another writer before removing a stale lock. ($result.stderr | str trim)"}
  }
}

export def with-snip-lock [action: closure] {
  let dir = (snip-dir)
  let lock = ($dir | path join ".snip.lock")
  acquire-lock $dir
  let result = try {
    do $action
  } catch {|err|
    rm --permanent $lock
    error make $err
  }
  rm --permanent $lock
  $result
}

export def read-source-text [path: string] {
  check-source-path $path
  if ($path | path type) == null { return null }
  open --raw $path
}

export def check-source-version [path: string before: any] {
  if (read-source-text $path) != $before {
    error make {msg: $"Source changed during the operation: ($path). Retry with the latest contents."}
  }
}

# Called under the writer lock, with the original contents from before any
# confirmation dialog. Null denotes an absent file, "" denotes a real file.
export def replace-source [path: string before: any after: any] {
  if $after == null {
    check-source-version $path $before
    rm --permanent $path
    return
  }
  let tmp = (mktemp -p ($path | path dirname) ".snip.XXXXXXXX")
  try {
    $after | save --force --raw $tmp
    check-source-version $path $before
    mv --force $tmp $path
  } catch {|err|
    rm --force --permanent $tmp
    error make $err
  }
}

export def ensure-snip-paths [] {
  let root = (snip-data-dir)
  let dir = ($root | path join $snip_dirname)
  if ($dir | path type) == null { mkdir $dir }
  if ($dir | path type) != "dir" {
    error make {msg: $"Expected a directory for snippet storage: ($dir)"}
  }
  let file = (snip-source-path "default")
  if ($file | path type) == null {
    with-snip-lock {||
      if ($file | path type) == null {
        replace-source $file null $default_snip_template
      }
    }
  }
  {data_root: $root snip_dir: $dir default_file: $file}
}

export def snip-default-path [] {
  ensure-snip-paths | get default_file
}

export def list-sources [] {
  let dir = (ensure-snip-paths | get snip_dir)
  # The directory is a literal string, even if its name contains glob syntax.
  ls -a $dir
  | where type == file
  | each {|file|
    let name = (source-stem ($file.name | path basename))
    if $name != null { {name: $name is_default: ($name == "default")} }
  }
  | sort-by name
}

# Kept for consumers of the old storage API. Discovery no longer uses a manifest.
export def save-snip-sources [sources?: list<record>] {}

export def validate-source-records [parsed: any source_name: string source_path: string] {
  let location = $"source '($source_name)' at ($source_path)"
  if ($parsed | describe) !~ '^(list|table)(<|$)' {
    error make {msg: $"Expected a list of snippet records in ($location)"}
  }
  let entries = ($parsed | enumerate | each {|row|
    let item = $row.item
    let label = $"Entry ($row.index) in ($location)"
    if ($item | describe) !~ '^record' {
      error make {msg: $"($label) must be a record"}
    }
    # Numeric names in old files still take precedence over row indexes.
    if ($item.name? | describe) not-in ["string" "int"] {
      error make {msg: $"($label) requires a name"}
    }
    let name = ($item.name | into string | str trim)
    if ($name | is-empty) { error make {msg: $"($label) has an empty name"} }
    if ($item.commands? | describe) != "list<string>" or ($item.commands | all {|c| ($c | str trim | is-empty) }) {
      error make {msg: $"($label) must use 'commands' as a non-empty list of strings"}
    }
    if "description" in $item and ($item.description | describe) not-in ["string" "list<string>"] {
      error make {msg: $"Invalid description for ($label)"}
    }
    if "parameters" in $item {
      if ($item.parameters | describe) !~ '^record' {
        error make {msg: $"Invalid parameters for ($label)"}
      }
      for pair in ($item.parameters | transpose key options) {
        if ($pair.options | describe) != "list<string>" and $pair.options != [] {
          error make {msg: $"Invalid options for '($pair.key)' in ($label)"}
        }
      }
    }
    $item | upsert name $name
  })
  let duplicates = ($entries | each {|e| $e.name } | uniq --repeated)
  if ($duplicates | is-not-empty) {
    error make {msg: $"Duplicate snippet '($duplicates.0)' in ($location)"}
  }
  $entries
}

export def parse-source [raw: string name: string location: string] {
  if ($raw | str trim | is-empty) { return [] }
  let parsed = try {
    $raw | from nuon
  } catch {|err|
    error make {msg: $"Failed to parse source '($name)' at ($location): ($err.msg)"}
  }
  validate-source-records $parsed $name $location
}

export def read-source [name: string --allow-new] {
  let safe = (validate-source-name $name)
  let path = (snip-source-path $safe)
  let raw = (read-source-text $path)
  if $raw == null and not $allow_new {
    error make {msg: $"Source '($safe)' not found"}
  }
  let entries = if $raw == null { [] } else { parse-source $raw $safe $path }
  {name: $safe path: $path raw: $raw entries: $entries}
}

# Keep the existing per-record, one-command-per-line format for readable diffs.
def nuon-string [s: string] {
  [$s] | to nuon --indent 0 | str trim
  | str replace --regex '^\[\s*' ''
  | str replace --regex '\s*\]$' ''
}

def format-snippet-entry [entry: record] {
  mut lines = ["  {" $"    name: (nuon-string $entry.name)"]
  if "description" in $entry {
    let desc = if ($entry.description | describe) == "string" {
      nuon-string $entry.description
    } else { $entry.description | to nuon }
    $lines = ($lines | append $"    description: ($desc)")
  }
  $lines = ($lines | append "    commands: [")
  for cmd in $entry.commands {
    $lines = ($lines | append $"      (nuon-string $cmd)")
  }
  $lines = ($lines | append "    ]")
  for field in ($entry | columns | where {|key| $key not-in [name description commands] }) {
    let key = (nuon-string $field)
    let value = ($entry | get $field | to nuon)
    $lines = ($lines | append $"    ($key): ($value)")
  }
  $lines | append "  }" | str join "\n"
}

export def source-change [source: record entries: list<record>] {
  let records = (validate-source-records $entries $source.name $source.path)
  let parts = ($records | each {|entry| format-snippet-entry $entry })
  let text = (["[" ...$parts "]"] | str join "\n")
  # Future or user-defined metadata must survive the serializer unchanged.
  if ($text | from nuon) != $records {
    error make {msg: $"Cannot save '($source.name)' without changing the data"}
  }
  {path: $source.path before: $source.raw after: $text}
}
