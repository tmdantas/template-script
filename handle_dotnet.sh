#!/usr/bin/env bash
#
# .NET SDK utilities for Ubuntu (Docker): validate and install SDK versions 8–10.
#

set -euo pipefail

readonly DOTNET_MIN_MAJOR=8
readonly DOTNET_MAX_MAJOR=10
readonly DOTNET_BACKPORTS_PPA="ppa:dotnet/backports"

# _require_ubuntu
# Ensures the script runs on Ubuntu (e.g. ubuntu:latest Docker image).
_require_ubuntu() {
  if [[ ! -f /etc/os-release ]]; then
    echo "install_dotnet_sdk: /etc/os-release not found (Ubuntu required)" >&2
    return 1
  fi

  # shellcheck source=/dev/null
  source /etc/os-release

  if [[ "${ID}" != "ubuntu" ]]; then
    echo "install_dotnet_sdk: Ubuntu is required (use an ubuntu Docker image), detected: ${ID:-unknown}" >&2
    return 1
  fi

  return 0
}

# _apt
# Runs apt-get as root or via sudo.
_apt() {
  if [[ "${EUID}" -eq 0 ]]; then
    apt-get "$@"
  elif command -v sudo >/dev/null 2>&1; then
    sudo apt-get "$@"
  else
    echo "install_dotnet_sdk: root or sudo is required to run apt-get" >&2
    return 1
  fi
}

# _apt_add_repository
# Adds an apt repository as root or via sudo.
_apt_add_repository() {
  if [[ "${EUID}" -eq 0 ]]; then
    add-apt-repository "$@"
  elif command -v sudo >/dev/null 2>&1; then
    sudo add-apt-repository "$@"
  else
    echo "install_dotnet_sdk: root or sudo is required to add apt repositories" >&2
    return 1
  fi
}

# _dotnet_bin
# Prints the path to the dotnet executable, or returns 1 if not found.
_dotnet_bin() {
  if command -v dotnet >/dev/null 2>&1; then
    command -v dotnet
    return 0
  fi

  return 1
}

# _dotnet_sdk_package <major_version>
# Maps a major version to the Ubuntu apt package name.
_dotnet_sdk_package() {
  local version="${1:-}"
  echo "dotnet-sdk-${version}.0"
}

# _apt_package_available <package>
# Returns 0 if the package has an installation candidate.
_apt_package_available() {
  local package="${1:-}"
  apt-cache policy "$package" 2>/dev/null | awk '/Candidate:/ { print $2 }' | grep -qv "(none)"
}

# _ensure_apt_prerequisites
# Installs tools required for apt-based .NET installation.
_ensure_apt_prerequisites() {
  DEBIAN_FRONTEND=noninteractive _apt update -qq
  DEBIAN_FRONTEND=noninteractive _apt install -y -qq \
    ca-certificates \
    apt-transport-https \
    gnupg \
    wget
}

# _ensure_backports_ppa
# Adds the dotnet/backports PPA when SDK packages are not in the default feed.
_ensure_backports_ppa() {
  if compgen -G "/etc/apt/sources.list.d/*dotnet*backports*" >/dev/null 2>&1; then
    return 0
  fi

  if ! command -v add-apt-repository >/dev/null 2>&1; then
    DEBIAN_FRONTEND=noninteractive _apt install -y -qq software-properties-common
  fi

  DEBIAN_FRONTEND=noninteractive _apt_add_repository -y "$DOTNET_BACKPORTS_PPA"
  DEBIAN_FRONTEND=noninteractive _apt update -qq
}

# _validate_dotnet_version <major_version>
# Validates the requested major version is supported (8 through latest stable).
_validate_dotnet_version() {
  local version="${1:-}"

  if [[ -z "$version" ]]; then
    echo "validate_dotnet_sdk: version cannot be empty" >&2
    return 1
  fi

  if ! [[ "$version" =~ ^[0-9]+$ ]]; then
    echo "validate_dotnet_sdk: version must be a major number (e.g. 8, 9, 10): $version" >&2
    return 1
  fi

  if (( version < DOTNET_MIN_MAJOR )); then
    echo "validate_dotnet_sdk: minimum supported version is ${DOTNET_MIN_MAJOR}, got: $version" >&2
    return 1
  fi

  if (( version > DOTNET_MAX_MAJOR )); then
    echo "validate_dotnet_sdk: maximum supported stable version is ${DOTNET_MAX_MAJOR}, got: $version" >&2
    return 1
  fi

  return 0
}

# validate_dotnet_sdk <major_version>
# Validates the version parameter and checks whether that SDK major is installed.
validate_dotnet_sdk() {
  local version="${1:-}"

  if ! _validate_dotnet_version "$version"; then
    return 1
  fi

  local dotnet_bin
  if ! dotnet_bin="$(_dotnet_bin)"; then
    echo "validate_dotnet_sdk: dotnet SDK is not installed (version ${version} not found)" >&2
    return 1
  fi

  local installed
  if ! installed="$("$dotnet_bin" --list-sdks 2>/dev/null)"; then
    echo "validate_dotnet_sdk: failed to list installed SDKs" >&2
    return 1
  fi

  if echo "$installed" | grep -qE "^${version}\."; then
    echo "validate_dotnet_sdk: .NET SDK ${version}.x is installed"
    echo "$installed" | grep -E "^${version}\." || true
    return 0
  fi

  echo "validate_dotnet_sdk: .NET SDK ${version}.x is not installed" >&2
  echo "validate_dotnet_sdk: installed SDKs:" >&2
  echo "$installed" >&2
  return 1
}

# install_dotnet_sdk <major_version>
# Validates the version parameter and installs the SDK via apt on Ubuntu.
install_dotnet_sdk() {
  local version="${1:-}"
  local package

  if ! _validate_dotnet_version "$version"; then
    return 1
  fi

  if ! _require_ubuntu; then
    return 1
  fi

  if validate_dotnet_sdk "$version" 2>/dev/null; then
    echo "install_dotnet_sdk: .NET SDK ${version}.x is already installed"
    return 0
  fi

  package="$(_dotnet_sdk_package "$version")"

  echo "install_dotnet_sdk: installing ${package} via apt on Ubuntu..."
  _ensure_apt_prerequisites

  if ! _apt_package_available "$package"; then
    echo "install_dotnet_sdk: ${package} not in default Ubuntu feed, enabling ${DOTNET_BACKPORTS_PPA}..."
    _ensure_backports_ppa
  fi

  if ! _apt_package_available "$package"; then
    echo "install_dotnet_sdk: package ${package} is not available for this Ubuntu release" >&2
    return 1
  fi

  DEBIAN_FRONTEND=noninteractive _apt install -y -qq "$package"

  if ! validate_dotnet_sdk "$version"; then
    echo "install_dotnet_sdk: installation finished but validation failed" >&2
    return 1
  fi

  echo "install_dotnet_sdk: .NET SDK ${version}.x installed successfully via apt"
  return 0
}

if [[ "${BASH_SOURCE[0]}" == "${0}" ]] && [[ $# -gt 0 ]]; then
  case "${1:-}" in
    validate)
      shift
      validate_dotnet_sdk "${1:-}"
      ;;
    install)
      shift
      install_dotnet_sdk "${1:-}"
      ;;
    *)
      echo "Usage: $0 validate <major_version>" >&2
      echo "       $0 install <major_version>" >&2
      echo "Environment: Ubuntu (Docker ubuntu:latest image)" >&2
      echo "Supported major versions: ${DOTNET_MIN_MAJOR}–${DOTNET_MAX_MAJOR} (latest stable)" >&2
      exit 1
      ;;
  esac
fi
