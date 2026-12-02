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
