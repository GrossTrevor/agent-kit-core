. tests/lib.sh
. lib/clamp.sh
is "between the limits" "$(clamp 5 1 9)" "5"
is "below the low one" "$(clamp -3 1 9)" "1"
is "above the high one" "$(clamp 12 1 9)" "9"
is "at the low one" "$(clamp 1 1 9)" "1"
is "at the high one" "$(clamp 9 1 9)" "9"
is "just below" "$(clamp 0 1 9)" "1"
is "just above" "$(clamp 10 1 9)" "9"
is "negative limits" "$(clamp -20 -9 -1)" "-9"
is "both limits the same" "$(clamp 7 4 4)" "4"
is "negative, between the limits" "$(clamp -5 -9 -1)" "-5"
is "negative, above the high one" "$(clamp 3 -9 -1)" "-1"
is "more digits than the limits" "$(clamp 10 2 9)" "9"
is "more digits, between the limits" "$(clamp 10 2 30)" "10"
status() {  # status <n> <low> <high>
  clamp "$@" >/dev/null
  is "returns 0 for $*" "$?" "0"
}
status 5 1 9
status -3 1 9
status 12 1 9
status 1 1 9
status 9 1 9
status 0 1 9
status 10 1 9
status -20 -9 -1
status -5 -9 -1
status -9 -9 -1
status -1 -9 -1
status 3 -9 -1
status 7 4 4
status 1 4 4
status 4 4 4
exit "$failed"
