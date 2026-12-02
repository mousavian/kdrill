Run it and look at the Trials: what state do they end in, and what do their events say?

    kubectl apply -f manifests/experiment.yaml
    kubectl get trials
    kubectl describe trial NAME | tail -20
---
The Job completed, but Katib could not find the metric it was told to optimize. Look into the Trial's pod (the Jobs are kept): it has two containers. The training container's own log is empty; the sidecar `metrics-logger-and-collector` shows what the training printed and what Katib parsed from it.

    kubectl get pods
    kubectl logs POD -c metrics-logger-and-collector
---
The training script prints `final_loss=...` and `val_loss=...` on its last line, in `name=value` form. The objective must be one of those names, exactly. Spec fields cannot be edited: delete the Experiment, fix `objectiveMetricName`, and apply it again.
