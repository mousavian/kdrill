Apply the team's canary and watch what happens:

    kubectl apply -f manifests/canary-attempt.yaml
    kubectl get isvc,deploy,rs,pods
    kubectl exec client -- curl -s -d '{"instances":[[6.3,2.9,5.0,1.7]]}' http://iris-predictor/v1/models/iris:predict

How many Deployments are there? Which model answers, and for how many percent of the requests? (Compare the columns
of `kubectl get isvc` with what Serverless mode shows: PREV, LATEST.)
---
Standard mode has no revisions: a change is a plain rolling update of one Deployment, and `canaryTrafficPercent` is
accepted and ignored. A real split needs a router. KServe ships one: an **InferenceGraph** with a `Splitter` node
sends each request to one of several InferenceServices by weight. Put the stable model back on `iris`, create `iris-v2`
(model v2), and create the graph, with `root` as the node name.
---
See solution/:

    kubectl apply -f solution/iris.yaml -f solution/iris-v2.yaml -f solution/graph.yaml
