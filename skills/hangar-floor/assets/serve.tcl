# SPDX-License-Identifier: BSD-2-Clause
#
# Serves a folder on the local machine, to look at the status page or
# the doc site:
#
#   tclsh serve.tcl ?DIR? ?PORT?
#   ztcl --allow file,channels,socket,event --tclsh serve.tcl ?DIR? ?PORT?
#
# The default folder is `site` beside this file, and the default
# port is 8000. The server listens on 127.0.0.1 only and answers GET.

set dir [file normalize [expr {[llength $argv] > 0 ? [lindex $argv 0] : [file join [file dirname [file normalize [info script]]] site]}]]
set port [expr {[llength $argv] > 1 ? [lindex $argv 1] : 8000}]
set types {
    .html "text/html; charset=utf-8" .js text/javascript .mjs text/javascript .wasm application/wasm
    .json application/json .css text/css .tcl "text/plain; charset=utf-8" .md "text/plain; charset=utf-8"
    .svg image/svg+xml .png image/png .txt "text/plain; charset=utf-8"
}

proc reply {chan code text type body} {
    puts -nonewline $chan "HTTP/1.1 $code $text\r\nContent-Type: $type\r\nContent-Length: [string length $body]\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
    puts -nonewline $chan $body
    close $chan
}

proc serve {chan addr p} {
    global dir types
    fconfigure $chan -translation binary -blocking 1
    set line [gets $chan]
    while {[gets $chan head] > 0 && [string trim $head] ne ""} {}
    if {![regexp {^GET (/[^ ?#]*)} $line -> path]} {
        return [reply $chan 405 "Method Not Allowed" text/plain "only GET\n"]
    }
    # A path with .. or a byte escape of it gets no file.
    if {[string match *..* $path] || [string match -nocase *%2e* $path]} {
        return [reply $chan 404 "Not Found" text/plain "no such file\n"]
    }
    if {[string index $path end] eq "/"} { append path index.html }
    set file [file join $dir [string trimleft $path /]]
    if {[file isdirectory $file]} {
        puts -nonewline $chan "HTTP/1.1 301 Moved\r\nLocation: $path/\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        close $chan
        return
    }
    if {![file isfile $file]} {
        return [reply $chan 404 "Not Found" text/plain "no such file\n"]
    }
    set f [open $file]
    fconfigure $f -translation binary
    set body [read $f]
    close $f
    set ext [string tolower [file extension $file]]
    set type [expr {[dict exists $types $ext] ? [dict get $types $ext] : "application/octet-stream"}]
    reply $chan 200 OK $type $body
}

proc accept {chan addr p} {
    if {[catch {serve $chan $addr $p} msg]} {
        catch {close $chan}
        puts stderr "serve.tcl: $msg"
    }
}

socket -server accept -myaddr 127.0.0.1 $port
puts "http://127.0.0.1:$port/ serves $dir"
flush stdout
vwait forever
