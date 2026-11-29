#!/usr/bin/env python3
"""Paints an icon's light background the system's dark background, for the Dark icon style.

An icon drawn by its own artwork puts it on a light panel — white, cream, pale blue — that covers the
tile inside the rounded corners. In the dark icon style the Home Screen wants that panel dark and the
artwork unchanged, so the panel is repainted #1C1C1E.

By default the panel is found from the picture's border: the transparent surround and the light fill
inside it are walked in from the edge, so white that belongs to the drawing — a logo, a highlight
enclosed by the artwork — is left as it is.

  icon-dark.py in.png out.png [--all]

With --all nothing is walked: every large light area is repainted wherever it sits, for a panel enclosed
by the artwork (a white field around a wreath). Small light areas are left alone, so a white logo keeps
its colour.

Nothing is written and the exit status is 1 when the picture has no light background worth repainting,
which is how an icon that is already dark says it needs no Dark rendition.
"""
import os
import struct
import subprocess
import sys
import tempfile

DARK = (0x1C, 0x1C, 0x1E)   # the dark app background the panel takes
LIGHT = 200                 # a channel at or above this reads as part of a light panel
AREA = 0.05                 # the panel has to cover this much of the tile to be worth repainting


def read_bmp(png):
    path = tempfile.mktemp(suffix=".bmp")
    subprocess.run(["sips", "-s", "format", "bmp", png, "--out", path], check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    with open(path, "rb") as handle:
        data = bytearray(handle.read())
    os.unlink(path)
    offset, = struct.unpack_from("<I", data, 10)
    width, height = struct.unpack_from("<ii", data, 18)
    depth, = struct.unpack_from("<H", data, 28)
    if depth not in (24, 32) or width <= 0 or height == 0:
        raise SystemExit("icon-dark: unexpected bitmap")
    return data, offset, width, abs(height), depth // 8, ((width * (depth // 8)) + 3) // 4 * 4, height < 0


def main():
    if len(sys.argv) < 3:
        raise SystemExit(__doc__)
    source, destination = sys.argv[1], sys.argv[2]
    everywhere = "--all" in sys.argv[3:]
    data, offset, width, height, bpp, stride, topdown = read_bmp(source)
    tile = width * height
    needed = tile * AREA

    def start(x, y):
        return offset + (y if topdown else height - 1 - y) * stride + x * bpp

    def light(index):
        alpha = data[index + 3] if bpp == 4 else 255
        return alpha > 40 and min(data[index + 2], data[index + 1], data[index]) >= LIGHT

    def clear(index):
        alpha = data[index + 3] if bpp == 4 else 255
        return alpha < 12

    def paint(index):
        # The colour changes, the transparency does not, so an anti-aliased rim stays soft.
        data[index], data[index + 1], data[index + 2] = DARK[2], DARK[1], DARK[0]

    seen = bytearray(tile)
    painted = 0

    if everywhere:
        # Every large light area, found by growing each one: a panel around a wreath is one big area even
        # though nothing outside it is reachable, and a white logo is a small one and stays white.
        for first in range(tile):
            if seen[first]:
                continue
            x, y = first % width, first // width
            if not light(start(x, y)):
                seen[first] = 1
                continue
            region = [first]
            seen[first] = 1
            step = 0
            while step < len(region):
                spot = region[step]
                step += 1
                cx, cy = spot % width, spot // width
                for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
                    if 0 <= nx < width and 0 <= ny < height:
                        neighbour = ny * width + nx
                        if not seen[neighbour] and light(start(nx, ny)):
                            seen[neighbour] = 1
                            region.append(neighbour)
            if len(region) >= needed:
                for spot in region:
                    paint(start(spot % width, spot // width))
                    painted += 1
    else:
        edge = [(x, 0) for x in range(width)] + [(x, height - 1) for x in range(width)]
        edge += [(0, y) for y in range(height)] + [(width - 1, y) for y in range(height)]
        while edge:
            x, y = edge.pop()
            if x < 0 or y < 0 or x >= width or y >= height:
                continue
            spot = y * width + x
            if seen[spot]:
                continue
            seen[spot] = 1
            index = start(x, y)
            # The light panel meets the transparent surround across an anti-aliased rim, whose pixels
            # are white at partial alpha: reading alpha alone would stop the walk there and paint
            # nothing.
            if not (clear(index) or light(index)):
                continue
            if light(index):
                paint(index)
                painted += 1
            edge += ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1))

    if painted < needed:
        return 1
    scratch = tempfile.mktemp(suffix=".bmp")
    with open(scratch, "wb") as handle:
        handle.write(data)
    subprocess.run(["sips", "-s", "format", "png", scratch, "--out", destination], check=True,
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    os.unlink(scratch)
    return 0


if __name__ == "__main__":
    sys.exit(main())
