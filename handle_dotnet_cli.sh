#!/usr/bin/env bash
#
# .NET CLI utilities: create solutions, console apps, workers, class libraries, xUnit tests, Web APIs, and add projects to solutions.
#

set -euo pipefail

_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

_load_handle_folders() {
  if ! declare -f create_folder >/dev/null 2>&1; then
    # shellcheck source=handle_folders.sh
    source "${_SCRIPT_DIR}/handle_folders.sh"
  fi
}

# _require_dotnet
# Ensures the dotnet CLI is available.
_require_dotnet() {
  if ! command -v dotnet >/dev/null 2>&1; then
    echo "handle_dotnet_cli: dotnet CLI is not installed or not on PATH" >&2
    return 1
  fi
  return 0
}

# _validate_dotnet_name <name> <label>
# Validates solution or project names (single segment, safe characters).
_validate_dotnet_name() {
  local name="${1:-}"
  local label="${2:-name}"

  if [[ -z "$name" ]]; then
    echo "handle_dotnet_cli: ${label} cannot be empty" >&2
    return 1
  fi

  if [[ "$name" == */* ]] || [[ "$name" == */ ]] || [[ "$name" == /* ]]; then
    echo "handle_dotnet_cli: ${label} must not contain path separators: $name" >&2
    return 1
  fi

  if [[ "$name" == *..* ]]; then
    echo "handle_dotnet_cli: ${label} must not contain '..': $name" >&2
    return 1
  fi

  if [[ "$name" =~ [[:cntrl:]] ]]; then
    echo "handle_dotnet_cli: ${label} must not contain control characters" >&2
    return 1
  fi

  if ! [[ "$name" =~ ^[a-zA-Z][a-zA-Z0-9._-]*$ ]]; then
    echo "handle_dotnet_cli: ${label} must start with a letter and use only letters, digits, ., _, -: $name" >&2
    return 1
  fi

  return 0
}

# _validate_solution_folder <folder_name>
# Validates an optional solution folder label (same rules as a single folder name).
_validate_solution_folder() {
  _load_handle_folders
  validate_folder "$1"
}

# _resolve_project_path <project_name>
# Prints the expected .csproj path for a project created in the current directory.
_resolve_project_path() {
  local project_name="${1:-}"
  echo "${project_name}/${project_name}.csproj"
}

# _create_dotnet_project <template> <log_label> <project_name>
# Creates a project in the current directory using dotnet new.
_create_dotnet_project() {
  local template="${1:-}"
  local log_label="${2:-}"
  local project_name="${3:-}"

  if ! _require_dotnet; then
    return 1
  fi

  if ! _validate_dotnet_name "$project_name" "project name"; then
    return 1
  fi

  dotnet new "$template" --name "$project_name"
  echo "${log_label}: created $(_resolve_project_path "$project_name")"
  return 0
}

# create_solution <solution_name>
# Creates an empty .NET solution file in the current directory.
create_solution() {
  local solution_name="${1:-}"

  if ! _require_dotnet; then
    return 1
  fi

  if ! _validate_dotnet_name "$solution_name" "solution name"; then
    return 1
  fi

  dotnet new sln --name "$solution_name" --output "."
  echo "create_solution: created ./${solution_name}.sln"
  return 0
}

# create_classlib <project_name>
create_classlib() {
  _create_dotnet_project "classlib" "create_classlib" "${1:-}"
}

# create_console_app <project_name>
create_console_app() {
  _create_dotnet_project "console" "create_console_app" "${1:-}"
}

# create_worker <project_name>
create_worker() {
  _create_dotnet_project "worker" "create_worker" "${1:-}"
}

# create_xunit_test <project_name>
create_xunit_test() {
  _create_dotnet_project "xunit" "create_xunit_test" "${1:-}"
}

# create_webapi_controllers <project_name>
create_webapi_controllers() {
  local project_name="${1:-}"

  if ! _require_dotnet; then
    return 1
  fi

  if ! _validate_dotnet_name "$project_name" "project name"; then
    return 1
  fi

  dotnet new webapi --name "$project_name" --use-controllers true
  echo "create_webapi_controllers: created $(_resolve_project_path "$project_name")"
  return 0
}

# add_project_to_solution <solution_path> <project_path> [solution_folder]
# Adds a project to a solution. Pass an empty or "-" solution_folder to add at the root.
add_project_to_solution() {
  local solution_path="${1:-}"
  local project_path="${2:-}"
  local solution_folder="${3:-}"

  if ! _require_dotnet; then
    return 1
  fi

  if [[ -z "$solution_path" ]]; then
    echo "add_project_to_solution: solution path cannot be empty" >&2
    return 1
  fi

  if [[ -z "$project_path" ]]; then
    echo "add_project_to_solution: project path cannot be empty" >&2
    return 1
  fi

  if [[ ! -f "$solution_path" ]]; then
    echo "add_project_to_solution: solution not found: $solution_path" >&2
    return 1
  fi

  if [[ ! -f "$project_path" ]]; then
    echo "add_project_to_solution: project not found: $project_path" >&2
    return 1
  fi

  if [[ -n "$solution_folder" && "$solution_folder" != "-" ]]; then
    if ! _validate_solution_folder "$solution_folder"; then
      return 1
    fi
    dotnet sln "$solution_path" add "$project_path" --solution-folder "$solution_folder"
    echo "add_project_to_solution: added $project_path to $solution_path (folder: $solution_folder)"
  else
    dotnet sln "$solution_path" add "$project_path"
    echo "add_project_to_solution: added $project_path to $solution_path (root)"
  fi

  return 0
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]] && [[ $# -gt 0 ]]; then
  case "${1:-}" in
    create-solution)
      shift
      create_solution "${1:-}"
      ;;
    create-classlib)
      shift
      create_classlib "${1:-}"
      ;;
    create-console-app)
      shift
      create_console_app "${1:-}"
      ;;
    create-worker)
      shift
      create_worker "${1:-}"
      ;;
    create-xunit-test)
      shift
      create_xunit_test "${1:-}"
      ;;
    create-webapi-controllers)
      shift
      create_webapi_controllers "${1:-}"
      ;;
    add-to-solution)
      shift
      add_project_to_solution "${1:-}" "${2:-}" "${3:-}"
      ;;
    *)
      echo "Usage: $0 create-solution <solution_name>" >&2
      echo "       $0 create-classlib <project_name>" >&2
      echo "       $0 create-console-app <project_name>" >&2
      echo "       $0 create-worker <project_name>" >&2
      echo "       $0 create-xunit-test <project_name>" >&2
      echo "       $0 create-webapi-controllers <project_name>" >&2
      echo "       $0 add-to-solution <solution.sln> <project.csproj> [solution_folder|-]" >&2
      echo "  All create commands use the current directory as the output location." >&2
      exit 1
      ;;
  esac
fi
