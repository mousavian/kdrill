#!/bin/sh
# Creates the Job final-train from the Experiment's own result (run it when all six Trials are done).
set -e
LR=$(kubectl get experiment tune -o jsonpath='{.status.currentOptimalTrial.parameterAssignments[?(@.name=="lr")].value}')
LAYERS=$(kubectl get experiment tune -o jsonpath='{.status.currentOptimalTrial.parameterAssignments[?(@.name=="n_layer")].value}')
kubectl apply -f - <<YAML
apiVersion: batch/v1
kind: Job
metadata:
  name: final-train
spec:
  backoffLimit: 0
  template:
    spec:
      restartPolicy: Never
      containers:
      - name: train
        image: kdrill.local/ml-tiny:0.1.0
        command: [train]
        args: [--steps, "400", --seed, "3", --lr, "$LR", --n-layer, "$LAYERS", --log-every, "100"]
        env:
        - {name: OMP_NUM_THREADS, value: "1"}
        resources:
          requests: {cpu: 250m, memory: 450Mi}
          limits: {memory: 768Mi}
YAML
