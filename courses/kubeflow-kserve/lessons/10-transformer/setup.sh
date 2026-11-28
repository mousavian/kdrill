source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
lesson_prep
models_up
apply_lesson manifests/runtime.yaml manifests/isvc.yaml
wait_isvc iris 60 || info "(iris is not Ready yet)"
info "iris serves the model alone (centimetres in, class numbers out); manifests/isvc-transformer.yaml is the draft with a transformer"
