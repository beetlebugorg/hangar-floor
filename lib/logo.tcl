# SPDX-License-Identifier: MIT
#
# The logos of Hangar Floor and Flight Manual as SVG text, made from flat
# shapes on a 32 x 32 grid in the palette of the floor (app/draw-base.tcl
# and the day colors of app/draw-sky.tcl). The two marks are one family:
# a hangar with its door open and an open book, each with the same gold
# light. The names use a 5 x 7 pixel alphabet of this file, so no font
# file is needed. The result depends only on the arguments: each run
# gives the same bytes.
#
# A mark is a list of shapes. Each shape is {kind color d}: kind is fill
# or line (a stroke of width 1), and color is one of the palette. The one
# color form cuts the lit shapes (gold, light, and paper) out of the tile
# with a mask, so the background shows through them.

namespace eval hangar::logo {
    namespace export marks mark files
    variable C {
        ink #241b36 tile #2f2748 wall #6d6394 wallsh #5d5385 edge #8a7fb4
        gold #ffd27a light #e8b86a paper #f6ecd6 paper2 #e6dcc4 steel #8f86b0
        box #c49a64 boxhi #e0c08a night #1a1426
    }
    # The colors that the one color form cuts out.
    variable LIT {gold light paper paper2}
    variable TILE {M2 0h28v1h1v1h1v28h-1v1h-1v1H2v-1H1v-1H0V2h1V1h1z}
    variable FONT {
        A {01110 10001 10001 11111 10001 10001 10001}
        F {11111 10000 10000 11110 10000 10000 10000}
        G {01110 10001 10000 10111 10001 10001 01111}
        H {10001 10001 10001 11111 10001 10001 10001}
        I {11111 00100 00100 00100 00100 00100 11111}
        L {10000 10000 10000 10000 10000 10000 11111}
        M {10001 11011 10101 10101 10001 10001 10001}
        N {10001 11001 10101 10011 10001 10001 10001}
        O {01110 10001 10001 10001 10001 10001 01110}
        R {11110 10001 10001 11110 10100 10010 10001}
        T {11111 00100 00100 00100 00100 00100 00100}
        U {10001 10001 10001 10001 10001 10001 01110}
        { } {000 000 000 000 000 000 000}
    }
}

# The keys of the marks and their names.
proc hangar::logo::marks {} {
    return {hangar-floor {Hangar Floor} flight-manual {Flight Manual}}
}

# The shapes of the mark with KEY, over the tile. Hangar Floor: a wide
# hangar with a low gable roof and a ridge line, its sliding door halves
# open, a crate in the gold light, and a wide apron. Flight Manual: an
# open book with the same gold light along its spine.
proc hangar::logo::mark {key} {
    switch -- $key {
        hangar-floor {
            return {
                fill wall {M1 12l15-5 15 5v14H1z} fill edge {M1 12l15-5 15 5v1L16 8 1 13z}
                fill gold {M7 15h18v11H7z}
                fill steel {M3 15h5v11H3zM24 15h5v11h-5z} fill wallsh {M5 15h1v11H5zM26 15h1v11h-1z}
                fill box {M13 20h6v6h-6z} fill boxhi {M13 20h6v2h-6z}
                fill light {M3 26h26l3 4H0z}
            }
        }
        flight-manual {
            return {
                fill paper {M3 10l13 3v15L3 25z} fill paper2 {M29 10l-13 3v15l13-3z}
                fill gold {M14 12.5l2 .5 2-.5V28h-4z}
                line edge {M5 14l8 2M5 17l8 2M5 20l8 2M19 16l8-2M19 19l8-2M19 22l8-2}
                fill light {M12 28h8l4 2H8z}
            }
        }
    }
    return -code error "no mark \"$key\": the marks are [join [dict keys [marks]] {, }]"
}

proc hangar::logo::svg {w h body} {
    return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 $w $h\" width=\"$w\" height=\"$h\" shape-rendering=\"crispEdges\">$body</svg>\n"
}

# The shapes as SVG elements. With a map of colors, each color of the
# palette becomes its value in the map.
proc hangar::logo::paths {shapes {map {}}} {
    variable C
    set out ""
    foreach {kind color d} $shapes {
        set c [expr {[dict exists $map $color] ? [dict get $map $color] : [dict get $C $color]}]
        if {$kind eq "line"} {
            append out "<path d=\"$d\" stroke=\"$c\" stroke-width=\"1\"/>"
        } else {
            append out "<path d=\"$d\" fill=\"$c\"/>"
        }
    }
    return $out
}

proc hangar::logo::tile {} {
    variable TILE
    variable C
    return "<path d=\"$TILE\" fill=\"[dict get $C tile]\"/>"
}

# The one color form: the tile in COLOR with the lit shapes cut out.
proc hangar::logo::mono {shapes color id} {
    variable C
    variable LIT
    variable TILE
    set map {}
    foreach name [dict keys $C] { dict set map $name [expr {$name in $LIT ? "#000" : "#fff"}] }
    return "<mask id=\"$id\"><path d=\"$TILE\" fill=\"#fff\"/>[paths $shapes $map]</mask><rect width=\"32\" height=\"32\" fill=\"$color\" mask=\"url(#$id)\"/>"
}

# The name in the pixel alphabet at X Y with pixels of SIZE: a list of
# the path element and its width.
proc hangar::logo::word {text x0 y0 size color} {
    variable FONT
    set d ""
    set x $x0
    foreach ch [split $text ""] {
        set rows [dict get $FONT $ch]
        set r 0
        foreach row $rows {
            set c 0
            foreach b [split $row ""] {
                if {$b} { append d "M[expr {$x + $c * $size}] [expr {$y0 + $r * $size}]h${size}v${size}h-${size}z" }
                incr c
            }
            incr r
        }
        incr x [expr {([string length [lindex $rows 0]] + 1) * $size}]
    }
    list "<path d=\"$d\" fill=\"$color\"/>" [expr {$x - $size - $x0}]
}

# The files of the mark with KEY, as a dict of name and SVG text:
# mark.svg, favicon.svg, mark-ink.svg, mark-paper.svg (one color),
# name-light.svg, name-dark.svg (the mark and the name), and social.svg
# (1280 x 640, the picture for links to the repository).
proc hangar::logo::files {key} {
    variable C
    set shapes [mark $key]
    set name [string toupper [dict get [marks] $key]]
    set mark [svg 32 32 "[tile][paths $shapes]"]
    set out [dict create mark.svg $mark favicon.svg $mark \
        mark-ink.svg [svg 32 32 [mono $shapes [dict get $C ink] mi]] \
        mark-paper.svg [svg 32 32 [mono $shapes [dict get $C paper] mp]]]
    foreach {tone color} [list light [dict get $C ink] dark [dict get $C paper]] {
        lassign [word $name 40 9 2 $color] path width
        dict set out name-$tone.svg [svg [expr {40 + $width}] 32 "[tile][paths $shapes]$path"]
    }
    # The social picture: the mark above the name, both in the middle.
    # A link card can show only a square from the middle of the picture,
    # so the name is at most 540 wide, inside the middle 640 x 640.
    lassign [word $name 0 0 1 x] - w1
    set scale [expr {min(8, 540 / $w1)}]
    lassign [word $name 0 0 $scale [dict get $C paper]] path width
    set top [expr {(556 - (256 + 48 + 7 * $scale)) / 2}]
    set x [expr {(1280 - $width) / 2}]
    set y [expr {$top + 256 + 48}]
    dict set out social.svg [svg 1280 640 "<rect width=\"1280\" height=\"640\" fill=\"[dict get $C night]\"/><rect y=\"560\" width=\"1280\" height=\"80\" fill=\"[dict get $C tile]\"/><rect y=\"556\" width=\"1280\" height=\"4\" fill=\"[dict get $C light]\"/><g transform=\"translate(512 $top) scale(8)\">[tile][paths $shapes]</g><g transform=\"translate($x $y)\">$path</g>"]
    return $out
}
