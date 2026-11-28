source "$KDRILL_HOME/courses/kubeflow-kserve/lib.sh"
lesson_prep
models_up
apply_lesson manifests/runtime.yaml manifests/isvc.yaml manifests/loadgen.yaml
kubectl get hpa iris-predictor >/dev/null 2>&1 || true
info "iris runs one replica; the load generator (deploy/loadgen) is off: kubectl scale deploy loadgen --replicas=1"
