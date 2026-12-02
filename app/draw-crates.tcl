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
    # The item in work: from ::QUEUE on the full page, from the key work of
    # ::FLOOR on the shared floor (and when the queue has none).
    set work [plain [fget [fget $::FLOOR work] $who]]
    if {$::SHARE} { return $work }
    set name [fwho $who]
    if {$name eq "" || [catch {dict size $::QUEUE}]} { return $work }
    dict for {sess items} $::QUEUE {
        if {[string first [string tolower $name] [string tolower $sess]] != 0} continue
        foreach item $items {
            if {[lindex $item 0] eq "now"} { return [plain [lindex $item 1]] }
        }
    }
    return $work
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
