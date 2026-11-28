# Exit 0 when the image is in the cluster; kdrill re-imports it otherwise.
v="$(sed -n "s/^TINY_MODEL_VERSION=//p" "$KDRILL_HOME/base/images/tiny-model/build.sh")"
docker exec "k3d-${KDRILL_CLUSTER:-kdrill}-server-0" crictl inspecti "kdrill.local/tiny-model:$v" >/dev/null 2>&1
