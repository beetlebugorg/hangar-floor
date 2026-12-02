# SPDX-License-Identifier: MIT
#
# The rows of the flip board, as pure functions of the floor data: the
# numbers (merged today, open PRs, in the gate), CI, the next release, the
# issues open, and the lines of the turning row (the last shipped PR, the
# weather, the runs of the gates, the tokens of the day, the sun, the custom rows of the data). A changed letter of a
# flap steps around the drum of letters to the new one. It uses
# floor::model.

namespace eval floor::board {
    namespace export values path pad
    variable DRUM " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.,:-/+#'&()"
}

# A text cut or filled with spaces to n letters.
proc floor::board::pad {s n} {
    set s [string range $s 0 [expr {$n - 1}]]
    return "$s[string repeat { } [expr {$n - [string length $s]}]]"
}

# The values of the board: merged open gate ci release release_short
# issues (open) closed ("" when unknown), rotlist (a list of {text request}, where a request {pr repo n}
# opens a PR), and statlist (the six numbers as lines). title: the
# heading of the page, for a board with nothing to turn.
proc floor::board::values {floor title} {
    set get floor::model::get
    set cnt [floor::model::counts $floor]
    set num [floor::model::numbers $floor]
    set v [dict create]
    dict set v merged [dict get $num merged]
    dict set v open [expr {[dict get $cnt bench] + [dict get $cnt gate] + [dict get $cnt back]}]
    dict set v gate [dict get $cnt gate]
    set ci [$get [$get $floor lamps] ci]
    dict set v ci [expr {$ci eq "green" ? "GREEN" : ($ci eq "amber" ? "RUNNING" : ($ci eq "red" ? "RED" : "IDLE"))}]
    set rel [string map {<code> "" </code> ""} [$get $floor release]]
    set qe [$get [$get $floor shift] qa_end_et]
    switch -- [floor::model::relstate $floor] {
        released { set rt "$rel LEFT" }
        publishing { set rt "$rel NOW" }
        default { set rt [expr {$qe ne "" ? "$rel AT $qe" : $rel}] }
    }
    dict set v release [expr {$rel eq "" ? "-" : $rt}]
    dict set v release_short [expr {$rel eq "" ? "-" : $rel}]
    dict set v issues [dict get $num open]
    dict set v closed [dict get $num closed]
    dict set v rotlist [rotation $floor [dict get $cnt last] $title]
    dict set v statlist [list "MERGED TODAY [dict get $v merged]" "OPEN PRS [dict get $v open]" "IN THE GATE [dict get $v gate]" \
        "CI [dict get $v ci]" "NEXT [dict get $v release]" "ISSUES OPEN [dict get $v issues][expr {[dict get $v closed] eq "" ? "" : " CLOSED [dict get $v closed]"}]"]
    return $v
}

# The lines of the turning row: {text request} for each. The tokens of
# the day of the team and of each seat follow the weather.
proc floor::board::rotation {floor last title} {
    set get floor::model::get
    set plain {{s} { string map {<code> "" </code> ""} $s }}
    set rot {}
    if {$last ne ""} { lappend rot [list "SHIPPED [$get $last repo] [$get $last n]  [apply $plain [$get $last t]]" [list pr [$get $last repo] [$get $last n]]] }
    set w [$get $floor weather]
    if {![catch {dict size $w} n] && $n > 0} {
        set line [$get $w text]
        if {$line eq ""} { set line [$get $w kind] }
        if {[string is double -strict [$get $w temp_f]]} { append line "  [expr {round([$get $w temp_f])}]F" }
        if {[string is double -strict [$get $w wind_mph]]} { append line "  WIND [expr {round([$get $w wind_mph])}] MPH" }
        lappend rot [list "WEATHER  $line" ""]
    }
    # The run of each gate with numbers, and a failed check.
    foreach g [floor::model::gates $floor] {
        set run [floor::model::runText $g [$get $floor now 0]]
        set name [string toupper [expr {[dict get $g label] eq "" ? "the gate" : [dict get $g label]}]]
        if {$run ne ""} { lappend rot [list "GATE $name  $run" ""] }
        if {[dict get $g failed] ne ""} { lappend rot [list "GATE $name  FAILED [dict get $g failed]" ""] }
    }
    set team [floor::model::teamTokens $floor]
    if {$team ne ""} {
        set line "TOKENS TODAY [floor::model::short $team]"
        foreach who {L M W} {
            set t [floor::model::tokens $floor $who]
            if {$t ne "" && [dict get $t out] ne ""} { append line "  $who [floor::model::short [dict get $t out]]" }
        }
        lappend rot [list $line ""]
    }
    set sky [$get $floor sky]
    if {[$get $sky rise_et] ne ""} { lappend rot [list "SUNRISE [$get $sky rise_et]  SUNSET [$get $sky set_et]" ""] }
    set custom [$get $floor board]
    if {![catch {llength $custom}]} {
        foreach e [lrange $custom 0 5] {
            if {[catch {dict size $e}]} continue
            set lab [apply $plain [$get $e label]]
            set val [apply $plain [$get $e value]]
            if {$lab eq "" && $val eq ""} continue
            lappend rot [list [string trim "$lab  $val"] ""]
        }
    }
    if {![llength $rot]} { lappend rot [list $title ""] }
    return $rot
}

# The letters that a flap shows from letter a to letter b: at most five
# steps around the drum, the last one b. r (0 to 1) picks the count of
# steps (three to five), so a seed gives the same flips.
proc floor::board::path {a b r} {
    variable DRUM
    set ia [string first $a $DRUM]
    set ib [string first $b $DRUM]
    if {$ia < 0 || $ib < 0} { return [list $b] }
    set L [string length $DRUM]
    set d [expr {($ib - $ia + $L) % $L}]
    set k [expr {min($d, 3 + int($r * 3))}]
    set out {}
    for {set j 1} {$j < $k} {incr j} { lappend out [string index $DRUM [expr {($ia + round($j * $d / double($k))) % $L}]] }
    lappend out $b
    return $out
}
