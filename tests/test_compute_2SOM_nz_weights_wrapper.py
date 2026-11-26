"""Wrapper contract tests; the numerical and LDAC I/O tests live in the R suite."""

import os
from pathlib import Path
import shlex
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]


class WeightedSomWrapperTests(unittest.TestCase):
    def run_wrapper(self, wide="wide.cat", spec="spec.cat", transfer="transfer.txt",
                    fail_r=False, fail_join=False):
        directory = tempfile.TemporaryDirectory(prefix="weighted-som-wrapper-")
        self.addCleanup(directory.cleanup)
        work = Path(directory.name)
        runtime = work / "runtime"
        runtime.mkdir()
        (work / "storage" / "block" / "DATAHEAD").mkdir(parents=True)
        tools = work / "INSTALL" / "theli-1.6.1" / "bin" / "test"
        tools.mkdir(parents=True)
        rscript = work / "rscript"
        rscript.write_text(
            "#!/usr/bin/env python3\n"
            "import json, os, pathlib, sys\n"
            "args=dict(zip(sys.argv[2::2], sys.argv[3::2]))\n"
            "with open(os.environ['CALL_LOG'], 'a') as log:\n"
            "    log.write(json.dumps(args)+'\\n')\n"
            "if os.environ['FAIL_R']=='1': sys.exit(7)\n"
            "pathlib.Path(args['-o']).write_text('spec weights')\n"
            "pathlib.Path(args['--wide.output']).write_text('masked wide LDAC')\n"
        )
        rscript.chmod(0o755)
        join = tools / "ldacjoinkey"
        join.write_text(
            "#!/usr/bin/env python3\n"
            "import os, pathlib, sys\n"
            "if os.environ['FAIL_JOIN']=='1': sys.exit(8)\n"
            "args=sys.argv[1:]\n"
            "assert args[args.index('-k')+1]=='SOMweight'\n"
            "assert args[args.index('-t')+1]=='OBJECTS'\n"
            "pathlib.Path(args[args.index('-o')+1]).write_text('joined spec')\n"
        )
        join.chmod(0o755)
        replacements = {
            "DB:som_weight_wide": wide,
            "DB:som_weight_spec": spec,
            "DB:som_weight_transfer": transfer,
            "RUNROOT": str(work),
            "STORAGEPATH": "storage",
            "DATABLOCK": "block",
            "SCRIPTPATH": "runtime",
            "P_RSCRIPT": shlex.quote(str(rscript)),
            "MACHINE": "test",
            "BV:WEIGHTNAME": "Weight",
            "BV:CALIBWEIGHTNAME": "Calib",
            "RED": "",
            "BLU": "",
            "DEF": "",
        }
        source = (ROOT / "scripts" / "compute_2SOM_nz_weights.sh").read_text()
        for key, value in replacements.items():
            source = source.replace(f"@{key}@", value)
        publication = work / "publication"
        script = runtime / "wrapper.sh"
        script.write_text(
            '_message() { printf "%b" "$1"; }\n'
            '_write_datablock() { printf "block:%s:%s\\n" "$1" "$2" >> "$PUBLICATION"; }\n'
            '_writelist_datahead() { printf "head:%s\\n" "$1" >> "$PUBLICATION"; }\n'
            + source
        )
        environment = dict(os.environ, CALL_LOG=str(work / "calls"),
                           PUBLICATION=str(publication),
                           FAIL_R=str(int(fail_r)), FAIL_JOIN=str(int(fail_join)))
        result = subprocess.run(["bash", str(script)], env=environment,
                                capture_output=True, text=True)
        return result, work, publication

    def test_publishes_separate_wide_block_and_spec_datahead(self):
        import json

        result, work, publication = self.run_wrapper(
            wide="/one/wide.cat /two/wide.cat",
            spec="/one/spec.cat /two/other.cat",
            transfer="first.txt second.txt",
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        lines = publication.read_text().splitlines()
        self.assertEqual(lines, [
            "block:som_weight_wide_masked: 1_wide_somweight.cat 2_wide_somweight.cat",
            "head: spec_somweight.cat other_somweight.cat",
        ])
        calls = [json.loads(line) for line in (work / "calls").read_text().splitlines()]
        self.assertEqual(len(calls), 2)
        self.assertEqual(calls[0]["--wide.weight"], "Weight")
        self.assertEqual(calls[0]["--spec.weight"], "Calib")
        self.assertEqual(calls[1]["-t"], "second.txt")
        for call in calls:
            self.assertTrue(call["--wide.output"].endswith(".cat"))
            self.assertTrue(Path(call["--wide.output"]).is_file())
            self.assertEqual(Path(call["-o"]).read_text(), "joined spec")

    def test_mismatched_lists_fail_before_processing(self):
        result, work, publication = self.run_wrapper(wide="a.cat b.cat")
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("equal non-zero lengths", result.stderr)
        self.assertFalse((work / "calls").exists())
        self.assertFalse(publication.exists())

    def test_empty_lists_fail(self):
        result, work, publication = self.run_wrapper(wide="", spec="", transfer="")
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse((work / "calls").exists())
        self.assertFalse(publication.exists())

    def test_duplicate_spec_basenames_fail_before_processing(self):
        result, work, publication = self.run_wrapper(
            wide="a.cat b.cat", spec="/a/spec.cat /b/spec.cat", transfer="a.txt b.txt"
        )
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("basenames must be unique", result.stderr)
        self.assertFalse((work / "calls").exists())
        self.assertFalse(publication.exists())

    def test_r_failure_does_not_publish(self):
        result, _, publication = self.run_wrapper(fail_r=True)
        self.assertEqual(result.returncode, 7)
        self.assertFalse(publication.exists())

    def test_join_failure_does_not_publish(self):
        result, _, publication = self.run_wrapper(fail_join=True)
        self.assertEqual(result.returncode, 8)
        self.assertFalse(publication.exists())


if __name__ == "__main__":
    unittest.main()
