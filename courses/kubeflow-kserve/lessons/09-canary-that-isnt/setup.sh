source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
lesson_prep "docker.io/kserve/router:v0.21.0@sha256:ccd726163e61932f592551132cf347be04aa28ecace2b5ed4681780cb5a867ec"
models_up
apply_lesson manifests/runtime.yaml manifests/iris.yaml
wait_isvc iris 60 || info "(iris is not Ready yet)"
info "iris serves model v1; manifests/canary-attempt.yaml is the team's 10 percent canary of model v2 (not applied)"
