`canaryTrafficPercent` belongs to Knative: Serverless mode keeps revisions and splits traffic between them. In Standard mode
the field is accepted and does nothing; changing the model is an ordinary rolling update that replaces the old pods. To
split traffic between two models, run both as InferenceServices and put an InferenceGraph with a `Splitter` in front
(an ingress or Gateway API route with weights is the other common choice):

    kubectl apply -f solution/iris.yaml -f solution/iris-v2.yaml -f solution/graph.yaml
    kubectl exec client -- curl -s -d '{"instances":[[6.3,2.9,5.0,1.7]]}' http://iris-split/
    # model_version in the reply: v1 about 85 percent of the time, v2 about 15 percent

Promote by moving the weights (or by pointing `iris` at v2 and deleting `iris-v2`).
