Apply it and look at how it ends. Which Trials failed? The Trial only says its Job hit the backoff limit; the Jobs are retained (`retain: true`), so look at their pods: what happened to the training container?

    kubectl get experiment,trials,pods
    kubectl describe pod POD | grep -A8 'State:'
---
The training process was killed for using more memory than its limit (the tiny GPT needs about 400 MB; the template allows 200Mi). Raise the limit, and keep `requests` honest (450Mi), so that the pods are scheduled with the memory they need. Experiment specs cannot be edited: only the budgets can, and the resources are not a budget. Delete it and apply it again.
---
The budget fields are `parallelTrialCount`, `maxTrialCount` and `maxFailedTrialCount`. The goal is `spec.objective.goal: 3.2`. When a Trial reaches it the Experiment ends with the reason `ExperimentGoalReached`, well before the twelfth Trial.
