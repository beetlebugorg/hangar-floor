# SPDX-License-Identifier: MIT
#
# The burn-down of the day, as pure functions of the key burn of the
# floor: the open issues of the milestone, the scope (open plus closed),
# the ideal line, and the forecast for the release.
#
# The data (the page makes it from state/floor.burn): start_s, work_end_s,
# qa_end_s (the times of the shift, in seconds), start_et, work_end_et,
# qa_end_et (the same times as words), samples (a list of dicts of t (in
# seconds), open, closed, and merged), and candidates (the open issues
# with no PR, dicts of repo, n, and t).
#
# The forecast takes the pace of the last WINDOW seconds: the drop of the
# open count per second between the first sample of the window and the
# last sample at or before now. New issues make the drop smaller, so the
# pace is the true pace of the team. A straight line at that pace gives
# the open count at the end of work and at the end of QA (the release):
#
#   - on pace: no issue stays open at the end of work;
#   - at risk: issues stay open at the end of work, none at the release;
#   - cut needed: issues stay open at the release;
#   - none: less than two samples in the window, or no shift.
#
# When the data has open_min (the sum of the estimates of the open issues,
# in minutes), the state comes from hours in place of the count: the open
# work is open_min times factor (the correction factor of the estimates,
# default 1), and the time that remains is the time to the end of work
# (or QA) times seats (the sessions that work, default 1). The dotted
# line stays the pace of the count.

namespace eval floor::burn {
    namespace export samples forecast scale hours
    variable WINDOW 10800
    variable WORDS {on_pace {ON PACE} at_risk {AT RISK} cut {CUT NEEDED} none {NO FORECAST}}
    # A mark of each state, so that the state does not depend on color.
    variable MARKS {on_pace ✓ at_risk ! cut ✂ none ·}
}

# The good samples in the order of time: each a dict of t open closed
# merged, all whole numbers from 0.
proc floor::burn::samples {b} {
    set get floor::model::get
    set out {}
    set list [$get $b samples]
    if {[catch {llength $list}]} { return {} }
    foreach s $list {
        if {[catch {dict size $s}]} continue
        set ok 1
        foreach k {t open closed} { if {![string is integer -strict [$get $s $k]] || [$get $s $k] < 0} { set ok 0 } }
        if {!$ok} continue
        set m [$get $s merged 0]
        if {![string is integer -strict $m] || $m < 0} { set m 0 }
        lappend out [dict create t [dict get $s t] open [dict get $s open] closed [dict get $s closed] merged $m]
    }
    lsort -integer -index 1 $out
}

# The forecast at now (seconds): a dict of state, left_end (the open
# issues at the end of work), left_release (at the end of QA), rate (the
# issues per hour), from (the time and the open count of the start of
# the dotted line), word, mark, and text (one sentence for a person and a
# screen reader).
proc floor::burn::forecast {b now} {
    set f [countForecast $b $now]
    set h [hours $b $now]
    if {![dict size $h]} { return $f }
    variable WORDS
    variable MARKS
    set state [dict get $h state]
    dict merge $f $h [dict create word [dict get $WORDS $state] mark [dict get $MARKS $state]]
}

# The forecast in hours at now: {} when the data has no good open_min or
# no good shift, else a dict of state, work_min (the open work after the
# factor), end_min and release_min (the minutes of the seats that remain
# to the end of work and of QA), and text.
proc floor::burn::hours {b now} {
    set get floor::model::get
    set om [$get $b open_min]
    set we [$get $b work_end_s 0]
    set qe [$get $b qa_end_s 0]
    if {![string is integer -strict $om] || $om < 0} { return {} }
    foreach v [list $we $qe $now] { if {![string is integer -strict $v] || $v <= 0} { return {} } }
    if {$we > $qe} { return {} }
    set fa [$get $b factor 1]
    if {![string is double -strict $fa] || $fa < 0.05 || $fa > 20} { set fa 1 }
    set seats [$get $b seats 1]
    if {![string is integer -strict $seats] || $seats < 1 || $seats > 20} { set seats 1 }
    set work [expr {round($om * $fa)}]
    set em [expr {max(0, ($we - $now) / 60) * $seats}]
    set rm [expr {max(0, ($qe - $now) / 60) * $seats}]
    set of [expr {$fa == 1 ? "" : " (the estimates × [format %g $fa])"}]
    set who [expr {$seats == 1 ? "" : " of $seats sessions"}]
    set wet [$get $b work_end_et]
    set qet [$get $b qa_end_et]
    set open "the open work is [floor::model::mins $work]$of"
    if {$work == 0} {
        set state on_pace
        set text "On pace: no open work has an estimate."
    } elseif {$work <= $em} {
        set state on_pace
        set text "On pace: [string toupper $open 0 0], and [floor::model::mins $em]$who remain to $wet."
    } elseif {$work <= $rm} {
        set state at_risk
        set text "At risk: $open, and only [floor::model::mins $em]$who remain to $wet ([floor::model::mins $rm] to $qet)."
    } else {
        set state cut
        set text "Cut needed: $open, and only [floor::model::mins $rm]$who remain to $qet."
    }
    dict create state $state work_min $work end_min $em release_min $rm text $text
}

# The forecast from the count of the open issues (see the top).
proc floor::burn::countForecast {b now} {
    variable WINDOW
    variable WORDS
    variable MARKS
    set get floor::model::get
    set we [$get $b work_end_s 0]
    set qe [$get $b qa_end_s 0]
    set st [$get $b start_s 0]
    set none [dict create state none left_end "" left_release "" rate "" from {} word [dict get $WORDS none] mark [dict get $MARKS none] text "The burn-down has no forecast yet."]
    foreach v [list $we $qe $st $now] { if {![string is integer -strict $v] || $v <= 0} { return $none } }
    if {!($st < $we && $we <= $qe)} { return $none }
    set past {}
    foreach s [samples $b] { if {[dict get $s t] <= $now} { lappend past $s } }
    if {[llength $past] < 2} { return $none }
    set last [lindex $past end]
    set lt [dict get $last t]
    set first ""
    foreach s $past { if {[dict get $s t] >= $lt - $WINDOW} { set first $s; break } }
    set span [expr {$lt - [dict get $first t]}]
    if {$span <= 0} { return $none }
    set open [dict get $last open]
    set rate [expr {double([dict get $first open] - $open) / $span}]
    set at {{open rate lt t} {
        if {$t <= $lt || $rate <= 0} { return $open }
        expr {max(0, round($open - $rate * ($t - $lt)))}
    }}
    set le [apply $at $open $rate $lt $we]
    set lr [apply $at $open $rate $lt $qe]
    set wet [$get $b work_end_et]
    set qet [$get $b qa_end_et]
    set n {{k} { expr {$k == 1 ? "1 issue stays" : "$k issues stay"} }}
    if {$open == 0 || $le == 0} {
        set state on_pace
        set text [expr {$open == 0 ? "On pace: no issue of the milestone is open." : "On pace: at this pace no issue stays open at $wet."}]
    } elseif {$lr == 0} {
        set state at_risk
        set text "At risk: at this pace [apply $n $le] open at $wet, and none at $qet."
    } else {
        set state cut
        set text "Cut needed: at this pace [apply $n $lr] open at $qet."
    }
    dict create state $state left_end $le left_release $lr rate [expr {round($rate * 36000) / 10.0}] from [list $lt $open] \
        word [dict get $WORDS $state] mark [dict get $MARKS $state] text $text
}

# The plot box for the samples: a dict of t0 t1 (the time axis, from the
# start of work to the end of QA) and top (the y axis from 0: the highest
# scope, at least 1).
proc floor::burn::scale {b} {
    set get floor::model::get
    set top 1
    foreach s [samples $b] { set top [expr {max($top, [dict get $s open] + [dict get $s closed])}] }
    dict create t0 [$get $b start_s 0] t1 [$get $b qa_end_s 0] top $top
}
