"""Regression tests for the standalone Python LDAC filter."""

from contextlib import redirect_stderr, redirect_stdout
import datetime
import importlib.util
import io
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

from astropy.io import fits
import numpy as np


ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "scripts" / "ldacfilter.py"
spec = importlib.util.spec_from_file_location("ldacfilter", SCRIPT)
ldacfilter = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ldacfilter)


def make_hdu(rows=8, name="OBJECTS", variable=False):
    values = np.arange(rows, dtype=float)
    columns = [
        fits.Column(name="ID", format="J", array=np.arange(rows, dtype=np.int32)),
        fits.Column(name="X", format="D", unit="deg", array=values),
        fits.Column(name="WEIGHT", format="E", array=values.astype(np.float32)),
        fits.Column(name="FLAG", format="L", array=values % 2 == 0),
        fits.Column(name="TEXT", format="8A", array=np.resize(["blue", "red", ""], rows)),
        fits.Column(name="VECTOR", format="3D", dim="(3)",
                    array=values[:, None] + np.arange(3)[None, :]),
        fits.Column(name="SPECIAL", format="D",
                    array=np.resize([-0., np.nan, np.inf, -np.inf], rows)),
        fits.Column(name="UNSIGNED", format="I", bzero=32768,
                    array=np.arange(rows, dtype=np.uint16)),
    ]
    if variable:
        columns.append(fits.Column(name="VARIABLE", format="PJ()", array=np.array([
            np.arange(i % 3, dtype=np.int32) for i in range(rows)
        ], dtype=object)))
    hdu = fits.BinTableHDU.from_columns(columns, name=name)
    hdu.header["CUSTOM"] = ("preserve metadata", "custom comment")
    hdu.header.add_history("original table history")
    return hdu


def make_catalogue(path, rows=8, name="OBJECTS", variable=False):
    primary = fits.PrimaryHDU()
    primary.header["ORIGIN"] = "CosmoPipe regression"
    primary.header.add_history("original primary history")
    fits.HDUList([
        primary, make_hdu(1, "FIELDS"), make_hdu(rows, name, variable), make_hdu(3, "OTHER"),
    ]).writeto(path)


class FixedDatetime(datetime.datetime):
    @classmethod
    def now(cls, tz=None):
        return cls(2026, 1, 2, 3, 4, 5, tzinfo=tz)


def run_filter(arguments, script=SCRIPT):
    """Keep the CLI name and history clock stable for byte comparisons."""
    stdout, stderr = io.StringIO(), io.StringIO()
    error = None
    with redirect_stdout(stdout), redirect_stderr(stderr):
        with patch.object(sys, "argv", ["ldacfilter.py"] + list(arguments)):
            with patch.object(datetime, "datetime", FixedDatetime):
                try:
                    namespace = {"__name__": "__main__", "__file__": str(script)}
                    exec(compile(script.read_bytes(), str(script), "exec"), namespace)
                except (Exception, SystemExit) as exc:
                    error = exc
    return error, stdout.getvalue(), stderr.getvalue()


class FilterTests(unittest.TestCase):
    def setUp(self):
        self.open_files = []
        original_open = fits.open

        def tracked_open(*args, **kwargs):
            hdus = original_open(*args, **kwargs)
            self.open_files.append(hdus)
            return hdus

        patcher = patch.object(fits, "open", side_effect=tracked_open)
        patcher.start()
        self.addCleanup(patcher.stop)
        self.addCleanup(lambda: [hdus.close() for hdus in self.open_files])
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.source = Path(temp.name) / "input.cat"
        self.output = Path(temp.name) / "output.cat"
        make_catalogue(self.source)

    def arguments(self, expression, table="OBJECTS"):
        return ["-i", str(self.source), "-o", str(self.output),
                "-c", expression, "-t", table]

    def assert_arrays_equal(self, actual, expected):
        self.assertEqual(actual.dtype, expected.dtype)
        self.assertEqual(actual.shape, expected.shape)
        if actual.dtype.kind == "O":
            for left, right in zip(actual, expected):
                np.testing.assert_array_equal(left, right)
        else:
            np.testing.assert_array_equal(actual, expected)

    def assert_filtered_output(self, mask, table="OBJECTS"):
        with fits.open(self.source) as source, fits.open(self.output) as result:
            self.assertEqual(len(result), len(source))
            for original, actual in zip(source[1:], result[1:]):
                selected = original.name == table
                expected_data = original.data[mask] if selected else original.data
                self.assertEqual(actual.name, original.name)
                self.assertEqual(actual.header["CUSTOM"], original.header["CUSTOM"])
                self.assertEqual(actual.header["HISTORY"], original.header["HISTORY"])
                for column in original.columns.names:
                    self.assert_arrays_equal(actual.data[column], expected_data[column])
                expected = (fits.BinTableHDU(data=expected_data, header=original.header)
                            if selected else original)
                self.assertEqual(actual.header.tostring(), expected.header.tostring())
            expected_primary = source[0].header.copy()
            actual_primary = result[0].header.copy()
            del expected_primary["HISTORY"]
            del actual_primary["HISTORY"]
            self.assertEqual(actual_primary.tostring(), expected_primary.tostring())
            history = list(result[0].header["HISTORY"])
            self.assertEqual(history[0], "original primary history")
            joined = "".join(history[1:])
            self.assertIn("ldacfilter.py called at 2026-01-02T03:04:05", joined)
            self.assertIn("ldacfilter.py calling sequence:", joined)
            expected_hdus = [fits.PrimaryHDU(header=result[0].header)]
            expected_hdus.extend(
                fits.BinTableHDU(data=hdu.data[mask], header=hdu.header)
                if hdu.name == table else hdu for hdu in source[1:]
            )
            buffer = io.BytesIO()
            fits.HDUList(expected_hdus).writeto(buffer)
            self.assertEqual(self.output.read_bytes(), buffer.getvalue())

    def test_catalogue_lookup_and_membership_follow_mutations(self):
        cat = ldacfilter.LDACCat(str(self.source))
        first = cat["OBJECTS"]
        last = ldacfilter.LDACTable(make_hdu(2))
        cat.ldactables.append(last)
        self.assertIs(cat["OBJECTS"], last)
        self.assertIn("OBJECTS", cat)
        self.assertIsNone(cat["missing"])
        self.assertNotIn("missing", cat)
        last.hdu.name = "RENAMED"
        self.assertIs(cat["OBJECTS"], first)
        self.assertIn("RENAMED", cat)
        cat.ldactables.reverse()
        self.assertIs(cat["RENAMED"], last)
        names = cat.tables()
        names.clear()
        self.assertEqual(len(cat.tables()), 4)

    def test_catalogue_assignment_replaces_all_duplicates(self):
        cat = ldacfilter.LDACCat()
        cat.ldactables = [ldacfilter.LDACTable(make_hdu()) for _ in range(2)]
        replacement = ldacfilter.LDACTable(make_hdu(name="REPLACEMENT"))
        cat["OBJECTS"] = replacement
        self.assertTrue(all(table is replacement for table in cat.ldactables))
        self.assertEqual(replacement.hdu.name, "REPLACEMENT")
        cat["NEW"] = ldacfilter.LDACTable(make_hdu())
        self.assertEqual(cat.tables(), ["REPLACEMENT", "REPLACEMENT", "NEW"])

    def test_row_counts_for_current_astropy(self):
        self.assertEqual(len(ldacfilter.LDACTable()), 0)
        for rows in (0, 1, 8):
            with self.subTest(rows=rows):
                self.assertEqual(len(ldacfilter.LDACTable(make_hdu(rows))), rows)

    def test_legacy_row_counts_and_errors(self):
        class LegacyHDU:
            data = [1, 2, 3]

            def size(self):
                return len(self.data) if self.data is not None else 0

        hdu = LegacyHDU()
        self.assertEqual(len(ldacfilter.LDACTable(hdu)), 3)
        hdu.data = None
        self.assertEqual(len(ldacfilter.LDACTable(hdu)), 0)

        def failing_size():
            raise RuntimeError("legacy size unavailable")

        hdu.size = failing_size
        with self.assertRaisesRegex(RuntimeError, "legacy size unavailable"):
            len(ldacfilter.LDACTable(hdu))

    def test_row_count_flushes_deferred_update(self):
        table = ldacfilter.LDACTable(make_hdu())
        table["NEW"] = np.arange(8.)
        self.assertEqual(table.update, 1)
        self.assertEqual(len(table), 8)
        self.assertEqual(table.update, 0)
        np.testing.assert_array_equal(table["NEW"], np.arange(8.))

    def test_column_access_and_errors(self):
        table = ldacfilter.LDACTable(make_hdu(variable=True))
        for name in table.keys():
            self.assert_arrays_equal(table[name], table.hdu.data[name])
        self.assertTrue(np.shares_memory(table["X"], table.hdu.data["X"]))
        np.testing.assert_array_equal(table["VECTOR(2)"], table.hdu.data["VECTOR"][:, 1])
        np.testing.assert_array_equal(table[1:3]["ID"], [1, 2])
        self.assertEqual(table[2]["ID"], 2)
        with self.assertRaises(KeyError):
            table["missing"]
        for key in (True, np.int64(1), np.array([True]), None):
            with self.subTest(key=repr(key)), self.assertRaises(TypeError):
                table[key]
        with self.assertRaises(IndexError):
            ldacfilter.LDACTable(make_hdu(0))["X"]

    def test_deferred_column_updates_keep_legacy_types(self):
        table = ldacfilter.LDACTable(make_hdu())
        for name, values, expected_format in (
            ("NEWFLOAT", np.arange(8, dtype=np.float64), "1E"),
            ("NEWINT", np.arange(8, dtype=int), "1I"),
        ):
            table[name] = values
            self.assertEqual(table.update, 1)
            self.assertIn(name, table)
            self.assertEqual(table.update, 0)
            self.assertEqual(table.hdu.columns[name].format, expected_format)
            np.testing.assert_array_equal(table[name], values)
        table.hdu.columns.change_name("NEWINT", "RENAMED")
        self.assertNotIn("NEWINT", table)
        self.assertIn("RENAMED", table)
        table["X"] = np.arange(8.) + 10
        np.testing.assert_array_equal(table["X"], np.arange(8.) + 10)

    def test_cli_boolean_expressions(self):
        values = np.arange(8.)
        cases = [
            ("X>=2", values >= 2),
            ("(X>=2)&(X<6);", (values >= 2) & (values < 6)),
            ("(X<2)|(X>=6)", (values < 2) | (values >= 6)),
            ("FLAG", values % 2 == 0),
            ("TEXT==\"red\"", np.resize(["blue", "red", ""], 8) == "red"),
            ("SPECIAL!=SPECIAL", np.resize([-0., np.nan, np.inf, -np.inf], 8) !=
             np.resize([-0., np.nan, np.inf, -np.inf], 8)),
            ("X>=0", np.ones(8, dtype=bool)),
            ("X==7", values == 7),
        ]
        for expression, mask in cases:
            with self.subTest(expression=expression):
                self.output.write_bytes(b"overwrite existing output")
                error, stdout, stderr = run_filter(self.arguments(expression))
                self.assertIsNone(error, str(error))
                self.assertEqual(stderr, "")
                self.assertIn("selecting entries:   %d of 8" % np.count_nonzero(mask), stdout)
                self.assert_filtered_output(mask)

    def test_cli_named_table(self):
        error, _, _ = run_filter(self.arguments("X>=1", "OTHER"))
        self.assertIsNone(error, str(error))
        self.assert_filtered_output(np.array([False, True, True]), "OTHER")

    def test_cli_numeric_indices_keep_original_sum_and_row_order(self):
        error, stdout, _ = run_filter(self.arguments("ID"))
        self.assertIsNone(error, str(error))
        self.assertIn("selecting entries:   28 of 8", stdout)
        self.assert_filtered_output(np.arange(8))

    def test_cli_failures_do_not_overwrite_output(self):
        cases = [
            ("X>999", "OBJECTS", ValueError, "no matching entries"),
            ("X-X", "OBJECTS", ValueError, "no matching entries"),
            ("X", "OBJECTS", IndexError, None),
            ("VECTOR>0", "OBJECTS", ValueError, "ambiguous"),
            ("missing>0", "OBJECTS", KeyError, None),
            ("X>0", "missing", ValueError, None),
            ("X>", "OBJECTS", SyntaxError, None),
            ("1", "OBJECTS", TypeError, None),
        ]
        for expression, table, error_type, message in cases:
            with self.subTest(expression=expression, table=table):
                self.output.write_bytes(b"keep existing output")
                error, _, _ = run_filter(self.arguments(expression, table))
                self.assertIsInstance(error, error_type)
                if message is not None:
                    self.assertIn(message, str(error))
                self.assertEqual(self.output.read_bytes(), b"keep existing output")

    def test_cli_empty_catalogue_keeps_original_error(self):
        self.source.unlink()
        make_catalogue(self.source, rows=0)
        error, _, _ = run_filter(self.arguments("X>0"))
        self.assertIsInstance(error, IndexError)
        self.assertFalse(self.output.exists())

    def test_cli_variable_length_heap_error_is_unchanged(self):
        self.source.unlink()
        make_catalogue(self.source, variable=True)
        error, _, _ = run_filter(self.arguments("X>0"))
        self.assertIsInstance(error, OSError)
        self.assertIn("Could not find heap data", str(error))

    def test_cli_help(self):
        error, stdout, stderr = run_filter(["--help"])
        self.assertIsInstance(error, SystemExit)
        self.assertEqual(error.code, 0)
        self.assertEqual(stderr, "")
        self.assertIn("[-h] -i input -o output -c condition [-t table]", stdout)


if __name__ == "__main__":
    unittest.main()
