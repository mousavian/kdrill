Look at what KServe created from the plain InferenceService, and at what the autoscaler thinks:

    kubectl get hpa iris-predictor
    kubectl get hpa iris-predictor -o yaml | head -40
    kubectl explain inferenceservice.spec.predictor | grep -i -E "replicas|scale"

An InferenceService with no scaling fields gets an HPA with min = max = 1.
---
On `spec.predictor` (next to `model`): `minReplicas: 1`, `maxReplicas: 3`, `scaleMetric: cpu`, `scaleTarget: 50`.
Start the load with `kubectl scale deploy loadgen --replicas=1` and watch `kubectl get hpa iris-predictor -w` and
`kubectl top pod`. Remember to scale the load generator back to 0.
---
See solution/isvc.yaml:

    kubectl apply -f solution/isvc.yaml
