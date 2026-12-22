# Remind module for Nushell
# Send delayed notifications using background jobs
#
# ⚠️  EXPERIMENTAL: Uses Nushell's experimental `job spawn` feature.
# Recommended primarily for macOS with native notification support.
# Linux and other platforms may have limited notification capabilities.

const REMIND_VERSION = "0.1.2"

use ../compat.nu ascii-lower
use time.nu next-reminder-time

# Initialize reminders storage
def --env init-reminders [] {
  if not ("AMASIA_REMINDERS" in $env) {
    $env.AMASIA_REMINDERS = []
  }
}

# Parse time string (5min, 1h, 30s) to seconds; bare numbers are seconds
def parse-duration [time: string]: nothing -> int {
  let normalized = (ascii-lower ($time | str trim))
  let parsed = ($normalized | parse --regex '^(?P<num>\d+)(?P<unit>secs|sec|s|mins|min|m|hrs|hr|h)?$')
  if ($parsed | is-empty) {
    error make { msg: $"Invalid duration '($time)'. Use forms like 30s, 5min, 2h." }
  }
  let num = ($parsed | first | get num | into int)
  let unit = ($parsed | first | get unit)
  if ($unit in ["h" "hr" "hrs"]) {
    $num * 3600
  } else if ($unit in ["m" "min" "mins"]) {
    $num * 60
  } else {
    $num
  }
}

# Notification arguments remain separate from the AppleScript source.
def send-notification [message: string title: string] {
  let result = try {
    if $nu.os-info.name == "macos" and (which -a osascript | where type == external | is-not-empty) {
      ^osascript -e "on run argv" -e "display notification (item 1 of argv) with title (item 2 of argv)" -e "end run" -- $message $title | complete
    } else if $nu.os-info.name == "linux" and (which -a notify-send | where type == external | is-not-empty) {
      ^notify-send -- $title $message | complete
    }
  } catch { null }
  if $result == null or $result.exit_code != 0 {
    print $"(ansi yellow_bold)($title)(ansi reset): ($message)"
  }
}

def --env schedule [kind: string time: string message: string title: string] {
  init-reminders
  let now = (date now)
  let trigger_at = if $kind == "in" {
    $now + ((parse-duration $time) * 1sec)
  } else {
    next-reminder-time $now $time
  }
  let duration = ($trigger_at - $now)
  let id = if ($env.AMASIA_REMINDERS | is-empty) { 1 } else {
    ($env.AMASIA_REMINDERS | get id | math max) + 1
  }
  let job_id = (job spawn {||
    sleep $duration
    send-notification $message $title
  })
  $env.AMASIA_REMINDERS = ($env.AMASIA_REMINDERS | append {
    id: $id
    type: $kind
    time: $time
    message: $message
    title: $title
    created_at: $now
    trigger_at: $trigger_at
    job_id: $job_id
  })
  print $" Reminder set for ($time): ($message)"
}

# Send a reminder after a duration.
export def --env in [
  time: string    # Delay, e.g. 5min, 1h or 30s
  message: string
  --title: string = "Reminder"
] {
  schedule "in" $time $message $title
}

# Send a reminder at a local clock time.
export def --env at [
  time: string    # Local time, e.g. 20:35
  message: string
  --title: string = "Reminder"
] {
  schedule "at" $time $message $title
}

# List all reminders (past and upcoming)
#
# ⚠️  EXPERIMENTAL: Uses Nushell's experimental `job spawn`.
# Recommended for macOS with native notifications.
#
# Usage:
#   remind in 5min "Coffee!"        # Set duration-based reminder
#   remind at 14:30 "Meeting"       # Set time-based reminder
#   remind                          # List all reminders
export def --env main [
  --version(-v)  # Show version
] {
  # Handle --version flag; return (rather than print) so scripts can
  # capture it: let v = (remind --version)
  if $version {
    return $REMIND_VERSION
  }

  init-reminders

  if ($env.AMASIA_REMINDERS | is-empty) {
    print "No reminders set."
    return
  }

  let now = (date now)

  # Split into past and upcoming based on trigger time
  let past = ($env.AMASIA_REMINDERS | where trigger_at < $now)
  let upcoming = ($env.AMASIA_REMINDERS | where trigger_at >= $now)

  if (not ($upcoming | is-empty)) {
    print $"(ansi green_bold)Upcoming reminders:(ansi reset)"
    $upcoming | sort-by trigger_at | select id type time message trigger_at | print
  }

  if (not ($past | is-empty)) {
    print $"\n(ansi default_dimmed)Past reminders:(ansi reset)"
    $past | sort-by trigger_at --reverse | select id type time message trigger_at | print
  }
}
