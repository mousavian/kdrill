source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
lesson_prep
apply_lesson manifests/deployment.yaml
kubectl rollout status deploy/iris-today --timeout=90s >/dev/null
info "iris-today serves the model today; manifests/isvc.yaml is the draft InferenceService"
