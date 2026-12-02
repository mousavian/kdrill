# Random search, scales and seeds

## Concept

**Random search** draws each parameter set independently from the search space. It is the standard first
algorithm: it works with any number of parameters, ignores how Trials turned out, and with parallel
Trials never waits for results. (Bergstra and Bengio showed that for the same budget it usually beats a
grid, because a grid spends most Trials on parameters that do not matter.) Katib runs it in the hyperopt
Suggestion service (`random`).

Two settings decide whether a random search is useful and repeatable.

**The scale.** For `double` and `int` parameters `feasibleSpace.distribution` chooses how values are
sampled: `uniform` (the default), `logUniform`, `normal`, `logNormal`. A learning rate between 0.00005 and 0.01
spans more than two orders of magnitude; with `uniform` half of the Trials land above 0.005 and the low
decades are almost never visited. With `logUniform` each decade gets about the same share.

**The seed.** Algorithms take settings in `spec.algorithm.algorithmSettings`, a list of `name`/`value`
pairs (values are strings). The common one is `random_state`: it seeds the Suggestion service's random
number generator. With the same seed and search space, two Experiments get the same sequence of parameter
sets: runs can be repeated, compared and debugged. Without it every Experiment differs. The settings
are validated by the Suggestion service, and an unknown or malformed one fails the Experiment with a message on the
Suggestion, as in lesson 6. (A repeatable *result* also needs a repeatable training run; the tiny GPT here
trains with a fixed `--seed 3`.)

## The situation

`manifests/experiment.yaml` is the Experiment `rand-a`: random search, the learning rate between 0.00005 and
0.01 (uniform, no seed), four Trials of 100 steps, two at a time. A colleague wants to rerun the *same
search* tomorrow under another name, `rand-b`, and compare.

## Your task

1. Change the Experiment so that the learning rate is sampled on a log scale and the search is seeded.
2. Create `rand-b`: identical except for its name. Run both side by side. (They run one Trial at a time each, so that the
   requests to the Suggestion service are the same size: keep `parallelTrialCount: 1`.)

Specs cannot be edited, so delete `rand-a` first and apply both new versions.

`kdrill verify` checks that both Experiments use the random algorithm with the same `random_state`, `lr` on
a `logUniform` scale over the same range, four Trials and `parallelTrialCount: 1`; that both succeed (about a minute and a half, side by side); that all
their Trials succeeded and rand-a tried four different learning rates; and that **rand-b tried exactly the
same learning rates as rand-a**.

## Useful commands

    kubectl delete experiment rand-a
    kubectl get experiments
    kubectl get trials -o custom-columns=NAME:.metadata.name,EXPERIMENT:.metadata.labels.katib\.kubeflow\.org/experiment,LR:.spec.parameterAssignments[0].value
    kubectl get suggestion rand-a -o jsonpath='{.status.suggestions[*].parameterAssignments[0].value}'; echo

## On a real cluster

Pinning the seed is how you rerun a search after changing only the training code, and how a regression in
the objective is told apart from a lucky draw. Katib's other algorithms have their own settings (`n_initial_points`
and `base_estimator` for Bayesian optimization in the next lessons, `n_startup_trials` for `multivariate-tpe`,
`population_size` for CMA-ES); the list per algorithm is in the Katib docs.

## Read more

- https://www.kubeflow.org/docs/components/katib/user-guides/hp-tuning/configure-algorithm/
- https://www.jmlr.org/papers/v13/bergstra12a.html
