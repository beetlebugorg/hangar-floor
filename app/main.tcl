# SPDX-License-Identifier: MIT
#
# The start of the app: the first drawing and the first view. It has no logic.

refresh
# The floor is the first view that a person sees.
if {$::SHARE} { focus $FC; floorgo } else { .nb select .nb.floor; focus $FC }
