# SPDX-License-Identifier: MIT
#
# Serves a folder on the local machine, to look at the status page or
# the doc site:
#
#   tclsh serve.tcl ?DIR? ?PORT?
#
# The default folder is `site` beside this file, and the default port is
# 8000. The server listens on 127.0.0.1 only and answers GET.
#
# The rules of a request are in lib/http.tcl. This script has the socket
# and reads the files.

# The text of --help: the comment at the top of this file.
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

if {[lindex $argv 0] in {-h --help}} { puts [helpText]; exit 0 }
set here [file dirname [file normalize [info script]]]
set lib [file join $here lib]
if {![file exists [file join $lib http.tcl]]} { set lib [file join $here .. .. .. lib] }
source [file join $lib http.tcl]

set dir [expr {[llength $argv] > 0 && [lindex $argv 0] ne "" ? [file normalize [lindex $argv 0]] : [file join $here site]}]
set port [expr {[llength $argv] > 1 ? [lindex $argv 1] : 8000}]

proc reply {chan code text type body} {
    puts -nonewline $chan [hangar::http::head $code $text $type [string length $body]]
    puts -nonewline $chan $body
    close $chan
}

proc serve {chan} {
    global dir
    fconfigure $chan -translation binary -blocking 1
    set line [gets $chan]
    while {[gets $chan head] > 0 && [string trim $head] ne ""} {}
    set path [hangar::http::target $line]
    if {$path eq ""} { return [reply $chan 405 "Method Not Allowed" text/plain "only GET\n"] }
    set rel [hangar::http::relative $path]
    if {$rel eq ""} { return [reply $chan 404 "Not Found" text/plain "no such file\n"] }
    set file [file join $dir $rel]
    if {[file isdirectory $file]} {
        puts -nonewline $chan "HTTP/1.1 301 Moved\r\nLocation: $path/\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        close $chan
        return
    }
    if {![file isfile $file]} { return [reply $chan 404 "Not Found" text/plain "no such file\n"] }
    # The mode comes from fconfigure: `open FILE rb` reads a file of a
    # built program as text in ztcl 1.0.0-beta.7.
    set f [open $file]
    fconfigure $f -translation binary
    set body [read $f]
    close $f
    reply $chan 200 OK [hangar::http::mime $file] $body
}

proc accept {chan addr p} {
    if {[catch {serve $chan} msg]} {
        catch {close $chan}
        puts stderr "serve.tcl: $msg"
    }
}

socket -server accept -myaddr 127.0.0.1 $port
puts "http://127.0.0.1:$port/ serves $dir"
flush stdout
vwait forever
