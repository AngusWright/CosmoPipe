# Plot the input covariance and the priors produced by decorrelate_nzbias.
set -e
source "@RUNROOT@/@SCRIPTPATH@/diagnostic_plot_helpers.sh"
_diagnostic_begin nzbias_prior_plots "@DB:nzbias@" "@BV:DIAGNOSTIC_LABEL@"
for ((diagnostic_index=0;diagnostic_index<${#diagnostic_files[@]};diagnostic_index++)); do
  _diagnostic_pair nzcov "@DB:nzcov@"
  covariance=${diagnostic_paired}
  _diagnostic_pair nzbias_uncorr "@DB:nzbias_uncorr@"
  _diagnostic_render nz_priors --covariance "${covariance}" --uncorrelated "${diagnostic_paired}"
done
_diagnostic_publish
