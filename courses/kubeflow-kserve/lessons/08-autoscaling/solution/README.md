In Standard mode KServe turns `minReplicas`, `maxReplicas`, `scaleMetric` (`cpu` or `memory`) and `scaleTarget` into a
HorizontalPodAutoscaler for the predictor Deployment:

    kubectl apply -f solution/isvc.yaml
    kubectl get hpa iris-predictor
    kubectl scale deploy loadgen --replicas=1       # load on
    kubectl get hpa iris-predictor -w
    kubectl scale deploy loadgen --replicas=0       # load off

The HPA compares the pods' average CPU use with their CPU *request* (100m here), so a pod using 50m is at 50 percent.
