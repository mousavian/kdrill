The Trials are Running but there are no pods. Who creates the pods, and what does that controller say? Follow the chain Trial -> TrainJob -> JobSet -> Job and read the events at the end of it.

    kubectl get trials,trainjobs,jobsets,jobs,pods
    kubectl get events --sort-by=.lastTimestamp | tail -5
---
The message comes from Katib's pod webhook, not from Trainer: it injects the metrics collector into the pod and could not find the container it must wrap, the one named by `trialTemplate.primaryContainerName`. For a TrainJob that is the container of the runtime, not of the Job you know from the earlier lessons. Read the runtime: `kubectl get clustertrainingruntime tiny-gpt -o yaml`.
---
The runtime's container is called `node`. Set `primaryContainerName: node`, delete the Experiment and apply it again. (For TrainJobs Katib already knows which pod to read: the replicated job `node`, index 0.)
