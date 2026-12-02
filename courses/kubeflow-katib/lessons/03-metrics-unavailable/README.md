# Where metrics come from

## Concept

An Experiment is only as good as the numbers it can read. Katib does **not** ask your training code to call
an API. By default (the **StdOut** metrics collector) it works like this:

1. When a Trial's pod is created in a labelled namespace, Katib's mutating webhook adds a sidecar
   container, `metrics-logger-and-collector`, and rewrites the primary container's command (the one named in
   `primaryContainerName`) so that its output goes to a file in a shared volume:
   `train ... 1>/var/log/katib/metrics.log 2>&1`. This is why the Job needs a `command` and why
   `kubectl logs POD -c train` shows nothing: the output is in the sidecar's log, which prints what it reads.
2. When the training process has finished, the sidecar reads the file and picks out `name=value` pairs: a
   word, an `=`, a number (the default filter; lesson 4 changes it). Only names listed as
   `objectiveMetricName` or in `additionalMetricNames` are kept.
3. It sends them to Katib's DB manager (PostgreSQL here). The Trial controller reads them back into the
   Trial's `status.observation` (min, max and latest of each metric) and decides the verdict.

If the Job succeeded but no value for the objective was found, the Trial ends **MetricsUnavailable**, which
counts as a failure. When more than `maxFailedTrialCount` Trials have failed, the Experiment itself fails
and stops creating Trials.

By default Katib deletes a Trial's Job and pod when the Trial finishes. `trialTemplate.retain: true` keeps
them, which is how you read the sidecar's log afterwards (it is also required for early stopping: lesson
10).

## The situation

`manifests/experiment.yaml` is the Experiment `sweep`: three Trials at once, each training for 100 steps
with a learning rate between 0.002 and 0.01, minimizing `validation_loss`. Jobs are retained. The training
script prints a final line such as `done: step 100 final_loss=2.9984 val_loss=2.8774 ...`.

## Your task

1. Apply the Experiment and wait for it to end (about 30 seconds). It fails.
2. Find out why, from the Trials and from the pod of one of them.
3. Fix the Experiment and run it again to a successful end.

`kdrill verify` checks that the objective is a metric the training run really prints (`val_loss` or
`final_loss`), still minimized, with at least 3 Trials allowed; that the Experiment succeeds; that every
Trial succeeded and has a numeric value for the objective in `status.observation` and in Katib's
database; that the training command is still the plain `train` command (a shell wrapper that prints the
metric would be a fake); and that the stored value is the one the training run printed.

## Useful commands

    kubectl apply -f manifests/experiment.yaml
    kubectl get experiment,trials,pods
    kubectl describe trial NAME | tail -20
    kubectl logs POD -c metrics-logger-and-collector
    kubectl get pod POD -o jsonpath='{.spec.containers[0].args}'; echo

## On a real cluster

Training code usually prints its metrics in the same way (`accuracy=0.93` per epoch), and the sidecar is
the lowest-effort route. Katib also has a *File* collector (lesson 5), a *TensorFlowEvent* collector for
TensorBoard logs, a *PrometheusMetric* collector, a *Custom* one (your own sidecar), and a *None* collector
for code that pushes its metrics with the Katib SDK.

## Read more

- https://www.kubeflow.org/docs/components/katib/user-guides/metrics-collector/
- https://www.kubeflow.org/docs/components/katib/user-guides/hp-tuning/configure-experiment/
