# Git history is optional. Keep each edit, its rollback and its commit under
# the same writer lock, and leave unrelated worktree and index entries alone.
use storage.nu [
  snip-dir snip-source-path ensure-snip-paths list-sources source-stem
  with-snip-lock read-source-text check-source-version replace-source parse-source
]

use tools.nu has-external

def git-output [args: list<string>] {
  # Git hooks can export a different worktree, index or object database.
  # These variables override -C, even for init and config.
  hide-env -i GIT_DIR GIT_COMMON_DIR GIT_INDEX_FILE GIT_WORK_TREE GIT_OBJECT_DIRECTORY GIT_NAMESPACE
  let result = (^git -C (snip-dir) ...$args | complete)
  if $result.exit_code != 0 {
    error make {msg: $"Git failed: ($result.stderr | str trim) ($result.stdout | str trim)"}
  }
  $result.stdout
}

def git-paths [args: list<string> files: list<string>] {
  git-output [--literal-pathspecs ...$args -- ...$files]
}

def require-repo [] {
  if not (has-external git) { error make {msg: "Git is not available"} }
  if not (snip-dir | path join .git | path exists) {
    error make {msg: "Snippet history has not been initialized"}
  }
}

export def current-head [] {
  git-output [rev-parse --short HEAD] | str trim
}

export def init-git-repo [] {
  let dir = (ensure-snip-paths | get snip_dir)
  if not (has-external git) { return false }
  let repo = ($dir | path join .git)
  if not ($repo | path exists) {
    with-snip-lock {||
      if not ($repo | path exists) {
        git-output [init --quiet] | ignore
        git-output [config user.name snip-history] | ignore
        git-output [config user.email snip@local] | ignore
        git-output [config core.autocrlf "false"] | ignore
        let files = (list-sources | each {|s| $"($s.name).nuon" })
        let tracked = (git-paths [ls-files --others --exclude-standard -z] $files
          | split row (char nul) | where $it != "")
        if ($tracked | is-not-empty) {
          git-paths [add] $tracked | ignore
          git-paths [commit --quiet --only -m "Initial commit: existing snippets"] $tracked | ignore
        }
      }
    }
  }
  true
}

def commit-files [message: string files: list<string>] {
  # An untracked file removed by 'source rm' has no path in the index.
  let paths = (git-paths [ls-files --cached --others -z] $files
    | split row (char nul) | where $it != "" | uniq)
  if ($paths | is-empty) { return }
  try {
    git-paths [add -A] $paths | ignore
    if (git-paths [diff --cached --name-only -z] $paths | is-not-empty) {
      git-paths [commit --quiet --only -m $message] $paths | ignore
    }
  } catch {|err|
    # All selected paths had a clean index before the edit.
    git-paths [reset --quiet --no-refresh] $paths | ignore
    error make $err
  }
}

def apply-changes [message: string changes: list<record> git_enabled: bool] {
  # Check the entire batch before moving the first file, then check each
  # path again at replacement time in case an external editor touched it.
  for change in $changes { check-source-version $change.path $change.before }
  let edits = ($changes | where {|c| $c.before != $c.after })
  if ($edits | is-empty) { return }
  let files = ($edits | each {|c| $c.path | path basename })
  if $git_enabled {
    # 'status' can hide edits to assume-unchanged and skip-worktree paths.
    let hidden = (git-paths [ls-files -v -z] $files | split row (char nul) | where $it =~ '^[a-zS] ')
    if ($hidden | is-not-empty) {
      error make {msg: $"Check assume-unchanged or skip-worktree on snippet files: ($hidden | str join ', ')"}
    }
    let staged = (git-paths [diff --cached --name-only -z] $files)
    if ($staged | is-not-empty) {
      error make {msg: $"Commit or unstage changes first: ($staged | split row (char nul) | str join ' ')"}
    }
  }
  mut applied = []
  let failure = try {
    for edit in $edits {
      replace-source $edit.path $edit.before $edit.after
      $applied = ($applied | append $edit)
    }
    if $git_enabled { commit-files $message $files }
    null
  } catch {|err| $err }
  if $failure != null {
    let failures = ($applied | reverse | each {|edit|
      try { replace-source $edit.path $edit.after $edit.before } catch {|restore| $restore.msg }
    })
    if ($failures | is-not-empty) {
      error make {msg: $"($failure.msg). Rollback failed: ($failures | str join ', ')"}
    }
    error make $failure
  }
}

export def commit-changes [message: string changes: list<record>] {
  let enabled = (init-git-repo)
  with-snip-lock {|| apply-changes $message $changes $enabled }
}

export def make-commit-message [action: string name: string source: string = ""] {
  if ($source | is-empty) { $"($action): ($name)" } else { $"($action): ($name) in ($source)" }
}

export def get-history [--limit: int = 20] {
  require-repo
  git-output [log -n ($limit | into string) "--pretty=format:%h%x09%ai%x09%s"]
  | lines
  | parse --regex '^(?<hash>[^\t]+)\t(?<date>[^\t]+)\t(?<message>.*)$'
}

def resolve-commit [hash: string] {
  require-repo
  git-output [rev-parse --verify --end-of-options $"($hash)^{commit}"] | str trim
}

export def show-commit [hash: string] {
  git-output [show (resolve-commit $hash)]
}

# Resolve moving refs once. NUL-delimited tree entries preserve non-ASCII
# filenames, whitespace and punctuation regardless of core.quotePath.
export def get-sources-at-commit [hash: string --strict] {
  let commit = (resolve-commit $hash)
  git-output [ls-tree -z $commit]
  | split row (char nul)
  | where $it != ""
  | each {|line|
    let entry = ($line | parse --regex '(?s)^(?<mode>\d+) \S+ (?<oid>[0-9a-f]+)\t(?<file>.*)$' | first)
    let name = (source-stem $entry.file)
    if $name != null {
      if $entry.mode in ["100644" "100755"] {
        {name: $name is_default: ($name == "default") oid: $entry.oid commit: $commit}
      } else if $strict {
        error make {msg: $"Refusing to restore non-regular source ($entry.file)"}
      }
    }
  }
  | sort-by name
}

export def read-at-commit [file: record] {
  let raw = (git-output [cat-file blob $file.oid])
  let location = $"($file.commit):($file.name).nuon"
  let entries = (parse-source $raw $file.name $location)
  {name: $file.name path: $location raw: $raw entries: $entries commit: $file.commit}
}

def restore-snapshot [hash: string message: string] {
  let dir = (snip-dir)
  let target = (get-sources-at-commit $hash --strict | each {|file| read-at-commit $file })
  let names = ($target | each {|s| $s.name })
  if "default" not-in $names { error make {msg: "Snapshot has no default.nuon"} }
  let current = (ls -a $dir | each {|f| source-stem ($f.name | path basename) })
  let changes = ($current | append $names | uniq | each {|name|
    let path = (snip-source-path $name)
    let before = (read-source-text $path)
    let after = ($target | where name == $name | get 0?.raw?)
    {path: $path before: $before after: $after}
  } | where {|c| $c.before != $c.after })
  let status = (git-output [status --porcelain -z --ignored --no-renames --untracked-files=all -- ":(top,glob)*.nuon"]
    | split row (char nul) | where $it != "")
  if ($status | is-not-empty) {
    error make {msg: $"Refusing to overwrite local snippet changes: ($status | str join ', ')"}
  }
  if ($changes | is-empty) {
    print $"No changes needed - already at commit ($hash)"
    return
  }
  let msg = if ($message | is-empty) { $"Revert snippets to commit ($hash)" } else { $message }
  apply-changes $msg $changes true
  print $"Reverted snippets to commit ($hash)"
}

export def revert-to-commit [hash: string --message: string = ""] {
  require-repo
  with-snip-lock {|| restore-snapshot $hash $message }
}
