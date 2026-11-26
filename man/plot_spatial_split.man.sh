# plot_spatial_split.sh Documentation & Housekeeping functions
function _prompt {
  if [ "$1" != "0" ]; then _message "Running plot_spatial_split.sh.\n"; fi
}
function _description {
  echo '# Plot spatial_split retained footprints and full source counts from the row-aligned _bins sidecar.'
  echo '# SPLIT_REFERENCEBLOCK contains original sources saved before spatial_split removes old DATAHEAD files.'
  echo '# Run immediately after spatial_split; retained filenames must end in _<number>.'
  echo '# Deduplicate parent diagnostics; all discarded splits are aggregated under spatial_bins=0.'
  echo '# Unwrap RA across its largest empty gap; footprints are not equal-area projections.'
  echo '# Publish PDFs in spatial_split_plots_<DIAGNOSTIC_LABEL>; leave DATAHEAD unchanged.'
  echo "# Input data: `_inp_data`"
}
_abort() {
  _message "An error occurred while running $0. Check @RUNROOT@/@LOGPATH@/.\n" >&2
  exit 1
}
trap '_abort' 0
set -e
function _inp_var {
  echo BV:DECNAME BV:DIAGNOSTIC_LABEL BV:RANAME BV:SPLIT_REFERENCEBLOCK DATABLOCK P_RSCRIPT RUNROOT SCRIPTPATH STORAGEPATH
}
function _inp_data { echo DATAHEAD @BV:SPLIT_REFERENCEBLOCK@; }
function _outputs { echo spatial_split_plots_@BV:DIAGNOSTIC_LABEL@; }
function _runcommand { echo bash @RUNROOT@/@SCRIPTPATH@/plot_spatial_split.sh; }
function _unset_functions {
  unset -f _prompt _description _inp_data _inp_var _abort _outputs _runcommand _unset_functions
}
