#!/usr/bin/env bash
# Copies the signing key to every app as its secret RELEASE_KEY, then removes what it needed for that. For .github/workflows/copy-key.yml.
# Takes RELEASE_KEY (the key in Base64) and COPY_TOKEN (a fine-grained GitHub token that may write secrets) from the environment.
set -euo pipefail
OWNER=L0GIC0L
HOME_REPO=$OWNER/GlassPaper
# Not material-radar: it has a key of its own, which its users' phones know.
APPS=(Chances Classy_Calc AndSlice Anduino Emotional_Chess FEundation FileFold Foodie NPP-Tracker Pepperjack Photogram Roulade Viber)
die() { echo "::error::$*"; exit 1; }

[ -n "${RELEASE_KEY:-}" ] || die "The secret RELEASE_KEY is missing in $HOME_REPO. Nothing was copied."
[ -n "${COPY_TOKEN:-}" ] || die "The secret COPY_TOKEN is missing in $HOME_REPO. Nothing was copied."
COPY_TOKEN=${COPY_TOKEN//[[:space:]]/}
key=$(mktemp)
base64 -d <<<"$RELEASE_KEY" >"$key" 2>/dev/null || die "RELEASE_KEY is not a complete key text. Nothing was copied."
keytool -list -keystore "$key" -storepass android -alias release >/dev/null 2>&1 || die "RELEASE_KEY is not a complete key text. Nothing was copied."
echo "The key can be read. Its public fingerprint:"
keytool -list -v -keystore "$key" -storepass android -alias release 2>/dev/null | sed -n 's/.*SHA256: //p'

export GH_TOKEN=$COPY_TOKEN
failed=()
for app in "${APPS[@]}"; do
  if printf %s "$RELEASE_KEY" | gh secret set RELEASE_KEY --repo "$OWNER/$app"; then
    echo "$app: done"
  else
    failed+=("$app")
  fi
done
[ ${#failed[@]} = 0 ] || die "Not copied to: ${failed[*]}. Does the token cover these repositories, with Secrets set to read and write?"

# Everything has the key, so the copy here and the token are no longer needed.
gh secret delete RELEASE_KEY --repo "$HOME_REPO"
gh secret delete COPY_TOKEN --repo "$HOME_REPO"
unset GH_TOKEN
printf '{"credentials":["%s"]}' "$COPY_TOKEN" |
  curl -fsS -o /dev/null -X POST -H "Accept: application/vnd.github+json" --data-binary @- https://api.github.com/credentials/revoke ||
  echo "::warning::The token could not be revoked. It runs out by itself after a day."
echo "::notice::All ${#APPS[@]} apps have the key. The token and the copy of the key here are gone."
