source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
lesson_prep "$SIM_IMAGE"
apply_lesson manifests/runtime.yaml manifests/isvc.yaml
info "chat uses the draft runtime sim-llm (a simulator, not a real model) and is not Ready"
