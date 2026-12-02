# Budgets, goals and failed Trials

## Concept

A search has to end, and it has to end before it eats the cluster. Katib gives an Experiment three
**budgets** and one **goal**:

- `maxTrialCount`: the most Trials the Experiment will create;
- `parallelTrialCount`: how many Trials may be active at once. It is a capacity setting: it should
  match what the cluster can run (cpu, memory, GPUs), not what you wish for. Parallel Trials cannot learn
  from each other's results, which matters for the smarter algorithms (lesson 8);
- `maxFailedTrialCount`: how many Trials may *fail* before the Experiment itself is marked Failed. A
  Trial fails when its Job fails, or when its Job succeeds but yields no metric (lesson 3). Without
  a limit a broken template would burn the whole budget; with one, the Experiment stops early and
  loudly;
- `objective.goal`: a target value for the objective. As soon as one Trial reaches it the Experiment
  succeeds with the reason `ExperimentGoalReached` and stops creating Trials; Trials still running are stopped.
  Without a goal the Experiment runs to `maxTrialCount`, and it then succeeds with
  `ExperimentMaxTrialsReached`.

The three budgets are the only fields of an Experiment you can change after creating it (lesson 11 uses that
to extend a search). Everything else, including the trial template and its resources, is fixed.

A Trial's state is the last of its conditions: `Running`, then `Succeeded`, `Failed`, `Killed`,
`EarlyStopped` or `MetricsUnavailable`. Its Job and pod are deleted when it ends unless `retain: true`, so
for a failure either keep them while you debug, or read the Trial's events before they are gone.

## The situation

`manifests/experiment.yaml` is the Experiment `budget`: random search over the learning rate (0.003 to
0.01), 100 steps per Trial, minimizing `val_loss`, four Trials at a time, up to twelve, at most one failure
tolerated. The Jobs and pods of finished Trials are kept (`retain: true`). It does not get anywhere.

## Your task

1. Apply it and find out why it fails: the Trials, then their pods.
2. Fix the cause. Then budget the search as the team asked: **at most two Trials at a time, up to twelve in
   total, and stop as soon as `val_loss` reaches 3.2** (keep `maxFailedTrialCount` small; two is
   fine). Delete the Experiment and apply the new version.

`kdrill verify` checks the goal (`val_loss` 3.2), `parallelTrialCount` of 1 or 2, `maxTrialCount` of at
least 12, and that the memory limit of the training container is large enough (the run needs about 400 MB); that the
Experiment succeeded **because a Trial reached the goal** (`ExperimentGoalReached`), with fewer than twelve
Trials and none failed; that the best `val_loss` is at or below 3.2; and that every succeeded Trial's metric is in
Katib's database. It takes about 30 seconds.

## Useful commands

    kubectl apply -f manifests/experiment.yaml
    kubectl get experiment,trials
    kubectl get pods
    kubectl describe pod POD | grep -A8 'State:'
    kubectl describe trial NAME | tail -20
    kubectl get experiment budget -o jsonpath='{.status.conditions[-1:]}'; echo

## On a real cluster

`parallelTrialCount` is usually the number of GPUs (or GPU groups) you are willing to give the search; a
queue in front of the Trials (lesson 13, Kueue) turns it into a hard limit shared with other teams. A
sensible `maxFailedTrialCount` is a small fraction of the budget: a few failures are normal (a learning
rate that diverges, a spot node that disappears), a lot means the template is broken.

## Read more

- https://www.kubeflow.org/docs/components/katib/user-guides/hp-tuning/configure-experiment/
- https://www.kubeflow.org/docs/components/katib/reference/architecture/
