source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
lesson_prep
models_up
apply_lesson manifests/isvc.yaml
info "iris (model iris/v1 on the PVC 'models') is waiting for a runtime; manifests/runtime.yaml is the draft"
