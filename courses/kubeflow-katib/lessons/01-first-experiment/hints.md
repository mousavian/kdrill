Apply the manifest and read the answer word by word. Which component says no, and what does it ask for?

    kubectl apply -f manifests/experiment.yaml
---
The answer comes from Katib's admission webhook: the namespace must carry the label
`katib.kubeflow.org/metrics-collector-injection` with the value `enabled`. Katib adds a metrics-collector
sidecar to the pods of every Trial, and only does that in labelled namespaces.
---
    kubectl label namespace drill katib.kubeflow.org/metrics-collector-injection=enabled
    kubectl apply -f manifests/experiment.yaml
    kubectl get experiment,suggestion,trial,jobs,pods
