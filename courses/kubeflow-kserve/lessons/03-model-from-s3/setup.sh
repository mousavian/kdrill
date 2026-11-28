source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
lesson_prep "$MINIO_IMAGE" "$SI_IMAGE"
minio_up
tiny_runtime_yaml tiny | kubectl apply -f - >/dev/null
apply_lesson manifests/isvc.yaml
info "MinIO is up (Service minio:9000, root credentials in Secret minio-root); the bucket 'models' holds iris/v1 and iris/v2"
info "iris was created without credentials: its pod fails in the storage initializer"
