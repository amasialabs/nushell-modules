# Remind module for Nushell
# Send delayed notifications using background jobs
#
# ⚠️  EXPERIMENTAL: Uses Nushell's experimental `job spawn` feature.
# Recommended primarily for macOS with native notification support.
# Linux and other platforms may have limited notification capabilities.

const REMIND_VERSION = "0.1.1"

use ../compat.nu ascii-lower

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

# Parse time string (HH:MM) and calculate seconds until that time
def parse-time-of-day [time_str: string]: nothing -> int {
  let parts = ($time_str | split row ':')
  let hour = ($parts | get 0 | into int)
  let minute = ($parts | get 1 | into int)

  let now = (date now)
  let target = ($now | format date '%Y-%m-%d') ++ $' ($time_str):00'
  let target_date = ($target | into datetime)

  # If target time is in the past, add 1 day
  let target_final = (if ($target_date < $now) {
    $target_date + 1day
  } else {
    $target_date
  })

  ($target_final - $now) / 1sec | math round
}

# Send system notification (platform-specific)
def send-notification [message: string, title: string = "Reminder"] {
  let host = (sys host)
  let os = ($host | get name)
  let os_long = ($host | get long_os_version)

  if ($os == "Darwin") {
    # macOS - pass message/title as osascript argv rather than embedding
    # them into the AppleScript source, so quotes, backslashes, and any
    # future escape sequences can't break or inject the script.
    ^osascript -e "on run argv" -e "display notification (item 1 of argv) with title (item 2 of argv)" -e "end run" $message $title
  } else if ($os_long | str starts-with "Linux") {
    # Linux - try notify-send if available
    let has_notify = (which notify-send | is-not-empty)
    if $has_notify {
      try {
        ^notify-send $title $message
      } catch {
        # notify-send failed (no D-Bus/desktop), fallback to terminal
        print $"(ansi yellow_bold)($title)(ansi reset): ($message)"
      }
    } else {
      # No notify-send, use terminal
      print $"(ansi yellow_bold)($title)(ansi reset): ($message)"
    }
  } else {
    # Fallback: colored text
    print $"(ansi yellow_bold)($title)(ansi reset): ($message)"
  }
}


# Set a reminder after specified duration
export def --env in [
  time: string    # Time to wait (e.g., "5min", "1h", "30s")
  message: string # Reminder message
  --title: string = "Reminder" # Notification title
] {
  init-reminders

  let seconds = (parse-duration $time)
  let now = (date now)
  let trigger_at = ($now + ($seconds * 1sec))

  # Create reminder record
  let reminder_id = (if ($env.AMASIA_REMINDERS | is-empty) { 1 } else {
    ($env.AMASIA_REMINDERS | get id | math max) + 1
  })

  print $" Reminder set for ($time): ($message)"

  # Launch background job
  let duration = ($seconds * 1sec)
  let msg = $message
  let ttl = $title

  let job_id = (job spawn {||
    sleep $duration
    send-notification $msg $ttl
  })

  # Store reminder
  $env.AMASIA_REMINDERS = ($env.AMASIA_REMINDERS | append {
    id: $reminder_id
    type: "in"
    time: $time
    message: $message
    title: $title
    created_at: $now
    trigger_at: $trigger_at
    job_id: $job_id
  })
}

# Set a reminder at specific time
export def --env at [
  time: string    # Time in HH:MM format (e.g., "20:35")
  message: string # Reminder message
  --title: string = "Reminder" # Notification title
] {
  init-reminders

  let seconds = (parse-time-of-day $time)
  let now = (date now)
  let trigger_at = ($now + ($seconds * 1sec))

  # Create reminder record
  let reminder_id = (if ($env.AMASIA_REMINDERS | is-empty) { 1 } else {
    ($env.AMASIA_REMINDERS | get id | math max) + 1
  })

  print $" Reminder set for ($time): ($message)"

  # Launch background job
  let duration = ($seconds * 1sec)
  let msg = $message
  let ttl = $title

  let job_id = (job spawn {||
    sleep $duration
    send-notification $msg $ttl
  })

  # Store reminder
  $env.AMASIA_REMINDERS = ($env.AMASIA_REMINDERS | append {
    id: $reminder_id
    type: "at"
    time: $time
    message: $message
    title: $title
    created_at: $now
    trigger_at: $trigger_at
    job_id: $job_id
  })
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
