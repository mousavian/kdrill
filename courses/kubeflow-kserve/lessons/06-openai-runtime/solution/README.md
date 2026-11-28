The runtime must tell KServe which port the server listens on (otherwise it probes and routes to 8080), and it should name
the model after the service:

    kubectl apply -f solution/runtime.yaml
    kubectl wait isvc/chat --for=condition=Ready --timeout=90s
    kubectl exec client -- curl -s http://chat-predictor/v1/chat/completions -H 'Content-Type: application/json' \
      -d '{"model":"chat","messages":[{"role":"user","content":"hi"}]}'

KServe rolls the predictor pods when the runtime they come from changes.
