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
