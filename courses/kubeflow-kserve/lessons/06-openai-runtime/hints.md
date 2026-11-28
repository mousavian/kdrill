The pod runs but is not Ready. Which port does the readiness probe check, and which port does the simulator listen on?

    kubectl describe pod -l serving.kserve.io/inferenceservice=chat | grep -i -B1 -A3 readiness
    kubectl logs deploy/chat-predictor -c kserve-container | head

KServe sends traffic and probes to container port **8080** unless the runtime declares another with `ports`.
---
Either declare the port in the runtime (`ports: [{containerPort: 8000, protocol: TCP}]`) or start the server on 8080
(`--port=8080`). Then look at which model names the server reports (`curl http://chat-predictor/v1/models`): the draft
hard-codes `--model=sim-model`. Use `--model={{.Name}}`.
---
See solution/runtime.yaml:

    kubectl apply -f solution/runtime.yaml
