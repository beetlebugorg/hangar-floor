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
# of the day is a shipped crate; only the newest config.shipped (12 by
# default) stay, since the floor shows the count from counts. A PR in the
# list hide of tick.json is no crate. The seat of a crate is the seat
# whose work names the PR or an issue that the PR closes, else its seat
# in the map who of tick.json ("repo/n": seat), else its seat on the
# floor before this update, else the seat of its author in authors
# (login to seat), else L. Its seat on the old floor matters when all
# sessions use one GitHub login. A draft says "draft".
#
# A gate (the key gates): its id, note, and start come from tick.json;
# the checks done and the failed check come from its log, line by line:
# a line that matches the pattern done is a check done, and the first
# line that matches the pattern failed names the failed check (its first
# group). A gate can have its own patterns (done, failed, end) in place
# of those of the config. The lamp is red with a failed check, green when
# all checks are done or a line matches the pattern end (the last line
# of a run), amber while it runs (a start), and idle with no start.
#
# The keys of the board, the lamps, and the patch: board has the rows
# MERGED TODAY (the merges of each repo) and ISSUES OF the milestone.
# lamps.gate is the worst lamp of the gates (red, amber, green, idle),
# and lamp_notes.gate says what the gates run or which check failed;
# lamps.ci and its note are kept from the old floor. The patch of
# --print-patch sends burn as burn_sample {at, samples} when only its
# samples changed: a store keeps the first "at" samples of its burn and
# adds "samples" after them.

namespace eval hangar::tick {
    namespace export crates gates work line check patch init board lamps
}

# The crates as a typed JSON array (lib/json.tcl). open: rows of {repo n
# title draft createdAt author closes} (closes: the numbers of the issues
# that the PR closes, a list); merged: rows of {repo n mergedAt title
# author}; start: the start of the day (UTC stamp); tick: the typed
# tick.json; est: the issues of lib/estimates.tcl (or {}).
proc hangar::tick::crates {open merged start tick est {old {}}} {
    set J hangar::json
    set was [dict create]
    foreach p [lindex [${J}::get $old prs] 1] {
        set s [${J}::plain [${J}::get $p who]]
        if {$s in {W M L}} { dict set was [${J}::plain [${J}::get $p repo]]/[${J}::plain [${J}::get $p n]] $s }
    }
    set hide [lmap p [lindex [${J}::get $tick hide] 1] { ${J}::plain $p }]
    set keep [${J}::plain [${J}::get $tick config shipped]]
    if {![string is integer -strict $keep] || $keep < 0} { set keep 12 }
    set inGate [dict create]
    foreach g [lindex [${J}::get $tick gates] 1] {
        foreach p [lindex [${J}::get $g prs] 1] { dict set inGate [${J}::plain $p] [${J}::plain [${J}::get $g id]] }
    }
    set back [lmap p [lindex [${J}::get $tick back] 1] { ${J}::plain $p }]
    set out {}
    foreach row $open {
        lassign $row repo n title draft created author closes
        if {![string is integer -strict $n] || "$repo/$n" in $hide} continue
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
        set who [Who $tick $repo $n $closes $author $was]
        set c [list repo [list s $repo] n [list n $n] who [list s $who] stage [list s $stage]]
        if {$gate ne ""} { lappend c gate [list s $gate] }
        lappend c t [list s $title] since [list s $since] note [list s [expr {$draft eq "true" ? "draft" : ""}]]
        lappend out [list o [concat $c [Est $est $repo $closes]]]
    }
    set ship {}
    foreach row $merged {
        lassign $row repo n at title author
        if {![string is integer -strict $n] || [string compare $at $start] < 0 || "$repo/$n" in $hide} continue
        lappend ship $row
    }
    foreach row [lrange [lsort -decreasing -index 2 $ship] 0 [expr {$keep - 1}]] {
        lassign $row repo n at title author
        set c [list repo [list s $repo] n [list n $n] who [list s [Who $tick $repo $n {} $author $was]] stage [list s shipped] t [list s $title] since [list s $at] note [list s ""]]
        lappend out [list o $c]
    }
    list a $out
}

# The seat of a PR: the work of a seat names it or an issue it closes,
# else the map who of tick.json, else was (the seats of the old floor),
# else the author, else L.
proc hangar::tick::Who {tick repo n closes author {was {}}} {
    set J hangar::json
    foreach who {W M L} {
        set w [${J}::get $tick work $who]
        if {[${J}::plain [${J}::get $w repo]] ne $repo} continue
        set wn [${J}::plain [${J}::get $w n]]
        if {$wn eq $n || $wn in $closes} { return $who }
    }
    set s [${J}::plain [${J}::get $tick who $repo/$n]]
    if {$s in {W M L}} { return $s }
    if {[dict exists $was $repo/$n]} { return [dict get $was $repo/$n] }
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
proc hangar::tick::gates {tick logs done failed {end ""}} {
    set J hangar::json
    set out {}
    set all [list $done $failed $end]
    foreach g [lindex [${J}::get $tick gates] 1] {
        set id [${J}::plain [${J}::get $g id]]
        if {![regexp {^[A-Za-z0-9_.-]{1,40}$} $id]} continue
        lassign $all done failed end
        foreach k {done failed end} {
            set v [${J}::plain [${J}::get $g patterns $k]]
            if {$v ne ""} { set $k $v }
        }
        set over 0
        set start [${J}::plain [${J}::get $g start]]
        set total [${J}::plain [${J}::get $g checks]]
        set k 0
        set bad ""
        set log [expr {[dict exists $logs $id] ? [dict get $logs $id] : ""}]
        foreach line [split $log \n] {
            if {$bad eq "" && $failed ne "" && [regexp -- $failed $line - name]} { set bad [string trim $name] }
            if {$done ne "" && [regexp -- $done $line]} { incr k }
            if {$end ne "" && [regexp -- $end $line]} { set over 1 }
        }
        set lamp [expr {$bad ne "" ? "red" : ($over || ([string is integer -strict $total] && $total > 0 && $k >= $total) ? "green" : ($start ne "" ? "amber" : ""))}]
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

# The keys of a new document that differ from the old one, as a typed
# object: each new or changed key with its new value, and each key that
# is gone as null. old and new: typed objects ({} for none).
proc hangar::tick::patch {old new {skip {}}} {
    set W hangar::json::write
    set o [expr {[lindex $old 0] eq "o" ? [lindex $old 1] : {}}]
    set n [expr {[lindex $new 0] eq "o" ? [lindex $new 1] : {}}]
    set out {}
    dict for {k v} $n {
        if {$k in $skip} continue
        if {![dict exists $o $k] || [$W [dict get $o $k]] ne [$W $v]} {
            if {$k eq "burn" && [dict exists $o $k] && [set s [Samples [dict get $o $k] $v]] ne ""} {
                lappend out burn_sample $s
            } else {
                lappend out $k $v
            }
        }
    }
    dict for {k v} $o {
        if {![dict exists $n $k] && $k ni $skip} { lappend out $k z }
    }
    list o $out
}

# The burn_sample of a patch: {at, samples} when two burn objects differ
# only in their samples, else "".
proc hangar::tick::Samples {old new} {
    set W hangar::json::write
    if {[lindex $old 0] ne "o" || [lindex $new 0] ne "o"} { return "" }
    set o [lindex $old 1]
    set n [lindex $new 1]
    if {[lsort [dict keys $o]] ne [lsort [dict keys $n]] || ![dict exists $n samples]} { return "" }
    dict for {k v} $n {
        if {$k ne "samples" && [$W [dict get $o $k]] ne [$W $v]} { return "" }
    }
    set a [lindex [dict get $o samples] 1]
    set b [lindex [dict get $n samples] 1]
    set at 0
    while {$at < [llength $a] && $at < [llength $b] && [$W [lindex $a $at]] eq [$W [lindex $b $at]]} { incr at }
    if {$at < [llength $a] - 1} { return "" }
    list o [list at [list n $at] samples [list a [lrange $b $at end]]]
}

# The rows of the flip board, typed: merged is a dict of repo to merges
# today (in the order of the config), and open and closed count the issues
# of the milestone. A milestone such as v1.0.0-beta.8 shows as BETA.8.
proc hangar::tick::board {merged open closed milestone} {
    set parts {}
    dict for {r k} $merged { lappend parts "$k [string toupper [string map {- " " _ " "} $r]]" }
    set m $milestone
    regexp {^v?[0-9][0-9.]*-(.+)$} $milestone - m
    list a [list \
        [list o [list label {s {MERGED TODAY}} value [list s [join $parts ", "]]]] \
        [list o [list label [list s "ISSUES OF [string toupper $m]"] value [list s "$closed CLOSED, $open OPEN"]]]]
}

# lamps and lamp_notes, typed, from the gates (the typed array of gates)
# and the old floor (for ci).
proc hangar::tick::lamps {gates old} {
    set J hangar::json
    set rank {red 3 amber 2 green 1 {} 0}
    set lamp ""
    set notes {}
    foreach g [lindex $gates 1] {
        set l [${J}::plain [${J}::get $g lamp]]
        set id [${J}::plain [${J}::get $g id]]
        if {![dict exists $rank $l]} continue
        if {[dict get $rank $l] > [dict get $rank $lamp]} { set lamp $l }
        switch -- $l {
            red { lappend notes [string trim "$id failed [${J}::plain [${J}::get $g failed]]"] }
            amber { lappend notes "$id runs [${J}::plain [${J}::get $g note]]" }
            green { lappend notes "$id passed" }
        }
    }
    set note [expr {[llength $notes] ? "the gate: [join $notes {; }]" : ""}]
    set ci [${J}::plain [${J}::get $old lamps ci]]
    list [list o [list gate [list s $lamp] ci [list s $ci]]] [list o [list gate [list s $note] ci [list s ""]]]
}

# A first tick.json from the plan (main) and the floor of a running
# setup, typed. shift: a dict of start, work_end, and qa_end as HH:MM in
# the zone of the plan ("" for unknown); paths: a dict of floor and main
# (the files to write).
proc hangar::tick::init {main floor shift paths} {
    set J hangar::json
    set s {{t} { list s $t }}
    set repos [${J}::get $main repos]
    if {[lindex $repos 0] ne "o"} { set repos {o {}} }
    set rel [${J}::plain [${J}::get $floor release]]
    # The status of each seat: from the floor, else work for each seat of
    # the plan.
    set status [${J}::get $floor status]
    if {[lindex $status 0] ne "o" || ![llength [lindex $status 1]]} {
        set status {}
        foreach who [dict keys [lindex [${J}::get $main seats] 1]] { if {$who in {W M L}} { lappend status $who {s work} } }
        set status [list o $status]
    }
    set seats 0
    dict for {who st} [lindex $status 1] { if {[${J}::plain $st] eq "work"} { incr seats } }
    set cfg [list repos $repos milestone [apply $s $rel] tz [apply $s [${J}::plain [${J}::get $main tz]]]]
    if {[dict get $shift start] ne ""} {
        lappend cfg shift [list o [list start [apply $s [dict get $shift start]] work_end [apply $s [dict get $shift work_end]] qa_end [apply $s [dict get $shift qa_end]]]]
    }
    if {$seats} { lappend cfg seats [list n $seats] }
    lappend cfg history {a {}} authors {o {}} patterns [list o [list done [apply $s {^(ok|PASS|pass)\M}] failed [apply $s {^(?:FAIL|not ok|FAILED)\s*:?\s*(.*)$}]]]
    if {$rel ne ""} { lappend cfg release [apply $s $rel] }
    lappend cfg stores [list o [list floor [apply $s [dict get $paths floor]] main [apply $s [dict get $paths main]]]]
    set out [list config [list o $cfg]]
    # The work of each seat, with no est_min, actual_min, or start: the
    # tool makes them from the estimate line of the issue.
    set work {}
    set w [${J}::get $floor work]
    if {[lindex $w 0] eq "o"} {
        dict for {who v} [lindex $w 1] {
            if {[lindex $v 0] eq "o"} { set v [list o [dict remove [lindex $v 1] est_min actual_min start]] }
            lappend work $who $v
        }
    }
    lappend out work [list o $work] status $status
    # The gates in progress, with the crates in each, and the crates sent back.
    set gates {}
    set back {}
    set prs [lindex [${J}::get $floor prs] 1]
    foreach g [lindex [${J}::get $floor gates] 1] {
        set id [${J}::plain [${J}::get $g id]]
        set in {}
        foreach p $prs {
            if {[${J}::plain [${J}::get $p stage]] eq "gate" && [${J}::plain [${J}::get $p gate]] eq $id} {
                lappend in [apply $s "[${J}::plain [${J}::get $p repo]]/[${J}::plain [${J}::get $p n]]"]
            }
        }
        set e [list id [apply $s $id] note [apply $s [${J}::plain [${J}::get $g note]]]]
        set since [${J}::plain [${J}::get $g since]]
        if {$since ne ""} { lappend e start [apply $s $since] }
        set total [${J}::plain [${J}::get $g checks total]]
        if {$total ne ""} { lappend e checks [list n $total] }
        lappend e log {s {}} prs [list a $in]
        lappend gates [list o $e]
    }
    foreach p $prs {
        if {[${J}::plain [${J}::get $p stage]] eq "back"} { lappend back [apply $s "[${J}::plain [${J}::get $p repo]]/[${J}::plain [${J}::get $p n]]"] }
    }
    lappend out gates [list a $gates] back [list a $back]
    set q [${J}::get $main queue]
    lappend out queue [expr {$q eq "" ? {o {}} : $q}]
    list o $out
}
