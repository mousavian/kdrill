source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
katib_cleanup
kubectl delete clustertrainingruntime.trainer.kubeflow.org --all --ignore-not-found --timeout=30s >/dev/null 2>&1 || true
