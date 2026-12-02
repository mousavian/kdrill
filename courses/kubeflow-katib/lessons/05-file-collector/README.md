# The File metrics collector

## Concept

The StdOut collector (lessons 3 and 4) has a cost: Katib redirects the primary container's output into a
file (`1>/var/log/katib/metrics.log 2>&1`), so `kubectl logs` on that container shows nothing, and the
training command must be a plain `command` plus `args`. Many teams do not want that, and some programs
already write metrics to a file of their own.

The **File** collector (`metricsCollectorSpec.collector.kind: File`) is the alternative. You tell Katib
which file to read (`source.fileSystemPath.path`, with `kind: File`, and a `format`: `TEXT`, the default,
or `JSON`) and Katib leaves the command alone. It still injects the sidecar, and it mounts an `emptyDir`
volume at the *directory* of that path into both the sidecar and the primary container, so the file is
shared. Your code has to write it. When the training process has finished, the sidecar reads the file
(with the default `name=value` filter, or your `metricsFormat`) and reports to the DB manager.

In **TEXT** format each line may start with an RFC 3339 timestamp, which becomes the time of the value (the
tiny trainer's `[2026-12-02T10:00:00Z]` prefix is not one, so Katib records the time as zero: that is why
this lab relies on `min` and `max` rather than `latest`). In **JSON** format each line is one JSON object
such as `{"timestamp": "2026-12-02T10:00:00Z", "val_loss": 2.87}`.

If the file does not exist when the training ends, the sidecar exits with an error and the Trial fails (it is
not `MetricsUnavailable`). Remember that a Job's pods are deleted at the end of a Trial unless the template
says `retain: true`.

## The situation

`manifests/experiment.yaml` is the Experiment `file-metrics`: three Trials of 100 steps minimizing
`val_loss`, already configured for the File collector on `/katib/train.log`, with the Jobs retained. The
training container still just runs `train ...`, which prints to stdout and writes no file.

## Your task

1. Apply the Experiment and wait for it to end (about 30 seconds). It fails: look at the sidecar's log.
2. Change the training command so that its output reaches `/katib/train.log` **and** stays on the
   terminal, so that `kubectl logs POD -c train` shows the run.
3. Delete the Experiment, apply the new version, and let it succeed.

`kdrill verify` checks that the Experiment uses the File collector on `/katib/train.log`, minimizing
`val_loss`, with `retain: true`; that it succeeds; and for each Trial that it succeeded, that the `train`
container's log contains the whole run, that Katib did not redirect its output into the StdOut collector's
file, that the sidecar was pointed at `/katib/train.log`, and that the Trial's `val_loss` in
`status.observation` is the value the training printed.

## Useful commands

    kubectl apply -f manifests/experiment.yaml
    kubectl get pods
    kubectl logs POD -c metrics-logger-and-collector
    kubectl logs POD -c train
    kubectl get pod POD -o jsonpath='{.spec.volumes}'; echo

## On a real cluster

The File collector fits code that logs to a file (a framework's own metrics file, a CSV converted to
text lines) and code you cannot wrap. For TensorBoard logs there is the TensorFlowEvent collector
(directory of event files, with a larger memory limit); for a Prometheus endpoint, the PrometheusMetric
collector; and for anything else a Custom collector: a sidecar container you write.

## Read more

- https://www.kubeflow.org/docs/components/katib/user-guides/metrics-collector/
- https://www.kubeflow.org/docs/components/katib/user-guides/hp-tuning/configure-experiment/
