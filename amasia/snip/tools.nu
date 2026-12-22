# Only advertise executables that the caller can actually invoke with ^.
export def has-external [command: string] {
  which -a $command | where type == external | is-not-empty
}

export def clipboard-candidates [] {
  let platform = match $nu.os-info.name {
    macos => [pbcopy]
    windows => [clip.exe clip]
    _ => []
  }
  $platform | append [wl-copy xclip xsel] | where {|cmd| has-external $cmd }
}

export def copy-to-clipboard [text: string] {
  mut failure = "Clipboard copy skipped: no supported clipboard command found."
  for cmd in (clipboard-candidates) {
    let args = match $cmd {
      xclip => [--selection clipboard]
      xsel => [--clipboard --input]
      _ => []
    }
    let result = try {
      $text | ^$cmd ...$args | complete
    } catch {|err| {exit_code: 1 stderr: $err.msg} }
    if $result.exit_code == 0 { return true }
    $failure = $"Clipboard copy failed using ($cmd): ($result.stderr | str trim)"
  }
  print $failure
  false
}

# Return an index into the original records, never data parsed from display
# columns. fzf returns 130 on Esc and 1 when there is no match.
export def choose-option [labels: list<string> prompt: string header: string] {
  if ($labels | is-empty) { return null }
  if not (has-external fzf) { error make {msg: "fzf not found in PATH"} }
  let lines = ($labels | enumerate | each {|r|
    let label = ($r.item | str replace -ar '\r\n?|\n' ' ⏎ ' | str replace -a (char tab) " ")
    $"($r.index)\t($label)"
  })
  let result = ($lines | str join "\n"
    | ^fzf --delimiter "\t" --with-nth "2.." --layout=reverse --no-multi
      --height=40% --min-height=10 --prompt $prompt --header $header --bind "alt-s:toggle-sort"
    | complete)
  if $result.exit_code in [1 130] { return null }
  if $result.exit_code != 0 {
    error make {msg: $"fzf failed with exit code ($result.exit_code): ($result.stderr | str trim)"}
  }
  let selection = ($result.stdout | lines)
  if ($selection | is-empty) { return null }
  if ($selection | length) != 1 or $selection.0 not-in $lines {
    error make {msg: "Unexpected selection from fzf"}
  }
  $selection.0 | split row (char tab) | first | into int
}
