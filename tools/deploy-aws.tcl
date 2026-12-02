# SPDX-License-Identifier: MIT
#
# Sends a static build of the status page (tools/build-app.tcl static) to
# an S3 bucket and makes one invalidation of CloudFront:
#
#   ztcl --allow file,channels --tclsh tools/deploy-aws.tcl BUCKET DISTRIBUTION --dir DIR
#   tclsh tools/deploy-aws.tcl BUCKET DISTRIBUTION --dir DIR --apply
#
# With no --apply, the script prints the commands of the AWS CLI and runs
# nothing: that is the default. With --apply it runs them in order and
# stops at the first failure. The script creates nothing: the owner makes
# the bucket, the distribution, and the login of the AWS CLI first (see
# docs/hosting-aws.md). A program of ztcl starts each other program with
# no environment of the user, so the AWS CLI finds no login there: run
# --apply with a tclsh.
#
# The order: the files of a/ (their names have a hash of their content and
# a cache time of one year), then index.html and the other files (60
# seconds), then the invalidation of the files that keep their names. The
# commands come from lib/static.tcl.

set root [file dirname [file dirname [file normalize [info script]]]]
source [file join $root lib static.tcl]
proc fail {text} { puts stderr "deploy-aws: $text"; exit 1 }

set usage "usage: deploy-aws.tcl BUCKET DISTRIBUTION --dir DIR ?--apply?"
set apply [expr {"--apply" in $argv}]
set args [lsearch -all -inline -not -exact $argv --apply]
if {[llength $args] != 4 || [lindex $args 2] ne "--dir"} { fail $usage }
lassign $args bucket distribution - dir
if {![file isfile [file join $dir index.html]] || ![file isdirectory [file join $dir a]]} { fail "$dir is no static build: it needs index.html and a/" }
set files {}
foreach p [glob -nocomplain -types f -directory $dir *] { lappend files [file tail $p] }
foreach p [glob -nocomplain -types f -directory [file join $dir a] *] { lappend files a/[file tail $p] }
if {[catch {hangar::static::deployCommands $dir $files $bucket $distribution} cmds]} { fail $cmds }
if {!$apply} {
    puts "# A dry run: nothing runs. Add --apply to run these commands."
    foreach c $cmds { puts [hangar::static::shellLine $c] }
    exit 0
}
foreach c $cmds {
    puts [hangar::static::shellLine $c]
    if {[catch {exec {*}$c >@ stdout 2>@ stderr} err]} { fail "stopped: $err" }
}
puts "deploy-aws: done"
