Apply it and look at the Experiment and its Suggestion. The Suggestion service validates the algorithm settings and says what it dislikes.

    kubectl apply -f manifests/experiment.yaml
    kubectl get experiment,suggestion
    kubectl describe suggestion grid-search | tail -15
---
A grid needs a finite set of values for every parameter: a double needs a `step` (the grid is min, min+step, ... up to max); an int steps by 1 unless you say otherwise. And `maxTrialCount` may not exceed the number of combinations. Count them: the learning rates 0.002, 0.005, 0.008 and the layer counts 1 and 2.
---
Parameters: `lr` double min 0.002, max 0.008, step 0.003; `n_layer` int min 1, max 2. Budget: `maxTrialCount: 6`. Delete the Experiment and apply it again.
