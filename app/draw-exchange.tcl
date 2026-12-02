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
