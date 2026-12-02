# Solution

    kubectl delete experiment curve --ignore-not-found
    kubectl apply -f solution/experiment.yaml
    kdrill verify          # about 30 s

The training prints `step 40/100 loss 3.7710 tok/s 36000`. The default filter looks for `name=value`
and finds nothing called `loss` (`final_loss=...` is a different name), so the Trials ended
`MetricsUnavailable`.

`metricsCollectorSpec.source.filter.metricsFormat` replaces the default with your own regular
expressions. Each needs **two capture groups**: the first is the metric name, the second its value, and
`FindAll` is applied to every line, so one line can yield several metrics. Katib stores every match as one
row of the metric's history, which is what the `status.observation` summarises as `min`, `max` and
`latest`. The expression is anchored on `step N/M` because `val_loss 2.8774` contains the text `loss` too
and would otherwise be read as one more `loss` value.

With five log lines per run (100 steps, every 20), each Trial now has five `loss` rows: the learning
curve. Lesson 10 uses such a curve to stop a bad run early.
