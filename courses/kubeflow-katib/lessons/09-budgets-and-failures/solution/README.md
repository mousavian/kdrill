# Solution

    kubectl delete experiment budget
    kubectl apply -f solution/experiment.yaml
    kdrill verify          # about 30 s

- The first version failed fast. Every Trial's Job failed (`kubectl describe trial`: `TrialFailed ...
  BackoffLimitExceeded`), because the training container was killed with exit code 137, **OOMKilled**
  (`kubectl describe pod POD`: `Last State: Terminated, Reason: OOMKilled`; `retain: true` kept the pods): the
  template limited memory to 200Mi and the tiny GPT needs about 400 MB. Katib counted the failed Trials, and
  when their number exceeded `maxFailedTrialCount` (1) it failed the whole Experiment instead of burning
  the rest of the budget on a broken template. The fix is in the trial template: `limits.memory: 768Mi`
  (and the `requests` that say what the pod needs). The pod, and with it the evidence, is deleted with the
  Trial unless `retain: true`.
- The three budgets: `maxTrialCount` (total Trials), `parallelTrialCount` (Trials at the same time, so the
  cluster's capacity), `maxFailedTrialCount` (how many failed Trials before the Experiment gives up).
  They are the only fields of a running Experiment you can edit. A Trial that ends with no metric counts as
  failed too.
- `objective.goal` is a target for the objective. When a Trial's value reaches it (here `val_loss` at or
  below 3.2) the Experiment succeeds at once, with the reason `ExperimentGoalReached`; Trials still running
  are stopped. Without a goal an Experiment runs until `maxTrialCount`.
