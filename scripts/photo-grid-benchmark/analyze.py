#!/usr/bin/env python3
"""Summarise photo grid benchmark runs recorded with the frame probe.

Each argument is a run directory named `<variant>-<run>` that holds the probe's `frames.txt` and the test's
`marks.txt`. Runs of the same variant are pooled. Hitch time is the sum of every frame's overrun past its expected
duration; Apple rates under 5 ms of hitch per second as good and over 10 as critical.
"""

import os
import statistics
import sys


def load(directory):
    frames = []
    with open(os.path.join(directory, "frames.txt")) as file:
        for line in file:
            parts = line.split()
            if parts and parts[0] == "F":
                frames.append((float(parts[1]), float(parts[2]), float(parts[3])))
    spans = {}
    with open(os.path.join(directory, "marks.txt")) as file:
        for line in file:
            _, time, edge, kind, iteration = line.split()
            spans.setdefault((kind, int(iteration)), {})[edge] = float(time)
    return frames, spans


def measure(frames, start, end):
    # A frame belongs to the span it ends in.
    inside = [frame for frame in frames if start <= frame[0] <= end]
    hitch = sum(max(0.0, interval - expected) for _, interval, expected in inside)
    return {
        "hitch_ms": hitch,
        "ratio": hitch / (end - start),
        "long": sum(interval > 100 for _, interval, _ in inside),
        "worst": max((interval for _, interval, _ in inside), default=0.0),
    }


def describe(values):
    return f"median {statistics.median(values):.1f} (range {min(values):.1f}-{max(values):.1f}, n={len(values)})"


def main(directories):
    results = {}
    for directory in directories:
        variant = os.path.basename(os.path.normpath(directory)).rsplit("-", 1)[0]
        frames, spans = load(directory)
        for (kind, _), edges in sorted(spans.items()):
            if "S" in edges and "E" in edges:
                results.setdefault((variant, kind), []).append(measure(frames, edges["S"], edges["E"]))
    for variant in sorted({variant for variant, _ in results}):
        print(f"== {variant}")
        flings = results.get((variant, "fling"), [])
        if flings:
            print("  fling hitch ms/s    ", describe([span["ratio"] for span in flings]))
            print("  fling frames >100 ms", describe([span["long"] for span in flings]),
                  f" worst frame {max(span['worst'] for span in flings):.0f} ms")
        opens = results.get((variant, "open"), [])
        if opens:
            print("  open hitch ms       ", describe([span["hitch_ms"] for span in opens]),
                  f" worst frame {max(span['worst'] for span in opens):.0f} ms")


if __name__ == "__main__":
    main(sys.argv[1:])
