source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
lesson_prep
katib_cleanup
kubectl delete clustertrainingruntime.trainer.kubeflow.org --all --ignore-not-found --timeout=30s >/dev/null 2>&1 || true
label_ns
apply_labelled manifests/runtime.yaml
baseline_set runtime "$(jp clustertrainingruntime.trainer.kubeflow.org/tiny-gpt '{.spec}')"
info "ClusterTrainingRuntime tiny-gpt is the platform's; manifests/experiment.yaml is the Experiment to run"
