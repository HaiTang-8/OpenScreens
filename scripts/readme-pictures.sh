#!/bin/sh
# Makes a capture ready for the read-me: cut to its own shape, on a
# transparent ground, so that it sits on a light page and a dark one alike.
#
#     scripts/readme-pictures.sh hero   <composite.png>  docs/images/hero.png
#     scripts/readme-pictures.sh screen <screenshot.png> docs/images/ios-library.png [radius]
#
# hero    The read-me's first picture is a Mac's window with an iPhone in
#         front of it, laid out on black at 2000 by 1183: the window from
#         4,0 to 1643,1024 and the phone from 1475,171 to 1936,1147. This
#         cuts the black away around the two and lays a soft shadow under
#         them. A composite laid out differently needs the numbers below
#         changed to match.
# screen  A screenshot of an iPhone, scaled to 644 wide: its corners are
#         rounded as the phone's are and a thin edge is drawn round it, so
#         that a dark screen does not run into a dark page. The radius is 76
#         for an iPhone's screen at that width, and 44 for the inner screen
#         of an iPhone Duo.
#
# Both read a capture that has not been through here before; what they write
# is not a capture any more. Needs ImageMagick 7 (magick).
set -eu

usage() {
    sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//'
    exit 64
}

[ $# -ge 3 ] || usage
kind=$1 input=$2 output=$3
command -v magick >/dev/null || { echo "ImageMagick 7 (magick) is needed." >&2; exit 69; }
[ -f "$input" ] || { echo "No such picture: $input" >&2; exit 66; }

size=$(magick identify -format '%w %h' "$input")
width=${size% *}
height=${size#* }

case $kind in
hero)
    [ "$size" = "2000 1183" ] || {
        echo "The composite is ${width} by ${height}, and the shapes cut here are for 2000 by 1183." >&2
        exit 65
    }
    magick "$input" -alpha off \
        \( -size 2000x1183 xc:black -fill white \
           -draw 'roundrectangle 4,0 1643,1024 20,20' \
           -draw 'roundrectangle 1475,171 1936,1147 70,70' -alpha off \) \
        -compose CopyAlpha -composite -compose Over \
        \( +clone -background black -shadow 38x22+0+16 \) +swap \
        -background none -layers merge +repage "PNG32:$output"
    ;;
screen)
    radius=${4:-76}
    magick "$input" -alpha off \
        \( -size "${width}x${height}" xc:black -fill white \
           -draw "roundrectangle 0,0 $((width - 1)),$((height - 1)) $radius,$radius" -alpha off \) \
        -compose CopyAlpha -composite -compose Over \
        -fill none -stroke 'rgba(128,134,144,0.55)' -strokewidth 3 \
        -draw "roundrectangle 1.5,1.5 $((width - 3)).5,$((height - 3)).5 $((radius - 1)),$((radius - 1))" \
        "PNG32:$output"
    ;;
*)
    usage
    ;;
esac
echo "$output"
