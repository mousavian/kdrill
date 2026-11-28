source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
lesson_prep
models_up
apply_lesson manifests/runtime.yaml manifests/isvc.yaml
info "iris asks for protocol v2; manifests/runtime.yaml (applied) offers v1 only"
