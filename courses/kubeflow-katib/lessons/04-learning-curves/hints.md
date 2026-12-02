Run it. It fails like lesson 3 did, but the name is right this time: `loss` is printed. So what does the default filter not recognise? Look at the log lines of the training (the sidecar's log of a pod while it runs, or run `train --steps 40 --log-every 20` yourself in a pod).
---
The default filter wants `name=value`. The training prints `step 40/100 loss 3.7710`. Give the collector your own regular expression with two capture groups, the metric name and its value:

    spec.metricsCollectorSpec.source.filter.metricsFormat: ["<regex>"]
---
The text `loss` is also inside `val_loss 2.8774`, which is on the last step line: a regex that is just `(loss) ([0-9.]+)` reads that number as a second `loss`. Anchor it to the step line: `step [0-9]+/[0-9]+ (loss) ([0-9.]+)`. Put `collector: {kind: StdOut}` next to `source`. Delete the Experiment and apply it again.
