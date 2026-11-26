# plot_assign_matching_label_onsky.sh Documentation & Housekeeping functions
function _prompt {
  if [ "$1" != "0" ]; then _message "Running plot_assign_matching_label_onsky.sh.\n"; fi
}
function _description {
  echo '# Plot on-sky inherited label availability and basis/target coordinate/label distributions.'
  echo '# match_base supplies one basis or one per target; run before removing it.'
  echo '# Match IDs/distances are not stored: these are distribution diagnostics, not pair separations.'
  echo '# Publish matching_label_plots_<DIAGNOSTIC_LABEL>; leave DATAHEAD and catalogues unchanged.'
  echo "# Input data: `_inp_data`"
}
_abort() {
  _message "An error occurred while running $0. Check @RUNROOT@/@LOGPATH@/.\n" >&2
  exit 1
}
trap '_abort' 0
set -e
function _inp_var {
  echo BV:DECNAME BV:DIAGNOSTIC_LABEL BV:LABELNAME BV:RANAME DATABLOCK P_RSCRIPT RUNROOT SCRIPTPATH STORAGEPATH
}
function _inp_data { echo DATAHEAD match_base; }
function _outputs { echo matching_label_plots_@BV:DIAGNOSTIC_LABEL@; }
function _runcommand { echo bash @RUNROOT@/@SCRIPTPATH@/plot_assign_matching_label_onsky.sh; }
function _unset_functions {
  unset -f _prompt _description _inp_data _inp_var _abort _outputs _runcommand _unset_functions
}
