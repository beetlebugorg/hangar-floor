# SPDX-License-Identifier: MIT
#
# Writes the SVG files of a logo of Hangar Floor or Flight Manual:
#
#   ztcl --allow file,channels --tclsh tools/logo.tcl KEY DIR
#   ztcl --allow file,channels --tclsh tools/logo.tcl --list
#
# KEY is hangar-floor or flight-manual. DIR gets
# mark.svg, favicon.svg, mark-ink.svg, mark-paper.svg, name-light.svg,
# name-dark.svg, and social.svg. The shapes and the pixel alphabet are
# in lib/logo.tcl; each run writes the same bytes.
#
# The PNG and ICO files are made once from these files with the local
# programs rsvg-convert and ImageMagick, and kept in brand/ as files:
#
#   for s in 16 32 48 64 128 192 256 512; do
#       rsvg-convert -w $s -h $s -o brand/favicon-$s.png brand/mark.svg
#   done
#   rsvg-convert -w 180 -h 180 -o brand/apple-touch-icon.png brand/mark.svg
#   rsvg-convert -w 1280 -h 640 -o brand/social.png brand/social.svg
#   magick brand/favicon-16.png brand/favicon-32.png brand/favicon-48.png brand/favicon.ico

proc helpText {} {
    set f [open [info script]]
    fconfigure $f -encoding utf-8
    set lines [split [read $f] \n]
    close $f
    set out {}
    foreach line [lrange $lines 1 end] {
        if {![string match "#*" $line]} break
        lappend out [regsub {^# ?} $line ""]
    }
    string trim [join $out \n] \n
}

set root [file dirname [file dirname [file normalize [info script]]]]
source [file join $root lib logo.tcl]

if {[lindex $argv 0] in {-h --help}} { puts [helpText]; exit 0 }
if {[lindex $argv 0] eq "--list"} {
    foreach {key name} [hangar::logo::marks] { puts [format "%-10s %s" $key $name] }
    exit 0
}
if {[llength $argv] != 2} {
    puts stderr "usage: logo.tcl KEY DIR | --list"
    exit 2
}
lassign $argv key dir
if {[catch {hangar::logo::files $key} files]} {
    puts stderr "logo.tcl: $files"
    exit 2
}
file mkdir $dir
dict for {name text} $files {
    set f [open [file join $dir $name] w]
    fconfigure $f -translation lf -encoding utf-8
    puts -nonewline $f $text
    close $f
}
puts "wrote [dict size $files] files of $key to $dir"
