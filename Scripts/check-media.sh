#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .local
say -v Samantha -r 145 -o .local/doors.aiff 'The doors will open in ten minutes. [[slnc 640]] Please take your seat near the window.'
ffmpeg -y -nostdin -loglevel error -f lavfi -i color=c=0x191a20:s=960x540:r=24 -i .local/doors.aiff \
  -filter_complex '[1:a]adelay=700,apad=pad_dur=1[a]' -map 0:v -map '[a]' -shortest -c:v libx264 -pix_fmt yuv420p -c:a aac .local/doors.mp4
export NEO_TEST_MOVIE="$PWD/.local/doors.mp4"
Scripts/swift.sh test
