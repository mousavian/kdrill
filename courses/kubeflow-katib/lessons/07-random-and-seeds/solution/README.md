# Solution

    kubectl delete experiment rand-a --ignore-not-found
    kubectl apply -f solution/experiments.yaml
    kdrill verify          # both Experiments run side by side, about a minute and a half

- `algorithmSettings: random_state` seeds the random number generator of the `random` algorithm (and of
  `tpe`) in the Suggestion service. Two Experiments with the same seed and the same search space receive the
  same sequence of parameter sets, so a search can be repeated and compared. Without it every run differs.
  (Reproducing a *result* also needs a fixed training seed, which these Trials have: `--seed 3`.)
- `feasibleSpace.distribution: logUniform` samples uniformly on the logarithm of the range, so every order
  of magnitude gets about the same number of Trials. The default `uniform` over 0.00005 to 0.01 would put
  half of the Trials above 0.005 and almost none below 0.0005. The distribution is applied by the hyperopt
  based services (`random`, `tpe`); other algorithms ignore it or reject it.
- The Experiments differ only in their name, and each gets its own Suggestion service, yet the learning
  rates match: the seed, not the Experiment, decides.
