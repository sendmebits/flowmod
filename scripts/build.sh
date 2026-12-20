#!/bin/bash
# FLOWMOD_SIGN_IDENTITY accepts a Developer ID Application name or SHA-1 hash.
# For notarization, see scripts/create-dmg.sh for Keychain profile setup.
set -euo pipefail

usage() {
    echo "Usage: scripts/build.sh [--debug | --distribute | --help]"
    echo "Defaults to Release. Only --distribute packages and submits files to Apple for notarization."
}

fail() {
    echo "Error: $*" >&2
    exit 1
}

configuration=Release
distribute=false
if (( $# > 1 )); then
    usage >&2
    exit 2
fi
case "${1-}" in
    '') ;;
    --debug) configuration=Debug ;;
    --distribute) distribute=true ;;
    --help|-h) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
esac

if $distribute && [[ -z "${FLOWMOD_NOTARY_PROFILE:-}" ]]; then
    fail "Set FLOWMOD_NOTARY_PROFILE to a notarytool Keychain profile. See scripts/create-dmg.sh."
fi

cd "$(dirname "$0")/.."
out="$PWD/build"
app="$out/$configuration/flowmod.app"
team=8383UU5VZ7
args=(-project flowmod.xcodeproj -scheme flowmod -configuration "$configuration"
      -destination 'platform=macOS,arch=arm64' -derivedDataPath "$out/DerivedData"
      ARCHS=arm64 "CONFIGURATION_BUILD_DIR=$out/$configuration")

if [[ $configuration == Debug ]]; then
    authority="Apple Development"
    args+=("CODE_SIGN_IDENTITY=$authority")
else
    authority="Developer ID Application"
    # Certificates renewed on the same team can have identical names.
    identities=$(security find-identity -v -p codesigning)
    matches=()
    while read -r index hash name; do
        name=${name#\"}
        name=${name%\"}
        [[ $name == "$authority: "*" ($team)" ]] || continue
        if [[ -z ${FLOWMOD_SIGN_IDENTITY:-} || $FLOWMOD_SIGN_IDENTITY == "$name" || $FLOWMOD_SIGN_IDENTITY == "$hash" ]]; then
            matches+=("$hash")
        fi
    done <<< "$identities"
    case ${#matches[@]} in
        0) fail "No matching $authority identity for team $team. Check Keychain and FLOWMOD_SIGN_IDENTITY." ;;
        1) export FLOWMOD_SIGN_IDENTITY="${matches[0]}" ;;
        *) printf 'Matching certificates:\n' >&2
           printf '  %s\n' "${matches[@]}" >&2
           fail "Set FLOWMOD_SIGN_IDENTITY to one of the hashes above." ;;
    esac
    args+=(CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=$FLOWMOD_SIGN_IDENTITY"
           'OTHER_CODE_SIGN_FLAGS=$(inherited) --timestamp')
fi

xcodebuild "${args[@]}" -quiet build
codesign --verify --deep --strict "$app"
report=$(codesign -dv --verbose=4 "$app" 2>&1)
[[ $report == *"Authority=$authority:"* && $report == *"TeamIdentifier=$team"* ]] ||
    fail "Expected $authority for team $team. Got $report"
echo "Verified $authority signature: $app"

if $distribute; then
    scripts/create-dmg.sh "$app" "$out"
fi
