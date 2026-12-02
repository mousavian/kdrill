# Runs on `kdrill course start kubeflow-katib`, after the components.
source "$KDRILL_HOME/courses/kubeflow-katib/lib.sh"
guard_fake_nodes
ensure_katib_images
