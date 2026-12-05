#!/bin/bash
set -euo pipefail
repo_dir="$(cd "$(dirname "$0")/.." && pwd)"
output_dir="${1:?Usage: /bin/bash scripts/render-previews.sh /absolute/output-directory}"
mkdir -p "$output_dir"
cd "$repo_dir"
/bin/bash scripts/swift.sh build --product CoreChecks
binary_dir="$(/bin/bash scripts/swift.sh build --show-bin-path)"
sources=()
for source in Sources/MacToolbox/*.swift; do
    if [ "$source" != "Sources/MacToolbox/main.swift" ]; then sources+=("$source"); fi
done
xcrun swiftc -parse-as-library -target "$(uname -m)-apple-macos13.0" -I "$binary_dir/Modules" \
    "${sources[@]}" "$binary_dir"/ToolboxCore.build/*.swift.o scripts/DocumentationPreviews.swift \
    -o .build/DocumentationPreviews
.build/DocumentationPreviews "$repo_dir" "$output_dir"
ffmpeg -v error -y -framerate 1 -i "$output_dir/frames/recording-%02d.png" \
    -filter_complex '[0:v]split[a][b];[a]palettegen=stats_mode=diff[p];[b][p]paletteuse=dither=bayer' \
    -map_metadata -1 -loop 0 "$output_dir/recording-demo.gif"
