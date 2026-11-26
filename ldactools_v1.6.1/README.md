# Standalone LDAC tools from THELI 1.6.1

This directory contains the complete LDAC component extracted from
`theli-1.6.1.tgz` (SHA-256
`0c6b522dbca85e66abe4ccd29daf342b50c7830f9d826614870e9e896a74109e`).
The original C sources, headers, copyright notices, and `CHANGES_THELI` are
preserved. The applicable upstream GPL version 2 license and redistribution
notice are in `LICENSE_not_eclipsetools` and `LICENSE_readmefirst`.
No eclipse, qfits, SExtractor, SWarp, or other THELI components are required.

The external THELI makefiles and interactive platform setup are replaced by
one standalone GNU Make build. `library/platform.h` selects the original
`INT64` and `BSWAP` definitions from the compiler's word size and byte order.
`library/global_vers.h` preserves the original version string in FITS history
and program banners. The algorithms, command-line interfaces, and default
`-O3 -funroll-loops` optimisation are unchanged; `-std=gnu89 -fcommon` supports
the legacy sources with current GCC compilers.

## Building and installing

Only GNU Make, a GCC-compatible C compiler (GCC or Clang), an archiver, the
system C library, and libm are needed. No Conda environment or THELI archive is
needed:

```bash
make -C ldactools_v1.6.1 -j4 CC=cc
make -C ldactools_v1.6.1 install PREFIX=/path/to/ldactools
```

All 28 programs are built in `.build/bin` and installed into `PREFIX/bin`.
`CC`, `AR`, `CPPFLAGS`, `CFLAGS`, `LDFLAGS`, `LDLIBS`, `BUILD_DIR`, `BINDIR`,
and `DESTDIR` can be supplied to Make. Use a fresh `BUILD_DIR` when changing
compiler or compilation flags.

CosmoPipe's master installer builds outside the source checkout, under
`RUNROOT/INSTALL/ldactools_v1.6.1/build`. It deliberately installs binaries at
`RUNROOT/INSTALL/theli-1.6.1/bin/MACHINE` to retain compatibility with existing
processing scripts and run configurations. That legacy directory name does
not imply an installation of THELI; it contains only the standalone LDAC
executables. Build output is logged in `INSTALL/LDAC_install.log`.

## Validation

Use Python with CosmoPipe's existing NumPy and Astropy dependencies:

```bash
LDAC_REFERENCE_BIN=/path/to/existing/ldac/bin \
  python -m unittest discover -s tests -p test_ldactools.py
python tests/benchmark_ldactools.py \
  --reference-bin /path/to/existing/ldac/bin \
  --candidate-bin ldactools_v1.6.1/.build/bin \
  --rows 1000000 --repeats 9 --output /path/to/benchmark.json
```

The regressions copy only this directory to a temporary checkout, build all
28 programs, exercise the master's actual LDAC installation block with a
read-only Conda command stub, compare all program usage interfaces, and check
catalogue operations and errors against the reference. Existing logical-column
conversions and empty-filter failure behaviour are deliberately retained.
Catalogue comparisons include every column value, extension, and header;
execution/build timestamps and comment timestamp padding are normalized.

The benchmark validates catalogue outputs before timing, alternates reference
and candidate execution order, and saves all samples and binary hashes in JSON.
By default it rejects median slowdowns over 15% for operations taking at least
20 ms; startup-dominated metadata/image checks are reported separately.
No environment installation, package update, or write to the reference binary
directory is performed.
