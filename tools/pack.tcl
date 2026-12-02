# SPDX-License-Identifier: MIT
#
# Packs the skill and the status page into dist/:
#
#   ztcl --allow file,channels,exec --tclsh tools/pack.tcl
#
#   hangar-floor.skill      the skill, for the skills folder of Claude Code
#   hangar-floor-site.zip   the status page alone, for a static host
#   SHA256SUMS              the SHA-256 of both files
#
# It needs the programs zip and sha256sum.

set root [file dirname [file dirname [file normalize [info script]]]]
set dist [file join $root dist]
file delete -force $dist
file mkdir $dist
# zip stores a path relative to its folder, so each call runs in the
# folder above the one that it packs.
proc zipIn {dir archive name} {
    set here [pwd]
    cd $dir
    exec zip -q -r -X $archive $name
    cd $here
}
# The packed skill has the logic in `lib` beside its tools.
file copy [file join $root skills hangar-floor] [file join $dist hangar-floor]
file copy [file join $root lib] [file join $dist hangar-floor assets lib]
# The logos are for the repo and its sites, not for the skill.
file delete [file join $dist hangar-floor assets lib logo.tcl]
zipIn $dist [file join $dist hangar-floor.skill] hangar-floor
file delete -force [file join $dist hangar-floor]
file copy [file join $root skills hangar-floor assets site] [file join $dist hangar-floor-site]
zipIn $dist [file join $dist hangar-floor-site.zip] hangar-floor-site
file delete -force [file join $dist hangar-floor-site]
cd $dist
set sums [exec sha256sum hangar-floor.skill hangar-floor-site.zip]
set f [open [file join $dist SHA256SUMS] w]
puts $f $sums
close $f
foreach name {hangar-floor.skill hangar-floor-site.zip} {
    puts [format "%-24s %9d bytes" $name [file size [file join $dist $name]]]
}
