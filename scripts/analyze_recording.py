#!/usr/bin/env python3
"""Summarize observed 256x384 UYVY recording; candidate plane is not temperature."""
import argparse
import hashlib
import math
import struct
from pathlib import Path

WIDTH = 256
HEIGHT = 192
PLANE_BYTES = WIDTH * HEIGHT * 2
FRAME_BYTES = PLANE_BYTES * 2


def correlation(x, y):
    mx, my = sum(x) / len(x), sum(y) / len(y)
    cross = sum((a - mx) * (b - my) for a, b in zip(x, y))
    xx = sum((a - mx) ** 2 for a in x)
    yy = sum((b - my) ** 2 for b in y)
    return cross / math.sqrt(xx * yy) if xx and yy else None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('recording', type=Path)
    parser.add_argument('--frame', type=int, default=125, help='zero-based frame to examine')
    args = parser.parse_args()
    size = args.recording.stat().st_size
    count, tail = divmod(size, FRAME_BYTES)
    if args.frame < 0 or args.frame >= count:
        parser.error('requested frame is outside the complete frames')
    sha = hashlib.sha256()
    leading_blank = 0
    blank_prefix = True
    with args.recording.open('rb') as stream:
        for index in range(count):
            data = stream.read(FRAME_BYTES)
            sha.update(data)
            luminance = data[1:PLANE_BYTES:2]
            # This describes one observed pattern, not a universal validity rule.
            if blank_prefix and not any(luminance):
                leading_blank += 1
            else:
                blank_prefix = False
            if index == args.frame:
                candidate = data[PLANE_BYTES:]
                be = struct.unpack(f'>{WIDTH * HEIGHT}H', candidate)
                le = struct.unpack(f'<{WIDTH * HEIGHT}H', candidate)
                print(f'frame={index} luma_range={min(luminance)}..{max(luminance)}')
                print(f'candidate_be_range={min(be)}..{max(be)} correlation={correlation(luminance, be)}')
                print(f'candidate_le_range={min(le)}..{max(le)} correlation={correlation(luminance, le)}')
        sha.update(stream.read())
    print(f'bytes={size} frames={count} trailing_bytes={tail} sha256={sha.hexdigest()}')
    print(f'leading_frames_with_all_zero_luma={leading_blank} (observed pattern, not a universal validity rule)')


if __name__ == '__main__':
    main()
