#!/usr/bin/env bash
# Build kdrill.local/tiny-model for the host architecture and import it into the k3d cluster.
# Idempotent: the build is skipped when the tag already exists in Docker; the import always runs
# (a nuked cluster loses imported images). Bump TINY_MODEL_VERSION when the contents change.
#
#   KDRILL_CLUSTER        cluster to import into (default kdrill)
#   TINY_MODEL_NO_IMPORT  set to 1 to only build
set -euo pipefail
TINY_MODEL_VERSION=0.1.0
IMAGE="kdrill.local/tiny-model:${TINY_MODEL_VERSION}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! docker image inspect "$IMAGE" >/dev/null 2>&1; then
  echo "  building $IMAGE (first time only: about 60 MB)..."
  DOCKER_BUILDKIT=1 docker build -t "$IMAGE" "$here" >/tmp/tiny-model-build.$$.log 2>&1 \
    || { tail -n 30 /tmp/tiny-model-build.$$.log >&2; rm -f /tmp/tiny-model-build.$$.log; echo "error: building $IMAGE failed" >&2; exit 1; }
  rm -f /tmp/tiny-model-build.$$.log
fi
if [[ "${TINY_MODEL_NO_IMPORT:-}" != 1 ]]; then
  echo "  importing $IMAGE into cluster ${KDRILL_CLUSTER:-kdrill}..."
  k3d image import -c "${KDRILL_CLUSTER:-kdrill}" "$IMAGE" >/dev/null 2>&1 \
    || { echo "error: could not import $IMAGE into the cluster" >&2; exit 1; }
fi
echo "$IMAGE"
