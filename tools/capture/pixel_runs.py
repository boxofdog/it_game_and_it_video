"""Live check: are the game's pixels even blocks on a real screen grab?

    python3 tools/capture/pixel_runs.py <screen.png> <pixel size>

Walks rows across the middle of the 3D picture and measures each run of one
colour; every run must be a whole multiple of the pixel size (the first run of
each row, cut off by the sampling window, is skipped). Prints the tally and
exits 1 on any uneven run. Grab the screen with live_check.sh.
"""
import sys
from collections import Counter

from PIL import Image


def uneven(path, size):
    image = Image.open(path).convert("RGB")
    width, height = image.size
    runs = Counter()
    for y in range(height * 5 // 14, height * 13 // 14, 37):
        previous, length, first = None, 0, True
        for x in range(width * 11 // 25, width * 24 // 25):
            colour = image.getpixel((x, y))
            if colour == previous:
                length += 1
                continue
            if previous is not None and not first:
                runs[length] += 1
            first = previous is None
            previous, length = colour, 1
    bad = sum(n for run, n in runs.items() if run % size)
    return bad, sum(runs.values()), sorted(runs.items())[:8]


if __name__ == "__main__":
    bad, total, sample = uneven(sys.argv[1], int(sys.argv[2]))
    print(f"{bad} of {total} runs uneven (run length: count {sample})")
    sys.exit(1 if bad else 0)
