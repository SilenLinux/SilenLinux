#!/usr/bin/env bash

# Check if GeoClue agent is already running
if pgrep -f 'geoclue-2.0/demos/agent' > /dev/null; then
    echo "GeoClue agent is already running."
    exit 0
fi

# List of known possible GeoClue agent paths
AGENT_PATHS=(
  /usr/libexec/geoclue-2.0/demos/agent
  /usr/lib/geoclue-2.0/demos/agent
  "$HOME/.nix-profile/libexec/geoclue-2.0/demos/agent"
  "$HOME/.nix-profile/lib/geoclue-2.0/demos/agent"
  /run/current-system/sw/libexec/geoclue-2.0/demos/agent
)

# Find the first valid agent path
for path in "${AGENT_PATHS[@]}"; do
    if [ -x "$path" ]; then
        echo "Starting GeoClue agent from: $path"
        "$path" & # starts in the background
        exit 0
    fi
done

# GeoClue is optional and not installed on Silen
echo "GeoClue agent not available; location features are disabled."
exit 0
