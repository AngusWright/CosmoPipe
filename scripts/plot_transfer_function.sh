#=========================================
#
# File Name : plot_transfer_function.sh
# Plot the deep and wide coverage of transfer matrices in DATAHEAD.
#
#=========================================

set -e

transfer_catalogues="@DB:DATAHEAD@"
read -r -a transfer_files < <(printf '%s\n' "${transfer_catalogues}")
if [ "${#transfer_files[@]}" -eq 0 ]; then
  _message "ERROR: plot_transfer_function requires transfer matrices in DATAHEAD.\n" >&2
  exit 1
fi

plotblock="transfer_function_plots"
outputdir="@RUNROOT@/@STORAGEPATH@/@DATABLOCK@/${plotblock}"
outputs=()
for transfer in "${transfer_files[@]}"
do
  if [ ! -f "${transfer}" ]; then
    _message "ERROR: missing transfer matrix ${transfer}.\n" >&2
    exit 1
  fi
  base=${transfer##*/}
  output="${base%.*}_coverage.pdf"
  for previous in "${outputs[@]}"
  do
    if [ "${output}" = "${previous}" ]; then
      _message "ERROR: transfer matrix names produce duplicate plot ${output}.\n" >&2
      exit 1
    fi
  done
  outputs+=("${output}")
done

mkdir -p "${outputdir}"
temporary=''
trap 'if [ -n "${temporary}" ]; then rm -f "${temporary}"; fi' EXIT
for ((i=0;i<${#transfer_files[@]};i++))
do
  transfer=${transfer_files[i]}
  temporary=$(mktemp "${outputdir}/.${outputs[i]}.XXXXXX")
  _message " > Plotting transfer coverage for ${transfer##*/}.\n"
  @P_RSCRIPT@ "@RUNROOT@/@SCRIPTPATH@/plot_transfer_function.R" \
    --input "${transfer}" \
    --deep_dim @BV:DEEPSOM_DIM@ \
    --wide_dim @BV:WIDESOM_DIM@ \
    --ncluster @BV:NCLUSTER@ \
    --output "${temporary}" 2>&1
  if [ ! -s "${temporary}" ]; then
    _message "ERROR: plot_transfer_function produced no figure for ${transfer}.\n" >&2
    exit 1
  fi
  mv -f "${temporary}" "${outputdir}/${outputs[i]}"
  temporary=''
done
_write_datablock "${plotblock}" "${outputs[*]}"
