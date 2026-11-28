Why is `iris` not Ready? Look at `kubectl get isvc iris -o jsonpath='{.status.modelStatus}'` and the events. The service
asks for protocol v2; what does the runtime say it can speak? (`kubectl get servingruntimes tiny -o yaml`)
---
Add `v2` to `protocolVersions` of the runtime (keep `v1`) and apply it again. If the service does not move on
by itself within a few seconds, touch it: `kubectl annotate isvc iris poke=1 --overwrite`.
Then ask the model for its metadata from the client pod and read the input and output names, the shape and
the platform: `curl -s http://iris-predictor/v2/models/iris`.
---
See solution/:

    kubectl apply -f solution/runtime.yaml
    kubectl exec client -- curl -s http://iris-predictor/v2/models/iris
    kubectl create configmap contract --from-literal=input=input-0 --from-literal=output=predict \
      --from-literal=features=4 --from-literal=version=v2 --from-literal=platform=tiny-centroid
