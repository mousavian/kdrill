The transformer is a container of its own (`spec.transformer.containers`). Its image's default entry point is the model
server, so the transformer program has to be started explicitly; KServe appends `--model_name`, `--predictor_host`
(the predictor Service, `iris-predictor.<namespace>`) and `--http_port 8080`:

    kubectl apply -f solution/isvc.yaml
    kubectl wait isvc/iris --for=condition=Ready --timeout=90s
    kubectl exec client -- curl -s -d '{"instances":[[51,35,14,2]]}' http://iris-transformer/v1/models/iris:predict
