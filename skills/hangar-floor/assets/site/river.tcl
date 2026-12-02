# river.tcl: built by tools/build-app.tcl from app/ (the order of app/files.list).
# Edit the files of app/, not this file.

# ---- app/color.tcl ----
# SPDX-License-Identifier: MIT
#
# Colors and eases of the floor, as pure functions: a mix of two colors
# #rrggbb at a part t from 0 to 1, and an ease in and out. The drawing
# code and the sky use them; they have no state and need no Tk.

namespace eval floor::color {
    namespace export mix ease
}

# The color between a and b at t (0 gives a, 1 gives b), clamped.
proc floor::color::mix {a b t} {
    scan $a #%2x%2x%2x r1 g1 b1
    scan $b #%2x%2x%2x r2 g2 b2
    set t [expr {max(0.0, min(1.0, $t))}]
    format #%02x%02x%02x [expr {int($r1 + ($r2 - $r1) * $t)}] [expr {int($g1 + ($g2 - $g1) * $t)}] [expr {int($b1 + ($b2 - $b1) * $t)}]
}

# A cubic ease in and out of t from 0 to 1, clamped.
proc floor::color::ease {t} {
    set t [expr {max(0.0, min(1.0, $t))}]
    expr {$t < 0.5 ? 4 * $t * $t * $t : 1 - pow(-2 * $t + 2, 3) / 2}
}

# ---- app/model.tcl ----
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

# ---- app/sky.tcl ----
# SPDX-License-Identifier: MIT
#
# The light of the scene from the sun, as pure functions. The page gives
# the elevation of the real sun at the place of the page; the dark of the
# scene goes from 0 (day) through 1 (dusk) to 2 (night). The palette
# mixes three sets of colors (day, dusk, night) by the dark, and the sky
# is twenty bands from the top colors to the horizon colors, then the
# weather: grey for cloud, a cool tone for rain, pale fog low down. It uses
# floor::color and floor::model::get.

namespace eval floor::sky {
    namespace export dark palette band
    # The palettes of day, dusk (warm and dim), and night.
    variable DAY {sky0 #7ea6d6 sky1 #a8c4e4 sky2 #dcd4e2 sky3 #f4d8b0 hill #9c92bf hill2 #8076a6 pier #4b4272 wall #6d6394
        wall2 #5d5385 mach #40386a mach2 #312a56 ground #2f2748 edge #8a7fb4 shade #221c38}
    variable DUSK {sky0 #24204a sky1 #4a3366 sky2 #9a4f6e sky3 #e0885e hill #3a2c52 hill2 #2c2242 pier #211a36 wall #3a2d56
        wall2 #31264b mach #2a2044 mach2 #1f1836 ground #241b36 edge #6f5a8f shade #150f22}
    variable NIGHT {sky0 #080a1c sky1 #10142e sky2 #1a1d3e sky3 #262650 hill #141530 hill2 #0f1026 pier #0b0b1c wall #1b1a36
        wall2 #16152d mach #15142c mach2 #0f0e22 ground #0c0b1a edge #2e2c52 shade #060510}
}

# The dark of the scene from the floor data: the sun (key sky, elev) when
# there is one: night below -12 degrees, a deep blue twilight to -6, the
# dusk bands to 0, a warm low sun to 8, then day. Old data with no sky
# follows the shift (work_end_s, qa_end_s, now).
proc floor::sky::dark {floor} {
    set e [floor::model::get [floor::model::get $floor sky] elev]
    if {[string is double -strict $e]} {
        if {$e <= -12} { return 2.0 }
        if {$e <= -6} { return [expr {2.0 - 0.6 * ($e + 12) / 6.0}] }
        if {$e <= 0} { return [expr {1.4 - 0.4 * ($e + 6) / 6.0}] }
        if {$e <= 8} { return [expr {1.0 - 0.75 * $e / 8.0}] }
        if {$e <= 20} { return [expr {0.25 - 0.25 * ($e - 8) / 12.0}] }
        return 0.0
    }
    set p 0.0
    set sh [floor::model::get $floor shift]
    set we [floor::model::get $sh work_end_s 0]
    set qe [floor::model::get $sh qa_end_s 0]
    set now [floor::model::get $floor now 0]
    if {[string is integer -strict $we] && [string is integer -strict $qe] && [string is integer -strict $now] && $we > 0 && $qe > $we && $now > 0} {
        if {$now < $we - 13 * 3600} { set p 2.0 } \
        elseif {$now < $we - 3600} { set p 0.0 } \
        elseif {$now < $we} { set p [expr {($now - ($we - 3600)) / 3600.0}] } \
        elseif {$now < $qe} { set p [expr {1 + 0.75 * ($now - $we) / double($qe - $we)}] } \
        else { set p 2.0 }
    }
    return $p
}

# The palette at the dark p, as a dict of the color names, with dark (p),
# lampk (the lamps, 0 off to 1 on: on below about -1 degrees with a short
# ease; with no sun, on from a dark of 1.3), and lit (1 when lampk > 0).
proc floor::sky::palette {p elev} {
    variable DAY
    variable DUSK
    variable NIGHT
    set p [expr {max(0.0, min(2.0, $p))}]
    set out [dict create]
    dict for {k day} $DAY {
        if {$p <= 1} {
            dict set out $k [floor::color::mix $day [dict get $DUSK $k] [floor::color::ease $p]]
        } else {
            dict set out $k [floor::color::mix [dict get $DUSK $k] [dict get $NIGHT $k] [floor::color::ease [expr {$p - 1}]]]
        }
    }
    dict set out dark $p
    set lampk [expr {[string is double -strict $elev] ? max(0.0, min(1.0, (1.0 - $elev) / 4.0)) : ($p >= 1.3 ? 1.0 : 0.0)}]
    dict set out lampk $lampk
    dict set out lit [expr {$lampk > 0}]
    return $out
}

# The color of band k (0 at the top, 19 at the horizon) at the dark p, with
# the weather wx (a dict of floor::weather::of, or "" for none).
proc floor::sky::band {k p wx} {
    variable DAY
    variable DUSK
    variable NIGHT
    set u [expr {$k / 19.0 * 3}]
    set a [expr {min(2, int($u))}]
    set t [expr {$u - $a}]
    set b [expr {$a + 1}]
    set lerp {{pal a b t} { floor::color::mix [dict get $pal sky$a] [dict get $pal sky$b] $t }}
    if {$p <= 1} {
        set col [floor::color::mix [apply $lerp $DAY $a $b $t] [apply $lerp $DUSK $a $b $t] [floor::color::ease $p]]
    } else {
        set col [floor::color::mix [apply $lerp $DUSK $a $b $t] [apply $lerp $NIGHT $a $b $t] [floor::color::ease [expr {$p - 1}]]]
    }
    if {$wx eq ""} { return $col }
    set day [dict get $wx day]
    set cl [dict get $wx cloud]
    if {$cl > 0.3} { set col [floor::color::mix $col [floor::color::mix #262534 #b8b4c6 $day] [expr {0.8 * ($cl - 0.3) / 0.7}]] }
    if {[dict get $wx kind] in {rain storm}} { set col [floor::color::mix $col [floor::color::mix #1c2236 #8c96b4 $day] 0.18] }
    if {[dict get $wx kind] eq "fog" && $k > 8} { set col [floor::color::mix $col [floor::color::mix #383650 #d4d0dc $day] [expr {0.06 * ($k - 8)}]] }
    return $col
}

# ---- app/weather.tcl ----
# SPDX-License-Identifier: MIT
#
# The weather of the data, made safe, as a pure function. The page calls
# no weather service: the coordinator writes the key weather of the floor.
# The result has a known kind, a cloud cover from 0 to 1 (a default for
# each kind), the wind as a speed across the windows (vx, pixels a step:
# east is at the left), and the light of the day (0 night to 1 day). It
# uses floor::model::get.

namespace eval floor::weather {
    namespace export of
    variable KINDS {clear clouds rain snow fog storm}
    variable COVER {clear 0.1 clouds 0.6 rain 0.9 snow 0.85 fog 0.5 storm 1.0}
}

# The weather of the floor data at the dark p of the scene (for old data
# with no sun).
proc floor::weather::of {floor p} {
    variable KINDS
    variable COVER
    set w [floor::model::get $floor weather]
    set kind [floor::model::get $w kind clear]
    if {$kind ni $KINDS} { set kind clear }
    set cl [floor::model::get $w cloud]
    if {![string is double -strict $cl]} { set cl [dict get $COVER $kind] }
    set cl [expr {max(0.0, min(1.0, double($cl)))}]
    if {$kind eq "clear"} { set cl [expr {min($cl, 0.35)}] }
    if {$kind in {rain storm}} { set cl [expr {max($cl, 0.85)}] }
    set mph [floor::model::get $w wind_mph]
    if {![string is double -strict $mph]} { set mph 3 }
    set dir [floor::model::get $w wind_dir]
    if {![string is double -strict $dir]} { set dir 270 }
    set e [floor::model::get [floor::model::get $floor sky] elev]
    set day [expr {[string is double -strict $e] ? max(0.0, min(1.0, ($e + 6) / 12.0)) : max(0.0, min(1.0, 1 - $p / 1.4))}]
    # The wind blows toward dir + 180 degrees.
    set toward [expr {($dir + 180) * 3.14159265 / 180}]
    set vx [expr {-sin($toward) * min(40, $mph)}]
    set present [expr {![catch {dict size $w} n] && $n > 0}]
    dict create kind $kind cloud $cl mph $mph vx $vx day $day present $present
}

# ---- app/traffic.tcl ----
# SPDX-License-Identifier: MIT
#
# The air traffic of the windows, as pure functions. Now and then a plane
# takes off, lands, or crosses high over the far airport; the plane of
# the release climbs away from the tarmac (the "hero" pass). Each kind has
# its shape (polygons for the body, the wing, the tail, and one more part),
# its size on the screen, and its count of steps for one pass: big planes
# are far and slow, small ones nearer and quicker. The caller gives the
# random numbers, so a seed gives the same traffic in each run.

namespace eval floor::traffic {
    namespace export shapes choose pos
    variable SHAPES {
    wide   {size 46 n 330 jet 1 body {-50 -3 -45 -9 36 -9 46 -6 50 -2 45 2 -44 2} wing {-8 -1 10 -1 -14 7 -20 7} tail {-50 -3 -50 -20 -42 -20 -30 -8} extra {-14 3 -2 3 -2 6 -14 6} tip {-17 7} nose {50 -2}}
    narrow {size 36 n 270 jet 1 body {-50 -2 -46 -6 38 -6 46 -4 50 -1 46 1 -44 1} wing {-6 -1 8 -1 -10 5 -15 5} tail {-50 -2 -50 -16 -44 -16 -34 -6} extra {-4 1 6 1 6 4 -4 4} tip {-13 5} nose {50 -1}}
    biz    {size 22 n 190 jet 1 body {-50 -2 -40 -7 30 -7 48 -3 50 0 44 2 -42 2} wing {0 0 12 0 -2 5 -6 5} tail {-50 -2 -48 -18 -38 -18 -36 -16 -44 -16 -38 -6} extra {-34 -9 -18 -9 -18 -5 -34 -5} tip {-4 5} nose {50 0}}
    twin   {size 26 n 210 jet 0 body {-50 -3 -40 -7 36 -7 48 -4 50 -1 44 2 -42 2} wing {-6 -2 10 -2 10 1 -6 1} tail {-50 -3 -48 -18 -42 -18 -34 -7} extra {12 -7 13 -7 13 3 12 3} tip {10 -1} nose {50 -1}}
    cargo  {size 32 n 250 jet 0 body {-50 -6 -44 -10 34 -10 46 -7 50 -2 44 3 -40 3 -46 -1} wing {-12 -12 18 -12 18 -9 -12 -9} tail {-50 -6 -52 -22 -44 -22 -34 -10} extra {4 -9 18 -9 18 -5 4 -5} tip {18 -10} nose {50 -2}}
    single {size 16 n 150 jet 0 body {-50 -2 -30 -6 20 -8 40 -6 50 -2 40 2 -40 1} wing {-10 -11 20 -11 20 -8 -10 -8} tail {-50 -2 -50 -14 -42 -14 -34 -4} extra {20 2 24 2 24 6 20 6} tip {20 -9} nose {50 -2}}
    heli   {size 15 n 230 jet 0 body {-10 -8 20 -10 34 -4 30 4 -6 4} wing {-40 -14 60 -14 60 -12 -40 -12} tail {-50 -6 -10 -4 -10 -1 -50 -4} extra {-8 7 30 7 30 8 -8 8} tip {30 -4} nose {34 -2}}
    biplane {size 16 n 210 jet 0 body {-50 -2 -30 -5 40 -5 50 -2 40 2 -40 1} wing {-4 -12 22 -12 22 -10 -4 -10} tail {-50 -2 -50 -12 -42 -12 -34 -4} extra {-2 2 24 2 24 4 -2 4} tip {22 -11} nose {50 -2}}
    }
}

# The shapes: a dict of each type -> {size n jet body wing tail extra tip nose}.
proc floor::traffic::shapes {} {
    variable SHAPES
    return $SHAPES
}

# The next pass from five random numbers from 0 to 1 (gap, mix, type,
# kind, and dir), the weather (a dict of floor::weather::of), the wind
# direction of the data ("" for none), and quiet (1 when all are off).
# The result: type, kind (takeoff landing cruise), dir (1 to the right),
# and gap (the steps of 0.1 s to the next pass: 40 to 120 s, two times in
# rain or snow, two and a half when quiet).
proc floor::traffic::choose {rand wx wind quiet} {
    lassign $rand rg r rt rk rd
    set kind [dict get $wx kind]
    set mul [expr {($kind in {rain snow} ? 2.0 : 1.0) * ($quiet ? 2.5 : 1.0)}]
    set gap [expr {int((400 + $rg * 800) * $mul)}]
    set types {wide narrow biz twin cargo single}
    set type [lindex $types [expr {min(5, int($rt * 6))}]]
    if {$r > 0.92} { set type heli } elseif {$r > 0.86} { set type biplane }
    set k [expr {$rk < 0.55 ? "takeoff" : ($rk < 0.8 ? "landing" : "cruise")}]
    if {$type in {heli biplane}} { set k cruise }
    if {$k eq "cruise" && ([dict get $wx cloud] > 0.8 || $kind eq "fog") && $type ne "heli"} { set k takeoff }
    # Into the wind: a wind from the west (the right) sends them to the right.
    set dir [expr {[string is double -strict $wind] ? ($wind >= 180 ? 1 : -1) : ($rd < 0.5 ? 1 : -1)}]
    dict create type $type kind $k dir $dir gap $gap
}

# The place, the pitch (degrees), the scale, and the heading of a plane at
# p (0 to 1) of its pass. pass: a dict of type kind dir yc; band: the
# window band {x0 x1 top sill R yr} (yr: the runway).
proc floor::traffic::pos {pass band p} {
    lassign $band x0 x1 top sill R yr
    set type [dict get $pass type]
    set kind [dict get $pass kind]
    set dir [dict get $pass dir]
    set w [expr {$x1 - $x0}]
    set xs [expr {$dir > 0 ? $x0 + 0.12 * $w : $x1 - 0.12 * $w}]
    set roll [expr {0.33 * $w}]
    set yx [expr {$top + 0.06 * $R}]
    switch -- $kind {
        takeoff - landing {
            set h $dir
            set q $p
            if {$kind eq "landing"} { set h [expr {-$dir}]; set q [expr {1 - $p}]; set xs [expr {$h > 0 ? $x0 + 0.12 * $w : $x1 - 0.12 * $w}] }
            if {$q < 0.4} {
                set x [expr {$xs + $h * $roll * pow($q / 0.4, 2)}]
                set y $yr
                set pitch [expr {$q > 0.32 ? 7 * ($q - 0.32) / 0.08 : 0}]
            } else {
                set k [expr {($q - 0.4) / 0.6}]
                set x [expr {$xs + $h * ($roll + $k * (0.75 * $w))}]
                set y [expr {$yr - ($yr - $yx) * pow($k, 1.4)}]
                set pitch 7
            }
            if {$kind eq "landing"} { set pitch [expr {$q < 0.4 ? 0 : 3}] }
            return [list $x $y $pitch 1.0 [expr {$kind eq "landing" ? -$dir : $dir}]]
        }
        cruise {
            set x [expr {$dir > 0 ? $x0 - 60 + $p * ($w + 120) : $x1 + 60 - $p * ($w + 120)}]
            set y [expr {$type eq "heli" ? $yr - 0.16 * $R : [dict get $pass yc]}]
            return [list $x $y 0 1.0 $dir]
        }
        hero {
            set xd [expr {$x0 + 0.68 * $w}]
            set x [expr {$xd + $p * (0.4 * $w)}]
            set y [expr {$yr - 0.05 * $R - ($yr - $yx) * pow($p, 1.2)}]
            return [list $x $y [expr {8 - 3 * $p}] [expr {1.1 - 0.75 * $p}] 1]
        }
    }
    return [list $x0 $yr 0 1.0 1]
}

# ---- app/exchange.tcl ----
# SPDX-License-Identifier: MIT
#
# The timeline of an exchange of talk, as pure functions. A message or a
# file goes from one seat to another seat or to all, one time, when its
# entry is new. The frames are at thirty a second: the sender turns and
# marks (to fly0), the token flies (fly0 to fly1), the receiver takes it
# (to end), and the bubbles hold the text (to hold). A seat that is off,
# or not on the floor, takes no part.

namespace eval floor::exchange {
    namespace export frames cast phase
    variable FRAMES {msg,fly0 8 msg,fly1 32 msg,end 48 msg,hold 138 file,fly0 14 file,fly1 38 file,end 54 file,hold 144}
}

# The frame table as a flat list for `array set`: kind,name -> frame.
proc floor::exchange::frames {} {
    variable FRAMES
    return $FRAMES
}

# The receivers of an entry from a seat to a seat or "all", with present
# the seats that can take part. An empty list: the entry does not play.
proc floor::exchange::cast {from to present} {
    if {$from ni $present} { return {} }
    if {$to ne "all" && $to ni $present} { return {} }
    set out {}
    foreach o [expr {$to eq "all" ? {W M L} : [list $to]}] {
        if {$o ne $from && $o in $present} { lappend out $o }
    }
    return $out
}

# The phase of an exchange of a kind (msg or file) at frame t: mark, fly,
# land, hold, or done. With reduced motion the whole exchange is a hold
# of 90 frames.
proc floor::exchange::phase {kind t {reduced 0}} {
    variable FRAMES
    set f [dict create {*}$FRAMES]
    if {$reduced} { return [expr {$t < 90 ? "hold" : "done"}] }
    if {$t < [dict get $f $kind,fly0]} { return mark }
    if {$t < [dict get $f $kind,fly1]} { return fly }
    if {$t < [dict get $f $kind,end]} { return land }
    if {$t < [dict get $f $kind,hold]} { return hold }
    return done
}

# ---- app/board.tcl ----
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

# ---- app/burn.tcl ----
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

# ---- app/layout.tcl ----
# SPDX-License-Identifier: MIT
#
# The layout of the floor from the size of the canvas, as numbers only. A
# row is one street of the hall: the windows (top to sill), a band for the
# signs and the bubbles, the workers, and the floor (fy). The unit u comes
# from the width of a bench, so the people are as big as the room allows.
# Over the windows is the strip of the flip board. A wide canvas has one
# row with the five stations; a narrow one has three rows and scrolls.
# The gate takes more width for each gate after the first (up to 4), and
# the benches, the CI, and shipping give it that width.
#
# One grid for the edges and the gaps: the edge of each station is on a
# step of GRID pixels (the last station ends at the width of the canvas),
# and each line of a row (top, sill, head, by, fy, ret, bot) is on a whole
# pixel. So two stations do not meet at a half pixel, and the lines of the
# drawing that start from them stay sharp.

namespace eval floor::layout {
    namespace export rows boardHeight gauge
    variable HUD 46
    variable FOOT 66
    variable GRID 2
}

# The height of the strip of the flip board: three rows wide, two narrow.
proc floor::layout::boardHeight {W} {
    expr {$W >= 760 ? 104 : 76}
}

# The layout of a canvas of W x H: a dict of hud (the top bar), board (the
# strip {y0 y1}), u (the unit), H (the height to draw, larger than the
# canvas when it scrolls), and rows: a list of dicts top fy bot kinds seed
# sill u bu by ret head edges, where edges is a dict of each station ->
# {x width}. ng: the count of gates, 1 to 4.
proc floor::layout::rows {W H {ng 1}} {
    variable HUD
    variable FOOT
    variable GRID
    set bandh [expr {$W >= 1200 ? 132 : 158}]
    set bh [boardHeight $W]
    set ng [expr {[string is integer -strict $ng] ? max(1, min(4, $ng)) : 1}]
    set e [expr {$ng - 1}]
    if {$W >= 760} {
        set hw [expr {$W * 0.15}]
        set fy [expr {$H - $FOOT - 60}]
        set u [expr {max(1.3, min(3.4, ($hw - 12) / 60.0, ($fy - $HUD - $bh - $bandh - 90) / 63.0))}]
        set rows [list [dict create top [expr {$HUD + $bh}] fy $fy bot $H kinds [list dock .09 bench [expr {.3 - .03 * $e}] gate [expr {.16 + .07 * $e}] ci [expr {.19 - .02 * $e}] ship [expr {.26 - .02 * $e}]] seed 1 sill [expr {$fy - 63 * $u - $bandh}]]]
    } else {
        set hw [expr {$W * 0.35}]
        set u [expr {max(1.2, min(2.6, ($hw - 12) / 60.0))}]
        set y [expr {$HUD + $bh}]
        set rows {}
        set gk [expr {$ng > 1 ? {gate .72 ci .28} : {gate .55 ci .45}}]
        foreach {kinds seed below} [list {dock .3 bench .7} 1 60 $gk 2 30 {ship 1.0} 3 [expr {$FOOT + 30}]] {
            set win [expr {$seed == 1 ? 96 : 70}]
            set sill [expr {$y + $win}]
            set fyr [expr {$seed == 3 ? $sill + 40 + round(42 * $u) : $sill + $bandh + round(63 * $u)}]
            set bot [expr {$fyr + $below}]
            lappend rows [dict create top $y fy $fyr bot $bot kinds $kinds seed $seed sill $sill]
            set y [expr {$bot + 6}]
        }
        set H [expr {$y - 6}]
    }
    set out {}
    foreach r $rows {
        set fyr [dict get $r fy]
        set bu [expr {min($u, 2.2)}]
        dict set r u $u
        dict set r bu $bu
        foreach k {top sill fy bot} { dict set r $k [expr {round([dict get $r $k])}] }
        set fyr [dict get $r fy]
        dict set r by [expr {round($fyr - 15 * $bu)}]
        dict set r ret [expr {$fyr + 32}]
        dict set r head [expr {round($fyr - 63 * $u)}]
        set x 0
        set edges {}
        set kinds [dict get $r kinds]
        set f 0.0
        foreach {kind frac} $kinds {
            set f [expr {$f + $frac}]
            set x1 [expr {$kind eq [lindex $kinds end-1] ? $W : $GRID * round($W * $f / $GRID)}]
            dict set edges $kind [list $x [expr {$x1 - $x}]]
            set x $x1
        }
        dict set r edges $edges
        lappend out $r
    }
    dict create hud $HUD foot $FOOT board [list $HUD [expr {$HUD + $bh}]] u $u H $H rows $out
}

# The place of the token gauge of a seat on the bench of the seat, the
# space bx .. bx + bw. The gauge hangs at the right of the screen of the
# seat; its line of numbers is under it, centered. The line is "41% ·
# 228K" (FS, 96 pixels at most) when it fits in the space, else two lines
# "41%" and "228K" (40 pixels). The gauge moves left as far as the space
# needs. Gives a dict of x (the left of the gauge), w (its width), lines
# (1 or 2), and the left and right of the line of numbers (lx0, lx1).
proc floor::layout::gauge {bx bw u} {
    set r [expr {max(9.0, min(16.0, 4.6 * $u))}]
    set w [expr {2 * $r + 10}]
    set mx1 [expr {$bx + 26 * $u + max(26, 12 * $u)}]
    set lo [expr {$bx + 2}]
    set hi [expr {$bx + $bw - 2}]
    foreach lines {1 2} lw {96 40} {
        set cx [expr {$mx1 + 3 * $u + $w / 2.0}]
        set cx [expr {min($cx, $hi - max($lw, $w) / 2.0)}]
        set cx [expr {max($cx, $lo + max($lw, $w) / 2.0)}]
        if {$cx + max($lw, $w) / 2.0 <= $hi + 0.01 || $lines == 2} break
    }
    dict create x [expr {$cx - $w / 2.0}] w $w lines $lines lx0 [expr {$cx - $lw / 2.0}] lx1 [expr {$cx + $lw / 2.0}]
}

# ---- app/ui.tcl ----
# SPDX-License-Identifier: MIT
#
# The start of the app and its interface with the page: the variables that
# the page sets, the theme, the fonts, the styles, the defaults, the safe
# data (fclean), and the line protocol to the page (tojs).
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# The status page, version 3: a ztk app that fills the page. The page gives the
# data as a Tcl script that sets the variables below and then calls
# `refresh`. It sends that script again each time the data changes.
#   ::DARK       1 for the dark theme (set one time, before this script)
#   ::TITLE      the heading text ("" gives "Hangar Floor")
#   ::REPOS      the short names of the repos, in order (crate colors, links)
#   ::TZLABEL    the short name of the time zone of the times, such as "ET"
#   ::SEATS      a dict: a seat of the floor (L M W) -> its label
#   ::READONLY   1 when the page cannot save answers and messages
#   ::ROTEXT     the words of a read-only page about where answers work
#                ("" gives the words of the Claude artifact)
#   ::UPDATED    the text of the time stamp
#   ::NOW        a dict: test (a list of texts)
#   ::QUEUE      a dict: the name of a session -> a list of {state text}
#   ::THEMES     the names of the themes of the plan, in order
#   ::PLAN       a list of dicts: th, s (done now next week later), d, who, t
#   ::RIVER      a list of dicts: time, day, hour, kind, refs, head, body
#   ::QUESTIONS  a list of dicts: id, from, time, text, options, answer
#   ::INBOX      a list of dicts: time, from, text, reply
#   ::SHARE      1 for the read-only floor to share (set before this
#                script): only the floor shows, the owner's side is gone,
#                and the app sends no answer and no message. Default 0.
#   ::FLOOR      a dict: prs (a list of dicts: repo n who stage t since_s
#                note), issues (repo n t), dock, lamps (gate ci), lamp_notes
#                (gate ci), milestones (repo -> number), release, shift
#                (work_end qa_end work_end_s qa_end_s work_end_et qa_end_et),
#                talk (from to text at_et kind), work (W M L: the item in
#                work), status, sky (the sun at the place of the page, and
#                place: its name), weather, release_state, board (custom
#                rows of the flip board: label value), snapshot (the time
#                of a snapshot, or ""), now, now_et
# The motion of the floor: see "the motion" near the end. It moves from
# the time of the frames, draws no frame while nothing moves, and never
# stops for a loss of focus.
# The app talks to the page with lines that start with "@@": the page reads
# the JSON after the mark (an answer to a question, or a message).
package require Tk
# The settings of the project. An older page sets none of these.
foreach v {REPOS TITLE TZLABEL SEATS} { if {![info exists ::$v]} { set ::$v {} } }
if {![info exists ::READONLY] || ![string is boolean -strict $::READONLY]} { set ::READONLY 0 }
if {![info exists ::ROTEXT]} { set ::ROTEXT "" }
proc ftitle {} { floor::model::title $::TITLE }
wm title . [ftitle]

if {$::DARK} {
    array set C {bg #14130f card #211f1a ink #f4f0e6 soft #c4bdaa rule #454034 sel #2b2820
        merged #9fd6a9 problem #f5a698 fixed #93dcd6 decision #abc4f2 design #cfb5ee you #ecc877 release #f2b886 note #c4bdaa
        t-release #36261a t-note #2a2822 t-merged #1f2e22 t-problem #3a211d t-fixed #17302e t-decision #1d2638 t-design #2a2238 t-you #33290f}
} else {
    array set C {bg #f6f2e7 card #fffdf8 ink #17150f soft #4a4539 rule #cfc5ad sel #ece4cf
        merged #22592e problem #992a1f fixed #155a5a decision #17306a design #4f3480 you #7a4d00 release #8a4a12 note #4a4539
        t-release #f4e2d0 t-note #ece6d8 t-merged #e3eddc t-problem #f3ddd6 t-fixed #d9ebe8 t-decision #dde4f0 t-design #e8e0f2 t-you #f3e6c4}
}
array set LABEL {merged MERGED problem PROBLEM fixed FIXED decision DECISION design {IN WORK} you {FOR YOU} release RELEASE note NOTE}
# The kind of a river entry: a known kind, else "note". A value of the
# data is never a key of an array or a dict without such a check.
interp alias {} rk {} floor::model::kind
# The data of the page, made safe before any drawing: each list keeps only
# dicts, each dict gets each key that the app reads (empty when missing),
# and a river entry gets a known kind. A bad entry is dropped, never an
# error that stops the page.
proc fclean {} {
    set d [dict create]
    foreach v {RIVER PLAN QUESTIONS INBOX THEMES NOW QUEUE FLOOR} { dict set d $v [set ::$v] }
    dict for {v value} [floor::model::clean $d] { set ::$v $value }
}
set HORIZON {now {IN WORK NOW} next NEXT week {THIS WEEK} later LATER}

set fam [font actual TkDefaultFont -family]
set mono [font actual TkFixedFont -family]
font create FT -family $fam -size 22 -weight bold
font create FH -family $fam -size 15 -weight bold
font create FB -family $fam -size 13
font create FBB -family $fam -size 13 -weight bold
font create FS -family $fam -size 11 -weight bold
# The small print of the tags on the benches.
font create FX -family $fam -size 9 -weight bold
font create FM -family $mono -size 12

. configure -background $C(bg)
ttk::style configure TFrame -background $C(bg)
ttk::style configure TLabel -background $C(bg) -foreground $C(ink) -font FB
ttk::style configure Soft.TLabel -foreground $C(soft) -font FM
ttk::style configure Title.TLabel -font FT
ttk::style configure Card.TFrame -background $C(card)
ttk::style configure Card.TLabel -background $C(card) -foreground $C(ink) -font FB
ttk::style configure CardBold.TLabel -background $C(card) -foreground $C(ink) -font FBB
ttk::style configure CardSoft.TLabel -background $C(card) -foreground $C(soft) -font FB
ttk::style configure CardMono.TLabel -background $C(card) -foreground $C(soft) -font FM
ttk::style configure CardHead.TLabel -background $C(card) -foreground $C(soft) -font FS
ttk::style configure TNotebook -background $C(bg)
ttk::style configure TNotebook.Tab -font FB
ttk::style configure Treeview -background $C(card) -fieldbackground $C(card) -foreground $C(ink) -font FB -rowheight 32
ttk::style configure Treeview.Heading -font FS

foreach v {UPDATED NOW QUEUE THEMES PLAN RIVER QUESTIONS INBOX FLOOR} { if {![info exists ::$v]} { set ::$v {} } }
if {![info exists ::SHARE] || ![string is boolean -strict $::SHARE]} { set ::SHARE 0 }
# True when the floor is on the screen: always on the shared floor.
proc floorshown {} { expr {$::SHARE || [.nb select] eq ".nb.floor"} }
set ::filter all
set ::query ""
set ::sel 0
set ::shown {}
set ::say ""
array set ::open {}
array set ::ypos {}
array set ::ans {}

proc plain {s} { return [string map {<code> "" </code> ""} $s] }
proc json {s} {
    return "\"[string map [list \\ \\\\ \" \\\" \n \\n \r \\r \t \\t] $s]\""
}
proc tojs {op args} {
    set parts [list "\"op\":[json $op]"]
    foreach {k v} $args { lappend parts "[json $k]:[json $v]" }
    puts "@@{[join $parts ,]}"
}
proc clear {w} { foreach ch [winfo children $w] { destroy $ch } }
proc openq {} {
    if {$::SHARE} { return 0 }
    set n 0
    foreach q $::QUESTIONS { if {[dict get $q answer] eq ""} { incr n } }
    return $n
}

# ---- app/frame.tcl ----
# SPDX-License-Identifier: MIT
#
# The frame of the app: the heading, the notebook of the tabs, and the
# canvases of each tab.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the frame of the app ----
ttk::frame .top
ttk::label .top.title -text [ftitle] -style Title.TLabel
ttk::label .top.sub -text "" -style Soft.TLabel
ttk::label .top.keys -text "h l tabs   j k move   gg G   ^d ^u   za fold   / search" -style Soft.TLabel
pack .top.title -side left
pack .top.sub -side left -padx 14 -pady {8 0}
if {!$::SHARE} { pack .top.keys -side right -pady {8 0} }
pack .top -fill x -padx 16 -pady {12 6}
ttk::frame .body
pack .body -fill both -expand 1 -padx 12 -pady {0 12}
# The window has no side column: the tabs have the full width. The frame
# of the old column stays as a widget that is never shown, so the proc
# `side` still has a place to draw.
ttk::frame .body.side -width 350
ttk::notebook .nb
# The shared floor has no tabs: the notebook stays unseen, and the floor
# has a frame of its own.
if {$::SHARE} {
    ttk::frame .shf
    pack .shf -in .body -side left -fill both -expand 1
} else {
    pack .nb -in .body -side left -fill both -expand 1
}

proc scrolled {f} {
    global C
    canvas $f.c -background $C(bg) -highlightthickness 0 -yscrollincrement 1 -yscrollcommand [list $f.sb set] -takefocus 1
    ttk::scrollbar $f.sb -command [list $f.c yview]
    pack $f.sb -side right -fill y
    pack $f.c -side left -fill both -expand 1 -padx {4 0}
    # The wheel moves the view by pixels, with no rounding to lines.
    bind $f.c <MouseWheel> { %W yview scroll [expr {-(%D)}] units; break }
    bind $f.c <Next> { %W yview scroll [expr {[winfo height %W] - 60}] units }
    bind $f.c <Prior> { %W yview scroll [expr {-([winfo height %W] - 60)}] units }
    return $f.c
}

ttk::frame .nb.plan
.nb add .nb.plan -text "Plan"
canvas .nb.plan.head -background $C(bg) -highlightthickness 0 -height 34
pack .nb.plan.head -side top -fill x -padx {4 16}
set PH .nb.plan.head
set PC [scrolled .nb.plan]
# The floor: one canvas with no scroll bar. The wheel moves it when the
# window is too short for the floor.
ttk::frame .nb.floor
.nb add .nb.floor -text "Floor"
set FC [expr {$::SHARE ? ".shf.c" : ".nb.floor.c"}]
canvas $FC -background $C(bg) -highlightthickness 0 -yscrollincrement 1 -takefocus 1
pack $FC -fill both -expand 1 -padx 4
bind $FC <MouseWheel> { %W yview scroll [expr {-(%D)}] units; break }
ttk::frame .nb.ask
.nb add .nb.ask -text "Questions"
ttk::frame .nb.done
.nb add .nb.done -text "Done"
set DC [scrolled .nb.done]
ttk::frame .nb.r
.nb add .nb.r -text "River"
ttk::frame .nb.r.bar
foreach {val text} {all All merged Merged decision Decisions problem Problems you {For you}} {
    ttk::radiobutton .nb.r.bar.$val -text $text -value $val -variable ::filter -command redraw
    pack .nb.r.bar.$val -side left -padx {0 8}
}
ttk::entry .nb.r.bar.q -textvariable ::query -width 20
ttk::label .nb.r.bar.count -text "" -style Soft.TLabel
pack .nb.r.bar.q -side right
pack .nb.r.bar.count -side right -padx 8
pack .nb.r.bar -side top -fill x -padx 10 -pady {8 4}
trace add variable ::query write {apply {args { after cancel redraw; after 120 redraw }}}
set RC [scrolled .nb.r]
ttk::frame .nb.q
.nb add .nb.q -text "Sessions"
ttk::frame .nb.p
.nb add .nb.p -text "Pull requests"
ttk::treeview .nb.p.tv -columns {time repo num kind head} -show headings -yscrollcommand {.nb.p.sb set}
ttk::scrollbar .nb.p.sb -command {.nb.p.tv yview}
foreach {c text w anchor} {time When 150 w repo Repo 56 w num PR 56 e kind State 90 w head Entry 380 w} {
    .nb.p.tv heading $c -text $text -anchor $anchor -command [list sortby $c]
    .nb.p.tv column $c -width $w -anchor $anchor -stretch [expr {$c eq "head"}]
}
pack .nb.p.sb -side right -fill y -pady 8
pack .nb.p.tv -fill both -expand 1 -padx {8 0} -pady 8

# ---- app/tabs-side.tcl ----
# SPDX-License-Identifier: MIT
#
# The side column of the wide page: what waits for the owner, the test
# lines, and the queue of each session.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the side column: what waits for you, what is in test, the latest ----
proc card {w title {accent ""}} {
    ttk::frame $w -style Card.TFrame -padding {12 9}
    ttk::label $w.h -text $title -style CardHead.TLabel
    if {$accent ne ""} { $w.h configure -foreground $accent }
    pack $w.h -anchor w
    pack $w -fill x -pady {0 6}
    return $w
}
proc side {} {
    global C
    clear .body.side
    set n [openq]
    set w [card .body.side.you "WAITS FOR YOU  ·  $n" $C(you)]
    if {$n == 0} {
        ttk::label $w.none -text "Nothing waits for you." -style CardSoft.TLabel
        pack $w.none -anchor w -pady {5 0}
    }
    set i 0
    foreach q $::QUESTIONS {
        if {[dict get $q answer] ne ""} continue
        ttk::label $w.l$i -text [plain [dict get $q text]] -style Card.TLabel -wraplength 314 -justify left
        pack $w.l$i -anchor w -pady {5 0}
        bind $w.l$i <Button-1> { .nb select .nb.ask }
        incr i
    }
    if {$n > 0} {
        ttk::button $w.go -text "Answer" -command { .nb select .nb.ask }
        pack $w.go -anchor w -pady {8 0}
    }
    set w [card .body.side.test "IN TEST"]
    set i 0
    foreach item [expr {[dict exists $::NOW test] ? [dict get $::NOW test] : {}}] {
        ttk::label $w.l$i -text [plain $item] -style Card.TLabel -wraplength 314 -justify left
        pack $w.l$i -anchor w -pady {5 0}
        incr i
    }
    set w [card .body.side.latest "LATEST"]
    set n 0
    foreach e [lrange $::RIVER 0 5] {
        set row [ttk::frame $w.r$n -style Card.TFrame]
        canvas $row.d -width 12 -height 16 -background $C(card) -highlightthickness 0
        $row.d create oval 2 5 10 13 -fill $C([dict get $e kind]) -outline ""
        ttk::label $row.t -text "[dict get $e time]  [plain [dict get $e head]]" -style Card.TLabel -wraplength 290 -justify left
        pack $row.d -side left -anchor n
        pack $row.t -side left -anchor n -fill x
        pack $row -fill x -anchor w -pady {5 0}
        foreach x [list $row $row.d $row.t] { bind $x <Button-1> [list showentry $n] }
        incr n
    }
}
proc showentry {i} {
    set ::filter all; set ::query ""
    .nb select .nb.r
    redraw
    set ::sel $i
    set ::open($i) 1
    mark; reveal
    focus $::RC
}

# ---- app/tabs-plan.tcl ----
# SPDX-License-Identifier: MIT
#
# The Plan tab: a row for each theme and a column for each horizon.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the plan: a row for each theme, a column for each horizon ----
proc whocolor {who} {
    global C
    switch -- $who { W { return $C(decision) } M { return $C(design) } L { return $C(fixed) } default { return $C(soft) } }
}
proc plandraw {} {
    global PC PH C HORIZON
    set c $PC
    $c delete all
    $PH delete all
    set W [winfo width $c]
    if {$W < 300} { set W 780 }
    set x0 12
    set tcol 158
    set cw [expr {($W - $x0 - $tcol - 10) / 4.0}]
    set n 0
    foreach {key title} $HORIZON {
        set x [expr {$x0 + $tcol + $cw * $n}]
        $PH create text [expr {$x + 8}] 9 -anchor nw -text $title -font FS -fill [expr {$key eq "now" ? $C(ink) : $C(soft)}]
        incr n
    }
    $PH create line $x0 32 [expr {$W - 6}] 32 -fill $C(rule) -width 2
    set y 8
    set band 0
    foreach th $::THEMES {
        set top $y
        set rowbottom [expr {$y + 50}]
        set n 0
        foreach {key title} $HORIZON {
            set x [expr {$x0 + $tcol + $cw * $n + 8}]
            set cy [expr {$y + 8}]
            foreach it $::PLAN {
                if {[dict get $it th] ne $th || [dict get $it s] ne $key} continue
                $c create rectangle $x [expr {$cy + 4}] [expr {$x + 5}] [expr {$cy + 18}] -fill [whocolor [dict get $it who]] -outline ""
                set id [$c create text [expr {$x + 13}] $cy -anchor nw -width [expr {$cw - 30}] -text [plain [dict get $it t]] \
                    -font [expr {$key eq "now" ? "FBB" : "FB"}] -fill $C(ink)]
                set cy [expr {[lindex [$c bbox $id] 3] + 12}]
            }
            if {$cy > $rowbottom} { set rowbottom $cy }
            incr n
        }
        incr rowbottom 6
        if {$band} { $c lower [$c create rectangle $x0 $top [expr {$W - 6}] $rowbottom -fill $C(card) -outline ""] }
        set band [expr {!$band}]
        $c create text [expr {$x0 + 8}] [expr {$top + 8}] -anchor nw -width [expr {$tcol - 14}] -text $th -font FBB -fill $C(ink)
        set done 0
        foreach it $::PLAN { if {[dict get $it th] eq $th && [dict get $it s] eq "done"} { incr done } }
        $c create text [expr {$x0 + 8}] [expr {$rowbottom - 22}] -anchor nw -text "$done done" -font FM -fill $C(merged)
        for {set n 1} {$n < 4} {incr n} {
            set x [expr {$x0 + $tcol + $cw * $n}]
            $c create line $x [expr {$top + 4}] $x [expr {$rowbottom - 4}] -fill $C(rule)
        }
        set y $rowbottom
    }
    incr y 14
    set x [expr {$x0 + 8}]
    foreach {who text} [list L "[fwho L], coordinator" W "[fwho W] session" M "[fwho M] session"] {
        $c create rectangle $x [expr {$y + 3}] [expr {$x + 4}] [expr {$y + 13}] -fill [whocolor $who] -outline ""
        set id [$c create text [expr {$x + 10}] $y -anchor nw -text $text -font FM -fill $C(soft)]
        set x [expr {[lindex [$c bbox $id] 2] + 20}]
    }
    $c configure -scrollregion [list 0 0 $W [expr {$y + 40}]]
}
bind $PC <Configure> { after cancel plandraw; after 60 plandraw }

# ---- app/tabs-done.tcl ----
# SPDX-License-Identifier: MIT
#
# The Done tab: the done items of the plan by day and theme.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- what is done, by day and theme ----
proc donedraw {} {
    global DC C
    set c $DC
    $c delete all
    set W [winfo width $c]
    if {$W < 300} { set W 780 }
    set days {}
    foreach it $::PLAN {
        if {[dict get $it s] ne "done"} continue
        set d [dict get $it d]
        if {$d ni $days} { lappend days $d }
    }
    set y 10
    foreach d $days {
        set n 0
        foreach it $::PLAN { if {[dict get $it s] eq "done" && [dict get $it d] eq $d} { incr n } }
        $c create text 14 $y -anchor nw -text "[string toupper $d]  ·  $n" -font FS -fill $C(soft)
        incr y 26
        foreach th $::THEMES {
            set first 1
            foreach it $::PLAN {
                if {[dict get $it s] ne "done" || [dict get $it d] ne $d || [dict get $it th] ne $th} continue
                if {$first} {
                    $c create text 14 [expr {$y + 1}] -anchor nw -width 176 -text $th -font FBB -fill $C(ink)
                    set first 0
                }
                $c create text 204 $y -anchor nw -text "✓" -font FBB -fill $C(merged)
                set id [$c create text 228 $y -anchor nw -width [expr {$W - 252}] -text [plain [dict get $it t]] -font FB -fill $C(ink)]
                set y [expr {[lindex [$c bbox $id] 3] + 9}]
            }
            if {!$first} {
                $c create line 14 [expr {$y + 2}] [expr {$W - 10}] [expr {$y + 2}] -fill $C(rule)
                incr y 10
            }
        }
        incr y 14
    }
    $c configure -scrollregion [list 0 0 $W [expr {$y + 30}]]
}
bind $DC <Configure> { after cancel donedraw; after 60 donedraw }

# ---- app/tabs-river.tcl ----
# SPDX-License-Identifier: MIT
#
# The River tab: the events of the work on a canvas, with a filter, a
# search, folds, and links of the refs.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the river, drawn on a canvas ----
proc visible {e} {
    set k [dict get $e kind]
    switch -- $::filter {
        all {}
        problem { if {$k ni {problem fixed}} { return 0 } }
        decision { if {$k ni {decision design}} { return 0 } }
        default { if {$k ne $::filter} { return 0 } }
    }
    set q [string tolower [string trim $::query]]
    if {$q eq ""} { return 1 }
    set hay "[dict get $e head] [join [dict get $e body] { }] [join [dict get $e refs] { }]"
    return [expr {[string first $q [string tolower $hay]] >= 0}]
}
proc redraw {} {
    global RC C LABEL
    set c $RC
    $c delete all
    set W [winfo width $c]
    if {$W < 200} { set W 700 }
    set rail 122
    set tx 146
    set tw [expr {$W - $tx - 20}]
    set y 10
    set day ""
    set ::shown {}
    array unset ::ypos
    set first -1
    set last 0
    set i -1
    foreach e $::RIVER {
        incr i
        if {![visible $e]} continue
        lappend ::shown $i
        if {[dict get $e day] ne $day} {
            set day [dict get $e day]
            incr y 8
            $c create text 14 $y -anchor nw -text [string toupper $day] -font FS -fill $C(soft)
            incr y 26
        }
        set top $y
        set k [dict get $e kind]
        set tag e$i
        $c create text [expr {$rail - 16}] [expr {$y + 2}] -anchor ne -text [dict get $e time] -font FM -fill $C(soft) -tags $tag
        set dy [expr {$y + 9}]
        if {$first < 0} { set first $dy }
        set last $dy
        $c create oval [expr {$rail - 5}] [expr {$dy - 5}] [expr {$rail + 5}] [expr {$dy + 5}] -fill $C($k) -outline $C(bg) -width 2 -tags [list $tag dot]
        set id [$c create text [expr {$tx + 7}] [expr {$y + 3}] -anchor nw -text $LABEL($k) -font FS -fill $C($k) -tags $tag]
        lassign [$c bbox $id] x1 y1 x2 y2
        $c create rectangle [expr {$x1 - 6}] [expr {$y1 - 2}] [expr {$x2 + 6}] [expr {$y2 + 2}] -fill $C(t-$k) -outline "" -tags [list $tag chip]
        $c raise $id
        # Each ref ("lumen 41") is a link: a click opens its pull request.
        set rx [expr {$x2 + 16}]
        set rk 0
        foreach ref [dict get $e refs] {
            if {$rk} {
                set sid [$c create text $rx [expr {$y + 3}] -anchor nw -text "·" -font FM -fill $C(soft) -tags $tag]
                set rx [expr {[lindex [$c bbox $sid] 2] + 6}]
            }
            set rt ref$i-$rk
            set rid [$c create text $rx [expr {$y + 3}] -anchor nw -text $ref -font FM -fill $C(soft) -tags [list $tag ref $rt]]
            $c bind $rt <Button-1> [list openref $ref]
            $c bind $rt <Enter> [list $c itemconfigure $rt -fill $C(ink)]
            $c bind $rt <Leave> [list $c itemconfigure $rt -fill $C(soft)]
            set rx [expr {[lindex [$c bbox $rid] 2] + 6}]
            incr rk
        }
        incr y 30
        set id [$c create text $tx $y -anchor nw -width $tw -text [plain [dict get $e head]] -font FH -fill $C(ink) -tags $tag]
        set y [expr {[lindex [$c bbox $id] 3] + 5}]
        if {[info exists ::open($i)] && !$::open($i)} {
            $c create text $tx $y -anchor nw -text "+ [llength [dict get $e body]] more" -font FM -fill $C(soft) -tags $tag
            incr y 20
        } else {
            foreach p [dict get $e body] {
                set id [$c create text $tx $y -anchor nw -width $tw -text [plain $p] -font FB -fill $C(ink) -tags $tag]
                set y [expr {[lindex [$c bbox $id] 3] + 10}]
            }
        }
        set ::ypos($i) [list $top $y]
        $c bind $tag <Button-1> [list pick $i]
        incr y 24
    }
    if {[llength $::shown] == 0} {
        $c create text $tx 40 -anchor nw -text "No entry matches." -font FB -fill $C(soft)
        set y 100
    } else {
        $c create line $rail $first $rail $last -fill $C(rule) -width 2 -tags railline
        $c lower railline
    }
    $c configure -scrollregion [list 0 0 $W [expr {$y + 20}]]
    .nb.r.bar.count configure -text "[llength $::shown] of [llength $::RIVER]"
    if {$::sel ni $::shown} { set ::sel [lindex $::shown 0] }
    mark
}
proc mark {} {
    global RC C
    $RC delete selmark
    if {$::sel eq "" || ![info exists ::ypos($::sel)]} return
    lassign $::ypos($::sel) y1 y2
    set W [winfo width $RC]
    $RC create rectangle 132 [expr {$y1 - 8}] [expr {$W - 8}] [expr {$y2 + 6}] -fill $C(sel) -outline "" -tags selmark
    $RC create rectangle 132 [expr {$y1 - 8}] 136 [expr {$y2 + 6}] -fill $C([dict get [lindex $::RIVER $::sel] kind]) -outline "" -tags selmark
    $RC lower selmark
}
proc reveal {} {
    global RC
    if {![info exists ::ypos($::sel)]} return
    lassign $::ypos($::sel) y1 y2
    set total [lindex [$RC cget -scrollregion] 3]
    set h [winfo height $RC]
    set topv [expr {[lindex [$RC yview] 0] * $total}]
    if {$y1 - 30 < $topv} {
        $RC yview moveto [expr {max(0, $y1 - 30) / double($total)}]
    } elseif {$y2 + 20 > $topv + $h} {
        $RC yview moveto [expr {($y2 + 20 - $h) / double($total)}]
    }
}
proc pick {i} {
    if {$i == $::sel} { fold $i; return }
    set ::sel $i
    mark
    focus $::RC
}
proc fold {i} {
    set ::open($i) [expr {[info exists ::open($i)] ? !$::open($i) : 0}]
    set f [lindex [$::RC yview] 0]
    redraw
    $::RC yview moveto $f
    reveal
}
proc step {d} {
    set n [lsearch -exact $::shown $::sel]
    set n [expr {max(0, min([llength $::shown] - 1, $n + $d))}]
    set ::sel [lindex $::shown $n]
    mark
    reveal
}
proc foldall {v} {
    foreach i $::shown { set ::open($i) $v }
    redraw
    reveal
}
bind $RC <Configure> { after cancel redraw; after 60 redraw }
bind .nb.r.bar.q <Escape> { set ::query ""; focus $::RC }
bind .nb.r.bar.q <Return> { focus $::RC }

# ---- app/keys.tcl ----
# SPDX-License-Identifier: MIT
#
# The keys of the app: the keys of vim in each tab, and the keys of the
# shared floor.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the keys of vim, in each tab ----
#   h l, gt gT, 1-7   the tab          j k        down and up
#   gg G              top and bottom   ^d ^u ^f ^b  half and full pages
#   za, Enter         fold             zM zR      close and open each entry
#   / n N             search and the next and the previous match
set ::pend ""
proc tabfocus {} {
    tabfresh
    if {[.nb select] eq ".nb.floor" && $::fstale} { floordraw }
    switch -- [.nb select] { .nb.plan { focus $::PC } .nb.floor { focus $::FC; floorgo } .nb.done { focus $::DC } .nb.r { focus $::RC } .nb.p { focus .nb.p.tv } default { focus .nb } }
}
bind .nb <<NotebookTabChanged>> tabfocus
proc tabstep {d} {
    set n [.nb index end]
    .nb select [expr {([.nb index current] + $d + $n) % $n}]
}
# The canvas of the current tab, or "" for a tab with no canvas.
proc curcanvas {} {
    if {$::SHARE} { return $::FC }
    switch -- [.nb select] { .nb.plan { return $::PC } .nb.floor { return $::FC } .nb.done { return $::DC } .nb.r { return $::RC } }
    return ""
}
proc page {frac} {
    set c [curcanvas]
    if {$c eq ""} return
    $c yview scroll [expr {int([winfo height $c] * $frac)}] units
}
proc rowstep {d} {
    set tv .nb.p.tv
    set ids [$tv children {}]
    if {[llength $ids] == 0} return
    set n [lsearch -exact $ids [$tv focus]]
    set n [expr {max(0, min([llength $ids] - 1, $n + $d))}]
    set id [lindex $ids $n]
    $tv focus $id; $tv selection set $id; $tv see $id
}
proc ends {where} {
    set tab [.nb select]
    if {$tab eq ".nb.r" && [llength $::shown]} {
        set ::sel [lindex $::shown [expr {$where eq "top" ? 0 : "end"}]]
        mark
        if {$where eq "top"} { $::RC yview moveto 0 } else { reveal }
    } elseif {$tab eq ".nb.p"} {
        rowstep [expr {$where eq "top" ? -100000 : 100000}]
    } else {
        set c [curcanvas]
        if {$c ne ""} { $c yview moveto [expr {$where eq "top" ? 0 : 1}] }
    }
}
proc vim {w key} {
    if {[winfo class $w] in {TEntry Entry}} return
    if {$::SHARE} { sharekey $key; return }
    set tab [.nb select]
    set p $::pend
    set ::pend ""
    if {$p eq "g"} {
        switch -- $key { g { ends top } t { tabstep 1 } T { tabstep -1 } }
        return
    }
    if {$p eq "z"} {
        if {$tab eq ".nb.r"} { switch -- $key { a { fold $::sel } o { set ::open($::sel) 0; fold $::sel } c { set ::open($::sel) 1; fold $::sel } M { foldall 0 } R { foldall 1 } } }
        return
    }
    switch -- $key {
        g - z { set ::pend $key }
        h - Left { tabstep -1 }
        l - Right { tabstep 1 }
        1 - 2 - 3 - 4 - 5 - 6 - 7 { .nb select [expr {$key - 1}] }
        j - Down - n { if {$tab eq ".nb.r"} { step 1 } elseif {$tab eq ".nb.p"} { rowstep 1 } else { set c [curcanvas]; if {$c ne ""} { $c yview scroll 60 units } } }
        k - Up - N { if {$tab eq ".nb.r"} { step -1 } elseif {$tab eq ".nb.p"} { rowstep -1 } else { set c [curcanvas]; if {$c ne ""} { $c yview scroll -60 units } } }
        G - End { ends bottom }
        Home { ends top }
        m { floorsound }
        M { floormusic }
        s { floorstyle }
        plus - equal { floorvol [expr {min(4, $::fvol + 1)}] }
        minus { floorvol [expr {max(1, $::fvol - 1)}] }
        o { if {$tab eq ".nb.p"} { set r [prrow]; if {$r ne ""} { fopenreq pr [lindex $r 1] [lindex $r 2] } } }
        Return - space { if {$tab eq ".nb.floor" && $::fpfocus >= 0} { fpactivate } elseif {$tab eq ".nb.floor"} { if {$::fsel ne ""} { flooropen $::fsel } } elseif {$tab eq ".nb.r"} { fold $::sel } elseif {$tab eq ".nb.p"} { set r [prrow]; if {$r ne ""} { showentry [lindex $r 6] } } }
        slash { .nb select .nb.r; after 30 { focus .nb.r.bar.q } }
    }
}
# The keys of the shared floor: m (sound), M (music), s (the style of
# the sound), j k and the arrows (move), gg G
# Home End, and Enter (open the selected crate). No key changes a tab.
proc sharekey {key} {
    set p $::pend
    set ::pend ""
    if {$p eq "g"} { if {$key eq "g"} { $::FC yview moveto 0 }; return }
    switch -- $key {
        g { set ::pend g }
        m { floorsound }
        M { floormusic }
        s { floorstyle }
        plus - equal { floorvol [expr {min(4, $::fvol + 1)}] }
        minus { floorvol [expr {max(1, $::fvol - 1)}] }
        j - Down { $::FC yview scroll 60 units }
        k - Up { $::FC yview scroll -60 units }
        G - End { $::FC yview moveto 1 }
        Home { $::FC yview moveto 0 }
        Return - space { if {$::fpfocus >= 0} { fpactivate } elseif {$::fsel ne ""} { flooropen $::fsel } }
    }
}
bind all <KeyPress> { vim %W %K }
bind all <Control-d> { page 0.5 }
bind all <Control-u> { page -0.5 }
bind all <Control-f> { page 0.9 }
bind all <Control-b> { page -0.9 }

# ---- app/tabs-ask.tcl ----
# SPDX-License-Identifier: MIT
#
# The Questions tab: the open questions with their answers, and a
# message to the coordinator. A read-only page shows no controls.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- questions and messages: the way back to the coordinator ----
proc answer {id text} {
    if {$::SHARE || $::READONLY} return
    set text [string trim $text]
    if {$text eq ""} return
    tojs answer id $id text $text
}
proc send {} {
    if {$::SHARE || $::READONLY} return
    set text [string trim $::say]
    if {$text eq ""} return
    tojs say text $text
    set ::say ""
}
proc questions {} {
    global C
    clear .nb.ask
    set f .nb.ask
    set n 0
    set open 0
    foreach q $::QUESTIONS {
        if {[dict get $q answer] ne ""} continue
        incr open
        set id [dict get $q id]
        set w [ttk::frame $f.q$n -style Card.TFrame -padding {14 10}]
        ttk::label $w.h -text "[string toupper [dict get $q from]]  ·  [dict get $q time]" -style CardHead.TLabel -foreground $C(you)
        ttk::label $w.t -text [plain [dict get $q text]] -style CardBold.TLabel -wraplength 760 -justify left
        pack $w.h -anchor w
        pack $w.t -anchor w -pady {4 8}
        # A read-only page shows the options as text, with no controls.
        if {$::READONLY} {
            ttk::label $w.ro -text "Options: [join [dict get $q options] {  ·  }]\n[expr {$::ROTEXT ne "" ? $::ROTEXT : "Answers work in the Claude artifact. This page only shows the question."}]" -style CardSoft.TLabel -wraplength 760 -justify left
            pack $w.ro -anchor w
            pack $w -fill x -padx 10 -pady {10 0}
            incr n
            continue
        }
        ttk::frame $w.o -style Card.TFrame
        set k 0
        foreach opt [dict get $q options] {
            ttk::button $w.o.b$k -text $opt -command [list answer $id $opt]
            pack $w.o.b$k -side left -padx {0 8}
            incr k
        }
        pack $w.o -anchor w
        ttk::frame $w.e -style Card.TFrame
        if {![info exists ::ans($id)]} { set ::ans($id) "" }
        ttk::entry $w.e.in -textvariable ::ans($id) -width 52
        ttk::button $w.e.go -text "Send answer" -command "answer [list $id] \$::ans($id)"
        bind $w.e.in <Return> "answer [list $id] \$::ans($id)"
        pack $w.e.in -side left
        pack $w.e.go -side left -padx 8
        pack $w.e -anchor w -pady {8 0}
        pack $w -fill x -padx 10 -pady {10 0}
        incr n
    }
    if {$open == 0} {
        ttk::label $f.none -text "No open question. Decisions that come up appear here, with buttons for the answers." -style Soft.TLabel
        pack $f.none -anchor w -padx 14 -pady {14 4}
    }
    # A message of your own to the coordinator.
    set w [ttk::frame $f.say -style Card.TFrame -padding {14 10}]
    ttk::label $w.h -text "MESSAGE TO THE COORDINATOR" -style CardHead.TLabel
    pack $w.h -anchor w
    if {$::READONLY} {
        # No entry on a read-only page.
        ttk::label $w.note -text [expr {$::ROTEXT ne "" ? $::ROTEXT : "Answers and messages work in the Claude artifact. This copy of the page is read-only."}] -style CardSoft.TLabel
        pack $w.note -anchor w -pady {6 0}
    } else {
        ttk::frame $w.e -style Card.TFrame
        ttk::entry $w.e.in -textvariable ::say -width 64
        ttk::button $w.e.go -text "Send" -command send
        bind $w.e.in <Return> send
        pack $w.e.in -side left
        pack $w.e.go -side left -padx 8
        ttk::label $w.note -text "The coordinator reads answers and messages at its next step, most often in a few minutes." -style CardSoft.TLabel
        pack $w.e -anchor w -pady {6 4}
        pack $w.note -anchor w
    }
    set k 0
    foreach m [lrange $::INBOX 0 4] {
        ttk::label $w.m$k -text "[dict get $m time]  you: [dict get $m text]" -style Card.TLabel -wraplength 760 -justify left
        pack $w.m$k -anchor w -pady {6 0}
        if {[dict get $m reply] ne ""} {
            ttk::label $w.r$k -text "      [dict get $m reply]" -style CardSoft.TLabel -wraplength 740 -justify left
            pack $w.r$k -anchor w
        }
        incr k
    }
    pack $w -fill x -padx 10 -pady {14 0}
    # The answers that you gave.
    set k 0
    foreach q $::QUESTIONS {
        if {[dict get $q answer] eq "" || $k >= 6} continue
        if {$k == 0} {
            ttk::label $f.ah -text "ANSWERED" -style Soft.TLabel
            pack $f.ah -anchor w -padx 14 -pady {16 2}
        }
        ttk::label $f.a$k -text "[plain [dict get $q text]]  →  [dict get $q answer]" -style Soft.TLabel -wraplength 800 -justify left
        pack $f.a$k -anchor w -padx 14 -pady 2
        incr k
    }
    .nb tab .nb.ask -text [expr {$open ? "Questions · $open" : "Questions"}]
}

# ---- app/tabs-sessions.tcl ----
# SPDX-License-Identifier: MIT
#
# The Sessions tab and the Pull requests tab.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the sessions and the pull requests ----
proc sessions {} {
    clear .nb.q
    set col 0
    dict for {who items} $::QUEUE {
        set f [ttk::frame .nb.q.c$col -style Card.TFrame -padding {14 10}]
        ttk::label $f.h -text [string toupper $who] -style CardHead.TLabel
        pack $f.h -anchor w -pady {0 4}
        set n 0
        foreach item $items {
            lassign $item state text
            set now [expr {$state eq "now"}]
            set row [ttk::frame $f.r$n -style Card.TFrame]
            ttk::label $row.m -text [expr {$now ? "▶" : [expr {$n + 1}]}] -width 2 -style CardMono.TLabel
            ttk::label $row.t -text [plain $text] -wraplength 250 -justify left -style [expr {$now ? "CardBold.TLabel" : "CardSoft.TLabel"}]
            pack $row.m -side left -anchor n -pady {1 0}
            pack $row.t -side left -anchor n -fill x
            pack $row -fill x -anchor w -pady 3
            incr n
        }
        grid $f -row 0 -column $col -sticky nsew -padx 4 -pady 10
        grid columnconfigure .nb.q $col -weight 1 -uniform q
        incr col
    }
}
set ::rows {}
set ::sortcol ""
set ::sortdir 1
proc prs {} {
    set ::rows {}
    set i -1
    set seq 0
    foreach e $::RIVER {
        incr i
        foreach ref [dict get $e refs] {
            lassign $ref repo num
            lappend ::rows [list "[dict get $e day], [dict get $e time]" $repo $num [string tolower $::LABEL([dict get $e kind])] [plain [dict get $e head]] $seq $i]
            incr seq
        }
    }
    fillrows
}
proc fillrows {} {
    .nb.p.tv delete [.nb.p.tv children {}]
    foreach r $::rows { .nb.p.tv insert {} end -id row[lindex $r 5] -values [lrange $r 0 4] }
}
proc sortby {c} {
    set idx [lsearch {time repo num kind head} $c]
    if {$c eq "time"} { set idx 5 }
    if {$::sortcol eq $c} { set ::sortdir [expr {-$::sortdir}] } else { set ::sortcol $c; set ::sortdir 1 }
    set opt [expr {$idx in {2 5} ? "-integer" : "-dictionary"}]
    set dir [expr {$::sortdir > 0 ? "-increasing" : "-decreasing"}]
    set ::rows [lsort $opt $dir -index $idx $::rows]
    fillrows
}
# A double click on a row opens its pull request; Enter shows its entry in the river.
proc prrow {} {
    set id [.nb.p.tv focus]
    foreach r $::rows { if {"row[lindex $r 5]" eq $id} { return $r } }
    return ""
}
proc openref {ref} {
    lassign $ref repo n
    fopenreq pr $repo $n
}
bind .nb.p.tv <Double-Button-1> { set r [prrow]; if {$r ne ""} { fopenreq pr [lindex $r 1] [lindex $r 2] } }

# ---- app/draw-base.tcl ----
# SPDX-License-Identifier: MIT
#
# The base of the floor scene: the state of the motion, the inks, and
# the small shapes (a box, a glow of rectangle rows, a cone, a hill, a
# panel). Large polygons and ovals cost much in the renderer of ztk at
# each frame, so the soft shapes are rows of rectangles.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the floor: the work as a factory line, from left to right ----
# The floor is a scene in a flat, hand-made style: a sky
# in twenty bands behind the windows of the hall, flat shapes with a light
# from the upper left, and lamps whose glow is a stack of rings mixed into
# the color behind them. The palette mixes day, dusk, and night by the
# phase of the shift; the dark theme is the night shift. The stations
# stand on one floor line (two lines on a narrow canvas): the dock with
# the office above it, the two benches, the gate (the test press), the CI
# tunnel, and shipping by the hangar door, with the plane on the tarmac. A crate is a pull
# request. A drawing makes the items one time; the motion (10 frames a
# second, only while the tab shows) changes them with coords. Each string of ::FLOOR is plain text: the code only
# shows it, and never runs it or uses it as a name.
set ::fphase 0
set ::fticking 0
set ::fsp 14
set ::fsel ""
set ::fselkey ""
set ::finfo ""
if {![info exists ::fsound]} { set ::fsound 0 }
# The music (on or off) and the volume (1 to 4): the page gives the saved
# values before this script. ::fpfocus is the control of the sound panel
# with the keyboard focus (0 sound, 1 music, 2 volume), or -1.
if {![info exists ::fmusic] || ![string is boolean -strict $::fmusic]} { set ::fmusic 0 }
if {![info exists ::fvol] || $::fvol ni {1 2 3 4}} { set ::fvol 3 }
if {![info exists ::fstyle] || $::fstyle ni {smooth 16bit}} { set ::fstyle smooth }
set ::fpfocus -1
# The gates of the last drawing, the gate of the coordinator, and the crates of each gate.
set ::fgates {}
set ::fgatemain 0
set ::fgateids {}
set ::fplatetop ""
set ::fready 0
set ::fparts {}
set ::fci {}
set ::fqopen -1
set ::ftalkseen {}
set ::fx ""
set ::fair ""
set ::fplanestate ""
set ::fxq {}
set ::fxgap 0
set ::fxmanual 0
if {![info exists ::REDUCED] || ![string is boolean -strict $::REDUCED]} { set ::REDUCED 0 }
set ::fstampwant 0
array set ::fcrate {}
array set ::fpos {}
array set ::fstage {}
array set ::fslide {}
array set ::fcarry {}
array set ::fcarry0 {}
array set ::fhoming {}
set ::fquiet 0
set ::fcalm 0
set ::fu 1
array set ::fcix {}
array set ::fwk {}

# The inks: the same for each phase.
array set ::FI {text #f6ecd6 dim #a89cc4 gold #ffd27a flame #ff9a3c lampoff #4c4466 face #f2d2ac sil #1a1426
    wood #a0703c woodhi #d09a5a woodsh #74502c blue #4a86a8 bluehi #74aac8 bluesh #34627e
    red #b8463e redhi #e46c5c redsh #84302c green #5fb27a greenhi #a6e6b2 greensh #3f8058
    violet #8e66b8 violethi #b494d8 violetsh #66468a navy #2b3f74 navyhi #3e5a96 warm #e0885e warmsh #b4604a
    window #e8b86a box #c49a64 boxhi #e0c08a boxsh #94703e paper #f6ecd6 paperink #241b36 hair #3a2c52
    steel #8f86b0 steelhi #c8c0e0 brown #6a4a2a}

interp alias {} fmix {} floor::color::mix
interp alias {} fease {} floor::color::ease
# A filled rectangle with no border, on whole pixels.
proc fr {c x0 y0 x1 y1 fill {tags {}}} {
    $c create rectangle [expr {round($x0)}] [expr {round($y0)}] [expr {round($x1)}] [expr {round($y1)}] -width 0 -fill $fill -tags $tags
}
# A box with a light from the upper left: a lit top and left edge, a shaded right and bottom edge.
proc fbox {c x0 y0 x1 y1 base hi sh {tags {}} {e 2}} {
    set id [fr $c $x0 $y0 $x1 $y1 $base $tags]
    fr $c $x0 $y0 $x1 [expr {$y0 + $e}] $hi $tags
    fr $c $x0 $y0 [expr {$x0 + $e}] $y1 $hi $tags
    fr $c [expr {$x1 - $e - 1}] [expr {$y0 + $e}] $x1 $y1 $sh $tags
    fr $c [expr {$x0 + $e}] [expr {$y1 - $e}] $x1 $y1 $sh $tags
    return $id
}
# A soft contact shadow on the floor under an object from x0 to x1.
proc fshadow {c x0 x1 y {tags {}}} {
    $c create oval [expr {round($x0 - 3)}] [expr {round($y - 3)}] [expr {round($x1 + 5)}] [expr {round($y + 4)}] -width 0 -fill [fmix $::P(ground) $::P(shade) 0.7] -tags $tags
}
# A glow: six rings, each one mixed more toward the light.
proc fglow {c x y r col base tags {n 6} {m 1.0}} {
    # A glow: rings, each one mixed more toward the light.
    # With n = 10 the steps are small, so the glow is soft.
    for {set k 0} {$k < $n} {incr k} {
        set t [expr {$k / double($n - 1)}]
        set rr [expr {$r * (1 - 0.8 * $t)}]
        set f [expr {(0.015 + 0.55 * pow($t, 2.2)) * $m}]
        fdisc $c $x $y $rr $rr [fmix $base $col $f] [list glow $tags $tags-$k]
    }
    set ::fglown($tags) $n
}
proc fglowset {c tag col base m} {
    set n [expr {[info exists ::fglown($tag)] ? $::fglown($tag) : 6}]
    for {set k 0} {$k < $n} {incr k} {
        set t [expr {$k / double($n - 1)}]
        $c itemconfigure $tag-$k -fill [fmix $base $col [expr {(0.015 + 0.55 * pow($t, 2.2)) * $m}]]
    }
}
# A panel with cut corners: the frame of a bubble or a sign.
proc fpanel {x0 y0 x1 y1 {k 3}} {
    list [expr {$x0 + $k}] $y0 [expr {$x1 - $k}] $y0 $x1 [expr {$y0 + $k}] $x1 [expr {$y1 - $k}] [expr {$x1 - $k}] $y1 \
        [expr {$x0 + $k}] $y1 $x0 [expr {$y1 - $k}] $x0 [expr {$y0 + $k}]
}

# The renderer of ztk fills a polygon or an oval in a cost that grows with
# its area, at each frame, while a rectangle costs almost nothing. So the
# large soft shapes of the scene are rows of rectangles: a disc, a cone, a
# hill, a panel. The steps of the rows suit the hand of the scene.
# A disc of rows of height h at most (a glow ring, a pool of light).
proc fdisc {c x y rx ry fill tags} {
    set h [expr {max(2.0, min(8.0, $ry / 3.0))}]
    set n [expr {max(1, int(ceil(2.0 * $ry / $h)))}]
    set h [expr {2.0 * $ry / $n}]
    for {set i 0} {$i < $n} {incr i} {
        set ym [expr {-$ry + ($i + 0.5) * $h}]
        set w [expr {$rx * sqrt(max(0.0, 1 - ($ym * $ym) / double($ry * $ry)))}]
        if {$w < 0.5} continue
        fr $c [expr {$x - $w}] [expr {$y - $ry + $i * $h}] [expr {$x + $w}] [expr {$y - $ry + ($i + 1) * $h}] $fill $tags
    }
}
# A trapezoid from a top edge (xa0..xa1 at ya) to a bottom edge (xb0..xb1
# at yb), in n bands.
proc ftrap {c xa0 xa1 ya xb0 xb1 yb n fill {tags {}}} {
    for {set i 0} {$i < $n} {incr i} {
        set t [expr {($i + 0.5) / $n}]
        set a [expr {$xa0 + ($xb0 - $xa0) * $t}]
        set b [expr {$xa1 + ($xb1 - $xa1) * $t}]
        fr $c $a [expr {$ya + ($yb - $ya) * $i / double($n)}] $b [expr {$ya + ($yb - $ya) * ($i + 1) / double($n)}] $fill $tags
    }
}
# A hill from its points (x y ...) down to the sill: columns of 8 pixels.
proc fhillcols {c x0 x1 sill pts fill} {
    set i 0
    for {set x $x0} {$x < $x1} {set x [expr {$x + 8}]} {
        while {$i + 3 < [llength $pts] && [lindex $pts [expr {$i + 2}]] < $x + 4} { incr i 2 }
        lassign [lrange $pts $i [expr {$i + 3}]] ax ay bx by
        set y [expr {$bx eq "" || $bx == $ax ? $ay : $ay + ($by - $ay) * ($x + 4 - $ax) / double($bx - $ax)}]
        fr $c $x [expr {round($y)}] [expr {min($x1, $x + 8)}] $sill $fill
    }
}
# A panel with cut corners of k pixels: three rectangles.
proc fpanelr {c x0 y0 x1 y1 k fill {tags {}}} {
    set id [fr $c [expr {$x0 + $k}] $y0 [expr {$x1 - $k}] $y1 $fill $tags]
    fr $c $x0 [expr {$y0 + $k}] [expr {$x0 + $k}] [expr {$y1 - $k}] $fill $tags
    fr $c [expr {$x1 - $k}] [expr {$y0 + $k}] $x1 [expr {$y1 - $k}] $fill $tags
    return $id
}

# The phase of the shift as the dark of the scene: 0 day, 1 dusk, 2 night.

# ---- app/draw-sky.tcl ----
# SPDX-License-Identifier: MIT
#
# The sky of the windows: the palette and the weather from the pure
# modules (app/sky.tcl, app/weather.tcl), and the sun, the moon, the
# clouds, the hills, and the town.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

interp alias {} fdark {} floor::sky::dark
proc fpalette {p} {
    # The palette of the scene at the dark p, in the array ::P.
    array set ::P [floor::sky::palette $p [fget [fget $::FLOOR sky] elev]]
}
proc fsky {k} {
    # The color of band k (0 at the top) of the sky, with the weather.
    floor::sky::band $k $::P(dark) [expr {[info exists ::WX] ? $::WX : ""}]
}
# The hall of one row: the sky and the town through the windows, the roof
# truss, the piers, the wall with its pipes, and the floor.
proc fweather {f} {
    # The weather of the data, made safe, in ::WX.
    set ::WX [floor::weather::of $f $::P(dark)]
}
proc fskyfar {c x0 x1 top sill R seed} {
    # The far layer of a window band: the sun on its real arc or the moon
    # with its phase, the clouds, the hills and the town, and the rain or
    # the snow. All of it stays behind the frames of the windows.
    global P FI
    set w [expr {$x1 - $x0}]
    set sky [fget $::FLOOR sky]
    set e [fget $sky elev]
    set az [fget $sky az]
    set cl [dict get $::WX cloud]
    set day [dict get $::WX day]
    set kind [dict get $::WX kind]
    set yh [expr {$sill - 0.36 * $R}]
    set yt [expr {$top + 0.12 * $R}]
    if {$seed == 1 && [string is double -strict $e] && [string is double -strict $az]} {
        if {$e > -1} {
            # The sun: x from the azimuth (east at the left, south in the
            # middle, west at the right), y from the elevation over the hills.
            set sx [expr {$x0 + 0.04 * $w + 0.92 * $w * max(0.0, min(1.0, ($az - 60) / 240.0))}]
            set sy [expr {$yh - max(-0.5, $e) / 75.0 * ($yh - $yt)}]
            set col [fmix #fff4d0 $FI(flame) [expr {max(0.0, min(1.0, 1 - $e / 10.0))}]]
            set k [expr {int(max(0, min(19, 20 * ($sy - $top) / $R)))}]
            if {$cl < 0.8} {
                fglow $c $sx $sy [expr {0.2 * $R + 26}] $col [fsky $k] sun 10 [expr {1 - 0.6 * $cl}]
                $c create oval [expr {$sx - 15}] [expr {$sy - 15}] [expr {$sx + 15}] [expr {$sy + 15}] -width 0 -fill $col -tags sun
            } else {
                fglow $c $sx $sy [expr {0.25 * $R + 30}] $col [fsky $k] sun 10 0.35
            }
            set ::fsunat [list $sx $sy]
        } elseif {[fget $sky moon_up 1] && $e < -6} {
            # The moon, every night, with its phase: a light disk and a disk
            # of the sky over it, to the left as it grows, to the right as it wanes.
            set ph [fget $sky moon_phase 0.5]
            if {![string is double -strict $ph]} { set ph 0.5 }
            set mx [expr {$x0 + 0.62 * $w}]
            set my [expr {$top + 0.3 * $R}]
            set r 11
            set k [expr {int(max(0, min(19, 20 * ($my - $top) / $R)))}]
            set illum [expr {1 - abs(1 - 2 * $ph)}]
            if {$cl < 0.8} {
                fglow $c $mx $my [expr {0.12 * $R + 20}] #dcd6ff [fsky $k] moon 10 [expr {0.4 + 0.6 * $illum}]
                $c create oval [expr {$mx - $r}] [expr {$my - $r}] [expr {$mx + $r}] [expr {$my + $r}] -width 0 -fill #eee8f8 -tags sun
                set o [expr {($ph < 0.5 ? -1 : 1) * 2.0 * $r * $illum}]
                if {$illum < 0.97} {
                    $c create oval [expr {$mx - $r + $o}] [expr {$my - $r - 1}] [expr {$mx + $r + $o}] [expr {$my + $r + 1}] -width 0 -fill [fsky $k] -tags sun
                }
            } else {
                fglow $c $mx $my [expr {0.14 * $R + 22}] #dcd6ff [fsky $k] moon 10 0.3
            }
            set ::fsunat [list $mx $my]
        }
    }
    # The clouds: their count and size follow the cover; they drift with the wind.
    set n [expr {round($cl * 8)}]
    set ccol [fmix [fmix #3a3850 #f2eef6 $day] [fmix #2c2a3c #b4b0c2 $day] $cl]
    for {set k 0} {$k < $n} {incr k} {
        set cw [expr {60 + 110 * $cl + ($k * 37 + $seed * 13) % 50}]
        set cx [expr {$x0 + (($k * 0.618 + $seed * 0.31) - floor($k * 0.618 + $seed * 0.31)) * ($w + $cw) - $cw / 2}]
        set cy [expr {$top + 14 + (($k * 0.38 + 0.1) - floor($k * 0.38 + 0.1)) * 0.5 * $R}]
        set ch [expr {7 + 8 * $cl}]
        set tg [list wxcloud wxc$seed-$k]
        set shade [fmix $ccol [fsky 10] 0.35]
        fr $c [expr {$cx + 0.05 * $cw}] [expr {$cy + $ch - 2}] [expr {$cx + 0.95 * $cw}] [expr {$cy + $ch + 2}] $shade $tg
        fr $c $cx $cy [expr {$cx + $cw}] [expr {$cy + $ch}] $ccol $tg
        fr $c [expr {$cx + 0.18 * $cw}] [expr {$cy - 0.8 * $ch}] [expr {$cx + 0.62 * $cw}] $cy $ccol $tg
        fr $c [expr {$cx + 0.4 * $cw}] [expr {$cy - 1.4 * $ch}] [expr {$cx + 0.58 * $cw}] [expr {$cy - 0.8 * $ch}] $ccol $tg
    }
    # The hills and the town; fog pales them, and snow puts a white line on them.
    set fogc [fmix #3a3852 #d6d2de $day]
    set fogk [expr {$kind eq "fog" ? 0.55 : 0.0}]
    set hill [fmix $P(hill) $fogc $fogk]
    set hill2 [fmix $P(hill2) $fogc [expr {$fogk * 0.8}]]
    set pts {}
    for {set x $x0} {$x <= $x1 + 40} {incr x 40} { lappend pts $x [expr {$sill - 0.36 * $R + 0.07 * $R * sin(($x + $seed * 90) / 90.0)}] }
    fhillcols $c $x0 $x1 $sill $pts $hill
    if {$kind eq "snow"} { $c create line {*}$pts -fill [fmix #f4f2fa $hill 0.25] -width 2 }
    set pts {}
    for {set x $x0} {$x <= $x1 + 30} {incr x 30} { lappend pts $x [expr {$sill - 0.22 * $R + 0.05 * $R * sin(($x * 1.7 + $seed * 40) / 60.0)}] }
    fhillcols $c $x0 $x1 $sill $pts $hill2
    if {$kind eq "snow"} { $c create line {*}$pts -fill [fmix #f4f2fa $hill2 0.3] -width 2 }
    set lk $P(lampk)
    set wcol [fmix [fmix $hill2 $FI(window) 0.3] $FI(window) $lk]
    if {$kind eq "fog"} { set wcol [fmix $wcol $fogc 0.35] }
    for {set x [expr {$x0 + 14}]} {$x < $x1} {incr x 78} {
        set hw [expr {30 + ($x * 7 + $seed) % 22}]
        set rt [expr {$sill - 0.17 * $R - ($x * 3 + $seed * 5) % 14}]
        fr $c $x $rt [expr {$x + $hw}] $sill $hill2
        $c create polygon $x [expr {$rt + 1}] [expr {$x + $hw / 2}] [expr {$rt - 14}] [expr {$x + $hw}] [expr {$rt + 1}] -width 0 -fill $hill2
        if {$kind eq "fog" && $lk > 0.3} { fr $c [expr {$x + 6}] [expr {$rt + 6}] [expr {$x + 16}] [expr {$rt + 17}] [fmix $wcol $hill2 0.5] }
        fr $c [expr {$x + 8}] [expr {$rt + 8}] [expr {$x + 14}] [expr {$rt + 15}] $wcol
    }
    if {$seed == 1} { fairitems $c $x0 $x1 $top $sill $R }
    # Rain: thin slanted streaks; snow: slow flakes. floorstep moves them.
    if {$kind in {rain storm snow}} {
        set vx [dict get $::WX vx]
        if {$kind eq "snow"} {
            set colw [fmix #f4f2fa [fsky 12] 0.15]
            set gx 34
            set gy 30
            for {set y [expr {$top - $gy}]} {$y < $sill} {set y [expr {$y + $gy}]} {
                for {set x [expr {$x0 - $gx}]} {$x < $x1 + $gx} {set x [expr {$x + $gx}]} {
                    set j [expr {(int($x * 7 + $y * 3) % 17)}]
                    set s [expr {$j % 3 ? 2 : 3}]
                    fr $c [expr {$x + $j}] [expr {$y + $j}] [expr {$x + $j + $s}] [expr {$y + $j + $s}] $colw [list wxsnow wxprecip]
                }
            }
        } else {
            set colr [fmix [fsky 12] [fmix #9aa4c4 #e8ecf8 $day] 0.55]
            set gx 44
            set gy 40
            set sl [expr {max(-6, min(6, $vx * 0.25))}]
            for {set y [expr {$top - $gy}]} {$y < $sill} {set y [expr {$y + $gy}]} {
                for {set x [expr {$x0 - $gx}]} {$x < $x1 + $gx} {set x [expr {$x + $gx}]} {
                    set j [expr {(int($x * 5 + $y * 11) % 29)}]
                    $c create line [expr {$x + $j}] [expr {$y + $j}] [expr {$x + $j + $sl}] [expr {$y + $j + 12}] -fill $colr -width 1 -tags [list wxrain wxprecip]
                }
            }
        }
    }
}

# ---- app/draw-hall.tcl ----
# SPDX-License-Identifier: MIT
#
# The hall of one row: the sky through the windows, the roof truss, the
# piers, the back wall, the lamps, and the signs.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

proc fhall {c x0 x1 top sill fy bot u seed} {
    # The hall of one row: the sky and the town through the windows (from
    # top to sill), the roof truss, the piers, the back wall of the floor
    # with its details, and the floor.
    global P FI
    set R [expr {max(20, $sill - $top)}]
    # The sky in twenty bands (kept for the storm flash and the hover card).
    for {set k 0} {$k < 20} {incr k} {
        set col [fsky $k]
        set id [fr $c $x0 [expr {$top + $k * $R / 20.0}] $x1 [expr {$top + ($k + 1) * $R / 20.0 + 1}] $col [list skyband]]
        lappend ::fskyids $id $col
    }
    # The stars fade out from -12 to -4 degrees, and hide behind a cloudy sky.
    set e [fget [fget $::FLOOR sky] elev]
    set sa [expr {[string is double -strict $e] ? max(0.0, min(1.0, (-4 - $e) / 8.0)) : max(0.0, min(1.0, ($P(dark) - 1.1) * 1.4))}]
    set sa [expr {$sa * max(0.0, 1 - 1.6 * [dict get $::WX cloud])}]
    if {$sa > 0.05} {
        set col [fmix $P(sky0) #dcd6ff $sa]
        for {set k 0} {$k < 34} {incr k} {
            set x [expr {$x0 + ($k * 131 + $seed * 57) % int(max(1, $x1 - $x0))}]
            set y [expr {$top + 12 + ($k * 37 + $seed * 11) % int(max(1, $R * 0.5))}]
            fr $c $x $y [expr {$x + 2}] [expr {$y + 2}] $col
        }
    }
    if {![string is double -strict $e] && $seed == 1} {
        # Old data with no sky: the sun and the moon of the shift, as before.
        set p $P(dark)
        set sx [expr {$x0 + 0.16 * ($x1 - $x0)}]
        if {$p < 1.35} {
            set sy [expr {$top + 0.25 * $R + 0.45 * $R * min(1.0, $p)}]
            set col [fmix #fff2c8 $FI(flame) [expr {$p * 0.8}]]
            fglow $c $sx $sy [expr {0.2 * $R + 26}] $col [fsky [expr {int(min(19, 20 * ($sy - $top) / $R))}]] sun 10
            $c create oval [expr {$sx - 15}] [expr {$sy - 15}] [expr {$sx + 15}] [expr {$sy + 15}] -width 0 -fill $col
        } else {
            set mx [expr {$x0 + 0.46 * ($x1 - $x0)}]
            set my [expr {$top + 0.3 * $R}]
            fglow $c $mx $my [expr {0.12 * $R + 20}] #dcd6ff [fsky 4] moon 10
            $c create oval [expr {$mx - 11}] [expr {$my - 11}] [expr {$mx + 11}] [expr {$my + 11}] -width 0 -fill #eee8f8
            $c create oval [expr {$mx - 5}] [expr {$my - 13}] [expr {$mx + 15}] [expr {$my + 7}] -width 0 -fill [fsky 4]
        }
    }
    fskyfar $c $x0 $x1 $top $sill $R $seed
    set w [expr {$x1 - $x0}]
    # A few drops run down the panes on a rainy day.
    if {[dict get $::WX kind] in {rain storm}} {
        set dc [fmix [fsky 14] #e8ecf8 0.45]
        for {set k 0} {$k < 7} {incr k} {
            set dx [expr {$x0 + 30 + ($k * 197 + $seed * 61) % int(max(1, $w - 60))}]
            set dy [expr {$top + 30 + ($k * 53) % int(max(1, $R - 60))}]
            fr $c $dx $dy [expr {$dx + 2}] [expr {$dy + 5}] $dc [list wxdrop]
        }
        set ::fdroprange [list $top $sill]
    }
    set chord [expr {$top + max(14, min(26, 0.1 * $R))}]
    fr $c $x0 $top $x1 [expr {$top + 5}] $P(pier)
    set step [expr {max(28, 2 * ($chord - $top))}]
    set tcol [fmix $P(pier) [fsky 4] 0.25]
    for {set x $x0} {$x < $x1} {set x [expr {$x + $step}]} {
        $c create line $x [expr {$top + 4}] [expr {$x + $step / 2.0}] $chord [expr {$x + $step}] [expr {$top + 4}] -fill $tcol -width 2
    }
    fr $c $x0 $chord $x1 [expr {$chord + 6}] $P(pier)
    fr $c $x0 $chord $x1 [expr {$chord + 1}] [fmix $P(pier) $P(edge) 0.5]
    set n [expr {max(3, round($w / 170.0))}]
    set pw [expr {$w / double($n)}]
    fr $c $x0 [expr {($chord + $sill) / 2.0 - 1}] $x1 [expr {($chord + $sill) / 2.0 + 1}] $P(pier)
    for {set k 0} {$k <= $n} {incr k} {
        set x [expr {$x0 + $k * $pw}]
        fr $c [expr {$x - 6}] $chord [expr {$x + 6}] $sill $P(pier)
        fr $c [expr {$x - 6}] $chord [expr {$x - 4}] $sill [fmix $P(pier) $P(edge) 0.45]
        if {$k < $n} { fr $c [expr {$x + $pw / 2 - 1}] $chord [expr {$x + $pw / 2 + 1}] $sill $P(pier) }
    }
    # The back wall of the floor: the light of the day falls on it in shafts.
    fr $c $x0 [expr {$sill - 3}] $x1 [expr {$sill + 5}] [fmix $P(pier) $P(edge) 0.3]
    fr $c $x0 [expr {$sill - 3}] $x1 [expr {$sill - 2}] [fmix $P(pier) $P(edge) 0.8]
    if {[dict get $::WX kind] eq "snow"} { fr $c $x0 [expr {$sill - 5}] $x1 [expr {$sill - 2}] [fmix #f4f2fa $P(pier) 0.15] }
    fr $c $x0 [expr {$sill + 5}] $x1 $fy $P(wall)
    # The light of the sun through the windows: shafts away from the sun,
    # faint when the sun is low or the sky is grey.
    set e [fget [fget $::FLOOR sky] elev]
    set az [fget [fget $::FLOOR sky] az]
    if {[string is double -strict $e] && [string is double -strict $az]} {
        set a [expr {$e > 0 ? 0.09 * min(1.0, $e / 15.0) * (1 - 0.9 * [dict get $::WX cloud]) : 0}]
        set sdir [expr {$az < 180 ? 1 : -1}]
    } else {
        set a [expr {$P(dark) < 1.2 ? 0.09 * (1 - $P(dark) / 1.2) : 0}]
        set sdir 1
    }
    set shafts [expr {$a > 0.004}]
    if {$shafts} {
        set d [expr {$sdir * 0.4 * ($fy - $sill)}]
        set col [fmix $P(wall) $FI(paper) $a]
        for {set k 0} {$k < $n} {incr k} {
            set a0 [expr {$x0 + $k * $pw + 8}]
            set a1 [expr {$a0 + $pw - 16}]
            ftrap $c $a0 $a1 [expr {$sill + 5}] [expr {$a0 + $d}] [expr {$a1 + $d}] $fy 12 $col
        }
    }
    # A band of panels at the foot of the wall, with seams, and a pipe run under the sill.
    set wb [expr {$fy - 22 * $u}]
    fr $c $x0 $wb $x1 $fy $P(wall2)
    fr $c $x0 $wb $x1 [expr {$wb + 2}] [fmix $P(wall2) $P(edge) 0.4]
    for {set x [expr {$x0 + 40}]} {$x < $x1} {incr x 96} { fr $c $x [expr {$wb + 4}] [expr {$x + 1}] $fy [fmix $P(wall2) $P(shade) 0.35] }
    set py [expr {$sill + 12}]
    foreach dy {0 9} {
        set y [expr {$py + $dy}]
        fr $c $x0 $y $x1 [expr {$y + 5}] [fmix $P(mach2) $P(wall) 0.25]
        fr $c $x0 $y $x1 [expr {$y + 1}] [fmix $P(mach2) $FI(steel) 0.4]
    }
    for {set x [expr {$x0 + 60}]} {$x < $x1} {incr x 150} {
        fr $c [expr {$x - 2}] [expr {$py - 3}] [expr {$x + 3}] [expr {$py + 17}] $P(mach)
        fr $c [expr {$x - 2}] [expr {$py - 3}] [expr {$x - 1}] [expr {$py + 17}] [fmix $P(mach) $FI(steel) 0.4]
    }
    # The floor: a lit edge, tile seams, a painted lane, and marks of wear.
    fr $c $x0 $fy $x1 $bot $P(ground)
    fr $c $x0 $fy $x1 [expr {$fy + 3}] $P(edge)
    set seam [fmix $P(ground) $P(edge) 0.18]
    set prev [expr {$fy + 3}]
    foreach dy {14 32 56} k {0 1 2} {
        set y [expr {$fy + $dy}]
        if {$y >= $bot - 2} break
        fr $c $x0 $y $x1 [expr {$y + 1}] $seam
        for {set x [expr {$x0 + 30 + $k * 23}]} {$x < $x1} {incr x 70} { fr $c $x $prev [expr {$x + 1}] $y $seam }
        set prev [expr {$y + 1}]
    }
    set lane [fmix $P(ground) $FI(gold) 0.22]
    for {set x [expr {$x0 + 12}]} {$x < $x1 - 20} {incr x 36} { fr $c $x [expr {$fy + 7}] [expr {$x + 20}] [expr {$fy + 9}] $lane }
    if {$shafts} {
        set colf [fmix $P(ground) $FI(paper) [expr {$a * 0.7}]]
        for {set k 0} {$k < $n} {incr k} {
            set a0 [expr {$x0 + $k * $pw + 8 + $d}]
            set a1 [expr {$a0 + $pw - 16}]
            ftrap $c $a0 $a1 [expr {$fy + 3}] [expr {$a0 + 16 * $sdir}] [expr {$a1 + 16 * $sdir}] [expr {$fy + 20}] 4 $colf
        }
    }
    for {set x [expr {$x0 + 50 + $seed * 13}]} {$x < $x1} {incr x 190} {
        fr $c $x [expr {$fy + 22}] [expr {$x + 9}] [expr {$fy + 23}] [fmix $P(ground) $P(edge) 0.3]
        fr $c [expr {$x + 14}] [expr {$fy + 25}] [expr {$x + 18}] [expr {$fy + 26}] [fmix $P(ground) $P(edge) 0.24]
    }
    return [list $sill $chord $pw $n]
}
# A lamp that hangs from the truss. Lit lamps glow and light a pool on the floor.
proc flamp {c x sill y fy u key {level 1}} {
    # A lamp that hangs from the sill beam. A lit lamp has a soft glow, a
    # warm cone and a pool of light on the floor. level: 1 lit, below 1 a
    # low lamp of the quiet night, 0 dark. The lamps come on as the sun goes
    # down (P(lampk), eased from 1 to -3 degrees).
    global P FI
    $c create line $x [expr {$sill - 2}] $x [expr {$y - 5}] -fill $P(pier) -width 1
    set k $P(lampk)
    set lit [expr {$P(lit) && $level > 0}]
    # The glow stays on the wall under the sill, so it mixes into the wall.
    set base $P(wall)
    set gr [expr {min(38, $y - $sill - 4)}]
    if {$lit && $level < 1} {
        fglow $c $x [expr {$y + 4}] [expr {0.6 * $gr}] $FI(gold) $base lamp$key 10 [expr {$level * $k}]
    } elseif {$lit} {
        foreach j {0 1 2} f {0.035 0.06 0.085} {
            set top [expr {$y + 6}]
            set wt [expr {6 + 2 * $j}]
            set wb [expr {(46 + 16 * $u) * (1 - 0.28 * $j)}]
            ftrap $c [expr {$x - $wt}] [expr {$x + $wt}] $top [expr {$x - $wb}] [expr {$x + $wb}] $fy 14 [fmix $P(wall) $FI(gold) [expr {$f * $k}]]
        }
        fglow $c $x [expr {$y + 4}] $gr $FI(gold) $base lamp$key 10 $k
        lappend ::flamps [list lamp$key $base]
        set pw [expr {60 + 22 * $u}]
        foreach j {0 1 2 3} f {0.05 0.08 0.11 0.14} {
            set rx [expr {$pw * (1 - 0.2 * $j)}]
            fdisc $c $x [expr {$fy + 12.5 - 0.5 * $j}] $rx [expr {11.5 - 2.5 * $j}] [fmix $P(ground) $FI(gold) [expr {$f * $k}]] pool
        }
    }
    set s 9
    $c create polygon [expr {$x - 3}] [expr {$y - 5}] [expr {$x + 3}] [expr {$y - 5}] [expr {$x + $s}] [expr {$y + 2}] [expr {$x - $s}] [expr {$y + 2}] -width 0 -fill $P(mach)
    $c create polygon [expr {$x - 3}] [expr {$y - 5}] [expr {$x - 1}] [expr {$y - 5}] [expr {$x - $s + 3}] [expr {$y + 2}] [expr {$x - $s}] [expr {$y + 2}] -width 0 -fill [fmix $P(mach) $FI(steel) 0.4]
    set bulb [expr {$lit ? [fmix $FI(lampoff) $FI(gold) [expr {$k * ($level < 1 ? 0.6 : 1)}]] : $FI(lampoff)}]
    $c create oval [expr {$x - 3}] [expr {$y + 1}] [expr {$x + 3}] [expr {$y + 6}] -width 0 -fill $bulb
}
# A sign that hangs from the truss: a plate with the name of a station.
proc fsign {c x y text} {
    global P FI
    set id [$c create text [expr {$x + 8}] [expr {$y + 4}] -anchor nw -text $text -font FS -fill $FI(text)]
    lassign [$c bbox $id] a b cc d
    set pl [fpanelr $c $x $y [expr {$cc + 8}] [expr {$d + 4}] 2 $P(pier)]
    $c create line [expr {$x + 6}] [expr {$y - 10}] [expr {$x + 6}] $y -fill $P(pier)
    $c create line [expr {$cc + 2}] [expr {$y - 10}] [expr {$cc + 2}] $y -fill $P(pier)
    $c raise $id
    return [expr {$d + 4}]
}

# ---- app/draw-crates.tcl ----
# SPDX-License-Identifier: MIT
#
# The crates of the floor (a crate is a pull request), the names of the
# seats, and the item in work of each seat.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

interp alias {} fget {} floor::model::get
proc fwho {who} {
    # The page can give a label for each seat.
    if {$who in {W M L} && ![catch {dict exists $::SEATS $who} has] && $has} { return [dict get $::SEATS $who] }
    switch -- $who { W { return Windows } M { return macOS } L { return Linux } default { return "" } }
}
# The text of the item in work of a session: the entry with state "now".
proc fnow {who} {
    # The item in work: the key work of ::FLOOR first, which the
    # coordinator writes at each update; the queue of the plan only when
    # the floor has none (the shared floor has no queue).
    plain [floor::model::nowText $::FLOOR [expr {$::SHARE ? {} : $::QUEUE}] $who [fwho $who]]
}
proc fshort {s n} {
    if {[string length $s] <= $n} { return $s }
    return "[string trimright [string range $s 0 [expr {$n - 2}]]]…"
}
# The base, lit, and shaded colors of a crate.
proc fcolors {p} {
    global FI
    if {[fget $p stage] eq "back"} { return [list $FI(red) $FI(redhi) $FI(redsh)] }
    if {[fget $p kind] eq "issue"} { return [list $FI(box) $FI(boxhi) $FI(boxsh)] }
    # The color of a crate follows the place of its repo in ::REPOS.
    switch -- [lsearch -exact $::REPOS [fget $p repo]] {
        0 { return [list $FI(blue) $FI(bluehi) $FI(bluesh)] }
        1 { return [list $FI(wood) $FI(woodhi) $FI(woodsh)] }
        2 { return [list $FI(green) $FI(greenhi) $FI(greensh)] }
        3 { return [list $FI(violet) $FI(violethi) $FI(violetsh)] }
    }
    return [list $FI(steel) $FI(steelhi) $FI(lampoff)]
}
proc fsfx {name args} {
    # A sound of the floor: the name of a fixed effect and its parameters
    # (who, x: the place from 0 at the left to 1 at the right, and more).
    if {$::fsound && $::fready && [floorshown]} { tojs sfx name $name {*}$args }
}

# A crate with its top left corner at x y: a wooden box with a lid, a
# shaded side, and the stamped number. A rejected crate has a stamp.
set ::FCW 42
set ::FCH 22
proc fcrate {c x y i} {
    # A crate with its top left corner at x y: a wooden box with a lid, a
    # shaded side, corner braces, and the stamped number. A rejected crate
    # has a round stamp with a cross.
    global FI P FCW FCH
    set p $::fcrate($i)
    lassign [fcolors $p] base hi sh
    set w $FCW
    set h $FCH
    set x [expr {round($x)}]
    set y [expr {round($y)}]
    set tags [list crate c$i]
    set sel [expr {$::fsel eq $i}]
    fr $c [expr {$x + 2}] [expr {$y + $h}] [expr {$x + $w + 3}] [expr {$y + $h + 3}] [fmix $P(shade) $P(ground) 0.3] $tags
    $c create rectangle $x $y [expr {$x + $w}] [expr {$y + $h}] -fill $base -outline [expr {$sel ? $FI(gold) : $sh}] -width [expr {$sel ? 2 : 1}] -tags [list crate c$i cb$i]
    set e [expr {max(3, round($h * 0.14))}]
    fr $c [expr {$x + 1}] [expr {$y + 1}] [expr {$x + $w}] [expr {$y + $e}] $hi $tags
    fr $c [expr {$x + 1}] [expr {$y + $e}] [expr {$x + 3}] [expr {$y + $h}] [fmix $base $hi 0.5] $tags
    fr $c [expr {$x + $w - $e - 1}] [expr {$y + $e}] [expr {$x + $w}] [expr {$y + $h}] $sh $tags
    fr $c [expr {$x + 3}] [expr {$y + $h - $e}] [expr {$x + $w - $e - 1}] [expr {$y + $h - $e + 1}] $sh $tags
    foreach cx [list [expr {$x + 4}] [expr {$x + $w - $e - 4}]] {
        fr $c $cx [expr {$y + $e + 2}] [expr {$cx + 1}] [expr {$y + $e + 3}] $sh $tags
        fr $c $cx [expr {$y + $h - $e - 3}] [expr {$cx + 1}] [expr {$y + $h - $e - 2}] $sh $tags
    }
    set n [fshort [fget $p n] 6]
    if {[fget $p kind] eq "issue"} { set n "#$n" }
    $c create text [expr {$x + ($w - $e) / 2.0}] [expr {$y + ($h + $e) / 2.0}] -anchor center -text $n -font $::FCF -fill $FI(paper) -tags $tags
    if {[fget $p stage] eq "back"} {
        set sx [expr {$x + $w - 2}]
        set sy [expr {$y + 2}]
        set r [expr {max(7, $h * 0.28)}]
        $c create oval [expr {$sx - $r}] [expr {$sy - $r}] [expr {$sx + $r}] [expr {$sy + $r}] -fill $FI(paper) -outline $FI(redsh) -width 1 -tags $tags
        set q [expr {$r * 0.5}]
        $c create line [expr {$sx - $q}] [expr {$sy - $q}] [expr {$sx + $q}] [expr {$sy + $q}] -fill $FI(red) -width 2 -tags $tags
        $c create line [expr {$sx + $q}] [expr {$sy - $q}] [expr {$sx - $q}] [expr {$sy + $q}] -fill $FI(red) -width 2 -tags $tags
    }
    $c bind c$i <Button-1> [list floorpick $i]
    $c bind c$i <Double-Button-1> [list flooropen $i]
    set key "[fget $p kind][fget $p repo]#[fget $p n]"
    set st [fget $p stage]
    if {[info exists ::fstage($key)] && $::fstage($key) ne $st && [info exists ::fpos($key)] && [floorshown] && $::fready} {
        fslidestart $key $::fstage($key) $st $::fpos($key) [list $x $y] [fget $p who]
    }
    if {[info exists ::fslide($key)]} {
        lassign [fslideat $key] px py
        $c move c$i [expr {$px - $x}] [expr {$py - $y}]
        set ::fslidecur($key) [list $px $py]
        lappend ::fslides [list c$i $key $x $y]
    }
    set ::fstage($key) $st
    set ::fpos($key) [list $x $y]
    return [expr {$x + $w}]
}
proc fhidden {i x y} {
    set p $::fcrate($i)
    set key "[fget $p kind][fget $p repo]#[fget $p n]"
    set ::fstage($key) [fget $p stage]
    set ::fpos($key) [list $x $y]
}
# The text for the crates that do not fit.
proc fmore {c x y k} {
    global FI
    $c create text [expr {$x + 4}] [expr {$y + 11}] -anchor w -text "+$k" -font FS -fill $FI(text)
}
# A round badge with +k at the top right corner (x y) of a crate.
proc fbadge {c x y k} {
    global FI
    set t [$c create text $x $y -anchor center -text "+$k" -font FX -fill $FI(paperink)]
    lassign [$c bbox $t] a b r d
    set rr [expr {max($r - $a, $d - $b) / 2.0 + 3}]
    $c create oval [expr {$x - $rr}] [expr {$y - $rr}] [expr {$x + $rr}] [expr {$y + $rr}] -width 0 -fill $FI(gold)
    $c raise $t
}
# Puts crates in rows from the bottom up. It returns the y of the top row.
proc fstack {c ids x0 x1 bottom tiers} {
    global FCW FCH
    set per [expr {max(1, int(($x1 - $x0 + 3) / ($FCW + 3)))}]
    set room [expr {$per * $tiers}]
    set n [llength $ids]
    # With one place only, the first crate stands there with the count of
    # the others on it; else the last place holds the count.
    set one [expr {$room == 1 && $n > 1}]
    set show [expr {$one ? 1 : ($n > $room ? $room - 1 : $n)}]
    set k 0
    set top $bottom
    foreach i [lrange $ids 0 [expr {$show - 1}]] {
        set x [expr {$x0 + ($k % $per) * ($FCW + 3)}]
        set y [expr {$bottom - $FCH - ($k / $per) * ($FCH + 3)}]
        fcrate $c $x $y $i
        set top [expr {min($top, $y)}]
        incr k
    }
    if {$one} {
        set x $x0
        set y [expr {$bottom - $FCH}]
        fbadge $c [expr {$x + $FCW}] $y [expr {$n - 1}]
        foreach i [lrange $ids 1 end] { fhidden $i $x $y }
    } elseif {$n > $show} {
        set x [expr {$x0 + ($k % $per) * ($FCW + 3)}]
        set y [expr {$bottom - $FCH - ($k / $per) * ($FCH + 3)}]
        fmore $c $x $y [expr {$n - $show}]
        # The hidden crates keep their stage, at the place of the count.
        foreach i [lrange $ids $show end] { fhidden $i $x $y }
    }
    return $top
}

# ---- app/draw-workers.tcl ----
# SPDX-License-Identifier: MIT
#
# The three workers: their figures, their poses at each frame, their
# bubbles, and the note card of a seat that is off.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the three workers. Each one is a set of items that fpose moves.
# Windows: blue overalls and a flat cap. macOS: a violet sweater and a
# knit cap. Linux, the coordinator: a green vest with gold stripes and a
# hard hat.
proc fwcolors {who} {
    global FI
    switch -- $who {
        W { return [list $FI(blue) $FI(bluesh) $FI(bluehi) $FI(navy)] }
        M { return [list $FI(violet) $FI(violetsh) $FI(violethi) $FI(hair)] }
        default { return [list $FI(green) $FI(greensh) $FI(greenhi) $FI(navy)] }
    }
}
proc fworker {c who x fy u d} {
    # A worker: a set of items that fpose moves. Windows has blue overalls
    # and a flat cap; macOS a violet sweater and a knit cap; Linux, the
    # coordinator, a green vest with gold stripes and a hard hat.
    global FI P
    lassign [fwcolors $who] c1 csh chi leg
    set t wk$who
    set parts {shadow legb legf shoeb shoef armb handb torso tshade thi d1 d2 belt buckle neck head ear hair eye brow cheek mouth hat1 hat2 hat3 armf handf prop1 prop2}
    foreach part $parts {
        set tg [list $t $t-$part]
        switch -- $part {
            shadow { $c create oval 0 0 1 1 -width 0 -fill [fmix $P(ground) $P(shade) 0.7] -tags $tg }
            legb { fr $c 0 0 1 1 [fmix $leg $FI(sil) 0.3] $tg }
            legf { fr $c 0 0 1 1 $leg $tg }
            shoeb - shoef { fr $c 0 0 1 1 $FI(sil) $tg }
            armb { $c create line 0 0 1 1 -fill [fmix $csh $FI(sil) 0.3] -width [expr {max(3, round(4 * $u))}] -capstyle round -tags $tg }
            armf { $c create line 0 0 1 1 -fill $c1 -width [expr {max(3, round(4 * $u))}] -capstyle round -tags $tg }
            handb { fr $c 0 0 1 1 [fmix $FI(face) $FI(warmsh) 0.3] $tg }
            handf { fr $c 0 0 1 1 $FI(face) $tg }
            torso { fr $c 0 0 1 1 $c1 $tg }
            tshade { fr $c 0 0 1 1 $csh $tg }
            thi { fr $c 0 0 1 1 $chi $tg }
            d1 - d2 { fr $c 0 0 1 1 [expr {$who eq "L" ? $FI(gold) : $chi}] $tg }
            belt { fr $c 0 0 1 1 $FI(sil) $tg }
            buckle { fr $c 0 0 1 1 $FI(steelhi) $tg }
            neck - ear { fr $c 0 0 1 1 [fmix $FI(face) $FI(warmsh) 0.35] $tg }
            head { fr $c 0 0 1 1 $FI(face) $tg }
            hair { fr $c 0 0 1 1 [expr {$who eq "W" ? $FI(brown) : $FI(hair)}] $tg }
            eye { fr $c 0 0 1 1 $FI(sil) $tg }
            brow { fr $c 0 0 1 1 [expr {$who eq "W" ? $FI(brown) : $FI(hair)}] $tg }
            cheek { fr $c 0 0 1 1 [fmix $FI(face) $FI(warm) 0.45] $tg }
            mouth { fr $c 0 0 1 1 [fmix $FI(face) $FI(redsh) 0.6] $tg }
            hat1 { fr $c 0 0 1 1 [switch -- $who { W { set FI(navy) } M { set FI(warm) } default { set FI(gold) } }] $tg }
            hat2 { fr $c 0 0 1 1 [switch -- $who { W { set FI(navyhi) } M { set FI(warmsh) } default { set FI(window) } }] $tg }
            hat3 { fr $c 0 0 1 1 [switch -- $who { W { set FI(navy) } M { set FI(gold) } default { set FI(paper) } }] $tg }
            prop1 { $c create line 0 0 1 1 -fill [expr {$who eq "M" ? $FI(sil) : $FI(steel)}] -width [expr {max(2, round(2 * $u))}] -tags $tg }
            prop2 { fr $c 0 0 1 1 [expr {$who eq "M" ? $FI(greenhi) : $FI(steelhi)}] $tg }
        }
    }
    $c bind $t <Button-1> [list floorworker $who]
    set ::fwk($who) [dict create x $x home $x fy $fy u $u d $d d0 $d mode idle hx 0 hy 0 nod 0 walk 0 stride 0 sig ""]
}
# Moves the items of a worker to the pose of this frame.
proc fpose {who} {
    # Moves the items of a worker to the pose of this frame. A pose that did
    # not change since the last frame costs nothing.
    if {![info exists ::fwk($who)]} return
    set c $::FC
    set w $::fwk($who)
    dict with w {}
    set ph $::fphase
    set seed [string first $who WML]
    # The breath and the blink of the idle state; reduced motion stops them.
    set b [expr {!$::REDUCED && sin($ph * 0.16 + $seed * 2.1) > 0.35 ? -1 : 0}]
    set hb [expr {$b + ($nod > 0 ? 1 : 0) - ([info exists look] && $look ? 1 : 0)}]
    # The swing of the legs follows the distance of the walk (stride), not
    # the clock, so a planted foot moves back as fast as the body moves on:
    # the feet do not slide.
    set sw [expr {$walk ? round(2.4 * sin($stride) * 2) / 2.0 : 0}]
    set blink [expr {!$::REDUCED && ($ph + $seed * 13) % 43 < 2}]
    set talking [expr {$mode eq "talk" && $ph % 4 < 2}]
    # The hands, in local units (x to the front, y up from the feet).
    switch -- $mode {
        work {
            if {$who eq "W"} { set f [list 10 [expr {-27 - round(5 * abs(sin($ph * 0.42)))}]]; set k {6 -24} } \
            elseif {$who eq "M"} { set f [list 9 [expr {-29 + $b + round(sin($ph * 0.9))}]]; set k {7 -27} } \
            else { set f [list 4 [expr {-21 + $b}]]; set k {-4 -21} }
        }
        talk { set f [list 10 [expr {-39 + round(2.5 * sin($ph * 0.35))}]]; set k {-3 -22} }
        listen { set f [list 7 [expr {-30 + round(sin($ph * 0.3))}]]; set k {-3 -22} }
        give - take { set f {14 -33}; set k {-3 -22} }
        carry { set f {9 -33}; set k {7 -33} }
        qa {
            set q [expr {($ph + $seed * 11) % 40}]
            set f [list [expr {8 + ($q < 6 ? round(sin($q * 1.0) * 1.5) : 0)}] [expr {-33 + ($q < 6 ? 1 : 0)}]]
            set k {5 -30}
        }
        push { set f {13 -27}; set k {11 -27} }
        lever { set f {0 0}; set k {-4 -21} }
        default { set f [list 4 [expr {-20 + $b}]]; set k [list -4 [expr {-20 + $b}]] }
    }
    set s [list $x $d $b $hb $sw $blink $talking $mode $f $k $hx $hy]
    if {$s eq $sig} return
    dict set ::fwk($who) sig $s
    set t wk$who
    set L [list apply {{x fy u d x0 y0 x1 y1} {
        set a [expr {$x + $d * $x0 * $u}]
        set b [expr {$x + $d * $x1 * $u}]
        list [expr {round(min($a, $b))}] [expr {round($fy + $y0 * $u)}] [expr {round(max($a, $b))}] [expr {round($fy + $y1 * $u)}]
    }} $x $fy $u $d]
    set P [list apply {{x fy u d lx ly} { list [expr {$x + $d * $lx * $u}] [expr {$fy + $ly * $u}] }} $x $fy $u $d]
    $c coords $t-shadow {*}[{*}$L -12 -1.5 12 2]
    $c coords $t-legb {*}[{*}$L [expr {-5 + $sw}] -18 [expr {-0.5 + $sw}] -3]
    $c coords $t-legf {*}[{*}$L [expr {0.5 - $sw}] -18 [expr {5 - $sw}] -3]
    $c coords $t-shoeb {*}[{*}$L [expr {-6 + $sw}] -3 [expr {1 + $sw}] 0]
    $c coords $t-shoef {*}[{*}$L [expr {-0.5 - $sw}] -3 [expr {7 - $sw}] 0]
    lassign [{*}$P 0 [expr {-37 + $b}]] sx sy
    lassign [{*}$P {*}$k] bx by
    if {$mode eq "carry" || $mode eq "push"} { set sxb [expr {$sx - $d * 2 * $u}] } else { set sxb [expr {$sx - $d * 3 * $u}] }
    $c coords $t-armb $sxb $sy $bx $by
    set hs [expr {1.7 * $u}]
    $c coords $t-handb [expr {round($bx - $hs)}] [expr {round($by - $hs)}] [expr {round($bx + $hs)}] [expr {round($by + $hs)}]
    lassign [{*}$L -8 [expr {-41 + $b}] 8 -16] a0 a1 a2 a3
    $c coords $t-torso $a0 $a1 $a2 $a3
    $c coords $t-tshade [expr {$a2 - round(4 * $u)}] $a1 $a2 $a3
    $c coords $t-thi $a0 $a1 [expr {$a0 + round(1.5 * $u)}] $a3
    $c coords $t-belt {*}[{*}$L -8 -19 8 -16]
    $c coords $t-buckle {*}[{*}$L 1 -19 4 -16]
    switch -- $who {
        W { $c coords $t-d1 {*}[{*}$L -5 [expr {-41 + $b}] -3 -28]; $c coords $t-d2 {*}[{*}$L 3 [expr {-41 + $b}] 5 -28] }
        M { $c coords $t-d1 {*}[{*}$L -8 [expr {-41 + $b}] 8 [expr {-38 + $b}]]; $c coords $t-d2 {*}[{*}$L -3 -31 3 -30] }
        default { $c coords $t-d1 {*}[{*}$L -8 -32 8 -29]; $c coords $t-d2 {*}[{*}$L -8 -25 8 -23] }
    }
    $c coords $t-neck {*}[{*}$L -2 [expr {-43 + $hb}] 2 [expr {-41 + $b}]]
    $c coords $t-head {*}[{*}$L -6 [expr {-55 + $hb}] 6 [expr {-42 + $hb}]]
    $c coords $t-ear {*}[{*}$L -2.5 [expr {-50 + $hb}] -0.5 [expr {-47 + $hb}]]
    $c coords $t-eye {*}[{*}$L 2.5 [expr {($blink ? -49 : -50) + $hb}] 4 [expr {-48 + $hb}]]
    $c coords $t-brow {*}[{*}$L 2 [expr {-52 + $hb}] 5 [expr {-51.2 + $hb}]]
    $c coords $t-cheek {*}[{*}$L 1 [expr {-47 + $hb}] 3.5 [expr {-46 + $hb}]]
    $c coords $t-mouth {*}[{*}$L 3 [expr {($talking ? -46.5 : -45.5) + $hb}] 5.5 [expr {-44.6 + $hb}]]
    switch -- $who {
        W {
            $c coords $t-hair {*}[{*}$L -7 [expr {-53 + $hb}] -3 [expr {-46 + $hb}]]
            $c coords $t-hat1 {*}[{*}$L -7 [expr {-58 + $hb}] 6 [expr {-52 + $hb}]]
            $c coords $t-hat2 {*}[{*}$L -6 [expr {-58 + $hb}] -2 [expr {-57 + $hb}]]
            $c coords $t-hat3 {*}[{*}$L 4 [expr {-54 + $hb}] 11 [expr {-52 + $hb}]]
        }
        M {
            $c coords $t-hair {*}[{*}$L -7 [expr {-53 + $hb}] -3 [expr {-42 + $hb}]]
            $c coords $t-hat1 {*}[{*}$L -7 [expr {-60 + $hb}] 7 [expr {-52 + $hb}]]
            $c coords $t-hat2 {*}[{*}$L -7 [expr {-54 + $hb}] 7 [expr {-52 + $hb}]]
            $c coords $t-hat3 {*}[{*}$L -2 [expr {-63 + $hb}] 2 [expr {-60 + $hb}]]
        }
        default {
            $c coords $t-hair {*}[{*}$L -6 [expr {-53 + $hb}] -4 [expr {-49 + $hb}]]
            $c coords $t-hat1 {*}[{*}$L -6.5 [expr {-60 + $hb}] 6.5 [expr {-53 + $hb}]]
            $c coords $t-hat2 {*}[{*}$L -9 [expr {-54 + $hb}] 9 [expr {-52 + $hb}]]
            $c coords $t-hat3 {*}[{*}$L -5 [expr {-59 + $hb}] -1 [expr {-58 + $hb}]]
        }
    }
    if {$mode eq "lever"} {
        set fx $hx
        set fyy $hy
    } else {
        lassign [{*}$P {*}$f] fx fyy
    }
    $c coords $t-armf [expr {$sx + $d * $u}] $sy $fx $fyy
    $c coords $t-handf [expr {round($fx - $hs)}] [expr {round($fyy - $hs)}] [expr {round($fx + $hs)}] [expr {round($fyy + $hs)}]
    dict set ::fwk($who) handx $fx
    dict set ::fwk($who) handy $fyy
    if {$mode eq "qa"} {
        # The clipboard in the back hand, the pen in the front hand.
        lassign [{*}$P {*}$k] kx ky
        set cx0 [expr {min($kx, $kx + $d * 7 * $u)}]
        set cx1 [expr {max($kx, $kx + $d * 7 * $u)}]
        $c coords $t-prop2 [expr {round($cx0)}] [expr {round($ky - 8 * $u)}] [expr {round($cx1)}] [expr {round($ky + 1 * $u)}]
        $c coords $t-prop1 $fx $fyy [expr {$fx + $d * 1.5 * $u}] [expr {$fyy - 3 * $u}]
    } elseif {$who eq "W" && $mode in {work idle}} {
        $c coords $t-prop1 $fx $fyy [expr {$fx + $d * 3 * $u}] [expr {$fyy - 9 * $u}]
        $c coords $t-prop2 [expr {round($fx + $d * 3 * $u - 2 * $u)}] [expr {round($fyy - 12 * $u)}] [expr {round($fx + $d * 3 * $u + 2 * $u)}] [expr {round($fyy - 9 * $u)}]
    } elseif {$who eq "M" && $mode in {work idle}} {
        set ax [expr {$fx + $d * $u}]
        set bx2 [expr {$fx + $d * 8 * $u}]
        $c coords $t-prop1 $ax [expr {$fyy - 3 * $u}] $bx2 [expr {$fyy - 5 * $u}]
        $c coords $t-prop2 [expr {round(min($ax, $bx2))}] [expr {round($fyy - 9 * $u)}] [expr {round(max($ax, $bx2))}] [expr {round($fyy - 6 * $u)}]
    } else {
        # A prop out of use folds into the hand, so the box of the worker stays true.
        $c coords $t-prop1 $fx $fyy $fx $fyy
        $c coords $t-prop2 [expr {round($fx)}] [expr {round($fyy)}] [expr {round($fx)}] [expr {round($fyy)}]
    }
}
proc fstatus {who} {
    # The status of a seat: work (at its station), qa (the QA pass at the
    # shipping bay), or off (stopped for the day).
    floor::model::status $::FLOOR $who
}
proc freach {who} { expr {[info exists ::fwk($who)] || [info exists ::fspot($who)]} }
proc fat {who} {
    # Where a message reaches a worker: the body, or the note card at its station.
    if {[info exists ::fwk($who)]} {
        set u [dict get $::fwk($who) u]
        return [list [dict get $::fwk($who) x] [expr {[dict get $::fwk($who) fy] - 34 * $u}]]
    }
    if {[info exists ::fspot($who)]} { return $::fspot($who) }
    return {0 0}
}
proc fu {who} { expr {[info exists ::fwk($who)] ? [dict get $::fwk($who) u] : $::fu} }
# The note card of a worker that is off, pinned where its bubble would be:
# a paper with a pin and a folded corner. Its text is the item in work of
# the session, or "off".
proc fnote {c who x0 x1 bottom minTop} {
    global FI P
    set text [fnow $who]
    if {$text eq ""} { set text "off" }
    set tags [list note note$who]
    set w [expr {min($x1 - $x0, 220)}]
    set pad 9
    set h1 [$c create text [expr {$x0 + $pad}] 0 -anchor nw -width [expr {$w - 2 * $pad}] -text "[fwho $who]  ·  stopped for the day" -font FS -fill [fmix $FI(paperink) $FI(paper) 0.45] -tags $tags]
    set h2 [$c create text [expr {$x0 + $pad}] 0 -anchor nw -width [expr {$w - 2 * $pad}] -text [fshort $text 60] -font FS -fill $FI(paperink) -tags $tags]
    lassign [$c bbox $h1] a b cc d
    set th1 [expr {$d - $b}]
    lassign [$c bbox $h2] a b cc d
    set th2 [expr {$d - $b}]
    set top [expr {max($minTop, $bottom - $th1 - $th2 - 2 * $pad - 6)}]
    set bottom [expr {$top + $th1 + $th2 + 2 * $pad + 6}]
    set x1 [expr {$x0 + $w}]
    set paper [fmix $FI(paper) $FI(boxhi) 0.25]
    fpanelr $c [expr {$x0 + 3}] [expr {$top + 4}] [expr {$x1 + 3}] [expr {$bottom + 4}] 1 [fmix $P(shade) $P(wall) 0.4] $tags
    fr $c $x0 $top [expr {$x1 - 12}] $bottom $paper $tags
    fr $c [expr {$x1 - 12}] [expr {$top + 12}] $x1 $bottom $paper $tags
    $c create polygon $x0 $top [expr {$x1 - 12}] $top $x1 [expr {$top + 12}] $x1 $bottom $x0 $bottom -fill "" -outline [fmix $paper $FI(paperink) 0.3] -width 1 -tags $tags
    $c create polygon [expr {$x1 - 12}] $top $x1 [expr {$top + 12}] [expr {$x1 - 12}] [expr {$top + 12}] -width 0 -fill [fmix $paper $FI(paperink) 0.18] -tags $tags
    set mx [expr {($x0 + $x1) / 2.0}]
    $c create oval [expr {$mx - 4}] [expr {$top - 3}] [expr {$mx + 4}] [expr {$top + 5}] -width 0 -fill $FI(red) -tags $tags
    $c create oval [expr {$mx - 2}] [expr {$top - 2}] [expr {$mx}] [expr {$top}] -width 0 -fill $FI(redhi) -tags $tags
    $c raise $h1
    $c raise $h2
    $c move $h1 0 [expr {$top + $pad + 2}]
    $c move $h2 0 [expr {$top + $pad + 4 + $th1}]
    # A message reaches the card at its pin, so the light never covers the text.
    set ::fspot($who) [list $mx [expr {$top + 1}]]
    fhoverbind $c note$who worker $who
}
# A speech bubble with its bottom at y and a tail that points at px. kind
# is "work" (the item in work) or "talk" (a message, with a line of time).
proc fbubble {c who x0 x1 bottom px text kind {meta ""} {minTop 0} {fade 1.0}} {
    global FI P
    # fade below 1 mixes the bubble into the wall: a bubble that fades in.
    set paper [fmix $P(wall) $FI(paper) $fade]
    set ink [fmix $P(wall) $FI(paperink) $fade]
    $c delete bub$who
    if {$text eq ""} return
    set tags [list bub bub$who]
    set pad 9
    set w [expr {$x1 - $x0}]
    set chars [string length $text]
    # The line of the time (or the name) first: its height counts.
    set mh 0
    if {$meta ne ""} {
        set mid [$c create text [expr {$x0 + $pad}] 0 -anchor nw -width [expr {$w - 2 * $pad}] -text $meta -font FS -fill [fmix $ink $paper 0.45] -tags $tags]
        lassign [$c bbox $mid] ma mb mc md
        set mh [expr {$md - $mb + 1}]
    }
    while 1 {
        set id [$c create text [expr {$x0 + $pad}] 0 -anchor nw -width [expr {$w - 2 * $pad}] -text [fshort $text $chars] -font FS -fill $ink -tags $tags]
        lassign [$c bbox $id] a b cc d
        set th [expr {$d - $b}]
        set top [expr {$bottom - $th - $mh - 2 * $pad + 2}]
        # The bubble grows up to more lines; it cuts the text only when it
        # would reach above minTop. The card of the worker has the full text.
        if {$top >= $minTop || $chars <= 14} break
        # Before a cut, the line of the name goes: the color of the frame
        # and the worker below say who speaks. The age of old data stays.
        if {$mh > 0 && $kind eq "work" && ![regexp {^[^·]* ago$} $meta]} {
            $c delete $mid
            $c delete $id
            if {[regexp {^(\S.*? ago)  ·  } $meta -> age]} {
                set meta $age
                set mid [$c create text [expr {$x0 + $pad}] 0 -anchor nw -width [expr {$w - 2 * $pad}] -text $meta -font FS -fill [fmix $ink $paper 0.45] -tags $tags]
                lassign [$c bbox $mid] ma mb mc md
                set mh [expr {$md - $mb + 1}]
            } else {
                set meta ""
                set mh 0
            }
            continue
        }
        $c delete $id
        set chars [expr {max(14, int($chars * 0.82))}]
    }
    # Shrink the bubble to the text when the text is short.
    set x1 [expr {min($x1, $cc + $pad + 1)}]
    if {$meta ne ""} { set x1 [expr {min($x0 + $w, max($x1, $mc + $pad + 1))}] }
    # A short bubble slides toward its speaker, inside its own room.
    set rx1 [expr {$x0 + $w}]
    if {$px > $x1 - 14} {
        set sh [expr {min($rx1 - $x1, $px + 30 - $x1)}]
        if {$sh > 0} {
            set x0 [expr {$x0 + $sh}]
            set x1 [expr {$x1 + $sh}]
            $c move $id $sh 0
            if {$meta ne ""} { $c move $mid $sh 0 }
        }
    }
    set border [fmix $P(wall) [expr {$kind eq "talk" ? $FI(gold) : [lindex [fwcolors $who] 0]}] $fade]
    set px [expr {max($x0 + 12, min($x1 - 12, $px))}]
    fpanelr $c [expr {$x0 + 3}] [expr {$top + 3}] [expr {$x1 + 3}] [expr {$bottom + 3}] 3 [fmix $P(shade) $P(wall) 0.35] $tags
    fpanelr $c $x0 $top $x1 $bottom 3 $paper $tags
    $c create polygon {*}[fpanel $x0 $top $x1 $bottom] -fill "" -outline $border -width 2 -tags $tags
    if {$kind eq "talk"} {
        $c create polygon {*}[fpanel [expr {$x0 + 4}] [expr {$top + 4}] [expr {$x1 - 4}] [expr {$bottom - 4}] 2] -fill "" -outline [fmix $FI(gold) $paper 0.5] -width 1 -tags $tags
    }
    $c create polygon [expr {$px - 6}] [expr {$bottom - 1}] [expr {$px + 6}] [expr {$bottom - 1}] $px [expr {$bottom + 9}] -width 0 -fill $paper -tags $tags
    $c create line [expr {$px - 6}] $bottom $px [expr {$bottom + 9}] [expr {$px + 6}] $bottom -fill $border -width 2 -tags $tags
    $c raise $id
    $c move $id 0 [expr {$top + $pad - 1}]
    if {$meta ne ""} {
        $c raise $mid
        $c move $mid 0 [expr {$top + $pad + $th}]
    }
}

# The helpers of a seat (build agents of its session): a small worker
# for each, beside the seat at x, with a tag of its "now:" text above it.
# A helper has no walk and no pose; a hover opens its card.
proc fhelpers {c who x fy u} {
    global FI P
    set list [floor::model::helpers $::FLOOR $who]
    if {![llength $list]} return
    lassign [fwcolors $who] c1 csh chi leg
    set lh [font metrics FX -linespace]
    set k 0
    foreach h $list {
        set hx [expr {$x + (18 + 9 * $k) * $u}]
        set tags [list helper helper$who-$k]
        $c create oval [expr {$hx - 5 * $u}] [expr {$fy - 1.2 * $u}] [expr {$hx + 5 * $u}] [expr {$fy + 1.2 * $u}] -width 0 -fill [fmix $P(ground) $P(shade) 0.7] -tags $tags
        fr $c [expr {$hx - 3 * $u}] [expr {$fy - 9 * $u}] [expr {$hx - 0.5 * $u}] $fy $leg $tags
        fr $c [expr {$hx + 0.5 * $u}] [expr {$fy - 9 * $u}] [expr {$hx + 3 * $u}] $fy $leg $tags
        fr $c [expr {$hx - 4 * $u}] [expr {$fy - 20 * $u}] [expr {$hx + 4 * $u}] [expr {$fy - 9 * $u}] $c1 $tags
        fr $c [expr {$hx - 4 * $u}] [expr {$fy - 15 * $u}] [expr {$hx + 4 * $u}] [expr {$fy - 13.8 * $u}] $FI(gold) $tags
        fr $c [expr {$hx - 3 * $u}] [expr {$fy - 26 * $u}] [expr {$hx + 3 * $u}] [expr {$fy - 20 * $u}] $FI(face) $tags
        fr $c [expr {$hx - 1.6 * $u}] [expr {$fy - 24 * $u}] [expr {$hx - 0.6 * $u}] [expr {$fy - 23 * $u}] $FI(sil) $tags
        fr $c [expr {$hx - 3.6 * $u}] [expr {$fy - 28.5 * $u}] [expr {$hx + 3.6 * $u}] [expr {$fy - 25.5 * $u}] $FI(gold) $tags
        # The tag: the ref, else the text, in few letters.
        set text [expr {[dict get $h repo] ne "" ? "[dict get $h repo] [dict get $h n]" : [fshort [plain [dict get $h t]] 14]}]
        set ty [expr {$fy - 30 * $u - $k * ($lh + 3)}]
        set id [$c create text $hx $ty -anchor s -text $text -font FX -fill $FI(paperink) -tags $tags]
        lassign [$c bbox $id] a b r d
        set paper [fmix $FI(paper) $P(mach) 0.08]
        fr $c [expr {$a - 3}] [expr {$b - 1}] [expr {$r + 3}] [expr {$d + 1}] $paper $tags
        $c raise $id
        fhoverbind $c helper$who-$k helper $who-$k
        incr k
    }
}

# ---- app/draw-stations.tcl ----
# SPDX-License-Identifier: MIT
#
# The stations of the floor: the dock with the office, the benches, the
# gate (the test press), and the CI tunnel. The benches and the gate
# hold the token gauge of their seat (app/draw-tokens.tcl).
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the stations. Each proc gets the phase (back or front), the left
# edge x0, the width w, and the row (a dict: top fy bot u sill chord by ret).
# The last item now; ftagfrom adds a tag to each item made after it.
proc fmark {c} { lindex [$c find all] end }
proc ftagfrom {c id tag} {
    if {$id eq ""} { set id 0 }
    foreach i [$c find all] { if {$i > $id} { $c addtag $tag withtag $i } }
}
# A signal light on a machine: green, amber, or red, with its glow.
proc fsignal {c x y u state key base} {
    # A signal light on a machine: green, amber, or red, with a soft glow.
    global FI P
    switch -- $state { green { set col $FI(green); set core $FI(greenhi) } amber { set col $FI(flame); set core $FI(gold) } red { set col $FI(redhi); set core #ffc0b0 } default { set col "" } }
    if {$col ne ""} {
        fglow $c $x $y [expr {16 + 5 * $u}] $col $base sig$key 10
        if {$state eq "red"} { lappend ::fpulse [list sig$key $col $base] }
    }
    set r [expr {3 + 1.2 * $u}]
    fr $c [expr {$x - $r - 2}] [expr {$y + $r}] [expr {$x + $r + 2}] [expr {$y + $r + 4}] $P(mach2)
    $c create oval [expr {$x - $r}] [expr {$y - $r}] [expr {$x + $r}] [expr {$y + $r}] -width 0 -fill [expr {$col eq "" ? $FI(lampoff) : $col}]
    if {$col ne ""} { $c create oval [expr {$x - $r * 0.6}] [expr {$y - $r * 0.7}] [expr {$x + $r * 0.1}] [expr {$y - $r * 0.05}] -width 0 -fill $core }
    set ::fsigat($key) [list $x $y $col]
}
proc fst_dock {c phase x0 w r f ids} {
    # The dock: the office of the owner on a platform under the windows, the
    # plate with the count of open issues, a pallet with one box for each
    # issue, a hand truck, and a punch clock on the wall.
    global FI P
    if {$phase ne "back"} return
    dict with r {}
    set bx0 [expr {$x0 + 10}]
    set bx1 [expr {$x0 + $w - 10}]
    set oy1 [expr {$sill - 4}]
    set oh [expr {min(0.72 * ($sill - $chord), 66)}]
    set oy0 [expr {$oy1 - $oh}]
    set lit [expr {$P(lampk) > 0.3}]
    set win [expr {$lit ? $FI(window) : [fmix $FI(window) $P(wall) 0.45]}]
    if {$lit} {
        fglow $c [expr {($bx0 + $bx1) / 2.0}] [expr {($oy0 + $oy1) / 2.0 + 4}] [expr {0.45 * ($bx1 - $bx0) + 10}] $FI(gold) [fsky 14] office 10
        # A wide office has a large glow that reaches up to the flip board:
        # the glow goes under the board, so it never covers the text.
        $c lower office board
    }
    fbox $c $bx0 $oy0 $bx1 $oy1 $P(wall2) [fmix $P(wall2) $P(edge) 0.5] [fmix $P(wall2) $P(shade) 0.4] office
    fr $c [expr {$bx0 - 4}] [expr {$oy0 - 6}] [expr {$bx1 + 4}] $oy0 $P(mach2) office
    fr $c [expr {$bx0 - 4}] [expr {$oy0 - 6}] [expr {$bx1 + 4}] [expr {$oy0 - 5}] [fmix $P(mach2) $P(edge) 0.6] office
    set wx0 [expr {$bx0 + 7}]
    set wx1 [expr {$bx1 - 7}]
    set wy0 [expr {$oy0 + 8}]
    set wy1 [expr {$oy1 - 6}]
    fr $c $wx0 $wy0 $wx1 $wy1 $win office
    fr $c $wx0 $wy0 $wx1 [expr {$wy0 + 2}] [fmix $win $FI(paper) 0.5] office
    set dy [expr {$wy1 - 0.3 * ($wy1 - $wy0)}]
    fr $c [expr {$wx0 + 3}] $dy [expr {$wx1 - 3}] [expr {$dy + 3}] $FI(woodsh) office
    fr $c [expr {$wx0 + 6}] [expr {$dy + 3}] [expr {$wx0 + 8}] $wy1 $FI(woodsh) office
    fr $c [expr {$wx1 - 8}] [expr {$dy + 3}] [expr {$wx1 - 6}] $wy1 $FI(woodsh) office
    set lx [expr {$wx1 - 12}]
    $c create line $lx $dy [expr {$lx - 3}] [expr {$dy - 9}] [expr {$lx + 2}] [expr {$dy - 13}] -fill $FI(sil) -width 2 -tags office
    $c create polygon [expr {$lx - 1}] [expr {$dy - 16}] [expr {$lx + 6}] [expr {$dy - 12}] [expr {$lx + 3}] [expr {$dy - 9}] -width 0 -fill $FI(sil) -tags office
    set n [openq]
    if {$n > 0} {
        set ex [expr {$wx0 + 6}]
        set ey [expr {$dy - 9}]
        fr $c $ex $ey [expr {$ex + 14}] [expr {$ey + 9}] $FI(paper) office
        $c create line $ex $ey [expr {$ex + 7}] [expr {$ey + 5}] [expr {$ex + 14}] $ey -fill $FI(warmsh) -width 1 -tags office
        set bxx [expr {$ex + 17}]
        $c create oval $bxx [expr {$ey - 10}] [expr {$bxx + 14}] [expr {$ey + 4}] -width 0 -fill $FI(red) -tags office
        $c create text [expr {$bxx + 7}] [expr {$ey - 3}] -anchor center -text $n -font FS -fill $FI(paper) -tags office
    }
    # The night light by the office door: the one sign of life of a quiet night.
    catch {unset ::fnight}
    if {$::fquiet} {
        set nx [expr {$bx1 - 8}]
        set ny [expr {$oy1 - 16}]
        set ::fnight [fmix $P(wall2) [fsky 14] 0.3]
        fglow $c $nx $ny 18 $FI(gold) $::fnight nightlight 10
        $c create oval [expr {$nx - 3}] [expr {$ny - 3}] [expr {$nx + 3}] [expr {$ny + 3}] -width 0 -fill $FI(gold)
    }
    fr $c [expr {$x0 + 2}] $oy1 [expr {$x0 + $w - 2}] [expr {$oy1 + 6}] $P(mach)
    fr $c [expr {$x0 + 2}] $oy1 [expr {$x0 + $w - 2}] [expr {$oy1 + 1}] [fmix $P(mach) $P(edge) 0.6]
    if {!$::SHARE} { $c bind office <Button-1> { .nb select .nb.ask } }
    # The plate of the day: the count of open issues, and with a known
    # count of closed issues, both as words and a bar of the closed part.
    set num [floor::model::numbers $f]
    set cnt [dict get $num open]
    set closed [dict get $num closed]
    set mid [expr {$x0 + $w / 2.0}]
    set sy [expr {$sill + 30}]
    if {$cnt == 0} {
        set t1 [$c create text $mid [expr {$sy + 8}] -anchor n -width [expr {$w - 36}] -justify center -text "the day is done" -font FS -fill $FI(text) -tags docksign]
    } else {
        set t1 [$c create text $mid [expr {$sy + 4}] -anchor n -text $cnt -font FT -fill $FI(gold) -tags docksign]
        set b1 [lindex [$c bbox $t1] 3]
        set t2 [$c create text $mid $b1 -anchor n -width [expr {$w - 36}] -justify center -text [expr {$closed eq "" ? ($cnt == 1 ? "issue open today" : "issues open today") : "open today, $closed closed"}] -font FS -fill $FI(text) -tags docksign]
    }
    if {$closed ne "" && $closed + $cnt > 0} {
        lassign [$c bbox docksign] a b cc d
        set bw [expr {max(40, $cc - $a)}]
        set bx [expr {$mid - $bw / 2.0}]
        set bar0 [$c create rectangle $bx [expr {$d + 4}] [expr {$bx + $bw}] [expr {$d + 9}] -width 0 -fill [fmix $P(pier) $P(edge) 0.5] -tags docksign]
        set bar1 [$c create rectangle $bx [expr {$d + 4}] [expr {$bx + $bw * $closed / double($closed + $cnt)}] [expr {$d + 9}] -width 0 -fill $FI(gold) -tags docksign]
    }
    lassign [$c bbox docksign] a b cc d
    fpanelr $c [expr {$a - 9}] $sy [expr {$cc + 9}] [expr {$d + 7}] 3 $P(pier) docksign
    $c create polygon {*}[fpanel [expr {$a - 7}] [expr {$sy + 2}] [expr {$cc + 7}] [expr {$d + 5}] 2] -fill "" -outline [fmix $P(pier) $P(edge) 0.6] -width 1 -tags docksign
    $c raise $t1
    if {[info exists t2]} { $c raise $t2 }
    if {[info exists bar0]} { $c raise $bar0; $c raise $bar1 }
    set signbot [expr {$d + 7}]
    $c bind docksign <Button-1> floormilestone
    # A punch clock under the plate, when there is room.
    set pcy [expr {$signbot + 10}]
    if {$fy - $pcy > 30 * $u + 40} {
        set pcx [expr {$mid - 9}]
        fbox $c $pcx $pcy [expr {$pcx + 18}] [expr {$pcy + 24}] $P(mach) [fmix $P(mach) $P(edge) 0.5] $P(mach2) {} 1
        $c create oval [expr {$pcx + 4}] [expr {$pcy + 3}] [expr {$pcx + 14}] [expr {$pcy + 13}] -width 0 -fill $FI(paper)
        $c create line [expr {$pcx + 9}] [expr {$pcy + 8}] [expr {$pcx + 9}] [expr {$pcy + 4}] -fill $FI(paperink)
        fr $c [expr {$pcx + 5}] [expr {$pcy + 16}] [expr {$pcx + 13}] [expr {$pcy + 18}] $FI(sil)
        set signbot [expr {$pcy + 24}]
    }
    # The pallet, and one box for each open issue; a click opens it.
    set px0 [expr {$x0 + 8}]
    set px1 [expr {$x0 + $w - 22}]
    set ph [expr {max(5, 2.5 * $u)}]
    fshadow $c $px0 $px1 $fy
    fr $c $px0 [expr {$fy - $ph}] $px1 [expr {$fy - $ph + 2}] $FI(wood)
    fr $c $px0 [expr {$fy - $ph}] $px1 [expr {$fy - $ph + 1}] $FI(woodhi)
    foreach bx [list $px0 [expr {($px0 + $px1) / 2.0 - 3}] [expr {$px1 - 6}]] { fr $c $bx [expr {$fy - $ph + 2}] [expr {$bx + 6}] $fy $FI(woodsh) }
    set list [fget $ids dock]
    set bs [expr {round(max(16, 7 * $u))}]
    set bh [expr {round($bs * 0.75)}]
    set cols [expr {max(1, int(($px1 - $px0 + 2) / ($bs + 2)))}]
    set rows [expr {max(1, min(6, int(($fy - $ph - $signbot - 10) / ($bh + 1))))}]
    set k 0
    if {[llength $list]} {
        set room [expr {$cols * $rows}]
        set show [expr {[llength $list] > $room ? $room - 1 : [llength $list]}]
        foreach i [lrange $list 0 [expr {$show - 1}]] {
            set row [expr {$k / $cols}]
            set x [expr {round($px0 + ($k % $cols) * ($bs + 2) + ($row % 2) * 2)}]
            set y [expr {round($fy - $ph - ($row + 1) * ($bh + 1))}]
            lassign [fcolors $::fcrate($i)] base hi sh
            set tg [list crate c$i]
            $c create rectangle $x $y [expr {$x + $bs}] [expr {$y + $bh}] -fill $base -outline $sh -width 1 -tags [list crate c$i cb$i]
            fr $c [expr {$x + 1}] [expr {$y + 1}] [expr {$x + $bs}] [expr {$y + 3}] $hi $tg
            fr $c [expr {$x + $bs - 3}] [expr {$y + 3}] [expr {$x + $bs}] [expr {$y + $bh}] $sh $tg
            fr $c [expr {$x + $bs / 2 - 1}] [expr {$y + 1}] [expr {$x + $bs / 2 + 1}] [expr {$y + $bh / 2}] $sh $tg
            $c bind c$i <Button-1> [list floorpick $i]
            $c bind c$i <Double-Button-1> [list flooropen $i]
            incr k
        }
        if {[llength $list] > $show} {
            set row [expr {$k / $cols}]
            $c create text [expr {$px0 + ($k % $cols) * ($bs + 2) + 3}] [expr {$fy - $ph - ($row + 1) * ($bh + 1) + $bh / 2}] -anchor w -text "+[expr {[llength $list] - $show}]" -font FS -fill $FI(text)
        }
    } elseif {$cnt > 0} {
        foreach _ [lrange [lrepeat $cnt x] 0 [expr {min(12, $cols * $rows) - 1}]] {
            set row [expr {$k / $cols}]
            set x [expr {$px0 + ($k % $cols) * ($bs + 2) + ($row % 2) * 2}]
            set y [expr {$fy - $ph - ($row + 1) * ($bh + 1)}]
            fbox $c $x $y [expr {$x + $bs}] [expr {$y + $bh}] $FI(box) $FI(boxhi) $FI(boxsh) {} 1
            incr k
        }
    }
    set hx [expr {$x0 + $w - 14}]
    $c create line $hx [expr {$fy - 12 * $u}] [expr {$hx - 3 * $u}] [expr {$fy - 1.5 * $u}] -fill $FI(steel) -width 2
    $c create line [expr {$hx - 3 * $u}] [expr {$fy - 1.5 * $u}] [expr {$hx + 2 * $u}] [expr {$fy - 1.5 * $u}] -fill $FI(steel) -width 2
    $c create oval [expr {$hx - 4 * $u}] [expr {$fy - 3 * $u}] [expr {$hx - 1 * $u}] $fy -width 0 -fill $FI(sil)
}
proc fst_bench {c phase x0 w r f ids} {
    # The two benches. Each worker has a free spot at the left end of its
    # bench; the crates stand on the bench to the right of it, and a tool
    # board hangs on the wall behind them.
    global FI P FCW FCH
    dict with r {}
    if {$phase ne "back"} return
    set half [expr {$w / 2.0}]
    set k 0
    foreach who {W M} {
        set bx [expr {$x0 + $k * $half + 6}]
        set bw [expr {$half - 12}]
        set px [expr {$bx + 10 * $u}]
        set tb0 [expr {$bx + 24 * $u}]
        set tb1 [expr {$bx + $bw}]
        set top [expr {$fy - 33 * $u}]
        # The tool board, behind the crates, below the band of the bubbles.
        set ty0 [expr {$top - 26 * $u}]
        set ty1 [expr {$top - 6 * $u}]
        set g0 [expr {$tb0 + 4 * $u}]
        set g1 [expr {$tb1 - 4 * $u}]
        if {$g1 - $g0 > 30} {
            fbox $c $g0 $ty0 $g1 $ty1 [fmix $FI(wood) $P(wall) 0.55] [fmix $FI(woodhi) $P(wall) 0.5] [fmix $FI(woodsh) $P(wall) 0.45] {} 1
            set tx [expr {$g0 + 6 * $u}]
            set kk 0
            set tc [fmix $FI(steel) $P(wall) 0.25]
            while {$tx < $g1 - 4 * $u} {
                fr $c [expr {$tx - 1}] [expr {$ty0 + 3 * $u}] [expr {$tx + 1}] [expr {$ty0 + 4 * $u}] $FI(sil)
                switch -- [expr {$kk % 3}] {
                    0 { fr $c [expr {$tx - 1}] [expr {$ty0 + 4 * $u}] [expr {$tx + 1}] [expr {$ty1 - 7 * $u}] $tc; fr $c [expr {$tx - 2 * $u}] [expr {$ty1 - 8 * $u}] [expr {$tx + 2 * $u}] [expr {$ty1 - 4 * $u}] [fmix $FI(redsh) $P(wall) 0.25] }
                    1 { fr $c [expr {$tx - 1}] [expr {$ty0 + 4 * $u}] [expr {$tx + 1}] [expr {$ty1 - 4 * $u}] [fmix $FI(woodsh) $P(wall) 0.2]; fr $c [expr {$tx - 3 * $u}] [expr {$ty0 + 4 * $u}] [expr {$tx + 3 * $u}] [expr {$ty0 + 7 * $u}] $tc }
                    2 { $c create oval [expr {$tx - 3 * $u}] [expr {$ty0 + 4 * $u}] [expr {$tx + 3 * $u}] [expr {$ty0 + 10 * $u}] -outline $tc -width 2; fr $c [expr {$tx - 1}] [expr {$ty0 + 10 * $u}] [expr {$tx + 1}] [expr {$ty1 - 5 * $u}] $tc }
                }
                set tx [expr {$tx + 9 * $u}]
                incr kk
            }
        }
        # The bench: a cabinet with drawers, a leg, and a thick top.
        fshadow $c $tb0 $tb1 $fy
        set fx0 [expr {$tb0 + 2 * $u}]
        set fx1 [expr {$tb1 - 2 * $u}]
        set dx1 [expr {$fx0 + ($fx1 - $fx0) * 0.5}]
        fbox $c $fx0 [expr {$top + 4 * $u}] $dx1 $fy $P(mach) [fmix $P(mach) $P(edge) 0.45] $P(mach2) {} 2
        foreach dy {0 1 2} {
            set y0 [expr {$top + (6 + $dy * 7) * $u}]
            if {$y0 > $fy - 16 * $u} break
            fr $c [expr {$fx0 + 3 * $u}] $y0 [expr {$dx1 - 3 * $u}] [expr {$y0 + 1}] $P(mach2)
            fr $c [expr {($fx0 + $dx1) / 2 - 2 * $u}] [expr {$y0 + 2 * $u}] [expr {($fx0 + $dx1) / 2 + 2 * $u}] [expr {$y0 + 3 * $u}] $FI(steelhi)
        }
        fbox $c [expr {$fx1 - 4 * $u}] [expr {$top + 4 * $u}] $fx1 $fy $P(mach) [fmix $P(mach) $P(edge) 0.45] $P(mach2) {} 1
        fbox $c $tb0 $top $tb1 [expr {$top + 4 * $u}] $FI(wood) $FI(woodhi) $FI(woodsh) {} 2
        # The stool of the worker, and a screen on the wall over the bench:
        # lit while the session works, dark when it is off.
        set st [fstatus $who]
        set sy [expr {$fy - 21 * $u}]
        set m0 [fmark $c]
        fr $c [expr {$px - 2 * $u}] $sy [expr {$px - 1.2 * $u}] $fy [fmix $P(mach2) $FI(steel) 0.3]
        fr $c [expr {$px + 1.2 * $u}] $sy [expr {$px + 2 * $u}] $fy [fmix $P(mach2) $FI(steel) 0.3]
        fr $c [expr {$px - 4 * $u}] [expr {$fy - 7 * $u}] [expr {$px + 4 * $u}] [expr {$fy - 6.4 * $u}] [fmix $P(mach2) $FI(steel) 0.3]
        fbox $c [expr {$px - 6 * $u}] [expr {$sy - 2 * $u}] [expr {$px + 6 * $u}] $sy $FI(wood) $FI(woodhi) $FI(woodsh) {} 1
        set mx0 [expr {$tb0 + 2 * $u}]
        set my0 [expr {$top - 30 * $u}]
        set mx1 [expr {$mx0 + max(26, 12 * $u)}]
        set my1 [expr {$my0 + max(18, 8 * $u)}]
        fr $c [expr {($mx0 + $mx1) / 2 - 1}] $my1 [expr {($mx0 + $mx1) / 2 + 1}] [expr {$my1 + 3 * $u}] $P(mach2)
        fbox $c $mx0 $my0 $mx1 $my1 $P(mach2) [fmix $P(mach2) $P(edge) 0.4] $P(shade) {} 1
        if {$st ne "off"} {
            set scr [expr {$P(dark) > 1 ? $FI(bluehi) : [fmix $FI(navy) $FI(bluehi) 0.55]}]
            fr $c [expr {$mx0 + 2}] [expr {$my0 + 2}] [expr {$mx1 - 3}] [expr {$my1 - 3}] $scr
            foreach sk {0 1 2} lw {0.6 0.4 0.7} { set yy [expr {$my0 + 4 + $sk * 3}]; if {$yy < $my1 - 4} { fr $c [expr {$mx0 + 4}] $yy [expr {$mx0 + 4 + $lw * ($mx1 - $mx0 - 9)}] [expr {$yy + 1}] [fmix $scr $FI(paper) 0.6] } }
        } else {
            fr $c [expr {$mx0 + 2}] [expr {$my0 + 2}] [expr {$mx1 - 3}] [expr {$my1 - 3}] [fmix $P(shade) $P(mach2) 0.3]
        }
        ftagfrom $c $m0 station$who
        if {$st eq "work"} { fworker $c $who $px $fy $u 1 }
        # The token gauge of the seat, on the wall at the right of the
        # screen. The gauge and its line of numbers stay inside the bench of
        # the seat (floor::layout::gauge). The crates stand at the right of
        # the numbers when the bench has room for one crate there; else the
        # gauge is in front of them.
        set gs [floor::layout::gauge $bx $bw $u]
        set cx0 [expr {$tb0 + 3}]
        if {[floor::model::tokens $f $who] ne "" && $tb1 - 3 - ([dict get $gs lx1] + 3) >= $FCW} { set cx0 [expr {max($cx0, [dict get $gs lx1] + 3)}] }
        # The gauge first: when it stands in front of the crates, the crates
        # keep to the tiers below its line of numbers.
        fgauge $c $f $who [dict get $gs x] $my1 $u [dict get $gs lines]
        set tiers 2
        if {[info exists ::fgaugebox($who)]} {
            lassign $::fgaugebox($who) gx0 gx1 gy0 gy1
            if {$cx0 < $gx1 && $top - 2 * ($FCH + 3) < $gy1} { set tiers 1 }
        }
        fstack $c [fget $ids bench-$who] $cx0 [expr {$tb1 - 3}] $top $tiers
        fbenchtag $c $who [fget $ids bench-$who] [expr {$tb0 + 2 * $u}] [expr {$tb1 - 2 * $u}] [expr {$top + 2}] [expr {min($fy, $by) - 2}]
        set ::fdesk($who) [list [expr {$tb1 - 8 * $u}] $top]
        set ::fbenchx($who) [list $tb0 $tb1 $top]
        incr k
    }
}
proc fst_gate {c phase x0 w r f ids} {
    # The gates: one test press for each gate of floor::model::gates, side
    # by side, each with its signal light, its crates, and (when the data
    # names gates) a plate with its name, the progress of its run, and a
    # failed check. The coordinator stands at the lever of one press: the
    # first amber gate with crates, else the first gate with crates.
    set G $::fgates
    set n [llength $G]
    set per [lrepeat $n {}]
    foreach i [fget $ids gate] {
        set k [floor::model::gateIndex $G $::fcrate($i)]
        lset per $k [concat [lindex $per $k] $i]
    }
    set main -1
    for {set k 0} {$k < $n} {incr k} { if {[llength [lindex $per $k]] && [dict get [lindex $G $k] lamp] eq "amber"} { set main $k; break } }
    if {$main < 0} { for {set k 0} {$k < $n} {incr k} { if {[llength [lindex $per $k]]} { set main $k; break } } }
    if {$main < 0} { set main 0 }
    set ::fgatemain $main
    set ::fgateids $per
    set gw [expr {$w / double($n)}]
    # With more than one gate, the token gauge of the coordinator hangs high
    # on the wall at the right end of the gate, at the right of its bubble.
    if {$phase eq "back" && $n > 1} {
        set r0 [expr {max(9.0, min(16.0, 4.6 * [dict get $r u]))}]
        fgauge $c $f L [expr {$x0 + $w - 44 - $r0 - 5}] [expr {[dict get $r sill] + 40 + $r0}] [dict get $r u]
    }
    for {set k 0} {$k < $n} {incr k} {
        fpressat $c $phase [expr {$x0 + $k * $gw}] $gw $r $f [lindex $G $k] [lindex $per $k] $k [expr {$k == $main}] $n
    }
}
# One test press in the space x0 .. x0 + w: the frame, bolts, cylinder,
# ram, gauge, and signal light, with its crates under the ram and a short
# queue on the belt at its left. The main press has the lever and the
# coordinator, and its ram moves (fpress); another press keeps its ram at
# rest. With more than one gate the press is smaller, so each one fits.
proc fpressat {c phase x0 w r f g list k main n} {
    global FI P
    dict with r {}
    set m [expr {0.37 * $u}]
    if {$n > 1} { set m [expr {max(0.3, min($m, ($w - ($main ? 18 * $u : 10)) / 100.0))}] }
    set tag [expr {$main ? "pressbody" : "pressbody$k"}]
    set px [expr {$x0 + 46 * $m + 8}]
    set lx [expr {min($x0 + $w - 12 * $u, $px + 44 * $m + 17 * $u)}]
    if {$main} { set px [expr {min($px, $lx - 14 * $u - 44 * $m)}] } else { set px [expr {$x0 + $w / 2.0}] }
    set top [expr {$fy - 146 * $m}]
    if {$phase eq "back"} {
        set sx0 [expr {$px - 44 * $m}]
        set sx1 [expr {$px + 44 * $m}]
        set y0 [expr {$fy + 12}]
        set y1 [expr {$fy + 18}]
        fr $c $sx0 $y0 $sx1 $y1 $FI(sil)
        for {set x $sx0} {$x < $sx1 - 6} {set x [expr {$x + 12}]} {
            $c create polygon $x $y1 [expr {$x + 6}] $y1 [expr {$x + 12}] $y0 [expr {$x + 6}] $y0 -width 0 -fill [fmix $FI(gold) $P(ground) 0.25]
        }
        set m0 [fmark $c]
        fsignal $c $px [expr {$top - 8 * $m}] $u [dict get $g lamp] [expr {$k ? "gate$k" : "gate"}] [fmix $P(wall) [fsky 16] 0.3]
        fshadow $c [expr {$px - 40 * $m}] [expr {$px + 40 * $m}] $fy
        fbox $c [expr {$px - 40 * $m}] [expr {$fy - 7 * $m}] [expr {$px + 40 * $m}] $fy $P(mach) [fmix $P(mach) $P(edge) 0.5] $P(mach2)
        foreach sx {-1 1} {
            set a [expr {$px + $sx * 30 * $m - 5 * $m}]
            fbox $c $a [expr {$top + 14 * $m}] [expr {$a + 10 * $m}] [expr {$fy - 7 * $m}] $P(mach) [fmix $P(mach) $P(edge) 0.55] $P(mach2) $tag
            for {set by2 [expr {$top + 24 * $m}]} {$by2 < $fy - 14 * $m} {set by2 [expr {$by2 + 22 * $m}]} {
                fr $c [expr {$a + 4 * $m}] $by2 [expr {$a + 6 * $m}] [expr {$by2 + 2 * $m}] [fmix $P(mach) $FI(steelhi) 0.5]
            }
        }
        fbox $c [expr {$px - 44 * $m}] $top [expr {$px + 44 * $m}] [expr {$top + 16 * $m}] $P(mach) [fmix $P(mach) $P(edge) 0.6] $P(mach2) $tag 3
        foreach bxk {-36 -18 18 36} { fr $c [expr {$px + $bxk * $m - 1}] [expr {$top + 6 * $m}] [expr {$px + $bxk * $m + 2}] [expr {$top + 9 * $m}] [fmix $P(mach) $FI(steelhi) 0.5] }
        fbox $c [expr {$px - 13 * $m}] [expr {$top + 16 * $m}] [expr {$px + 13 * $m}] [expr {$top + 36 * $m}] $P(mach2) [fmix $P(mach2) $P(edge) 0.5] $P(shade)
        fr $c [expr {$px - 13 * $m}] [expr {$top + 24 * $m}] [expr {$px + 13 * $m}] [expr {$top + 26 * $m}] [fmix $P(mach2) $FI(gold) 0.35]
        set gx [expr {$px - 30 * $m}]
        set gy [expr {$top + 8 * $m}]
        set gr [expr {max(5, 6.5 * $m)}]
        $c create oval [expr {$gx - $gr - 2}] [expr {$gy - $gr - 2}] [expr {$gx + $gr + 2}] [expr {$gy + $gr + 2}] -width 0 -fill $P(mach2)
        $c create oval [expr {$gx - $gr}] [expr {$gy - $gr}] [expr {$gx + $gr}] [expr {$gy + $gr}] -width 0 -fill $FI(paper)
        $c create line $gx $gy [expr {$gx + $gr * 0.7}] [expr {$gy - $gr * 0.4}] -fill $FI(red) -width 2 -tags [expr {$main ? "gauge" : "gauge$k"}]
        if {$main} {
            set ::fpress [dict create px $px top $top u $m fy $fy gx $gx gy $gy gr $gr by $by]
            # The lever, from the right post to the hand of the coordinator.
            set pvx [expr {$px + 35 * $m}]
            set pvy [expr {$fy - 26 * $u}]
            set len [expr {max(8 * $u, ($lx - 11 * $u) - $pvx)}]
            $c create line $pvx $pvy $pvx $pvy -fill $FI(steel) -width [expr {max(3, round(1.2 * $u))}] -tags lever
            $c create oval 0 0 1 1 -width 0 -fill $FI(red) -tags leverknob
            $c create oval [expr {$pvx - 3}] [expr {$pvy - 3}] [expr {$pvx + 3}] [expr {$pvy + 3}] -width 0 -fill $FI(steelhi)
            dict set ::fpress pvx $pvx
            dict set ::fpress pvy $pvy
            dict set ::fpress len $len
        }
        ftagfrom $c $m0 $tag
        # The plate of the main press stays left of the head of the coordinator.
        fgateplate $c $px [expr {$top - 8 * $m - (3 + 1.2 * $u) - 6}] $x0 [expr {$main ? max(70, $lx - 6 * $u - $x0) : $w}] $g $f
        if {$main && $n == 1} {
            # The token gauge of the coordinator, on the wall at the right of
            # its head.
            fgauge $c $f L [expr {$lx + 9 * $u + 22}] [expr {$fy - 50 * $u}] $u
        }
        if {$main} {
            if {[fstatus L] eq "work"} { fworker $c L $lx $fy $u -1 }
            fhelpers $c L $lx $fy $u
            set ::fdesk(L) [list [expr {$px + 30 * $m}] [expr {$fy - 7 * $m}]]
        }
    } else {
        # Three crates under the press, then a short queue on the belt to its left.
        # Only the crates that fit under the head of the press stand there,
        # so the head and the signal light never cover a crate.
        set cn [llength $list]
        set tiers [expr {max(1, min(3, int(($by - ($top + 40 * $m)) / ($::FCH + 3))))}]
        set stop [fstack $c [lrange $list 0 [expr {$tiers - 1}]] [expr {$px - $::FCW / 2.0}] [expr {$px + $::FCW / 2.0}] $by $tiers]
        if {$cn > $tiers} {
            set qx1 [expr {$px - $::FCW / 2.0 - 46 * $m}]
            set qx0 [expr {max($x0 - 30, $qx1 - 2 * ($::FCW + 3))}]
            fstack $c [lrange $list $tiers end] $qx0 $qx1 $by 1
        }
        set hit [expr {$cn ? $stop - 1 : $by - 2}]
        set rest [expr {$fy - 104 * $m}]
        if {$main} {
            dict set ::fpress hit $hit
            dict set ::fpress rest $rest
            dict set ::fpress busy [expr {$cn > 0 && [fstatus L] eq "work"}]
            $c create rectangle 0 0 1 1 -width 0 -fill $FI(steelhi) -tags ram
            $c create rectangle 0 0 1 1 -width 0 -fill $P(mach) -tags ramhead
            $c create rectangle 0 0 1 1 -width 0 -fill [fmix $P(mach) $P(edge) 0.6] -tags ramhi
            fpress
        } else {
            # The ram of another press waits at rest.
            set hy [expr {min($hit - 8 * $m, $rest)}]
            fr $c [expr {$px - 4 * $m}] [expr {$top + 36 * $m}] [expr {$px + 4 * $m}] $hy $FI(steelhi) $tag
            fr $c [expr {$px - 24 * $m}] $hy [expr {$px + 24 * $m}] [expr {$hy + 8 * $m}] $P(mach) $tag
            fr $c [expr {$px - 24 * $m}] $hy [expr {$px + 24 * $m}] [expr {$hy + 2}] [fmix $P(mach) $P(edge) 0.6] $tag
        }
    }
}
# The plate of a gate over its signal light: its name, the progress of
# its run, a bar of the checks that are done, and the name of a failed
# check in red. The one gate of old data (no name, no numbers) has none.
proc fgateplate {c x bottom sx0 w g f} {
    global FI P
    set run [floor::model::runText $g [fget $f now 0]]
    set label [dict get $g label]
    set failed [dict get $g failed]
    if {$label eq "" && $run eq "" && $failed eq ""} return
    set chars [expr {max(6, int(($w - 12) / 7.2))}]
    set lines {}
    set cols {}
    # The name wraps to a second line. The run keeps one line: with no room
    # for its time, it shows the checks only (the card has the time), so the
    # plate stays low and the bubble of the coordinator keeps its room.
    if {$label ne ""} { foreach l [floor::model::wrap $label $chars 2] { lappend lines $l; lappend cols $FI(text) } }
    if {$run ne ""} {
        if {[string length $run] > $chars && [regexp {^\d+/\d+} $run checks]} { set run $checks }
        lappend lines [fshort $run $chars]
        lappend cols $FI(text)
    }
    # A failed check keeps one line; the card of the press has its full name.
    if {$failed ne ""} { lappend lines [fshort "failed: $failed" $chars]; lappend cols $FI(redhi) }
    set lh 15
    set done [dict get $g done]
    set total [dict get $g total]
    set bar [expr {[string is integer -strict $total] && $total > 0 && [string is integer -strict $done]}]
    set h [expr {[llength $lines] * $lh + ($bar ? 6 : 0) + 6}]
    set most 0
    foreach t $lines { set most [expr {max($most, [string length $t])}] }
    set pw [expr {min($w - 6, max(60, 7.2 * $most + 12))}]
    # The plate stays inside the space of its gate, and moves right of a
    # token gauge that it would cover.
    set x0 [expr {max($sx0 + 3, min($x - $pw / 2.0, $sx0 + $w - 3 - $pw))}]
    foreach {who box} [array get ::fgaugebox] {
        lassign $box gx0 gx1 gy0 gy1
        if {$x0 < $gx1 && $x0 + $pw > $gx0 && $bottom - $h < $gy1 && $bottom > $gy0} { set x0 [expr {max($x0, $gx1 + 4)}] }
    }
    set x [expr {$x0 + $pw / 2.0}]
    set y0 [expr {$bottom - $h}]
    set ::fplatetop [expr {$::fplatetop eq "" ? $y0 : min($::fplatetop, $y0)}]
    fbox $c $x0 $y0 [expr {$x0 + $pw}] $bottom [fmix $P(mach2) $FI(sil) 0.4] [fmix $P(mach2) $P(edge) 0.4] $P(shade) {} 1
    set y [expr {$y0 + 3}]
    foreach line $lines col $cols {
        $c create text $x $y -anchor n -text $line -font FS -fill $col
        set y [expr {$y + $lh}]
    }
    if {$bar} {
        set bx0 [expr {$x0 + 5}]
        set bx1 [expr {$x0 + $pw - 5}]
        fr $c $bx0 [expr {$bottom - 6}] $bx1 [expr {$bottom - 3}] [fmix $FI(sil) $P(mach2) 0.3]
        set col [expr {$failed ne "" || [dict get $g lamp] eq "red" ? $FI(redhi) : ($done >= $total ? $FI(green) : $FI(gold))}]
        fr $c $bx0 [expr {$bottom - 6}] [expr {$bx0 + ($bx1 - $bx0) * min(1.0, $done / double($total))}] [expr {$bottom - 3}] $col
    }
}
# The press at this frame: the lever and the ram, with a stamp and sparks.
proc fpress {} {
    # The press at this frame: the lever and the ram, with a stamp and sparks.
    if {![info exists ::fpress] || ![dict exists $::fpress hit]} return
    set c $::FC
    dict with ::fpress {}
    set k [expr {$::fphase % 32}]
    set pull 0.0
    set down 0.0
    if {$busy} {
        if {$k < 6} { set pull [fease [expr {$k / 6.0}]] } elseif {$k < 16} { set pull 1.0 } elseif {$k < 24} { set pull [expr {1 - [fease [expr {($k - 16) / 8.0}]]}] }
        if {$k >= 4 && $k < 10} { set down [fease [expr {($k - 4) / 6.0}]] } elseif {$k >= 10 && $k < 14} { set down 1.0 } elseif {$k >= 14 && $k < 25} { set down [expr {1 - [fease [expr {($k - 14) / 11.0}]]}] }
        if {$k == 10 && $::fticking} {
            fburst [expr {$px - 20 * $u}] $hit 6 $::FI(gold) 0.6
            fburst [expr {$px + 20 * $u}] $hit 6 $::FI(flame) 0.6
            if {$::fstampwant} { set ::fstampwant 0; fsfx stamp who L x [fpan $px] }
        }
    }
    set hy [expr {min($hit - 8 * $u, $rest + ($hit - 8 * $u - $rest) * $down)}]
    $c coords ram [expr {round($px - 4 * $u)}] [expr {round($top + 36 * $u)}] [expr {round($px + 4 * $u)}] [expr {round($hy)}]
    $c coords ramhead [expr {round($px - 24 * $u)}] [expr {round($hy)}] [expr {round($px + 24 * $u)}] [expr {round($hy + 8 * $u)}]
    $c coords ramhi [expr {round($px - 24 * $u)}] [expr {round($hy)}] [expr {round($px + 24 * $u)}] [expr {round($hy + 2)}]
    set a [expr {-1.1 + 1.4 * $pull}]
    set ex [expr {$pvx + $len * cos($a)}]
    set ey [expr {$pvy + $len * sin($a)}]
    $c coords lever $pvx $pvy $ex $ey
    set kr [expr {max(4, 3 * $u)}]
    $c coords leverknob [expr {$ex - $kr}] [expr {$ey - $kr}] [expr {$ex + $kr}] [expr {$ey + $kr}]
    set ga [expr {-0.6 + 1.6 * $down}]
    $c coords gauge $gx $gy [expr {$gx + 0.75 * $gr * cos($ga)}] [expr {$gy + 0.75 * $gr * sin($ga)}]
    if {[info exists ::fwk(L)]} {
        if {$busy && [dict get $::fwk(L) mode] in {idle work lever}} {
            dict set ::fwk(L) mode lever
            dict set ::fwk(L) hx $ex
            dict set ::fwk(L) hy $ey
        } elseif {[dict get $::fwk(L) mode] eq "lever"} {
            dict set ::fwk(L) mode work
        }
    }
}
proc fst_ci {c phase x0 w r f ids} {
    # The CI line: a tunnel over the belt with flaps at its entry and exit,
    # a row of status lights in the color of the lamp, a scan beam, and a
    # clock on the wall. The crates ride through it.
    global FI P
    dict with r {}
    set m [expr {0.42 * $u}]
    # The workers of the QA pass stand at the right end, beside the release crate.
    set qa {}
    foreach who {W M L} { if {[fstatus $who] eq "qa"} { lappend qa $who } }
    set qw [expr {[llength $qa] ? (21 + 15 * ([llength $qa] - 1)) * $u : 0}]
    set cw [expr {$w - $qw}]
    set mid [expr {$x0 + $cw / 2.0}]
    set tw [expr {max(30 * $m, min(52 * $m, $cw / 2.0 - $::FCW - 10))}]
    set ht [expr {$fy - 120 * $m}]
    set lamp [fget [fget $f lamps] ci]
    switch -- $lamp { green { set lc $FI(green) } amber { set lc $FI(flame) } red { set lc $FI(redhi) } default { set lc $FI(lampoff) } }
    if {$phase eq "back"} {
        set m0 [fmark $c]
        fsignal $c [expr {$mid + $tw - 10 * $m}] [expr {$ht - 8 * $m}] $u $lamp ci [fmix $P(wall) [fsky 16] 0.3]
        # A clock on the wall, and a shelf of boxes at the left.
        set cr [expr {max(10, 4.5 * $u)}]
        set cx [expr {$x0 + $w - 16 - $cr}]
        set cy [expr {$sill + 34 + $cr}]
        $c create oval [expr {$cx - $cr - 2}] [expr {$cy - $cr - 2}] [expr {$cx + $cr + 2}] [expr {$cy + $cr + 2}] -width 0 -fill $P(mach2)
        $c create oval [expr {$cx - $cr}] [expr {$cy - $cr}] [expr {$cx + $cr}] [expr {$cy + $cr}] -width 0 -fill [expr {$P(lit) ? $FI(paper) : [fmix $FI(paper) $P(wall) 0.1]}]
        for {set k 0} {$k < 12} {incr k} {
            set a [expr {$k * 0.5236}]
            set rr [expr {$k % 3 ? 0.8 : 1.4}]
            set tx [expr {$cx + ($cr - 3) * sin($a)}]
            set ty [expr {$cy - ($cr - 3) * cos($a)}]
            fr $c [expr {$tx - $rr}] [expr {$ty - $rr}] [expr {$tx + $rr}] [expr {$ty + $rr}] $FI(paperink)
        }
        set hh 0; set mm 0
        if {[regexp {^([0-9]+):([0-9]+) *([ap]m)} [fget $f now_et] -> hh mm ap]} {
            set hh [expr {[scan $hh %d] % 12}]
            set mm [scan $mm %d]
        }
        set am [expr {$mm * 0.10472}]
        set ah [expr {($hh + $mm / 60.0) * 0.5236}]
        $c create line $cx $cy [expr {$cx + ($cr - 4) * sin($am)}] [expr {$cy - ($cr - 4) * cos($am)}] -fill $FI(paperink) -width 1
        $c create line $cx $cy [expr {$cx + ($cr - 7) * sin($ah)}] [expr {$cy - ($cr - 7) * cos($ah)}] -fill $FI(paperink) -width 2
        fr $c [expr {$cx - 1}] [expr {$cy - 1}] [expr {$cx + 1}] [expr {$cy + 1}] $FI(red)
        set ::fclockat [list $cx $cy $cr]
        # The tunnel: a housing with an opening.
        fshadow $c [expr {$mid - $tw}] [expr {$mid + $tw}] $fy
        fbox $c [expr {$mid - $tw}] $ht [expr {$mid + $tw}] $fy $P(mach) [fmix $P(mach) $P(edge) 0.55] $P(mach2) tunnel 3
        set oy [expr {$ht + 24 * $m}]
        fr $c [expr {$mid - $tw + 10 * $m}] $oy [expr {$mid + $tw - 10 * $m}] $by [fmix $P(mach2) $P(shade) 0.3] tunnel
        fr $c [expr {$mid - $tw + 10 * $m}] $oy [expr {$mid + $tw - 10 * $m}] [expr {$oy + 3}] $P(shade) tunnel
        # The status lights on the front, in the color of the lamp.
        set nl 6
        for {set k 0} {$k < $nl} {incr k} {
            set lx [expr {$mid - $tw + 14 * $m + $k * (2 * $tw - 28 * $m) / ($nl - 1)}]
            $c create oval [expr {$lx - 3}] [expr {$ht + 9 * $m - 3}] [expr {$lx + 3}] [expr {$ht + 9 * $m + 3}] -width 0 -fill $FI(lampoff) -tags [list tunnel cil$k]
        }
        set ::fcilights [list $nl $lc]
        set ::fciscan [dict create mid $mid y0 [expr {$oy + 3}] y1 $by r [expr {max(2, $tw - 16 * $m)}] col $lc]
        ftagfrom $c $m0 tunnel
        set k 0
        set n [llength $qa]
        set W [winfo width $c]
        if {$W < 200} { set W 780 }
        foreach who $qa {
            set qx [expr {$x0 + $cw + 8 * $u + $k * 15 * $u}]
            fworker $c $who $qx $fy $u 1
            $c itemconfigure wk$who-prop2 -fill $FI(paper)
            $c itemconfigure wk$who-prop1 -fill $FI(sil)
            # The bubble of the worker: a share of the free room of the row,
            # from the end of the gate (or its start when the gate is free).
            set fs [expr {$x0 + 8}]
            if {[dict exists $edges gate]} {
                lassign [dict get $edges gate] gx gw
                set fs [expr {[fstatus L] eq "qa" ? $gx + 8 : $gx + $gw + 8}]
            }
            set b0 [expr {$fs + $k * ($W - 8 - $fs) / double($n)}]
            set b1 [expr {$fs + ($k + 1) * ($W - 8 - $fs) / double($n) - 10}]
            set ::fqa($who) [list $b0 [expr {min($b1, $b0 + 230)}] $r]
            incr k
        }
    } else {
        # The flaps of the entry and the exit (the crates ride in front of them), then the scan beam.
        set oy [expr {$ht + 24 * $m}]
        foreach sx [list [expr {$mid - $tw + 10 * $m}] [expr {$mid + $tw - 18 * $m}]] {
            for {set j 0} {$j < 4} {incr j} {
                set fx [expr {$sx + $j * 2 * $m}]
                fr $c $fx $oy [expr {$fx + 1.5 * $m}] [expr {$oy + 0.35 * ($by - $oy)}] [fmix $FI(steel) $P(mach) 0.35] tunnel
            }
        }
        # The crates ride the belt in a queue. the world step moves them.
        set list [fget $ids ci]
        set ::fcix0 [expr {$x0 + 6}]
        set qn 0
        foreach who {W M L} { if {[fstatus $who] eq "qa"} { incr qn } }
        set ::fcispan [expr {max($::FCW + 4, $w - ($qn ? (21 + 15 * ($qn - 1)) * $u : 0) - $::FCW - 12)}]
        set n [llength $list]
        set slots [expr {max(1, min($n, int(($::fcispan + 4) / ($::FCW + 10))))}]
        set k 0
        foreach i $list {
            set base [expr {($k % $slots) * $::fcispan / double($slots)}]
            set x [expr {$::fcix0 + fmod($base + $::fphase * 0.6, $::fcispan)}]
            fcrate $c $x [expr {$by - $::FCH - ($k / $slots) * ($::FCH + 3)}] $i
            lappend ::fci $i $base
            set ::fcix($i) $x
            incr k
        }
        $c create polygon 0 0 1 1 2 2 -width 0 -fill [fmix $lc [fmix $P(mach2) $P(shade) 0.3] 0.93] -tags [list scanfan tunnel]
        $c create rectangle 0 0 1 1 -width 0 -fill [fmix $lc [fmix $P(mach2) $P(shade) 0.5] 0.45] -tags [list scanglow tunnel]
        $c create rectangle 0 0 1 1 -width 0 -fill [fmix $lc $FI(paper) 0.35] -tags [list scan tunnel]
        if {![llength $list]} {
            $c create text $mid [expr {$ht - 16 * $m}] -anchor s -text "the belt is empty" -font FS -fill $FI(text)
        }
        fscan
    }
}
proc fscan {} {
    # The scan beam sweeps over the opening, and the status lights run.
    if {![info exists ::fciscan]} return
    dict with ::fciscan {}
    set x [expr {round($mid + $r * sin($::fphase * 0.12))}]
    $::FC coords scan $x [expr {round($y0)}] [expr {$x + 2}] [expr {round($y1)}]
    $::FC coords scanglow [expr {$x - 3}] [expr {round($y0)}] [expr {$x + 5}] [expr {round($y1)}]
    $::FC coords scanfan [expr {$x - 2}] [expr {round($y0)}] [expr {$x + 4}] [expr {round($y0)}] [expr {$x + 14}] [expr {round($y1)}] [expr {$x - 12}] [expr {round($y1)}]
    lassign $::fcilights nl lc
    set on [expr {($::fphase / 3) % $nl}]
    for {set k 0} {$k < $nl} {incr k} { $::FC itemconfigure cil$k -fill [expr {$k == $on ? [fmix $lc $::FI(paper) 0.4] : [fmix $lc $::FI(lampoff) 0.6]}] }
}
interp alias {} frelstate {} floor::model::relstate

# The tag on the front of a bench, between its top and the belt: what
# is on the bench, as the number, the state ("waits" for the gate, "back"
# after a failure, "now" for the work of now), and the title of each crate, the crates that are
# not the work of now first (the bubble names that one). The lines that
# fit, the last one with "+N" for the rest. A line opens its crate.
proc fbenchtag {c who ids x0 x1 y0 y1} {
    global FI P
    if {![llength $ids] || $x1 - $x0 < 60} return
    set lh [font metrics FX -linespace]
    set fit [expr {int(($y1 - $y0 - 3) / $lh)}]
    if {$fit < 1} return
    set lines {}
    foreach e [floor::model::benchWords $::FLOOR $who] {
        foreach i $ids {
            set p $::fcrate($i)
            if {[dict get $e repo] eq [fget $p repo] && [dict get $e n] eq [fget $p n]} {
                # A crate over its estimate starts with a mark.
                set est [expr {[dict get $e now] ? [floor::model::workEst $::FLOOR $who] : [floor::model::prEst $p]}]
                set mk [expr {[dict size $est] && [dict get $est over] ? "▲ " : ""}]
                lappend lines [list $i "$mk[dict get $e n] [dict get {{in work} now {waits for the gate} waits {sent back} back} [dict get $e word]]: [plain [dict get $e t]]"]
            }
        }
    }
    if {![llength $lines]} return
    set chars [expr {max(8, int(($x1 - $x0 - 8) / double([font measure FX "n"])))}]
    # A narrow bench keeps the number and the title; the card has the state.
    if {$chars < 22} { set lines [lmap ln $lines { lassign $ln i text; list $i [regsub {^((?:▲ )?\S+) [^:]+: } $text {\1 }] }] }
    set n [llength $lines]
    set more [expr {$n > $fit ? $n - $fit + 1 : 0}]
    set lines [lrange $lines 0 [expr {min($n, $fit) - 1}]]
    set h [expr {[llength $lines] * $lh + 3}]
    set ink $FI(paperink)
    set paper [fmix $FI(paper) $P(mach) 0.08]
    fr $c [expr {$x0 + 2}] [expr {$y0 + 2}] [expr {$x1 + 2}] [expr {$y0 + $h + 2}] [fmix $P(shade) $P(mach) 0.4] [list benchtag$who]
    fr $c $x0 $y0 $x1 [expr {$y0 + $h}] $paper [list benchtag$who]
    set y [expr {$y0 + 1}]
    set k 0
    foreach ln $lines {
        incr k
        lassign $ln i text
        set tail [expr {$more && $k == [llength $lines] ? "  +[expr {$more - 1}]" : ""}]
        if {$tail eq "  +0"} { set tail "" }
        $c create text [expr {$x0 + 4}] $y -anchor nw -text "[fshort $text [expr {$chars - [string length $tail]}]]$tail" -font FX -fill $ink -tags [list benchtag$who btl$i]
        fhoverbind $c btl$i crate $i
        $c bind btl$i <Button-1> [list floorpick $i]
        set y [expr {$y + $lh}]
    }
}

# ---- app/draw-tokens.tcl ----
# SPDX-License-Identifier: MIT
#
# The token gauge of a seat, in the manner of the fuel gauge of a car: a
# half dial from E (left, an empty context window) to F (right, a full
# one), with bands of green, amber (from 60 percent), and red (from 85
# percent), and a needle at the part of the window that the session uses
# now. Under the dial a line gives the percent and the output tokens of
# the day. The numbers come from floor::model::tokens; a seat with no
# numbers has no gauge. The dial is lines and small rectangles only, as
# large polygons and ovals cost much in the renderer.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# The gauge of seat who of the floor f, with the left edge of its plate at
# x0 and the bottom of the plate at y1. The line of numbers is below the
# plate; with lines 2 the percent and the tokens are on two lines, for a
# narrow space. Returns the right edge of the plate, or x0 when the seat has no
# gauge.
proc fgauge {c f who x0 y1 u {lines 1}} {
    global FI P
    set t [floor::model::tokens $f $who]
    if {$t eq ""} { return $x0 }
    set frac [dict get $t frac]
    set r [expr {max(9.0, min(16.0, 4.6 * $u))}]
    set w [expr {2 * $r + 10}]
    set cx [expr {$x0 + $w / 2.0}]
    set cy [expr {$y1 - 5}]
    set y0 [expr {$cy - $r - 5}]
    set tags [list gauge$who station$who]
    fbox $c $x0 $y0 [expr {$x0 + $w}] $y1 $P(mach2) [fmix $P(mach2) $P(edge) 0.45] $P(shade) $tags 1
    fr $c [expr {$x0 + 3}] [expr {$y0 + 3}] [expr {$x0 + $w - 3}] [expr {$y1 - 3}] [fmix $FI(sil) $P(mach2) 0.25] $tags
    # The three bands: a line of short steps along the arc.
    set bw [expr {max(2, round(0.7 * $u))}]
    foreach {f0 f1 col} [list 0.0 0.6 $FI(green) 0.6 0.85 $FI(flame) 0.85 1.0 $FI(redhi)] {
        set pts {}
        for {set f $f0} {$f < $f1 + 0.001} {set f [expr {$f + 0.05}]} {
            set a [expr {3.14159265 * (1 - min($f, $f1))}]
            lappend pts [expr {$cx + ($r - 1) * cos($a)}] [expr {$cy - ($r - 1) * sin($a)}]
        }
        $c create line {*}$pts -fill [fmix $col $FI(sil) 0.25] -width $bw -tags $tags
    }
    # The needle and its hub, in the color of the level.
    set lev [dict get $t level]
    set ncol [expr {$lev eq "red" ? $FI(redhi) : ($lev eq "amber" ? $FI(gold) : $FI(paper))}]
    set a [expr {3.14159265 * (1 - $frac)}]
    $c create line $cx $cy [expr {$cx + ($r - 3) * cos($a)}] [expr {$cy - ($r - 3) * sin($a)}] -fill $ncol -width 2 -tags $tags
    fr $c [expr {$cx - 2}] [expr {$cy - 2}] [expr {$cx + 2}] [expr {$cy + 1}] $FI(steelhi) $tags
    # The line under the plate: the percent, and the output of the day.
    set text "[expr {round($frac * 100)}]%"
    if {[dict get $t out] ne ""} { append text [expr {$lines == 2 ? "\n" : " · "}][floor::model::short [dict get $t out]] }
    # A dark plate behind the numbers keeps them clear of a crate under them.
    set bh [expr {$lines == 2 ? 30 : 16}]
    set bwh [expr {$lines == 2 ? 20 : 4.3 * [string length $text] + 4}]
    fr $c [expr {$cx - $bwh}] [expr {$y1 + 1}] [expr {$cx + $bwh}] [expr {$y1 + 2 + $bh}] [fmix $P(mach2) $FI(sil) 0.5] $tags
    $c create text $cx [expr {$y1 + 2}] -anchor n -justify center -text $text -font FS -fill [expr {$lev eq "green" ? $FI(dim) : $ncol}] -tags $tags
    # The box of the gauge and its line, so the plates of the gates keep clear of it.
    set half [expr {max($w / 2.0, $lines == 2 ? 20 : 48)}]
    set ::fgaugebox($who) [list [expr {$cx - $half}] [expr {$cx + $half}] $y0 [expr {$y1 + 18 * $lines}]]
    return [expr {$x0 + $w}]
}

# ---- app/draw-plane.tcl ----
# SPDX-License-Identifier: MIT
#
# The cargo plane of the release on the tarmac, the windsock, and the
# departure.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

proc fplane {c ox oy s state lit tags} {
    # The cargo plane of the release: a friendly twin-prop, side view, nose
    # to the right, with a high wing, a rear ramp toward the hangar, and its
    # lights. ox oy is the point under the wheels at the middle; s the scale.
    global FI P
    set P1 [list apply {{ox oy s pts} { set r {}; foreach {x y} $pts { lappend r [expr {$ox + $x * $s}] [expr {$oy + ($y - 6) * $s}] }; return $r }} $ox $oy $s]
    set body [fmix $FI(paper) $P(wall) [expr {0.12 + 0.28 * min(1.0, $P(dark))}]]
    set bodyhi [fmix $body $FI(paper) 0.5]
    set bodysh [fmix $body $P(shade) 0.3]
    set open [expr {$state in {idle building}}]
    set ink $FI(sil)
    # The gear and the wheels.
    foreach wx {-20 34} {
        $c create line {*}[{*}$P1 [list $wx -6 $wx 2]] -fill $FI(steel) -width [expr {max(1, round(1.5 * $s))}] -tags $tags
        $c create oval {*}[{*}$P1 [list [expr {$wx - 3.5}] -1 [expr {$wx + 3.5}] 6]] -width 0 -fill $ink -tags $tags
        $c create oval {*}[{*}$P1 [list [expr {$wx - 1.4}] 1.1 [expr {$wx + 1.4}] 3.9]] -width 0 -fill $FI(steel) -tags $tags
    }
    # The rear ramp: down to the apron when it loads, up when it flies.
    if {$open} {
        $c create polygon {*}[{*}$P1 {-42 -12 -36 -7 -50 6 -60 6}] -width 0 -fill $bodysh -tags $tags
        $c create polygon {*}[{*}$P1 {-41 -11 -38 -8 -51 5 -56 5}] -width 0 -fill [fmix $bodysh $P(shade) 0.4] -tags $tags
    }
    # The body, the fin, and the tailplane.
    $c create polygon {*}[{*}$P1 {-51 -28 -48 -46 -42 -46 -34 -22}] -width 0 -fill $body -tags $tags
    $c create polygon {*}[{*}$P1 {-50 -27 -48 -44 -46 -44 -46 -28}] -width 0 -fill $bodyhi -tags $tags
    $c create polygon {*}[{*}$P1 {-40 -6 40 -6 47 -9 50 -14 48 -19 42 -22 -30 -22 -44 -27 -52 -28 -52 -24 -43 -12}] -width 0 -fill $body -tags $tags
    $c create polygon {*}[{*}$P1 {-30 -22 42 -22 46 -20 -32 -20}] -width 0 -fill $bodyhi -tags $tags
    $c create polygon {*}[{*}$P1 {-40 -6 40 -6 44 -8 -41 -8}] -width 0 -fill $bodysh -tags $tags
    $c create polygon {*}[{*}$P1 {-57 -28 -40 -28 -40 -25 -55 -25}] -width 0 -fill $bodysh -tags $tags
    # A stripe in the color of the floor, the cockpit, and the windows.
    $c create polygon {*}[{*}$P1 {-40 -12 46 -12 47 -10 -40 -10}] -width 0 -fill $FI(warm) -tags $tags
    set glass [expr {$lit ? $FI(window) : [fmix [fsky 6] $FI(paper) 0.3]}]
    $c create polygon {*}[{*}$P1 {39 -19 45 -19 48 -15 39 -15}] -width 0 -fill $glass -tags $tags
    for {set wx -24} {$wx <= 30} {incr wx 8} {
        $c create rectangle {*}[{*}$P1 [list $wx -18 [expr {$wx + 3}] -15]] -width 0 -fill [expr {$lit ? [fmix $FI(window) $body 0.3] : [fmix $glass $body 0.3]}] -tags $tags
    }
    if {!$open} { $c create line {*}[{*}$P1 {-44 -22 -38 -8}] -fill $bodysh -width 1 -tags $tags }
    # The high wing, its strut, the engine, and the prop.
    $c create polygon {*}[{*}$P1 {-10 -25 24 -25 25 -22 -10 -22}] -width 0 -fill $bodysh -tags $tags
    $c create polygon {*}[{*}$P1 {-10 -25 24 -25 24 -24 -10 -24}] -width 0 -fill $bodyhi -tags $tags
    $c create line {*}[{*}$P1 {6 -22 11 -8}] -fill $bodysh -width [expr {max(1, round($s))}] -tags $tags
    $c create polygon {*}[{*}$P1 {6 -22 23 -22 26 -19 23 -16 6 -16}] -width 0 -fill [fmix $body $FI(steel) 0.4] -tags $tags
    $c create oval {*}[{*}$P1 {25.5 -28 27 -10}] -width 0 -fill [fmix $FI(steel) $P(wall) 0.5] -tags [concat $tags planeprop]
    $c create line {*}[{*}$P1 {26.2 -28 26.2 -10}] -fill $ink -width [expr {max(1, round(1.2 * $s))}] -tags [concat $tags planeblade]
    # The lights: red on the near wing tip, white on the tail, the beacon on top.
    if {$lit} {
        foreach {lx ly col tg} [list 24 -24 $FI(redhi) planenav -51 -28 $FI(paper) planenav 10 -26 $FI(redhi) planebeacon 50 -13 $FI(paper) planenav] {
            $c create oval {*}[{*}$P1 [list [expr {$lx - 1.2}] [expr {$ly - 1.2}] [expr {$lx + 1.2}] [expr {$ly + 1.2}]]] -width 0 -fill $col -tags [concat $tags $tg]
        }
    }
    return [{*}$P1 {-60 -46 50 6}]
}
proc fwindsock {c x fy h vx mph} {
    # A windsock on a pole: it points where the wind blows, and hangs limp
    # when the air is calm.
    global FI P
    fr $c [expr {$x - 1}] [expr {$fy - $h}] [expr {$x + 1}] $fy [fmix $FI(steel) $P(wall) 0.3]
    set dir [expr {$vx >= 0 ? 1 : -1}]
    set k [expr {max(0.0, min(1.0, $mph / 15.0))}]
    set a [expr {(1 - $k) * 1.3}]
    set len [expr {0.55 * $h}]
    set y0 [expr {$fy - $h + 2}]
    set prev [list $x $y0 6]
    for {set i 1} {$i <= 4} {incr i} {
        set d [expr {$len * $i / 4.0}]
        set px [expr {$x + $dir * $d * cos($a)}]
        set py [expr {$y0 + $d * sin($a)}]
        set w [expr {6 - $i}]
        lassign $prev qx qy qw
        set col [expr {$i % 2 ? $FI(flame) : $FI(paper)}]
        $c create polygon $qx [expr {$qy - $qw / 2.0}] $px [expr {$py - $w / 2.0}] $px [expr {$py + $w / 2.0}] $qx [expr {$qy + $qw / 2.0}] -width 0 -fill [fmix $col $P(wall) [expr {0.15 + 0.3 * min(1.0, $P(dark) / 2)}]] -tags windsock
        set prev [list $px $py $w]
    }
}

proc fplanespin {} {
    # The props spin (a blade that turns, a disc that shimmers) and the
    # beacon blinks slowly.
    set c $::FC
    if {![info exists ::fplaneat]} return
    lassign $::fplaneat ox oy s
    set ph $::fphase
    set w [expr {[lindex {1.6 0.6 1.6 0.2} [expr {$ph % 4}]] * $s}]
    foreach id [$c find withtag planeblade] {
        lassign [$c coords $id] x0 y0 x1 y1
        set cx [expr {($x0 + $x1) / 2.0}]
        $c coords $id [expr {$cx - $w}] $y0 [expr {$cx + $w}] $y1
    }
    set on [expr {$ph % 12 < 2}]
    foreach id [$c find withtag planebeacon] { $c itemconfigure $id -fill [expr {$on ? $::FI(redhi) : [fmix $::FI(redsh) $::P(wall) 0.4]}] }
}
proc fherostart {} {
    # The release is out: the plane closes its ramp, spins up, taxis out to
    # the right, and climbs away into the sky band. Only while the floor shows.
    if {$::REDUCED} return
    set ::fhero [dict create t 0 dx 0]
    if {$::fair ne ""} { fairend }
    fsfx truck x [expr {[info exists ::fplaneat] ? [fpan [lindex $::fplaneat 0]] : 0.8}]
}
proc fherostep {{adv 1.0}} {
    # The departure at the time of this frame: adv is the count of frames
    # of thirty a second since the last call (a float).
    if {![info exists ::fhero]} return
    set c $::FC
    dict set ::fhero t [expr {[dict get $::fhero t] + $adv}]
    set t [dict get $::fhero t]
    if {![info exists ::fplaneat]} { unset ::fhero; return }
    lassign $::fplaneat ox oy s
    set ph $::fphase
    # The props: faster and faster.
    set w [expr {[lindex {1.6 0.4 1.6 0.1} [expr {int($t) % 4}]] * $s}]
    foreach id [$c find withtag planeblade] {
        lassign [$c coords $id] x0 y0 x1 y1
        set cx [expr {($x0 + $x1) / 2.0}]
        $c coords $id [expr {$cx - $w}] $y0 [expr {$cx + $w}] $y1
    }
    # The taxi: a slow start (anticipation), then faster to the right.
    if {$t >= 12} {
        set W [winfo width $c]
        set dist [expr {$W - $ox + 70 * $s}]
        set q [expr {min(1.0, ($t - 12) / 40.0)}]
        set target [expr {$dist * $q * $q}]
        $c move plane [expr {$target - [dict get $::fhero dx]}] [expr {$t > 40 ? -0.6 * $s * $adv : 0}]
        dict set ::fhero dx $target
    }
    if {$t >= 44 && ![dict exists $::fhero air]} { dict set ::fhero air 1; fairstart cargo hero 1 }
    if {$t >= 54} {
        $c delete plane
        catch {unset ::fplaneat}
        unset ::fhero
    }
}

# ---- app/draw-traffic.tcl ----
# SPDX-License-Identifier: MIT
#
# The air traffic of the windows: the items of a pass and their frames.
# The schedule and the paths are pure (app/traffic.tcl).
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the air traffic of the windows: now and then a plane takes off,
# lands, or crosses high over the far airport. A pass moves from the time
# of each frame (fmotion), so it is smooth at the rate of the display. Each kind has its own shape
# (polygons for the body, the wing, the tail, and one more part), its size
# on the screen, and its frames for one pass. Big planes are far and slow,
# small ones nearer and quicker.
array set ::FAIRS [floor::traffic::shapes]
proc fairitems {c x0 x1 top sill R} {
    # The items of the air traffic for one window band, made one time for
    # each drawing and moved with coords. The far runway sits on the hills.
    global P FI
    set yr [expr {$sill - 0.27 * $R}]
    set ::fairband [list $x0 $x1 $top $sill $R $yr]
    set rc [fmix $P(hill2) $P(shade) 0.35]
    $c create line [expr {$x0 + 0.08 * ($x1 - $x0)}] $yr [expr {$x0 + 0.92 * ($x1 - $x0)}] $yr -fill $rc -width 2 -tags airrw
    if {$P(lampk) > 0.3} {
        for {set x [expr {$x0 + 0.08 * ($x1 - $x0)}]} {$x < $x0 + 0.92 * ($x1 - $x0)} {set x [expr {$x + 26}]} {
            fr $c $x [expr {$yr - 1}] [expr {$x + 2}] [expr {$yr + 1}] [fmix $FI(gold) $rc [expr {1 - $P(lampk)}]] airrw
        }
    }
    $c create line -20 -20 -21 -21 -fill $FI(paper) -width 2 -tags [list airx airc]
    foreach part {extra wing body tail} { $c create polygon -20 -20 -21 -20 -20 -21 -width 0 -fill $P(pier) -tags [list airx air$part] }
    foreach l {airll airn airtl airbc} { $c create oval -20 -20 -21 -21 -width 0 -fill $FI(paper) -tags [list airx $l] }
    fairrender
}
proc fairstart {type kind dir} {
    # A pass of one plane: takeoff, landing, cruise, or the hero (the plane
    # of the release, climbing away from the tarmac).
    if {![info exists ::fairband]} return
    lassign $::fairband x0 x1 top sill R yr
    set sp $::FAIRS($type)
    set n [dict get $sp n]
    if {$kind eq "hero"} { set n 120 }
    set yc [expr {$top + (0.1 + 0.12 * [frand]) * $R}]
    set ::fair [dict create type $type kind $kind dir $dir t 0 n $n yc $yc]
    fairrender
    # About one pass in three has a quiet sound of its kind; big planes are far.
    if {$kind ne "hero" && [frand] < 0.34} {
        set snd [expr {$type eq "heli" ? "heli" : ([dict get $sp jet] ? "jet" : "prop")}]
        fsfx air type $snd kind $kind dir $dir dur [format %.1f [expr {$n / 10.0}]] size [dict get $sp size]
    }
}
proc fairend {} {
    set ::fair ""
    if {[winfo exists $::FC]} { foreach t {airc airextra airwing airbody airtail airll airn airtl airbc} { fairhide $t } }
}
proc fairhide {t} {
    set c $::FC
    foreach id [$c find withtag $t] {
        if {[$c type $id] eq "polygon"} { $c coords $id -20 -20 -21 -20 -20 -21 } else { $c coords $id -20 -20 -21 -21 }
    }
}
proc fairpos {p} {
    # The place, the pitch, the scale, and the heading of the plane at p of its pass.
    floor::traffic::pos $::fair $::fairband $p
}
proc fairrender {} {
    # The plane at its frame: shapes turned by the pitch, colors by the light
    # and the weather, the lights at night, and a contrail by day.
    if {![info exists ::fair] || $::fair eq "" || ![info exists ::fairband]} return
    global P FI
    set c $::FC
    lassign $::fairband x0 x1 top sill R yr
    dict with ::fair {}
    set p [expr {$t / double($n)}]
    lassign [fairpos $p] x y pitch sc h
    set sp $::FAIRS($type)
    set s [expr {[dict get $sp size] / 100.0 * $sc}]
    set a [expr {-$pitch * 0.0174533}]
    set ca [expr {cos($a)}]
    set sa [expr {sin($a)}]
    set T [list apply {{x y s h ca sa pts} {
        set r {}
        foreach {px py} $pts {
            set px [expr {$h * $px}]
            set rx [expr {$px * $ca - $py * $sa * $h}]
            set ry [expr {$px * $sa * $h + $py * $ca}]
            lappend r [expr {$x + $rx * $s}] [expr {$y + $ry * $s}]
        }
        return $r
    }} $x $y $s $h $ca $sa]
    # The colors: a silhouette of the palette by day, dark at dusk, almost
    # nothing but its lights at night; fog and low cloud swallow it as it climbs.
    set k [expr {int(max(0, min(19, 20 * ($y - $top) / max(1.0, $R))))}]
    set bg [fsky $k]
    set vis 1.0
    if {[dict get $::WX cloud] > 0.8 || [dict get $::WX kind] eq "fog"} { set vis [expr {max(0.0, min(1.0, 1 - ($yr - $y) / (0.16 * $R)))}] }
    if {$p > 0.94 && $kind eq "landing"} { set vis [expr {$vis * (1 - ($p - 0.94) / 0.06)}] }
    set lk $P(lampk)
    set body [fmix $bg [fmix $P(pier) $P(hill) [expr {0.35 * (1 - min(1.0, $P(dark)))}]] [expr {$vis * (0.92 - 0.65 * $lk)}]]
    set dark [fmix $body $P(shade) 0.25]
    foreach part {body wing tail extra} col [list $body $dark $body $dark] {
        $c coords air$part {*}[{*}$T [dict get $sp $part]]
        $c itemconfigure air$part -fill $col
    }
    # The lights: the near wing tip, the tail, the beacon, and a landing light low down.
    set lights [expr {$lk > 0.2 && $vis > 0.2}]
    if {$lights} {
        lassign [{*}$T [dict get $sp tip]] tx ty
        $c coords airn [expr {$tx - 1.3}] [expr {$ty - 1.3}] [expr {$tx + 1.3}] [expr {$ty + 1.3}]
        $c itemconfigure airn -fill [expr {$h > 0 ? $FI(redhi) : $FI(greenhi)}]
        lassign [{*}$T [lrange [dict get $sp tail] 2 3]] lx ly
        $c coords airtl [expr {$lx - 1}] [expr {$ly - 1}] [expr {$lx + 1}] [expr {$ly + 1}]
        $c itemconfigure airtl -fill $FI(paper)
        lassign [{*}$T [list 0 [lindex [dict get $sp body] 3]]] bx by
        if {$::fphase % 10 < 2} { $c coords airbc [expr {$bx - 1.3}] [expr {$by - 1.3}] [expr {$bx + 1.3}] [expr {$by + 1.3}]; $c itemconfigure airbc -fill $FI(redhi) } else { fairhide airbc }
        if {$y > $yr - 0.12 * $R} {
            lassign [{*}$T [dict get $sp nose]] nx ny
            $c coords airll [expr {$nx - 2.4}] [expr {$ny - 2.4}] [expr {$nx + 2.4}] [expr {$ny + 2.4}]
            $c itemconfigure airll -fill [fmix $FI(paper) $bg 0.15]
        } else { fairhide airll }
    } else {
        foreach l {airn airtl airbc airll} { fairhide $l }
    }
    # A thin contrail behind a high jet by day.
    if {$kind eq "cruise" && [dict get $sp jet] && $lk < 0.3 && [dict get $::WX cloud] < 0.6} {
        lassign [{*}$T {-50 -2}] ex ey
        set len [expr {min(0.3 * ($x1 - $x0), $p * ($x1 - $x0 + 120))}]
        $c coords airc $ex $ey [expr {$ex - $h * $len}] $ey
        $c itemconfigure airc -fill [fmix $bg $FI(paper) 0.55]
    } else { fairhide airc }
}
proc fairstep {} {
    # One world frame of the air traffic: the pass in play, or the next one
    # after a pause of 40 to 120 seconds (longer in rain or snow, or when the
    # floor is quiet; none in a storm, with reduced motion, or while the plane
    # of the release departs).
    if {$::REDUCED || ![info exists ::fairband]} return
    if {$::fair ne ""} return
    if {[info exists ::fhero]} return
    set kind [dict get $::WX kind]
    if {$kind eq "storm"} return
    if {![info exists ::fairnext]} { set ::fairnext [expr {$::fphase + 200 + int([frand] * 400)}] }
    if {$::fphase < $::fairnext} return
    set wind [fget [fget $::FLOOR weather] wind_dir]
    set pick [floor::traffic::choose [list [frand] [frand] [frand] [frand] [frand]] $::WX $wind $::fquiet]
    set ::fairnext [expr {$::fphase + [dict get $pick gap]}]
    fairstart [dict get $pick type] [dict get $pick kind] [dict get $pick dir]
}

# ---- app/draw-ship.tcl ----
# SPDX-License-Identifier: MIT
#
# Shipping by the hangar door, and the belts.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

proc fst_ship {c phase x0 w r f ids} {
    # Shipping: the release crate fills up by the hangar door. Outside on
    # the tarmac the cargo plane of the release waits; it leaves when the
    # release is out.
    global FI P
    dict with r {}
    if {$phase ne "back"} return
    set W [winfo width $c]
    if {$W < 200} { set W 780 }
    set bw [expr {min(max(40 * $u, 2 * $::FCW + 24), max(70, $w * 0.38))}]
    set bx [expr {$x0 + 12}]
    # The tall hangar door to the tarmac outside: the sky, the far ground,
    # the apron with its markings and edge lights, a windsock, and the plane.
    set dx0 [expr {$bx + $bw + 16}]
    set dx1 [expr {min($W, $x0 + $w + 10)}]
    set dw [expr {$dx1 - $dx0}]
    set ps [expr {max(0.5, min(($dw - 34) / 118.0, ($fy - $sill - 70) / 56.0))}]
    set dt [expr {max($sill + 40, $fy - 56 * $ps - 34)}]
    for {set k 0} {$k < 8} {incr k} {
        fr $c $dx0 [expr {$dt + $k * ($fy - $dt) / 8.0}] $dx1 [expr {$dt + ($k + 1) * ($fy - $dt) / 8.0 + 1}] [fsky [expr {11 + $k}]] tarmac
    }
    set hz [expr {$fy - 0.36 * ($fy - $dt)}]
    $c create polygon $dx0 $fy $dx0 $hz [expr {$dx0 + 40}] [expr {$hz - 8}] [expr {$dx0 + 90}] [expr {$hz - 2}] [expr {$dx0 + 160}] [expr {$hz - 10}] $dx1 [expr {$hz - 4}] $dx1 $fy -width 0 -fill $P(hill2) -tags tarmac
    set apron [fmix $P(hill2) $P(ground) 0.55]
    fr $c $dx0 [expr {$fy - 14}] $dx1 $fy $apron tarmac
    fr $c $dx0 [expr {$fy - 14}] $dx1 [expr {$fy - 13}] [fmix $apron $P(edge) 0.5] tarmac
    for {set x [expr {$dx0 + 6}]} {$x < $dx1 - 8} {set x [expr {$x + 22}]} { fr $c $x [expr {$fy - 6}] [expr {$x + 12}] [expr {$fy - 4}] [fmix $FI(gold) $apron 0.35] tarmac }
    set lk $P(lampk)
    for {set x [expr {$dx0 + 12}]} {$x < $dx1 - 4} {set x [expr {$x + 34}]} {
        set col [expr {$lk > 0.2 ? [fmix $FI(steel) #8fb4ff $lk] : [fmix $FI(steel) $apron 0.3]}]
        $c create oval [expr {$x - 1.5}] [expr {$fy - 16}] [expr {$x + 1.5}] [expr {$fy - 13}] -width 0 -fill $col -tags [list tarmac apronlight]
    }
    fwindsock $c [expr {min($W - 8, $dx1) - 16}] [expr {$fy - 12}] [expr {min(44, 0.45 * ($fy - $dt))}] [dict get $::WX vx] [dict get $::WX mph]
    # The plane of the release: parked with its ramp down while the release
    # builds, closed with spinning props while it publishes, gone when it is out.
    set st [frelstate $f]
    catch {unset ::fplaneat}
    set show [expr {$st ne "released" || [info exists ::fhero]}]
    if {$show && $dw > 80} {
        set lit [expr {$lk > 0.2 && !$::fquiet}]
        set ox [expr {$dx0 + 8 + 60 * $ps}]
        set ost [expr {[info exists ::fhero] ? "publishing" : $st}]
        fplane $c $ox [expr {$fy - 6}] $ps $ost $lit plane
        set ::fplaneat [list $ox [expr {$fy - 6}] $ps $ost]
    }
    # The door frame with the rolled door and stripes on the jamb.
    fr $c [expr {$dx0 - 8}] [expr {$dt - 8}] $dx1 $dt $P(pier)
    fr $c $dx0 $dt $dx1 [expr {$dt + 10}] $P(mach2)
    for {set y [expr {$dt + 3}]} {$y < $dt + 10} {set y [expr {$y + 3}]} { fr $c $dx0 $y $dx1 [expr {$y + 1}] [fmix $P(mach2) $P(edge) 0.35] }
    fr $c [expr {$dx0 - 8}] [expr {$dt - 8}] $dx0 $fy $P(pier)
    for {set y $dt} {$y < $fy - 6} {set y [expr {$y + 12}]} {
        fr $c [expr {$dx0 - 7}] $y [expr {$dx0 - 2}] [expr {$y + 6}] [fmix $FI(gold) $P(pier) 0.3]
    }
    # The sign on the wall by the door: the name of the place outside.
    set gl [$c create text [expr {($dx0 + $dx1) / 2.0}] [expr {$dt - 14}] -anchor s -text "THE TARMAC" -font FS -fill $FI(gold)]
    lassign [$c bbox $gl] a b cc d
    if {$cc > $W - 10} { $c move $gl [expr {$W - 10 - $cc}] 0 }
    if {$a < $dx0 - 8} { $c move $gl [expr {$dx0 - 8 - $a}] 0 }
    lassign [$c bbox $gl] a b cc d
    fpanelr $c [expr {$a - 8}] [expr {$b - 3}] [expr {$cc + 8}] [expr {$d + 3}] 2 $P(pier)
    $c create polygon {*}[fpanel [expr {$a - 6}] [expr {$b - 1}] [expr {$cc + 6}] [expr {$d + 1}] 2] -fill "" -outline [fmix $P(pier) $FI(gold) 0.45] -width 1
    $c raise $gl
    set ::fdoorsign [list [expr {$a - 8}] [expr {$b - 3}] [expr {$cc + 8}] [expr {$d + 3}]]
    # The release crate: a back of planks, two posts, the shipped crates, and a front rim.
    set ch [expr {max(26 * $u, 2.2 * $::FCH + 24)}]
    fshadow $c $bx [expr {$bx + $bw}] $fy
    set m0 [fmark $c]
    fr $c $bx [expr {$fy - $ch}] [expr {$bx + $bw}] $fy $FI(woodsh)
    for {set y [expr {$fy - $ch + 12}]} {$y < $fy} {set y [expr {$y + 12}]} { fr $c $bx $y [expr {$bx + $bw}] [expr {$y + 1}] [fmix $FI(woodsh) $FI(sil) 0.35] }
    foreach ppx [list [expr {$bx - 3}] [expr {$bx + $bw - 4}]] { fbox $c $ppx [expr {$fy - $ch - 6}] [expr {$ppx + 7}] $fy $FI(wood) $FI(woodhi) $FI(woodsh) {} 2 }
    ftagfrom $c $m0 shipbox
    set list [fget $ids shipped]
    set rim [expr {max(16, 5 * $u)}]
    fstack $c $list [expr {$bx + 6}] [expr {$bx + $bw - 6}] [expr {$fy - $rim}] 2
    set m0 [fmark $c]
    fbox $c [expr {$bx - 5}] [expr {$fy - $rim}] [expr {$bx + $bw + 5}] $fy $FI(wood) $FI(woodhi) $FI(woodsh) {} 2
    $c create text [expr {$bx + $bw / 2.0}] [expr {$fy - $rim / 2.0}] -anchor center -text [expr {$bw >= 96 ? "[dict get [floor::model::numbers $f] merged] SHIPPED" : [dict get [floor::model::numbers $f] merged]}] -font FS -fill $FI(paper)
    ftagfrom $c $m0 shipbox
    set ::fshipbox [list [expr {$bx + $bw / 2.0}] [expr {$fy - $ch / 2.0}]]
    if {[fget $f release] ne ""} {
        $c create text [expr {$bx + $bw / 2.0}] [expr {$fy + 8}] -anchor n -width [expr {$bw + 10}] -justify center -text [fshort [fget $f release] 40] -font FS -fill $FI(text)
    }
}
# ---- the belts. The marks on a belt move; the world step moves them.
proc fbelt {c x0 x1 by fy u} {
    global FI P
    fr $c $x0 [expr {$fy}] $x1 [expr {$fy + 4}] [fmix $P(ground) $P(shade) 0.6]
    for {set x [expr {$x0 + 20}]} {$x < $x1 - 10} {set x [expr {$x + 74}]} {
        fbox $c [expr {$x - 2 * $u}] [expr {$by + 8 * $u}] [expr {$x + 3 * $u}] $fy $P(mach2) [fmix $P(mach2) $P(edge) 0.4] $P(shade) {} 1
    }
    fr $c $x0 $by $x1 [expr {$by + 9 * $u}] $P(mach)
    fr $c $x0 $by $x1 [expr {$by + 3 * $u}] [fmix $P(mach) $FI(steel) 0.45]
    fr $c $x0 $by $x1 [expr {$by + 1}] [fmix $P(mach) $FI(steelhi) 0.55]
    fr $c $x0 [expr {$by + 7 * $u}] $x1 [expr {$by + 9 * $u}] $P(shade)
    set off [expr {$::fphase % $::fsp}]
    set col [fmix $P(mach) $FI(steelhi) 0.28]
    for {set x [expr {$x0 + 6 + $off}]} {$x < $x1 - 6 - $::fsp} {set x [expr {$x + $::fsp}]} {
        fr $c $x [expr {$by + 4.5 * $u}] [expr {$x + 5}] [expr {$by + 6 * $u}] $col roll
    }
    foreach ex [list $x0 $x1] {
        $c create oval [expr {$ex - 4.5 * $u}] $by [expr {$ex + 4.5 * $u}] [expr {$by + 9 * $u}] -width 0 -fill $P(mach2)
        $c create oval [expr {$ex - 2 * $u}] [expr {$by + 2.5 * $u}] [expr {$ex + 2 * $u}] [expr {$by + 6.5 * $u}] -width 0 -fill $FI(steel)
    }
}
proc fretbelt {c x0 x1 ry u} {
    global FI P
    set base [fmix $P(mach) $FI(redsh) 0.4]
    fr $c $x0 [expr {$ry + 7}] $x1 [expr {$ry + 10}] [fmix $P(ground) $P(shade) 0.6]
    fr $c $x0 $ry $x1 [expr {$ry + 7}] $base
    fr $c $x0 $ry $x1 [expr {$ry + 2}] [fmix $base $FI(redhi) 0.4]
    set off [expr {$::fsp - 1 - $::fphase % $::fsp}]
    set col [fmix $base $FI(redhi) 0.55]
    for {set x [expr {$x0 + 8 + $off}]} {$x < $x1 - 8 - $::fsp} {set x [expr {$x + $::fsp}]} {
        $c create line [expr {$x + 4}] [expr {$ry + 3}] $x [expr {$ry + 4.5}] [expr {$x + 4}] [expr {$ry + 6}] -fill $col -width 1 -tags rroll
    }
    $c create text [expr {$x0 + 4}] [expr {$ry + 12}] -anchor nw -text "◀ back to the bench" -font FS -fill [fmix $FI(redhi) $FI(text) 0.45]
}

# ---- app/draw-hud.tcl ----
# SPDX-License-Identifier: MIT
#
# The top bar of the floor: the time, the shift, and the sound panel.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the bar of the shift, at the top: a beam with the time.
proc fhud {c W f hud} {
    global FI P
    set beam [fmix $P(pier) $P(shade) 0.35]
    fr $c 0 0 $W $hud $beam shift
    fr $c 0 [expr {$hud - 2}] $W $hud [fmix $beam $P(edge) 0.5] shift
    set sh [fget $f shift]
    set we [fget $sh work_end_s 0]
    set qe [fget $sh qa_end_s 0]
    set now [fget $f now 0]
    set ok [expr {[string is integer -strict $we] && [string is integer -strict $qe] && $we > 0 && $qe > $we}]
    set x0 14
    set x1 [expr {$W - 170}]
    set what "SHIFT"
    if {$ok && [string is integer -strict $now] && $now > 0} {
        set phase [expr {$now < $we ? "work" : ($now < $qe ? "QA" : "the plane left")}]
        if {[frelstate $f] eq "released"} { set phase "the plane left" } elseif {[frelstate $f] eq "publishing"} { set phase "the plane is ready to go" }
        # A release that still builds after the end of QA: the plane waits.
        if {[fget $f release_state] in {idle building} && $phase eq "the plane left"} { set phase "the plane waits" }
        set what "now [string trim "[fget $f now_et] $::TZLABEL"]  ·  $phase"
    }
    if {[fget $f snapshot] ne ""} { set what "snapshot of [fget $f snapshot]" }
    $c create text $x0 7 -anchor nw -text $what -font FS -fill $FI(text) -tags shift
    if {!$ok} {
        fsoundbtn $c $W $hud
        return
    }
    set t0 [expr {$we - 12 * 3600}]
    set t1 [expr {$qe + 3600}]
    set k [expr {($x1 - $x0) / double($t1 - $t0)}]
    set by 29
    set xw [expr {$x0 + ($we - $t0) * $k}]
    set xq [expr {$x0 + ($qe - $t0) * $k}]
    if {$W >= 600} { $c create text $x1 7 -anchor ne -text "work to [fget $sh work_end_et]  ·  QA to [fget $sh qa_end_et]" -font FS -fill $FI(dim) -tags shift }
    fr $c $x0 $by $x1 [expr {$by + 8}] [fmix $beam $P(shade) 0.5] shift
    if {[string is integer -strict $now] && $now > 0} {
        set xn [expr {$x0 + (max($t0, min($t1, $now)) - $t0) * $k}]
        set col [expr {$now < $we ? $FI(gold) : ($now < $qe ? $FI(flame) : $FI(redhi))}]
        fr $c [expr {$x0 + 1}] [expr {$by + 1}] $xn [expr {$by + 7}] $col shift
        fr $c [expr {$x0 + 1}] [expr {$by + 1}] $xn [expr {$by + 2}] [fmix $col $FI(paper) 0.5] shift
        $c create polygon [expr {$xn - 4}] [expr {$by - 4}] [expr {$xn + 4}] [expr {$by - 4}] $xn $by -width 0 -fill $FI(text) -tags shift
    }
    $c create rectangle $x0 $by $x1 [expr {$by + 8}] -outline $FI(dim) -width 1 -tags shift
    foreach x [list $xw $xq] lab [list [fget $sh work_end_et] [fget $sh qa_end_et]] {
        fr $c $x [expr {$by - 2}] [expr {$x + 1}] [expr {$by + 10}] $FI(text) shift
    }
    fsoundbtn $c $W $hud
}
# The sound panel at the right of the top bar: the style of the sound (a
# soft wave for smooth, "16" for the manner of a 16-bit game console),
# the speaker (the sounds of the floor), the note (the music), and four
# bars (the volume). Each one works with a click, and with the keys: Tab
# moves the focus (a gold ring), Enter or Space acts, s switches the
# style, m and M switch the sound and the music, and + and - change the
# volume.
proc fsoundbtn {c W hud} {
    global FI P
    $c delete fsty fsnd fmus fvolc ffocus
    set y [expr {$hud / 2.0 - 1}]
    set bg [fmix $P(pier) $P(shade) 0.35]
    # The style: a soft wave (smooth) or the label "16" (16-bit).
    set x [expr {$W - 158}]
    set t [list fsty]
    set col [expr {$::fsound || $::fmusic ? $FI(gold) : $FI(text)}]
    $c create rectangle [expr {$x - 4}] [expr {$y - 12}] [expr {$x + 26}] [expr {$y + 12}] -width 0 -fill $bg -tags $t
    if {$::fstyle eq "16bit"} {
        $c create text [expr {$x + 11}] [expr {$y + 1}] -anchor center -text 16 -font FS -fill $col -tags $t
    } else {
        set pts {}
        for {set k 0} {$k <= 12} {incr k} { lappend pts [expr {$x + 1 + $k * 1.7}] [expr {$y - 5 * sin($k * 3.14159265 / 6)}] }
        $c create line {*}$pts -fill $col -width 2 -tags $t
    }
    # The speaker: waves when on, a cross when off.
    set x [expr {$W - 122}]
    set t [list fsnd]
    $c create rectangle [expr {$x - 4}] [expr {$y - 12}] [expr {$x + 28}] [expr {$y + 12}] -width 0 -fill $bg -tags $t
    fr $c $x [expr {$y - 3}] [expr {$x + 5}] [expr {$y + 3}] $FI(text) $t
    $c create polygon [expr {$x + 5}] [expr {$y - 3}] [expr {$x + 11}] [expr {$y - 8}] [expr {$x + 11}] [expr {$y + 8}] [expr {$x + 5}] [expr {$y + 3}] -width 0 -fill $FI(text) -tags $t
    if {$::fsound} {
        $c create line [expr {$x + 14}] [expr {$y - 3}] [expr {$x + 16}] $y [expr {$x + 14}] [expr {$y + 3}] -fill $FI(gold) -width 2 -tags $t
        $c create line [expr {$x + 18}] [expr {$y - 6}] [expr {$x + 21}] $y [expr {$x + 18}] [expr {$y + 6}] -fill $FI(gold) -width 2 -tags $t
    } else {
        $c create line [expr {$x + 14}] [expr {$y - 4}] [expr {$x + 22}] [expr {$y + 4}] -fill $FI(dim) -width 2 -tags $t
        $c create line [expr {$x + 22}] [expr {$y - 4}] [expr {$x + 14}] [expr {$y + 4}] -fill $FI(dim) -width 2 -tags $t
    }
    # The note of the music: gold when on, dim with a slash when off.
    set x [expr {$W - 84}]
    set t [list fmus]
    set col [expr {$::fmusic ? $FI(gold) : $FI(dim)}]
    $c create rectangle [expr {$x - 4}] [expr {$y - 12}] [expr {$x + 24}] [expr {$y + 12}] -width 0 -fill $bg -tags $t
    $c create oval [expr {$x + 2}] [expr {$y + 2}] [expr {$x + 9}] [expr {$y + 8}] -width 0 -fill $col -tags $t
    $c create oval [expr {$x + 11}] [expr {$y}] [expr {$x + 18}] [expr {$y + 6}] -width 0 -fill $col -tags $t
    $c create line [expr {$x + 8}] [expr {$y + 5}] [expr {$x + 8}] [expr {$y - 8}] [expr {$x + 17}] [expr {$y - 10}] [expr {$x + 17}] [expr {$y + 3}] -fill $col -width 2 -tags $t
    if {!$::fmusic} { $c create line [expr {$x}] [expr {$y + 9}] [expr {$x + 20}] [expr {$y - 10}] -fill $FI(dim) -width 2 -tags $t }
    # The volume: four bars, lit up to the level (dim while the sound is off).
    set x [expr {$W - 52}]
    $c create rectangle [expr {$x - 4}] [expr {$y - 12}] [expr {$x + 38}] [expr {$y + 12}] -width 0 -fill $bg -tags fvolc
    for {set k 0} {$k < 4} {incr k} {
        set bx [expr {$x + 2 + $k * 9}]
        set h [expr {5 + 4 * $k}]
        set on [expr {$k < $::fvol}]
        set col [expr {$on ? ($::fsound || $::fmusic ? $FI(gold) : $FI(text)) : [fmix $bg $FI(dim) 0.45]}]
        $c create rectangle $bx [expr {$y + 8 - $h}] [expr {$bx + 6}] [expr {$y + 8}] -width 0 -fill $col -tags [list fvolc fv$k]
        $c bind fv$k <Button-1> [list floorvol [expr {$k + 1}]]
    }
    $c bind fsty <Button-1> floorstyle
    $c bind fsnd <Button-1> floorsound
    $c bind fmus <Button-1> floormusic
    # The focus ring of the keyboard.
    if {$::fpfocus >= 0} {
        set b [$c bbox [lindex {fsnd fmus fvolc fsty} $::fpfocus]]
        if {[llength $b] == 4} {
            lassign $b a bb cc d
            $c create rectangle [expr {$a - 2}] [expr {$bb - 2}] [expr {$cc + 2}] [expr {$d + 2}] -outline $FI(gold) -width 2 -tags [list ffocus shift]
        }
    }
}
proc fsoundbtnre {} {
    set W [winfo width $::FC]
    if {$W < 200} { set W 780 }
    fsoundbtn $::FC $W $::fhudh
}
proc floorsound {} {
    set ::fsound [expr {!$::fsound}]
    tojs sound on $::fsound
    fsoundbtnre
}
proc floormusic {} {
    set ::fmusic [expr {!$::fmusic}]
    tojs music on $::fmusic
    fsoundbtnre
}
proc floorstyle {} {
    set ::fstyle [expr {$::fstyle eq "smooth" ? "16bit" : "smooth"}]
    tojs style v $::fstyle
    fsoundbtnre
}
proc floorvol {v} {
    if {$v ni {1 2 3 4}} return
    set ::fvol $v
    tojs volume v $v
    fsoundbtnre
}
proc fpfocusstep {d} {
    # -1 (no focus), then sound, music, volume, style, and around.
    set ::fpfocus [expr {(($::fpfocus + 1 + $d) % 5 + 5) % 5 - 1}]
    fsoundbtnre
}
proc fpactivate {} {
    switch -- $::fpfocus {
        0 { floorsound }
        1 { floormusic }
        2 { floorvol [expr {$::fvol % 4 + 1}] }
        3 { floorstyle }
    }
}

# ---- app/sound.tcl ----
# SPDX-License-Identifier: MIT
#
# The sounds of the work: each one is an event to the page (tojs sfx),
# with the seat and the place. The page makes the sound.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# The place of a sound: an x of the canvas as 0 (left) to 1 (right).
proc fpan {x} {
    set W [winfo width $::FC]
    if {$W < 200} { set W 780 }
    if {![string is double -strict $x]} { return 0.5 }
    format %.2f [expr {max(0.0, min(1.0, $x / double($W)))}]
}
# The sounds of the work, from the world loop (ten frames a second). Each
# one follows what the worker does in the picture: key clicks in short
# bursts at a bench (a burst every few seconds, never a steady stream), a
# pen tick at the clipboard of the QA pass, a ratchet when the coordinator
# takes the lever of the gate. A worker that is off makes no sound, and a
# quiet floor (all off) makes none.
array set ::fsk {}
set ::fsmode {}
proc fworksounds {} {
    if {!$::fsound || $::fquiet || !$::fready} return
    foreach who {W M L} {
        if {![info exists ::fwk($who)] || [fstatus $who] eq "off"} continue
        set mode [dict get $::fwk($who) mode]
        set x [dict get $::fwk($who) x]
        if {$mode eq "work"} {
            if {![info exists ::fsk($who)]} { set ::fsk($who) [expr {$::fphase + 20 + int([frand] * 60)}] }
            if {$::fphase >= $::fsk($who)} {
                lassign [dict get {W {45 70} M {70 110} L {110 160}} $who] g0 g1
                set ::fsk($who) [expr {$::fphase + $g0 + int([frand] * $g1)}]
                fsfx keys who $who x [fpan $x] n [expr {3 + int([frand] * 4)}]
            }
        } elseif {$mode eq "qa"} {
            set q [expr {($::fphase + [string first $who WML] * 11) % 40}]
            if {$q == 2 && [frand] < 0.6} { fsfx pen who $who x [fpan $x] }
        }
        set was [expr {[dict exists $::fsmode $who] ? [dict get $::fsmode $who] : ""}]
        if {$mode eq "lever" && $was ne "lever"} { fsfx ratchet who $who x [fpan $x] }
        dict set ::fsmode $who $mode
    }
}

# ---- app/draw-particles.tcl ----
# SPDX-License-Identifier: MIT
#
# The particles: sparks, dust, and smoke, from one pool of items.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the particles: sparks, dust, and smoke.
proc fburst {x y n color {up 0}} {
    for {set k 0} {$k < $n} {incr k} {
        set a [expr {[frand] * 6.283}]
        set s [expr {0.6 + [frand] * 1.8}]
        lappend ::fparts [list $x $y [expr {cos($a) * $s}] [expr {sin($a) * $s - $up}] [expr {14 + int([frand] * 12)}] $color 0.12]
    }
    set ::fparts [lrange $::fparts end-27 end]
}
proc fparticles {} {
    set c $::FC
    set keep {}
    set k 0
    foreach p $::fparts {
        lassign $p px py vx vy life color g
        if {[incr life -1] <= 0 || $k >= 28} continue
        set px [expr {$px + $vx}]
        set py [expr {$py + $vy}]
        set vy [expr {$vy + $g}]
        set s [expr {$life > 10 ? 3 : 2}]
        $c coords p$k [expr {round($px)}] [expr {round($py)}] [expr {round($px) + $s}] [expr {round($py) + $s}]
        if {$::fpcolor($k) ne $color} { $c itemconfigure p$k -fill $color; set ::fpcolor($k) $color }
        lappend keep [list $px $py $vx $vy $life $color $g]
        incr k
    }
    # Hide only the slots that showed a particle at the last step.
    if {![info exists ::fpshown]} { set ::fpshown 28 }
    for {set j $k} {$j < $::fpshown} {incr j} { $c coords p$j -9 -9 -8 -8 }
    set ::fpshown $k
    set ::fparts $keep
}

# ---- app/motion-slide.tcl ----
# SPDX-License-Identifier: MIT
#
# The path of a crate from one stage to the next, and the worker who
# carries it.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the path of a crate from one stage to the next: down to a lane (the
# belt, or the return belt for a rejected crate), along it, and up to the
# new place. The motion eases in and out.
proc fslidestart {key from to old new {who ""}} {
    # The path of a crate to its new stage. Along a lane (the belt, or the
    # return belt for a rejected crate), with the motion eased. When the
    # author takes the crate off its bench, or back onto it, the author
    # carries it: sA and sB are the part of the path in the hands.
    lassign $old ox oy
    lassign $new nx ny
    set r $::frow0
    foreach rr $::frows { if {$oy > [dict get $rr top] && $oy < [dict get $rr bot]} { set r $rr } }
    set u [dict get $r u]
    set lane [expr {[dict get $r by] - $::FCH}]
    if {$to eq "back" || $from eq "back"} { set lane [expr {[dict get $r ret] - $::FCH}] }
    set sA -1
    set sB -1
    set carrier [expr {$who in {W M} && [fstatus $who] eq "work" && [info exists ::fwk($who)] && [info exists ::fbenchx($who)]}]
    set half [expr {$::FCW / 2.0}]
    if {$carrier && $from eq "bench" && abs($oy - $ny) < 260} {
        lassign $::fbenchx($who) tb0 tb1 top
        set x0 [dict get $::fwk($who) x]
        set hy [expr {[dict get $::fwk($who) fy] - 40 * $u}]
        # The worker takes the crate where it is, and carries it to the end
        # of the bench; the walk stops short of another worker.
        # It faces the way of the carry, so it does not turn with the crate.
        set dropx [expr {$tb1 + 4}]
        set dd [expr {$dropx >= $ox ? 1 : -1}]
        set lock [expr {$ox + $half - $dd * 9 * $u}]
        set end [floor::model::keepClear $lock [expr {$dropx + $half - $dd * 9 * $u}] [fothers $who] [expr {22 * $u}]]
        set dropx [expr {$end - $half + $dd * 9 * $u}]
        set pts [list $ox $oy $ox $hy $dropx $hy $dropx $lane $nx $lane $nx $ny]
        set sA 0
        set sB [expr {abs($hy - $oy) + abs($dropx - $ox)}]
        set ::fcarry0($who) [list $x0 $lock $dd]
    } elseif {$carrier && $to eq "bench" && abs($oy - $ny) < 260} {
        set x0 [dict get $::fwk($who) x]
        set hy [expr {[dict get $::fwk($who) fy] - 40 * $u}]
        lassign [floor::model::grip [expr {$nx + $half}] $x0 $u] lock d
        set pts [list $ox $oy $nx $oy $nx $hy $nx $ny]
        set sA [expr {abs($nx - $ox)}]
        set sB [expr {$sA + abs($oy - $hy) + abs($hy - $ny)}]
        set ::fcarry0($who) [list $x0 $lock $d]
    } elseif {abs($oy - $ny) > 260} {
        set pts [list $ox $oy $ox [expr {$oy - 24}] $nx [expr {$ny - 24}] $nx $ny]
    } else {
        set pts [list $ox $oy $ox $lane $nx $lane]
        if {$to eq "shipped"} { lappend pts $nx [expr {min($ny, $lane) - 30}] }
        lappend pts $nx $ny
    }
    set len 0.0
    set prev [lrange $pts 0 1]
    foreach {a b} [lrange $pts 2 end] {
        set len [expr {$len + hypot($a - [lindex $prev 0], $b - [lindex $prev 1])}]
        set prev [list $a $b]
    }
    set n [expr {max(14, min(40, int($len / 12)))}]
    set ::fslide($key) [list $pts $len 0 $n $from $to [expr {$carrier ? $who : ""}] $sA $sB]
    # A crate of a worker that is off moves with no sound.
    if {$who eq "" || [fstatus $who] ne "off"} {
        set sx [fpan [lindex $pts 0]]
        switch -- $to { gate - ci { fsfx belt who $who x $sx } back { fsfx reject who $who x $sx } bench { fsfx belt who $who x $sx } }
    }
}
proc fcarrystep {tag key nx ny} {
    # The author walks to the crate before the carry, holds it in the
    # hands during the carry (its place follows the crate, so the crate
    # does not leave the hands), then goes back home. The part of the path
    # is the part of fslideat, so the two agree in each frame.
    lassign $::fslide($key) pts len k n from to who sA sB
    if {$who eq "" || ![info exists ::fwk($who)] || ![info exists ::fcarry0($who)]} return
    lassign $::fcarry0($who) x0 lock d
    set s [expr {[fease [expr {max(0, $k - 2) / double(max(1, $n - 2))}]] * $len}]
    set u [dict get $::fwk($who) u]
    set xprev [dict get $::fwk($who) x]
    if {$s < $sA || ($sA == 0 && $k < 2)} {
        # The walk to the grip: over the part before the carry, or over
        # the two frames of anticipation when the carry starts at once.
        set p [expr {$sA > 0 ? $s / $sA : $k / 2.0}]
        set x [floor::model::approach $x0 $lock $p]
        dict set ::fwk($who) x $x
        dict set ::fwk($who) d $d
        dict set ::fwk($who) walk [expr {abs($x - $xprev) > 0.2}]
        dict set ::fwk($who) stride [expr {[dict get $::fwk($who) stride] + abs($x - $xprev) / ($u * 2.4)}]
    } elseif {$s <= $sB} {
        if {![info exists ::fcarry($who)]} {
            set ::fcarry($who) 1
            $::FC raise wk$who
            $::FC raise $tag
            $::FC raise bub
            $::FC raise part
        }
        set x [expr {$nx + $::FCW / 2.0 - $d * 9 * $u}]
        dict set ::fwk($who) x $x
        dict set ::fwk($who) d $d
        dict set ::fwk($who) mode carry
        dict set ::fwk($who) walk [expr {abs($x - $xprev) > 0.2}]
        dict set ::fwk($who) stride [expr {[dict get $::fwk($who) stride] + abs($x - $xprev) / ($u * 2.4)}]
    } elseif {[info exists ::fcarry($who)]} {
        unset ::fcarry($who)
        unset ::fcarry0($who)
        dict set ::fwk($who) mode [fwmode $who]
        set ::fhoming($who) 1
    }
}
# The x of the other workers in the row of a worker.
proc fothers {who} {
    set out {}
    if {![info exists ::fwk($who)]} { return {} }
    set fy [dict get $::fwk($who) fy]
    foreach o [array names ::fwk] {
        if {$o eq $who || abs([dict get $::fwk($o) fy] - $fy) > 1} continue
        lappend out [dict get $::fwk($o) x]
    }
    return $out
}
proc floordrag {y} {
    # A drag on the canvas scrolls a tall floor (on a narrow screen).
    if {![info exists ::fdrag]} return
    lassign $::fdrag last moved
    set dy [expr {$y - $last}]
    if {!$moved && abs($dy) < 6} return
    $::FC yview scroll [expr {-$dy}] units
    set ::fdrag [list $y 1]
}
proc fslideat {key} {
    # Two frames of anticipation (the crate waits while the hands take it),
    # the eased path, and a settle of two frames when it lands.
    lassign $::fslide($key) pts len k n
    if {$k > $n} {
        lassign [lrange $pts end-1 end] ex ey
        return [list $ex [expr {$ey + ($k <= $n + 1 ? 2 : 0)}]]
    }
    set s [expr {[fease [expr {max(0, $k - 2) / double(max(1, $n - 2))}]] * $len}]
    set prev [lrange $pts 0 1]
    foreach {a b} [lrange $pts 2 end] {
        lassign $prev pa pb
        set seg [expr {hypot($a - $pa, $b - $pb)}]
        if {$s <= $seg && $seg > 0} { return [list [expr {$pa + ($a - $pa) * $s / $seg}] [expr {$pb + ($b - $pb) * $s / $seg}]] }
        set s [expr {$s - $seg}]
        set prev [list $a $b]
    }
    return [lrange $pts end-1 end]
}

# ---- app/draw-exchange.tcl ----
# SPDX-License-Identifier: MIT
#
# The talk of the sessions on the floor: the queue of new entries and
# the frames of an exchange. The timeline is pure (app/exchange.tcl).
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the talk: the sessions send each other messages and files. The
# player shows them one by one, oldest to newest, then rests and loops.
proc ftalkkey {m} { return "[fget $m at_s]|[fget $m from]|[fget $m to]|[fget $m text]" }
proc fxpresent {who} {
    # A worker that can take part in an exchange: on the floor and not off.
    expr {[info exists ::fwk($who)] && [fstatus $who] ne "off"}
}
proc fxqueue {m fresh} {
    # A new talk entry waits its turn. Each entry plays one time.
    lappend ::fxq [list $m $fresh]
}
proc fxnext {} {
    # The next entry that can play: its sender and at least one receiver are
    # on the floor. An entry with a worker that is off plays nothing.
    while {[llength $::fxq]} {
        lassign [lindex $::fxq 0] m fresh
        set ::fxq [lrange $::fxq 1 end]
        set from [fget $m from]
        set to [fget $m to]
        set present {}
        foreach o {W M L} { if {[fxpresent $o]} { lappend present $o } }
        set rs [floor::exchange::cast $from $to $present]
        if {![llength $rs]} continue
        set kind [expr {[fget $m kind] eq "file" ? "file" : "msg"}]
        set ::fx [dict create m $m from $from rs $rs kind $kind fresh $fresh t 0]
        fxcreate
        if {$fresh} { fsfx [expr {$kind eq "file" ? "file" : "msg"}] who $from x [fpan [dict get $::fwk($from) x]] }
        return 1
    }
    set ::fx ""
    return 0
}
# The frames of an exchange, at 30 frames a second.
#   msg:  turn 0-4, mark 3-10, flight 8-32, look 26-33, nod 33, bubble 32,
#         arm down 36-44, motion ends 48, the bubble holds to 138.
#   file: turn 0-4, reach 3-10, pick 10, lift 10-14, flight 14-38, catch
#         36-40, tick 42-48, motion ends 54, the bubble holds to 144.
array set ::FXT [floor::exchange::frames]
proc fxcreate {} {
    # The items of the exchange in play: they move with fxrender.
    global FI P
    set c $::FC
    $c delete fx
    if {$::fx eq ""} return
    dict with ::fx {}
    if {$::REDUCED} { fxrender 1; return }
    if {$kind eq "msg"} {
        # A speech mark: a small paper chip with three dots, over the sender.
        $c create polygon 0 0 1 1 2 2 -width 0 -fill [fmix $P(shade) $P(wall) 0.4] -tags [list fx fxmarks]
        $c create polygon 0 0 1 1 2 2 -fill $FI(paper) -outline $FI(gold) -width 1 -tags [list fx fxmark]
        foreach k {0 1 2} { $c create oval 0 0 1 1 -width 0 -fill $FI(paperink) -tags [list fx fxmd$k] }
        # A dotted arc of light to each receiver.
        foreach r $rs {
            for {set k 0} {$k < 6} {incr k} {
                set f [expr {1 - $k / 6.0}]
                $c create oval 0 0 1 1 -width 0 -fill [fmix $P(wall) $FI(gold) [expr {0.35 + 0.65 * $f}]] -tags [list fx fxd$r-$k]
            }
            $c create oval 0 0 1 1 -width 0 -fill $FI(paper) -tags [list fx fxc$r]
        }
    } else {
        foreach r $rs {
            $c create oval 0 0 1 1 -width 0 -fill [fmix $P(ground) $P(shade) 0.6] -tags [list fx fxs$r]
            $c create polygon 0 0 1 1 2 2 -fill $FI(paper) -outline [fmix $FI(paperink) $FI(paper) 0.45] -width 1 -tags [list fx fxp$r]
            foreach k {0 1 2} { $c create line 0 0 1 1 -fill [fmix $FI(paperink) $FI(paper) 0.55] -width 1 -tags [list fx fxl$r-$k] }
            $c create line 0 0 1 1 -fill $FI(green) -width 3 -capstyle round -tags [list fx fxt$r]
        }
    }
    fxrender 1
}
proc fxhide {c tags} {
    # Moves items out of sight: four coordinates, or six for a polygon.
    foreach tg $tags {
        foreach id [$c find withtag $tg] {
            if {[$c type $id] eq "polygon"} { $c coords $id -20 -20 -21 -20 -20 -21 } else { $c coords $id -20 -20 -21 -21 }
        }
    }
}
proc fxpt {w lx ly} {
    # A point in the local units of a worker (x to the front, y up).
    set u [dict get $::fwk($w) u]
    list [expr {[dict get $::fwk($w) x] + [dict get $::fwk($w) d] * $lx * $u}] [expr {[dict get $::fwk($w) fy] + $ly * $u}]
}
proc fxarc {a b h p} {
    # A point at p (0 to 1) of an arc from a to b that rises by h.
    lassign $a ax ay
    lassign $b bx by
    list [expr {$ax + ($bx - $ax) * $p}] [expr {$ay + ($by - $ay) * $p - 4 * $h * $p * (1 - $p)}]
}
proc fxpaper {c tag x y w h a} {
    # A paper of w by h at x y, turned by a degrees.
    set ca [expr {cos($a * 0.0174533)}]
    set sa [expr {sin($a * 0.0174533)}]
    set pts {}
    foreach {px py} [list [expr {-$w / 2}] [expr {-$h / 2}] [expr {$w / 2}] [expr {-$h / 2}] [expr {$w / 2}] [expr {$h / 2}] [expr {-$w / 2}] [expr {$h / 2}]] {
        lappend pts [expr {$x + $px * $ca - $py * $sa}] [expr {$y + $px * $sa + $py * $ca}]
    }
    $c coords fxp$tag {*}$pts
    foreach k {0 1 2} {
        set ly [expr {-$h / 2 + $h * (0.28 + 0.2 * $k)}]
        set lx0 [expr {-$w / 2 + 2}]
        set lx1 [expr {$w / 2 - 2 - ($k == 2 ? $w * 0.3 : 0)}]
        $c coords fxl$tag-$k [expr {$x + $lx0 * $ca - $ly * $sa}] [expr {$y + $lx0 * $sa + $ly * $ca}] [expr {$x + $lx1 * $ca - $ly * $sa}] [expr {$y + $lx1 * $sa + $ly * $ca}]
    }
}
proc fxrender {{force 0}} {
    # The exchange at its frame t: the poses of the workers, the bubbles,
    # and the positions of its items. A new drawing calls it again.
    if {$::fx eq ""} return
    set c $::FC
    dict with ::fx {}
    set from_ok [info exists ::fwk($from)]
    if {!$from_ok} return
    set sx [dict get $::fwk($from) home]
    set r0 [lindex $rs 0]
    set dS [expr {[dict get $::fwk($r0) home] >= $sx ? 1 : -1}]
    set hold $::FXT($kind,hold)
    set fly0 $::FXT($kind,fly0)
    set fly1 $::FXT($kind,fly1)
    set meta "from [fwho $from] · [fget $m at_et]"
    if {$kind eq "file"} { set meta "a file $meta" }
    if {$::REDUCED} {
        # Reduced motion: no flight; the bubble of each receiver fades in.
        if {$t <= 6 || $force} { foreach r $rs { fbubbleof $r talk [fget $m text] $meta [expr {min(1.0, $t / 6.0)}] } }
        return
    }
    # The turn: a short dip first (anticipation), then both face each other.
    if {$t == 0} { dict set ::fwk($from) nod 1 }
    if {$t >= 2 && $t < $hold} {
        dict set ::fwk($from) d $dS
        foreach r $rs { dict set ::fwk($r) d [expr {$sx >= [dict get $::fwk($r) home] ? 1 : -1}] }
    }
    if {$kind eq "msg"} {
        dict set ::fwk($from) mode [expr {$t >= 3 && $t < 36 ? "talk" : ($t >= 36 && $t < 44 ? "listen" : [fwmode $from])}]
        # The speech mark pops with a squash, then shrinks away at the start of the flight.
        if {$t >= 3 && $t < 14} {
            set q [expr {($t - 3) / 6.0}]
            set s [expr {$t < 9 ? min(1.2, $q * 1.25) : ($t < 11 ? 1.2 - 0.1 * ($t - 9) : 1.0 - 0.33 * ($t - 11))}]
            set sq [expr {$t == 9 ? 0.82 : 1.0}]
            set u [dict get $::fwk($from) u]
            lassign [fxpt $from 9 -60] mx my
            set hw [expr {6 * $u * $s / $sq}]
            set hh [expr {4 * $u * $s * $sq}]
            $c coords fxmark {*}[fpanel [expr {$mx - $hw}] [expr {$my - $hh}] [expr {$mx + $hw}] [expr {$my + $hh}] 2]
            $c coords fxmarks {*}[fpanel [expr {$mx - $hw + 2}] [expr {$my - $hh + 2}] [expr {$mx + $hw + 2}] [expr {$my + $hh + 2}] 2]
            foreach k {0 1 2} {
                set dx [expr {($k - 1) * 3 * $u * $s}]
                set rr [expr {max(1, 0.8 * $u * $s)}]
                $c coords fxmd$k [expr {$mx + $dx - $rr}] [expr {$my - $rr}] [expr {$mx + $dx + $rr}] [expr {$my + $rr}]
            }
        } else {
            fxhide $c {fxmark fxmarks fxmd0 fxmd1 fxmd2}
        }
        # The dotted arc: a head of light and a trail, eased in and out.
        foreach r $rs {
            set a [fxpt $from 7 -47]
            set b [fxpt $r 7 -49]
            set dist [expr {abs([lindex $b 0] - [lindex $a 0])}]
            set u [dict get $::fwk($from) u]
            # The arc peaks at the height of the heads, over any stack of crates.
            set h [expr {max(12 * $u, min(16 * $u, 6 * $u + 0.1 * $dist))}]
            set p [fease [expr {($t - $fly0) / double($fly1 - $fly0)}]]
            for {set k 0} {$k < 6} {incr k} {
                set pk [expr {$p - 0.07 * $k}]
                if {$t < $fly0 || $t > $fly1 + 4 || $pk < 0 || ($t > $fly1 && $k < $t - $fly1)} { $c coords fxd$r-$k -20 -20 -20 -20; continue }
                lassign [fxarc $a $b $h [expr {min(1.0, $pk)}]] x y
                set rr [expr {(2.4 - 0.25 * $k) * max(1.0, $u * 0.6)}]
                $c coords fxd$r-$k [expr {$x - $rr}] [expr {$y - $rr}] [expr {$x + $rr}] [expr {$y + $rr}]
            }
            if {$t >= $fly0 && $t <= $fly1} {
                lassign [fxarc $a $b $h $p] x y
                $c coords fxc$r [expr {$x - 1.5}] [expr {$y - 1.5}] [expr {$x + 1.5}] [expr {$y + 1.5}]
            } else {
                $c coords fxc$r -20 -20 -20 -20
            }
        }
    } else {
        # The file: reach to the bench, pick a paper, throw it on an arc.
        dict set ::fwk($from) mode [expr {$t >= 3 && $t < 10 ? "push" : ($t >= 10 && $t < 18 ? "give" : ($t >= 18 && $t < 26 ? "listen" : [fwmode $from]))}]
        foreach r $rs {
            set u [dict get $::fwk($r) u]
            set a [fxpt $from 14 -33]
            set b [fxpt $r 8 -31]
            set pw [expr {9 * $u}]
            set ph [expr {12 * $u}]
            set fy [dict get $::fwk($r) fy]
            if {$t < 10} {
                fxhide $c [list fxp$r fxs$r fxt$r fxl$r-0 fxl$r-1 fxl$r-2]
                continue
            }
            if {$t < $fly0} {
                # Lifted from the bench to the hand.
                lassign [fxpt $from 13 -27] x0 y0
                set q [fease [expr {($t - 10) / 4.0}]]
                set x [expr {$x0 + ([lindex $a 0] - $x0) * $q}]
                set y [expr {$y0 + ([lindex $a 1] - $y0) * $q}]
                set ang 0
            } elseif {$t <= $fly1} {
                set p [fease [expr {($t - $fly0) / double($fly1 - $fly0)}]]
                set dist [expr {abs([lindex $b 0] - [lindex $a 0])}]
                set h [expr {max(27 * $u, min(32 * $u, 20 * $u + 0.08 * $dist))}]
                lassign [fxarc $a $b $h $p] x y
                set ang [expr {-22 * sin($p * 3.14159) * ($dS)}]
            } else {
                # Caught, with a small settle in the hand.
                lassign [fxpt $r 8 -31] x y
                set y [expr {$y + ($t == $fly1 + 1 ? 2 : ($t == $fly1 + 2 ? -1 : 0))}]
                set ang 0
            }
            fxpaper $c $r $x $y $pw $ph $ang
            # The shadow on the floor: small and pale when the paper is high.
            set hgt [expr {max(0.0, $fy - $y)}]
            set sw [expr {$pw * max(0.35, 1.0 - $hgt / (90.0 * $u))}]
            if {$t <= $fly1} {
                $c coords fxs$r [expr {$x - $sw}] [expr {$fy - 2}] [expr {$x + $sw}] [expr {$fy + 3}]
            } else {
                $c coords fxs$r -20 -20 -20 -20
            }
            # The tick: a stamp on the paper when it is caught.
            if {$t >= 42} {
                set q [expr {min(1.0, ($t - 42) / 4.0)}]
                set s [expr {$q < 1 ? 1.3 * $q : 1.0}]
                $c coords fxt$r [expr {$x - 2.5 * $u * $s}] [expr {$y + 0.5 * $u * $s}] [expr {$x - 0.5 * $u * $s}] [expr {$y + 2.5 * $u * $s}] [expr {$x + 3 * $u * $s}] [expr {$y - 2.5 * $u * $s}]
            } else {
                $c coords fxt$r -20 -20 -20 -20
            }
            if {$t > $::FXT(file,end) + 30} { fxhide $c [list fxp$r fxt$r fxl$r-0 fxl$r-1 fxl$r-2] }
        }
    }
    # The receivers: they look up as the message comes, take it, and nod.
    set arrive [expr {$fly1 - 4}]
    foreach r $rs {
        dict set ::fwk($r) look [expr {$t >= $arrive - 6 && $t < $fly1 + 2}]
        if {$kind eq "file"} {
            dict set ::fwk($r) mode [expr {$t >= $fly1 - 8 && $t < $::FXT(file,end) + 30 ? "listen" : [fwmode $r]}]
        } else {
            dict set ::fwk($r) mode [expr {$t >= $arrive - 6 && $t < $fly1 + 12 ? "listen" : [fwmode $r]}]
        }
        if {$t == $fly1 + 1} { dict set ::fwk($r) nod 1 }
    }
    # The bubble of each receiver opens when the message arrives.
    if {$t < $hold && ($t == $fly1 || ($force && $t > $fly1))} {
        foreach r $rs { fbubbleof $r talk [fget $m text] $meta }
    }
    foreach w [list $from {*}$rs] { fpose $w }
}
proc fxstep {} {
    # One frame of the exchanges: the one in play, or the next in the queue
    # after a short gap.
    if {$::fx eq ""} {
        if {$::fxgap > 0} { incr ::fxgap -1; return }
        if {[llength $::fxq]} { fxnext }
        return
    }
    dict incr ::fx t
    set t [dict get $::fx t]
    set kind [dict get $::fx kind]
    set end [expr {$::REDUCED ? 90 : $::FXT($kind,hold)}]
    if {$t >= $end} { fxend; return }
    fxrender
}
proc fxend {} {
    # The exchange ends: the workers go back to their work, each with its own bubble.
    if {$::fx eq ""} return
    dict with ::fx {}
    $::FC delete fx
    foreach w [list $from {*}$rs] {
        if {![info exists ::fwk($w)]} continue
        dict set ::fwk($w) d [dict get $::fwk($w) d0]
        dict set ::fwk($w) mode [fwmode $w]
        dict set ::fwk($w) look 0
        fbubbleof $w work [fnow $w]
        fpose $w
    }
    set ::fx ""
    set ::fxgap 15
}

proc fwmode {who} {
    if {[fstatus $who] eq "qa"} { return qa }
    expr {[fnow $who] ne "" ? "work" : "idle"}
}
proc fbubbleof {who kind text {meta ""} {fade 1.0}} {
    if {![info exists ::fbub($who)]} return
    lassign $::fbub($who) x0 x1 bottom mintop
    set px [dict get $::fwk($who) x]
    if {$kind eq "work"} {
        # The bubble says "now:" with the work of now and names its issue
        # or PR. When that PR is a crate on the bench, the tail points at it.
        set meta [expr {$who eq "L" ? "[fwho L], coordinator" : [fwho $who]}]
        set ref [floor::model::workRef $::FLOOR $who]
        if {[dict size $ref]} {
            append meta "  ·  [dict get $ref repo] [dict get $ref n]"
            foreach i [fget $::fids bench-$who] {
                set p $::fcrate($i)
                if {[fget $p repo] eq [dict get $ref repo] && [fget $p n] eq [dict get $ref n]} {
                    set bb [$::FC bbox cb$i]
                    if {[llength $bb] == 4} { set px [expr {([lindex $bb 0] + [lindex $bb 2]) / 2.0}] }
                }
            }
        }
        # The time used of its estimate, with a mark when over.
        # The name gives way to it, so that the line stays one line: the
        # color of the frame and the worker below say who speaks.
        set est [floor::model::workEst $::FLOOR $who]
        if {[dict size $est]} {
            set meta [expr {[dict size $ref] ? "[dict get $ref repo] [dict get $ref n]" : [fwho $who]}]
            append meta "  ·  [dict get $est short]"
        }
        if {$text ne ""} { set text "now: $text" }
        # Old data says its age first, so that a reader sees that the
        # text may not be current.
        set age [floor::model::age $::FLOOR]
        if {$age ne ""} { set meta "$age  ·  $meta" }
    }
    # A talk bubble may be wider than the station, inside the canvas.

    fbubble $::FC $who $x0 $x1 $bottom $px $text $kind $meta $mintop $fade
}
# A token: a small light for a message, a paper for a file.

# ---- app/cards.tcl ----
# SPDX-License-Identifier: MIT
#
# The hover cards of the floor: a short delay, then a paper card with
# the words of the item under the pointer.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the hover cards: a short delay, then a panel next to the pointer.
proc fhoverbind {c tag kind key} {
    $c bind $tag <Enter> [list floorenter $kind $key %x %y]
    $c bind $tag <Motion> [list floormotion %x %y]
    $c bind $tag <Leave> [list floorleave $kind $key]
}
proc floorenter {kind key x y} {
    if {$kind eq "crate"} { floorhover $key 1 }
    after cancel $::fcardjob
    set ::fcardpt [list $x $y]
    set ::fcardkey "$kind $key"
    $::FC delete card
    set ::fcardjob [after 150 [list fcardshow $kind $key]]
}
proc floormotion {x y} { set ::fcardpt [list $x $y] }
proc floorleave {kind key} {
    if {$kind eq "crate"} { floorhover $key 0 }
    # The leave of an item can come after the enter of the next one.
    if {$::fcardkey ne "$kind $key"} return
    set ::fcardkey ""
    after cancel $::fcardjob
    $::FC delete card
}
set ::fcardjob ""
set ::fcardkey ""
set ::fcardpt {0 0}
proc fstagewords {p} {
    set rel [fget $::FLOOR release]
    switch -- [fget $p stage] {
        gate { return "at the test press" }
        ci { return "on the CI belt" }
        shipped { return [expr {$rel eq "" ? "shipped" : "shipped in $rel"}] }
        back { return "sent back to the bench" }
        dock { return "open at the dock" }
        default { return "on the bench of [fwho [fget $p who]]" }
    }
}
proc flampwords {key {lamp -}} {
    if {$lamp eq "-"} {
        set note [fget [fget $::FLOOR lamp_notes] $key]
        if {$note ne ""} { return $note }
        set lamp [fget [fget $::FLOOR lamps] $key]
    }
    switch -- $lamp {
        green { return [expr {$key eq "gate" ? "the gate is open: the checks pass" : "the runs pass"}] }
        amber { return [expr {$key eq "gate" ? "the gate is busy" : "a run is busy"}] }
        red { return "a check failed" }
    }
    return "idle"
}
proc fnext {who} {
    if {$::SHARE} { return "" }
    set name [fwho $who]
    if {[catch {dict size $::QUEUE}]} { return "" }
    dict for {sess items} $::QUEUE {
        if {[string first [string tolower $name] [string tolower $sess]] != 0} continue
        foreach item $items { if {[lindex $item 0] eq "next"} { return [plain [lindex $item 1]] } }
    }
    return ""
}
proc fdur {s} {
    set s [expr {max(0, $s)}]
    set h [expr {$s / 3600}]
    set m [expr {($s % 3600) / 60}]
    if {$h > 0} { return "$h h $m min" }
    return "$m min"
}
proc fcardlines {kind key} {
    set f $::FLOOR
    set L {}
    switch -- $kind {
        board { return [fboardcard $key] }
        crate {
            if {![info exists ::fcrate($key)]} { return {} }
            set p $::fcrate($key)
            lappend L [list "[fget $p repo] [fget $p n]" FBB]
            lappend L [list [plain [fget $p t]] FB]
            if {[fget $p kind] eq "issue"} {
                lappend L [list "an open issue of today" FS]
            } else {
                lappend L [list "[fwho [fget $p who]]  ·  [fstagewords $p]" FS]
                set since [fget $p since_s 0]
                set now [fget $f now 0]
                if {[string is integer -strict $since] && $since > 0 && [string is integer -strict $now] && $now > $since} { lappend L [list "for [fdur [expr {$now - $since}]]" FS] }
                if {[fget $p note] ne ""} { lappend L [list [plain [fget $p note]] FS] }
                # The estimate: the time used of the work of now, else the
                # estimate and the actual time of the PR.
                set ref [floor::model::workRef $f [fget $p who]]
                set est {}
                if {[dict size $ref] && [dict get $ref repo] eq [fget $p repo] && [dict get $ref n] eq [fget $p n]} { set est [floor::model::workEst $f [fget $p who]] }
                if {![dict size $est]} { set est [floor::model::prEst $p] }
                if {[dict size $est]} { lappend L [list [dict get $est text] FS] }
            }
            lappend L [list "click to open" hint]
        }
        helper {
            lassign [split $key -] who k
            set h [lindex [floor::model::helpers $f $who] $k]
            if {$h eq ""} { return {} }
            lappend L [list "A helper of [fwho $who]" FBB]
            if {[dict get $h t] ne ""} { lappend L [list "now: [plain [dict get $h t]]" FB] }
            if {[dict get $h repo] ne ""} { lappend L [list "[dict get $h repo] [dict get $h n]" FS] }
            lappend L [list "a build agent of the session; it reports to [fwho $who]" FS]
        }
        worker {
            lappend L [list "[fwho $key] session[expr {$key eq "L" ? ", the coordinator" : ""}]" FBB]
            switch -- [fstatus $key] {
                off { lappend L [list "stopped for the day" FB] }
                qa { lappend L [list "runs the QA pass" FB] }
            }
            set now [fnow $key]
            lappend L [list "now: [expr {$now eq "" ? "nothing in work" : $now}]" FB]
            set est [floor::model::workEst $f $key]
            if {[dict size $est]} { lappend L [list "time: [dict get $est text]" FS] }
            set nx [fnext $key]
            if {$nx ne ""} { lappend L [list "next: $nx" FS] }
        }
        press {
            # The press of gate key: its name, its lamp, its run, and its crates.
            set g [lindex $::fgates $key]
            if {$g eq ""} { return {} }
            set label [dict get $g label]
            lappend L [list [expr {$label eq "" ? "The test press" : "The gate $label"}] FBB]
            if {[dict get $g note] ne ""} {
                lappend L [list [plain [dict get $g note]] FB]
            } else {
                lappend L [list [flampwords gate [dict get $g lamp]] FB]
            }
            set run [floor::model::runText $g [fget $f now 0]]
            if {$run ne ""} { lappend L [list "checks $run" FS] }
            if {[dict get $g failed] ne ""} { lappend L [list "failed: [dict get $g failed]" FS] }
            lappend L [list "[llength [lindex $::fgateids $key]] at this gate" FS]
        }
        ci {
            lappend L [list "CI: one runner" FBB]
            lappend L [list [flampwords ci] FB]
            lappend L [list "[llength [fget $::fids ci]] on the belt" FS]
        }
        ship {
            set rel [fget $f release]
            lappend L [list [expr {$rel eq "" ? "The release crate" : $rel}] FBB]
            lappend L [list "[llength [fget $::fids shipped]] shipped today" FB]
            set qe [fget [fget $f shift] qa_end_et]
            set rs [frelstate $f]
            lappend L [list [dict get {idle "the plane waits on the tarmac" building "the plane waits on the tarmac" publishing "the plane is ready to go" released "the plane left"} $rs] FS]
            if {$qe ne "" && $rs in {idle building}} { lappend L [list "it leaves at $qe" FS] }
        }
        shift {
            set sh [fget $f shift]
            lappend L [list "The shift, Eastern time" FBB]
            lappend L [list "work until [fget $sh work_end_et]" FB]
            lappend L [list "QA until [fget $sh qa_end_et], then the plane leaves" FB]
            set now [fget $f now 0]
            set we [fget $sh work_end_s 0]
            set qe [fget $sh qa_end_s 0]
            if {[string is integer -strict $now] && [string is integer -strict $we] && [string is integer -strict $qe] && $now > 0 && $we > 0} {
                if {$now < $we} { lappend L [list "[fdur [expr {$we - $now}]] until QA" FS] } \
                elseif {$now < $qe} { lappend L [list "[fdur [expr {$qe - $now}]] until the plane leaves" FS] } \
                else { lappend L [list "the shift is over" FS] }
            }
        }
        office {
            if {$::SHARE} {
                lappend L [list "The office" FBB]
                lappend L [list "The owner of [ftitle] works here." FB]
                return $L
            }
            set n [openq]
            lappend L [list "The office" FBB]
            lappend L [list [expr {$n == 0 ? "no question waits" : ($n == 1 ? "1 question waits" : "$n questions wait")}] FB]
            foreach q $::QUESTIONS { if {[dict get $q answer] eq ""} { lappend L [list [plain [dict get $q text]] FS]; break } }
            if {$n} { lappend L [list "click to answer" hint] }
        }
        tarmac {
            lappend L [list "The tarmac" FBB]
            lappend L [list [dict get {idle "the cargo plane of the release waits here" building "the cargo plane of the release waits here" publishing "the plane is ready to go" released "the plane left; the tarmac is empty"} [frelstate $f]] FB]
            set w [fget $f weather]
            if {[string is double -strict [fget $w wind_mph]]} { lappend L [list "wind [expr {round([fget $w wind_mph])}] mph[expr {[string is double -strict [fget $w wind_dir]] ? " from [expr {round([fget $w wind_dir])}]°" : ""}]" FS] }
        }
        sky {
            set w [fget $f weather]
            set parts {}
            if {[dict size $w] > 0} {
                set first [fget $w text]
                if {$first eq ""} { set first [string totitle [dict get $::WX kind]] }
                if {[string is double -strict [fget $w temp_f]]} { append first ", [expr {round([fget $w temp_f])}] °F" }
                if {[string is double -strict [fget $w wind_mph]]} { append first ", wind [expr {round([fget $w wind_mph])}] mph" }
                lappend parts $first
                if {[fget $w place] ne ""} { lappend parts [fget $w place] }
                if {[fget $w at_et] ne ""} { lappend parts "observed [fget $w at_et]" }
                lappend L [list [join $parts "  ·  "] FBB]
            } else {
                lappend L [list "The sky" FBB]
            }
            set sky [fget $f sky]
            if {[fget $sky rise_et] ne ""} { lappend L [list "sunrise [fget $sky rise_et], sunset [fget $sky set_et][expr {[fget $sky place] ne "" ? ", [fget $sky place]" : ""}]" FB] }
        }
        dock {
            lappend L [list "The dock" FBB]
            lappend L [list "Issues of the milestone of today: [floor::model::issueText [floor::model::numbers $f]]" FB]
            if {[dict size [fget $f milestones]] > 0} { lappend L [list "click for the milestone" hint] }
        }
    }
    return $L
}
proc fcardshow {kind key} {
    global FI P
    set c $::FC
    $c delete card
    set L [fcardlines $kind $key]
    if {![llength $L]} return
    set W [winfo width $c]
    set H [winfo height $c]
    lassign $::fcardpt px py
    catch { set px [$c canvasx $px]; set py [$c canvasy $py] }
    set cw [expr {min(300, $W - 24)}]
    set y 0
    set ids {}
    foreach ln $L {
        lassign $ln text font
        set col $FI(paperink)
        if {$font eq "FS"} { set col [fmix $FI(paperink) $FI(paper) 0.3] }
        if {$font eq "hint"} { set font FS; set col $FI(warmsh) }
        set id [$c create text 0 $y -anchor nw -width [expr {$cw - 24}] -text $text -font $font -fill $col -tags card]
        lappend ids $id
        set y [expr {[lindex [$c bbox $id] 3] + 3}]
    }
    lassign [$c bbox card] a b r d
    set w [expr {$r - $a + 24}]
    set h [expr {$d - $b + 20}]
    # The first place, of four around the pointer, that covers no worker.
    set H [lindex [$c cget -scrollregion] 3]
    if {$H eq ""} { set H [winfo height $c] }
    set boxes {}
    foreach who {W M L} { set b [$c bbox wk$who]; if {[llength $b] == 4} { lappend boxes $b } }
    set best ""
    set heads 1e9
    foreach b $boxes { set heads [expr {min($heads, [lindex $b 1])}] }
    foreach {cx cy} [list [expr {$px + 16}] [expr {$py + 18}] [expr {$px - 16 - $w}] [expr {$py + 18}] [expr {$px + 16}] [expr {$py - 14 - $h}] [expr {$px - 16 - $w}] [expr {$py - 14 - $h}] \
            [expr {$px + 16}] [expr {$heads - $h - 14}] [expr {$px - 16 - $w}] [expr {$heads - $h - 14}]] {
        set cx [expr {max(8, min($W - 8 - $w, $cx))}]
        set cy [expr {max(8, min($H - 8 - $h, $cy))}]
        if {$best eq ""} { set best [list $cx $cy] }
        set hit 0
        foreach b $boxes {
            lassign $b b0 b1 b2 b3
            if {$cx - 2 < $b2 && $cx + $w + 6 > $b0 && $cy - 2 < $b3 && $cy + $h + 6 > $b1} { set hit 1; break }
        }
        if {!$hit} { set best [list $cx $cy]; break }
    }
    lassign $best x yy
    fpanelr $c [expr {$x + 4}] [expr {$yy + 4}] [expr {$x + $w + 4}] [expr {$yy + $h + 4}] 3 [fmix $P(shade) $P(ground) 0.2] card
    fpanelr $c $x $yy [expr {$x + $w}] [expr {$yy + $h}] 3 $FI(paper) card
    $c create polygon {*}[fpanel $x $yy [expr {$x + $w}] [expr {$yy + $h}]] -fill "" -outline [fmix $FI(paperink) $FI(paper) 0.35] -width 1 -tags card
    fr $c [expr {$x + 3}] [expr {$yy + 1}] [expr {$x + $w - 3}] [expr {$yy + 3}] $FI(gold) card
    foreach id $ids { $c raise $id; $c move $id [expr {$x + 12}] [expr {$yy + 10}] }
}

# ---- app/open.tcl ----
# SPDX-License-Identifier: MIT
#
# The requests to open a pull request, an issue, or a milestone, and the
# line of the clicked crate.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- opening a pull request, an issue, or a milestone. The app sends only
# a kind, a repo, and a number; the page builds the address.
proc fopenreq {kind repo n} {
    if {$repo ni $::REPOS || ![string is integer -strict $n] || $n <= 0} return
    tojs open kind $kind repo $repo n $n
}
proc flooropen {i} {
    if {![info exists ::fcrate($i)]} return
    set p $::fcrate($i)
    fopenreq [expr {[fget $p kind] eq "issue" ? "issue" : "pr"}] [fget $p repo] [fget $p n]
}
proc floormilestone {} {
    set ms [fget $::FLOOR milestones]
    if {[catch {dict size $ms}] || ![dict size $ms]} return
    foreach repo $::REPOS {
        if {[dict exists $ms $repo]} { fopenreq milestone $repo [dict get $ms $repo]; return }
    }
}
proc floorworker {who} {
    set ::finfo "[fwho $who]: [fnow $who]"
    finfoshow
}
proc finfo {p} {
    return "[fget $p repo] [fget $p n]  ·  [fstagewords $p]  ·  [plain [fget $p t]]"
}
# The first click selects a crate and shows it with an "open" control; a
# second click, a double click, or Enter opens it.
proc floorpick {i} {
    if {![info exists ::fcrate($i)]} return
    if {$::fsel eq $i} { flooropen $i; return }
    set p $::fcrate($i)
    set ::fselkey "[fget $p kind][fget $p repo]#[fget $p n]"
    set ::finfo [finfo $p]
    set old $::fsel
    set ::fsel $i
    if {$old ne "" && [info exists ::fcrate($old)]} { floorhover $old 0 }
    floorhover $i 1
    finfoshow
}
proc finfoshow {} {
    global FI
    set c $::FC
    $c delete info
    lassign $::finfopos x y w
    if {$x eq ""} return
    if {$::finfo eq ""} {
        $c create text $x $y -anchor nw -width $w -text $::fhint -font FS -fill $FI(dim) -tags info
        return
    }
    set id [$c create text $x $y -anchor nw -width [expr {$w - 70}] -text [fshort $::finfo 160] -font FS -fill $FI(text) -tags info]
    if {$::fsel ne ""} {
        lassign [$c bbox $id] a b r d
        set o [$c create text [expr {$r + 12}] $y -anchor nw -text "open ↗" -font FS -fill $FI(gold) -tags [list info openctl]]
        $c bind openctl <Button-1> { if {$::fsel ne ""} { flooropen $::fsel } }
    }
}
proc floorhover {i on} {
    if {![info exists ::fcrate($i)]} return
    lassign [fcolors $::fcrate($i)] base hi sh
    set on [expr {$on || $::fsel eq $i}]
    $::FC itemconfigure cb$i -outline [expr {$on ? $::FI(gold) : $sh}] -width [expr {$on ? 2 : 1}]
}

# Draws the floor again from ::FLOOR.

# ---- app/draw-floor.tcl ----
# SPDX-License-Identifier: MIT
#
# The drawing of the whole floor from the data and the layout
# (app/layout.tcl). It runs on a change of the data or of the size.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

proc floordraw {} {
    if {$::SHARE} { .top.sub configure -text [expr {[winfo width .] < 560 ? "read-only" : "floor  ·  read-only"}] }
    if {[catch {floorpaint $::FC} err]} { puts "floor: $err" }
}
proc floorpaint {c} {
    global FI FCW FCH
    $c delete all
    set ::fslides {}
    set ::fci {}
    set ::flamps {}
    set ::fpulse {}
    set ::frows {}
    array unset ::fcrate
    array unset ::fwk
    array unset ::fbub
    array unset ::fdesk
    array unset ::fspot
    set ::fskyids {}
    array unset ::fqa
    set ::fquiet [expr {[fstatus W] eq "off" && [fstatus M] eq "off" && [fstatus L] eq "off"}]
    set n 0
    foreach w {W M L} { if {[fstatus $w] ne "off"} { incr n } }
    set ::fcalm [expr {$n <= 1}]
    array unset ::fcarry
    array unset ::fcarry0
    array unset ::fhoming
    array unset ::fbenchx
    catch {unset ::fpress}
    catch {unset ::fciscan}
    set W [winfo width $c]
    if {$W < 200} { set W 780 }
    set H [winfo height $c]
    if {$H < 200} { set H 600 }
    set f $::FLOOR
    if {[catch {dict size $f}]} { set f {} }
    set ::fdarkpaint [fdark $f]
    set ::fsig [fsignature]
    set ::fstale 0
    fpalette $::fdarkpaint
    fweather $f
    $c configure -background $::P(ground)
    # The crates, in groups by place, and the issue boxes of the dock.
    set ids {}
    set i 0
    set prs [fget $f prs]
    if {[catch {llength $prs}]} { set prs {} }
    foreach p $prs {
        if {[catch {dict size $p}]} continue
        dict set p kind pr
        set ::fcrate($i) $p
        set st [fget $p stage]
        set who [fget $p who]
        if {$who ni {W M L}} { set who L }
        switch -- $st {
            back { set g back-$who }
            gate - ci - shipped { set g $st }
            default { set g [expr {$who eq "L" ? "gate" : "bench-$who"}] }
        }
        dict lappend ids $g $i
        incr i
    }
    set iss [fget $f issues]
    if {[catch {llength $iss}]} { set iss {} }
    foreach p $iss {
        if {[catch {dict size $p}]} continue
        dict set p kind issue
        dict set p stage dock
        set ::fcrate($i) $p
        dict lappend ids dock $i
        incr i
    }
    set ::fids $ids
    # The crate that you clicked keeps its line, with its new stage.
    set ::fsel ""
    set ::finfo ""
    foreach {k p} [array get ::fcrate] {
        if {"[fget $p kind][fget $p repo]#[fget $p n]" eq $::fselkey} { set ::fsel $k; set ::finfo [finfo $p] }
    }
    # The talk, oldest first. A message that is new since the last drawing plays now.
    set talk [fget $f talk]
    if {[catch {llength $talk}]} { set talk {} }
    set ::ftalk {}
    foreach m [lreverse $talk] { if {![catch {dict size $m}]} { lappend ::ftalk $m } }
    # Each entry plays one time, when it is new. On the first drawing only
    # the newest one or two entries younger than ten minutes play (with no
    # sound); older entries are lines of the log only. Nothing loops.
    set now [fget $f now 0]
    set young {}
    foreach m $::ftalk {
        set key [ftalkkey $m]
        if {[dict exists $::ftalkseen $key]} continue
        dict set ::ftalkseen $key 1
        if {$::fready} {
            fxqueue $m [floorshown]
        } else {
            set at [fget $m at_s 0]
            if {[string is integer -strict $at] && [string is integer -strict $now] && $at > 0 && $now - $at <= 600 && $now - $at >= -60} { lappend young $m }
        }
    }
    foreach m [lrange $young end-1 end] { fxqueue $m 0 }
    # The plane of the release takes off one time, when the state turns to
    # released while the floor shows (not on the first drawing).
    set rst [frelstate $f]
    if {$::fready && $::fplanestate ne "" && $::fplanestate ne "released" && $rst eq "released" && [floorshown]} { fherostart }
    set ::fplanestate $rst
    if {[info exists ::fhero]} { dict set ::fhero dx 0 }
    # The layout. A row is one street of the hall: the windows (top to
    # sill), a band for the signs and the bubbles, the workers, and the
    # floor. The unit u comes from the width of a bench, so the people are
    # as big as the room allows. A narrow canvas has three rows and scrolls.
    set ::fgates [floor::model::gates $f]
    set ::fplatetop ""
    array unset ::fgaugebox
    set L [floor::layout::rows $W $H [llength $::fgates]]
    set hud [dict get $L hud]
    set ::fhudh $hud
    set foot [dict get $L foot]
    set ::fboardy [dict get $L board]
    set H [dict get $L H]
    set u [dict get $L u]
    set ::fu $u
    set ::FCW [expr {round(max(42, min(60, 16 * $u)))}]
    set ::FCH [expr {round($::FCW * 0.55)}]
    set ::FCF [expr {$::FCW >= 54 ? "FBB" : "FS"}]
    set n 0
    foreach r [dict get $L rows] {
        lassign [fhall $c 0 $W [dict get $r top] [dict get $r sill] [dict get $r fy] [dict get $r bot] $u [dict get $r seed]] sill chord pw np
        dict set r chord $chord
        if {$n > 0} { fr $c 0 [expr {[dict get $r top] - 6}] $W [dict get $r top] [fmix $::P(pier) $::P(shade) 0.35] }
        lappend ::frows $r
        incr n
    }
    set ::frow0 [lindex $::frows 0]
    # The flip board on the wall over the windows.
    # The flip board on the wall over the windows: the values of the last
    # drawing first, then the flaps flip to the new ones (not on the first drawing).
    fboard $c $W {*}$::fboardy
    fburn $c $W
    fboardset [expr {$::fready && [floorshown]}]
    # Lamps and signs, then the backs of the stations, the belts, and the fronts.
    set li 0
    foreach r $::frows {
        dict with r {}
        set ly [expr {$sill + 44}]
        dict for {kind e} $edges {
            lassign $e x0 w
            set xs [expr {$kind eq "bench" ? [list [expr {$x0 + $w / 4.0 + 34}] [expr {$x0 + 3 * $w / 4.0 + 20}]] : [list [expr {$x0 + $w * 0.6}]]}]
            set owners [dict get {bench {W M} gate {L} ci {-} ship {-} dock {-}} $kind]
            if {$kind ni {dock}} {
                foreach lx $xs who $owners {
                    # A lamp over a station whose worker is off is dark; the quiet night has low lamps.
                    set level [expr {$who ne "-" && [fstatus $who] eq "off" ? 0 : ($::fquiet ? 0.35 : 1)}]
                    flamp $c $lx $sill $ly $fy $u [incr li] $level
                }
            }
        }
    }
    foreach r $::frows {
        dict with r {}
        dict for {kind e} $edges { lassign $e x0 w; fst_$kind $c back $x0 $w $r $f $ids }
        # The main belt: from the benches (or the gate) to the release crate.
        set bx0 [expr {[dict exists $edges bench] ? [lindex [dict get $edges bench] 0] + 6 : 6}]
        set bx1 [expr {[dict exists $edges ship] ? [lindex [dict get $edges ship] 0] + 8 : $W - 6}]
        fbelt $c $bx0 $bx1 $by $fy $bu
        dict for {kind e} $edges { lassign $e x0 w; fst_$kind $c front $x0 $w $r $f $ids }
        # The return belt, and the rejected crates on it, each under its bench.
        if {[dict exists $edges bench]} {
            lassign [dict get $edges bench] x0 w
            set rx1 [expr {[dict exists $edges gate] ? [lindex [dict get $edges gate] 0] + [lindex [dict get $edges gate] 1] - 10 : $x0 + $w - 8}]
            fretbelt $c [expr {$x0 + 6}] $rx1 $ret $bu
            set half [expr {$w / 2.0}]
            foreach who {W M L} k {0 1 2} {
                set list [fget $ids back-$who]
                if {![llength $list]} continue
                if {$who eq "L"} { set a [expr {$rx1 - 2 * ($FCW + 3)}]; set b [expr {$rx1 - 4}] } else { set a [expr {$x0 + $k * $half + 6 + 25 * $u}]; set b [expr {$x0 + ($k + 1) * $half - 8}] }
                fstack $c $list $a $b $ret 1
            }
        }
    }
    foreach r $::frows {
        dict for {kind e} [dict get $r edges] {
            lassign $e x0 w
            if {$kind eq "dock"} continue
            set name [dict get {dock DOCK bench BENCHES gate GATE ci CI ship SHIPPING} $kind]
            fsign $c [expr {$x0 + 10}] [expr {[dict get $r sill] + 6}] $name
        }
    }
    # The pointers: hover cards for the machines, the workers, and the office.
    foreach who {W M L} {
        if {[info exists ::fwk($who)]} {
            dict set ::fwk($who) d0 [dict get $::fwk($who) d]
            dict set ::fwk($who) mode [fwmode $who]
            fhoverbind $c wk$who worker $who
            fhoverbind $c bub$who worker $who
        }
    }
    # The bubbles: the item in work of each session, over its head.
    foreach who {W M L} {
        set st [fstatus $who]
        set home [expr {$who eq "L" ? "gate" : "bench"}]
        foreach r $::frows { if {[dict exists $r edges $home]} { set rr $r } }
        if {$st eq "qa" && [info exists ::fqa($who)]} {
            # At the shipping bay: the bubble over the spot of the QA pass.
            lassign $::fqa($who) bx0 bx1 rq
            set ::fbub($who) [list $bx0 $bx1 [expr {[dict get $rq head] - 12}] [expr {[dict get $rq sill] + 34}]]
            fbubbleof $who work [fnow $who]
            continue
        }
        if {$who eq "L"} {
            lassign [dict get $rr edges gate] x0 ww
            set bx0 [expr {$x0 + 8}]
            set bx1 [expr {$x0 + $ww - 8}]
        } else {
            lassign [dict get $rr edges bench] x0 ww
            set half [expr {$ww / 2.0}]
            set bx0 [expr {$x0 + ($who eq "M" ? $half : 0) + 8}]
            set bx1 [expr {$bx0 + $half - 16}]
        }
        if {$st eq "off"} {
            # Stopped for the day: a note card where the bubble would be.
            fnote $c $who $bx0 $bx1 [expr {[dict get $rr head] - 12}] [expr {[dict get $rr sill] + 34}]
            continue
        }
        if {![info exists ::fwk($who)]} continue
        set by1 [expr {[dict get $rr head] - 12}]
        # The bubble of the coordinator stays over the plates of the gates.
        # With more than one gate, the gauge of the coordinator is at its right.
        if {$who eq "L" && [llength $::fgates] > 1} { set bx1 [expr {$bx1 - 84}] }
        if {$who eq "L" && $::fplatetop ne ""} { set by1 [expr {max([dict get $rr sill] + 80, min($by1, $::fplatetop - 4))}] }
        set ::fbub($who) [list $bx0 $bx1 $by1 [expr {[dict get $rr sill] + 34}]]
        fbubbleof $who work [fnow $who]
    }
    if {$::fx ne ""} fxcreate
    foreach who {W M L} { fpose $who }
    foreach t {gauge ram ramhead pressbody} { fhoverbind $c $t press $::fgatemain }
    for {set k 0} {$k < [llength $::fgates]} {incr k} { if {$k != $::fgatemain} { fhoverbind $c pressbody$k press $k } }
    foreach t {scan tunnel} { fhoverbind $c $t ci 0 }
    fhoverbind $c shipbox ship 0
    fhoverbind $c plane ship 0
    foreach t {tarmac windsock apronlight} { fhoverbind $c $t tarmac 0 }
    fhoverbind $c office office 0
    fhoverbind $c docksign dock 0
    fhoverbind $c shift shift 0
    foreach cell $::fbcells { fhoverbind $c bd-[lindex $cell 0] board [lindex $cell 0] }
    fhoverbind $c skyband sky 0
    fhoverbind $c sun sky 0
    foreach k [array names ::fcrate] { fhoverbind $c c$k crate $k }
    # The top bar, and the lines under the scene: the crate you clicked and the talk.
    fhud $c $W $f $hud
    set fy0 [dict get [lindex $::frows end] fy]
    set ty [expr {$H - $foot + 8}]
    set ::fhint [expr {$W >= 600 && !$::SHARE ? "Click a crate for its pull request, or the office for the questions." : "Click a crate for its pull request."}]
    set ::finfopos [list 14 $ty [expr {$W - 28}]]
    finfoshow
    set k 0
    foreach m [lrange [lreverse $::ftalk] 0 1] {
        set y [expr {$ty + 18 + $k * 17}]
        set x 14
        if {[fget $m kind] eq "file"} {
            fr $c $x [expr {$y + 2}] [expr {$x + 8}] [expr {$y + 13}] $FI(paper)
            fr $c [expr {$x + 2}] [expr {$y + 5}] [expr {$x + 6}] [expr {$y + 6}] $FI(dim)
            fr $c [expr {$x + 2}] [expr {$y + 8}] [expr {$x + 6}] [expr {$y + 9}] $FI(dim)
        } else {
            $c create oval [expr {$x + 1}] [expr {$y + 5}] [expr {$x + 7}] [expr {$y + 11}] -width 0 -fill $FI(gold)
        }
        set to [fget $m to]
        set line "[fget $m at_et]  [fwho [fget $m from]] → [expr {$to eq "all" ? "all" : [fwho $to]}]:  [fget $m text]"
        $c create text [expr {$x + 14}] $y -anchor nw -text [fshort $line [expr {int(($W - 40) / 7.6)}]] -font FS -fill [expr {$k ? $FI(dim) : $FI(text)}]
        incr k
    }
    # The pool of particles, over the scene.
    for {set k 0} {$k < 28} {incr k} { $c create rectangle -9 -9 -8 -8 -width 0 -fill $FI(gold) -tags [list part p$k]; set ::fpcolor($k) $FI(gold) }
    set ::fparts {}
    set ::fpshown 0
    $c raise bub
    $c raise card
    # The sounds of real events: a new question. A first drawing is silent.
    set q [openq]
    if {$::fready && $q > $::fqopen && $::fqopen >= 0} { fsfx letter x 0.05 }
    # A short motif when a worker starts a new item (not on the first drawing).
    foreach who {W M L} {
        set item [fnow $who]
        if {$::fready && $item ne "" && [info exists ::fitem($who)] && $::fitem($who) ne $item && [fstatus $who] ne "off" && [info exists ::fwk($who)]} {
            fsfx start who $who x [fpan [dict get $::fwk($who) x]]
        }
        set ::fitem($who) $item
    }
    set ::fqopen $q
    set ::fready 1
    # The large burn-down chart, when it is open, over all of the scene.
    # The helpers stand in front of the next station.
    $c raise helper
    fburnbig draw
    fsnaptext $c
    $c configure -scrollregion [list 0 0 $W $H]
    floorgo
}
bind $FC <Configure> { after cancel floordraw; after 60 floordraw }
# Tab and Shift-Tab move the focus through the sound panel; Escape leaves it.
bind $FC <Tab> { fpfocusstep 1; break }
bind $FC <Shift-Tab> { fpfocusstep -1; break }
catch { bind $FC <ISO_Left_Tab> { fpfocusstep -1; break } }
bind $FC <Escape> { if {$::fpfocus >= 0} { set ::fpfocus -1; fsoundbtnre } }
bind $FC <ButtonPress-1> { set ::fdrag [list %y 0] }
bind $FC <B1-Motion> { floordrag %y }
bind $FC <ButtonRelease-1> { unset -nocomplain ::fdrag }

# Each text of the scene on whole pixels: a text at a half pixel is soft,
# and two texts of one row at 10.4 and 10.6 do not share a baseline.
proc fsnaptext {c} {
    foreach id [$c find all] {
        if {[$c type $id] ne "text"} continue
        set xy [$c coords $id]
        if {[llength $xy] != 2} continue
        lassign $xy x y
        set rx [expr {round($x)}]
        set ry [expr {round($y)}]
        if {$rx != $x || $ry != $y} { $c coords $id $rx $ry }
    }
}

# ---- app/motion.tcl ----
# SPDX-License-Identifier: MIT
#
# The motion of the floor: the loop of ztk::game for the fast motion, a
# timer for the slow world, the world step, the weather, and the minute.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the motion. Two parts move the floor, only while the Floor tab shows.
#   The world (the belts, the poses, the lamps, the clouds, the schedule
#   of the air traffic) moves in whole steps of 0.1 s: each step moves an
#   item by a whole pixel or to the next pose, so this slow motion is
#   regular at ten steps a second. With all three seats off it takes one
#   step a second.
#   The fast motion (a plane in the windows, a crate on its way, a worker
#   who carries or walks home, an exchange of talk, the departure, rain)
#   moves from the time of each frame, at the rate of the display. The
#   frames of ztk::game drive it (a fixed step of 1/60 s, a loop with no
#   pause on a loss of focus); the loop runs only while a fast motion is
#   on, and stops after the last one. Then the world goes on with an
#   `after` timer of 0.1 s (1 s when all are off).
# A hidden page stops all of it: the frames of the page stop, and the
# engine pauses its loop; <<GameResume>> starts it again. A loss of
# focus never stops it.
set ::fticking 0
set ::frun ""
set ::fclockacc 0.0
set ::fxacc 0.0
set ::frainy 0.0
set ::frainx 0.0
set ::fstale 0
set ::fdarkpaint -99
set ::fsig ""
set ::fgame [expr {[llength [info commands ::ztk::game]] > 0}]
if {$::fgame} { bind . <<GameResume>> { ztk::game resume } }
# The random numbers of the motion: the seeded generator of the engine.
proc frand {} {
    if {$::fgame} { return [ztk::game random] }
    expr {rand()}
}
proc ffastwant {} {
    expr {$::fair ne "" || [llength $::fslides] || [array size ::fcarry] || [array size ::fhoming] ||
        $::fx ne "" || [llength $::fxq] || $::fxgap > 0 || [info exists ::fhero] ||
        ([info exists ::WX] && [dict get $::WX kind] in {rain storm})}
}
proc fslowms {} { expr {$::fquiet ? 1000 : 100} }
proc floorgo {} {
    if {![floorshown]} return
    if {[ffastwant]} { ffaston; return }
    if {$::frun eq ""} { set ::frun slow; set ::fticking 1; after [fslowms] floorslow }
}
proc floorslow {} {
    if {$::frun ne "slow"} return
    if {![floorshown]} { set ::frun ""; set ::fticking 0; $::FC delete card; return }
    fworld
    if {[ffastwant]} { ffaston; return }
    after [fslowms] floorslow
}
proc ffaston {} {
    if {$::frun eq "fast"} return
    set ::frun fast
    set ::fticking 1
    set ::fclockacc 0.0
    set ::fxacc 0.0
    if {$::fgame} { ztk::game loop -update fstep -rate 60 -maxsteps 4 -pauseonblur 0 } else { after 16 ffallback }
}
# Without ztk::game (an older build): a timer of 16 ms with a fixed step.
proc ffallback {} {
    if {$::frun ne "fast"} return
    fstep 0.016
    if {$::frun eq "fast"} { after 16 ffallback }
}
proc ffastoff {} {
    set ::frun ""
    set ::fticking 0
    if {$::fgame} { catch { ztk::game stop } }
    if {[floorshown]} { set ::frun slow; set ::fticking 1; after [fslowms] floorslow }
}
# One frame of the fast loop: dt seconds since the last one.
proc fstep {dt} {
    if {$::frun ne "fast"} return
    if {![floorshown]} {
        set ::frun ""
        set ::fticking 0
        if {$::fgame} { catch { ztk::game stop } }
        $::FC delete card
        return
    }
    set ws [expr {$::fquiet ? 1.0 : 0.1}]
    set ::fclockacc [expr {$::fclockacc + $dt}]
    while {$::fclockacc >= $ws} {
        set ::fclockacc [expr {$::fclockacc - $ws}]
        fworld
    }
    # The exchanges keep their frames of thirty a second.
    if {$::fx ne "" || [llength $::fxq] || $::fxgap > 0} {
        set ::fxacc [expr {$::fxacc + $dt}]
        while {$::fxacc >= 0.0333} {
            set ::fxacc [expr {$::fxacc - 0.0333}]
            if {!$::fxmanual} { if {[catch fxstep err]} { puts "floor: $err" } }
        }
    } else {
        set ::fxacc 0.0
    }
    if {[catch {fmotion $dt} err]} { puts "floor: $err" }
    if {![ffastwant]} { ffastoff }
}
# One step of the world (0.1 s).
proc fworld {} {
    incr ::fphase
    if {[catch floorstep err]} { puts "floor: $err" }
}
# The fast motion at the time of this frame.
proc fmotion {dt} {
    # A plane in the windows: ten steps of its pass in a second.
    if {$::fair ne ""} {
        dict set ::fair t [expr {[dict get $::fair t] + 10.0 * $dt}]
        if {[dict get $::fair t] >= [dict get $::fair n]} { fairend } else { fairrender }
    }
    if {[llength $::fslides]} { fslidestep [expr {10.0 * $dt}] }
    if {[array size ::fhoming]} { fhomestep [expr {10.0 * $dt}] }
    if {[info exists ::fhero] && !$::fxmanual} { fherostep [expr {30.0 * $dt}] }
    if {[info exists ::WX] && [dict get $::WX kind] in {rain storm}} { frainstep $dt }
    foreach who [array names ::fcarry] { fpose $who }
    foreach who [array names ::fhoming] { fpose $who }
}
# The crates on their way to a new stage: dk steps of the path (ten in a second).
proc fslidestep {dk} {
    set c $::FC
    set next {}
    foreach s $::fslides {
        lassign $s tag key tx ty
        if {![info exists ::fslide($key)]} continue
        lassign $::fslide($key) pts len k n from to cw sA sB
        set k [expr {$k + $dk}]
        set ::fslide($key) [list $pts $len $k $n $from $to $cw $sA $sB]
        lassign [fslideat $key] nx ny
        lassign $::fslidecur($key) cx cy
        $c move $tag [expr {$nx - $cx}] [expr {$ny - $cy}]
        set ::fslidecur($key) [list $nx $ny]
        fcarrystep $tag $key $nx $ny
        # The author pushes the crate off the bench, or takes it back.
        set p ""
        foreach {ii pp} [array get ::fcrate] { if {"c$ii" eq $tag} { set p $pp } }
        set who [fget $p who]
        if {[info exists ::fwk($who)] && $who ne "L" && [fstatus $who] eq "work" && ($from in {bench back} || $to eq "bench")} {
            if {[dict get $::fwk($who) mode] in {work idle push}} { dict set ::fwk($who) mode [expr {$k < $n * 0.4 ? "push" : [fwmode $who]}]; fpose $who }
        }
        if {$k >= $n + 2} {
            if {$cw ne "" && [info exists ::fcarry0($cw)]} { unset -nocomplain ::fcarry($cw) ::fcarry0($cw); dict set ::fwk($cw) mode [fwmode $cw]; set ::fhoming($cw) 1 }
            unset ::fslide($key)
            if {$to eq "shipped" && [info exists ::fshipbox]} {
                lassign $::fshipbox bx by
                fburst $nx [expr {$ny + 4}] 10 $::FI(gold) 0.8
                if {[fstatus $who] ne "off"} { fsfx ship who $who x [fpan $nx] }
            }
            if {$to eq "gate"} { set ::fstampwant 1 }
            # A soft thunk where the crate lands.
            if {$to in {gate ci bench back} && ($who eq "" || [fstatus $who] ne "off")} { fsfx thunk who $who x [fpan $nx] }
            continue
        }
        lappend next $s
    }
    set ::fslides $next
}
# A worker walks back home after a carry: f steps of the walk (ten in a second).
proc fhomestep {f} {
    foreach who [array names ::fhoming] {
        if {[info exists ::fcarry($who)] || ![info exists ::fwk($who)]} continue
        set u [dict get $::fwk($who) u]
        set x [dict get $::fwk($who) x]
        # The walk home stops short of another worker in the way.
        set home [floor::model::keepClear $x [dict get $::fwk($who) home] [fothers $who] [expr {22 * $u}]]
        set lim [expr {4 * $u * $f}]
        set step [expr {max(-$lim, min($lim, $home - $x))}]
        dict set ::fwk($who) x [expr {$x + $step}]
        # The leg swing has an amplitude of 2.4 units: one radian of the
        # stride for each 2.4 units of the way.
        dict set ::fwk($who) stride [expr {[dict get $::fwk($who) stride] + abs($step) / ($u * 2.4)}]
        dict set ::fwk($who) d [expr {abs($step) > 0.05 ? ($step < 0 ? -1 : 1) : [dict get $::fwk($who) d0]}]
        dict set ::fwk($who) walk [expr {abs($home - $x - $step) > 0.5}]
        if {abs($home - $x - $step) <= 0.5} { unset ::fhoming($who); dict set ::fwk($who) walk 0 }
    }
}
# Rain falls at 100 pixels a second: the drops move from the time, and
# jump back up by 30 pixels (the gap of the pattern), so they never end.
proc frainstep {dt} {
    set vx [dict get $::WX vx]
    set dx [expr {max(-6, min(6, $vx * 0.25)) * 10 / 12.0}]
    set my [expr {100.0 * $dt}]
    set mx [expr {$dx * 10.0 * $dt}]
    set ::frainy [expr {$::frainy + $my}]
    set ::frainx [expr {$::frainx + $mx}]
    if {$::frainy >= 30} {
        $::FC move wxrain [expr {$mx - $::frainx}] [expr {$my - 30}]
        set ::frainy [expr {$::frainy - 30}]
        set ::frainx 0.0
    } else {
        $::FC move wxrain $mx $my
    }
}
# The data that the floor shows, with no time in it: the same signature
# means no new drawing.
proc fsignature {} {
    set f $::FLOOR
    if {[catch {dict remove $f now now_et sky} f]} { set f $::FLOOR }
    list $f $::QUEUE [openq] $::TITLE $::SEATS $::REPOS
}
proc ffloorrefresh {} {
    if {![floorshown]} { set ::fstale 1; return }
    if {[fsignature] eq $::fsig && !$::fstale} { fhudupdate; return }
    floordraw
}
# The top bar again, with the time of now: a few items, no full drawing.
proc fhudupdate {} {
    set W [winfo width $::FC]
    if {$W < 200} { set W 780 }
    $::FC delete shift
    fhud $::FC $W $::FLOOR $::fhudh
}

proc floorstep {} {
    set c $::FC
    # The large burn-down chart stays over the items that move.
    if {$::fburnopen} { $c raise burnbig; $c raise card }
    # When all three are off the floor is quiet: the belts stand still, and
    # only the night light by the office breathes.
    if {$::fquiet && [info exists ::fnight]} { fglowset $c nightlight $::FI(gold) $::fnight [expr {0.75 + 0.25 * sin($::fphase * 0.7)}] }
    # With one worker or none on the floor, the machines rest: only the
    # work of that worker, the sky, and the weather move.
    if {!$::fcalm} {
        if {$::fphase % $::fsp == 0} { $c move roll [expr {1 - $::fsp}] 0; $c move rroll [expr {$::fsp - 1}] 0 } else { $c move roll 1 0; $c move rroll -1 0 }
        foreach {i base} $::fci {
            if {![info exists ::fcix($i)]} continue
            set x [expr {$::fcix0 + fmod($base + $::fphase * 0.6, $::fcispan)}]
            $c move c$i [expr {$x - $::fcix($i)}] 0
            set ::fcix($i) $x
        }
    }
    foreach who {W M L} {
        if {[info exists ::fwk($who)]} {
            set nod [dict get $::fwk($who) nod]
            if {$nod > 0} { dict set ::fwk($who) nod [expr {$nod - 1}] }
        }
    }
    if {!$::fquiet} { fpress }
    foreach who {W M L} { fpose $who }
    fworksounds
    # The flip board turns its rotating line every eight seconds.
    if {$::fphase % 80 == 0 && [llength $::fbcells]} { incr ::fbrot; incr ::fbstat; fboardset 1 }
    if {!$::fcalm} { fscan }
    # The lamps flicker a little, and a red signal pulses.
    if {$::fcalm} {
    } elseif {[info exists ::fflick]} {
        lassign $::fflick tag base
        fglowset $c $tag $::FI(gold) $base 1.0
        unset ::fflick
    } elseif {[llength $::flamps] && [frand] < 0.07} {
        set ::fflick [lindex $::flamps [expr {int([frand] * [llength $::flamps])}]]
        lassign $::fflick tag base
        fglowset $c $tag $::FI(gold) $base 0.82
    }
    foreach s $::fpulse {
        lassign $s tag col base
        fglowset $c $tag $col $base [expr {0.7 + 0.3 * sin($::fphase * 0.3)}]
    }
    # The plane: while the release publishes, the props spin and the beacon blinks.
    if {!$::fquiet && [info exists ::fplaneat] && [lindex $::fplaneat 3] eq "publishing"} { fplanespin }
    fwxstep
    fairstep
    fparticles
}
proc fwxstep {} {
    # The weather moves: clouds drift with the wind, rain and snow fall, a
    # drop runs down a pane, and in a storm a rare soft flash lights the sky.
    if {![info exists ::WX]} return
    set c $::FC
    set ph $::fphase
    set vx [dict get $::WX vx]
    set W [winfo width $c]
    if {$W < 200} { set W 780 }
    $c move wxcloud [expr {$vx * 0.03}] 0
    if {$ph % 20 == 0} {
        foreach id [$c find withtag wxcloud] {
            foreach t [$c gettags $id] { if {[string match wxc* $t] && $t ne "wxcloud"} { set ct($t) 1 } }
        }
        foreach t [array names ct] {
            lassign [$c bbox $t] a b r d
            if {$a eq ""} continue
            if {$a > $W + 4} { $c move $t [expr {-($W + ($r - $a) + 8)}] 0 } elseif {$r < -4} { $c move $t [expr {$W + ($r - $a) + 8}] 0 }
        }
    }
    switch -- [dict get $::WX kind] {
        rain - storm {
            set sl [expr {max(-6, min(6, $vx * 0.25))}]
            set dx [expr {$sl * 10 / 12.0}]
            if {$ph % 60 == 0} { $c move wxdrop 0 -30 } else { $c move wxdrop 0 0.5 }
        }
        snow {
            set dx [expr {max(-0.8, min(0.8, $vx * 0.02))}]
            if {$ph % 30 == 0} { $c move wxsnow [expr {-29 * $dx}] -29 } else { $c move wxsnow $dx 1 }
        }
    }
    if {[dict get $::WX kind] eq "storm"} {
        if {![info exists ::wxflash]} { set ::wxflash [expr {$ph + 200 + int([frand] * 200)}] }
        if {$ph == $::wxflash} {
            foreach {id col} $::fskyids { $c itemconfigure $id -fill [fmix $col #cfc8e6 0.3] }
        } elseif {$ph == $::wxflash + 1} {
            foreach {id col} $::fskyids { $c itemconfigure $id -fill $col }
            set ::wxflash [expr {$ph + 200 + int([frand] * 200)}]
        } elseif {$ph > $::wxflash + 1} {
            set ::wxflash [expr {$ph + 200 + int([frand] * 200)}]
        }
    }
}
# The page calls this each minute with the time, for the shift bar.
proc floornow {sec label {sky ""}} {
    # The page calls this each minute with the time and the sky, so the sun moves.
    if {![string is integer -strict $sec]} return
    if {[catch {dict size $::FLOOR}]} { set ::FLOOR {} }
    if {![catch {dict size $sky}] && [string is double -strict [fget $sky elev]]} { dict set ::FLOOR sky $sky }
    set qe [fget [fget $::FLOOR shift] qa_end_s 0]
    set old [fget $::FLOOR now 0]
    dict set ::FLOOR now $sec
    dict set ::FLOOR now_et $label
    # A full drawing only when the light of the sky moved enough to show,
    # or the state of the release changed; else only the top bar.
    if {![floorshown]} { set ::fstale 1; return }
    if {abs([fdark $::FLOOR] - $::fdarkpaint) >= 0.04 || [frelstate $::FLOOR] ne $::fplanestate} { floordraw; return }
    fhudupdate
}

# ---- app/draw-board.tcl ----
# SPDX-License-Identifier: MIT
#
# The flip board on the wall over the windows: its drawing and the flips
# of its flaps. The rows are pure (app/board.tcl).
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# ---- the flip board: a split-flap display on the wall over the windows.
# A dark housing holds rows of cream flaps; each flap shows one letter and
# has a hinge line across its middle. A small lamp starts each value.
# When a value changes, each changed flap steps through some letters of
# the drum between its old and its new letter (at most five steps), the
# flaps start one frame apart from left to right, and each step shows the
# falling leaf for one frame. The steps run at thirty frames a second only
# while a flap moves; then the board is still. With reduced motion a value
# just changes. All the values come from ::FLOOR; each text is plain text.
array set ::fbshown {}
set ::fbflip {}
set ::fbticking 0
set ::fbt 0
set ::fbrot 0
set ::fbstat 0
set ::fbcells {}
set ::fbrotreq ""
set ::fboardy {0 0}
# The height of the strip of the board: three rows wide, two rows narrow.
interp alias {} fboardh {} floor::layout::boardHeight
interp alias {} fbpad {} floor::board::pad
proc fboard {c W y0 y1} {
    global FI P
    set ::fbcells {}
    set ::fbflip {}
    set ::fbticking 0
    set wide [expr {$W >= 760}]
    set pitch 13
    set fh 20
    set rowh 24
    set pad 12
    if {$wide} {
        set rows [list {merged "MERGED TODAY" 3 open "OPEN PRS" 3 gate "IN THE GATE" 3} {ci "CI" 7 release "NEXT RELEASE" 18 issues "ISSUES OPEN" 3} {rot "" 0}]
    } else {
        set rows [list {stat "" 0} {rot "" 0}]
    }
    set bw 0
    foreach r $rows {
        set w 0
        foreach {k lab n} $r { if {$n} { set w [expr {$w + 10 + ($lab ne "" ? [font measure FS $lab] + 6 : 0) + $n * $pitch + 20}] } }
        set bw [expr {max($bw, $w - 20)}]
    }
    set bw [expr {$wide ? min($W - 24, $bw + 2 * $pad) : $W - 24}]
    set bx0 [expr {round(($W - $bw) / 2.0)}]
    set bx1 [expr {$bx0 + $bw}]
    set bh [expr {[llength $rows] * $rowh + 12}]
    set by0 [expr {round(($y0 + $y1 - $bh) / 2.0) + 2}]
    set by1 [expr {$by0 + $bh}]
    # The wall, a ledge over the windows, two rods, and the housing.
    fr $c 0 $y0 $W $y1 $P(wall) board
    fr $c 0 [expr {$y1 - 4}] $W $y1 [fmix $P(pier) $P(shade) 0.4] board
    foreach x [list [expr {$bx0 + 30}] [expr {$bx1 - 30}]] {
        fr $c [expr {$x - 1}] $y0 [expr {$x + 1}] $by0 $P(shade) board
    }
    set house #1c1724
    fr $c [expr {$bx0 - 3}] [expr {$by0 - 3}] [expr {$bx1 + 3}] [expr {$by1 + 3}] [fmix $house $P(edge) 0.35] board
    fr $c $bx0 $by0 $bx1 $by1 $house board
    fr $c $bx0 $by0 $bx1 [expr {$by0 + 2}] [fmix $house $FI(paper) 0.12] board
    set nfill [expr {int(($bw - 2 * $pad - 10) / $pitch)}]
    set y [expr {$by0 + 6}]
    set flap #efe2c2
    set ink #2a2030
    foreach r $rows {
        set x [expr {$bx0 + $pad}]
        foreach {k lab n} $r {
            if {!$n} { set n [expr {min(44, $nfill)}] }
            set t [list board bd-$k]
            $c create oval $x [expr {$y + 7}] [expr {$x + 6}] [expr {$y + 13}] -width 0 -fill $FI(lampoff) -tags [concat $t bdl-$k]
            set x [expr {$x + 10}]
            if {$lab ne ""} {
                $c create text $x [expr {$y + 3}] -anchor nw -text $lab -font FS -fill $FI(text) -tags $t
                set x [expr {$x + [font measure FS $lab] + 6}]
            }
            set fx $x
            for {set i 0} {$i < $n} {incr i} {
                set a [expr {$fx + $i * $pitch}]
                $c create rectangle $a $y [expr {$a + $pitch - 1}] [expr {$y + $fh}] -width 0 -fill $flap -tags $t
                $c create text [expr {$a + ($pitch - 1) / 2.0}] [expr {$y + $fh / 2.0 + 1}] -anchor center -text " " -font FM -fill $ink -tags [concat $t flt-$k-$i]
                $c create rectangle -20 -20 -19 -19 -width 0 -fill [fmix $flap $ink 0.22] -tags [concat $t fll-$k-$i]
            }
            $c create line $fx [expr {$y + $fh / 2}] [expr {$fx + $n * $pitch}] [expr {$y + $fh / 2}] -fill [fmix $flap $ink 0.22] -tags $t
            lappend ::fbcells [list $k $n $fx $y]
            $c bind bd-$k <Button-1> [list fboardclick $k]
            set x [expr {$fx + $n * $pitch + 20}]
        }
        incr y $rowh
    }
    set ::fbbox [list $bx0 $by0 $bx1 $by1]
}
# The values of the board, from ::FLOOR.
proc fboardvals {} {
    # The values of the board from the data of now.
    floor::board::values $::FLOOR [ftitle]
}
# A path of letters from one flap letter to the next: at most five steps
# around the drum, the last one the new letter.
proc fbpath {a b} {
    # The letters of a flap from a to b, with a seeded count of steps.
    floor::board::path $a $b [frand]
}
proc fbdraw {k s} {
    set n [string length $s]
    for {set i 0} {$i < $n} {incr i} { $::FC itemconfigure flt-$k-$i -text [string index $s $i] }
}
# Sets the board to the values of now. With anim, the changed flaps flip.
proc fboardset {anim} {
    if {![llength $::fbcells] || ![winfo exists $::FC]} return
    set v [fboardvals]
    set rl [dict get $v rotlist]
    set rot [lindex $rl [expr {$::fbrot % [llength $rl]}]]
    dict set v rot [lindex $rot 0]
    set ::fbrotreq [lindex $rot 1]
    set sl [dict get $v statlist]
    dict set v stat [lindex $sl [expr {$::fbstat % [llength $sl]}]]
    set anim [expr {$anim && !$::REDUCED && [floorshown]}]
    set changed 0
    set xs 0
    foreach cell $::fbcells {
        lassign $cell k n fx fy
        set val [dict get $v $k]
        # A long name of a release drops its time, so the name stays whole.
        if {$k eq "release" && [string length $val] > $n} { set val [dict get $v release_short] }
        set new [fbpad [string toupper $val] $n]
        set old [expr {[info exists ::fbshown($k)] ? [fbpad $::fbshown($k) $n] : [string repeat " " $n]}]
        set ::fbshown($k) $new
        if {$new eq $old || !$anim} { fbdraw $k $new; continue }
        fbdraw $k $old
        for {set i 0} {$i < $n} {incr i} {
            set a [string index $old $i]
            set b [string index $new $i]
            if {$a eq $b} continue
            lappend ::fbflip [list $k $i [expr {$::fbt + 1 + $i}] [fbpath $a $b] $fx $fy]
            incr changed
        }
        set xs $fx
    }
    fbstatus
    if {$changed} {
        lassign $::fbbox bx0 by0 bx1 by1
        # A quiet floor (all off) makes no clack.
        if {!$::fquiet} { fsfx flap n [expr {min(16, $changed)}] x [fpan [expr {($bx0 + $bx1) / 2.0}]] }
        fbgo
    }
}
# The lamps of the cells: the color of CI, amber for a busy gate, the
# state of the release; the others glow a dim gold.
proc fbstatus {} {
    global FI
    set f $::FLOOR
    foreach cell $::fbcells {
        set k [lindex $cell 0]
        set col [fmix $FI(gold) $FI(lampoff) 0.5]
        switch -- $k {
            ci { set l [fget [fget $f lamps] ci]; set col [expr {$l eq "green" ? $FI(green) : ($l eq "amber" ? $FI(flame) : ($l eq "red" ? $FI(redhi) : $FI(lampoff)))}] }
            gate { if {[string trim $::fbshown(gate)] ni {"" 0}} { set col $FI(flame) } }
            release { set col [expr {[frelstate $f] eq "publishing" ? $FI(flame) : ($::fbshown(release) eq "" ? $FI(lampoff) : $FI(gold))}] }
        }
        $::FC itemconfigure bdl-$k -fill $col
    }
}
proc fbgo {} {
    if {$::fbticking || ![llength $::fbflip]} return
    set ::fbticking 1
    after 33 fbtick
}
proc fbtick {} {
    set ::fbticking 0
    if {![winfo exists $::FC]} return
    set c $::FC
    set done [expr {![floorshown]}]
    incr ::fbt
    set next {}
    foreach fl $::fbflip {
        lassign $fl k i start steps fx fy
        set e [expr {$::fbt - $start}]
        set ax [expr {$fx + $i * 13}]
        if {!$done && $e < 0} { lappend next $fl; continue }
        set s [expr {$e / 2}]
        if {$done || $s >= [llength $steps]} {
            $c itemconfigure flt-$k-$i -text [lindex $steps end]
            $c coords fll-$k-$i -20 -20 -19 -19
            continue
        }
        if {$e % 2 == 0} {
            # The leaf falls: the new letter under it, the old top over it.
            $c itemconfigure flt-$k-$i -text [lindex $steps $s]
            $c coords fll-$k-$i $ax $fy [expr {$ax + 12}] [expr {$fy + 10}]
        } else {
            $c coords fll-$k-$i $ax [expr {$fy + 8}] [expr {$ax + 12}] [expr {$fy + 11}]
        }
        lappend next $fl
    }
    set ::fbflip $next
    if {[llength $next]} { set ::fbticking 1; after 33 fbtick }
}
proc fboardclick {k} {
    switch -- $k {
        merged - open - gate - stat { if {!$::SHARE} { .nb select .nb.p } }
        release - issues { floormilestone }
        rot { if {[llength $::fbrotreq] == 3} { fopenreq {*}$::fbrotreq } }
    }
}
proc fboardcard {k} {
    set L {}
    set ms [expr {![catch {dict size [fget $::FLOOR milestones]} n] && $n > 0}]
    switch -- $k {
        merged {
            set num [floor::model::numbers $::FLOOR]
            lappend L [list "Merged today" FBB] [list "[dict get $num merged] pull requests merged today." FB]
            dict for {r n} [dict get $num by_repo] { lappend L [list "$r: $n" FB] }
        }
        open { lappend L [list "Open pull requests" FBB] [list "On the benches, in the gate, or back at a bench." FB] }
        gate { lappend L [list "In the gate" FBB] [list "The pull requests in the test tree now. The lamp is amber while the gate holds some." FB] }
        ci { lappend L [list "CI of main" FBB] [list "GREEN: passed. RUNNING: a run is in work. RED: it failed. IDLE: no run." FB] }
        release { lappend L [list "Next release" FBB] [list "The name of the release and the time the plane leaves (the end of QA)." FB] }
        issues { lappend L [list "Issues open" FBB] [list "The issues of the milestone of today: [floor::model::issueText [floor::model::numbers $::FLOOR]]." FB] }
        burn {
            set b [fget $::FLOOR burn]
            set f [floor::burn::forecast $b [floor::model::clock $::FLOOR]]
            lappend L [list "Burn-down of the day" FBB] [list [dict get $f text] FB]
            set ss [floor::burn::samples $b]
            if {[llength $ss]} {
                set s [lindex $ss end]
                lappend L [list "[dict get $s open] open, [dict get $s closed] closed, [dict get $s merged] PRs merged" FS]
            }
            if {[dict get $f rate] ne ""} { lappend L [list "pace: [dict get $f rate] issues each hour, over the last hours" FS] }
            # The open issues with no estimate are not in the open work.
            set ne [fget $b no_estimate]
            set k [fget $ne count 0]
            if {[dict exists $f work_min] && [string is integer -strict $k] && $k > 0} {
                set names [lmap e [fget $ne list] { expr {"[fget $e repo] [fget $e n]"} }]
                lappend L [list "[expr {$k == 1 ? "1 open issue has" : "$k open issues have"}] no estimate: [join $names {, }][expr {$k > [llength $names] ? ", and more" : ""}]" FS]
            }
            lappend L [list "thick: open  ·  thin: scope  ·  dashed: ideal  ·  dotted: forecast" FS]
            if {[dict get $f state] eq "cut"} {
                set cand [fget $b candidates]
                if {![catch {llength $cand} k] && $k > 0} {
                    lappend L [list "Open issues with no PR, to move to the next milestone (the owner decides):" FB]
                    foreach e [lrange $cand 0 7] { lappend L [list "[fget $e repo] [fget $e n]  [plain [fget $e t]]" FS] }
                    if {$k > 8} { lappend L [list "and [expr {$k - 8}] more" FS] }
                }
            }
        }
        stat { lappend L [list "The numbers of the floor" FBB] [list "Merged today, open PRs, in the gate, CI, the next release, and the issues open, one after the other." FB] }
        rot { lappend L [list "The turning line" FBB] [list "Every eight seconds: the last shipped PR, the weather, the sun, and the rows of the data." FB] }
    }
    if {$k in {merged open gate stat} && !$::SHARE} { lappend L [list "click for the list of pull requests" hint] }
    if {$k in {release issues} && $ms} { lappend L [list "click for the milestone" hint] }
    if {$k eq "rot" && [llength $::fbrotreq] == 3} { lappend L [list "click to open the pull request" hint] }
    return $L
}

# ---- the burn-down chart: a framed paper chart on the wall beside the
# board, when the data has the key burn and the wall has room. The x axis
# is the day, from the start of work to the end of QA, with a mark at the
# end of work. Lines: the scope (thin), the ideal line (dashed), the open
# issues (thick), and the forecast at the pace of the last hours (dotted,
# in the color of the state). The state is also a word and a mark, and
# the app gives its sentence to the page for a screen reader.
set ::fburntext ""
proc fburn {c W} {
    global FI P
    set b [fget $::FLOOR burn]
    if {[catch {dict size $b} n] || $n == 0} { fburnsay ""; return }
    set f [floor::burn::forecast $b [floor::model::clock $::FLOOR]]
    fburnsay [dict get $f text]
    lassign $::fbbox bx0 by0 bx1 by1
    lassign $::fboardy y0 y1
    set x0 [expr {$bx1 + 18}]
    set x1 [expr {min($W - 14, $x0 + 380)}]
    if {$x1 - $x0 < 150} {
        set x1 [expr {$bx0 - 18}]
        set x0 [expr {max(14, $x1 - 380)}]
        if {$x1 - $x0 < 150} return
    }
    set cy0 [expr {$y0 + 5}]
    set cy1 [expr {$y1 - 8}]
    if {$cy1 - $cy0 < 60} return
    set st [dict get $f state]
    set bg $FI([dict get {on_pace greenhi at_risk gold cut redhi none steelhi} $st])
    set fc $FI([dict get {on_pace greensh at_risk flame cut redsh none steel} $st])
    set ink $FI(paperink)
    # The frame, the paper, and the words of the state.
    fr $c [expr {$x0 - 3}] [expr {$cy0 - 3}] [expr {$x1 + 3}] [expr {$cy1 + 3}] $FI(woodsh) burn
    fr $c [expr {$x0 - 2}] [expr {$cy0 - 2}] [expr {$x1 + 2}] [expr {$cy1 + 2}] $FI(wood) burn
    fr $c $x0 $cy0 $x1 $cy1 $FI(paper) burn
    $c create text [expr {$x0 + 6}] [expr {$cy0 + 3}] -anchor nw -text "BURN-DOWN" -font FS -fill [fmix $ink $FI(paper) 0.35] -tags burn
    set tag [$c create text [expr {$x1 - 6}] [expr {$cy0 + 3}] -anchor ne -text "[dict get $f mark] [dict get $f word]" -font FS -fill $ink -tags burn]
    lassign [$c bbox $tag] la lb lr ld
    $c create rectangle [expr {$la - 3}] [expr {$lb - 1}] [expr {$lr + 3}] [expr {$ld + 1}] -width 0 -fill $bg -tags burn
    $c raise $tag
    fhoverbind $c burn board burn
    # The plot; a click opens the large chart (fburnbig).
    set times [expr {$cy1 - $ld > 70}]
    fburnplot $c $b $f [expr {$x0 + 8}] [expr {$ld + 6}] [expr {$x1 - 8}] [expr {$cy1 - 6}] burn $times $fc 1
    $c bind burn <Button-1> {fburnbig toggle}
}
# The plot of the burn-down in the box px0 py0 px1 py1, with the tag
# tag: the grid, the mark of the end of work, the ideal line, the scope,
# the open issues with their count of now, the forecast in the color fc,
# and with times 1 the times of the shift under it. k scales the lines.
proc fburnplot {c b f px0 py0 px1 py1 tag times fc k} {
    global FI P
    set ink $FI(paperink)
    set py1 [expr {$py1 - ($times ? [font metrics FX -linespace] + 2 : 0)}]
    set sc [floor::burn::scale $b]
    set t0 [dict get $sc t0]
    set t1 [dict get $sc t1]
    set top [dict get $sc top]
    if {![string is integer -strict $t0] || ![string is integer -strict $t1] || $t1 <= $t0 || $py1 - $py0 < 20} return
    set X [list apply {{px0 px1 t0 t1 t} { expr {$px0 + ($px1 - $px0) * double(min(max($t, $t0), $t1) - $t0) / ($t1 - $t0)} }} $px0 $px1 $t0 $t1]
    set Y [list apply {{py0 py1 top v} { expr {$py1 - ($py1 - $py0) * double($v) / $top} }} $py0 $py1 $top]
    set grid [fmix $FI(paper) $ink 0.18]
    $c create line $px0 $py1 $px1 $py1 -fill $grid -tags $tag
    $c create line $px0 $py0 $px0 $py1 -fill $grid -tags $tag
    # The top of the scale, in issues.
    if {$k > 1} { $c create text [expr {$px0 - 4}] $py0 -anchor ne -text $top -font FX -fill [fmix $ink $FI(paper) 0.35] -tags $tag }
    set we [fget $b work_end_s 0]
    set weok [expr {[string is integer -strict $we] && $we > $t0 && $we <= $t1}]
    if {$weok} {
        set xw [{*}$X $we]
        $c create line $xw $py0 $xw $py1 -fill $grid -dash {2 3} -tags $tag
    }
    set ss [floor::burn::samples $b]
    if {![llength $ss]} return
    # The ideal line: from the first open count to zero at the end of work.
    if {$weok} {
        $c create line [{*}$X $t0] [{*}$Y [dict get [lindex $ss 0] open]] [{*}$X $we] [{*}$Y 0] -fill [fmix $FI(paper) $ink 0.4] -dash {4 3} -width $k -tags $tag
    }
    set scope {}
    set open {}
    foreach s $ss {
        set x [{*}$X [dict get $s t]]
        lappend scope $x [{*}$Y [expr {[dict get $s open] + [dict get $s closed]}]]
        lappend open $x [{*}$Y [dict get $s open]]
    }
    if {[llength $open] == 2} { lappend scope {*}$scope; lappend open {*}$open }
    $c create line {*}$scope -fill [fmix $FI(paper) $ink 0.45] -width [expr {1.5 * $k}] -tags $tag
    $c create line {*}$open -fill $ink -width [expr {3 * $k}] -tags $tag
    # The open count of now at the end of its line.
    set last [lindex $ss end]
    $c create text [expr {[lindex $open end-1] + 4}] [expr {[lindex $open end] - 3}] -anchor sw -text [dict get $last open] -font [expr {$k > 1 ? "FBB" : "FS"}] -fill $ink -tags $tag
    if {$times} {
        # The ends first; the mark of the end of work only when it has room.
        set placed {}
        foreach {key anchor} {start_et nw qa_end_et ne work_end_et n} ks {start_s qa_end_s work_end_s} {
            set tt [fget $b $ks 0]
            set lbl [fget $b $key]
            if {$lbl eq "" || ![string is integer -strict $tt]} continue
            set xx [expr {$anchor eq "nw" ? $px0 : ($anchor eq "ne" ? $px1 : [{*}$X $tt])}]
            set id [$c create text $xx [expr {$py1 + 3}] -anchor $anchor -text [expr {$key eq "work_end_et" ? "QA $lbl" : $lbl}] -font FX -fill [fmix $ink $FI(paper) 0.35] -tags $tag]
            lassign [$c bbox $id] a1 - a2 -
            foreach p $placed { lassign $p b1 b2; if {$a1 < $b2 + 6 && $a2 > $b1 - 6} { $c delete $id; set id "" } }
            if {$id ne ""} { lappend placed [list $a1 $a2] }
        }
    }
    set from [dict get $f from]
    if {[llength $from] == 2} {
        lassign $from lt lo
        set rate [dict get $f rate]
        set end [expr {$rate > 0 ? min($t1, $lt + $lo / ($rate / 3600.0)) : $t1}]
        set eo [expr {$rate > 0 ? max(0, $lo - $rate * ($end - $lt) / 3600.0) : $lo}]
        if {$end > $lt} { $c create line [{*}$X $lt] [{*}$Y $lo] [{*}$X $end] [{*}$Y $eo] -fill $fc -width [expr {3 * $k}] -dash {3 3} -tags $tag }
    }
}
# The large chart: a click on the small chart opens it under the board,
# with the sentence of the forecast and the times of the shift; a click on
# it closes it. It stays open when the floor draws again.
set ::fburnopen 0
proc fburnbig {what} {
    global FI P
    set c $::FC
    $c delete burnbig
    if {$what eq "toggle"} { set ::fburnopen [expr {!$::fburnopen}] }
    if {!$::fburnopen} return
    set b [fget $::FLOOR burn]
    if {[catch {dict size $b} n] || $n == 0} { set ::fburnopen 0; return }
    set f [floor::burn::forecast $b [floor::model::clock $::FLOOR]]
    set st [dict get $f state]
    set bg $FI([dict get {on_pace greenhi at_risk gold cut redhi none steelhi} $st])
    set fc $FI([dict get {on_pace greensh at_risk flame cut redsh none steel} $st])
    set W [winfo width $c]
    lassign $::fboardy y0 y1
    set w [expr {min($W - 32, 640)}]
    set h 300
    set x0 [expr {round(($W - $w) / 2.0)}]
    set x1 [expr {$x0 + $w}]
    set cy0 [expr {round($y1 + 8)}]
    set cy1 [expr {$cy0 + $h}]
    set ink $FI(paperink)
    fr $c [expr {$x0 + 4}] [expr {$cy0 + 4}] [expr {$x1 + 4}] [expr {$cy1 + 4}] [fmix $P(shade) $P(wall) 0.35] burnbig
    fr $c [expr {$x0 - 3}] [expr {$cy0 - 3}] [expr {$x1 + 3}] [expr {$cy1 + 3}] $FI(woodsh) burnbig
    fr $c [expr {$x0 - 2}] [expr {$cy0 - 2}] [expr {$x1 + 2}] [expr {$cy1 + 2}] $FI(wood) burnbig
    fr $c $x0 $cy0 $x1 $cy1 $FI(paper) burnbig
    $c create text [expr {$x0 + 12}] [expr {$cy0 + 10}] -anchor nw -text "Burn-down of the day" -font FBB -fill $ink -tags burnbig
    set tg [$c create text [expr {$x1 - 12}] [expr {$cy0 + 10}] -anchor ne -text "[dict get $f mark] [dict get $f word]" -font FBB -fill $ink -tags burnbig]
    lassign [$c bbox $tg] la lb lr ld
    $c create rectangle [expr {$la - 4}] [expr {$lb - 2}] [expr {$lr + 4}] [expr {$ld + 2}] -width 0 -fill $bg -tags burnbig
    $c raise $tg
    set tx [$c create text [expr {$x0 + 12}] [expr {$ld + 6}] -anchor nw -width [expr {$w - 24}] -text [dict get $f text] -font FB -fill $ink -tags burnbig]
    set ty [lindex [$c bbox $tx] 3]
    set ky [expr {$cy1 - 10}]
    $c create text [expr {$x0 + 12}] $ky -anchor sw -text "thick: open  ·  thin: scope  ·  dashed: ideal  ·  dotted: forecast  ·  click to close" -font FX -fill [fmix $ink $FI(paper) 0.35] -tags burnbig
    fburnplot $c $b $f [expr {$x0 + 32}] [expr {$ty + 10}] [expr {$x1 - 30}] [expr {$ky - [font metrics FX -linespace] - 6}] burnbig 1 $fc 1.5
    $c raise burnbig
    $c bind burnbig <Button-1> {fburnbig toggle}
}
# The sentence of the forecast to the page, for a screen reader, when it changes.
proc fburnsay {text} {
    if {$text eq $::fburntext} return
    set ::fburntext $text
    tojs status text $text
}

# ---- app/refresh.tcl ----
# SPDX-License-Identifier: MIT
#
# The refresh of each part after a change of the data, and the lazy
# drawing of the hidden tabs.
# The procs of this file are in the global namespace of the app: they are
# the callbacks of Tk and share the state of the drawing.

# Draws each part again from the data. The page calls it after each change.
proc refresh {} {
    fclean
    .top.title configure -text [ftitle]
    wm title . [ftitle]
    if {$::SHARE} {
        .top.sub configure -text "floor  ·  read-only"
        ffloorrefresh
        return
    }
    # The heading and the repos come from the data: "a and b", "a, b, and c".
    set r $::REPOS
    set names [floor::model::repoNames $r]
    .top.sub configure -text "[expr {$names ne "" ? "$names  ·  " : ""}]updated $::UPDATED"
    side
    questions
    # The other tabs draw again when they show: a hidden tab costs nothing.
    set ::tabstale {.nb.plan .nb.done .nb.r .nb.q .nb.p}
    tabfresh
    ffloorrefresh
}
proc tabfresh {} {
    set t [.nb select]
    set i [lsearch -exact $::tabstale $t]
    if {$i < 0} return
    set ::tabstale [lreplace $::tabstale $i $i]
    switch -- $t { .nb.plan plandraw .nb.done donedraw .nb.r redraw .nb.q sessions .nb.p prs }
}
set ::tabstale {}

# ---- app/main.tcl ----
# SPDX-License-Identifier: MIT
#
# The start of the app: the first drawing and the first view. It has no logic.

refresh
# The floor is the first view that a person sees.
if {$::SHARE} { focus $FC; floorgo } else { .nb select .nb.floor; focus $FC }
