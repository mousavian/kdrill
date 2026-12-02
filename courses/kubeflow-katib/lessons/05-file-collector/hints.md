Run it and look at a Trial pod: which container failed, and what does its log say?

    kubectl apply -f manifests/experiment.yaml
    kubectl get pods
    kubectl logs POD -c metrics-logger-and-collector
---
With the File collector Katib does not touch your command: the sidecar just opens `/katib/train.log` when the training ends. Nothing writes that file. The directory is a volume shared by both containers (Katib mounts it for you), so the training itself has to write there. The training also prints to stdout: send the output to both places with `tee`.
---
Change the container to `command: [sh, -c]` and one argument: `train --steps 100 --seed 3 --lr ${trialParameters.learningRate} --log-every 50 2>&1 | tee /katib/train.log`. The Katib placeholder `${trialParameters...}` is replaced before the shell sees it. Delete the Experiment and apply it again.
