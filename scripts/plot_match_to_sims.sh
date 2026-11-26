# Plot galselect's stored matching metadata and actual cloned feature pairs.
set -e
source "@RUNROOT@/@SCRIPTPATH@/diagnostic_plot_helpers.sh"
_diagnostic_begin simulation_match_plots "@DB:DATAHEAD@" "@BV:DIAGNOSTIC_LABEL@"
for ((diagnostic_index=0;diagnostic_index<${#diagnostic_files[@]};diagnostic_index++)); do
  _diagnostic_render simulation_match --z "@BV:ZSPECDATA@" --sim_z "@BV:ZSPECSIM@" \
    --data_features @BV:DATAFEATURES@ --sim_features @BV:SIMFEATURES@
done
_diagnostic_publish
