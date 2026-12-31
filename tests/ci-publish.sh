#!/bin/sh
# Tests ci/publish.sh against a fake `docker` that answers registry questions
# from FAKE_* variables and records every `imagetools create` call.
# Usage: sh tests/ci-publish.sh
set -u

root=$(cd -P -- "$(dirname -- "$0")/.." && pwd -P)
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
mkdir "$work/bin"

cat >"$work/bin/docker" <<'FAKE'
#!/bin/sh
# buildx imagetools <inspect|create> ...

# dated REFERENCE: fails like the registry unless the dated tag is readable.
dated() {
  case ${FAKE_DATED:-} in
    "") echo "ERROR: $1: not found" >&2; exit 1 ;;
    error) echo "ERROR: i/o timeout" >&2; exit 1 ;;
  esac
}

shift 2
verb=$1
shift
case $verb in
  create)
    echo "create $*" >>"$FAKE_LOG"
    ;;
  inspect)
    case $1 in
      --format)
        ref=$3
        case $2 in
          *Image*) printf '{"architecture":"%s","config":{"Labels":{"org.opencontainers.image.version":"%s"}}}\n' "$FAKE_ARCH" "$FAKE_LABEL" ;;
          *Manifest*)
            dated "$ref"
            printf '{"digest":"%s"}\n' "$FAKE_DATED" ;;
        esac
        ;;
      --raw)
        case $2 in
          *:stable) ;;
          *) dated "$2"; echo '{}'; exit 0 ;;
        esac
        case ${FAKE_STABLE:-exists} in
          exists) echo '{}' ;;
          missing) echo "ERROR: $2: not found" >&2; exit 1 ;;
          *) echo "ERROR: i/o timeout" >&2; exit 1 ;;
        esac
        ;;
      *) echo "inspected $1" ;;
    esac
    ;;
esac
FAKE
chmod +x "$work/bin/docker"

image=ghcr.io/example/worker
digest=sha256:1111111111111111111111111111111111111111111111111111111111111111
other=sha256:2222222222222222222222222222222222222222222222222222222222222222
version=20261220-r7
failures=0

# run NAME EXPECTED_STATUS EXPECTED_CREATES STDERR_OR_LOG_PATTERN VERSION [VAR=VALUE...]
# Every case starts from the same defaults; the trailing assignments override them.
run() {
  name=$1 want_status=$2 want_creates=$3 pattern=$4 case_version=$5
  shift 5
  : >"$work/log"
  env PATH="$work/bin:$PATH" FAKE_LOG="$work/log" FAKE_ARCH=amd64 FAKE_LABEL="$version" \
    FAKE_STABLE=exists FAKE_DATED= MANIFEST="$digest" CHANGED=true FORCE=false "$@" \
    sh "$root/ci/publish.sh" "$image" "$case_version" >"$work/out" 2>"$work/err"
  status=$?
  creates=$(grep -c '^create' "$work/log")
  if [ "$status" != "$want_status" ] || [ "$creates" != "$want_creates" ]; then
    echo "FAIL $name: status $status (want $want_status), creates $creates (want $want_creates)"
    sed 's/^/    /' "$work/err"
    failures=$((failures + 1))
    return
  fi
  if [ -n "$pattern" ] && ! grep -q -- "$pattern" "$work/err" "$work/log"; then
    echo "FAIL $name: '$pattern' not found"
    failures=$((failures + 1))
    return
  fi
  echo "ok   $name"
}

run "changed composition publishes both tags" 0 1 "create --prefer-index=false -t $image:stable -t $image:$version $image@$digest" "$version"
run "unchanged composition leaves the tags" 0 0 "" "$version" CHANGED=false
run "first publication" 0 1 "" "$version" CHANGED=false FAKE_STABLE=missing
run "first publication that build-test could not compare" 0 1 "" "$version" CHANGED=unknown FAKE_STABLE=missing
run "private package is refused" 1 0 "the package must be public" "$version" CHANGED=unknown
run "force publishes" 0 1 "" "$version" CHANGED=false FORCE=true
run "unreadable registry is refused" 1 0 "cannot tell whether" "$version" FAKE_STABLE=error
run "force publishes past an unreadable registry" 0 1 "" "$version" FAKE_STABLE=error FORCE=true
run "foreign version is refused" 1 0 "unexpected version" "office-$version"
run "version label mismatch is refused" 1 0 "expected amd64 and $version" "$version" FAKE_LABEL=20261219-r6
run "wrong architecture is refused" 1 0 "expected amd64 and $version" "$version" FAKE_ARCH=arm64
run "invalid digest is refused" 1 0 "invalid or missing manifest digest" "$version" MANIFEST=latest
run "re-run moves only the moving tag" 0 1 "create --prefer-index=false -t $image:stable $image:$version" "$version" FAKE_DATED="$digest"
run "unreadable dated tag is refused" 1 0 "cannot tell whether $image:$version exists" "$version" FAKE_DATED=error
run "force does not publish over an unreadable dated tag" 1 0 "cannot tell whether $image:$version exists" "$version" FAKE_DATED=error FORCE=true
run "dated tag with another image is refused" 1 0 "refusing to move it" "$version" FAKE_DATED="$other"
run "force does not move a dated tag with another image" 1 0 "refusing to move it" "$version" FAKE_DATED="$other" FORCE=true

if [ "$failures" -gt 0 ]; then
  echo "ci-publish: $failures failure(s)" >&2
  exit 1
fi
echo "ci-publish: all passed"
