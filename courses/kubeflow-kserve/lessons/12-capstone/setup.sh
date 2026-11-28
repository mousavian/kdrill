source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
lesson_prep "$MINIO_IMAGE" "$SI_IMAGE"
minio_up
apply_lesson manifests/platform.yaml manifests/storage.yaml manifests/service.yaml
info "flowers is applied from manifests/ and is not Ready; MinIO holds the models (Service minio:9000)"
