#
# plot_transfer_function.sh Documentation & Housekeeping functions
#

#Starting Prompt {{{
function _prompt {
  if [ "$1" != "0" ]; then
    _message "@BLU@=================================================@DEF@\n"
    _message "@BLU@== @RED@ Running plot_transfer_function.sh Mode @BLU@ ==@DEF@\n"
    _message "@BLU@=================================================@DEF@\n"
  fi
}
#}}}

#Mode description {{{
function _description {
  echo "#"
  echo '# Plot transfer matrices produced by compute_transfer_function in DATAHEAD.'
  echo '# Show paired-source counts and linked-cell counts for the deep and wide SOMs.'
  echo '# Unclustered maps use kohonen rectangular unit-ID grids from the configured dimensions.'
  echo '# Finite NCLUSTER is shown by non-spatial group ID, not as a SOM unit map.'
  echo '# Publish one coverage PDF per matrix in transfer_function_plots; DATAHEAD is unchanged.'
  echo "#"
  echo "# Function takes input data:"
  echo "# `_inp_data`"
  echo "#"
}
#}}}

# Abort Message {{{
_abort()
{
  _message "@BLU@ An error occurred while running:\n@DEF@$0.\n" >&2
  _message "@BLU@ Check @RUNROOT@/@LOGPATH@/ for this step's log.\n" >&2
  exit 1
}
trap '_abort' 0
set -e
#}}}

# Input variables {{{
function _inp_var {
  echo BLU BV:DEEPSOM_DIM BV:NCLUSTER BV:WIDESOM_DIM DATABLOCK DEF P_RSCRIPT RED RUNROOT SCRIPTPATH STORAGEPATH
}
#}}}

# Input data {{{
function _inp_data {
  echo DATAHEAD
}
#}}}

# Output data {{{
function _outputs {
  echo transfer_function_plots
}
#}}}

# Execution command {{{
function _runcommand {
  echo bash @RUNROOT@/@SCRIPTPATH@/plot_transfer_function.sh
}
#}}}

# Unset Function command {{{
function _unset_functions {
  unset -f _prompt _description _inp_data _inp_var _abort _outputs _runcommand _unset_functions
}
#}}}

#Additional Functions
