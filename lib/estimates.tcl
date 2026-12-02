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
    namespace export minutes tokens line issues table factor kindOf median render rows teamFactor openWork burnJson mapJson
    variable SIZES {XS S M L XL}
    # The labels that give the kind of an issue, in order.
    variable KINDS {bug bug feature feature enhancement feature docs docs documentation docs design design}
    # The jq program for gh issue list --json number,labels,comments: one
    # row of @tsv for each line of a comment that starts with one of the
    # three words: the number, the labels, the author, the line, and the
    # time of the comment.
    variable JQ {.[] | . as $i | .comments[] | . as $c | (.body | split("\n")[] | select(test("^\\s*(estimate|actual|gate)\\s*:"; "i"))) as $l | [$i.number, ([$i.labels[].name] | join(",")), $c.author.login, $l, $c.createdAt] | @tsv}
}

# The rows of the output of gh with JQ for the repo short: a list of
# {short/n labels author line at}.
proc hangar::estimates::rows {short text} {
    set out {}
    foreach line [split [string trim $text \n] \n] {
        if {$line eq ""} continue
        set fields [split $line \t]
        set fields [lmap v $fields { string map {\\t \t \\n \n \\r \r \\\\ \\} $v }]
        lassign $fields n labels author text at
        lappend out [list $short/$n [split $labels ,] $author $text $at]
    }
    return $out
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

# The issues from rows of {issue labels author line ?at?}: a dict of
# issue to a dict of kind, session, estimate, actual, and gate (each a
# dict of line, or {}). A line with a time has it as at.
proc hangar::estimates::issues {rows} {
    set out [dict create]
    foreach row $rows {
        lassign $row issue labels author text at
        set l [line $text]
        if {![dict size $l]} continue
        if {$at ne ""} { dict set l at $at }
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

# The factor of the team: the median of the factors of the sessions, two
# decimals, or "" with no session.
proc hangar::estimates::teamFactor {factors} {
    set l [lmap f [dict values $factors] { dict get $f factor }]
    if {![llength $l]} { return "" }
    format %.2f [median $l]
}

# The open work: open is a list of {issue title} (issue as short/n). The
# result: a dict of open_min (the sum of the estimates of the open issues
# with one) and missing (the {issue title} of each open issue with no
# estimate time).
proc hangar::estimates::openWork {issues open} {
    set sum 0
    set missing {}
    foreach o $open {
        lassign $o key title
        set m ""
        if {[dict exists $issues $key]} {
            set e [dict get [dict get $issues $key] estimate]
            if {[dict size $e]} { set m [dict get $e minutes] }
        }
        if {$m eq "" || $m <= 0} { lappend missing $o } else { incr sum $m }
    }
    dict create open_min $sum missing $missing
}

proc hangar::estimates::str {s} {
    return "\"[string map {\\ \\\\ \" \\\" \n \\n \r \\r \t \\t} $s]\""
}

# The keys of the forecast in hours for the key burn, as JSON members
# (with no braces): open_min, factor (when known), seats (when known),
# and no_estimate (the open issues with no estimate: repo, n, t).
proc hangar::estimates::burnJson {work factor seats} {
    set m [list "\"open_min\": [dict get $work open_min]"]
    if {$factor ne ""} { lappend m "\"factor\": $factor" }
    if {$seats ne ""} { lappend m "\"seats\": $seats" }
    set ne [lmap o [dict get $work missing] {
        lassign $o key title
        lassign [split $key /] repo n
        format {{"repo": %s, "n": %s, "t": %s}} [str $repo] $n [str $title]
    }]
    lappend m "\"no_estimate\": \[[join $ne {, }]\]"
    join $m {, }
}

# The maps for the floor as JSON: issues (each issue with an estimate:
# est_min, start (the time of the estimate comment), actual_min when
# known, and session) for the key work, and prs (each PR of links, a
# list of {pr issue}, whose issue has an estimate: est_min and
# actual_min when known) for the key prs.
proc hangar::estimates::mapJson {issues links} {
    set is {}
    set ps {}
    dict for {key e} $issues {
        set est [dict get $e estimate]
        if {![dict size $est] || [dict get $est minutes] eq ""} continue
        set a [dict get $e actual]
        set act [expr {[dict size $a] ? [dict get $a minutes] : ""}]
        set m [list "\"est_min\": [dict get $est minutes]"]
        if {[dict exists $est at]} { lappend m "\"start\": [str [dict get $est at]]" }
        if {$act ne ""} { lappend m "\"actual_min\": $act" }
        lappend m "\"session\": [str [dict get $e session]]"
        lappend is "[str $key]: {[join $m {, }]}"
    }
    foreach l $links {
        lassign $l pr key
        if {![dict exists $issues $key]} continue
        set e [dict get $issues $key]
        set est [dict get $e estimate]
        if {![dict size $est] || [dict get $est minutes] eq ""} continue
        set a [dict get $e actual]
        set m [list "\"est_min\": [dict get $est minutes]"]
        if {[dict size $a] && [dict get $a minutes] ne ""} { lappend m "\"actual_min\": [dict get $a minutes]" }
        lappend m "\"issue\": [str $key]"
        lappend ps "[str $pr]: {[join $m {, }]}"
    }
    return "\"issues\": {[join $is {, }]}, \"prs\": {[join $ps {, }]}"
}
