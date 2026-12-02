# SPDX-License-Identifier: MIT
#
# The token numbers of one Claude Code session from the lines of its
# transcript (a .jsonl file: one JSON object on each line). The rules:
#
#   - A line counts only when it is an entry of the assistant
#     ("type":"assistant") and its message has a usage object.
#   - The context of now is the sum input_tokens + cache_read_input_tokens
#     + cache_creation_input_tokens + output_tokens of the last such entry
#     with a sum above zero.
#   - The output of the day is the sum of output_tokens of the entries at
#     or after the start of the day. The parts of one message share one
#     id and one usage, so each message id counts one time, with its
#     largest output_tokens.
#
# The reader takes the usage object by its braces and its numbers by name,
# so it needs no JSON library and runs in each tclsh. A key in a string
# of JSON has escaped quotes (\"usage\"), so text in a message never
# matches. No proc here opens a file or reads a clock: the start of the
# day comes in as an ISO 8601 time in UTC, and the times of the
# transcript compare as text.

namespace eval hangar::tokens {
    namespace export entry summary json short actual
    variable FIELDS {input_tokens cache_read_input_tokens cache_creation_input_tokens output_tokens}
}

# The usage of one line: a dict of id, at (the time), and the four
# numbers of FIELDS, or "" when the line has no usage of the assistant.
proc hangar::tokens::entry {line} {
    variable FIELDS
    if {[string first {"type":"assistant"} $line] < 0} { return "" }
    set m [string first "\"message\":\{" $line]
    if {$m < 0} { return "" }
    set u [string first "\"usage\":\{" $line $m]
    if {$u < 0} { return "" }
    # The usage object: from its brace to the brace that closes it.
    set start [expr {$u + 8}]
    set depth 0
    set end -1
    set n [string length $line]
    for {set i $start} {$i < $n} {incr i} {
        set ch [string index $line $i]
        if {$ch eq "\{"} { incr depth } elseif {$ch eq "\}"} { incr depth -1; if {$depth == 0} { set end $i; break } }
    }
    if {$end < 0} { return "" }
    set usage [string range $line $start $end]
    set out [dict create id "" at ""]
    foreach f $FIELDS {
        # Only the keys at the top of the usage object: a nested object
        # comes after them and has other names.
        dict set out $f [expr {[regexp "\"$f\":(\[0-9\]+)" $usage -> v] ? $v : 0}]
    }
    if {[regexp {"id":"(msg_[A-Za-z0-9_]+)"} [string range $line $m end] -> id]} { dict set out id $id }
    if {[regexp {"timestamp":"([0-9T:.Z-]+)"} $line -> at]} { dict set out at $at }
    return $out
}

# The numbers of a list of lines. since: the start of the day in UTC as
# ISO 8601 ("2026-12-02T05:00:00Z"), or "" for all lines. limit: the size
# of the context window. The result: a dict of context (the part of the
# window in use, 0 to 1, two decimals), used, limit, out_today, and at
# (the time of the last usage, to the second), or "" with no usage.
proc hangar::tokens::summary {lines since limit} {
    set last ""
    set out [dict create]
    set k 0
    foreach line $lines {
        set e [entry $line]
        if {$e eq ""} continue
        set sum [expr {[dict get $e input_tokens] + [dict get $e cache_read_input_tokens] + [dict get $e cache_creation_input_tokens] + [dict get $e output_tokens]}]
        if {$sum > 0} { set last $e; dict set last sum $sum }
        if {$since ne "" && [string range [dict get $e at] 0 18] < [string range $since 0 18]} continue
        set id [dict get $e id]
        if {$id eq ""} { set id "line[incr k]" }
        set o [dict get $e output_tokens]
        if {![dict exists $out $id] || [dict get $out $id] < $o} { dict set out $id $o }
    }
    if {$last eq ""} { return "" }
    set total 0
    foreach o [dict values $out] { incr total $o }
    set used [dict get $last sum]
    set ctx [expr {$limit > 0 ? min(1.0, double($used) / $limit) : 0.0}]
    set at [dict get $last at]
    if {[regexp {^(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)} $at -> s]} { set at ${s}Z }
    dict create context [format %.2f $ctx] used $used limit $limit out_today $total at $at
}

# The summary as one JSON object, the value of one seat of the key
# tokens of state/floor.
proc hangar::tokens::json {s} {
    if {$s eq ""} { return "{}" }
    format {{"context": %s, "limit": %d, "used": %d, "out_today": %d, "at": "%s"}} \
        [dict get $s context] [dict get $s limit] [dict get $s used] [dict get $s out_today] [dict get $s at]
}

# A count of tokens in few letters: 950, 180K, 1.2M.
proc hangar::tokens::short {n} {
    if {$n < 1000} { return $n }
    if {$n < 1000000} { return "[expr {round($n / 1000.0)}]K" }
    return "[string trimright [string trimright [format %.1f [expr {$n / 1000000.0}]] 0] .]M"
}

# The "actual:" line of the process from a start mark: start and out0
# (the seconds and the output tokens of the session at the start), now
# and out (the same at the PR), and the count of reworks. The tokens are
# those of this transcript only.
proc hangar::tokens::actual {start out0 now out rework} {
    set m [expr {max(0, round(($now - $start) / 60.0))}]
    set t [expr {max(0, $out - $out0)}]
    return "actual: $m min to the PR, [short $t] output tokens, $rework rework"
}
