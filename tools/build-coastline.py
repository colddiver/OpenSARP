#!/usr/bin/env python3
"""Builds OpenSARP/Engine/Coastline.bin, the land mask used to strand drifts on the coast.

Source: GSHHG 2.3.7 (Wessel & Smith, LGPL v3), https://www.soest.hawaii.edu/pwessel/gshhg/
    curl -LO https://www.soest.hawaii.edu/pwessel/gshhg/gshhg-bin-2.3.7.zip
    unzip gshhg-bin-2.3.7.zip gshhs_f.b
    python3 tools/build-coastline.py gshhs_f.b "OpenSARP/Engine/Coastline.bin"

Only level-1 polygons (the land/ocean shoreline) are used, so lakes count as land; Antarctica
(levels 5/6) is left out. Coordinates are rounded to 1e-5 degree (about 1 m).

Format (little-endian):
    "CSLM", u32 version (1)
    u8[8100]    inside bit per 1-degree tile (bit = row*360 + col; row = lat + 90, col = lon + 180)
                for the tile's reference point, its south-west corner + half a quantum each way
    u32 count, then count × (u32 tile, u32 offset, u32 length), offsets from the file start
    raw-deflate blobs, one per tile: varint polylines; per polyline varint points, then zigzag
    varint (dx, dy) in quanta from the previous point (the first from the tile's corner).
    A polyline holds every shoreline segment whose bounding box touches the tile.
"""
import struct, sys, zlib, bisect
from collections import defaultdict

Q = 100_000            # quanta per degree
HALF = 0.5             # reference points sit half a quantum off the grid: never on a vertex

def rings(path):
    d = open(path, 'rb').read()
    o = 0
    while o < len(d):
        h = struct.unpack_from('>11i', d, o); o += 44
        n, level = h[1], h[2] & 255
        if level == 1:
            pts = struct.unpack_from(f'>{2*n}i', d, o)
            ring = []
            px = None
            for i in range(0, 2*n, 2):
                x = pts[i]
                # Longitudes are stored 0..360 and jump at Greenwich: unwrap to a continuous ring.
                if px is not None:
                    while x - px > 180_000_000: x -= 360_000_000
                    while px - x > 180_000_000: x += 360_000_000
                px = x
                p = (round(x / 10), round(pts[i+1] / 10))
                if not ring or ring[-1] != p: ring.append(p)
            if len(ring) > 1 and ring[0] == ring[-1]: ring.pop()
            if len(ring) >= 3: yield ring
        o += 8 * n

def main(src, dst):
    tiles = defaultdict(list)          # tile -> polylines
    crossings = defaultdict(list)      # row -> x of shoreline crossings of the row's reference latitude
    lo, hi = -180 * Q, 180 * Q
    nr = 0
    for ring in rings(src):
        nr += 1
        xs = [p[0] for p in ring]
        w, e = min(xs), max(xs)
        for s in (-360 * Q, 0, 360 * Q):
            if e + s < lo or w + s >= hi: continue
            r = [(x + s, y) for x, y in ring]
            r.append(r[0])
            open_line = {}             # tile -> (polyline, index of its last point)
            for i in range(len(r) - 1):
                (x1, y1), (x2, y2) = r[i], r[i+1]
                # Row reference latitudes this segment crosses (k + half a quantum).
                ya, yb = (y1, y2) if y1 < y2 else (y2, y1)
                k0, k1 = -(-(ya - HALF) // Q), (yb - HALF) // Q
                for k in range(int(k0), int(k1) + 1):
                    yl = k * Q + HALF
                    if ya < yl < yb:
                        crossings[k + 90].append(x1 + (yl - y1) * (x2 - x1) / (y2 - y1))
                c0, c1 = max(min(x1, x2), lo) // Q, min(max(x1, x2), hi - 1) // Q
                if c0 > c1: continue
                r0, r1 = min(y1, y2) // Q, max(y1, y2) // Q
                for col in range(c0, c1 + 1):
                    for row in range(r0, r1 + 1):
                        t = (row + 90) * 360 + (col + 180)
                        ol = open_line.get(t)
                        if ol and ol[1] == i:
                            ol[0].append(r[i+1]); open_line[t] = (ol[0], i + 1)
                        else:
                            line = [r[i], r[i+1]]
                            tiles[t].append(line); open_line[t] = (line, i + 1)
    # Inside bits: even-odd count of crossings west of each reference point.
    bits = bytearray(8100)
    for row, xs in crossings.items():
        xs.sort()
        for col in range(360):
            ref = (col - 180) * Q + HALF
            if bisect.bisect_left(xs, ref) % 2:
                t = row * 360 + col
                bits[t >> 3] |= 1 << (t & 7)
    def varint(v, out):
        while v >= 0x80: out.append((v & 0x7F) | 0x80); v >>= 7
        out.append(v)
    def zz(v): return (v << 1) ^ (v >> 63)
    blobs = []
    for t in sorted(tiles):
        ox, oy = (t % 360 - 180) * Q, (t // 360 - 90) * Q
        out = bytearray(); varint(len(tiles[t]), out)
        for line in tiles[t]:
            varint(len(line), out)
            px, py = ox, oy
            for x, y in line:
                varint(zz(x - px), out); varint(zz(y - py), out); px, py = x, y
        c = zlib.compressobj(9, zlib.DEFLATED, -15)
        blobs.append((t, c.compress(bytes(out)) + c.flush()))
    head = b'CSLM' + struct.pack('<I', 1) + bytes(bits) + struct.pack('<I', len(blobs))
    off = len(head) + 12 * len(blobs)
    dirs, body = bytearray(), bytearray()
    for t, b in blobs:
        dirs += struct.pack('<III', t, off + len(body), len(b)); body += b
    open(dst, 'wb').write(head + dirs + body)
    print(f'{nr} rings, {len(blobs)} tiles, {len(head) + len(dirs) + len(body)} bytes')

if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
