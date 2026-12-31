#!/bin/sh
# Prints the composition of an image: the image settings consumers rely on, the
# Dockerfile instructions that built it, Debian packages (dpkg-query -W), Python
# packages (pip freeze), global npm packages, the runtime versions, the git
# system config, and the mode, owner and sha256 of everything in /usr/local/bin,
# where rootfs/ puts its files next to the launchers. Two images with the same
# output carry the same content.
# Usage: sh ci/composition.sh IMAGE   (the image must be present locally)
# Exit status: 0 printed, 1 the image could not be inspected or run, 2 usage.
set -eu

if [ "$#" -ne 1 ]; then
  echo "usage: $0 IMAGE" >&2
  exit 2
fi
image=$1

config=$(docker image inspect --format '{{json .Config}}' "$image")
echo '## config'
printf '%s\n' "$config" | jq -S '{
  User, WorkingDir, Env, Entrypoint, Cmd, ExposedPorts, Volumes,
  Labels: ((.Labels // {}) | with_entries(select(.key | startswith("org.opencontainers.image.") | not)))
}'

# A RUN instruction can change any path, so the instructions count as content.
echo '## instructions'
docker history --no-trunc --format '{{.CreatedBy}}' "$image"

# Everything is listed from the image, not from the checkout: a file that a
# commit removed must be missing from one of the two compositions.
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
    stat -c "%a %n" "$HOME_DIR"
    echo "## files"
    find /usr/local/bin -printf "%M %U:%G %p %l\n" >/tmp/tree
    LC_ALL=C sort -k 3 /tmp/tree
    find /usr/local/bin -type f -exec sha256sum {} + >/tmp/files
    LC_ALL=C sort -k 2 /tmp/files
  '
