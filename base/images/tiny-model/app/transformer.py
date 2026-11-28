"""tiny-transformer: the pre/post-processing container of the kubeflow-kserve course.

KServe starts a custom transformer container with
  --model_name NAME --predictor_host HOST --http_port 8080
(the same arguments it gives every transformer). This one

  pre-process   converts measurements sent in millimetres to the centimetres the model was trained on
                (instances [[68, 28, 48, 14]] become [[6.8, 2.8, 4.8, 1.4]]; SCALE=10 by default)
  call          POST http://HOST/v1/models/NAME:predict (v1) or /v2/models/NAME/infer (--protocol v2)
  post-process  replaces the class numbers in "predictions" by the class names (LABELS, comma separated)

and answers the same v1 request/response shape as the predictor. Environment: SCALE, LABELS, PREDICTOR_TIMEOUT.
Standard library only.
"""
import argparse, json, os, signal, sys, urllib.request, urllib.error
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


def log(msg):
    sys.stderr.write("tiny-transformer: %s\n" % msg)
    sys.stderr.flush()


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def reply(self, code, body, headers=None):
        data = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        p = self.path.split("?")[0]
        n = self.server.model_name
        if p in ("/", "/v2/health/live", "/v2/health/ready") or p in ("/v1/models/%s" % n, "/v2/models/%s/ready" % n):
            return self.reply(200, {"name": n, "ready": True})
        return self.reply(404, {"error": "not found"})

    def do_POST(self):
        n, host = self.server.model_name, self.server.predictor_host
        p = self.path.split("?")[0]
        if p != "/v1/models/%s:predict" % n:
            return self.reply(404, {"error": "this transformer serves /v1/models/%s:predict" % n})
        try:
            body = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)) or b"{}")
            scale = float(os.environ.get("SCALE", "10"))
            rows = [[float(x) / scale for x in r] for r in body["instances"]]
        except (KeyError, ValueError, TypeError, json.JSONDecodeError) as e:
            return self.reply(400, {"error": "bad request: %s" % e})
        if self.server.protocol == "v2":
            flat = [x for r in rows for x in r]
            url = "http://%s/v2/models/%s/infer" % (host, n)
            req = {"inputs": [{"name": "input-0", "shape": [len(rows), len(rows[0])], "datatype": "FP64", "data": flat}]}
        else:
            url = "http://%s/v1/models/%s:predict" % (host, n)
            req = {"instances": rows}
        try:
            r = urllib.request.Request(url, json.dumps(req).encode(), {"Content-Type": "application/json"})
            with urllib.request.urlopen(r, timeout=float(os.environ.get("PREDICTOR_TIMEOUT", "10"))) as resp:
                out = json.loads(resp.read())
                version = resp.headers.get("X-Model-Version", "")
        except urllib.error.HTTPError as e:
            return self.reply(502, {"error": "predictor answered %d at %s" % (e.code, url)})
        except Exception as e:  # connection refused, DNS, timeout
            return self.reply(502, {"error": "cannot reach the predictor at %s: %s" % (url, e)})
        preds = out["predictions"] if "predictions" in out else out["outputs"][0]["data"]
        labels = [s for s in os.environ.get("LABELS", "setosa,versicolor,virginica").split(",")]
        log("transformed %d instances (predictor %s)" % (len(rows), url))
        return self.reply(200, {"predictions": [labels[int(c)] for c in preds]}, {"X-Model-Version": version, "X-Transformed": "true"})


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--model_name", default="model")
    ap.add_argument("--predictor_host", required=True)
    ap.add_argument("--http_port", type=int, default=8080)
    ap.add_argument("--protocol", default="v1")
    ap.add_argument("--workers", default=None)
    a, _ = ap.parse_known_args()
    srv = ThreadingHTTPServer(("0.0.0.0", a.http_port), Handler)
    srv.model_name, srv.predictor_host, srv.protocol = a.model_name, a.predictor_host, a.protocol
    signal.signal(signal.SIGTERM, lambda *_: __import__("threading").Timer(3, os._exit, [0]).start())
    log("transforming for %s -> %s on :%d" % (a.model_name, a.predictor_host, a.http_port))
    srv.serve_forever()


if __name__ == "__main__":
    main()
