Follow the chain, one fault at a time; each fix reveals the next:

    kubectl get isvc,pods
    kubectl describe isvc flowers          # conditions, events
    kubectl get isvc flowers -o jsonpath='{.status.modelStatus}{"\n"}'
    kubectl logs deploy/flowers-predictor -c storage-initializer
    kubectl logs deploy/flowers-transformer

The five places: the runtime (container name), the Secret (endpoint), the transformer (what it starts), the runtime or
service (readiness probe), the predictor (scaling fields).
---
1. ClusterServingRuntime `tiny-prod`: the container is called `server`; KServe wants `kserve-container`.
2. Secret `s3-credentials`: the endpoint annotation names port 9100; MinIO's S3 API is on 9000. The annotations are copied into
   the pod when it is created: after fixing the Secret, restart the predictor (`kubectl rollout restart deploy/flowers-predictor`).
3. The transformer container needs `command: [python, -u, /app/transformer.py]`.
4. Add `readinessProbe: {httpGet: {path: /v2/health/ready, port: 8080}, periodSeconds: 2}` to the runtime's container.
5. On `spec.predictor`: `maxReplicas: 2`, `scaleMetric: cpu`, `scaleTarget: 60` (and `minReplicas: 1`).
---
See solution/:

    kubectl apply -f solution/platform.yaml -f solution/storage.yaml -f solution/service.yaml
