# Amasia snippet manager
const SNIP_VERSION = "0.5.25"

use ../compat.nu ascii-lower
use catalog.nu [resolve-name list-snippets]
use params.nu [update-snippet-params parameter-table remove-snippet-params]
use history.nu
use files.nu
use completions.nu *
use runner.nu run-snippet

export use files.nu ["source rm" "source ls" "source new"]
export use runner.nu [ls show paste pick prepare]
export use conf.nu config
export use editor.nu [new update rename rm]

# Add or update stored options for a snippet.
export def "params add" [
  name: string@"nu-complete snip names"
  ...pairs: string@"nu-complete snip names params"  # key=value or key=value#description
  --source: string@"nu-complete snip sources" = ""
] {
  update-snippet-params $name $pairs $source
}

export alias "params upsert" = params add

# List stored options for a snippet.
export def "params ls" [
  name: string@"nu-complete snip names"
  --source: string@"nu-complete snip sources" = ""
] {
  parameter-table (resolve-name $name $source).entry
}

# Remove specific key=value options or entire keys.
export def "params rm" [
  name: string@"nu-complete snip names"
  ...items: string@"nu-complete snip params remove"
  --source: string@"nu-complete snip sources" = ""
  --yes(-y)
] {
  remove-snippet-params $name $items $source $yes
}

# Show Git history of snippet changes.
export def history [--limit: int = 20] {
  history get-history --limit $limit
}

# Restore a clean snippet directory to a validated snapshot as a new commit.
export def "history revert" [
  hash: string
  --message: string = ""
] {
  history revert-to-commit $hash --message $message
}

# List snippets, or use snip run <name> / snip -r <name> to run one.
#
# Examples:
#   snip new hello "print 'Hello!'"
#   snip run hello
#   snip -r deploy --source work --params {env: dev}
#   snip ls --from-hash HEAD~1 | snip pick -r
export def --env main [
  subcommand?: string@"nu-complete snip command"
  --from-hash: string = ""  # Read snippets at a Git revision
  --source: string@"nu-complete snip sources" = ""
  --run(-r)                 # Shorthand for snip run
  --params: record = {}     # Placeholder values
  --interactive(-i)         # Prompt instead of offering stored values
  --clipboard(-c)           # Copy for paste
  --version(-v)
  ...args: string@"nu-complete snip args"
] {
  let stdin = $in
  if $version { return $SNIP_VERSION }
  let cmd = if $run { "run" } else { ascii-lower ($subcommand | default "ls" | str trim) }
  let rest = if $run and $subcommand != null { $args | prepend $subcommand } else { $args }
  let target = ($rest | get 0? | default "")
  if ($rest | length) > 1 or ($cmd in [ls source ""] and ($rest | is-not-empty)) {
    error make {msg: $"Unexpected arguments for snip ($cmd)"}
  }
  if $clipboard and $cmd != "paste" {
    error make {msg: "--clipboard is only available for paste and pick"}
  }
  if $cmd not-in [run prepare paste] and ($interactive or ($params | is-not-empty)) {
    error make {msg: "--params and --interactive require run, prepare, paste or pick"}
  }
  if $cmd in [ls source ""] and $source != "" {
    error make {msg: "Use snip ls | where source == <name> to filter sources"}
  }

  match $cmd {
    "run" => { $stdin | run-snippet $target --source $source --from-hash $from_hash --params $params --interactive=$interactive }
    "ls" | "" => { list-snippets "" $from_hash }
    "source" => { files source ls --from-hash $from_hash }
    "show" => { $stdin | show $target --source $source --from-hash $from_hash }
    "prepare" => { $stdin | prepare $target --source $source --from-hash $from_hash --params $params --interactive=$interactive }
    "paste" => { $stdin | paste $target --source $source --from-hash $from_hash --params $params --interactive=$interactive --clipboard=$clipboard }
    "params" => { error make {msg: "Use snip params add, ls or rm"} }
    _ => { error make {msg: $"Unknown snip subcommand '($cmd)'."} }
  }
}

export-env {
  history init-git-repo | ignore
}
