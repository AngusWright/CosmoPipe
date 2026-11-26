"""Standalone native LDAC build and catalogue regressions.

Set LDAC_REFERENCE_BIN to compare with an existing THELI LDAC installation.
Builds and installations use temporary directories, never a Conda environment.
"""

import hashlib
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

import numpy as np
from astropy.io import fits


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "ldactools_v1.6.1"
PROGRAMS = (
    "asctoldac", "associate", "ldacaddkey", "ldacaddmask", "ldacaddtab",
    "ldaccalc", "ldaccheck", "ldaccomment", "ldacconv", "ldacdelkey",
    "ldacdeltab", "ldacdesc", "ldacfilter", "ldacjoinkey", "ldacminmax",
    "ldacpaste", "ldacputxy", "ldacrenkey", "ldacrentab", "ldacsort",
    "ldacsplit", "ldacstats", "ldactestexist", "ldactoasc", "ldactoskycat",
    "make_join", "make_ssc", "select_overlaps",
)


def catalogue_fixture(directory, rows=1000):
    """Create deterministic, mixed-type LDAC data with two valid fields."""
    directory = Path(directory)
    rng = np.random.default_rng(1641)
    half = rows // 2
    columns = [
        fits.Column(name="SeqNr", format="J", array=np.arange(1, rows + 1)),
        fits.Column(name="FIELD_POS", format="I",
                    array=np.where(np.arange(rows) < half, 1, 2)),
        fits.Column(name="X", format="D", unit="deg", array=rng.random(rows)),
        fits.Column(name="Y", format="E", array=rng.random(rows)),
        fits.Column(name="weight", format="D", array=rng.random(rows)),
        fits.Column(name="FLAGS", format="I", array=np.arange(rows) % 4),
        fits.Column(name="VECTOR", format="3E", array=rng.random((rows, 3))),
        fits.Column(name="NAME", format="12A", array=np.full(rows, "source")),
        fits.Column(name="GOOD", format="L", array=np.arange(rows) % 2 == 0),
    ]
    objects = fits.BinTableHDU.from_columns(columns, name="OBJECTS")
    fields = fits.BinTableHDU.from_columns([
        fits.Column(name="OBJECT_POS", format="J", array=[1, half + 1]),
        fits.Column(name="OBJECT_COUNT", format="J", array=[half, rows - half]),
    ], name="FIELDS")
    primary = fits.PrimaryHDU()
    primary.header["ORIGIN"] = "CosmoPipe LDAC regression"
    primary.header.add_history("Retain this input history")
    catalogue = directory / "input.cat"
    fits.HDUList([primary, fields, objects]).writeto(catalogue, overwrite=True)
    prototype = directory / "prototype.cat"
    joined = fits.BinTableHDU.from_columns([
        fits.Column(name="JOINED", format="D", array=np.arange(rows) * 0.5),
    ], name="OBJECTS")
    extra = fits.BinTableHDU.from_columns([
        fits.Column(name="VALUE", format="D", array=[42.]),
    ], name="EXTRA")
    fits.HDUList([fits.PrimaryHDU(), joined, extra]).writeto(
        prototype, overwrite=True
    )
    (directory / "comment.txt").write_text("LDAC regression comment\n")
    (directory / "input.asc").write_text("1.5\n2.5\n-3.25\n")
    (directory / "ascii.conf").write_text(
        'COL_NAME = X\nCOL_TTYPE = DOUBLE\nCOL_HTYPE = FLOAT\n'
        'COL_COMM = "coordinate"\nCOL_UNIT = "deg"\nCOL_DEPTH = 1\n'
    )
    for name in ("image1.fits", "image2.fits"):
        fits.PrimaryHDU(np.zeros((32, 32), dtype=np.float32)).writeto(
            directory / name, overwrite=True
        )
    return catalogue, prototype


def catalogue_operations(catalogue, prototype, output):
    """Operations used by CosmoPipe, sharing identical paths for comparisons."""
    source = ["-i", str(catalogue)]
    write = source + ["-o", str(output)]
    return {
        "filter": ("ldacfilter", write + [
            "-t", "OBJECTS", "-c", "((X>0.2)AND(X<0.8));"]),
        "filter-empty": ("ldacfilter", write + [
            "-t", "OBJECTS", "-c", "(X>2);"]),
        "filter-all": ("ldacfilter", write + [
            "-t", "OBJECTS", "-c", "(X>=0);"]),
        "filter-mask": ("ldacfilter", write + [
            "-t", "OBJECTS", "-c", "(FLAGS<1);", "-m", "SELECTED"]),
        "calculate": ("ldaccalc", write + [
            "-t", "OBJECTS", "-c", "(X+Y);",
            "-n", "SUM", "sum of coordinates", "-k", "FLOAT"]),
        "add-key": ("ldacaddkey", write + [
            "-t", "OBJECTS", "-k", "ADDED", "7", "SHORT", "constant"]),
        "delete-key": ("ldacdelkey", write + [
            "-t", "OBJECTS", "-k", "VECTOR", "NAME"]),
        "rename-key": ("ldacrenkey", write + [
            "-t", "OBJECTS", "-k", "X", "RENAMED"]),
        "join-key": ("ldacjoinkey", write + [
            "-p", str(prototype), "-t", "OBJECTS", "-k", "JOINED"]),
        "rename-table": ("ldacrentab", write + ["-t", "OBJECTS", "SOURCES"]),
        "delete-table": ("ldacdeltab", write + ["-t", "FIELDS"]),
        "add-table": ("ldacaddtab", write + ["-p", str(prototype), "-t", "EXTRA"]),
        "paste": ("ldacpaste", [
            "-i", str(catalogue), str(catalogue), "-o", str(output)]),
        "comment": ("ldaccomment", write + [
            "-c", str(Path(catalogue).parent / "comment.txt")]),
        "sort": ("ldacsort", write + ["-t", "OBJECTS", "-SORT_COL", "X"]),
        "sort-reverse": ("ldacsort", write + [
            "-t", "OBJECTS", "-r", "-SORT_COL", "X"]),
        "ascii-to-ldac": ("asctoldac", [
            "-i", str(Path(catalogue).parent / "input.asc"),
            "-c", str(Path(catalogue).parent / "ascii.conf"),
            "-o", str(output), "-t", "OBJECTS"]),
    }


def read_operations(catalogue):
    source = ["-i", str(catalogue)]
    return {
        "describe": ("ldacdesc", source + ["-t", "OBJECTS"]),
        "check": ("ldaccheck", [
            "-i", str(Path(catalogue).parent / "image1.fits"),
            str(Path(catalogue).parent / "image2.fits")]),
        "exists": ("ldactestexist", source + ["-t", "OBJECTS", "-k", "X"]),
        "ascii": ("ldactoasc", source + [
            "-t", "OBJECTS", "-k", "SeqNr", "X", "-b", "-q"]),
        "statistics": ("ldacstats", source + [
            "-t", "OBJECTS", "-k", "X", "-w", "weight"]),
        "minmax": ("ldacminmax", source + ["-t", "OBJECTS", "-SORT_COL", "X"]),
    }


def run_tool(binaries, tool, arguments, cwd):
    return subprocess.run(
        [str(Path(binaries) / tool), *map(str, arguments)],
        cwd=cwd, capture_output=True, timeout=120,
    )


def normalized_messages(result, binaries):
    text = (result.stdout + result.stderr).decode(errors="replace")
    text = text.replace(str(Path(binaries)), "<BIN>")
    return re.sub(
        r"[A-Z][a-z]{2}\s+\d{1,2} \d{4}(?:;\s*\d{2}:\d{2}:\d{2})?",
        "<BUILD_TIMESTAMP>", text,
    )


def compare_catalogues(left, right):
    """Compare every value and header card, normalizing only HISTORY metadata."""
    with fits.open(left, memmap=False) as a, fits.open(right, memmap=False) as b:
        if len(a) != len(b):
            raise AssertionError("Different number of FITS extensions")
        for x, y in zip(a, b):
            np.testing.assert_equal(x.name, y.name)
            cards_x = [(c.keyword, c.value, c.comment) for c in x.header.cards
                       if c.keyword != "HISTORY"]
            cards_y = [(c.keyword, c.value, c.comment) for c in y.header.cards
                       if c.keyword != "HISTORY"]
            np.testing.assert_equal(cards_x, cards_y)
            history_x = list(x.header.get("HISTORY", []))
            history_y = list(y.header.get("HISTORY", []))
            def normalized_history(history):
                return [
                    re.sub(
                        r"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}|"
                        r"\d{2}/\d{2}/\d{2,4} \d{2}:\d{2}",
                        "<EXECUTION_TIMESTAMP>", line,
                    ) for line in history
                ]
            np.testing.assert_equal(normalized_history(history_x),
                                    normalized_history(history_y))
            if x.data is None:
                assert y.data is None
            elif x.data.dtype.names:
                np.testing.assert_equal(x.columns.names, y.columns.names)
                for name in x.columns.names:
                    if x.name == "COMMENT" and name == "TIMESTAMP":
                        for values in (x.data[name], y.data[name]):
                            assert all(re.fullmatch(
                                r"\d{2}/\d{2}/\d{4} \d{2}:\d{2}",
                                v[:16].decode() if isinstance(v, bytes) else v[:16]
                            ) for v in values)
                    else:
                        np.testing.assert_array_equal(x.data[name], y.data[name])
            else:
                np.testing.assert_array_equal(x.data, y.data)


class StandaloneLdacTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.temporary = tempfile.TemporaryDirectory(prefix="cosmopipe-ldac-")
        cls.directory = Path(cls.temporary.name)
        cls.checkout = cls.directory / "checkout"
        cls.source = cls.checkout / SOURCE.name
        shutil.copytree(SOURCE, cls.source, ignore=shutil.ignore_patterns(".build"))
        cls.runroot = cls.directory / "run"
        cls.build = cls.runroot / "INSTALL" / SOURCE.name / "build"
        cls.binaries = cls.build / "bin"
        cls.env = {key: value for key, value in os.environ.items()
                   if key not in ("CC", "AR", "CPPFLAGS", "CFLAGS", "LDFLAGS",
                                  "LDLIBS", "MAKEFLAGS")}
        result = subprocess.run(
            ["make", "-C", str(cls.source), "-j4", "CC=cc",
             f"BUILD_DIR={cls.build}"],
            env=cls.env, text=True, capture_output=True, timeout=180,
        )
        if result.returncode:
            cls.temporary.cleanup()
            raise RuntimeError(result.stdout + result.stderr)
        cls.catalogue, cls.prototype = catalogue_fixture(cls.directory)
        cls.output = cls.directory / "output.cat"

    @classmethod
    def tearDownClass(cls):
        cls.temporary.cleanup()

    def assert_success(self, tool, arguments):
        result = run_tool(self.binaries, tool, arguments, self.directory)
        self.assertEqual(result.returncode, 0, normalized_messages(result, self.binaries))
        return result

    def test_complete_build_without_theli(self):
        self.assertEqual({path.name for path in self.binaries.iterdir()},
                         set(PROGRAMS))
        self.assertFalse((self.checkout / "theli-1.6.1.tgz").exists())
        for path in self.source.rglob("*"):
            if path.is_file():
                self.assertEqual(path.read_bytes(),
                                 (SOURCE / path.relative_to(self.source)).read_bytes())

    def test_master_install_block_without_conda_or_tarball(self):
        block = (ROOT / "COSMOPIPE_MASTER_INSTALL.sh").read_text().split(
            "#Install standalone LDAC tools {{{", 1
        )[1].split("#}}}", 1)[0]
        mockbin = self.directory / "mockbin"
        mockbin.mkdir()
        conda = mockbin / "conda"
        conda.write_text(
            '#!/bin/sh\n[ "$1" = run ] && [ "$2" = -n ] || exit 99\n'
            'shift 3\nexec "$@"\n'
        )
        conda.chmod(0o755)
        result = subprocess.run(
            ["bash", "-eo", "pipefail", "-c",
             "_message() { :; }\n" + block],
            cwd=self.directory,
            env={**self.env, "PATH": f"{mockbin}:{self.env['PATH']}",
                 "CC": "cc", "PACKROOT": str(self.checkout),
                 "RUNROOT": str(self.runroot), "MACHINE": "Linux_64",
                 "CONDAPIPENAME": "do-not-modify"},
            text=True, capture_output=True, timeout=180,
        )
        log = self.runroot / "INSTALL" / "LDAC_install.log"
        self.assertEqual(result.returncode, 0, result.stderr + log.read_text())
        installed = self.runroot / "INSTALL" / "theli-1.6.1" / "bin" / "Linux_64"
        self.assertEqual({p.name for p in installed.iterdir()}, set(PROGRAMS))
        for name in PROGRAMS:
            self.assertEqual((installed / name).read_bytes(),
                             (self.binaries / name).read_bytes())
        self.assertTrue((self.runroot / "INSTALL" / SOURCE.name / "share" /
                         "doc" / SOURCE.name / "LICENSE_not_eclipsetools").is_file())
        self.assertFalse((self.runroot / "INSTALL" / "theli-1.6.1" /
                          "pipesetup").exists())

    def test_filter_preserves_values_and_fields(self):
        arguments = catalogue_operations(
            self.catalogue, self.prototype, self.output
        )["filter"][1]
        self.assert_success("ldacfilter", arguments)
        with fits.open(self.catalogue) as original, fits.open(self.output) as output:
            data = original["OBJECTS"].data
            keep = (data["X"] > 0.2) & (data["X"] < 0.8)
            for name in data.names:
                # The original LDAC library stores logical FITS fields as
                # byte-valued ASCII T/F, rather than preserving the L format.
                expected = (np.where(data[name][keep], ord("T"), ord("F"))
                            if name == "GOOD" else data[name][keep])
                np.testing.assert_array_equal(output["OBJECTS"].data[name],
                                              expected)
            self.assertEqual(output["FIELDS"].data["OBJECT_COUNT"].sum(), keep.sum())

    def test_calculation_rename_and_join(self):
        operations = catalogue_operations(self.catalogue, self.prototype, self.output)
        for name in ("calculate", "rename-key", "join-key"):
            with self.subTest(operation=name):
                tool, arguments = operations[name]
                self.assert_success(tool, arguments)
                with fits.open(self.catalogue) as original, fits.open(self.output) as output:
                    data = output["OBJECTS"].data
                    if name == "calculate":
                        np.testing.assert_allclose(
                            data["SUM"], original["OBJECTS"].data["X"] +
                            original["OBJECTS"].data["Y"], rtol=1e-6,
                        )
                    elif name == "rename-key":
                        self.assertNotIn("X", data.names)
                        np.testing.assert_array_equal(data["RENAMED"],
                                                      original["OBJECTS"].data["X"])
                    else:
                        np.testing.assert_array_equal(data["JOINED"],
                                                      np.arange(len(data)) * 0.5)

    def test_missing_column_fails(self):
        result = run_tool(self.binaries, "ldactestexist",
                          ["-i", self.catalogue, "-t", "OBJECTS", "-k", "ABSENT"],
                          self.directory)
        self.assertNotEqual(result.returncode, 0)

    def test_ascii_conversion(self):
        tool, arguments = catalogue_operations(
            self.catalogue, self.prototype, self.output
        )["ascii-to-ldac"]
        self.assert_success(tool, arguments)
        with fits.open(self.output) as result:
            np.testing.assert_array_equal(result["OBJECTS"].data["X"],
                                          [1.5, 2.5, -3.25])

    @unittest.skipUnless(os.environ.get("LDAC_REFERENCE_BIN"),
                         "Set LDAC_REFERENCE_BIN for differential checks")
    def test_reference_interfaces_and_catalogues(self):
        reference = Path(os.environ["LDAC_REFERENCE_BIN"]).resolve()
        for tool in PROGRAMS:
            with self.subTest(interface=tool):
                old = run_tool(reference, tool, [], self.directory)
                new = run_tool(self.binaries, tool, [], self.directory)
                self.assertEqual(new.returncode, old.returncode)
                self.assertEqual(normalized_messages(new, self.binaries),
                                 normalized_messages(old, reference))
        original_hash = hashlib.sha256(self.catalogue.read_bytes()).digest()
        expected = self.directory / "expected.cat"
        operations = catalogue_operations(self.catalogue, self.prototype, self.output)
        for name, (tool, arguments) in operations.items():
            with self.subTest(operation=name):
                if self.output.exists():
                    self.output.unlink()
                old = run_tool(reference, tool, arguments, self.directory)
                self.assertEqual(old.returncode, 1 if name == "filter-empty" else 0,
                                 normalized_messages(old, reference))
                output_exists = self.output.exists()
                if output_exists:
                    shutil.copyfile(self.output, expected)
                    self.output.unlink()
                new = run_tool(self.binaries, tool, arguments, self.directory)
                self.assertEqual(new.returncode, old.returncode)
                self.assertEqual(normalized_messages(new, self.binaries),
                                 normalized_messages(old, reference))
                self.assertEqual(self.output.exists(), output_exists)
                if output_exists:
                    compare_catalogues(expected, self.output)
        for name, (tool, arguments) in read_operations(self.catalogue).items():
            with self.subTest(read_operation=name):
                old = run_tool(reference, tool, arguments, self.directory)
                self.assertEqual(old.returncode, 0, normalized_messages(old, reference))
                new = self.assert_success(tool, arguments)
                self.assertEqual(normalized_messages(new, self.binaries),
                                 normalized_messages(old, reference))
        self.assertEqual(hashlib.sha256(self.catalogue.read_bytes()).digest(),
                         original_hash)


if __name__ == "__main__":
    unittest.main()
