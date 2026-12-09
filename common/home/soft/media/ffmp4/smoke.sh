# Run with bash and a working AV1 VAAPI device: bash smoke.sh [path/to/ffmp4]
set -euo pipefail
encoder=${1:-ffmp4}
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT

ffmpeg -v error -f lavfi -i testsrc2=size=2048x1152:rate=6 -f lavfi -i sine \
    -t 2 -c:v mpeg4 -c:a aac "$work/source.mkv"

check_resolution() {
    local name=$1 expected=$2 actual output="$work/$1.mp4"
    shift 2
    if ! "$encoder" "$work/source.mkv" "$output" "$@" 2>"$work/encode.log"; then
        cat "$work/encode.log" >&2
        return 1
    fi
    actual=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "$output")
    if [[ "$actual" != "$expected" ]]; then
        printf '%s: expected %s, got %s\n' "$name" "$expected" "$actual" >&2
        return 1
    fi
}

check_resolution default 1920x1080
check_resolution source 2048x1152 --resolution source
# With the full duration, the audio alone would exceed this budget.
check_resolution trimmed 1280x720 --resolution 720p --size 0,023 -b invalid -- -ss 500ms -t 00:00:00.5
printf 'ffmp4 smoke passed\n'
