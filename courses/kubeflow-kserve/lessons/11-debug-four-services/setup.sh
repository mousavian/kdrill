source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
lesson_prep "$MINIO_IMAGE" "$SI_IMAGE"
models_up
minio_up
apply_lesson manifests/runtime.yaml manifests/storage.yaml manifests/services.yaml
info "ranker, scorer and tagger are applied and broken; manifests/viewer.yaml is the fourth (not applied)"
