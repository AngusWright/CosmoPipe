# Plot retained split footprints and the full row-aligned bin sidecar.
set -e
source "@RUNROOT@/@SCRIPTPATH@/diagnostic_plot_helpers.sh"
read -r -a split_files < <(printf '%s\n' "@DB:DATAHEAD@")
bins_files=()
for input in "${split_files[@]}"; do
  [ -f "${input}" ] || _diagnostic_error "Missing split catalogue ${input}"
  stem=${input%.*}
  [[ "${stem}" =~ _[0-9]+$ ]] || _diagnostic_error "Expected a spatial-split filename ending in _<number>"
  bins="${stem%_*}_bins.${input##*.}"
  found=false
  for previous in "${bins_files[@]}"; do
    if [ "${previous}" = "${bins}" ]; then found=true; break; fi
  done
  if [ "${found}" = false ]; then bins_files+=("${bins}"); fi
done
_diagnostic_begin spatial_split_plots "${bins_files[*]}" "@BV:DIAGNOSTIC_LABEL@"
for ((diagnostic_index=0;diagnostic_index<${#diagnostic_files[@]};diagnostic_index++)); do
  input=${diagnostic_files[diagnostic_index]}
  reference="${input%_bins.*}.${input##*.}"
  _diagnostic_source "spatial source" "@DB:@BV:SPLIT_REFERENCEBLOCK@@" "${reference##*/}"
  _diagnostic_render spatial --reference "${diagnostic_paired}" --ra "@BV:RANAME@" --dec "@BV:DECNAME@"
done
_diagnostic_publish
