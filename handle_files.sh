#!/usr/bin/env bash
#
# File handling utilities: validate file names and create files safely.
#

set -euo pipefail

_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

_load_handle_folders() {
  if ! declare -f create_folder >/dev/null 2>&1; then
    # shellcheck source=handle_folders.sh
    source "${_SCRIPT_DIR}/handle_folders.sh"
  fi
}

# validate_file <filename>
# Returns 0 if the filename is valid, 1 otherwise.
# Prints errors to stderr.
validate_file() {
  local filename="${1:-}"

  if [[ -z "$filename" ]]; then
    echo "validate_file: filename cannot be empty" >&2
    return 1
  fi

  if [[ "$filename" == */* ]] || [[ "$filename" == */ ]] || [[ "$filename" == /* ]]; then
    echo "validate_file: filename must not contain path separators: $filename" >&2
    return 1
  fi

  if [[ "$filename" == *..* ]]; then
    echo "validate_file: filename must not contain '..': $filename" >&2
    return 1
  fi

  if [[ "$filename" =~ [[:cntrl:]] ]]; then
    echo "validate_file: filename must not contain control characters" >&2
    return 1
  fi

  # Allow letters, digits, dot, underscore, hyphen; must have at least one non-dot char
  if ! [[ "$filename" =~ ^[a-zA-Z0-9._-]+$ ]]; then
    echo "validate_file: filename contains invalid characters (use a-z, A-Z, 0-9, ., _, -): $filename" >&2
    return 1
  fi

  if [[ "$filename" == "." ]] || [[ "$filename" == ".." ]]; then
    echo "validate_file: invalid filename: $filename" >&2
    return 1
  fi

  return 0
}

# create_file <filename> <content> <folder>
# Validates the filename and writes the file into an existing folder.
# Returns 0 on success, 1 on validation or write failure.
create_file() {
  local filename="${1:-}"
  local content="${2:-}"
  local folder="${3:-}"

  if [[ -z "$folder" ]]; then
    echo "create_file: folder cannot be empty" >&2
    return 1
  fi

  if ! validate_file "$filename"; then
    return 1
  fi

  if [[ "$folder" == *..* ]]; then
    echo "create_file: folder path must not contain '..'" >&2
    return 1
  fi

  if [[ ! -d "$folder" ]]; then
    echo "create_file: folder does not exist: $folder" >&2
    return 1
  fi

  local target="${folder%/}/${filename}"

  printf '%s' "$content" > "$target"
  echo "create_file: created $target"
  return 0
}

# _create_folder_path <folder_path>
# Creates each segment of a relative folder path using handle_folders.sh.
_create_folder_path() {
  local folder_path="${1:-}"

  if ! _validate_folder_path "$folder_path"; then
    return 1
  fi

  local parent="."
  local segment
  local IFS='/'
  for segment in $folder_path; do
    if [[ -z "$segment" ]]; then
      continue
    fi
    local current="${parent%/}/${segment}"
    if [[ ! -d "$current" ]]; then
      if ! create_folder "$segment" "$parent"; then
        return 1
      fi
    fi
    parent="$current"
  done

  return 0
}

# create_file_and_folder <filename> <content> <folder>
# Creates the folder path via handle_folders.sh, then writes the file with create_file.
create_file_and_folder() {
  local filename="${1:-}"
  local content="${2:-}"
  local folder="${3:-}"

  if [[ -z "$folder" ]]; then
    echo "create_file_and_folder: folder cannot be empty" >&2
    return 1
  fi

  _load_handle_folders

  if ! _create_folder_path "$folder"; then
    return 1
  fi

  create_file "$filename" "$content" "$folder"
}

# When sourced, only functions are defined; when executed directly, run CLI if args given.
if [[ "${BASH_SOURCE[0]}" == "${0}" ]] && [[ $# -gt 0 ]]; then
  case "${1:-}" in
    validate)
      shift
      validate_file "${1:-}"
      ;;
    create)
      shift
      create_file "${1:-}" "${2:-}" "${3:-}"
      ;;
    create-with-folder)
      shift
      create_file_and_folder "${1:-}" "${2:-}" "${3:-}"
      ;;
    *)
      echo "Usage: $0 validate <filename>" >&2
      echo "       $0 create <filename> <content> <folder>  (folder must exist)" >&2
      echo "       $0 create-with-folder <filename> <content> <folder>" >&2
      exit 1
      ;;
  esac
fi
