The runtime needs `autoSelect: true` on the format, a container called `kserve-container` and the arguments that
tell the server its name and where the model is. The model change is one line in the InferenceService:

    kubectl apply -f solution/runtime.yaml
    kubectl apply -f solution/isvc.yaml
    kubectl wait isvc/iris --for=condition=Ready --timeout=60s

The same runtime now serves any `tinyml` model; v2 of the model was published next to v1 on the volume and the
service moved to it without touching the runtime.
