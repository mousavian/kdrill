# Solution

    kubectl delete experiment grid-search
    kubectl apply -f solution/experiment.yaml
    kdrill verify          # about 45 s

The first version failed in seconds, and the reason is on the Suggestion (`kubectl describe suggestion
grid-search`): the grid service validates the Experiment when it starts.

- *"Param lr step is nil; For discrete search space, all parameters must include step"*: a grid is a finite
  set, so a `double` needs a `step`. `min: 0.002, max: 0.008, step: 0.003` gives 0.002, 0.005, 0.008. An `int`
  needs no step (it steps by one).
- *"Max Trial Count: 8 > all possible search combinations: ..."*: a grid cannot hand out more points than it
  has. With 3 learning rates and 2 layer counts there are 6 combinations, and `maxTrialCount: 6` visits each
  exactly once (random search would repeat some and miss others). With the original 1..3 layers the grid
  has 9 points.

The cost of a grid is the *product* of the values of every parameter: it suits two or three parameters with a
few values each, and is the baseline to compare smarter algorithms with. Katib's grid algorithm (Optuna
under the hood) picks the points in random order, so stopping early still gives a spread.
