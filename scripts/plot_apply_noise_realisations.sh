# Compare each realisation with its source retained in NOISE_REFERENCEBLOCK.
set -e
source "@RUNROOT@/@SCRIPTPATH@/diagnostic_plot_helpers.sh"
_diagnostic_begin noise_realisation_plots "@DB:DATAHEAD@" "@BV:DIAGNOSTIC_LABEL@"
for ((diagnostic_index=0;diagnostic_index<${#diagnostic_files[@]};diagnostic_index++)); do
  input=${diagnostic_files[diagnostic_index]}
  stem=${input%.*}
  [[ "${stem}" =~ _r[0-9]+$ ]] || _diagnostic_error "Expected a realisation filename ending in _r<number>"
  reference="${stem%_r*}.${input##*.}"
  _diagnostic_source "noise source" "@DB:@BV:NOISE_REFERENCEBLOCK@@" "${reference##*/}"
  _diagnostic_render noise --reference "${diagnostic_paired}" \
    --infilt @BV:REALISATION_FILT@ --outfilt @BV:WIDEFILT@ \
    --stdev @BV:REALISATION_STDEV@ --sys_stdev @BV:SYSTEMATIC_STDEV@
done
_diagnostic_publish
