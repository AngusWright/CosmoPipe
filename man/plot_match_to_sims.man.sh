# plot_match_to_sims.sh Documentation & Housekeeping functions
function _prompt {
  if [ "$1" != "0" ]; then _message "Running plot_match_to_sims.sh.\n"; fi
}
function _description {
  echo '# Plot stored galselect match_dist, idx_match reuse, n_neigh and z_range.'
  echo '# Compare actual cloned data redshifts/features with their matched simulation rows.'
  echo '# Recognise the _data suffix added by galselect when cloned names collide.'
  echo '# DATAFEATURES/SIMFEATURES name stored numeric columns, not feature expressions.'
  echo '# Run after LDAC conversion; publish simulation_match_plots_<DIAGNOSTIC_LABEL>.'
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
  echo BV:DATAFEATURES BV:DIAGNOSTIC_LABEL BV:SIMFEATURES BV:ZSPECDATA BV:ZSPECSIM DATABLOCK P_RSCRIPT RUNROOT SCRIPTPATH STORAGEPATH
}
function _inp_data { echo DATAHEAD; }
function _outputs { echo simulation_match_plots_@BV:DIAGNOSTIC_LABEL@; }
function _runcommand { echo bash @RUNROOT@/@SCRIPTPATH@/plot_match_to_sims.sh; }
function _unset_functions {
  unset -f _prompt _description _inp_data _inp_var _abort _outputs _runcommand _unset_functions
}
