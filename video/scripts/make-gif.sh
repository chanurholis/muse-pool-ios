#!/bin/sh
# Builds a small looping GIF preview (no audio) from the rendered MP4 for the README.
set -eu
cd "$(dirname "$0")/.."
IN=out/musepool-demo.mp4
OUT=out/musepool-demo.gif
ffmpeg -loglevel error -y -i "$IN" -vf "fps=10,scale=640:-1:flags=lanczos,split[s0][s1];[s0]palettegen=max_colors=112:stats_mode=diff[p];[s1][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" -loop 0 "$OUT"
ls -la "$OUT"
