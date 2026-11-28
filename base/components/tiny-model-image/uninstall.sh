# Remove the image from the cluster's node. It stays in the host's Docker so the next start does not rebuild it;
# remove it with: docker rmi kdrill.local/tiny-model:<version>
v="$(grep -m1 '^TINY_MODEL_VERSION=' "$KDRILL_HOME/base/images/tiny-model/build.sh" | cut -d= -f2)"
docker exec "k3d-${KDRILL_CLUSTER:-kdrill}-server-0" crictl rmi "kdrill.local/tiny-model:$v" >/dev/null 2>&1 || true
info "tiny-model image removed from the cluster (kept in Docker)"
