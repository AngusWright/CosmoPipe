# plot_compute_2SOM_nz_weights.sh Documentation & Housekeeping functions
function _prompt {
  if [ "$1" != "0" ]; then _message "Running plot_compute_2SOM_nz_weights.sh.\n"; fi
}
function _description {
  echo '# Plot SOMweight factors, calibrated redshift profiles, effective sample sizes and wide weight retention.'
  echo '# n(z) weights are SOMweight times CALIBWEIGHTNAME; empty names mean unit original weights.'
  echo '# Verify wide weights are unchanged/zero and unsupported transfer cells have zero weight.'
  echo '# Run before aliasing som_weight_wide_gold or removing som_weight_wide/som_weight_transfer.'
  echo '# Publish som_weight_plots_<DIAGNOSTIC_LABEL>; leave DATAHEAD and catalogues unchanged.'
  echo "# Input data: `_inp_data`"
}
_abort() {
  _message "An error occurred while running $0. Check @RUNROOT@/@LOGPATH@/.\n" >&2
  exit 1
}
trap '_abort' 0
set -e
function _inp_var {
  echo BV:CALIBWEIGHTNAME BV:DIAGNOSTIC_LABEL BV:WEIGHTNAME BV:ZSPECNAME DATABLOCK P_RSCRIPT RUNROOT SCRIPTPATH STORAGEPATH
}
function _inp_data { echo ALLHEAD som_weight_transfer som_weight_wide som_weight_wide_gold; }
function _outputs { echo som_weight_plots_@BV:DIAGNOSTIC_LABEL@; }
function _runcommand { echo bash @RUNROOT@/@SCRIPTPATH@/plot_compute_2SOM_nz_weights.sh; }
function _unset_functions {
  unset -f _prompt _description _inp_data _inp_var _abort _outputs _runcommand _unset_functions
}
