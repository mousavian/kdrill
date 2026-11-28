Apply the draft and read the transformer's log:

    kubectl apply -f manifests/isvc-transformer.yaml
    kubectl get pods
    kubectl logs deploy/iris-transformer

What did the container start? An image has one default entry point; this one is the model server.
---
Set `command: [python, -u, /app/transformer.py]` on the transformer container. KServe adds the arguments itself
(`--model_name`, `--predictor_host` with the predictor Service, `--http_port`). When it is Ready, call
`http://iris-transformer/v1/models/iris:predict` with millimetres.
---
See solution/isvc.yaml:

    kubectl apply -f solution/isvc.yaml
