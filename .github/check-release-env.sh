#!/bin/bash
set -eu

missing=()
for key in DISTRIBUTION_P12_BASE64 DISTRIBUTION_P12_PASSWORD APP_PROFILE_BASE64 \
           WIDGET_PROFILE_BASE64 ASC_KEY_P8_BASE64 ASC_KEY_ID ASC_ISSUER_ID; do
  if [[ -z "${!key:-}" ]]; then
    missing+=("$key")
  fi
done

if (( ${#missing[@]} )); then
  echo "::error::Missing release environment settings: ${missing[*]}"
  exit 1
fi
