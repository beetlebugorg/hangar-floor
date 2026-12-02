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
