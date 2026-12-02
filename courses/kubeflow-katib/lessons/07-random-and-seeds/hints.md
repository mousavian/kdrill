Katib's algorithms take settings: `spec.algorithm.algorithmSettings` is a list of `name`/`value` pairs. Look for the one that fixes the random number generator (see "Read more" in the README, or look at the Suggestion service's source).
---
For `random` (and `tpe`) the setting is `random_state`, any integer in a string:

    algorithm:
      algorithmName: random
      algorithmSettings:
      - {name: random_state, value: "42"}

For the scale, the parameter's `feasibleSpace` has a `distribution` field.
---
Both Experiments need the same `random_state` and the same search space; rand-b differs only by its name. The learning rate is a rate: its sensible values are spread over orders of magnitude, so `distribution: logUniform` samples 0.00005 to 0.0005 as often as 0.001 to 0.01. Experiment specs cannot be edited: delete rand-a and apply both new versions.
