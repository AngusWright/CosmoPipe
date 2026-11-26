# plot_add_prior_weights.sh Documentation & Housekeeping functions
function _prompt {
  if [ "$1" != "0" ]; then _message "Running plot_add_prior_weights.sh.\n"; fi
}
function _description {
  echo '# Plot PriorWeight distributions, redshift/magnitude dependence and reweighted redshift profiles.'
  echo '# An empty WEIGHTNAME means unit original weights; zero weights remain explicitly represented.'
  echo '# Run before removing REFMAGNAME; publish prior_weight_plots_<DIAGNOSTIC_LABEL>.'
  echo '# DATAHEAD and catalogues are unchanged.'
  echo "# Input data: `_inp_data`"
}
_abort() {
  _message "An error occurred while running $0. Check @RUNROOT@/@LOGPATH@/.\n" >&2
  exit 1
}
trap '_abort' 0
set -e
function _inp_var {
  echo BV:DIAGNOSTIC_LABEL BV:REFMAGNAME BV:WEIGHTNAME BV:ZSPECNAME DATABLOCK P_RSCRIPT RUNROOT SCRIPTPATH STORAGEPATH
}
function _inp_data { echo DATAHEAD; }
function _outputs { echo prior_weight_plots_@BV:DIAGNOSTIC_LABEL@; }
function _runcommand { echo bash @RUNROOT@/@SCRIPTPATH@/plot_add_prior_weights.sh; }
function _unset_functions {
  unset -f _prompt _description _inp_data _inp_var _abort _outputs _runcommand _unset_functions
}
