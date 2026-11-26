# Plot prior-volume weights and their effect on redshift distributions.
set -e
source "@RUNROOT@/@SCRIPTPATH@/diagnostic_plot_helpers.sh"
_diagnostic_begin prior_weight_plots "@DB:DATAHEAD@" "@BV:DIAGNOSTIC_LABEL@"
weight_options=()
if [ -n "@BV:WEIGHTNAME@" ]; then weight_options=(--original_weight "@BV:WEIGHTNAME@"); fi
for ((diagnostic_index=0;diagnostic_index<${#diagnostic_files[@]};diagnostic_index++)); do
  _diagnostic_render prior_weights --z "@BV:ZSPECNAME@" --mag "@BV:REFMAGNAME@" "${weight_options[@]}"
done
_diagnostic_publish
