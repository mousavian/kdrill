A runtime lists the protocols it speaks; an InferenceService that asks for `protocolVersion: v2` only matches runtimes
that list `v2`. The tiny server speaks both, so the runtime just has to say so:

    kubectl apply -f solution/runtime.yaml
    kubectl exec client -- curl -s http://iris-predictor/v2/health/ready -i
    kubectl exec client -- curl -s http://iris-predictor/v2/models/iris
    kubectl exec client -- curl -s -d '{"inputs":[{"name":"input-0","shape":[1,4],"datatype":"FP64","data":[6.3,2.9,5.0,1.7]}]}' \
      http://iris-predictor/v2/models/iris/infer
    kubectl create configmap contract --from-literal=input=input-0 --from-literal=output=predict \
      --from-literal=features=4 --from-literal=version=v2 --from-literal=platform=tiny-centroid
