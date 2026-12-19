#!/usr/bin/env bash
# Turns capture frames into something to send (needs ImageMagick).
#   encode.sh gif     <frames dir> <out.gif> [scale=3] [crop WxH+X+Y] [fps=30]
#   encode.sh sheet   <frames dir> <out.png> [every=10] [scale=2] [crop]
#   encode.sh compare <dir A> <dir B> <out.gif> [scale=3] [crop] [fps=30]
#   encode.sh video   <frames dir> <out.mp4> [scale=2] [crop] [fps=30]
# Scaling is nearest-neighbour by whole steps, so game pixels stay square.
# A crop is in game pixels (capture_faces.gd prints one); "-" means none.
# fps is the rate the frames were shot at. GIFs always play at real speed:
# viewers slow any frame shorter than 2/100 s to 10/100 s, so above 50 fps
# frames are dropped, and each frame's delay is rounded so the total time
# stays true (3, 3, 4... hundredths for 30 fps).
# Use video (needs ffmpeg) for long or busy clips a GIF would make huge.
set -eu
mode=$1; shift
frames() { ls "$1"/frame_*.png; }
animate() {  # fps, out, frames... -> a real-speed GIF
	local fps=$1 out=$2; shift 2
	local step=$(( (2 * fps + 99) / 100 )) args=() i=0 k=0 t0 t1
	for f in "$@"; do
		if [ $(( i % step )) -eq 0 ]; then
			t0=$(( (200 * k * step / fps + 1) / 2 )); t1=$(( (200 * (k + 1) * step / fps + 1) / 2 ))
			args+=(-delay $(( t1 - t0 )) "$f"); k=$(( k + 1 ))
		fi
		i=$(( i + 1 ))
	done
	convert -loop 0 "${args[@]}" -layers Optimize "$out"
}
prep() {  # frame, scale, crop -> stdout png
	local crop=()
	[ -n "${3:-}" ] && [ "$3" != "-" ] && crop=(-crop "$3" +repage)
	convert "$1" "${crop[@]}" -filter point -resize "$(( $2 * 100 ))%" png:-
}
case $mode in
gif)
	dir=$1 out=$2 scale=${3:-3} crop=${4:--} fps=${5:-30}
	tmp=$(mktemp -d)
	for f in $(frames "$dir"); do prep "$f" "$scale" "$crop" > "$tmp/$(basename "$f")"; done
	animate "$fps" "$out" "$tmp"/frame_*.png
	rm -rf "$tmp" ;;
sheet)
	dir=$1 out=$2 every=${3:-10} scale=${4:-2} crop=${5:--}
	tmp=$(mktemp -d); i=0
	for f in $(frames "$dir"); do
		[ $(( i % every )) -eq 0 ] && prep "$f" "$scale" "$crop" > "$tmp/$(basename "$f")"
		i=$(( i + 1 ))
	done
	montage "$tmp"/frame_*.png -tile 4x -geometry +2+2 -background white "$out"
	rm -rf "$tmp" ;;
compare)
	a=$1 b=$2 out=$3 scale=${4:-3} crop=${5:--} fps=${6:-30}
	tmp=$(mktemp -d)
	for f in $(frames "$a"); do
		g="$b/$(basename "$f")"; [ -f "$g" ] || break
		prep "$f" "$scale" "$crop" > "$tmp/a.png"
		prep "$g" "$scale" "$crop" > "$tmp/b.png"
		convert "$tmp/a.png" "$tmp/b.png" -bordercolor white -border 4 +append +repage "$tmp/$(basename "$f")"
	done
	animate "$fps" "$out" "$tmp"/frame_*.png
	rm -rf "$tmp" ;;
video)
	dir=$1 out=$2 scale=${3:-2} crop=${4:--} fps=${5:-30}
	tmp=$(mktemp -d)
	for f in $(frames "$dir"); do prep "$f" "$scale" "$crop" > "$tmp/$(basename "$f")"; done
	ffmpeg -y -loglevel error -framerate "$fps" -pattern_type glob -i "$tmp/frame_*.png" \
		-vf "pad=ceil(iw/2)*2:ceil(ih/2)*2" -c:v libx264 -pix_fmt yuv420p -crf 18 "$out"
	rm -rf "$tmp" ;;
*) echo "usage: encode.sh gif|sheet|compare|video ..." >&2; exit 2 ;;
esac
echo "wrote $out"
