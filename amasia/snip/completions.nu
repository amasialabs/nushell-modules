use storage.nu [list-sources read-source]
use catalog.nu resolve-name
use params.nu [parse-placeholders parse-param-list serialize-param-string]

export def "nu-complete snip sources" [] {
  try { list-sources | get name } catch { [] }
}

# A broken file should not hide completions from healthy sources.
def names [source: string] {
  nu-complete snip sources | where {|s| $source == "" or $s == $source }
  | each {|s| try { (read-source $s).entries | each {|r| $r.name } } catch { [] } }
  | flatten | uniq | sort
}

def unquote [word: string] {
  if $word =~ '^".*"$' { return (try { $word | from nuon } catch { $word }) }
  if $word =~ "^'.*'$" or $word =~ '^\x60.*\x60$' { return ($word | str substring 1..-2) }
  $word
}

def arguments [buffer place] {
  # Newer shells pass the already tokenized command in place. Older ones
  # pass a cursor offset, so preserve quoted words when reading the buffer.
  let words = if ($place | describe) =~ '^record' {
    $place.command | skip 1
  } else {
    $buffer | str replace -r '^.*?\b(snip|main)\s+(?:params\s+(?:add|upsert|rm|ls)\s+)?' ''
    | parse --regex '("(?:\\.|[^"])*"|\x27[^\x27]*\x27|\x60[^\x60]*\x60|\S+)'
    | each {|token| $token.capture0 }
  }
  mut source = ""
  mut args = []
  mut flag = ""
  mut run = false
  for word in $words {
    if $flag != "" {
      if $flag == "--source" { $source = (unquote $word) }
      $flag = ""
    } else if $word in ["--source" "--from-hash" "--params"] {
      $flag = $word
    } else if ($word | str starts-with "--source=") {
      $source = (unquote ($word | str replace "--source=" ""))
    } else if $word in [-r --run] {
      $run = true
    } else if $word != "" and not ($word | str starts-with "-") {
      $args = ($args | append (unquote $word))
    }
  }
  {source: $source args: $args run: $run}
}

export def "nu-complete snip names" [buffer place] {
  let input = (arguments $buffer $place)
  names $input.source
}

export def "nu-complete snip command" [buffer place] {
  let input = (arguments $buffer $place)
  if $input.run { names $input.source } else {
    [ls show run new update rm rename paste prepare pick config history params source]
  }
}

export def "nu-complete snip args" [buffer place] {
  let input = (arguments $buffer $place)
  if $input.args.0? in [run show prepare paste] { names $input.source } else { [] }
}

def selected-entry [buffer place] {
  let input = (arguments $buffer $place)
  if ($input.args | is-empty) { return null }
  try { (resolve-name $input.args.0 $input.source).entry } catch { null }
}

export def "nu-complete snip names params" [buffer place] {
  let entry = (selected-entry $buffer $place)
  if $entry == null { return [] }
  (parse-placeholders $entry.commands).normal | each {|key| $"($key)=" }
}

export def "nu-complete snip params remove" [buffer place] {
  let entry = (selected-entry $buffer $place)
  if $entry == null { return [] }
  $entry.parameters? | default {} | transpose key options | each {|row|
    parse-param-list $row.options | each {|p|
      let value = (serialize-param-string {value: $p.value})
      $"($row.key)=($value)"
    }
  } | flatten
}
