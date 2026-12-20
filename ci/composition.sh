#!/bin/sh
# Prints the composition of an image: the image settings consumers rely on,
# Debian packages (dpkg-query -W), Python packages (pip freeze), global npm
# packages, the runtime versions, the git system config, the launchers in
# /usr/local/bin, and the sha256 of every file this repository puts in through
# rootfs/. Two images with the same output carry the same content.
# Usage: sh ci/composition.sh IMAGE   (the image must be present locally)
# Exit status: 0 printed, 1 the image could not be inspected or run, 2 usage.
set -eu

if [ "$#" -ne 1 ]; then
  echo "usage: $0 IMAGE" >&2
  exit 2
fi
image=$1
root=$(cd -P -- "$(dirname -- "$0")/.." && pwd -P)
paths=$(cd "$root/rootfs" && find . -type f | sed 's|^\.||' | LC_ALL=C sort)

config=$(docker image inspect --format '{{json .Config}}' "$image")
echo '## config'
printf '%s\n' "$config" | jq -S '{
  User, WorkingDir, Env, Entrypoint, Cmd, ExposedPorts, Volumes,
  Labels: ((.Labels // {}) | with_entries(select(.key | startswith("org.opencontainers.image.") | not)))
}'

# shellcheck disable=SC2086 # one argument per rootfs path
docker run --rm --network none --read-only --tmpfs /tmp --cap-drop ALL \
  --security-opt no-new-privileges --env HOME_DIR=/opt/home --env HOME=/tmp "$image" sh -euc '
    echo "## dpkg"
    dpkg-query -W >/tmp/dpkg
    LC_ALL=C sort /tmp/dpkg
    echo "## pip"
    pip freeze --all >/tmp/pip
    LC_ALL=C sort /tmp/pip
    echo "## npm"
    npm ls -g --depth=0 --parseable --long >/tmp/npm
    LC_ALL=C sort /tmp/npm
    echo "## runtimes"
    python --version
    node --version
    java -version 2>&1
    echo "## system"
    sha256sum /etc/gitconfig
    find /usr/local/bin -mindepth 1 -maxdepth 1 -printf "%y %f -> %l\n" >/tmp/bin
    LC_ALL=C sort /tmp/bin
    stat -c "%a %n" "$HOME_DIR"
    echo "## files"
    for f in "$@"; do
      if [ -f "$f" ]; then sha256sum "$f"; else echo "absent  $f"; fi
    done
  ' sh $paths
