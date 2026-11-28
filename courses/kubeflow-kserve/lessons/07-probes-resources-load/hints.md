Two separate problems. For the first, look at how the pod ends:

    kubectl get pods
    kubectl describe pod -l serving.kserve.io/inferenceservice=iris | grep -i -B2 -A6 "last state"

The container's last state says why it was killed. The model needs about 300 MB; the limit is 192 Mi.
For the second one, compare `curl -si http://iris-predictor/v1/models/iris` while a pod is loading (503) with the
readiness probe KServe adds when you set none: `kubectl get deploy iris-predictor -o yaml | grep -B2 -A8 readinessProbe`.
---
Edit the runtime (or the InferenceService: `spec.predictor.model.resources` / `readinessProbe` override the
runtime's). Memory: `requests.memory: 384Mi`, `limits.memory: 512Mi`. Probe on the container:

    readinessProbe:
      httpGet: {path: /v1/models/iris, port: 8080}
      periodSeconds: 2
      failureThreshold: 3

The path contains the model name; with `{{.Name}}` not available in probes, put the probe on the service
(`spec.predictor.model.readinessProbe`) or use `/v2/health/ready`.
---
See solution/:

    kubectl apply -f solution/isvc.yaml     # resources and probe on the InferenceService
