#!/usr/bin/env bash
#
# Release helper called by semantic-release (see .releaserc).
#
# Usage:
#   scripts/release.sh prepare <version>   # set <Version> in Directory.Build.props and pack all packages
#   scripts/release.sh publish             # push all packages in dist/ to nuget.org
#
# `publish` expects a NuGet API key in NUGET_API_KEY. In the release workflow it
# is a short-lived key obtained via NuGet trusted publishing (NuGet/login).
#
set -euo pipefail

WORKSPACE_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PACKAGES_DIR="$WORKSPACE_ROOT/dist/packages"
NUGET_SOURCE="${NUGET_SOURCE:-https://api.nuget.org/v3/index.json}"

prepare() {
  local version="${1:?usage: release.sh prepare <version>}"

  echo "==> setting version $version in Directory.Build.props"
  sed -i.bak -E "s#<Version>[^<]*</Version>#<Version>${version}</Version>#" \
    "$WORKSPACE_ROOT/Directory.Build.props"
  rm "$WORKSPACE_ROOT/Directory.Build.props.bak"
  grep -q "<Version>${version}</Version>" "$WORKSPACE_ROOT/Directory.Build.props"

  echo "==> removing previously packed packages"
  if [[ -d "$PACKAGES_DIR" ]]; then
    find "$PACKAGES_DIR" -type f \( -name '*.nupkg' -o -name '*.snupkg' \) -delete
  fi

  echo "==> packing"
  (cd "$WORKSPACE_ROOT" && pnpm exec nx run-many -t pack --skip-nx-cache)

  local packages
  packages="$(find "$PACKAGES_DIR" -type f -name "*.${version}.nupkg")"
  if [[ -z "$packages" ]]; then
    echo "error: no packages with version $version found in $PACKAGES_DIR" >&2
    exit 1
  fi
  echo "==> packed:"
  echo "$packages"
}

publish() {
  : "${NUGET_API_KEY:?NUGET_API_KEY is not set}"

  local found=0
  while IFS= read -r -d '' package; do
    found=1
    echo "==> pushing $(basename "$package")"
    # The matching .snupkg next to the .nupkg is pushed automatically.
    dotnet nuget push "$package" \
      --api-key "$NUGET_API_KEY" \
      --source "$NUGET_SOURCE" \
      --skip-duplicate
  done < <(find "$PACKAGES_DIR" -type f -name '*.nupkg' -print0)

  if [[ "$found" -eq 0 ]]; then
    echo "error: no packages found in $PACKAGES_DIR" >&2
    exit 1
  fi
}

case "${1:-}" in
  prepare) shift; prepare "$@" ;;
  publish) shift; publish "$@" ;;
  *)
    echo "usage: $(basename "$0") prepare <version> | publish" >&2
    exit 1
    ;;
esac
