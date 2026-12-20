#!/bin/sh
# Usage: tests/selftest.sh IMAGE
# Runs the image's own self-test under the flag set a server uses before it
# moves its live tag, then checks the label the consumers find the image by.
# These flags must change together with the consumer-side check.
set -eu

if [ "$#" -ne 1 ]; then
  echo "usage: $0 IMAGE" >&2
  exit 2
fi
image=$1

docker run --rm --network none --read-only --tmpfs /tmp \
  --cap-drop ALL --security-opt no-new-privileges \
  --memory 768m --pids-limit 256 --user 65534:65534 \
  "$image" sandbox-selftest

role=$(docker image inspect --format '{{index .Config.Labels "org.quokkify.hermes-sandbox.role"}}' "$image")
if [ "$role" != base ]; then
  echo "selftest: label org.quokkify.hermes-sandbox.role is '$role', expected 'base'" >&2
  exit 1
fi
echo "selftest: $image is fit"
