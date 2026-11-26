# plot_assign_somcell.sh Documentation & Housekeeping functions
function _prompt {
  if [ "$1" != "0" ]; then _message "Running plot_assign_somcell.sh.\n"; fi
}
function _description {
  echo '# Plot assigned cellID/groupID occupations, empty units and unassigned sources.'
  echo '# SOMBLOCK supplies one trained SOM or one per catalogue; kohonen preserves its real grid.'
  echo '# Group charts are non-spatial: clustered group IDs are not mapped to invented units.'
  echo '# Publish PDFs in som_cell_plots_<DIAGNOSTIC_LABEL>; leave DATAHEAD unchanged.'
  echo "# Input data: `_inp_data`"
}
_abort() {
  _message "An error occurred while running $0. Check @RUNROOT@/@LOGPATH@/.\n" >&2
  exit 1
}
trap '_abort' 0
set -e
function _inp_var {
  echo BV:DIAGNOSTIC_LABEL BV:SOMBLOCK DATABLOCK P_RSCRIPT RUNROOT SCRIPTPATH STORAGEPATH
}
function _inp_data { echo ALLHEAD @BV:SOMBLOCK@; }
function _outputs { echo som_cell_plots_@BV:DIAGNOSTIC_LABEL@; }
function _runcommand { echo bash @RUNROOT@/@SCRIPTPATH@/plot_assign_somcell.sh; }
function _unset_functions {
  unset -f _prompt _description _inp_data _inp_var _abort _outputs _runcommand _unset_functions
}
