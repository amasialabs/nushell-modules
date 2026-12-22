# Amasia Nushell Modules

A collection of modules for [Nushell](https://www.nushell.sh/)

## Modules

- [**Snip**](#snip) — Snippet manager with Git-based version control
- [**Remind**](#remind) — Simple reminder system with job-based scheduling *(Experimental, macOS recommended)*

## Installation

The modules are tested on Nushell 0.104.0, 0.117.0 and 0.118.0. The installer requires Git. Run this command to install or update both modules.

```nu
# One-line install for all modules
http get https://raw.githubusercontent.com/amasialabs/nushell-modules/main/install.nu | nu -c $in
```

Restart Nushell after installation. Alternatively, run the `source` line printed by the installer as a separate command in your current shell. The generated config already loads both modules.

```nu
# Verify installation
snip --version
remind --version
```

Updating requires a clean `main` checkout in `~/.amasia/nushell/modules` with the expected origin. The installer uses a fast-forward merge and stops if there are local changes or divergent commits. It preserves customized settings in `~/.amasia/nushell/config.nu`.

### Upgrading to Nushell 0.118

Ordinary snippet files need no conversion. Snip runs your commands with the current Nu executable, so check stored commands against the [0.118.0 release notes](https://www.nushell.sh/blog/2026-12-19-nushell_v0_118_0.html). In 0.118, `3..1` is empty. Use `1..3 | reverse` for a countdown. CSV and TSV columns now default to strings. Convert numeric columns explicitly if you use them for sorting or arithmetic.

### Testing a checkout

Run `nu -n tests/run.nu` from the project root with Git available. Each file runs in its own temporary home and data directory. The installer tests clone a local fixture. Clipboard and notification tests use temporary executables. To run a subset, pass file names, for example `nu -n tests/run.nu history_test.nu params_test.nu`.

---

# Snip

A simple snippet manager for [Nushell](https://www.nushell.sh/) that helps you organize and run reusable commands with Git-based version control.

https://github.com/user-attachments/assets/be3860d3-949f-4b6c-a778-de2ff3453497

## Features

- **Organize snippets** in multiple source files
- **Run instantly** — execute snippets immediately
- **Quick access** by name or index
- **Smart clipboard** integration
- **Git history** tracking with time-travel support
- **Pipe-friendly** — works with stdin/stdout
- **Multiple sources** for different contexts
- **Interactive selection** with fzf support

## Quick Start

The installer defines `snipx` for quick access if that name is available. For a manual checkout, run `use ./amasia/snip` and optionally `alias snipx = snip pick -r` from the repository root.

### Your First Snippet

```nu
# Create a snippet
snip new hello "echo 'Hello, Nushell!'"
# Output: Added snippet 'hello' to source 'default'

# Run it
snip run hello
# Output: Hello, Nushell!

# List all snippets
snip ls
╭───┬─────────────┬─────────┬────────────────────────────╮
│ # │ name        │ source  │ commands                   │
├───┼─────────────┼─────────┼────────────────────────────┤
│ 0 │ hello-world │ default │ ["print 'Hello, world!'"]  │
│ 1 │ hello       │ default │ ["echo 'Hello, Nushell!'"] │
╰───┴─────────────┴─────────┴────────────────────────────╯
```

## Core Commands

### Managing Snippets

```nu
# Create snippets with multiple commands
snip new deploy --description "Deploy the application" [
  "git pull"
  "npm install"
  "npm run build"
]

# Update existing snippet
snip update deploy ["git pull" "npm run deploy"]

# Also supports positional commands (single or multiple)
snip new quick-one "echo test"
snip update quick-one "echo updated"
snip new chain "echo a" "echo b"
snip new deploy2 ["git pull" "npm install" "npm run build"]

# Remove snippet(s)
snip rm deploy
snip rm hello docker-active

# Batch remove with pipe
["old-snippet1" "old-snippet2"] | snip rm
```

Note: flags (e.g., `--source`, `--description`) can be placed before or after positional commands; both forms work:

```nu
snip new demo --source work "echo hi"

# Or
snip new demo "echo hi" --source work

snip update demo --source work "echo hi"
snip update demo "echo hi" --source work
```

### Running & Using Snippets

```nu
# Run by name
snip run deploy

# Run using shorthand -r flag
snip -r deploy

# Run by index (from snip ls output)
snip run 0
snip -r 0

# Show snippet details
snip show deploy
╭───────────────┬──────────────────────────────────────╮
│ Name          │ deploy                               │
│ Description   │ Deploy the application               │
│ Command       │ git pull                             │
│               │ npm install                          │
│               │ npm run build                        │
│ Source        │ default                              │
╰───────────────┴──────────────────────────────────────╯

# Paste to command line
snip paste deploy         # → command line buffer
snip paste deploy -c       # → clipboard only

# Interactive selection with fzf (requires fzf installed)
snip pick                              # paste selected commands into the REPL
snip pick -c                           # select and copy to clipboard
snip pick -r                           # select and run immediately
snip pick --source work                # select only from a specific source
snip | where source == "work" | snip pick  # filter then select

# Quick interactive run (alias installed automatically)
snipx                                  # alias for snip pick -r
```

A name takes precedence over a zero-based row index from the full `snip ls` table. Only decimal digits can select a row. Use `--source` to require an exact source match, including for an index. For names starting with a dash, use `snip run "-example"` or, on recent Nu versions, `snip run -- -example`.

An empty list piped to `snip pick` does nothing. Pressing Esc in either fzf menu cancels the operation and returns control to the caller. If no entry matches, the menu also returns without running a command.

### Working with Sources

Sources let you organize snippets by context (work, personal, project-specific):

```nu
# Create a new source
snip source new pet-project

# Add snippet to specific source
snip new ssh-myserver --source pet-project "ssh user@prod.example.com"

# List sources
snip source ls
snip source                 # sugar for `source ls`
snip source --from-hash <h> # sugar for `source ls --from-hash <h>`
╭───┬─────────╮
│ # │ source  │
├───┼─────────┤
│ 0 │ default │
│ 1 │ work    │
╰───┴─────────╯

# Remove source (cannot remove default)
snip source rm pet-project
```

## Advanced Usage

### Parameterized Snippets

Add dynamic parameters to your snippets for flexible reuse:

```bash
# Create a snippet with parameters (use triple braces {{{param}}})
snip new svc-logs "journalctl -fu {{{service}}} -q -o cat | grep -v '^'"
snip new docker-ps "docker ps -a --format 'table {{.Names}}\t{{.Status}}' | grep {{{status}}}"

# Add parameter values (stored for quick selection)
snip params add svc-logs service=web-server service=api-gateway service=auth-service
snip params add docker-ps status=Running status=Exited

# Add parameter values with descriptions (shown in fzf selection)
snip new get-ssh-key "{{{key}}}"
snip new deploy-env "print {{{env}}}"
snip params add get-ssh-key key=id_ed25519#"Main SSH key" key=id_rsa#"Backup key"
snip params add deploy-env env=production#"Live environment" env=staging#"Test environment"

# Escape a literal # in a value. Later # characters belong to the description.
snip params add deploy-env 'env=test\#2#Ticket #123'
snip params rm deploy-env 'env=test\#2' --yes

# View stored parameters
snip params ls svc-logs
# Output:
#  parameter │ values
# ───────────┼────────────────────────────────────────────
#  service   │ ╭───┬──────────────┬─────────────╮
#            │ │ # │    value     │ description │
#            │ ├───┼──────────────┼─────────────┤
#            │ │ 0 │ web-server   │             │
#            │ │ 1 │ api-gateway  │             │
#            │ │ 2 │ auth-service │             │
#            │ ╰───┴──────────────┴─────────────╯

snip params ls get-ssh-key
# Output:
#  parameter │ values
# ───────────┼────────────────────────────────────────────
#  key       │ ╭───┬─────────────┬──────────────╮
#            │ │ # │    value    │ description  │
#            │ ├───┼─────────────┼──────────────┤
#            │ │ 0 │ id_ed25519  │ Main SSH key │
#            │ │ 1 │ id_rsa      │ Backup key   │
#            │ ╰───┴─────────────┴──────────────╯

# Run snippet - fzf will prompt for parameter selection
snip run svc-logs
# → Shows fzf menu with: web-server, api-gateway, auth-service

# Force interactive selection even when parameters are stored
snip run svc-logs -i
snip paste docker-ps -i

# Supply values directly, including when stdin is not a terminal
snip run svc-logs --params {service: api-gateway}
snip -r svc-logs --params {service: web-server}
snip prepare svc-logs --params {service: auth-service}

# Remove specific parameter values
snip params rm svc-logs service=web-server
snip params rm svc-logs service=api-gateway service=auth-service

# Remove entire parameter
snip params rm docker-ps status

# Cancel selection - press ESC in fzf to silently cancel the operation
```

**Why triple braces `{{{param}}}`?**
- Avoids conflicts with docker format strings like `{{.Names}}`
- Clear distinction from template syntax

**Interactive-only parameters with `:i` modifier:**

Use `:i` for keys that must never use stored options. If a key occurs with and without `:i`, both occurrences use the same interactive value. An explicit `--params` entry takes precedence over prompting, including with `-i`.

```bash
# Create snippet with interactive-only parameter
snip new docker-exec "docker exec -it {{{container}}} {{{command:i}}}"

# Add stored values for container
snip params add docker-exec container=web-app container=db-server

# Try to add values for interactive parameter - will error
snip params add docker-exec command=/bin/bash
# Error: Cannot add values for interactive parameters: command

# Run snippet - 'container' uses fzf, 'command' always prompts for input
snip run docker-exec
```

**When to use `:i` modifier:**
- One-time values that vary each time (like commit messages, search queries)
- Dynamic input that depends on context (like timestamps, custom flags)
- Values that shouldn't be stored or persisted between runs

**Parameter workflow:**
1. Create snippet with `{{{param}}}` or `{{{param:i}}}` placeholders
2. Add parameter values with `snip params add name key=value` (only for non-`:i` params)
3. Supply values with `--params` or choose them interactively. Use `-i` to skip stored options for any missing keys.
4. Press Esc in fzf to cancel or select a value to continue.

**Passing data to commands**

Snip substitutes each placeholder in the original template once. A value containing `{{{other}}}` stays unchanged. Values are inserted as literal **Nu source code**, so only run templates and substitutions you trust. To pass a string containing spaces or quotes as a single argument, serialize the value with `to nuon` and use a standalone, unquoted placeholder.

```nu
snip new welcome 'print {{{person}}}'
let person = 'Jane "JJ" Doe'
snip run welcome --params {person: ($person | to nuon)}
```

### Composing Snippets

Use `snip prepare` to get snippet commands as text (with parameters already substituted), enabling composition of multiple snippets:

```bash
# Create some simple snippets
snip new greet "print 'Hello'"
snip new bye "print 'Goodbye'"

# Get snippet command as string
snip prepare greet
# Output: print 'Hello'

# Create composite snippet that calls other snippets dynamically
snip new multi-cmd 'use amasia/snip; [(snip prepare greet) (snip prepare bye)] | str join " ; " | nu -c $in'

# Run it - each prepare call fetches the latest snippet
snip run multi-cmd
# Output:
# Hello
# Goodbye

# Or compose on the fly
nu -c $"(snip prepare greet) ; (snip prepare bye)"
```

**Real-world example - composing SSH connection with parameters:**

```bash
# Create reusable snippets with parameters
snip new get-login-server "{{{login@server}}}"
snip new get-ssh-key "{{{key}}}"
snip new copy-pass "pass -c {{{pass-path}}}"

# Add parameter values
snip params add get-login-server login@server=user@prod.example.com login@server=admin@10.0.0.1
snip params add get-ssh-key key=id_ed25519 key=id_rsa
snip params add copy-pass pass-path=servers/production pass-path=servers/staging

# Simple composition - run one snippet, prepare another
r#'use amasia/snip; let server = (snip prepare get-login-server); if $server != null { et $server }'# | snip new ssh-et

# copy-pass uses run. get-login-server uses prepare to return text.
snip run copy-pass
snip run ssh-et

# Complex composition - combine multiple snippets with variables
r#'use amasia/snip; let sshkey = (snip prepare get-ssh-key); let server = (snip prepare get-login-server); if $sshkey != null and $server != null { et --ssh-option=$"IdentityFile=~/.ssh/($sshkey)" $server }'# | snip new ssh-et-key

# Now run - parameters are selected interactively via fzf
snip run ssh-et-key

# Advanced composition with conditional logic, timing, and null handling
r#'timeit {
  use amasia/snip;
  let sshkey = (snip prepare get-ssh-key);
  let loginServer = (snip prepare get-login-server);
  if $loginServer != null and $sshkey != null {
    et --ssh-option=$"IdentityFile=~/.ssh/($sshkey)" ($loginServer)
  } else if $loginServer != null {
    et $loginServer
  }
}'# | snip new ssh-et-all

# Cancel key selection to connect without a custom key.
# Cancel server selection to skip the connection entirely.
snip run ssh-et-all
```

**Use cases:**
- Chain multiple snippets into workflows
- Build complex commands from reusable pieces
- Create meta-snippets that compose other snippets
- Parameters are resolved at runtime for each snippet
- Reuse common configuration fragments (servers, keys, paths)

### Pipe Support

All commands work with pipes for powerful workflows:

```bash
# Create snippet from a docker command
"docker ps -a --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}' | grep -v Exited" | snip new docker-active

# Create from history
history | last 5 | get command | snip new recent-commands

# Run snippet from selection
snip | where source == "work" | get name | first | snip run

# Update snippet from command output
history | last 10 | get command | str join "\n" | snip update daily-workflow

# Interactive selection (with fzf)
snip ls | get name | str join (char nl) | fzf | snip run

# Batch operations
snip rm old-snippet1 old-snippet2 old-snippet3
["old-snippet1" "old-snippet2" "old-snippet3"] | snip rm

# Filter and process
snip ls | where name =~ "deploy" | each {|s| snip show $s.name }
```

### Git History

When Git is available, Snip creates a local repository and commits only the source files changed by each command. Unrelated staged files remain staged. A staged edit to a selected source blocks the write. Git history includes old commands and stored parameter values, even after removal. Keep secrets out of snippet files.

```bash
# View history
snip history
╭───┬─────────┬───────────────────────────┬────────────────────────────╮
│ # │  hash   │           date            │         message            │
├───┼─────────┼───────────────────────────┼────────────────────────────┤
│ 0 │ a3c4d5f │ 2025-09-24 15:30:00 +0400 │ Update snippet: deploy     │
│ 1 │ b2e3f6a │ 2025-09-24 15:25:00 +0400 │ Add snippet: deploy in     │
│   │         │                           │ default                    │
│ 2 │ c1d2e3f │ 2025-09-24 15:20:00 +0400 │ Initial commit: existing   │
│   │         │                           │ snippets                   │
╰───┴─────────┴───────────────────────────┴────────────────────────────╯

# Limit history output
snip history --limit 10

# Historical rows carry a resolved from_hash for selection and execution
snip ls --from-hash HEAD~1 | snip pick -r

# Run a snippet as it was at a specific commit
snip run deploy --from-hash HEAD~1

# Show snippet details from history
snip show deploy --from-hash c1d2e3f

# Paste a historical snippet
snip paste ssh-prod --from-hash a3c4d5f -c

# View sources at a specific commit
snip source ls --from-hash b2e3f6g
snip source --from-hash b2e3f6g   # sugar

# Revert all snippets to a previous state
snip history revert a3c4d5f
# Output: Reverted snippets to commit a3c4d5f

# Revert with custom message
snip history revert a3c4d5f --message "Restore working deployment scripts"
```

`snip history revert` creates a new commit after checking the entire snapshot. First commit or move any modified, staged, untracked or ignored source files. A dirty source, invalid snapshot or symbolic link blocks restoration. Restoring an identical snapshot leaves the files and Git history unchanged.

Git may hide local edits to paths marked `assume-unchanged` or `skip-worktree`. Snip refuses to write those paths. Use `git -C (snip config | get paths.snip_dir) ls-files -v` to inspect their flags.

### Configuration

- Override data directory with `AMASIA_NU_DATA_DIR` (default is `~/.amasia/nushell/data`). Useful for testing or portable setups.

```bash
$env.AMASIA_NU_DATA_DIR = "/tmp/amasia-nu"
use amasia/snip
snip ls
```

## Command Reference

### Snippet Commands

| Command               | Description                              | Example                                  |
|-----------------------|------------------------------------------|------------------------------------------|
| *`snipx`*             | *Quick interactive run (alias)*          | *`snipx` (same as `snip pick -r`)*       |
| `snip ls`             | List all snippets                        | `snip ls`                                |
| `snip new`            | Create new snippet                       | `snip new test "echo test"`              |
| `snip update`         | Update snippet                           | `snip update test "echo updated"`        |
| `snip rm`             | Remove snippet(s)                        | `snip rm a b` or `["a", "b"] \| snip rm` |
| `snip rename`         | Rename a snippet                         | `snip rename old-name new-name --yes`    |
| `snip run`            | Execute snippet                          | `snip run test` or `snip -r test`        |
| `snip show`           | Show snippet details                     | `snip show test`                         |
| `snip paste`          | Paste to buffer/clipboard                | `snip paste test -c`                     |
| `snip prepare`        | Get snippet as text (params substituted) | `snip prepare test`                      |
| `snip pick`           | Interactive snippet selection            | `snip pick -r` or `snip pick -c`         |
| `snip params add`     | Add parameter values to snippet          | `snip params add test env=dev env=prod`  |
| `snip params ls`      | List snippet parameters                  | `snip params ls test`                    |
| `snip params rm`      | Remove parameter values                  | `snip params rm test env=dev`            |
| `snip config`         | Show configuration                       | `snip config`                            |
| `snip history`        | Show Git history                         | `snip history --limit 20`                |
| `snip history revert` | Revert to commit                         | `snip history revert a3c4d5f`            |

### Source Commands

| Command           | Description   | Example                    |
|-------------------|---------------|----------------------------|
| `snip source ls`  | List sources  | `snip source ls`           |
| `snip source new` | Create source | `snip source new personal` |
| `snip source rm`  | Remove source | `snip source rm personal`  |

### Command Flags

- `--run / -r` - Shorthand for run subcommand (global flag, e.g., `snip -r deploy`)
- `--source <name>` - Require a source for new, update, rename, rm, run, show, prepare, paste, pick or params
- Flags may appear before or after positional commands (Nushell parses flags anywhere), e.g., `snip new demo --source work "echo hi"` or `snip new demo "echo hi" --source work`.
- `--description <text>` - Add description (for new, update)
- `--clipboard / -c` - Copy to clipboard (for paste, pick)
- `--run / -r` - Run snippet immediately (for pick subcommand)
- `--params <record>` - Provide placeholder values for run, prepare, paste or pick
- `--interactive / -i` - Skip stored options for missing values in run, prepare, paste or pick
- `--limit <n>` - Limit output rows (for history)
- `--from-hash <hash>` - Load a Git revision for ls, show, run, prepare, paste or source ls

## Tips & Tricks

### 1. Quick Command Capture
```bash
# Save last command as snippet
history | last 1 | get command | snip new last-cmd
```

### 2. Project-Specific Snippets
```bash
# Create project source
snip source new myproject

# Add project commands
snip new test --source myproject "cargo test"
snip new build --source myproject "cargo build --release"
```

### 3. Multi-Command Workflows

`snip run` starts a separate Nu process for each command in a list and stops on failure. Variables, imports and changes of directory do not carry over between processes. Both `const NU_LIB_DIRS` at import time and the current `$env.NU_LIB_DIRS` contribute to the child library path.

```nu
# These commands are independent.
snip new checks ["cargo fmt --check" "cargo test"]

# Keep dependent statements together in a single command.
snip new project-name 'let project = ($env.PWD | path basename); print $project'
```

### 4. Filter and Execute
```bash
# Run all test-related snippets
snip ls | where name =~ "test" | each { |it| snip run $it.name --source $it.source }

# Choose one work snippet to copy
snip ls | where source == "work" | snip pick -c
```

## Data Storage

All snippet data is stored in:
```
~/.amasia/nushell/data/snip/
├── .git/           # Git history
├── default.nuon    # Default snippets
├── work.nuon       # Work snippets (example)
└── *.nuon          # Other source files
```

Each source is a regular file containing a NUON list. Empty and whitespace-only files represent empty lists. A snippet needs a nonempty name and a list of command strings. Within a source, names must be unique after trimming. Unknown fields are preserved when editing. Source filenames are case-sensitive in the CLI, even on a case-insensitive filesystem.

Writers use a short-lived `.snip.lock` directory and check the original contents again after any prompt. If another writer changed the file, refresh the list and retry. If an interrupted writer left a lock, verify no writes are in progress before removing the empty lock directory.

## Troubleshooting

### Common Issues

1. **Module is not found after installation**
   ```bash
   # Ensure the module is in the right path
   ls ~/.amasia/nushell/modules/amasia/snip/

   # Reload your config
   source $nu.config-path
   ```

2. **Git history is not working**
   ```bash
   snip config | get git
   git -C (snip config | get paths.snip_dir) status --short --ignored
   ```

3. **Clipboard paste is not working**
   - **macOS**: Ensure `pbcopy` is available
   - **Linux**: Install `xclip` or `wl-clipboard`
   - **Windows**: Snip looks for `clip.exe` or an external `clip`

4. **Snippet with spaces in commands**
   ```bash
   # Use list syntax for complex commands
   snip new backup [
     "tar -czf backup.tar.gz ."
     "mv backup.tar.gz ~/backups/"
   ]
   ```

## Why Git History?

The local Git repository lets you inspect recent changes and restore a deleted or modified snippet. Keep an independent backup of the directory, including any uncommitted changes. Review the full history for private data before sharing a repository.

```bash
# View what changed recently
snip history --limit 5
```

---

# Remind

A simple reminder system for [Nushell](https://www.nushell.sh/) using background jobs for delayed notifications.

> **⚠️ Experimental Feature**: This module uses Nushell's experimental `job spawn` feature. Recommended primarily for macOS with native notification support. Linux and other platforms may have limited notification capabilities.

## Features

- **Set reminders** by duration or specific time
- **Background jobs** — non-blocking execution
- **Session storage** — reminders persist until shell exit
- **System notifications** — macOS, Linux with fallback
- **View history** — upcoming and past reminders

## Quick Start

```bash
use amasia/remind

# Set reminder in seconds/minutes/hours
remind in 3min "Coffee is on the stove!"
remind in 25min "Daily standup meeting"
remind in 2h "Take a break!"

# Set reminders for specific times
remind at 12:30 "Lunch break"

# With custom title
remind at 12:00 "Lunch time - step away!" --title "Break"

# List all reminders
remind

# Output example:
# Upcoming reminders:
#  #   id   type   time      message          trigger_at
#  0    3   at     20:45   Tea                in 2 minutes
#  1    4   at     20:46   Tea recheck        in 3 minutes
#
# Past reminders:
#  #   id   type   time      message          trigger_at
#  0    2   in     10s    Coffee again!!      2 minutes ago
#  1    1   in     10s    Coffee!!            4 minutes ago
```

## How Notifications Work

`remind at` uses the requested local time on the next applicable calendar date, including across changes of UTC offset. `remind in` waits for a fixed duration. The shell must stay open for the background job to run.

On macOS the module uses `osascript`. On Linux it tries `notify-send`. If the utility is missing or exits unsuccessfully, the job prints the title and message in the terminal.
```
Reminder: Zoom call!
```
---

## License

MIT
