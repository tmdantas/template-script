#!/usr/bin/env bash
#
# Folder handling utilities: validate names, create folders, and enter existing folders.
#

set -euo pipefail

# validate_folder <folder_name>
# Returns 0 if the folder name is valid for creation, 1 otherwise.
# Validates a single path segment (no slashes).
validate_folder() {
  local folder_name="${1:-}"

  if [[ -z "$folder_name" ]]; then
    echo "validate_folder: folder name cannot be empty" >&2
    return 1
  fi

  if [[ "$folder_name" == */* ]] || [[ "$folder_name" == */ ]] || [[ "$folder_name" == /* ]]; then
    echo "validate_folder: folder name must not contain path separators: $folder_name" >&2
    return 1
  fi

  if [[ "$folder_name" == *..* ]]; then
    echo "validate_folder: folder name must not contain '..': $folder_name" >&2
    return 1
  fi

  if [[ "$folder_name" =~ [[:cntrl:]] ]]; then
    echo "validate_folder: folder name must not contain control characters" >&2
    return 1
  fi

  if ! [[ "$folder_name" =~ ^[a-zA-Z0-9._-]+$ ]]; then
    echo "validate_folder: folder name contains invalid characters (use a-z, A-Z, 0-9, ., _, -): $folder_name" >&2
    return 1
  fi

  if [[ "$folder_name" == "." ]] || [[ "$folder_name" == ".." ]]; then
    echo "validate_folder: invalid folder name: $folder_name" >&2
    return 1
  fi

  return 0
}

# _validate_folder_path <relative_path>
# Validates a relative path (may contain slashes) for ensure_folder.
_validate_folder_path() {
  local folder_path="${1:-}"

  if [[ -z "$folder_path" ]]; then
    echo "ensure_folder: folder path cannot be empty" >&2
    return 1
  fi

  if [[ "$folder_path" == /* ]]; then
    echo "ensure_folder: absolute paths are not allowed: $folder_path" >&2
    return 1
  fi

  if [[ "$folder_path" == *..* ]]; then
    echo "ensure_folder: folder path must not contain '..': $folder_path" >&2
    return 1
  fi

  if [[ "$folder_path" =~ [[:cntrl:]] ]]; then
    echo "ensure_folder: folder path must not contain control characters" >&2
    return 1
  fi

  local segment
  local IFS='/'
  for segment in $folder_path; do
    if [[ -z "$segment" ]]; then
      continue
    fi
    if ! validate_folder "$segment"; then
      return 1
    fi
  done

  return 0
}

# create_folder <folder_name> <parent_path>
# Validates the folder name, creates it under the parent, and returns 0 on success.
create_folder() {
  local folder_name="${1:-}"
  local parent_path="${2:-}"

  if [[ -z "$parent_path" ]]; then
    echo "create_folder: parent path cannot be empty" >&2
    return 1
  fi

  if ! validate_folder "$folder_name"; then
    return 1
  fi

  if [[ "$parent_path" == *..* ]]; then
    echo "create_folder: parent path must not contain '..'" >&2
    return 1
  fi

  local target="${parent_path%/}/${folder_name}"

  mkdir -p "$target"
  echo "create_folder: created $target"
  return 0
}

# ensure_folder <folder_path>
# Validates the path, enters the folder if it already exists, or reports that it is missing.
# Does not create folders. When sourced, cd affects the current shell; when run as a script, only the subshell moves.
ensure_folder() {
  local folder_path="${1:-}"

  if ! _validate_folder_path "$folder_path"; then
    return 1
  fi

  if [[ ! -d "$folder_path" ]]; then
    echo "ensure_folder: folder does not exist: $folder_path" >&2
    return 1
  fi

  if ! cd "$folder_path"; then
    echo "ensure_folder: failed to enter $folder_path" >&2
    return 1
  fi

  echo "ensure_folder: now in $(pwd)"
  return 0
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]] && [[ $# -gt 0 ]]; then
  case "${1:-}" in
    validate)
      shift
      validate_folder "${1:-}"
      ;;
    create)
      shift
      create_folder "${1:-}" "${2:-}"
      ;;
    ensure)
      shift
      ensure_folder "${1:-}"
      ;;
    *)
      echo "Usage: $0 validate <folder_name>" >&2
      echo "       $0 create <folder_name> <parent_path>" >&2
      echo "       $0 ensure <folder_path>  (enter existing folder only)" >&2
      echo "Note: source this script to keep cwd after 'ensure'." >&2
      exit 1
      ;;
  esac
fi
