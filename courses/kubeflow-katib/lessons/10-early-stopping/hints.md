Apply it and watch for a minute or two: `kubectl get experiment,trials`. Trials do get stopped. Does the Experiment end? Compare the number of Trials with the budget, and look at an EarlyStopped Trial: `kubectl get trial NAME -o yaml`.
---
Katib does not ask the suggestion service for a new Trial while an early-stopped Trial has no observation yet: it wants that Trial's metrics in the result first. But the Trial's Job, which the observation is read through, is deleted as soon as the Trial is early stopped, unless the template says `retain: true`. The Experiment waits forever.
---
Add `retain: true` under `spec.trialTemplate`, delete the Experiment and apply it again. (Katib's own early-stopping example does the same.) Then give it two to three minutes.
