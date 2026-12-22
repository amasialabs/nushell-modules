# Pick a calendar date first. Adding 24 hours to a local timestamp shifts the
# clock time when the UTC offset changes between today and tomorrow.
export def next-reminder-time [now: datetime time: string] {
  if $time !~ '^([01]?[0-9]|2[0-3]):[0-5][0-9]$' {
    error make {msg: $"Invalid time '($time)'. Use HH:MM in local time."}
  }
  let clock = ($time | fill --alignment right --character "0" --width 5)
  let day = ($now | format date "%F")
  let today = ($"($day) ($clock):00" | into datetime)
  if $today >= $now { return $today }

  # UTC is used only for advancing the date, never for the local trigger.
  let calendar = ($"($day)T00:00:00Z" | into datetime)
  let tomorrow = ($calendar + 1day | format date "%F")
  $"($tomorrow) ($clock):00" | into datetime
}
