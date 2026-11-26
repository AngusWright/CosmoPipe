# Plot construct_som outputs, preserving DATAHEAD.
set -e
source "@RUNROOT@/@SCRIPTPATH@/diagnostic_plot_helpers.sh"
_diagnostic_begin som_training_plots "@DB:DATAHEAD@" "@BV:DIAGNOSTIC_LABEL@"
for ((diagnostic_index=0;diagnostic_index<${#diagnostic_files[@]};diagnostic_index++)); do
  _diagnostic_render som_training
done
_diagnostic_publish
