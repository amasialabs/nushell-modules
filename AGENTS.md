# Repository Guidelines

## Project Structure & Module Organization
Amasia is distributed as plain .nu scripts. `amasia/mod.nu` re-exports `snip` and `remind`. Contributors typically load `use ./amasia/snip` to call `snip ...` directly. Inside `amasia/snip/`, `storage.nu` handles files and NUON validation, `catalog.nu` resolves names and indexes, and `history.nu` coordinates writes and Git snapshots. The CLI in `mod.nu` uses `editor.nu`, `files.nu`, `params.nu`, `runner.nu`, `completions.nu` and `conf.nu`. External tool selection lives in `tools.nu`. Keep helpers beside their callers and keep secrets out of IDE settings.

## Build, Test, and Development Commands
Use Nushell for development. The tested versions are 0.104.0, 0.117.0 and 0.118.0. Run the suite with `nu -n tests/run.nu`. For manual checks, set `AMASIA_NU_DATA_DIR` to a temporary directory before importing the module.
```
nu -c 'use ./amasia/snip; snip source new mypack'                # create a new source file
nu -c 'use ./amasia/snip; snip source ls'                        # list all source files
nu -c 'use ./amasia/snip; snip new greet "echo hi" --source mypack'
nu -c 'use ./amasia/snip; snip ls'                               # list merged snippets
nu -c 'use ./amasia/snip; snip run greet --source mypack'
nu -c 'use ./amasia/snip; snip rm greet --source mypack'
```
When touching persistence, sources are automatically discovered by scanning the directory. The default pack at `($nu.home-dir | path join ".amasia" "nushell" "data" "snip" "default.nuon")` will be recreated automatically if you remove it. All `.nuon` files in the snip directory are treated as sources.

## Coding Style & Naming Conventions
Follow two-space indentation, blank lines between defs, and trailing commas avoided. Functions and commands stay in kebab-case (`parse-target-args`) or quoted multi-word commands (`"source new"`). Keep exports explicit via `export use` and name new modules after their folder. Prefer descriptive `#` comments only where flow is non-obvious, mirroring the existing files.

## Testing Guidelines
Put regression cases in `tests/<feature>_test.nu`. Run them through `nu -n tests/run.nu`, which isolates HOME, snippet storage and Git configuration for every file. For a subset, run `nu -n tests/run.nu storage_test.nu history_test.nu`. Verify real interactive paths separately in a temporary profile and document manual checks in the PR description.

## Commit & Pull Request Guidelines
Follow Conventional Commits (`feat:`, `fix:`, `chore:`) with short, imperative subjects; add scope when helpful (`feat(snip):`). Include relevant module context in the body (e.g., `snip/runner`). Force-push only when cleaning up your own branch. Pull requests should describe motivation, outline command outputs observed in manual tests, flag changes to storage format, and link any issue or discussion. Attach before/after screenshots or transcript snippets when behaviour is user-facing.

## Configuration & Security Notes
Runtime state persists in `($nu.home-dir | path join ".amasia" "nushell" "data" "snip")` directory. The `default.nuon` bundle under this directory is safe to edit, but will regenerate if deleted. Snippet sources may contain secrets, so redact sensitive content in examples. Clipboard helpers shell out to system binaries; feature-detect new integrations instead of assuming availability, and guard platform checks with `which`.
