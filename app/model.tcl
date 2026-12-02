# SPDX-License-Identifier: MIT
#
# The model of the data: the page gives the app Tcl lists and dicts, and
# these pure functions make them safe before any drawing. A value of the
# data is never a key of an array or a dict without a check here: an
# unknown kind, stage, status, or state gets a default, and an entry that
# is not a dict is dropped. One bad entry never stops the page.

namespace eval floor::model {
    namespace export get kind clean cleanList status relstate counts title repoNames
    # The kinds of a river entry; any other kind is "note".
    variable KINDS {merged problem fixed decision design you release note}
    # The keys that the app reads from each list of the data.
    variable KEYS {
        RIVER {time day hour kind refs head body}
        PLAN {th s d who t}
        QUESTIONS {id from time text options answer}
        INBOX {time from text reply}
    }
}

# The value of key k of dict d, or def when d is no dict or has no k.
proc floor::model::get {d k {def ""}} {
    if {[catch {dict exists $d $k} ok] || !$ok} { return $def }
    return [dict get $d $k]
}

# The kind of a river entry: a known kind, else "note".
proc floor::model::kind {k} {
    variable KINDS
    expr {$k in $KINDS ? $k : "note"}
}

# Keeps only the dicts of a list, each with each key of keys (empty when
# missing). A value that is no list gives an empty list.
proc floor::model::cleanList {list keys} {
    if {[catch {llength $list}]} { return {} }
    set out {}
    foreach e $list {
        if {[catch {dict size $e}]} continue
        foreach k $keys { if {![dict exists $e $k]} { dict set e $k "" } }
        lappend out $e
    }
    return $out
}

# The whole data made safe: a dict with the keys RIVER PLAN QUESTIONS
# INBOX THEMES NOW QUEUE FLOOR, as the page sets them, gives the same
# dict with safe values.
proc floor::model::clean {data} {
    variable KEYS
    set out [dict create]
    dict for {name keys} $KEYS { dict set out $name [cleanList [get $data $name] $keys] }
    set river {}
    foreach e [dict get $out RIVER] {
        dict set e kind [kind [dict get $e kind]]
        foreach v {refs body} { if {[catch {llength [dict get $e $v]}]} { dict set e $v {} } }
        lappend river $e
    }
    dict set out RIVER $river
    set qs {}
    foreach q [dict get $out QUESTIONS] {
        if {[catch {llength [dict get $q options]}]} { dict set q options {} }
        lappend qs $q
    }
    dict set out QUESTIONS $qs
    set themes [get $data THEMES]
    dict set out THEMES [expr {[catch {llength $themes}] ? {} : $themes}]
    set now [get $data NOW]
    if {[catch {llength [get $now test]}]} { set now [dict create test {}] }
    dict set out NOW [dict create test [get $now test]]
    dict set out QUEUE [cleanQueue [get $data QUEUE]]
    set f [get $data FLOOR]
    dict set out FLOOR [expr {[catch {dict size $f}] ? {} : $f}]
    return $out
}

# The queue: a session name -> a list of pairs {state text}.
proc floor::model::cleanQueue {queue} {
    set q [dict create]
    if {[catch {dict size $queue}]} { return $q }
    dict for {who items} $queue {
        if {[catch {llength $items}]} continue
        set keep {}
        foreach it $items { if {![catch {llength $it} n] && $n == 2} { lappend keep $it } }
        dict set q $who $keep
    }
    return $q
}

# The status of a seat: work, qa, or off. A missing or other value is work.
proc floor::model::status {floor who} {
    set v [get [get $floor status] $who]
    expr {$v in {work qa off} ? $v : "work"}
}

# The state of the release: idle, building, publishing, or released. With
# no state, the plane leaves at the end of QA.
proc floor::model::relstate {floor} {
    set st [get $floor release_state]
    if {$st in {idle building publishing released}} { return $st }
    set qe [get [get $floor shift] qa_end_s 0]
    set now [get $floor now 0]
    if {[string is integer -strict $qe] && [string is integer -strict $now] && $qe > 0 && $now > $qe} { return released }
    return idle
}

# The counts of the crates by stage (bench gate ci shipped back; any other
# stage counts as bench), and the last shipped PR (by its time) or "".
proc floor::model::counts {floor} {
    set cnt [dict create bench 0 gate 0 ci 0 shipped 0 back 0]
    set last ""
    set lasts -1
    set prs [get $floor prs]
    if {[catch {llength $prs}]} { set prs {} }
    foreach p $prs {
        if {[catch {dict size $p}]} continue
        set st [get $p stage]
        dict incr cnt [expr {[dict exists $cnt $st] ? $st : "bench"}]
        if {$st eq "shipped"} {
            set s [get $p since_s 0]
            if {![string is integer -strict $s]} { set s 0 }
            if {$s > $lasts} { set lasts $s; set last $p }
        }
    }
    dict set cnt last $last
    return $cnt
}

# The heading: the title of the data, or "Hangar Floor".
proc floor::model::title {title} {
    expr {$title eq "" ? "Hangar Floor" : $title}
}

# The repos as words: "a", "a and b", "a, b, and c".
proc floor::model::repoNames {repos} {
    if {[llength $repos] < 3} { return [join $repos " and "] }
    return "[join [lrange $repos 0 end-1] {, }], and [lindex $repos end]"
}
