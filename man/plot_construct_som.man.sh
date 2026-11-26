# plot_construct_som.sh Documentation & Housekeeping functions
function _prompt {
  if [ "$1" != "0" ]; then _message "Running plot_construct_som.sh.\n"; fi
}
function _description {
  echo '# Plot construct_som training occupancy, convergence, distances and codebook features.'
  echo '# Use kohonen and the actual trained grid; absent retained training information is marked.'
  echo '# Publish PDFs in som_training_plots_<DIAGNOSTIC_LABEL>; leave DATAHEAD unchanged.'
  echo "# Input data: `_inp_data`"
}
_abort() {
  _message "An error occurred while running $0. Check @RUNROOT@/@LOGPATH@/.\n" >&2
  exit 1
}
trap '_abort' 0
set -e
function _inp_var {
  echo BV:DIAGNOSTIC_LABEL DATABLOCK P_RSCRIPT RUNROOT SCRIPTPATH STORAGEPATH
}
function _inp_data { echo DATAHEAD; }
function _outputs { echo som_training_plots_@BV:DIAGNOSTIC_LABEL@; }
function _runcommand { echo bash @RUNROOT@/@SCRIPTPATH@/plot_construct_som.sh; }
function _unset_functions {
  unset -f _prompt _description _inp_data _inp_var _abort _outputs _runcommand _unset_functions
}
