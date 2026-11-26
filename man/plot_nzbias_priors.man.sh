# plot_nzbias_priors.sh Documentation & Housekeeping functions
function _prompt {
  if [ "$1" != "0" ]; then _message "Running plot_nzbias_priors.sh.\n"; fi
}
function _description {
  echo '# Plot predefined n(z) mean priors with covariance uncertainties and decorrelated parameter means.'
  echo '# Plot full covariance and correlation (helpRfuncs::plot_covcor); zero-variance correlations are grey.'
  echo '# Run after decorrelate_nzbias; publish nzbias_prior_plots_<DIAGNOSTIC_LABEL>.'
  echo '# DATAHEAD and input prior files are unchanged.'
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
function _inp_data { echo nzbias nzcov nzbias_uncorr; }
function _outputs { echo nzbias_prior_plots_@BV:DIAGNOSTIC_LABEL@; }
function _runcommand { echo bash @RUNROOT@/@SCRIPTPATH@/plot_nzbias_priors.sh; }
function _unset_functions {
  unset -f _prompt _description _inp_data _inp_var _abort _outputs _runcommand _unset_functions
}
