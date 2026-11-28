Apply the draft runtime and watch the InferenceService move on:

    kubectl apply -f manifests/runtime.yaml
    kubectl describe isvc iris | tail -15        # status and the "InternalError" events
    kubectl get isvc iris -o jsonpath='{.status.modelStatus}'

There are three mistakes, and KServe reports them one after another: nothing selects a runtime that is not
`autoSelect`, a runtime without a container called `kserve-container` is invalid, and the container needs arguments.
---
Under `supportedModelFormats` add `autoSelect: true`; rename the container to `kserve-container`; add
`args: ["--model_name={{.Name}}", "--model_dir=/mnt/models", "--http_port=8080"]`
(`{{.Name}}` is replaced by the InferenceService name). When iris is Ready on v1, change `storageUri` in
`manifests/isvc.yaml` to `pvc://models/iris/v2` and apply it again.
---
See solution/:

    kubectl apply -f solution/runtime.yaml
    kubectl apply -f solution/isvc.yaml
