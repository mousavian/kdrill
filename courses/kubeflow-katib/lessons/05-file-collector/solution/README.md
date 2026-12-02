# Solution

    kubectl delete experiment file-metrics --ignore-not-found
    kubectl apply -f solution/experiment.yaml
    kdrill verify          # about 30 s

With `collector.kind: File` Katib adds the same sidecar but leaves the training command alone. It mounts an
`emptyDir` at the directory of `fileSystemPath.path` (`/katib`) in both containers, and the sidecar reads the
file when the training process has finished. In the first version nothing wrote `/katib/train.log`; the
sidecar's log says `Failed to collect logs: failed to open the file: open /katib/train.log: no such file or
directory`, the sidecar exited with an error and the Trial failed.

The fix is in the training container: `train ... 2>&1 | tee /katib/train.log` writes the output to the file
and still prints it, so `kubectl logs POD -c train` works (with the StdOut collector it is empty). The file
is read with the same filter as stdout would be: by default `name=value` pairs, or your own
`metricsFormat`. `format: JSON` reads one JSON object per line (`{"timestamp": ..., "val_loss": 2.87}`)
instead.
