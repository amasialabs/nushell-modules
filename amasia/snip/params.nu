# Parameter options are stored as value#description. Only the first
# unescaped # separates the two fields. Older stores also escaped # in notes.
use catalog.nu [resolve-name edit-entry]
use history.nu commit-changes
use tools.nu [has-external choose-option]

def parse-param-string [input: string] {
  let fields = ($input | parse --regex '(?s)^(?<value>(?:\\#|[^#])*)(?:#(?<description>.*))?$' | first)
  let desc = ($fields.description | default "" | str replace -a '\#' '#')
  let unquoted = if $desc =~ '(?s)^".*"$' or $desc =~ "(?s)^'.*'$" {
    $desc | str replace -r '^.' '' | str replace -r '.$' ''
  } else { $desc }
  {value: ($fields.value | str replace -a '\#' '#') description: $unquoted}
}

export def serialize-param-string [option: record] {
  let value = ($option.value | str replace --all '#' '\#')
  if ($option.description? | is-empty) {
    $value
  } else {
    let desc = ($option.description | str replace --all '#' '\#')
    $"($value)#($desc)"
  }
}

def split-key-value [pair: string] {
  let parts = ($pair | split row -n 2 "=")
  if ($parts | length) == 2 and $parts.0 != "" {
    {key: $parts.0 value: $parts.1}
  }
}

export def parse-param-list [strings: list<string>] {
  $strings | each {|s| parse-param-string $s }
}

def placeholders [command: string] {
  $command | parse --regex '\{\{\{(?<token>[^}]+)\}\}\}' | each {|p| $p.token }
}

# A key marked :i anywhere is requested only once, without stored options.
export def parse-placeholders [commands: list<string>] {
  let tokens = ($commands | each {|cmd| placeholders $cmd } | flatten | uniq)
  let manual = ($tokens | where $it =~ ':i$' | each {|t| $t | str replace -r ':i$' "" })
  let normal = ($tokens | where {|t| $t !~ ':i$' and $t not-in $manual })
  {normal: $normal interactive: $manual}
}

# Split only the remaining original template. Inserted text is never parsed
# a second time, even if it contains a placeholder for another parameter.
export def substitute-params [command: string params: record] {
  mut rest = $command
  mut result = ""
  for token in (placeholders $command) {
    let key = ($token | str replace -r ':i$' "")
    let marker = $"{{{($token)}}}"
    let parts = ($rest | split row -n 2 $marker)
    let value = if $key in $params { $params | get $key | into string } else { $marker }
    $result = $result + $parts.0 + $value
    $rest = $parts.1
  }
  $result + $rest
}

export def parameter-table [snippet: record] {
  $snippet.parameters? | default {} | transpose key options | each {|row|
    {parameter: $row.key values: (parse-param-list $row.options)}
  }
}

export def update-snippet-params [name: string pairs: list<string> source: string = ""] {
  if ($pairs | is-empty) { error make {msg: "params add requires at least one key=value pair"} }
  let selected = (resolve-name $name $source)
  let keys = (parse-placeholders $selected.entry.commands)
  let original = ($selected.entry.parameters? | default {})
  mut params = $original
  mut changed = []
  for pair in $pairs {
    let kv = (split-key-value $pair)
    if $kv == null { error make {msg: "Expected key=value or key=value#description"} }
    let key = $kv.key
    if $key in $keys.interactive {
      error make {msg: $"Cannot add values for interactive parameters: ($key)"}
    }
    if $key not-in $keys.normal {
      error make {msg: $"Invalid parameter '($key)' for '($name)'. Valid parameters: ($keys.normal | str join ', ')"}
    }
    let option = (parse-param-string $kv.value)
    let existing = if $key in $params { $params | get $key } else { [] }
    let same = ($existing | where {|s| (parse-param-string $s).value == $option.value })
    if ($same | length) == 1 and (parse-param-string $same.0) == $option { continue }
    let keep = ($existing | where {|s| $s not-in $same })
    $params = ($params | upsert $key ($keep | append (serialize-param-string $option)))
    $changed = ($changed | append $key)
  }
  if $params == $original {
    print $"No new parameter values for '($name)'"
    return
  }
  let entry = ($selected.entry | upsert parameters $params)
  let keys_text = ($changed | uniq | str join ", ")
  commit-changes $"Add parameters to '($name)' in ($selected.source): ($keys_text)" [(edit-entry $selected $entry)]
  print $"Added parameters to '($name)': ($keys_text)"
}

# Resolve both whole-key and individual value removals against one snapshot.
export def remove-snippet-params [name: string items: list<string> source: string yes: bool] {
  if ($items | is-empty) { error make {msg: "params rm requires at least one parameter or name=value pair"} }
  let selected = (resolve-name $name $source)
  mut params = ($selected.entry.parameters? | default {})
  mut removed = []
  for item in $items {
    let kv = (split-key-value $item)
    let key = if $kv == null { $item } else { $kv.key }
    if $key not-in $params {
      print $"Warning: Parameter not found: ($key)"
      continue
    }
    if $kv == null {
      $params = ($params | reject $key)
    } else {
      let value = (parse-param-string $kv.value).value
      let current = ($params | get $key)
      let keep = ($current | where {|s| (parse-param-string $s).value != $value })
      if $current == $keep {
        print $"Warning: No matching value for ($key)"
        continue
      }
      if ($keep | is-empty) {
        $params = ($params | reject $key)
      } else {
        $params = ($params | upsert $key $keep)
      }
    }
    $removed = ($removed | append $key)
  }
  if ($removed | is-empty) { return }
  let keys = ($removed | uniq | str join ", ")
  if not $yes {
    let reply = (input $"Remove options for ($keys) from '($name)'? [y/N]: ")
    if ($reply | str trim) not-in [y Y] { print "Removal cancelled"; return }
  }
  let entry = if ($params | is-empty) {
    $selected.entry | reject parameters
  } else {
    $selected.entry | upsert parameters $params
  }
  commit-changes $"Remove parameters from '($name)' in ($selected.source): ($keys)" [(edit-entry $selected $entry)]
  print $"Removed options for ($keys) from '($name)'"
}

def prompt-param [key: string options: list<record>] {
  if not (is-terminal --stdin) {
    error make {msg: $"Parameter '($key)' requires --params in non-interactive mode"}
  }
  if ($options | is-empty) { return (input $"Enter value for '($key)': ") }
  if not (has-external fzf) {
    let available = ($options | get value | str join ", ")
    return (input $"Enter value for '($key)' [($available)]: ")
  }
  let width = ($options | each {|o| $o.value | str length } | math max)
  let labels = ($options | each {|o|
    if $o.description == "" { $o.value } else {
      let display = ($o.value | fill --alignment left --width $width)
      $"($display)  # ($o.description)"
    }
  })
  let index = (choose-option $labels $"($key)> " $"Select value for parameter '($key)'")
  if $index != null { $options | get $index | get value }
}

export def prepare-snippet [snippet: record provided: record interactive: bool] {
  let keys = (parse-placeholders $snippet.commands)
  let stored = ($snippet.parameters? | default {})
  mut params = $provided
  for key in ($keys.normal | append $keys.interactive) {
    if $key in $provided { continue }
    let options = if not $interactive and $key in $keys.normal and $key in $stored {
      parse-param-list ($stored | get $key)
    } else { [] }
    let value = (prompt-param $key $options)
    if $value == null { return null }
    $params = ($params | insert $key $value)
  }
  let values = $params
  let commands = ($snippet.commands | each {|cmd| substitute-params $cmd $values })
  $snippet | upsert commands $commands
}
