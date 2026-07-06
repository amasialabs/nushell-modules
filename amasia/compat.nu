# Compatibility helpers for Nushell version differences.

# ASCII-only lowercase. `str downcase` is deprecated in Nu 0.114 and its
# replacement `str lowercase` does not parse on older versions, so map
# A-Z by char code; non-ASCII characters pass through unchanged.
export def ascii-lower [value: string] {
  65..90 | reduce --fold $value {|code, acc|
    $acc | str replace --all (char --integer $code) (char --integer ($code + 32))
  }
}
