# Runs on `kdrill course start kubeflow-kserve`, after the components.
source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
guard_fake_nodes
# Pull the lab's images into the node once (about 280 MB: storage initializer 96 MB, MinIO 64 MB, simulator 45 MB,
# KServe agent and router, curl) so that lessons never wait on a registry.
ensure_images "$CURL_IMAGE" "$SI_IMAGE" "$MINIO_IMAGE" "$SIM_IMAGE" \
  docker.io/kserve/agent:v0.21.0@sha256:eb4d4cc887a414500b22f2c79d4f939f3fd5e273ce5e33cc2bbdeebe800b6236 \
  docker.io/kserve/router:v0.21.0@sha256:ccd726163e61932f592551132cf347be04aa28ecace2b5ed4681780cb5a867ec
