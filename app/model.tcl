# SPDX-License-Identifier: MIT
#
# The model of the data: the page gives the app Tcl lists and dicts, and
# these pure functions make them safe before any drawing. A value of the
# data is never a key of an array or a dict without a check here: an
# unknown kind, stage, status, or state gets a default, and an entry that
# is not a dict is dropped. One bad entry never stops the page.

namespace eval floor::model {
    namespace export grip approach keepClear nowText age helpers clock mins workEst prEst get kind clean cleanList status relstate counts numbers issueText workRef benchWords wrap title repoNames tokens fuel teamTokens short gates gateIndex runText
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

# The numbers of the day, from the key counts of the data when it has
# them, else from the lists of today: merged (the PRs merged today; else
# the crates in CI or shipped), open (the open issues of the milestone of
# today; else dock), closed (the closed issues of that milestone; "" when
# unknown), and by_repo (a dict of a repo and its merges; empty when
# unknown). The page and the board use only these names.
proc floor::model::numbers {floor} {
    set c [get $floor counts]
    set n0 {{v} { expr {[string is integer -strict $v] && $v >= 0} }}
    set m [get $c merged]
    if {![apply $n0 $m]} {
        set cnt [counts $floor]
        set m [expr {[dict get $cnt ci] + [dict get $cnt shipped]}]
    }
    set o [get $c issues_open]
    if {![apply $n0 $o]} {
        set o [get $floor dock 0]
        if {![apply $n0 $o]} { set o 0 }
    }
    set cl [get $c issues_closed]
    if {![apply $n0 $cl]} { set cl "" }
    set by [dict create]
    set b [get $c merged_by_repo]
    if {![catch {dict size $b}]} {
        dict for {r k} $b { if {[apply $n0 $k]} { dict set by $r $k } }
    }
    dict create merged $m open $o closed $cl by_repo $by
}

# The issues as words: "28 closed, 20 open", or "20 open" when the
# closed count is unknown.
proc floor::model::issueText {num} {
    set o [dict get $num open]
    set cl [dict get $num closed]
    expr {$cl eq "" ? "$o open" : "$cl closed, $o open"}
}

# The issue or PR of the work of now of a seat: a dict of repo and n, or
# {} when the data names none.
proc floor::model::workRef {floor who} {
    set r [get [get $floor workref] $who]
    if {[catch {dict size $r}] || ![string is integer -strict [get $r n]] || [get $r repo] eq ""} { return {} }
    dict create repo [get $r repo] n [get $r n]
}

# The minutes as words: 40 min, 2 h, or 1 h 20 min.
proc floor::model::mins {m} {
    set m [expr {max(0, round($m))}]
    set h [expr {$m / 60}]
    set r [expr {$m % 60}]
    if {!$h} { return "$r min" }
    expr {$r ? "$h h $r min" : "$h h"}
}

# The text of the work of now of a seat: the key work of the floor
# first (the coordinator writes it at each update), else the "now" item
# of the queue of the plan (queue: a dict of session name to a list of
# {state text}; name: the label of the seat; a session matches when its
# name starts with the label). "" for none.
proc floor::model::nowText {floor queue who name} {
    set w [get [get $floor work] $who]
    if {$w ne ""} { return $w }
    if {$name eq "" || [catch {dict size $queue}]} { return "" }
    dict for {sess items} $queue {
        if {[string first [string tolower $name] [string tolower $sess]] != 0} continue
        foreach item $items {
            if {[lindex $item 0] eq "now"} { return [lindex $item 1] }
        }
    }
    return ""
}

# The age of the data as words, for a bubble: "" when the data is at
# most 20 minutes old (or has no time), else "25 min ago", "3 h ago", or
# "2 days ago".
proc floor::model::age {floor} {
    set now [get $floor now 0]
    set up [get $floor updated_s 0]
    if {![string is integer -strict $up] || $up <= 0 || ![string is integer -strict $now]} { return "" }
    set m [expr {($now - $up) / 60}]
    if {$m <= 20} { return "" }
    if {$m < 120} { return "$m min ago" }
    if {$m < 2880} { return "[expr {$m / 60}] h ago" }
    return "[expr {$m / 1440}] days ago"
}

# The helpers of a seat (build agents of its session): a list of dicts
# of t, repo, and n, at most 3, with a text or a ref each.
proc floor::model::helpers {floor who} {
    set list [get [get $floor helpers] $who]
    if {[catch {llength $list}]} { return {} }
    set out {}
    foreach h $list {
        if {[catch {dict size $h}]} continue
        set e [dict create t [get $h t] repo [get $h repo] n [get $h n]]
        if {![string is integer -strict [dict get $e n]] || [dict get $e repo] eq ""} { dict set e repo ""; dict set e n "" }
        if {[dict get $e t] eq "" && [dict get $e repo] eq ""} continue
        lappend out $e
        if {[llength $out] == 3} break
    }
    return $out
}

# The clock of the estimates and the forecast: now, or the time of the
# data (updated_s) when the data is more than one hour old, so that an
# old floor does not count the hours since its last write.
proc floor::model::clock {floor} {
    set now [get $floor now 0]
    set up [get $floor updated_s 0]
    if {[string is integer -strict $up] && $up > 0 && [string is integer -strict $now] && $now > $up + 3600} { return $up }
    return $now
}

# A good count of minutes: a whole number from 1 to 100000.
proc floor::model::goodMin {v} {
    expr {[string is integer -strict $v] && $v > 0 && $v <= 100000}
}

# The estimate of the work of now of a seat: {} when the data has none,
# else a dict of est (minutes), used (the minutes since its start, or ""
# with no start), over (1 when used is more than est), and text ("25 of
# 40 min", with "▲ over" when over, so that the mark does not depend on
# color), and short (the same in few letters: "25/40 min", "50/40 min ▲").
proc floor::model::workEst {floor who} {
    set w [get [get $floor workest] $who]
    if {[catch {dict size $w}]} { return {} }
    set est [get $w est_min]
    if {![goodMin $est]} { return {} }
    set st [get $w start_s]
    set now [clock $floor]
    set used ""
    if {[string is integer -strict $st] && $st > 0 && [string is integer -strict $now] && $now >= $st} {
        set used [expr {($now - $st) / 60}]
    }
    set over [expr {$used ne "" && $used > $est}]
    set text [expr {$used eq "" ? "estimate [mins $est]" : "[mins $used] of [mins $est]"}]
    if {$over} { append text "  ▲ over" }
    set short [expr {$used eq "" ? "est [mins $est]" : "$used/$est min"}]
    if {$over} { append short " ▲" }
    dict create est $est used $used over $over text $text short $short
}

# The estimate and the actual time of a crate (a PR of the floor): {}
# when it has no estimate, else a dict of est, actual (or ""), over, and
# text ("estimate 40 min, took 1 h 5 min  ▲ over").
proc floor::model::prEst {p} {
    set est [get $p est_min]
    if {![goodMin $est]} { return {} }
    set act [get $p actual_min]
    if {![goodMin $act]} { set act "" }
    set over [expr {$act ne "" && $act > $est}]
    set text "estimate [mins $est]"
    if {$act ne ""} { append text ", took [mins $act]" }
    if {$over} { append text "  ▲ over" }
    dict create est $est actual $act over $over text $text
}

# The crates on the bench of a seat, as words: a list of dicts of repo,
# n, t (the title), now (1 for the crate of the work of now), and word
# (its state: "in work", "waits for the gate", or "sent back"). The crate
# of the work of now comes last: the bubble names it already.
proc floor::model::benchWords {floor who} {
    set ref [workRef $floor $who]
    set out {}
    set prs [get $floor prs]
    if {[catch {llength $prs}]} { return {} }
    foreach p $prs {
        if {[catch {dict size $p}] || [get $p who] ne $who} continue
        set st [get $p stage]
        if {$st ni {bench back}} continue
        set now [expr {[dict size $ref] > 0 && [get $p repo] eq [dict get $ref repo] && [get $p n] eq [dict get $ref n]}]
        set word [expr {$st eq "back" ? "sent back" : ($now ? "in work" : "waits for the gate")}]
        lappend out [dict create repo [get $p repo] n [get $p n] t [get $p t] now $now word $word]
    }
    concat [lmap e $out { if {[dict get $e now]} continue; set e }] [lmap e $out { if {![dict get $e now]} continue; set e }]
}

# A text in lines of at most chars characters, broken between words, in
# at most max lines. Only the last line is cut, with an ellipsis, and only
# when the text does not fit. A word longer than a line is cut.
proc floor::model::wrap {text chars max} {
    set lines {}
    set line ""
    set words [regexp -all -inline {\S+} $text]
    set i 0
    foreach w $words {
        set try [expr {$line eq "" ? $w : "$line $w"}]
        if {[string length $try] <= $chars} { set line $try; incr i; continue }
        if {$line ne ""} { lappend lines $line }
        set line $w
        incr i
        if {[llength $lines] == $max} break
    }
    if {[llength $lines] < $max && $line ne ""} { lappend lines $line; set line "" }
    set lines [lmap l $lines { expr {[string length $l] > $chars ? "[string range $l 0 [expr {$chars - 2}]]…" : $l} }]
    if {$i < [llength $words] || $line ne ""} {
        set last [lindex $lines end]
        if {[string length $last] > $chars - 1} {
            set last [string range $last 0 [expr {$chars - 2}]]
            set sp [string last " " $last]
            if {$sp > 0} { set last [string range $last 0 [expr {$sp - 1}]] }
        }
        lset lines end "[string trimright $last]…"
    }
    return $lines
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

# The color of a gauge for a part of the context window (0 to 1): green
# below 0.6, amber from 0.6, red from 0.85.
proc floor::model::fuel {frac} {
    expr {$frac >= 0.85 ? "red" : ($frac >= 0.6 ? "amber" : "green")}
}

# The tokens of a seat from the key tokens of the floor: a dict of frac
# (the part of the context window in use, 0 to 1), level (the color of
# fuel), out (the output tokens of the day, or "" when unknown), and at
# (the time of the numbers, as text). A seat with no valid frac gives ""
# and shows no gauge.
proc floor::model::tokens {floor who} {
    set t [get [get $floor tokens] $who]
    set frac [get $t context]
    if {![string is double -strict $frac] || $frac < 0} { return "" }
    set frac [expr {min(1.0, double($frac))}]
    set out [get $t out_today]
    if {![string is integer -strict $out] || $out < 0} { set out "" }
    dict create frac $frac level [fuel $frac] out $out at [get $t at_et]
}

# The output tokens of the day of the team: the sum of the seats that
# have the number, or "" when no seat has it.
proc floor::model::teamTokens {floor} {
    set sum ""
    foreach who {L M W} {
        set t [tokens $floor $who]
        if {$t ne "" && [dict get $t out] ne ""} { set sum [expr {($sum eq "" ? 0 : $sum) + [dict get $t out]}] }
    }
    return $sum
}

# A count of tokens in a few letters: 950, 12K, 228K, 1.2M, 14M.
proc floor::model::short {n} {
    if {![string is wide -strict $n] || $n < 0} { return "" }
    if {$n < 1000} { return $n }
    if {$n < 1000000} { return "[expr {int(round($n / 1000.0))}]K" }
    if {$n < 10000000} { return "[format %.1f [expr {$n / 1000000.0}]]M" }
    return "[expr {int(round($n / 1000000.0))}]M"
}

# The gates of the floor: a list of 1 to 4 dicts of id label lamp note
# since_s done total failed. A floor with no gates has the one gate of
# lamps.gate and lamp_notes.gate, so old data works. A lamp other than
# green, amber, or red is empty.
proc floor::model::gates {floor} {
    set out {}
    set list [get $floor gates]
    if {[catch {llength $list}]} { set list {} }
    foreach g $list {
        if {[llength $out] >= 4} break
        if {[catch {dict size $g}]} continue
        set e [dict create]
        foreach k {id label lamp note since_s done total failed} { dict set e $k [get $g $k] }
        if {[dict get $e lamp] ni {green amber red}} { dict set e lamp "" }
        if {[dict get $e label] eq ""} { dict set e label [dict get $e id] }
        lappend out $e
    }
    if {![llength $out]} {
        set lamp [get [get $floor lamps] gate]
        set out [list [dict create id "" label "" lamp [expr {$lamp in {green amber red} ? $lamp : ""}] note [get [get $floor lamp_notes] gate] since_s 0 done "" total "" failed ""]]
    }
    return $out
}

# The place in gates of the gate of a crate: the gate with its id, or the
# first gate.
proc floor::model::gateIndex {gates crate} {
    set id [get $crate gate]
    set k 0
    foreach g $gates {
        if {$id ne "" && [get $g id] eq $id} { return $k }
        incr k
    }
    return 0
}

# The progress of the run of a gate at the time now (seconds): "25/41",
# then the time since its start, such as "12 min" or "1 h 5 min". "" when
# the gate has no numbers.
proc floor::model::runText {gate now} {
    set parts {}
    set done [get $gate done]
    set total [get $gate total]
    if {[string is integer -strict $total] && $total > 0 && [string is integer -strict $done]} { lappend parts "$done/$total" }
    set since [get $gate since_s 0]
    if {[string is integer -strict $since] && $since > 0 && [string is integer -strict $now] && $now >= $since} {
        set s [expr {$now - $since}]
        lappend parts [expr {$s >= 3600 ? "[expr {$s / 3600}] h [expr {($s % 3600) / 60}] min" : "[expr {$s / 60}] min"}]
    }
    join $parts "  "
}

# ---- the walk of a worker who carries a crate. The hands of the carry
# pose are 9 units in front of the feet, so a worker who holds a crate
# with its center at cx stands at cx - d * 9u, and faces d.

# The place and the facing of a worker at x0 who takes a crate with its
# center at cx: it faces the crate, so it does not turn on the way.
proc floor::model::grip {cx x0 u} {
    set d [expr {$cx >= $x0 ? 1 : -1}]
    list [expr {$cx - $d * 9 * $u}] $d
}

# The walk to the place of the grip: part p (0 to 1) of the way from x0.
proc floor::model::approach {x0 lock p} {
    expr {$x0 + ($lock - $x0) * min(1.0, max(0.0, double($p)))}
}

# The end of a walk from x to target that keeps gap from each other
# worker (at the x of others): the walk stops before it reaches one. A
# worker never walks through another one.
proc floor::model::keepClear {x target others gap} {
    foreach o $others {
        if {$o >= $x && $target > $o - $gap} { set target [expr {max($x, $o - $gap)}] }
        if {$o < $x && $target < $o + $gap} { set target [expr {min($x, $o + $gap)}] }
    }
    return $target
}
