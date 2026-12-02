# SPDX-License-Identifier: MIT
#
# The update of the floor in one step (the tool assets/tick.tcl): the
# rules that make the keys of the floor and of the plan from GitHub, from
# the file tick.json of the coordinator, and from the logs of the gates.
# No proc here runs gh, reads a file, or reads the clock: the tool gives
# the rows and the times.
#
# The crates (the key prs): each open PR of a repo is a crate. Its stage
# is gate when a gate of tick.json lists it in prs, back when tick.json
# lists it in back, and bench for the rest. Each PR merged since the start
# of the day is a shipped crate. The seat of a crate is the seat whose
# work names the PR or an issue that the PR closes, else the seat of its
# author in authors (login to seat), else L. A draft says "draft".
#
# A gate (the key gates): its id, note, and start come from tick.json;
# the checks done and the failed check come from its log, line by line:
# a line that matches the pattern done is a check done, and the first
# line that matches the pattern failed names the failed check (its first
# group). The lamp is red with a failed check, green when all checks are
# done, amber while it runs (a start), and idle with no start.

namespace eval hangar::tick {
    namespace export crates gates work line check
}

# The crates as a typed JSON array (lib/json.tcl). open: rows of {repo n
# title draft createdAt author closes} (closes: the numbers of the issues
# that the PR closes, a list); merged: rows of {repo n mergedAt title
# author}; start: the start of the day (UTC stamp); tick: the typed
# tick.json; est: the issues of lib/estimates.tcl (or {}).
proc hangar::tick::crates {open merged start tick est} {
    set J hangar::json
    set inGate [dict create]
    foreach g [lindex [${J}::get $tick gates] 1] {
        foreach p [lindex [${J}::get $g prs] 1] { dict set inGate [${J}::plain $p] [${J}::plain [${J}::get $g id]] }
    }
    set back [lmap p [lindex [${J}::get $tick back] 1] { ${J}::plain $p }]
    set out {}
    foreach row $open {
        lassign $row repo n title draft created author closes
        if {![string is integer -strict $n]} continue
        set key $repo/$n
        set stage bench
        set gate ""
        set since $created
        if {[dict exists $inGate $key]} {
            set stage gate
            set gate [dict get $inGate $key]
            foreach g [lindex [${J}::get $tick gates] 1] {
                if {[${J}::plain [${J}::get $g id]] eq $gate && [${J}::plain [${J}::get $g start]] ne ""} { set since [${J}::plain [${J}::get $g start]] }
            }
        } elseif {$key in $back} {
            set stage back
        }
        set who [Who $tick $repo $n $closes $author]
        set c [list repo [list s $repo] n [list n $n] who [list s $who] stage [list s $stage]]
        if {$gate ne ""} { lappend c gate [list s $gate] }
        lappend c t [list s $title] since [list s $since] note [list s [expr {$draft eq "true" ? "draft" : ""}]]
        lappend out [list o [concat $c [Est $est $repo $closes]]]
    }
    foreach row $merged {
        lassign $row repo n at title author
        if {![string is integer -strict $n] || [string compare $at $start] < 0} continue
        set c [list repo [list s $repo] n [list n $n] who [list s [Who $tick $repo $n {} $author]] stage [list s shipped] t [list s $title] since [list s $at] note [list s ""]]
        lappend out [list o $c]
    }
    list a $out
}

# The seat of a PR: the work of a seat names it or an issue it closes,
# else the author, else L.
proc hangar::tick::Who {tick repo n closes author} {
    set J hangar::json
    foreach who {W M L} {
        set w [${J}::get $tick work $who]
        if {[${J}::plain [${J}::get $w repo]] ne $repo} continue
        set wn [${J}::plain [${J}::get $w n]]
        if {$wn eq $n || $wn in $closes} { return $who }
    }
    set s [${J}::plain [${J}::get $tick config authors $author]]
    expr {$s in {W M L} ? $s : "L"}
}

# The keys est_min and actual_min of a crate from the estimate of the
# first issue that it closes.
proc hangar::tick::Est {est repo closes} {
    foreach i $closes {
        if {![dict exists $est $repo/$i]} continue
        set e [dict get $est $repo/$i]
        set a [dict get $e estimate]
        if {![dict size $a] || [dict get $a minutes] eq ""} continue
        set out [list est_min [list n [dict get $a minutes]]]
        set b [dict get $e actual]
        if {[dict size $b] && [dict get $b minutes] ne ""} { lappend out actual_min [list n [dict get $b minutes]] }
        return $out
    }
    return {}
}

# The gates as a typed JSON array. logs: a dict of gate id to the text of
# its log ("" for none). done and failed: the patterns of the config.
proc hangar::tick::gates {tick logs done failed} {
    set J hangar::json
    set out {}
    foreach g [lindex [${J}::get $tick gates] 1] {
        set id [${J}::plain [${J}::get $g id]]
        if {![regexp {^[A-Za-z0-9_.-]{1,40}$} $id]} continue
        set start [${J}::plain [${J}::get $g start]]
        set total [${J}::plain [${J}::get $g checks]]
        set k 0
        set bad ""
        set log [expr {[dict exists $logs $id] ? [dict get $logs $id] : ""}]
        foreach line [split $log \n] {
            if {$bad eq "" && $failed ne "" && [regexp -- $failed $line - name]} { set bad [string trim $name] }
            if {$done ne "" && [regexp -- $done $line]} { incr k }
        }
        set lamp [expr {$bad ne "" ? "red" : ([string is integer -strict $total] && $total > 0 && $k >= $total ? "green" : ($start ne "" ? "amber" : ""))}]
        set e [list id [list s $id] label [list s [string range $id 0 15]] lamp [list s $lamp] note [list s [${J}::plain [${J}::get $g note]]]]
        if {$start ne ""} { lappend e since [list s $start] }
        if {[string is integer -strict $total] && $total > 0} { lappend e checks [list o [list done [list n $k] total [list n $total]]] }
        if {$bad ne ""} { lappend e failed [list s $bad] }
        lappend out [list o $e]
    }
    list a $out
}

# The work of the seats as typed JSON: the work of tick.json, with
# est_min and start from the estimate line of its issue when the work
# names one and has none.
proc hangar::tick::work {tick est} {
    set J hangar::json
    set w [${J}::get $tick work]
    if {[lindex $w 0] ne "o"} { return {o {}} }
    set out {}
    dict for {who v} [lindex $w 1] {
        if {[lindex $v 0] eq "o"} {
            set key "[${J}::plain [${J}::get $v repo]]/[${J}::plain [${J}::get $v n]]"
            set d [lindex $v 1]
            if {[dict exists $est $key] && ![dict exists $d est_min]} {
                set a [dict get [dict get $est $key] estimate]
                if {[dict size $a] && [dict get $a minutes] ne ""} {
                    dict set d est_min [list n [dict get $a minutes]]
                    if {[dict exists $a at] && ![dict exists $d start]} { dict set d start [list s [dict get $a at]] }
                }
            }
            set v [list o $d]
        }
        lappend out $who $v
    }
    list o $out
}

# The line of the update: the time (words), the merges, the open and
# closed issues, and each change from the last update. old and new:
# dicts of merged, open, and closed ("" for unknown).
proc hangar::tick::line {at old new} {
    set parts [list $at]
    foreach {k word} {merged merged open open closed closed} {
        set v [dict get $new $k]
        set d ""
        if {[dict exists $old $k] && [string is integer -strict [dict get $old $k]] && [dict get $old $k] != $v} {
            set x [expr {$v - [dict get $old $k]}]
            set d [expr {$x > 0 ? " (+$x)" : " ($x)"}]
        }
        lappend parts "$word $v$d"
    }
    join $parts {  ·  }
}

# The faults of an update, for --check. tick: typed tick.json; floor and
# main: the typed files before the update ({} for none); merged: the keys
# repo/n of the PRs merged today.
proc hangar::tick::check {tick floor main merged} {
    set J hangar::json
    set faults {}
    set seats [lmap s [lindex [${J}::get $tick config seats_on] 1] { ${J}::plain $s }]
    if {![llength $seats]} { set seats {W M L} }
    foreach who $seats {
        set w [${J}::get $tick work $who]
        set t [expr {[lindex $w 0] eq "o" ? [${J}::plain [${J}::get $w t]] : [${J}::plain $w]}]
        if {$t eq "" && [${J}::plain [${J}::get $w repo]] eq ""} { lappend faults "the seat $who has no work" }
    }
    foreach g [lindex [${J}::get $tick gates] 1] {
        if {[llength [lindex [${J}::get $g prs] 1]] && [${J}::plain [${J}::get $g start]] eq ""} {
            lappend faults "the gate [${J}::plain [${J}::get $g id]] has PRs and no start"
        }
    }
    foreach p [lindex [${J}::get $floor prs] 1] {
        set key "[${J}::plain [${J}::get $p repo]]/[${J}::plain [${J}::get $p n]]"
        if {$key in $merged && [${J}::plain [${J}::get $p stage]] ne "shipped"} { lappend faults "the crate $key is merged and not shipped" }
    }
    set fu [${J}::plain [${J}::get $floor updated]]
    set mu [${J}::plain [${J}::get $main updated]]
    if {$fu ne "" && $mu ne "" && [string compare $mu $fu] < 0} { lappend faults "the plan ($mu) is older than the floor ($fu)" }
    return $faults
}
