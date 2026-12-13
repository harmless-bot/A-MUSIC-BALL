#!/bin/zsh
set -euo pipefail
project_root="${0:A:h:h}"
if [[ ! -d "$project_root/build/Music Ball.app" ]]; then
    "$project_root/scripts/build.sh"
fi
open "$project_root/build/Music Ball.app"
