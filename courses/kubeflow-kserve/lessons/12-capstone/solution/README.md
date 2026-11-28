The five faults, in the order they show up:

1. **Runtime**: the container is called `server`; KServe needs `kserve-container` (status: `InvalidPredictorSpec`).
2. **Storage**: the Secret's `serving.kserve.io/s3-endpoint` is `minio:9100`; MinIO's S3 API listens on 9000
   (the pod stays in `Init:Error`; the initializer log says it could not connect). The annotations reach the init container when the
   pod is created, so the existing pod must be replaced after the Secret is fixed.
3. **Transformer**: its container runs the image's default entry point, the model server, which exits (no model):
   it needs `command: [python, -u, /app/transformer.py]`.
4. **Readiness**: with the default TCP probe the new pod receives traffic while the 10 s model load is still running:
   an HTTP probe on `/v2/health/ready`.
5. **Scaling**: `minReplicas: 1`, `maxReplicas: 2`, `scaleMetric: cpu`, `scaleTarget: 60` on the predictor.

    kubectl apply -f solution/platform.yaml -f solution/storage.yaml -f solution/service.yaml
    kubectl rollout restart deploy/flowers-predictor     # the endpoint annotation was copied into the pod when it was created
    kubectl wait isvc/flowers --for=condition=Ready --timeout=120s
