Each fault shows up in a different place:

- **ranker** (`pvc://models/iris/v3` does not exist): the pod runs, the model container exits with "no model.json under
  /mnt/models": the evidence is in `kubectl logs -c kserve-container`. Fix: `iris/v2`.
- **scorer** (format `scikit-iris`, no runtime): no pod is created. `kubectl describe isvc scorer` and the events say
  "no runtime found"; `status.modelStatus.lastFailureInfo` has reason `NoSupportingRuntime`. Fix: format `tinyml`.
- **tagger** (bucket `model`, not `models`): the storage initializer fails, so the pod stays in `Init:Error`:
  `kubectl logs -c storage-initializer`. Fix: the bucket name.
- **viewer** (`minReplicas: 3`, `maxReplicas: 2`): the validating webhook refuses the object, so it never exists. Fix: a
  consistent range.

    kubectl apply -f solution/services.yaml -f solution/viewer.yaml
    kubectl create configmap diagnosis --from-literal=ranker=container --from-literal=scorer=status \
      --from-literal=tagger=init-container --from-literal=viewer=admission
