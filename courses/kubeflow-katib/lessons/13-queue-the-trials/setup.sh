source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
lesson_prep
katib_cleanup
kueue_cleanup
label_ns
# Cluster-scoped Kueue objects carry the lesson label so that cleanup removes them.
apply_labelled manifests/queues.yaml
baseline_set quota "$(jp clusterqueue.kueue.x-k8s.io/tuning-cq '{.spec.resourceGroups}')"
info "LocalQueue tuning (ClusterQueue tuning-cq: 700m CPU, room for two Trials) exists; manifests/experiment.yaml is the Experiment"
