Runtime selection: the controller lists the namespace's ServingRuntimes that support the format and have
`autoSelect: true` (highest `priority` first), then the ClusterServingRuntimes the same way, and takes the first. A
namespaced runtime therefore wins over a cluster one, whatever the priority. The debug runtime opts out of automatic
selection (`autoSelect: false`) and is reached only by name:

    kubectl apply -f solution/runtime-debug.yaml
    kubectl apply -f solution/iris-debug.yaml

`spec.predictor.model.runtime` works for runtimes that are not auto-selected as well; the runtime's `labels` end up on
the pods, which is how the lesson tells them apart (`kubectl get pods -L kdrill.dev/runtime`).
