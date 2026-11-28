For each service ask three things in this order: does the object exist (and if not, what did the API server say), what does
its status say (`kubectl describe isvc NAME`, `kubectl get isvc NAME -o jsonpath='{.status.modelStatus}'`, `kubectl get events`),
and what do the pod's containers say (`kubectl get pods`, `kubectl logs POD -c storage-initializer` and `-c kserve-container`).
---
- ranker: the pod crash-loops; the model container's log says what it did not find under /mnt/models. Which models are on
  the volume? (`iris/v1`, `iris/v2`)
- scorer: there is no pod at all. `kubectl describe isvc scorer`: which format does it ask for, which does the runtime serve?
- tagger: `Init:Error`; the storage initializer's log names the bucket it could not read. The bucket of the lab is called `models`.
- viewer: `kubectl apply -f manifests/viewer.yaml` says it all: a webhook refused it.
  Diagnosis values: `admission`, `status`, `init-container`, `container`.
---
See solution/:

    kubectl apply -f solution/services.yaml -f solution/viewer.yaml
    kubectl create configmap diagnosis --from-literal=ranker=container --from-literal=scorer=status \
      --from-literal=tagger=init-container --from-literal=viewer=admission
