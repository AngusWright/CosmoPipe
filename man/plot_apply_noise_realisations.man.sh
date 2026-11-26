# plot_apply_noise_realisations.sh Documentation & Housekeeping functions
function _prompt {
  if [ "$1" != "0" ]; then _message "Running plot_apply_noise_realisations.sh.\n"; fi
}
function _description {
  echo '# Compare freshly produced <source>_r<number> catalogues to their saved NOISE_REFERENCEBLOCK sources.'
  echo '# Show full-pair noise moments, ensemble RMS checks, and per-band scatter/residual plots.'
  echo '# Shared systematic gains are not interpreted as independent per-row noise.'
  echo '# Run immediately after apply_noise_realisations, before row selection or renaming.'
  echo '# Save the original in a data block before the producer, which removes old DATAHEAD files.'
  echo '# Publish PDFs in noise_realisation_plots_<DIAGNOSTIC_LABEL>; leave DATAHEAD unchanged.'
  echo "# Input data: `_inp_data`"
}
_abort() {
  _message "An error occurred while running $0. Check @RUNROOT@/@LOGPATH@/.\n" >&2
  exit 1
}
trap '_abort' 0
set -e
function _inp_var {
  echo BV:DIAGNOSTIC_LABEL BV:NOISE_REFERENCEBLOCK BV:REALISATION_FILT BV:REALISATION_STDEV BV:SYSTEMATIC_STDEV BV:WIDEFILT DATABLOCK P_RSCRIPT RUNROOT SCRIPTPATH STORAGEPATH
}
function _inp_data { echo DATAHEAD @BV:NOISE_REFERENCEBLOCK@; }
function _outputs { echo noise_realisation_plots_@BV:DIAGNOSTIC_LABEL@; }
function _runcommand { echo bash @RUNROOT@/@SCRIPTPATH@/plot_apply_noise_realisations.sh; }
function _unset_functions {
  unset -f _prompt _description _inp_data _inp_var _abort _outputs _runcommand _unset_functions
}
