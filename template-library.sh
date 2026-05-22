#!/usr/bin/env bash
#
# Library template: validates/installs .NET SDK, creates folder structure, and scaffolds a .NET solution in src.
#

set -euo pipefail

readonly DEFAULT_DOTNET_VERSION=8
readonly LIBRARY_SOLUTION_NAME="IPB.Llibraries"
readonly LIBRARY_NAME="IPB.Libraries.Notification"
readonly LIBRARY_VERSION_PREFIX="0.0.1"
readonly LIBRARY_AUTHORS="IPB"
readonly LIBRARY_COMPANY="IPB"
readonly LIBRARY_PACKAGE_TAGS="notification;ipb;library"

_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

_load_handlers() {
  if ! declare -f create_folder >/dev/null 2>&1; then
    # shellcheck source=handle_folders.sh
    source "${_SCRIPT_DIR}/handle_folders.sh"
  fi
  if ! declare -f create_file >/dev/null 2>&1; then
    # shellcheck source=handle_files.sh
    source "${_SCRIPT_DIR}/handle_files.sh"
  fi
  if ! declare -f validate_dotnet_sdk >/dev/null 2>&1; then
    # shellcheck source=handle_dotnet.sh
    source "${_SCRIPT_DIR}/handle_dotnet.sh"
  fi
  if ! declare -f create_solution >/dev/null 2>&1; then
    # shellcheck source=handle_dotnet_cli.sh
    source "${_SCRIPT_DIR}/handle_dotnet_cli.sh"
  fi
}

# _ensure_dotnet_sdk [major_version]
# Validates .NET SDK is installed; installs it via handle_dotnet.sh when missing.
_ensure_dotnet_sdk() {
  local dotnet_version="${1:-$DEFAULT_DOTNET_VERSION}"

  if validate_dotnet_sdk "$dotnet_version" 2>/dev/null; then
    return 0
  fi

  echo "create_library_template: .NET SDK ${dotnet_version}.x not found, installing..."
  install_dotnet_sdk "$dotnet_version"
}

# _configure_classlib_csproj
# Configures version, authors, company, package tags, and build properties in the class library csproj.
_configure_classlib_csproj() {
  local csproj="${LIBRARY_NAME}/${LIBRARY_NAME}.csproj"
  local tmp
  local version_prefix_tag="<VersionPrefix>${LIBRARY_VERSION_PREFIX}</VersionPrefix>"
  local metadata_lines=(
    "    <Authors>${LIBRARY_AUTHORS}</Authors>"
    "    <Company>${LIBRARY_COMPANY}</Company>"
    "    <PackageTags>${LIBRARY_PACKAGE_TAGS}</PackageTags>"
    "    <PublishTrimmed>false</PublishTrimmed>"
    "    <IncludeBuildOutput>true</IncludeBuildOutput>"
  )
  local metadata_line
  local anchor_pattern
  local current_file
  local next_file

  if [[ ! -f "$csproj" ]]; then
    echo "create_library_template: csproj not found: $csproj" >&2
    return 1
  fi

  if ! grep -q '<VersionPrefix>' "$csproj"; then
    tmp="$(mktemp)"
    if grep -qE '<Version>1\.0\.0</Version>' "$csproj"; then
      sed "s/<Version>1\.0\.0<\/Version>/${version_prefix_tag}/" "$csproj" > "$tmp"
    elif grep -qE '<Version>' "$csproj"; then
      sed "s/<Version>[^<]*<\/Version>/${version_prefix_tag}/" "$csproj" > "$tmp"
    else
      sed "s|\(<TargetFramework>[^<]*</TargetFramework>\)|\1\n    ${version_prefix_tag}|" "$csproj" > "$tmp"
    fi
    mv "$tmp" "$csproj"
    echo "create_library_template: updated ${csproj} to ${version_prefix_tag}"
  fi

  if grep -q '<Authors>' "$csproj"; then
    echo "create_library_template: ${csproj} package metadata already configured"
    return 0
  fi

  if grep -q '<VersionPrefix>' "$csproj"; then
    anchor_pattern='/<VersionPrefix>/'
  else
    anchor_pattern='/<TargetFramework>/'
  fi

  current_file="$csproj"
  for metadata_line in "${metadata_lines[@]}"; do
    next_file="$(mktemp)"
    awk -v insert="$metadata_line" '
      '"${anchor_pattern}"' { print; print insert; next }
      { print }
    ' "$current_file" > "$next_file"
    if [[ "$current_file" != "$csproj" ]]; then
      rm -f "$current_file"
    fi
    current_file="$next_file"
  done

  mv "$current_file" "$csproj"
  echo "create_library_template: updated ${csproj} package metadata"
  return 0
}

# _scaffold_library_solution
# Creates solution, class library, and unit test projects inside the current directory (src).
_scaffold_library_solution() {
  local solution_file="./${LIBRARY_SOLUTION_NAME}.sln"
  local library_project="${LIBRARY_NAME}/${LIBRARY_NAME}.csproj"
  local test_project_name="${LIBRARY_NAME}.Test"
  local test_project="${test_project_name}/${test_project_name}.csproj"

  create_solution "$LIBRARY_SOLUTION_NAME"
  create_classlib "$LIBRARY_NAME"
  _configure_classlib_csproj
  add_project_to_solution "$solution_file" "$library_project"

  create_xunit_test "$test_project_name"
  add_project_to_solution "$solution_file" "$test_project"

  echo "create_library_template: solution ${LIBRARY_SOLUTION_NAME}.sln with ${LIBRARY_NAME} and ${test_project_name}"
}

# create_library_template [dotnet_major_version]
# Creates the standard library folder structure next to this script file.
create_library_template() {
  local dotnet_version="${1:-$DEFAULT_DOTNET_VERSION}"
  local original_dir

  _load_handlers
  _ensure_dotnet_sdk "$dotnet_version"

  original_dir="$(pwd)"
  cd "$_SCRIPT_DIR"

  create_folder "src" "."
  create_folder "documentation" "."
  create_folder "database" "."

  create_file "sample.txt" \
    "This folder should be used to add the documentation for the library." \
    "documentation"

  create_file "samples.sql" \
    "-- This folder should be used to include the SQL script files." \
    "database"

  ensure_folder "src"
  _scaffold_library_solution

  cd "$original_dir"
  echo "create_library_template: library template created in ${_SCRIPT_DIR}"
  return 0
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]] && [[ $# -gt 0 ]]; then
  case "${1:-}" in
    create)
      shift
      create_library_template "${1:-$DEFAULT_DOTNET_VERSION}"
      ;;
    *)
      echo "Usage: $0 create [dotnet_major_version]" >&2
      echo "  Creates the template in the same folder as this script (${_SCRIPT_DIR})" >&2
      echo "  dotnet_major_version: .NET SDK to validate/install (default: ${DEFAULT_DOTNET_VERSION})" >&2
      echo "  Solution name: ${LIBRARY_SOLUTION_NAME}" >&2
      echo "  Library name: ${LIBRARY_NAME}" >&2
      echo "  Test project name: ${LIBRARY_NAME}.Test" >&2
      exit 1
      ;;
  esac
fi
