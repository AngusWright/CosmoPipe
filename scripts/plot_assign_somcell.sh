# Plot assigned cell/group populations on the actual trained SOM.
set -e
source "@RUNROOT@/@SCRIPTPATH@/diagnostic_plot_helpers.sh"
_diagnostic_begin som_cell_plots "@DB:ALLHEAD@" "@BV:DIAGNOSTIC_LABEL@"
for ((diagnostic_index=0;diagnostic_index<${#diagnostic_files[@]};diagnostic_index++)); do
  _diagnostic_pair SOM "@DB:@BV:SOMBLOCK@@"
  _diagnostic_render som_assignment --som "${diagnostic_paired}"
done
_diagnostic_publish
