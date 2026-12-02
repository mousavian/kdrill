source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
lesson_prep
katib_cleanup
# A fresh namespace has no Katib label: that is the point of this lesson.
kubectl label namespace "$KDRILL_NS" "$INJECT_LABEL"- >/dev/null 2>&1 || true
info "manifests/experiment.yaml is the Experiment to run; nothing is running yet"
