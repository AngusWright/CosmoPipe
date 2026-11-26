"""Configured processing-function checks; run with unittest discover."""

from pathlib import Path
import os
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]


class WrapperTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.block = self.root / "storage" / "block"
        (self.block / "DATAHEAD").mkdir(parents=True)
        (self.root / "scripts").mkdir()
        self.inputs = [self.block / "DATAHEAD" / f"transfer_func_{i}.txt" for i in (1, 2)]
        for file in self.inputs:
            file.write_text("original transfer counts\n")
        self.publication = self.root / "publication.txt"
        self.rscript = self.root / "fake-rscript"
        self.rscript.write_text(
            '#!/bin/bash\nset -e\nprintf "%s\\n" "$*" >> "$RUN_LOG"\n'
            'case "$MODE" in fail) exit 7;; empty) exit 0;; esac\n'
            'while [ "$#" -gt 0 ]; do\n'
            '  if [ "$1" = "--output" ]; then printf "%%PDF-fixture\\n" > "$2"; exit 0; fi\n'
            '  shift\n'
            'done\nexit 8\n'
        )
        self.rscript.chmod(0o755)
        self.env = dict(os.environ, MODE="success", RUN_LOG=str(self.root / "calls.txt"))
        self.head = self.block / "head.txt"
        self.head.write_text("DATAHEAD: transfer_func_1.txt transfer_func_2.txt\n")

    def configured(self, source, inputs=None):
        replacements = {
            "RUNROOT": str(self.root), "STORAGEPATH": "storage", "DATABLOCK": "block",
            "SCRIPTPATH": "scripts", "P_RSCRIPT": str(self.rscript), "BLU": "", "DEF": "",
            "RED": "", "LOGPATH": "logs", "BV:DEEPSOM_DIM": "2 3",
            "BV:WIDESOM_DIM": "2 2", "BV:NCLUSTER": "Inf",
            "DB:DATAHEAD": " ".join(map(str, self.inputs if inputs is None else inputs)),
        }
        for key, value in replacements.items():
            source = source.replace(f"@{key}@", value)
        return source

    def run_wrapper(self, inputs=None):
        wrapper = self.root / "wrapper.sh"
        wrapper.write_text(
            '_message() { printf "%b" "$1"; }\n'
            f'PUBLICATION="{self.publication}"\n'
            '_write_datablock() { printf "%s=%s\\n" "$1" "$2" >> "$PUBLICATION"; }\n'
            + self.configured((ROOT / "scripts" / "plot_transfer_function.sh").read_text(), inputs)
        )
        return subprocess.run(["bash", str(wrapper)], env=self.env,
                              text=True, capture_output=True)

    def test_multiple_inputs_publish_plots_without_changing_datahead(self):
        result = self.run_wrapper()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(self.publication.read_text(),
                         "transfer_function_plots=transfer_func_1_coverage.pdf transfer_func_2_coverage.pdf\n")
        for file in self.inputs:
            self.assertEqual(file.read_text(), "original transfer counts\n")
            output = self.block / "transfer_function_plots" / f"{file.stem}_coverage.pdf"
            self.assertTrue(output.read_bytes().startswith(b"%PDF-"))
        self.assertEqual(self.head.read_text(),
                         "DATAHEAD: transfer_func_1.txt transfer_func_2.txt\n")
        self.assertEqual(len((self.root / "calls.txt").read_text().splitlines()), 2)
        self.assertFalse(list((self.block / "transfer_function_plots").glob(".*")))

    def test_empty_datahead_fails(self):
        result = self.run_wrapper([])
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("requires transfer matrices", result.stderr)
        self.assertFalse(self.publication.exists())

    def test_missing_input_fails_before_plotting(self):
        self.inputs[1].unlink()
        result = self.run_wrapper()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("missing transfer matrix", result.stderr)
        self.assertFalse(self.publication.exists())
        self.assertFalse((self.root / "calls.txt").exists())

    def test_duplicate_stems_fail(self):
        duplicate = self.inputs[0].with_suffix(".dat")
        duplicate.write_text("counts\n")
        result = self.run_wrapper([self.inputs[0], duplicate])
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("duplicate plot", result.stderr)
        self.assertFalse(self.publication.exists())

    def test_renderer_error_propagates_and_cleans_temporary_output(self):
        self.env["MODE"] = "fail"
        result = self.run_wrapper()
        self.assertEqual(result.returncode, 7)
        self.assertFalse(self.publication.exists())
        self.assertFalse(list((self.block / "transfer_function_plots").iterdir()))

    def test_empty_output_cannot_publish_stale_figure(self):
        outputdir = self.block / "transfer_function_plots"
        outputdir.mkdir()
        old = outputdir / "transfer_func_1_coverage.pdf"
        old.write_bytes(b"old figure")
        self.env["MODE"] = "empty"
        result = self.run_wrapper()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("produced no figure", result.stderr)
        self.assertFalse(self.publication.exists())
        self.assertEqual(old.read_bytes(), b"old figure")
        self.assertEqual(list(outputdir.iterdir()), [old])

    def test_manual_declares_data_flow_and_required_variables(self):
        manual = self.root / "manual.sh"
        manual.write_text(self.configured((ROOT / "man" / "plot_transfer_function.man.sh").read_text()))
        result = subprocess.run(
            ["bash", "-c", 'source "$1"; trap - EXIT; _inp_data; _outputs; _inp_var; _runcommand',
             "manual-test", str(manual)], text=True, capture_output=True, check=True,
        )
        lines = result.stdout.splitlines()
        self.assertEqual(lines[0], "DATAHEAD")
        self.assertEqual(lines[1], "transfer_function_plots")
        self.assertTrue({"BV:DEEPSOM_DIM", "BV:WIDESOM_DIM", "BV:NCLUSTER",
                         "P_RSCRIPT", "RUNROOT", "STORAGEPATH", "DATABLOCK"}.issubset(lines[2].split()))
        self.assertEqual(lines[3], f"bash {self.root}/scripts/plot_transfer_function.sh")

    @unittest.skipUnless(shutil.which("Rscript"), "Rscript unavailable")
    def test_real_renderer_in_configured_wrapper(self):
        self.rscript = Path(shutil.which("Rscript"))
        shutil.copy(ROOT / "scripts" / "plot_transfer_function.R", self.root / "scripts")
        for file in self.inputs:
            file.write_text("V1 V2 V3 V4\n1 0 0 0\n0 2 0 0\n0 0 0 0\n0 0 3 0\n0 0 0 0\n0 0 0 1\n")
        result = self.run_wrapper()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertTrue(self.publication.exists())
        for file in self.inputs:
            output = self.block / "transfer_function_plots" / f"{file.stem}_coverage.pdf"
            self.assertGreater(output.stat().st_size, 3000)


if __name__ == "__main__":
    unittest.main()
