# SPDX-License-Identifier: MIT
#
# The logic of the small server for the status page, with no host
# access: the reader of a request line, the check of a path, the type of
# a file, and the head of a reply.

namespace eval hangar::http {
    namespace export target relative mime head
    variable types {
        .html "text/html; charset=utf-8" .js text/javascript .mjs text/javascript .wasm application/wasm
        .json application/json .css text/css .tcl "text/plain; charset=utf-8" .md "text/plain; charset=utf-8"
        .svg image/svg+xml .png image/png .txt "text/plain; charset=utf-8"
    }
}

# The path of a request line of GET, with no query, or "" for a line
# that is not a GET.
proc hangar::http::target {line} {
    if {![regexp {^GET (/[^ ?#]*)} $line -> path]} { return "" }
    return $path
}

# The path of a file below the served folder for a request path, or ""
# when the path must get no file: it has `..`, a byte escape, a
# backslash, or a part that starts with a dot. A path that ends with /
# gets index.html.
proc hangar::http::relative {path} {
    if {[string index $path 0] ne "/"} { return "" }
    if {[string match *..* $path] || [string match *%* $path] || [string match {*\\*} $path]} { return "" }
    if {[string index $path end] eq "/"} { append path index.html }
    set parts {}
    foreach part [split [string range $path 1 end] /] {
        if {$part eq "" || [string index $part 0] eq "."} { return "" }
        lappend parts $part
    }
    return [join $parts /]
}

# The media type of a file name.
proc hangar::http::mime {name} {
    variable types
    set ext [string tolower [file extension $name]]
    if {[dict exists $types $ext]} { return [dict get $types $ext] }
    return application/octet-stream
}

# The head of a reply. The page data changes often, so no reply is cached.
proc hangar::http::head {code text type length} {
    return "HTTP/1.1 $code $text\r\nContent-Type: $type\r\nContent-Length: $length\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
}
