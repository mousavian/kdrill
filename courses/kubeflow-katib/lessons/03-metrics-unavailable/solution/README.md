# Solution

    kubectl delete experiment sweep
    sed 's/validation_loss/val_loss/' manifests/experiment.yaml | kubectl apply -f -
    kdrill verify          # about 30 s

The Trials ended `MetricsUnavailable` ("Metrics are not available for Job ..."), and the Experiment
failed when more than `maxFailedTrialCount` Trials had. Nothing was wrong with the training.

- Katib put a sidecar, `metrics-logger-and-collector`, into every Trial pod (that is what the namespace
  label enables) and changed the training container's command so that its output goes to a file both
  containers share (`train ... 1>/var/log/katib/metrics.log 2>&1`). That is why `kubectl logs POD -c train`
  is empty and the training output is in the sidecar's log.
- After the training process ends, the sidecar reads the file for `name=value` pairs (the default format:
  a word, `=`, a number), keeps the ones named in `objectiveMetricName` and `additionalMetricNames`, and
  sends them to the DB manager. The training script prints `val_loss=2.8774`; nothing is called
  `validation_loss`, so there was nothing to report and the Trial was marked `MetricsUnavailable`.
- Fix: the objective is `val_loss` (or `final_loss`). The Experiment's spec is immutable, so it is
  deleted and applied again.
