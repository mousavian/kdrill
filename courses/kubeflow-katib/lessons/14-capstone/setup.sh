source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
lesson_prep
katib_cleanup
kueue_cleanup
label_ns
apply_labelled manifests/queues.yaml
baseline_set quota "$(jp clusterqueue.kueue.x-k8s.io/capstone-cq '{.spec.resourceGroups}')"
info "LocalQueue capstone exists (room for two Trials); manifests/experiment.yaml is the draft Experiment"
