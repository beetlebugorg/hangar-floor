# SPDX-License-Identifier: MIT
#
# Estimates and actuals of the issues: the three comment lines of the
# process, a table for each session, kind, and size, and the correction
# factor of each session. The tool skills/hangar-floor/assets/estimates.tcl
# reads the comments with gh; the rules are here.
#
# The three lines, each at the start of a line of a comment (case is free):
#
#   estimate: 40 min to the PR, 120K output tokens, size S
#   actual: 65 min to the PR, 180K output tokens, 1 rework
#   gate: 48 min wait, 1 run
#
# A time is minutes and hours: "40 min", "2 h", "1 h 30 min", "1.5 h". A
# token count takes K and M ("120K", "1.2M"). A size is XS, S, M, L, or XL.
# Each part is optional; a part that does not parse is empty. An estimate
# line may end with "by NAME" to name its session; else the session is
# the author of the comment. The last line of each kind on an issue wins.
#
# The table: for each session, kind, and size, the count of the issues
# with an estimate and an actual time, the median estimate, the median
# actual, and the ratio of the two medians. The factor of a session is
# the median of actual / estimate over its issues: a session multiplies
# its next estimate by it. Medians keep one slow issue from moving the
# numbers much.

namespace eval hangar::estimates {
    namespace export minutes tokens line issues table factor kindOf median render
    variable SIZES {XS S M L XL}
    # The labels that give the kind of an issue, in order.
    variable KINDS {bug bug feature feature enhancement feature docs docs documentation docs design design}
}

# The minutes of a time text, or "".
proc hangar::estimates::minutes {text} {
    set m 0.0
    set any 0
    foreach {- n unit} [regexp -all -inline -nocase {(\d+(?:\.\d+)?)\s*(h|hours?|min|minutes?|m)\M} $text] {
        set any 1
        set m [expr {$m + ([string match -nocase h* $unit] ? $n * 60 : $n)}]
    }
    expr {$any ? round($m) : ""}
}

# The count of a token text such as 120K or 1.2M, or "".
proc hangar::estimates::tokens {text} {
    if {![regexp -nocase {(\d+(?:\.\d+)?)\s*([KM]?)\s*(?:output\s+)?tokens} $text - n k]} { return "" }
    set k [string toupper $k]
    expr {round($n * ($k eq "M" ? 1000000 : ($k eq "K" ? 1000 : 1)))}
}

# One line of a comment: {} when it is none of the three, else a dict of
# kind (estimate, actual, or gate) and its parts.
proc hangar::estimates::line {text} {
    variable SIZES
    set text [string trim $text]
    if {![regexp -nocase {^(estimate|actual|gate)\s*:\s*(.*)$} $text - kind rest]} { return {} }
    set kind [string tolower $kind]
    set parts [split $rest ,]
    set d [dict create kind $kind]
    switch -- $kind {
        estimate {
            dict set d minutes [minutes [lindex $parts 0]]
            dict set d tokens [tokens $rest]
            dict set d size ""
            if {[regexp -nocase {\msize\s+(XS|S|M|L|XL)\M} $rest - s]} { dict set d size [string toupper $s] }
            dict set d by ""
            if {[regexp -nocase {\mby\s+([A-Za-z0-9_.-]+)\s*$} $rest - by]} { dict set d by $by }
        }
        actual {
            dict set d minutes [minutes [lindex $parts 0]]
            dict set d tokens [tokens $rest]
            dict set d rework 0
            if {[regexp -nocase {(\d+)\s+reworks?} $rest - r]} { dict set d rework $r }
        }
        gate {
            dict set d minutes [minutes [lindex $parts 0]]
            dict set d runs ""
            if {[regexp -nocase {(\d+)\s+runs?} $rest - r]} { dict set d runs $r }
        }
    }
    return $d
}

# The kind of an issue from its labels (a list): bug, feature, docs,
# design, or other.
proc hangar::estimates::kindOf {labels} {
    variable KINDS
    foreach {label kind} $KINDS {
        foreach l $labels { if {[string tolower $l] eq $label} { return $kind } }
    }
    return other
}

# The issues from rows of {issue labels author line}: a dict of issue to a
# dict of kind, session, estimate, actual, and gate (each a dict of line,
# or {}).
proc hangar::estimates::issues {rows} {
    set out [dict create]
    foreach row $rows {
        lassign $row issue labels author text
        set l [line $text]
        if {![dict size $l]} continue
        if {![dict exists $out $issue]} {
            dict set out $issue [dict create kind [kindOf $labels] session $author estimate {} actual {} gate {}]
        }
        set k [dict get $l kind]
        dict set out $issue $k $l
        if {$k eq "estimate"} {
            dict set out $issue session [expr {[dict get $l by] ne "" ? [dict get $l by] : $author}]
        }
    }
    return $out
}

# The median of a list of numbers, or "" for none.
proc hangar::estimates::median {list} {
    set list [lsort -real $list]
    set n [llength $list]
    if {!$n} { return "" }
    if {$n % 2} { return [lindex $list [expr {$n / 2}]] }
    expr {([lindex $list [expr {$n / 2 - 1}]] + [lindex $list [expr {$n / 2}]]) / 2.0}
}

# The pairs of an issue: estimate and actual minutes, both above 0, or {}.
proc hangar::estimates::pair {e} {
    set est [dict get $e estimate]
    set act [dict get $e actual]
    if {![dict size $est] || ![dict size $act]} { return {} }
    set a [dict get $est minutes]
    set b [dict get $act minutes]
    if {$a eq "" || $b eq "" || $a <= 0 || $b <= 0} { return {} }
    list $a $b
}

# The table: a list of dicts of session, kind, size, count, estimate,
# actual (the medians in minutes), and ratio, sorted by session, kind,
# and the order of the sizes.
proc hangar::estimates::table {issues} {
    variable SIZES
    set groups [dict create]
    dict for {issue e} $issues {
        set p [pair $e]
        if {![llength $p]} continue
        set size [dict get [dict get $e estimate] size]
        if {$size eq ""} { set size "?" }
        dict lappend groups [list [dict get $e session] [dict get $e kind] $size] $p
    }
    set out {}
    dict for {key ps} $groups {
        lassign $key s k z
        set me [median [lmap p $ps { lindex $p 0 }]]
        set ma [median [lmap p $ps { lindex $p 1 }]]
        lappend out [dict create session $s kind $k size $z count [llength $ps] estimate $me actual $ma ratio [format %.2f [expr {double($ma) / $me}]]]
    }
    # Sorted by session, kind, and the order of the sizes.
    set keyed [lmap r $out {
        set i [lsearch -exact $SIZES [dict get $r size]]
        list [format "%s\x01%s\x01%d" [dict get $r session] [dict get $r kind] [expr {$i < 0 ? 9 : $i}]] $r
    }]
    lmap k [lsort -index 0 $keyed] { lindex $k 1 }
}

# The correction factor of each session: a dict of session to a dict of
# factor (the median of actual / estimate, 2 decimals) and count. A
# session with no pair has none.
proc hangar::estimates::factor {issues} {
    set rs [dict create]
    dict for {issue e} $issues {
        set p [pair $e]
        if {![llength $p]} continue
        dict lappend rs [dict get $e session] [expr {double([lindex $p 1]) / [lindex $p 0]}]
    }
    set out [dict create]
    foreach s [lsort [dict keys $rs]] {
        set l [dict get $rs $s]
        dict set out $s [dict create factor [format %.2f [median $l]] count [llength $l]]
    }
    return $out
}

# The table and the factors as text for a person.
proc hangar::estimates::render {table factors} {
    set lines [list [format "%-12s %-8s %-4s %5s %9s %9s %6s" session kind size count estimate actual ratio]]
    foreach r $table {
        lappend lines [format "%-12s %-8s %-4s %5d %9s %9s %6s" [dict get $r session] [dict get $r kind] [dict get $r size] [dict get $r count] "[dict get $r estimate] min" "[dict get $r actual] min" [dict get $r ratio]]
    }
    lappend lines ""
    dict for {s f} $factors {
        lappend lines "$s: factor [dict get $f factor] from [dict get $f count] issues; multiply the next estimate by it"
    }
    join $lines \n
}
