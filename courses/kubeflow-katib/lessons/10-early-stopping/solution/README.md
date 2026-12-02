# Solution

    kubectl delete experiment early-stop
    kubectl apply -f solution/experiment.yaml
    kdrill verify          # two to three minutes

The only change is `trialTemplate.retain: true`.

- How median stopping works: Katib runs a second service next to the Suggestion (container `early-stopping`
  in the same Deployment). Once `min_trials_required` Trials have **succeeded**, it computes the median, over those
  Trials, of the average of their first `start_step` reported values of the objective, and hands the rule
  "stop when `loss` is greater than <median>, from the `start_step`-th value on" to every **new** Trial (in its
  `spec.earlyStoppingRules`, and as `-stop-rule` arguments of the sidecar). The sidecar checks each value it
  reads, and when the rule holds it kills the training process and sets the Trial `EarlyStopped`. A
  hopeless learning rate shows it in the first few steps; the good one never goes above the median.
- It needs a **curve**: the objective must be reported while the Trial runs (lesson 4's `metricsFormat`;
  with only a final value there is nothing to stop on), and the Trial template must be a plain command Katib
  can watch.
- The catch of this Katib version: the Experiment controller does not ask for a replacement Trial while an
  early-stopped Trial has no observation. The observation is read once the Trial controller sees the Job,
  but without `retain` the Job is deleted at once, so the observation never arrives and the Experiment sits
  at `Running` with all its Trials finished. `retain: true` keeps the Job long enough.
- An early-stopped Trial is not a failure: it does not count against `maxFailedTrialCount`, and its observation
  (the values it reported before it was stopped) is kept.
