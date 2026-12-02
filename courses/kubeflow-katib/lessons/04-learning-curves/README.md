# Learning curves with a metrics format

## Concept

A Trial does not have to report one number. The metrics collector stores **every value it finds**, with
a timestamp, so a Trial can report a whole curve: the loss at each epoch, the accuracy after each
evaluation. Katib keeps the history in its database and summarises it in the Trial's `status.observation`
as the `min`, `max` and `latest` of each metric. For an objective to *minimize*, the Experiment ranks Trials
by the `min` (by the `max` for *maximize*; `objective.metricStrategies` can change that).

The history matters twice. You can look at the curves (the Katib UI plots them), and **early stopping**
(lesson 10) needs values *during* a run, not only at the end.

The default filter finds `name=value`. Many programs print something else; `source.filter.metricsFormat` is
a list of regular expressions that replace it. Each must have **two capture groups**: the first is the metric
name, the second the value. Katib applies each expression to every line (with `FindAll`: a line may
contain several metrics) and keeps the matches whose name is the objective or one of the
`additionalMetricNames`.

Two things go wrong in practice. A regex that is too loose matches text it should not: the last training
line contains `loss 2.9984 val_loss 2.8774`, and the text `loss` is inside `val_loss`. And lines that
do not match are silently skipped: if nothing matches, the Trial ends `MetricsUnavailable` as in lesson 3.
You can test an expression offline with `grep -oE` on the training output before you start an Experiment.

## The situation

`manifests/experiment.yaml` is the Experiment `curve`: three Trials of 100 steps, minimizing `loss`, the
training loss. The training script logs it every 20 steps (`--log-every 20`) as
`step 40/100 loss 3.7710 tok/s 36000`, which is not `name=value`. Nothing runs yet.

## Your task

1. Apply the Experiment and wait for it to end (about 30 seconds). It fails.
2. Add your own filter to the metrics collector so that `loss` is read from the step lines.
3. Delete the Experiment, apply the new version, and let it succeed.

`kdrill verify` checks that the objective is still `loss` (minimized) with the StdOut collector and
a `metricsFormat` of your own; that the Experiment succeeds; and that each of its Trials succeeded and
stored exactly one `loss` value per logged step (steps divided by the log interval: five), no more, so
the expression must not read `val_loss`; that each stored curve goes down; and that
`status.observation` summarises it (`min` below `max`).

## Useful commands

    kubectl apply -f manifests/experiment.yaml
    kubectl get trials
    kubectl logs POD -c metrics-logger-and-collector            # the training output, as the sidecar reads it
    kubectl exec -n kubeflow deploy/katib-postgres -- psql -U katib -d katib -c "select trial_name, metric_name, value from observation_logs order by id"
    echo 'step 40/100 loss 3.7710 val_loss 2.5' | grep -oE 'step [0-9]+/[0-9]+ (loss) ([0-9.]+)'

## On a real cluster

The same expression also filters a File collector's file (lesson 5). With real training the values arrive
over minutes, and the Katib UI (or `kubectl get trial NAME -o yaml`) shows how far each Trial is. If your
code writes JSON lines instead, the File collector has a JSON format (`{"epoch": 3, "accuracy": 0.9}`
per line).

## Read more

- https://www.kubeflow.org/docs/components/katib/user-guides/metrics-collector/
- https://www.kubeflow.org/docs/components/katib/user-guides/hp-tuning/configure-experiment/
