The model holds 300 MB, so give the container a request that covers it and a limit with some head-room (384 Mi / 512 Mi),
and replace the default TCP probe by an HTTP probe on the model-ready endpoint, so the pod joins the Service only when
the model is loaded:

    kubectl apply -f solution/isvc.yaml
    kubectl rollout status deploy/iris-predictor

Resources and probes can sit in the runtime (for every service that uses it) or on the InferenceService (for this one;
it overrides the runtime). A `startupProbe` is the right tool when loading takes minutes, because it holds back the
liveness probe, which KServe does not set by default.
