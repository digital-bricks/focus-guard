#!/bin/zsh
# Run a Mac app (its binary, not the .app) so it can never take your focus or block your clicks.
#   ./quiet-launch.sh /Applications/Godot.app/Contents/MacOS/Godot --path game …
# Windows stay nearly transparent and let clicks through. QUIET_LAUNCH_VISIBLE=1 keeps them opaque (still no focus).
# Run the binary directly, not through `open`: `open` drops the variable, and it hides the parent from Focus Guard.
LIB=${0:A:h}/quiet-launch/libQuietLaunch.dylib
[[ -f $LIB ]] || ${0:A:h}/build.sh >/dev/null
DYLD_INSERT_LIBRARIES=$LIB exec "$@"
