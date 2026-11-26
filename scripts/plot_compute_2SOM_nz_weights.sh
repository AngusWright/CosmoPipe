# Plot calibrated spec weights and before/after wide weight retention.
set -e
source "@RUNROOT@/@SCRIPTPATH@/diagnostic_plot_helpers.sh"
_diagnostic_begin som_weight_plots "@DB:ALLHEAD@" "@BV:DIAGNOSTIC_LABEL@"
weight_options=()
if [ -n "@BV:CALIBWEIGHTNAME@" ]; then weight_options=(--original_weight "@BV:CALIBWEIGHTNAME@"); fi
if [ -n "@BV:WEIGHTNAME@" ]; then weight_options+=(--weight "@BV:WEIGHTNAME@"); fi
for ((diagnostic_index=0;diagnostic_index<${#diagnostic_files[@]};diagnostic_index++)); do
  _diagnostic_pair som_weight_wide "@DB:som_weight_wide@"
  before=${diagnostic_paired}
  _diagnostic_pair som_weight_wide_gold "@DB:som_weight_wide_gold@"
  gold=${diagnostic_paired}
  _diagnostic_pair som_weight_transfer "@DB:som_weight_transfer@"
  _diagnostic_render som_weights --reference "${before}" --wide "${gold}" \
    --transfer "${diagnostic_paired}" --z "@BV:ZSPECNAME@" "${weight_options[@]}"
done
_diagnostic_publish
