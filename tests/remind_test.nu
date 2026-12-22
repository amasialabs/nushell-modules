use std/assert
const repo_root = (path self ..)
let root = $env.AMASIA_TEST_ROOT
use ../amasia/remind
use ../amasia/remind/time.nu next-reminder-time
let test_dates = 'use ./amasia/remind/time.nu next-reminder-time
["2026-03-07 18:00:00" "2026-10-31 18:00:00" "2026-12-31 18:00:00" "2028-02-28 18:00:00" "2026-05-01 06:00:00"]
| each {|day| next-reminder-time ($day | into datetime) "07:30" | format date "%F %H:%M %:z" }
| to nuon'
cd $repo_root
for zone in [America/New_York Asia/Yerevan] {
  let result = with-env {TZ: $zone} { ^$nu.current-exe -n -c $test_dates | complete }
  if $result.exit_code != 0 { error make {msg: $result.stderr} }
  let values = ($result.stdout | from nuon)
  let offsets = if $zone == "America/New_York" { [-04:00 -05:00] } else { ["+04:00" "+04:00"] }
  assert equal $values.0 $"2026-03-08 07:30 ($offsets.0)"
  assert equal $values.1 $"2026-11-01 07:30 ($offsets.1)"
  assert ($values.2 | str starts-with "2027-01-01 07:30")
  assert ($values.3 | str starts-with "2028-02-29 07:30")
  assert ($values.4 | str starts-with "2026-05-01 07:30")
}
for bad in ["24:00" "11:61" "1" "12:00:01"] {
  assert error {|| next-reminder-time (date now) $bad }
}

let bin = ($root | path join tools)
mkdir $bin
$env.PATH = [$bin]
assert ((remind --version) =~ '^\d+\.\d+\.\d+')
assert error {|| remind in 12d invalid }
remind in 2MIN first
remind at 07:30 next --title Morning
assert equal $env.AMASIA_REMINDERS.id [1 2]
assert equal $env.AMASIA_REMINDERS.type [in at]
let first = $env.AMASIA_REMINDERS.0
assert equal ($first.trigger_at - $first.created_at) 2min
assert equal ($env.AMASIA_REMINDERS.1.trigger_at | format date "%H:%M") "07:30"

let notify = 'use ./amasia/remind
remind in 0s hello --title Custom
for n in 1..100 {
  sleep 30ms
  if (job list | is-empty) { break }
}'
let missing = (^$nu.current-exe -n -c $notify | complete)
assert ($missing.stdout | ansi strip | str contains "Custom: hello")
if $nu.os-info.name in ["macos" "linux"] {
  let name = if $nu.os-info.name == "macos" { "osascript" } else { "notify-send" }
  let script = ($bin | path join $name)
  $env.TEST_CALLED = ($root | path join called)
  '#!/bin/sh
echo "$@" > "$TEST_CALLED"
exit 1
' | save --raw $script
  ^/bin/chmod +x $script
  let failed = (^$nu.current-exe -n -c $notify | complete)
  assert equal $failed.exit_code 0
  assert ((open -r $env.TEST_CALLED) | str contains "Custom")
  assert ($failed.stdout | ansi strip | str contains "Custom: hello")
}
