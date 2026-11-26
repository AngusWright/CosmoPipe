# CosmoPipe

**CosmoPipe is a modular, configuration-driven pipeline for cosmic-shear data analysis and cosmological inference.** It supports the path from survey catalogues through calibration, tomographic measurements, covariance modelling, and likelihood sampling with [CosmoSIS](https://cosmosis.info/).

Originally developed for KiDS cosmology analyses, CosmoPipe provides reusable processing functions and reference configurations for analyses including KiDS-1000 and Euclid-style data products.

> [!WARNING]
> Cosmic-shear inference is sensitive to analysis choices. Review, validate, and document all configuration values, external inputs, and processing steps for your science case before interpreting results.

## Capabilities

- Ingest, select, split, merge, and calibrate galaxy catalogues.
- Construct and validate redshift distributions, including SOM-based calibration workflows.
- Create tomographic samples and measure shear statistics with TreeCorr.
- Produce two-point correlation functions, COSEBIs, band powers, and E/B-mode diagnostic statistics.
- Build and combine covariance components, including Gaussian, non-Gaussian, and super-sample covariance contributions.
- Model systematics such as shear calibration, redshift uncertainty, and intrinsic alignments.
- Construct CosmoSIS configurations and run Bayesian inference with supported samplers.
- Generate diagnostic plots and posterior summaries.

## How it works

CosmoPipe expresses an analysis as an ordered pipeline of **processing functions**. Each function has:

- a master script at `scripts/<function>.sh`;
- an interface and usage contract at `man/<function>.man.sh`; and
- declared inputs, outputs, and required runtime variables.

At configuration time, CosmoPipe copies the source scripts, manuals, and configuration files into a dedicated runtime directory and resolves the appropriate paths and static variables. Pipeline construction then creates an executable, ordered pipeline script.

Processing functions exchange products through a persistent **data block**. `DATAHEAD` denotes the current target data product; for example, `tomography` reads the catalogue at `DATAHEAD` and replaces it with one catalogue per tomographic bin. Processing-function source scripts may contain runtime block-variable placeholders (`@BV:<VARIABLE>@`) and data-block placeholders (`@DB:<DATASET>@` or `@DB:DATAHEAD@`); these are resolved while the generated pipeline executes.

Do not edit or run individual steps from a generated pipeline script independently: their correctness depends on the declared data flow and generated runtime context.

### Weighted 2SOM calibration

`compute_2SOM_nz_weights` retains the spec catalogues with their multiplicative
`SOMweight` column in `DATAHEAD`. It also publishes new LDAC catalogues in
`som_weight_wide_gold`, with `BV:WEIGHTNAME` zeroed for wide cells with no
positive transfer link to a deep cell containing positive total spectroscopic
weight (`BV:CALIBWEIGHTNAME`). Partially supported wide cells retain their
original weights and the existing full-column transfer normalisation. Use the
new block, rather than `som_weight_wide`, for subsequent wide-sample processing.
The source catalogues are not modified.

The R implementation uses grouped cell totals and matrix-vector multiplication
instead of per-cell catalogue scans and dense transposes; `--nthread` remains
accepted for compatibility but no longer starts worker processes. Direct
callers can request `--wide.output output.cat`; without a wide weight column,
this adds a binary `SOMweight` coverage mask instead. Outputs use
`helpRfuncs::write.file`; `.cat` selects its LDAC writer. Wide outputs retain
all object columns and row order, but are reconstructed catalogues: arbitrary
input FITS headers and additional extensions are not copied.

Cell IDs must be integer indices within the transfer matrix dimensions.
Transfer entries and sample weights must be non-negative and finite; missing
sample weights contribute zero to cell totals with a warning. A missing weight
column name means unit weights; a misspelled or ambiguous column name is an
error. The wrapper requires equally sized, non-empty input lists and unique
spec catalogue basenames.

### Transfer-function coverage plots

Add `plot_transfer_function` immediately after `compute_transfer_function`.
It reads every transfer matrix in `DATAHEAD` and publishes
`<matrix-stem>_coverage.pdf` in `transfer_function_plots`, leaving the input
matrices and `DATAHEAD` unchanged. Each summary shows paired-source counts
and the number of linked cells on both the deep (matrix rows) and wide
(matrix columns) sides, with supported fractions and totals. Grey denotes
no transfer support; coverage refers to the paired sample, not the full
training or photometric catalogues.

Use the same `BV:DEEPSOM_DIM`, `BV:WIDESOM_DIM`, and `BV:NCLUSTER` as the
computation step. With `NCLUSTER=Inf`, R uses kohonen SOM plotting on
dimension-matched rectangular unit-ID grids; these are index layouts, not
inferred trained SOM topologies. Finite clustering is displayed by group ID
instead, since a transfer matrix alone cannot locate clusters on a SOM.

### Nz demo processing diagnostics

`pipelines/pipeline_Nz_demo.ini` includes the following diagnostics in its real
Nz and simulation dz paths. File/column bookkeeping operations do not get
separate figures; the existing `plot_nz`, `plot_dz_priors`, and
`plot_transfer_function` cover their corresponding scientific products.

| Processing function | Diagnostic function | Summary |
| --- | --- | --- |
| `construct_som` | `plot_construct_som` | Retained training occupancy/convergence/distances and per-feature codebook maps |
| `assign_somcell` | `plot_assign_somcell` | Actual SOM unit occupancy, empty units, group counts and assignment availability |
| `apply_noise_realisations` | `plot_apply_noise_realisations` | Full-pair flux moments, expected RMS and per-band before/after residuals |
| `spatial_split` | `plot_spatial_split` | Retained/excluded footprints and full split source counts |
| `assign_matching_label` / `_onsky` | `plot_assign_matching_label` / `_onsky` | Basis/target feature and label distributions, missing inherited labels |
| `match_to_sims` | `plot_match_to_sims` | Stored match distances, neighbours/windows, source reuse and actual cloned feature/redshift pairs |
| `add_prior_weights` | `plot_add_prior_weights` | PriorWeight distribution, magnitude/redshift dependence and reweighted n(z) |
| `compute_2SOM_nz_weights` | `plot_compute_2SOM_nz_weights` | SOMweight factors, combined-weight n(z), effective sample size and wide-cell weight retention |
| `decorrelate_nzbias` | `plot_nzbias_priors` | Input mean priors, decorrelated means, full covariance and correlation |

Each new function has a matching `man/<function>.man.sh` and publishes
multi-panel PDFs in a tracked `<diagnostic>_plots_<BV:DIAGNOSTIC_LABEL>` block.
Set `DIAGNOSTIC_LABEL` to a non-empty letters/digits/underscores sample label;
the demo supplies distinct labels for the real/simulated, deep/wide, run,
shape and calibration contexts. Indexed filenames distinguish even equal
basenames. All figures in a batch are rendered before replacing existing
figures or publishing the block. Inputs and `DATAHEAD` are unchanged.
The demo also renames transfer and aggregate dz plot blocks by context.

Run these steps immediately after their producer, before aliases, selections
or column trimming remove their inputs. Noise and spatial plots use the
saved source blocks (`BV:NOISE_REFERENCEBLOCK` and `BV:SPLIT_REFERENCEBLOCK`)
and producer-named realisation/bin sidecars. Save the source before production
if it does not already exist in a block: `_replace_datahead` deletes superseded
DATAHEAD files. The demo reuses its existing saved sources without extra copies.
Matching plots need `match_base`; SOM assignment needs `SOMBLOCK`; calibration
plots need `som_weight_wide`, `som_weight_wide_gold` and `som_weight_transfer`
before those blocks are renamed.

Shared R rendering uses `magicaxis`; SOM maps use kohonen on the **actual
trained grid**, including its topology. Group-ID charts remain non-spatial.
Catalogue column names are case-insensitive: returned columns retain the
requested spelling so subsequent diagnostic lookups remain valid. Exact names
take precedence; ambiguous case-insensitive matches fail explicitly.
Missing optional training information is explicitly marked, not reconstructed.
Correlation matrices use `helpRfuncs::plot_covcor`. Scatter/footprint displays
are deterministically subsampled to 10,000 points, while occupations, moments,
histograms and weights use the full input. Spatial plots unwrap RA and combine
discarded regions because their original IDs are no longer stored. Noise RMS
expectations account for the shared systematic gain without treating it as
independent per-source noise.

The calibration profile and effective sample size use
`SOMweight * CALIBWEIGHTNAME`, matching `construct_nz`; blank weight names mean
unit original weights. Unsupported wide cells must have exactly zero output
weight, and other wide weights must remain unchanged within FITS precision.
Missing weight values contribute zero with a warning. Undefined or zero-total
profiles are labelled explicitly rather than normalised to fabricated curves.

### Plotting redshift-bias priors

Add `plot_dz_priors` after `compute_dz_priors` in a pipeline or subroutine to
plot each available patch in `BV:PATCHLIST`, `ALLPATCH`, and `ALLPATCHcomb`.
The function reads `nzbias_<patch>` and `nzcov_<patch>`, including the adjacent
`wSig_` files written by `compute_dz_priors`. Keep these companion files with
the registered products: they contain the joint mean- and width-bias results.

Each `dz_priors_plots_<patch>` output block contains `nzbias.pdf`,
`width_bias.pdf`, `covariance.pdf`, and `correlation.pdf`. Bias plots show
calibration minus reference, with one-sigma uncertainties from the covariance
diagonal; width bias is the **absolute difference of redshift standard
deviations**, not a fractional change. Matrix plots show all `2N` parameters
(mean biases in bin order, followed by width biases), including mean-width
cross-covariances. R plotting uses `magicaxis`, with
`helpRfuncs::plot_covcor` displaying the explicitly normalised correlation
matrix. Zero-variance parameters have zero-length error bars and grey,
undefined correlation cells.

`DATAHEAD` and the input priors are unchanged. Patches with neither input block
are reported and skipped; incomplete or malformed priors fail explicitly.

### Redshift-distribution plots

`plot_nz` publishes its combined tomographic figure as `Nz.png` in the
`nz_plots_<BV:NZ_PLOTBLOCK>` data block, without changing `DATAHEAD`. Different
input blocks therefore retain separate tracked plot products. Direct calls to
`scripts/plot_nz.R` can use `--output filename.png`; without this option, the
original output location beside the input directory is retained.

### Spatial subset selection

`spatial_split` retains the requested grid and random split ordering. When
`NSPLITKEEP` differs from `NSPLIT`, only splits containing **at least half the
median source count of non-empty splits** are eligible. Empty splits do not
lower that median. Selection is random among eligible splits, not biased
towards the most populated ones, and fails explicitly if too few qualify.

The rule applies to both catalogue and `--binsonly` output. In the latter,
retained splits are numbered `1..NSPLITKEEP`, and sources in discarded splits
receive zero. Keeping all splits bypasses this occupancy filter. The R script
uses integer bin codes, one-pass occupation counts, direct ID remapping, and
grouped row indices rather than repeatedly scanning the full catalogue.

## Repository layout

| Path | Purpose |
| --- | --- |
| `scripts/` | Processing-function implementations and pipeline construction tools |
| `man/` | Per-function interface documentation and housekeeping logic |
| `config/` | Default variables, inference settings, and example pipeline definitions |
| `pipelines/` | Additional ready-made pipeline definitions |
| `data/` | Packaged reference data products |
| `kcap/` | KiDS cosmology analysis components and utilities |
| `ia_models/` | Intrinsic-alignment model implementations |
| `manual/` | Source for the project manual |

## Installation

CosmoPipe is developed for Linux and macOS and uses Conda to provision its scientific software environment. Use a current [Miniforge](https://conda-forge.org/download/) installation. The installer creates an environment named `cosmopipe`, installs required R packages, and obtains several external scientific dependencies. It does not modify the active Python environment.

It also creates an isolated ChainConsumer plotting environment at
`<runroot>/INSTALL/plotting-env`. The Sigma_8 pipeline step selects that
interpreter automatically; keep using `cosmopipe` for the rest of the pipeline.

```bash
git clone git@github.com:AngusWright/CosmoPipe.git
cd CosmoPipe
bash COSMOPIPE_MASTER_INSTALL.sh --runroot /path/to/cosmopipe-run
```

The installer infers `PACKROOT` from the source checkout containing the script. For non-standard systems, pass the required paths and executable names explicitly:

```bash
bash COSMOPIPE_MASTER_INSTALL.sh \
  --packroot "$(pwd)" \
  --runroot /path/to/cosmopipe-run \
  --user "$(whoami)" \
  --machine Linux_64 \
  --p_rscript Rscript \
  --p_sed_inplace 'sed -i '
```

Activate the environment before configuring or running a pipeline:

```bash
conda activate cosmopipe
```

See `COSMOPIPE_MASTER_INSTALL.sh` and `man/COSMOPIPE_MASTER_INSTALL.man.sh` for the installer’s supported options and platform-specific behavior.

Use `--condapipename <name>` to create a separate environment for a new installation.
`--noconda` reuses that named environment but builds the external dependencies;
`--noinstall` only regenerates the run configuration and does not install packages.
`--verbose 0` disables the interactive startup delay. An existing `INSTALL/`
directory is not overwritten during a fresh installation.

## Configure and run an analysis

The source checkout and a configured analysis run are intentionally separate. After installation:

1. Review the generated `variables.sh` in the run root. Set survey-specific paths, catalogue column names, tomography limits, calibration inputs, and inference options.
2. Select and adapt a pipeline definition. The reference `config/pipeline.ini` includes examples such as `AsgariDemo` and `Asgari_minipipe`; additional definitions are in `pipelines/`.
3. Configure and construct the pipeline from the run root:

   ```bash
   bash configure.sh <pipeline-name>
   ```

   Configuration creates a `RUNTIME_<pipeline-name>/` directory with resolved scripts, manuals, configuration files, and logs, then writes `<pipeline-name>_pipeline.sh`.
4. Configure the CosmoSIS standard library if required by the selected workflow, then run the generated pipeline:

   ```bash
   source INSTALL/cosmosis-standard-library/cosmosis-configure
   bash <pipeline-name>_pipeline.sh
   ```

   The equivalent command without activating the environment is:

   ```bash
   conda run -n cosmopipe --no-capture-output bash <pipeline-name>_pipeline.sh
   ```

Generated logs are stored beneath `RUNTIME_<pipeline-name>/logs/`; analysis products and data-block state are stored beneath `work_<pipeline-name>/` by default.

### Interactive pipeline viewer

Configuration also writes `<pipeline-name>_graph.html` in the run root. Open it
directly in a browser: the page embeds its graph, JavaScript, and styling, and
needs neither an R session, an internet connection, nor a web server.

The viewer starts with **Data flow**: a product-to-product dependency graph.
Its layout follows dependency depth rather than subroutine boundaries, so
splitting the same processing sequence into zero or many subroutines does not
change the data visualisation. Dependency layers are not execution durations.
Select a product version to highlight its inputs and descendants, or use the
inspector's trace buttons to isolate its lineage. A clickable overview map,
search, pan/zoom, **Fit all**, and **Readable** help navigate larger graphs.

The **Products** tab is a searchable, sortable catalogue of product versions,
lifecycles, producers, and consumer counts. Lifecycle filters and clickable
summary cards focus on available/exported outputs, inherited inputs, temporary
products, superseded/renamed versions, or runtime-resolved names. Colours and
text labels identify each lifecycle without relying on colour alone.
Summary cards count named block/exported products, not working-head aliases
or catalogue files; working-head rows are identified separately.

The **Processing** tab adds the operations that generate or handle the data.
Execution-order connections and **Organise by subroutine** are optional source
context, off by default. Individual nested/repeated calls can still be expanded
or collapsed in that optional view; expanding a nested call opens its ancestors,
while collapsing a parent preserves its children's state. Working DATAHEAD
versions and pre-resume history can also be shown. Intermediate working heads
are hidden by default; inherited and final DATAHEAD products remain visible.
SVG diagram and JSON metadata downloads work without external services.

Product identities follow construction order, not just a block name. Each write
creates a new version; deletion ends that binding, and rename/export operations
have explicit dependencies. Two temporary `match_base` products in separate
subroutine calls therefore remain distinct, while intentionally shared products
stay connected across calls. Version labels and inspector details identify
each product and its producer; subroutine context is secondary provenance.
The graph describes declared processing-function inputs
and outputs, not a runtime inventory of catalogue files.

The companion `<pipeline-name>_graph.json` records this model.
`<pipeline-name>_graph.events` is the construction trace used to build it.
The legacy `_graph.R`/`_links.R` files remain available for compatibility, but
the HTML viewer is the recommended visualisation. Reconfigure an existing run
normally (not `--pipeline-only`) after updating the source checkout so that the
new graph generator and viewer assets are copied into its runtime directory.
To restyle an existing viewer without reconstructing or executing the pipeline,
run the updated generator from the source checkout against its saved trace:

```bash
python scripts/pipeline_graph.py \
  --events <run-root>/<pipeline-name>_graph.events \
  --output <run-root>/<pipeline-name>_graph.html
```

Only the generated HTML needs copying to another machine, even for the
interactive catalogue, lineage tracing, and overview map.

Graph provenance and construction regressions use Python and Bash only:

```bash
python -m unittest discover -s tests -p test_pipeline_graph.py
```

Optional browser interaction checks require Python Playwright and its Chromium
browser (`python -m playwright install chromium`):

```bash
python tests/check_pipeline_graph_browser.py --output-directory /tmp/cosmopipe-graph-check
```

## Building a pipeline

Start from a reference pipeline and compose it from documented processing functions. Read a function’s corresponding manual before adding it. For example:

```bash
source man/tomography.man.sh
_description
```

Processing functions must declare their data inputs and outputs accurately. This enables CosmoPipe to construct the execution order, populate each function’s data-block placeholders, and detect invalid data-flow combinations before science products are generated.

## Dependencies

`environment.yml` is the shared Linux/macOS specification; the former incomplete
`environment_darwin.yml` has been retired. It lists direct dependencies rather
than freezing platform-specific compiler builds and transitive libraries.
Conda-forge supplies the native toolchain, CosmoSIS, Python, R, and scientific
libraries; pip supplies packages unavailable from that channel.

The newest mutually compatible releases are selected subject to these upstream
constraints:

| Dependency | Constraint | Reason |
| --- | --- | --- |
| CosmoSIS | 3.26 | Updated cosmological inference framework |
| CosmoPower | 0.2.0 | Latest release requires TensorFlow <2.14 and TensorFlow Probability <0.22 |
| Python / TensorFlow / TensorFlow Probability | 3.11 / 2.13.1 / 0.21.0 | Matching supported interpreter and TensorFlow APIs |
| NumPy / typing_extensions | 1.24.3 / <4.6 | TensorFlow 2.13 upper bounds |
| ChainConsumer | >=1.3, <2 (plotting environment) | Uses the current DataFrame/`Chain` API and public `plot_contour` helper |
| SciPy | >=1.12, <1.14 (main environment) | OneCovariance needs `cumulative_simpson`; HMF needs `simps` |
| Matplotlib | >=3.10, <3.11 (main); >=3.10, <4 (plotting) | 3.11 requires NumPy >=1.25; the plotting environment is independent of TensorFlow |
| Astropy / pandas / healpy | <8 / <3 / <1.20 | Newer major releases require NumPy 2 |
| HMF | 3.5.2 | Later releases require Python >=3.12 |
| FAST-PT / SACC / numexpr | <4.1 / <2 / <2.14.2 | Newer releases require a newer NumPy than TensorFlow permits |

Installing the latest TensorFlow or NumPy independently is therefore not
supported by the current CosmoPower release. Current ChainConsumer requires
Pydantic >=2.2 and typing_extensions >=4.6.1, which conflicts with TensorFlow's
typing_extensions <4.6 requirement. `environment-plotting.yml` separates those
dependencies without bypassing package requirements or retaining legacy plotting
code. Both environments are checked with `pip check`; the plotting check runs
the actual weighted Sigma_8 plots for COSEBIs, band powers, and xi_pm.

The installer obtains current external repositories, builds the required native
extensions, runs `pip check`
and scientific API smoke checks, and records the resolved environment in
`INSTALL/environment-resolved.yml` and Git revisions in
`INSTALL/source-revisions.txt`. Logs for each build and
`INSTALL/compatibility_check.log` are kept under the run root. A full installation
requires network access and can take considerable time.
The required LDAC utilities are bundled in `ldactools_v1.6.1` and built with
the current Conda C compiler in GNU89 mode (`-fcommon`), preserving THELI 1.6.1's
`-O3 -funroll-loops` optimisation. No THELI tarball, download, interactive
setup, or image-reduction code is required. For compatibility with existing
processing scripts, the binaries retain the legacy installation path
`INSTALL/theli-1.6.1/bin/MACHINE`; only LDAC executables are installed there.
Build files and licensing are kept under `INSTALL/ldactools_v1.6.1`, and the
build log is `INSTALL/LDAC_install.log`.

To repeat the installation checks in an existing environment:

```bash
conda run -n cosmopipe python -m pip check
conda run -n cosmopipe python scripts/check_installation.py --runroot /path/to/cosmopipe-run
conda run --prefix /path/to/cosmopipe-run/INSTALL/plotting-env python -m pip check
conda run --prefix /path/to/cosmopipe-run/INSTALL/plotting-env python -m unittest discover -s tests -p test_plot_sigma8.py
```

The plotting environment is recorded in `INSTALL/plotting-environment-resolved.yml`;
its logs are `INSTALL/plotting_install_output.log`, `INSTALL/plotting_pip_check.log`,
and `INSTALL/plotting_check.log`. To add it to an existing installation without
rebuilding the scientific dependencies, run the following from the checkout,
then regenerate the run configuration/pipeline to pick up the updated scripts:

```bash
conda env create --prefix /path/to/cosmopipe-run/INSTALL/plotting-env --file environment-plotting.yml
```

Installer argument/configuration regressions need only Python and Bash:

```bash
python -m unittest discover -s tests -p 'test_installer.py'
```

## LDAC utilities

The native LDAC executables can also be built and installed independently,
without creating or modifying any Conda environment:

```bash
make -C ldactools_v1.6.1 -j4 CC=cc
make -C ldactools_v1.6.1 install PREFIX=/path/to/ldactools
```

See [`ldactools_v1.6.1/README.md`](ldactools_v1.6.1/README.md) for provenance,
licensing, out-of-tree builds, and installation options.

`scripts/ldac_optimised.py` is an optional alternative to `scripts/ldac.py`.
Existing callers continue to use the original. To opt in, use
`import ldac_optimised as ldac` with `scripts/` on the Python import path.

The alternative avoids allocating a catalogue-name list for membership checks,
searches backwards for the last matching table, avoids copying column-name lists,
and handles modern Astropy's integer HDU size without raising a `TypeError` on
every row-count query. It deliberately preserves deferred rebuild timing,
mutable lists/HDUs, array aliasing, and the original errors and quirks. FITS I/O
and full table copies are unchanged: batching column additions further would
change observable rebuild behaviour.

Differential tests compare return values, exceptions, diagnostics, dtypes,
vector/string/scaled/variable-length fields, mutation sequences, headers, and
byte-for-byte FITS output. Run these checks and the repeatable benchmark in the
scientific environment:

```bash
python -m unittest discover -s tests -p test_ldac_optimised.py
python tests/benchmark_ldac.py
```

`scripts/ldacfilter.py` retains its standalone, embedded LDAC implementation.
It uses the same catalogue-lookup improvements, supports both integer and
legacy callable HDU sizes, and counts one-dimensional boolean masks with NumPy
instead of a Python row loop. Numeric/index expressions retain their original
summation behaviour. Filter expressions, CLI options, row ordering, FITS column
formats, metadata, history recording, and deferred table rebuilds are unchanged.
Run its regressions with `python -m unittest discover -s tests -p test_ldacfilter.py`
in the scientific environment (including `tabeval`).

## Contributing

Contributions that improve processing functions, configurations, documentation, and reproducibility are welcome. When adding or modifying a processing function:

1. Keep `scripts/<function>.sh` and `man/<function>.man.sh` in sync.
2. Document required variables and data-block inputs and outputs.
3. Preserve `@BV:...@`, `@DB:...@`, and `@DB:DATAHEAD@` templating semantics.
4. Validate the function within a configured pipeline rather than by editing generated runtime files.

## License

CosmoPipe is distributed under the [GNU General Public License v3.0](LICENSE).
