import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
MODES = {
    "plot_construct_som": ("som_training", "som_training_plots", {"DATAHEAD"}),
    "plot_assign_somcell": ("som_assignment", "som_cell_plots", {"DATAHEAD", "trained"}),
    "plot_apply_noise_realisations": ("noise", "noise_realisation_plots", {"DATAHEAD", "noise_original"}),
    "plot_spatial_split": ("spatial", "spatial_split_plots", {"DATAHEAD", "spatial_original"}),
    "plot_assign_matching_label": ("label_match", "matching_label_plots", {"DATAHEAD", "match_base"}),
    "plot_assign_matching_label_onsky": ("label_match", "matching_label_plots", {"DATAHEAD", "match_base"}),
    "plot_match_to_sims": ("simulation_match", "simulation_match_plots", {"DATAHEAD"}),
    "plot_add_prior_weights": ("prior_weights", "prior_weight_plots", {"DATAHEAD"}),
    "plot_compute_2SOM_nz_weights": (
        "som_weights", "som_weight_plots",
        {"DATAHEAD", "som_weight_wide", "som_weight_wide_gold", "som_weight_transfer"}),
    "plot_nzbias_priors": ("nz_priors", "nzbias_prior_plots", {"nzbias", "nzcov", "nzbias_uncorr"}),
}


class DiagnosticWrapperTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="nz-diagnostic-wrappers-")
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        (self.root / "scripts").mkdir()
        self.calls = self.root / "calls.jsonl"
        self.published = self.root / "published.txt"
        self.head = self.root / "source_r1.cat"
        self.head.write_text("fixture\n")
        for name in ("source.cat", "source_1.cat", "source_2.cat", "source_bins.cat",
                     "basis.cat", "model.Rdata", "wide.cat", "gold.cat",
                     "transfer.txt", "bias.txt", "cov.txt", "uncorrelated.txt"):
            (self.root / name).write_text("fixture\n")
        (self.root / "original").mkdir()
        (self.root / "original" / "source.cat").write_text("saved fixture\n")
        self.renderer = self.root / "renderer"
        self.renderer.write_text(
            "#!/usr/bin/env python3\n"
            "import json, os, pathlib, sys\n"
            "args = sys.argv[1:]\n"
            "log = pathlib.Path(os.environ['DIAGNOSTIC_CALLS'])\n"
            "count = len(log.read_text().splitlines()) + 1 if log.exists() else 1\n"
            "with log.open('a') as handle: handle.write(json.dumps(args) + '\\n')\n"
            "if count == int(os.environ.get('DIAGNOSTIC_FAIL', '0')): sys.exit(7)\n"
            "if os.environ.get('DIAGNOSTIC_EMPTY') != '1':\n"
            "    pathlib.Path(args[args.index('--output') + 1]).write_bytes(b'%PDF-1.4\\nfixture\\n')\n"
        )
        self.renderer.chmod(0o755)
        self.values = {
            "RUNROOT": str(self.root), "SCRIPTPATH": "scripts", "STORAGEPATH": "storage",
            "DATABLOCK": "block", "LOGPATH": "logs", "P_RSCRIPT": str(self.renderer),
            "BV:DIAGNOSTIC_LABEL": "test_run", "BV:SOMBLOCK": "trained",
            "BV:NOISE_REFERENCEBLOCK": "noise_original", "BV:SPLIT_REFERENCEBLOCK": "spatial_original",
            "BV:REALISATION_FILT": "f1 f2", "BV:WIDEFILT": "g1 g2",
            "BV:REALISATION_STDEV": "0.1 0.2", "BV:SYSTEMATIC_STDEV": "0 0",
            "BV:RANAME": "ra", "BV:DECNAME": "dec", "BV:LABELNAME": "label",
            "BV:DATAFEATURES": "f1 f2", "BV:SIMFEATURES": "s1 s2",
            "BV:ZSPECDATA": "z", "BV:ZSPECSIM": "sim_z", "BV:WEIGHTNAME": "w",
            "BV:CALIBWEIGHTNAME": "PriorWeight", "BV:ZSPECNAME": "z", "BV:REFMAGNAME": "mag",
            "DB:DATAHEAD": str(self.head), "DB:trained": str(self.root / "model.Rdata"),
            "DB:match_base": str(self.root / "basis.cat"),
            "DB:som_weight_wide": str(self.root / "wide.cat"),
            "DB:som_weight_wide_gold": str(self.root / "gold.cat"),
            "DB:som_weight_transfer": str(self.root / "transfer.txt"),
            "DB:nzbias": str(self.root / "bias.txt"), "DB:nzcov": str(self.root / "cov.txt"),
            "DB:nzbias_uncorr": str(self.root / "uncorrelated.txt"),
            "DB:noise_original": str(self.root / "original" / "source.cat"),
            "DB:spatial_original": str(self.root / "original" / "source.cat"),
        }

    def configured(self, path):
        content = path.read_text()
        # Expand nested block references only after their BV names are resolved.
        for prefix in ("BV:", "", "DB:"):
            for key, value in self.values.items():
                if (prefix == "" and ":" not in key) or (prefix and key.startswith(prefix)):
                    content = content.replace("@" + key + "@", value)
        self.assertNotRegex(content, r"@[A-Z][A-Z_:]*[^@\n]*@")
        return content

    def run_wrapper(self, name, extra=None):
        helper = self.root / "scripts" / "diagnostic_plot_helpers.sh"
        helper.write_text(self.configured(ROOT / "scripts" / helper.name))
        wrapper = self.root / "scripts" / (name + ".sh")
        wrapper.write_text(self.configured(ROOT / "scripts" / wrapper.name))
        command = (
            '_message() { printf "%b" "$1"; }\n'
            '_write_datablock() { printf "%s\\n%s\\n" "$1" "$2" > "$DIAGNOSTIC_PUBLISHED"; }\n'
            '_writelist_datahead() { echo "DATAHEAD changed" >&2; exit 99; }\n'
            '_replace_datahead() { echo "DATAHEAD changed" >&2; exit 99; }\n'
            'source "$1"\n'
        )
        environment = dict(os.environ, DIAGNOSTIC_CALLS=str(self.calls),
                           DIAGNOSTIC_PUBLISHED=str(self.published))
        if extra:
            environment.update(extra)
        return subprocess.run(["bash", "-c", command, "diagnostics", str(wrapper)],
                              env=environment, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                              universal_newlines=True)

    def test_all_wrapper_and_manual_interfaces(self):
        for name, (kind, prefix, inputs) in MODES.items():
            with self.subTest(mode=name):
                if self.calls.exists():
                    self.calls.unlink()
                self.values["DB:DATAHEAD"] = str(self.root / (
                    "source_1.cat" if kind == "spatial" else "source_r1.cat"))
                result = self.run_wrapper(name)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                arguments = json.loads(self.calls.read_text().splitlines()[-1])
                self.assertEqual(arguments[arguments.index("--kind") + 1], kind)
                self.assertEqual(self.published.read_text().splitlines()[0], prefix + "_test_run")
                files = self.published.read_text().splitlines()[1].split()
                directory = self.root / "storage" / "block" / (prefix + "_test_run")
                self.assertTrue(all((directory / file).stat().st_size for file in files))
                self.assertFalse(list(directory.glob(".pending.*")))
                manual = self.root / "manual.sh"
                manual.write_text(self.configured(ROOT / "man" / (name + ".man.sh")))
                probe = subprocess.run(
                    ["bash", "-c", 'source "$1"; trap - EXIT; _inp_data; _outputs; _inp_var; '
                     '_runcommand; _unset_functions', "manual", str(manual)],
                    stdout=subprocess.PIPE, stderr=subprocess.PIPE, universal_newlines=True)
                self.assertEqual(probe.returncode, 0, probe.stderr)
                lines = probe.stdout.splitlines()
                self.assertEqual(set(lines[0].split()), inputs)
                self.assertEqual(lines[1], prefix + "_test_run")
                self.assertIn("BV:DIAGNOSTIC_LABEL", lines[2])

    def test_duplicate_basenames_are_disambiguated(self):
        second = self.root / "another"
        second.mkdir()
        (second / self.head.name).write_text("fixture two\n")
        self.values["DB:DATAHEAD"] = str(self.head) + " " + str(second / self.head.name)
        result = self.run_wrapper("plot_construct_som")
        self.assertEqual(result.returncode, 0, result.stderr)
        files = self.published.read_text().splitlines()[1].split()
        self.assertEqual(len(set(files)), 2)

    def test_failed_batch_preserves_existing_figures_and_does_not_publish(self):
        second = self.root / "second.cat"
        second.write_text("fixture\n")
        self.values["DB:DATAHEAD"] = str(self.head) + " " + str(second)
        directory = self.root / "storage" / "block" / "som_training_plots_test_run"
        directory.mkdir(parents=True)
        previous = directory / "1_source_r1_diagnostic.pdf"
        previous.write_bytes(b"old valid figure")
        result = self.run_wrapper("plot_construct_som", {"DIAGNOSTIC_FAIL": "2"})
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(self.published.exists())
        self.assertEqual(previous.read_bytes(), b"old valid figure")
        self.assertFalse(list(directory.glob(".pending.*")))

    def test_success_without_output_cannot_reuse_a_stale_figure(self):
        result = self.run_wrapper("plot_construct_som", {"DIAGNOSTIC_EMPTY": "1"})
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("produced no figure", result.stderr)
        self.assertFalse(self.published.exists())

    def test_missing_inputs_and_invalid_context_fail(self):
        self.values["DB:DATAHEAD"] = ""
        result = self.run_wrapper("plot_construct_som")
        self.assertNotEqual(result.returncode, 0)
        self.values["DB:DATAHEAD"] = str(self.head)
        self.values["BV:DIAGNOSTIC_LABEL"] = "../bad"
        result = self.run_wrapper("plot_construct_som")
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(self.published.exists())

    def test_mismatched_reference_lists_fail(self):
        self.values["DB:match_base"] = " ".join([str(self.root / "basis.cat")] * 2)
        result = self.run_wrapper("plot_assign_matching_label")
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(self.published.exists())

    def test_split_parents_are_deduplicated(self):
        self.values["DB:DATAHEAD"] = "{} {}".format(self.root / "source_1.cat", self.root / "source_2.cat")
        result = self.run_wrapper("plot_spatial_split")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(self.calls.read_text().splitlines()), 1)

    def test_original_datahead_deletion_uses_retained_source_blocks(self):
        (self.root / "source.cat").unlink()
        for mode, head in (
            ("plot_apply_noise_realisations", self.root / "source_r1.cat"),
            ("plot_spatial_split", self.root / "source_1.cat"),
        ):
            self.values["DB:DATAHEAD"] = str(head)
            result = self.run_wrapper(mode)
            self.assertEqual(result.returncode, 0, result.stderr)
            arguments = json.loads(self.calls.read_text().splitlines()[-1])
            self.assertEqual(arguments[arguments.index("--reference") + 1],
                             str(self.root / "original" / "source.cat"))

    def test_empty_weight_names_use_unit_weights(self):
        self.values["BV:WEIGHTNAME"] = ""
        self.values["BV:CALIBWEIGHTNAME"] = ""
        result = self.run_wrapper("plot_compute_2SOM_nz_weights")
        self.assertEqual(result.returncode, 0, result.stderr)
        arguments = json.loads(self.calls.read_text())
        self.assertNotIn("--weight", arguments)
        self.assertNotIn("--original_weight", arguments)
        self.assertIn("--transfer", arguments)

    def test_real_renderer_and_datahead_preservation(self):
        rscript = shutil.which("Rscript")
        if not rscript:
            self.skipTest("Rscript unavailable")
        self.values["P_RSCRIPT"] = rscript
        self.values["BV:WEIGHTNAME"] = ""
        self.head = self.root / "real.txt"
        self.values["DB:DATAHEAD"] = str(self.head)
        self.head.write_text("SeqNr z mag PriorWeight\n1 0.1 20 0\n2 0.4 21 0.3\n3 0.8 22 0.7\n")
        (self.root / "scripts" / "plot_nz_diagnostics.R").write_text(
            (ROOT / "scripts" / "plot_nz_diagnostics.R").read_text())
        before = self.head.read_bytes()
        result = self.run_wrapper("plot_add_prior_weights")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(before, self.head.read_bytes())
        lines = self.published.read_text().splitlines()
        figure = self.root / "storage" / "block" / lines[0] / lines[1]
        self.assertTrue(figure.read_bytes().startswith(b"%PDF"))


class DemoDiagnosticWiringTests(unittest.TestCase):
    def test_science_producers_have_diagnostics_before_inputs_are_lost(self):
        lines = (ROOT / "pipelines" / "pipeline_Nz_demo.ini").read_text().splitlines()
        pairs = {
            "construct_som": "plot_construct_som",
            "assign_somcell": "plot_assign_somcell",
            "apply_noise_realisations": "plot_apply_noise_realisations",
            "spatial_split": "plot_spatial_split",
            "assign_matching_label": "plot_assign_matching_label",
            "assign_matching_label_onsky": "plot_assign_matching_label_onsky",
            "match_to_sims": "plot_match_to_sims",
            "add_prior_weights": "plot_add_prior_weights",
            "compute_2SOM_nz_weights": "plot_compute_2SOM_nz_weights",
            "compute_transfer_function": "plot_transfer_function",
            "decorrelate_nzbias": "plot_nzbias_priors",
        }
        found = set()
        for index, line in enumerate(lines):
            code = line.split("#", 1)[0].strip()
            if code not in pairs:
                continue
            found.add(code)
            following = []
            for next_line in lines[index + 1:]:
                entry = next_line.split("#", 1)[0].strip()
                if not entry or entry.startswith("+DIAGNOSTIC_LABEL="):
                    continue
                if code == "match_to_sims" and entry == ".ensure_ldac":
                    continue
                following.append(entry)
                break
            self.assertEqual(following, [pairs[code]], "Missing diagnostic after " + code)
        self.assertEqual(found, set(pairs))

    def test_labels_have_valid_nested_placeholders_and_distinct_contexts(self):
        content = (ROOT / "pipelines" / "pipeline_Nz_demo.ini").read_text()
        labels = re.findall(r"^\s*\+DIAGNOSTIC_LABEL=(.*)$", content, re.MULTILINE)
        for label in labels:
            expanded = re.sub(r"@BV:[A-Z_]+@", "example", label)
            self.assertRegex(expanded, r"^[A-Za-z0-9_]+$")
        self.assertEqual(len(labels), len(set(labels)))
        self.assertEqual(content.count("  plot_transfer_function\n"), 2)
        self.assertEqual(content.count("  plot_nz\n"), 2)
        self.assertEqual(content.count("  plot_dz_priors\n"), 1)
        self.assertIn("%transfer_function_plots-transfer_function_plots_sim_", content)


if __name__ == "__main__":
    unittest.main()
