# Solution

    kubectl delete experiment tune
    kubectl apply -f solution/experiment.yaml                  # three Trials, about 30 s
    kubectl patch experiment tune --type=merge -p '{"spec":{"maxTrialCount":6}}'     # three more
    sh solution/final-train.sh                                  # when all six are done
    kdrill verify          # the Job takes about 20 s

- The first version could not be extended. The patch was refused: *"Experiment can be restarted if it is in
  succeeded state by reaching max trials and spec.resumePolicy = LongRunning or spec.resumePolicy =
  FromVolume"*. With the default `resumePolicy: Never` the Suggestion service is deleted when the Experiment
  ends, taking the algorithm's state with it, so there is nothing to continue. `LongRunning` keeps the service
  (a Deployment that idles) and `FromVolume` keeps its state on a volume and starts it again when needed.
  The policy is part of the spec you cannot change, so the Experiment had to be created again.
- After the patch the Experiment gets a `Restarting` condition and then `Running` again; the first three Trials
  are kept and the Suggestion is asked for three more (`spec.requests` goes from 3 to 6). Only the three
  budget fields can be edited, and `maxTrialCount` must exceed the number of Trials already created.
- The result is in `status.currentOptimalTrial`: `bestTrialName`, `parameterAssignments` (the winning
  values) and `observation` (its metrics). It is what the Experiment reports; every Trial's own observation is
  in `kubectl get trials`. The final run reuses the winning values with more training steps; it is an
  ordinary Job and does not need Katib.
