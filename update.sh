#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VERSIONS_NIX="$SCRIPT_DIR/versions.nix"
MANIFEST_URL="https://ship-lang.dev/releases.json"
DOWNLOADS_URL="https://ship-lang.dev/downloads"
TARGET="linux-amd64"
MIRROR_REPO="rodeyseijkens/ship-lang-nix"

# Upstream makes no promise to keep old nightlies around. The CI workflow
# therefore mirrors each tarball as a GitHub release asset, and the package
# lists that mirror first and upstream second.
#
# Set TARBALL_OUT to keep the verified tarball (CI uploads it to the release).

current_field() {
    sed -n "s/.*$1 = \"\(.*\)\";/\1/p" "$VERSIONS_NIX" | head -n1
}

manifest=$(curl -fsSL --retry 3 --retry-delay 2 "$MANIFEST_URL")
build=$(jq -er '.build' <<<"$manifest")

# jq -e exits without a message when nothing matches, so report a manifest
# change (renamed target, missing field) explicitly.
if ! artifact=$(jq -er --arg target "$TARGET" \
    'first(.artifacts[] | select(.target == $target)) | "\(.file // error("no file")) \(.sha256 // error("no sha256"))"' \
    <<<"$manifest"); then
    echo "error: no usable $TARGET artifact in $MANIFEST_URL:" >&2
    echo "$manifest" >&2
    exit 1
fi
read -r file sha256 <<<"$artifact"
upstream_url="$DOWNLOADS_URL/$file"

current_build=$(current_field build)
echo "Current build: $current_build"
echo "Latest build:  $build"

if [ "$build" = "$current_build" ] && [ -z "${FORCE:-}" ]; then
    echo "Already up to date!"
    exit 0
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
tarball="$tmp/ship-nightly-$build.tar.gz"

echo "Downloading $upstream_url..."
curl -fsSL --retry 3 --retry-delay 2 -o "$tarball" "$upstream_url"

# releases.json and the tarball are separate requests; make sure the bytes we
# pin belong to the build the manifest announced.
actual=$(sha256sum "$tarball" | cut -d' ' -f1)
if [ "$actual" != "$sha256" ]; then
    echo "error: downloaded tarball sha256 $actual does not match releases.json ($sha256)" >&2
    echo "hint: upstream may be mid-publish, retry in a few minutes" >&2
    exit 1
fi

hash=$(nix hash convert --hash-algo sha256 --to sri "$sha256")
version="0-unstable-$(date -u +%Y-%m-%d)"
mirror_url="https://github.com/$MIRROR_REPO/releases/download/nightly-$build/ship-nightly-$build.tar.gz"

echo "New version: $version"
echo "New hash:    $hash"

cat > "$VERSIONS_NIX" <<EOF
{
  nightly = {
    version = "$version";
    build = "$build";
    sha256 = "$sha256";
    hash = "$hash";
    urls = [
      "$mirror_url"
      "$upstream_url"
    ];
  };
}
EOF

if [ -n "${TARBALL_OUT:-}" ]; then
    cp "$tarball" "$TARBALL_OUT"
    echo "Saved tarball to $TARBALL_OUT"
fi

echo "Updated ship to build $build"
