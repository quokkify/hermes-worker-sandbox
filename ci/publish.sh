#!/bin/sh
# Publishes the image already pushed by digest under the moving tag :stable and
# the immutable tag :YYYYMMDD-rN, or leaves both tags untouched when nothing
# changed. --prefer-index=false makes both tags point at the pushed manifest
# itself instead of a new index around it, so the tag digest is the tested one.
# Usage: sh ci/publish.sh IMAGE VERSION
# Environment (from the build-test job and the workflow):
#   MANIFEST  manifest digest pushed by push-archive.sh
#   CHANGED   true|false|unknown from composition-diff.sh
#   FORCE     true publishes regardless of the composition
# Needs `docker login` to the registry. Exit status: 0 published or nothing to
# publish, 1 failure (nothing tagged), 2 usage.
set -eu

if [ "$#" -ne 2 ]; then
  echo "usage: $0 IMAGE VERSION" >&2
  exit 2
fi
image=$1
version=$2
arch=amd64
case $version in
  [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]-r[0-9]*) ;;
  *)
    echo "publish: unexpected version: $version" >&2
    exit 1
    ;;
esac

summary() {
  echo "$1"
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then echo "$1" >>"$GITHUB_STEP_SUMMARY"; fi
}

# not_found REFERENCE ERROR: whether ERROR is the registry's definite answer
# that REFERENCE does not exist, and not a network or permission problem.
not_found() {
  case $2 in
    *"$1: not found"* | *"manifest unknown"* | *"MANIFEST_UNKNOWN"*) return 0 ;;
  esac
  return 1
}

manifest=${MANIFEST:-}
case $manifest in
  sha256:[0-9a-f]*) ;;
  *)
    echo "publish: invalid or missing manifest digest: $manifest" >&2
    exit 1
    ;;
esac
source=$image@$manifest

config=$(docker buildx imagetools inspect --format '{{json .Image}}' "$source")
label=$(printf '%s\n' "$config" | jq -r '.config.Labels["org.opencontainers.image.version"] // ""')
platform=$(printf '%s\n' "$config" | jq -r '.architecture')
if [ "$label" != "$version" ] || [ "$platform" != "$arch" ]; then
  echo "publish: $source is $platform with version label '$label', expected $arch and $version" >&2
  exit 1
fi

if err=$(docker buildx imagetools inspect --raw "$image:stable" 2>&1 >/dev/null); then
  exists=true
elif not_found "$image:stable" "$err"; then
  exists=false
elif [ "${FORCE:-false}" = true ]; then
  echo "publish: warning: cannot tell whether $image:stable exists, publishing because of force: $err" >&2
  exists=unknown
else
  echo "publish: cannot tell whether $image:stable exists: $err" >&2
  exit 1
fi

if [ "${FORCE:-false}" = true ]; then
  reason=forced
elif [ "$exists" = false ]; then
  reason=":stable does not exist yet"
else
  case ${CHANGED:-} in
    true) reason="composition changed" ;;
    false)
      summary "Composition unchanged: :stable and the dated tags are left untouched."
      exit 0
      ;;
    *)
      echo "publish: $image:stable exists, but build-test could not read it anonymously to compare; the package must be public" >&2
      exit 1
      ;;
  esac
fi

# The dated tag is immutable. A re-run of this job finds it pointing at the same
# image and only moves :stable to it; anything else is refused, also with force:
# creating a tag that may exist could move it. --raw reads the tag alone, so "not
# found" cannot mean something the tag refers to.
if err=$(docker buildx imagetools inspect --raw "$image:$version" 2>&1 >/dev/null); then
  dated=$(docker buildx imagetools inspect --format '{{json .Manifest}}' "$image:$version")
  existing=$(printf '%s\n' "$dated" | jq -r '.digest')
  if [ "$existing" != "$manifest" ]; then
    echo "publish: $image:$version already exists with another image; refusing to move it" >&2
    exit 1
  fi
  docker buildx imagetools create --prefer-index=false -t "$image:stable" "$image:$version"
  summary "Re-run: $image:$version already existed; :stable now points to it ($reason)."
  exit 0
elif ! not_found "$image:$version" "$err"; then
  echo "publish: cannot tell whether $image:$version exists: $err" >&2
  exit 1
fi

docker buildx imagetools create --prefer-index=false -t "$image:stable" -t "$image:$version" "$source"
docker buildx imagetools inspect "$image:$version"
summary "Published $image:$version and moved :stable to it ($reason)."
