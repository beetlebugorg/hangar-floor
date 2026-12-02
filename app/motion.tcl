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
