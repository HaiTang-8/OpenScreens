#!/usr/bin/env python3
"""Draws the read-me's figure of the trackpad's gestures, for a light page and a dark one.

    python3 scripts/trackpad-figure.py [docs/images]

writes trackpad-light.svg and trackpad-dark.svg. Each tile is a trackpad
with the fingers of one gesture on it, and under it what the fingers do and
how that reaches the Mac: as the Mac's own gesture, the way Apple's Screen
Sharing sends it, or as the keys for the same thing. What is said here is
what docs/apple-screen-sharing-notes.md records; when that changes, change
it here too and draw the figure again.
"""
import math
import sys
from pathlib import Path

# The blue marks what goes to the Mac as a gesture of its own, the grey what
# goes as keys; the word under each tile says so as well.
THEMES = {
    "light": dict(surface="#ffffff", text="#1f2328", muted="#59636e", pad="#f6f8fa", edge="#d1d9e0",
                  finger="#257de0", ghost="#257de0", keys="#6e7781", chip="#ddf4ff", chiptext="#0550ae",
                  keychip="#eff2f5", keychiptext="#59636e"),
    "dark": dict(surface="#0d1117", text="#e6edf3", muted="#9198a1", pad="#151b23", edge="#3d444d",
                 finger="#4493f8", ghost="#4493f8", keys="#9198a1", chip="#121d2f", chiptext="#79c0ff",
                 keychip="#1c2128", keychiptext="#9198a1"),
}
FONT = "-apple-system, BlinkMacSystemFont, 'Segoe UI', 'Noto Sans', Helvetica, Arial, sans-serif"
WIDTH = 900
COLUMNS = 3
TILE = 276          # a tile's width
GUTTER = 36         # the air between tiles
PAD_HEIGHT = 128    # the trackpad drawn in a tile
FINGER = 11         # a fingertip's radius


def finger(x, y, colour, ghost=False):
    """A fingertip, or where it was."""
    if ghost:
        return (f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{FINGER}" fill="none" stroke="{colour}" '
                f'stroke-width="1.5" stroke-dasharray="3 3" opacity="0.7"/>')
    return f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{FINGER}" fill="{colour}"/>'


def arrow(x1, y1, x2, y2, colour):
    """A straight arrow, with a head at its end."""
    angle = math.atan2(y2 - y1, x2 - x1)
    head = 7
    left = (x2 - head * math.cos(angle - 0.5), y2 - head * math.sin(angle - 0.5))
    right = (x2 - head * math.cos(angle + 0.5), y2 - head * math.sin(angle + 0.5))
    return (f'<path d="M{x1:.1f},{y1:.1f} L{x2:.1f},{y2:.1f} M{left[0]:.1f},{left[1]:.1f} L{x2:.1f},{y2:.1f} '
            f'L{right[0]:.1f},{right[1]:.1f}" fill="none" stroke="{colour}" stroke-width="2" '
            f'stroke-linecap="round" stroke-linejoin="round"/>')


def arc(cx, cy, radius, start, end, colour):
    """An arrow along a circle from one angle to another, in degrees, clockwise on the page."""
    a, b = math.radians(start), math.radians(end)
    x1, y1 = cx + radius * math.cos(a), cy + radius * math.sin(a)
    x2, y2 = cx + radius * math.cos(b), cy + radius * math.sin(b)
    sweep = 1 if end > start else 0
    tangent = b + (math.pi / 2 if sweep else -math.pi / 2)
    head = 7
    left = (x2 - head * math.cos(tangent - 0.5), y2 - head * math.sin(tangent - 0.5))
    right = (x2 - head * math.cos(tangent + 0.5), y2 - head * math.sin(tangent + 0.5))
    return (f'<path d="M{x1:.1f},{y1:.1f} A{radius},{radius} 0 0 {sweep} {x2:.1f},{y2:.1f} '
            f'M{left[0]:.1f},{left[1]:.1f} L{x2:.1f},{y2:.1f} L{right[0]:.1f},{right[1]:.1f}" fill="none" '
            f'stroke="{colour}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>')


def ripple(x, y, colour):
    """The mark of a tap."""
    return "".join(
        f'<circle cx="{x:.1f}" cy="{y:.1f}" r="{FINGER + grow}" fill="none" stroke="{colour}" '
        f'stroke-width="1.5" opacity="{opacity}"/>' for grow, opacity in ((6, 0.55), (12, 0.25)))


# What is drawn on each trackpad, in a box of 276 by 128 with its middle at (138, 64).
def one_finger(c):
    return (finger(96, 82, c, ghost=True) + arrow(108, 76, 158, 50, c) + finger(172, 44, c))


def two_fingers_scroll(c):
    return (finger(118, 88, c, ghost=True) + finger(158, 88, c, ghost=True)
            + arrow(118, 74, 118, 52, c) + arrow(158, 74, 158, 52, c)
            + finger(118, 38, c) + finger(158, 38, c))


def pinch(c):
    return (finger(124, 72, c, ghost=True) + finger(152, 56, c, ghost=True)
            + arrow(114, 78, 92, 91, c) + arrow(162, 50, 184, 37, c)
            + finger(80, 98, c) + finger(196, 30, c))


def turn(c):
    # Each finger a fifth of the way round the middle of the pair.
    def at(degrees):
        return 138 + 40 * math.cos(math.radians(degrees)), 64 + 40 * math.sin(math.radians(degrees))
    return (finger(*at(0), c, ghost=True) + finger(*at(180), c, ghost=True)
            + arc(138, 64, 40, 19, 50, c) + arc(138, 64, 40, 199, 230, c)
            + finger(*at(70), c) + finger(*at(250), c))


def three_tap(c):
    return "".join(ripple(x, y, c) + finger(x, y, c) for x, y in ((104, 70), (138, 58), (172, 70)))


def three_swipe(c):
    return ("".join(finger(x, 92, c, ghost=True) for x in (104, 138, 172))
            + "".join(arrow(x, 78, x, 54, c) for x in (104, 138, 172))
            + "".join(finger(x, 40, c) for x in (104, 138, 172)))


# (what is drawn, the fingers, what they do, how it reaches the Mac)
OWN, KEYS, POINTER = "the Mac’s own gesture", "sent as its keys", "the pointer and its button"
TILES = [
    (one_finger, "One finger", ["Moves the pointer. A tap clicks,", "a tap and a half drags."], POINTER),
    (two_fingers_scroll, "Two fingers", ["Scroll, and coast when let go.", "A tap is a right-click."], OWN),
    (pinch, "A pinch", ["Zooms a photo, a map or a page", "around the pointer."], OWN),
    (turn, "A turn", ["Rotates what is under", "the pointer."], OWN),
    (three_tap, "Three fingers, tapped", ["Look up the word under", "the pointer."], OWN),
    (three_swipe, "Three or four, swiped", ["Mission Control, App Exposé,", "and the next Space."], KEYS),
]


def draw(theme):
    t = THEMES[theme]
    rows = math.ceil(len(TILES) / COLUMNS)
    tile_height = PAD_HEIGHT + 126
    top = 38
    height = top + rows * tile_height - 8
    out = [
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{WIDTH}" height="{height}" viewBox="0 0 {WIDTH} {height}" '
        f'font-family="{FONT}" role="img" aria-labelledby="title">',
        '<title id="title">The trackpad’s gestures: one finger moves the pointer and clicks; two fingers scroll '
        'and coast; a pinch zooms and a turn rotates on the Mac as its own gestures; three fingers tapped look a '
        'word up; three or four swiped go to Mission Control, App Exposé and the next Space, sent as keys.</title>',
        f'<rect width="{WIDTH}" height="{height}" fill="{t["surface"]}"/>',
        f'<text x="0" y="16" font-size="13" fill="{t["muted"]}">What fingers on the trackpad do, and how each '
        'reaches the Mac</text>',
    ]
    for index, (figure, name, lines, how) in enumerate(TILES):
        x = (index % COLUMNS) * (TILE + GUTTER)
        y = top + (index // COLUMNS) * tile_height
        colour = t["keys"] if how == KEYS else t["finger"]
        out.append(f'<g transform="translate({x},{y})">')
        out.append(f'<rect x="0.5" y="0.5" width="{TILE - 1}" height="{PAD_HEIGHT - 1}" rx="16" fill="{t["pad"]}" '
                   f'stroke="{t["edge"]}"/>')
        out.append(figure(colour))
        out.append(f'<text x="2" y="{PAD_HEIGHT + 25}" font-size="14.5" font-weight="600" fill="{t["text"]}">'
                   f'{name}</text>')
        for line, text in enumerate(lines):
            out.append(f'<text x="2" y="{PAD_HEIGHT + 47 + line * 18}" font-size="13" fill="{t["muted"]}">{text}</text>')
        if how:
            # Said in words as well as in colour, under what the fingers do.
            fill, ink = (t["chip"], t["chiptext"]) if how == OWN else (t["keychip"], t["keychiptext"])
            width = 6.6 * len(how) + 18
            chip_top = PAD_HEIGHT + 47 + len(lines) * 18 - 4
            out.append(f'<rect x="0" y="{chip_top}" width="{width:.1f}" height="21" rx="10.5" fill="{fill}"/>')
            out.append(f'<text x="{width / 2:.1f}" y="{chip_top + 14.5}" font-size="11.5" font-weight="500" '
                       f'text-anchor="middle" fill="{ink}">{how}</text>')
        out.append('</g>')
    out.append('</svg>')
    return "\n".join(out) + "\n"


def main():
    directory = Path(sys.argv[1] if len(sys.argv) > 1 else "docs/images")
    for theme in THEMES:
        path = directory / f"trackpad-{theme}.svg"
        path.write_text(draw(theme), encoding="utf-8")
        print(path)


if __name__ == "__main__":
    main()
