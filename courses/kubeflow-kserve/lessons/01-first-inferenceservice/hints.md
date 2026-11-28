Apply the draft and look at what KServe made from it:

    kubectl apply -f manifests/isvc.yaml
    kubectl get isvc,deploy,svc,hpa,pods
    kubectl describe isvc iris | tail -20

The InferenceService stays not Ready because the pod does. What does the container say? `kubectl logs deploy/iris-predictor`
---
The tiny model server of the image looks for `model.json` under `/mnt/models` (where KServe will put a model that
comes from storage) and exits when there is none. `iris-today` passes `--builtin` (and a model name) in `args`; the
draft does not. Put `args` on the container in `spec.predictor.containers`. KServe adds the model name
(`INFERENCE_SERVICE_NAME`) itself.
---
See solution/isvc.yaml:

    kubectl apply -f solution/isvc.yaml
    kubectl wait isvc/iris --for=condition=Ready --timeout=60s
