# Solution

    kubectl delete experiment capstone --ignore-not-found
    kubectl apply -f solution/experiment.yaml
    kdrill verify          # two to three minutes

What was wrong in the draft, and which lesson covers it:

| Problem | Symptom | Fix |
|---|---|---|
| memory limit 320Mi for a run that needs about 400 MB (9) | Trials fail, pods `OOMKilled` | requests 450Mi, limit 768Mi |
| `n_layer` declared `double` (2) | `train --n-layer 2.37` fails | `parameterType: int` |
| the loss is printed as `step 40/150 loss 3.77` (4) | `MetricsUnavailable` | `metricsFormat` anchored on the step line |
| median stop without `retain` (10) | the Experiment stalls once a Trial is early stopped | `trialTemplate.retain: true` |
| no queue label (13) | four Trials at once, no Workloads | `kueue.x-k8s.io/queue-name: capstone` in `trialSpec.metadata.labels` |
| uniform scale, no seed (7) | most Trials above 0.003; every run different | `distribution: logUniform` and `random_state` |

The order matters when you debug: the OOM kills the process before it reports anything, so the metrics problem
only shows once the memory is fixed. A failed Experiment is cheap to retry (30 seconds); the stall after early
stopping is the expensive one, so check the list before the long run.
