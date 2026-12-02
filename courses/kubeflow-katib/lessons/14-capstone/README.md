# Capstone: tune the tiny GPT on a shared cluster

## Concept

Nothing new here: this lesson uses what the course taught, together.

- An Experiment is a spec you cannot edit (only its three budgets): debugging means delete, fix, apply (lesson 2).
- Parameter **types and scales** decide the values Katib produces (lessons 2 and 7); `random_state` makes a
  one-at-a-time search repeatable.
- Metrics come from the **sidecar** reading `name=value` pairs, or whatever your `metricsFormat` matches (lessons
  3 and 4); a Trial that finishes without the objective is `MetricsUnavailable` and counts as failed.
- **Early stopping** needs a curve, time for the first Trials to finish, and `retain: true` (lesson 10).
- Resources of the trial template are the Trial's, and a killed training process is a failed Trial (lesson 9).
- The queue label belongs in the **trial template's** `metadata`; Kueue then admits what the quota allows,
  whatever `parallelTrialCount` says (lesson 13).
- Failures do not all show at once: an OOM kill hides a metrics problem, and a stall after early stopping
  shows only at the end. Read the Trials, then their pods, then the events and the Suggestion.

## The situation

The tuning team has a draft Experiment, `manifests/experiment.yaml`, for the tiny GPT: random search over the learning
rate and the number of layers, eight Trials of 150 steps, with median early stopping. It was written in a hurry
and does not do what the team wants. A queue, `capstone` (ClusterQueue `capstone-cq`, 700m CPU, room for two
Trials), is already in place for the whole team.

## The checklist

The finished Experiment `capstone` must:

1. **minimize the training loss** (`loss`), which the training script logs every 10 steps as
   `step 40/150 loss 3.7710`; every Trial's whole curve is stored in Katib;
2. search the **learning rate** as a double from 0.00002 to 0.01 on a **log scale**, and the **layer count** as an
   integer from 1 to 3, with a **fixed seed** for the algorithm (`random_state`);
3. use **median early stopping** (`medianstop`, which the draft already has) and make it work: Trials that fall
   behind the median may end `EarlyStopped` (how many depends on the draws), good ones run to the end, and the
   Experiment always finishes;
4. send every Trial's Job through the queue **`capstone`**, keeping `parallelTrialCount: 4` (Katib asks for
   four, Kueue admits two);
5. run **at least 8 Trials**, with at most 2 failures allowed, and **none fails** and none ends without metrics.

The queue and the training image stay as they are. Everything you need was in lessons 1 to 13; the draft has
several mistakes, and not all of them show at once.

## Your task

Fix the Experiment until it meets the checklist and finishes (two to three minutes when it is right). Experiment specs cannot be
edited, so every fix is delete and apply; failures show within half a minute, the most expensive mistake does not.

`kdrill verify` checks the checklist items that are visible in the spec (objective, parameter types, scale, range, seed,
early stopping, queue label, budget); then that the Experiment
succeeds with at least 8 Trials and no failed or metric-less Trial; that every Trial succeeded or was early
stopped; that each stored its loss curve (full for finished Trials, partial for stopped ones) and an integer
layer count; that every Job has a Kueue Workload and that Kueue never admitted more than two at once; that
the optimal Trial is the one with the lowest loss; and that the Experiment's early-stopped count is right.

## Useful commands

    kubectl apply -f manifests/experiment.yaml
    kubectl get experiment,trials,workloads,pods
    kubectl describe trial NAME | tail -15
    kubectl describe pod POD | grep -A6 'State:'
    kubectl logs POD -c metrics-logger-and-collector
    kubectl describe suggestion capstone | tail -12

## On a real cluster

A search like this is a platform feature: the team owns the runtime or template, the queue and the Katib
configuration, and users bring the search space. The checklist is what a review of someone else's Experiment looks
like.

## Read more

- https://www.kubeflow.org/docs/components/katib/user-guides/hp-tuning/configure-experiment/
- https://www.kubeflow.org/docs/components/katib/user-guides/early-stopping/
- https://kueue.sigs.k8s.io/docs/tasks/run/jobs/
