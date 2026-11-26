# Shared publication and pairing helpers for the Nz diagnostic wrappers.

_diagnostic_error() {
  _message "ERROR: $*.\n" >&2
  exit 1
}

_diagnostic_begin() {
  diagnostic_prefix=$1
  diagnostic_label=$3
  [[ "${diagnostic_label}" =~ ^[A-Za-z0-9_]+$ ]] ||
    _diagnostic_error "DIAGNOSTIC_LABEL must be non-empty and contain only letters, digits and underscores"
  read -r -a diagnostic_files < <(printf '%s\n' "$2")
  [ "${#diagnostic_files[@]}" -gt 0 ] || _diagnostic_error "No diagnostic inputs"
  diagnostic_block="${diagnostic_prefix}_${diagnostic_label}"
  diagnostic_directory="@RUNROOT@/@STORAGEPATH@/@DATABLOCK@/${diagnostic_block}"
  mkdir -p "${diagnostic_directory}"
  diagnostic_stage=$(mktemp -d "${diagnostic_directory}/.pending.XXXXXX")
  trap 'rm -f "${diagnostic_stage}/"*; rmdir "${diagnostic_stage}"' EXIT
  diagnostic_outputs=()
}

_diagnostic_pair() {
  local name=$1 values=$2
  read -r -a diagnostic_pairs < <(printf '%s\n' "${values}")
  [ "${#diagnostic_pairs[@]}" -eq 1 ] ||
    [ "${#diagnostic_pairs[@]}" -eq "${#diagnostic_files[@]}" ] ||
    _diagnostic_error "${name} requires one file or one file per diagnostic input"
  if [ "${#diagnostic_pairs[@]}" -eq 1 ]; then
    diagnostic_paired=${diagnostic_pairs[0]}
  else
    diagnostic_paired=${diagnostic_pairs[diagnostic_index]}
  fi
  [ -f "${diagnostic_paired}" ] || _diagnostic_error "Missing ${name} ${diagnostic_paired}"
}

_diagnostic_source() {
  local name=$1 values=$2 basename=$3 file
  local -a references
  read -r -a references < <(printf '%s\n' "${values}")
  diagnostic_paired=''
  for file in "${references[@]}"; do
    if [ "${file##*/}" = "${basename}" ]; then
      [ -z "${diagnostic_paired}" ] || _diagnostic_error "Ambiguous ${name} for ${basename}"
      diagnostic_paired=${file}
    fi
  done
  [ -n "${diagnostic_paired}" ] && [ -f "${diagnostic_paired}" ] ||
    _diagnostic_error "Missing saved ${name} for ${basename}"
}

_diagnostic_render() {
  local kind=$1
  shift
  local input=${diagnostic_files[diagnostic_index]} base
  [ -f "${input}" ] || _diagnostic_error "Missing input ${input}"
  base=${input##*/}
  local output="$((diagnostic_index+1))_${base%.*}_diagnostic.pdf"
  _message " > Plotting ${kind}: ${base}.\n"
  @P_RSCRIPT@ "@RUNROOT@/@SCRIPTPATH@/plot_nz_diagnostics.R" \
    --kind "${kind}" --input "${input}" --output "${diagnostic_stage}/${output}" \
    --title "${diagnostic_label}" "$@" 2>&1
  [ -s "${diagnostic_stage}/${output}" ] || _diagnostic_error "Renderer produced no figure for ${input}"
  diagnostic_outputs+=("${output}")
}

_diagnostic_publish() {
  local output
  for output in "${diagnostic_outputs[@]}"; do
    mv -f "${diagnostic_stage}/${output}" "${diagnostic_directory}/${output}"
  done
  _write_datablock "${diagnostic_block}" "${diagnostic_outputs[*]}"
}
