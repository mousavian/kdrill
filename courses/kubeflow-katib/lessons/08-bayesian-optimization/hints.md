Apply it and read the Suggestion's condition: the service validates its settings.

    kubectl apply -f manifests/experiment.yaml
    kubectl describe suggestion bayes | tail -12
---
`base_estimator` takes GP, RF, ET or GBRT (the surrogate model: a Gaussian process, random forest, extra trees, gradient boosted trees). Fix it, and then think about the budget: the algorithm first draws `n_initial_points` points at random to have something to fit its model to, and the default is 10.
---
With 8 Trials and the default of 10 initial points every Trial would be a random draw. Set `n_initial_points` to 4 (half the budget), delete the Experiment, apply it again. To keep the Suggestion service after the Experiment ends, set `spec.resumePolicy: LongRunning`; then `kubectl logs deploy/bayes-bayesianoptimization` shows its conversation.
