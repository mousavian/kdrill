The container needs `--builtin` (the draft ran the server with no model at all, so it exited and the pod crash-looped):

    kubectl apply -f solution/isvc.yaml
    kubectl wait isvc/iris --for=condition=Ready --timeout=60s

KServe creates `deployment/iris-predictor`, `service/iris-predictor` and `hpa/iris-predictor`, all owned by the
InferenceService. Call it from the lab's client pod:

    kubectl exec client -- curl -s -d '{"instances":[[6.8,2.8,4.8,1.4]]}' http://iris-predictor/v1/models/iris:predict
