source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
lesson_prep
katib_cleanup
label_ns
info "manifests/experiment.yaml is the Bayesian search to run; it will not start yet"
