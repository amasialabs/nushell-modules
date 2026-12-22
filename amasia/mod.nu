# Amasia - main module

# Export snip submodule
export use snip

# Export remind submodule
export use remind

# Re-exporting a module does not run its export-env on every Nu version.
export-env {
  use snip/history.nu init-git-repo
  init-git-repo | ignore
}
