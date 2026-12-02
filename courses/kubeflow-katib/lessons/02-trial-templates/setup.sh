source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
lesson_prep
katib_cleanup
label_ns
apply_lesson manifests/trial-template.yaml
baseline_set template "$(jp configmap/tiny-trial '{.data}')"
info "ConfigMap tiny-trial is the platform's trial template; manifests/experiment.yaml is the Experiment to fix"
