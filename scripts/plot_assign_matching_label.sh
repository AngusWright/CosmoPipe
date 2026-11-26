# Diagnose feature-space label inheritance without recomputing matches.
set -e
source "@RUNROOT@/@SCRIPTPATH@/diagnostic_plot_helpers.sh"
_diagnostic_begin matching_label_plots "@DB:DATAHEAD@" "@BV:DIAGNOSTIC_LABEL@"
for ((diagnostic_index=0;diagnostic_index<${#diagnostic_files[@]};diagnostic_index++)); do
  _diagnostic_pair match_base "@DB:match_base@"
  _diagnostic_render label_match --reference "${diagnostic_paired}" \
    --label "@BV:LABELNAME@" --features @BV:DATAFEATURES@
done
_diagnostic_publish
