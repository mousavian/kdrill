# Solution

    kubectl delete experiment bayes
    kubectl apply -f solution/experiment.yaml
    kdrill verify          # about a minute and a half

- The first version failed within seconds: the Suggestion said *"base_estimator GPR is not supported in
  Bayesian optimization"*. The skopt-based service accepts `GP`, `RF`, `ET` and `GBRT`. Each service validates
  its own `algorithmSettings`; Katib's webhook cannot know them.
- `n_initial_points` is how many points the optimizer draws at random before it fits its surrogate model to
  the results. The default is 10, more than this Experiment's whole budget: with 8 Trials the "Bayesian"
  search would be a random search. At 4, the first four Trials explore and the other four are chosen by
  the model (an acquisition function over a Gaussian process of the Trials' `val_loss`).
- Bayesian optimization learns from results, so it gains from feedback: the more Trials run in parallel, the
  more points are chosen before their predecessors report (the service compensates with a "constant
  liar" strategy, and the benefit shrinks). For expensive Trials a small `parallelTrialCount` is common.
- A Suggestion service is an ordinary Deployment, named `bayes-bayesianoptimization` (Experiment and algorithm), running the image of the
  algorithm (`suggestion-skopt` here). With the default `resumePolicy: Never` it is deleted when the
  Experiment ends; `LongRunning` keeps it (so the Experiment can be extended, lesson 11), and
  `kubectl logs deploy/bayes-bayesianoptimization` shows every `ask` the controller made and the points it returned.
- Points can repeat: while Trials are still running the model does not know their results, and it may propose the
  same point again (this run's first and third Trials are an example). Verify allows for it.
- skopt treats a `double` parameter as log-uniform, so the learning rate range needs no
  `distribution` here.
