source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
lesson_prep
models_up
apply_lesson manifests/runtime.yaml manifests/isvc.yaml
info "iris loads a 300 MB model in 15 s from the runtime tiny (limits 192 Mi, no readiness probe)"
