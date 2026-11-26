"""Compare standalone and existing native LDAC outputs and wall-clock timings."""

import argparse
import hashlib
import json
import math
from pathlib import Path
import statistics
import subprocess
import tempfile
import time

from test_ldactools import (
    PROGRAMS, catalogue_fixture, catalogue_operations, compare_catalogues,
    normalized_messages, read_operations, run_tool,
)


def positive_int(value):
    number = int(value)
    if number < 1:
        raise argparse.ArgumentTypeError("must be a positive integer")
    return number


def benchmark(args, directory):
    reference = args.reference_bin.resolve()
    candidate = args.candidate_bin.resolve()
    for binaries in (reference, candidate):
        for tool in PROGRAMS:
            if not (binaries / tool).is_file():
                raise FileNotFoundError(binaries / tool)
    catalogue, prototype = catalogue_fixture(directory, args.rows)
    output = directory / "output.cat"
    expected = directory / "expected.cat"
    operations = catalogue_operations(catalogue, prototype, output)
    # Empty selection is an intentional failure; the small ASCII fixture is
    # covered by regressions rather than by a large-catalogue timing.
    for name in ("filter-empty", "ascii-to-ldac"):
        operations.pop(name)
    reads = read_operations(catalogue)
    operations.update(reads)
    report = {
        "rows": args.rows, "repeats": args.repeats,
        "reference_bin": str(reference), "candidate_bin": str(candidate),
        "reference_sha256": {
            tool: hashlib.sha256((reference / tool).read_bytes()).hexdigest()
            for tool in PROGRAMS
        },
        "candidate_sha256": {
            tool: hashlib.sha256((candidate / tool).read_bytes()).hexdigest()
            for tool in PROGRAMS
        },
        "measurements": [],
    }
    for name, (tool, arguments) in operations.items():
        # Validate the full data and headers before timing. ASCII output is
        # compared on a smaller fixture to avoid retaining large text buffers.
        if name != "ascii":
            old = run_tool(reference, tool, arguments, directory)
            if old.returncode:
                raise RuntimeError(normalized_messages(old, reference))
            if name not in reads:
                expected.write_bytes(output.read_bytes())
            new = run_tool(candidate, tool, arguments, directory)
            if new.returncode:
                raise RuntimeError(normalized_messages(new, candidate))
            if normalized_messages(old, reference) != normalized_messages(new, candidate):
                raise AssertionError(f"{name}: different command output")
            if name not in reads:
                compare_catalogues(expected, output)
        samples = [[], []]
        for repeat in range(args.repeats):
            # Alternate order to reduce filesystem-cache and scheduler bias.
            for index in ((0, 1) if repeat % 2 == 0 else (1, 0)):
                binaries = (reference, candidate)[index]
                start = time.perf_counter()
                result = subprocess.run(
                    [str(binaries / tool), *arguments], cwd=directory,
                    stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,
                    timeout=120,
                )
                elapsed = time.perf_counter() - start
                if result.returncode:
                    raise RuntimeError(result.stderr.decode(errors="replace"))
                samples[index].append(elapsed)
        old_median, new_median = map(statistics.median, samples)
        ratio = new_median / old_median
        # Process startup dominates metadata-only commands; report them but
        # do not interpret millisecond jitter as a throughput regression.
        meaningful = old_median >= 0.02
        report["measurements"].append({
            "operation": name, "tool": tool, "reference_seconds": samples[0],
            "candidate_seconds": samples[1], "reference_median": old_median,
            "candidate_median": new_median, "candidate_over_reference": ratio,
            "throughput_measurement": meaningful,
        })
        print(f"{name:16s} {old_median:8.4f}s -> {new_median:8.4f}s  "
              f"ratio={ratio:.3f}" + ("" if meaningful else " (startup dominated)"),
              flush=True)
    return report


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--reference-bin", required=True, type=Path)
    parser.add_argument("--candidate-bin", required=True, type=Path)
    parser.add_argument("--rows", default=1_000_000, type=positive_int)
    parser.add_argument("--repeats", default=9, type=positive_int)
    parser.add_argument("--max-slowdown", default=1.15, type=float)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    if not math.isfinite(args.max_slowdown) or args.max_slowdown < 1:
        parser.error("--max-slowdown must be finite and at least 1")
    with tempfile.TemporaryDirectory(prefix="ldac-benchmark-") as temp:
        report = benchmark(args, Path(temp))
    args.output.write_text(json.dumps(report, indent=2) + "\n")
    failures = [
        row["operation"] for row in report["measurements"]
        if row["throughput_measurement"] and
        row["candidate_over_reference"] > args.max_slowdown
    ]
    if failures:
        raise SystemExit(f"Slowdown exceeds {args.max_slowdown}: {', '.join(failures)}")
    print("Output equivalence and throughput checks passed.")


if __name__ == "__main__":
    main()
