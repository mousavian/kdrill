# Solution

    kubectl delete experiment tune-model --ignore-not-found     # if the first version got in
    kubectl apply -f solution/experiment.yaml
    kdrill verify          # about a minute

Two mistakes, found in two different places:

- `reference: n-layer` names a parameter that does not exist (the parameter is `n_layer`). Katib's webhook
  compares the Experiment's parameters with the trialParameters and refuses the Experiment, saying which
  reference it cannot find. The wiring is: parameter `n_layer` -> trialParameter `layers` (its `reference`)
  -> the placeholder `${trialParameters.layers}` in the template.
- `parameterType: double` for the number of layers. Katib accepts it and hands out values like `2.3917`;
  `train --n-layer 2.3917` stops with an argument error, the Trial fails, and after `maxFailedTrialCount`
  the Experiment fails. The type decides what values Katib produces: `double` and `int` (a range with
  `min`/`max`, and an optional `step`), `discrete` (a list of numbers) and `categorical` (a list of strings).
  The value always arrives in the template as text.

An Experiment's spec cannot be edited once created, except `parallelTrialCount`, `maxTrialCount` and
`maxFailedTrialCount`, so the fix is delete and apply again. `trialName` is a *meta* trial parameter: its
reference `${trialSpec.Name}` is filled with the Trial's name (labels and annotations work too).
