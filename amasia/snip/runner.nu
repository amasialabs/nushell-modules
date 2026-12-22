use catalog.nu [get-snippet list-snippets]
use storage.nu validate-source-name
use completions.nu ["nu-complete snip names" "nu-complete snip sources"]
use params.nu [prepare-snippet parameter-table]
use tools.nu [copy-to-clipboard choose-option]

# Scope this declaration so it cannot shadow the filesystem command
# while Nu parses the imports above.
module commands {
  # List snippets in global row order. Keep the resolved revision for snip pick.
  export def ls [
    --from-hash: string = ""  # Read snippets at a Git revision
  ] {
    list-snippets "" $from_hash
  }
}
export use commands ls

def target-name [target: any stdin: any] {
  let value = if ($target | is-empty) { $stdin } else { $target }
  if ($value | describe) not-in ["string" "int"] {
    error make {msg: "Provide a snippet name or row index as an argument or piped input"}
  }
  $value | into string | str trim
}

# Show a snippet and its stored parameter options.
export def show [
  target?: string@"nu-complete snip names"
  --source: string@"nu-complete snip sources" = ""
  --from-hash: string = ""
] {
  let name = (target-name $target $in)
  let snippet = (get-snippet $name $source $from_hash)
  if "parameters" in $snippet {
    $snippet | upsert parameters (parameter-table $snippet)
  } else { $snippet }
}

def resolve-snippet [target: any stdin: any source: string hash: string params: record interactive: bool] {
  let name = (target-name $target $stdin)
  let snippet = (get-snippet $name $source $hash)
  prepare-snippet $snippet $params $interactive
}

def stage-snippet [snippet: record clipboard: bool] {
  let text = ($snippet.commands | str join "\n")
  if $clipboard {
    if (copy-to-clipboard $text) {
      print $"Snippet '($snippet.name)' sent to clipboard."
    }
  } else {
    try { commandline edit --replace $text } catch {
      print "Could not update Nu command line buffer (likely running non-interactively)."
    }
  }
}

# Paste into the REPL buffer or copy to the clipboard with -c.
export def --env paste [
  target?: string@"nu-complete snip names"
  --source: string@"nu-complete snip sources" = ""
  --clipboard(-c)
  --from-hash: string = ""
  --params: record = {}
  --interactive(-i)  # Prompt instead of offering stored values
] {
  let snippet = (resolve-snippet $target $in $source $from_hash $params $interactive)
  if $snippet != null { stage-snippet $snippet $clipboard }
}

# Return the prepared commands as one string, or null on cancellation.
export def prepare [
  target?: string@"nu-complete snip names"
  --source: string@"nu-complete snip sources" = ""
  --from-hash: string = ""
  --params: record = {}
  --interactive(-i)
] {
  let snippet = (resolve-snippet $target $in $source $from_hash $params $interactive)
  if $snippet != null { $snippet.commands | str join "\n" }
}

def execute-snippet [snippet: record] {
  let lib_dirs = ($NU_LIB_DIRS | append ($env.NU_LIB_DIRS? | default []) | uniq | str join (char record_sep))
  # Each command runs in its own shell. Forward the live table settings
  # and let the parent handle Ctrl-C without a second signal diagnostic.
  let prelude = (
    "$env.config.display_errors.termination_signal = false" + (char nl)
    + "$env.config.table = " + ($env.config.table | to nuon) + (char nl)
  )
  for cmd in $snippet.commands {
    ^$nu.current-exe -I $lib_dirs -c ($prelude + $cmd)
  }
}

# 'run' is a keyword in newer versions of Nu. The public entry point
# dispatches 'snip run' and 'snip -r' here with typed arguments.
export def run-snippet [
  target?: string@"nu-complete snip names"
  --source: string@"nu-complete snip sources" = ""
  --from-hash: string = ""
  --params: record = {}
  --interactive(-i)
] {
  let snippet = (resolve-snippet $target $in $source $from_hash $params $interactive)
  if $snippet != null { execute-snippet $snippet }
}

# Select a snippet with fzf, optionally from a filtered or historical list.
export def pick [
  --clipboard(-c)
  --run(-r)
  --source: string@"nu-complete snip sources" = ""
  --params: record = {}
  --interactive(-i)
] {
  let input = $in
  let scope = if $source == "" { "" } else { validate-source-name $source }
  let rows = if $input == null {
    list-snippets $scope
  } else {
    $input | where {|row| $scope == "" or $row.source == $scope }
  }
  if ($rows | is-empty) { return }
  let choices = ($rows | sort-by name source)
  let labels = ($choices | each {|row|
    let name = ($row.name | fill --alignment left --width 30)
    let pack = ($row.source | fill --alignment left --width 15)
    $"($name) ($pack) ($row.commands | str join '; ')"
  })
  let index = (choose-option $labels "snip> " "Name                           Source          Commands")
  if $index == null { return }
  let row = ($choices | get $index)
  let hash = ($row.from_hash? | default "")
  let snippet = (get-snippet $row.name $row.source $hash --name-only)
  if $snippet.commands != $row.commands or $snippet.source != $row.source or $snippet.name != $row.name {
    error make {msg: "Selected snippet differs from the displayed row. Refresh the list and try again."}
  }
  let selected = (prepare-snippet $snippet $params $interactive)
  if $selected == null { return }
  if $run { execute-snippet $selected } else { stage-snippet $selected $clipboard }
}
