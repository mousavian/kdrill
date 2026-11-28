"""tiny-model: the model server of the kubeflow-kserve course.

A nearest-centroid classifier on four flower measurements (the model is a small JSON file), served with the
KServe inference protocols: v1 (/v1/models/NAME:predict) and v2 (/v2/models/NAME/infer), health endpoints for
both, and Prometheus metrics. Standard library only.

  --model_name NAME     the name the model is served under (KServe passes the InferenceService name)
  --model_dir  DIR      where model.json is looked for (default /mnt/models, where KServe puts the model)
  --http_port  PORT     default 8080
  --builtin             serve a built-in demo model when DIR has no model.json (lesson 1)

Environment:
  LOAD_DELAY=SECONDS    pretend loading the model takes this long (the port answers 503 meanwhile)
  PREDICT_COST_MS=MS    burn this much CPU per instance (load generation for autoscaling)
  LOAD_MEMORY_MB=MB     hold this much memory once loaded (a model that needs RAM)
  SERVED_BY=TEXT        sent back as the X-Served-By header (tells runtimes apart)
  MODEL_VERSION_LABEL   overrides the "version" of the model file in responses (debugging aid)
  TERM_GRACE=SECONDS    keep serving this long after SIGTERM (default 3)
  MODEL_NAME            default for --model_name (then INFERENCE_SERVICE_NAME, which KServe sets)
"""
import argparse, json, os, signal, sys, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

BUILTIN = {"name": "iris", "version": "builtin", "labels": ["setosa", "versicolor", "virginica"],
           "centroids": [[5.0, 3.4, 1.5, 0.2], [5.9, 2.8, 4.3, 1.3], [6.6, 3.0, 5.6, 2.0]]}

STATE = {"model": None, "requests": 0, "errors": 0, "inflight": 0}
LOCK = threading.Lock()


def log(msg):
    sys.stderr.write("tiny-model: %s\n" % msg)
    sys.stderr.flush()


def find_model(model_dir):
    for root, _dirs, files in os.walk(model_dir):
        if "model.json" in files:
            return os.path.join(root, "model.json")
    return None


def load(model_dir, builtin):
    delay = float(os.environ.get("LOAD_DELAY", "0") or 0)
    path = find_model(model_dir) if os.path.isdir(model_dir) else None
    if path is None and not builtin:
        log("no model.json under %s (is the model storage mounted? does the model directory have model.json?)" % model_dir)
        os._exit(1)
    mb = int(os.environ.get("LOAD_MEMORY_MB", "0") or 0)
    if mb:
        STATE["weights"] = bytearray(b"\x01") * (mb * 1024 * 1024)  # touched pages: real resident memory
        log("holding %d MB of weights" % mb)
    if delay:
        log("loading the model takes %.0f s" % delay)
        time.sleep(delay)
    if path is None:
        model = dict(BUILTIN)
        log("serving the built-in demo model")
    else:
        with open(path) as f:
            model = json.load(f)
        log("loaded %s from %s (version %s)" % (model.get("name", "?"), path, model.get("version", "?")))
    if os.environ.get("MODEL_VERSION_LABEL"):
        model["version"] = os.environ["MODEL_VERSION_LABEL"]
    STATE["model"] = model


def burn(ms):
    end = time.perf_counter() + ms / 1000.0
    x = 0
    while time.perf_counter() < end:
        x += 1


def classify(model, row):
    if len(row) != len(model["centroids"][0]):
        raise ValueError("expected %d features per instance, got %d" % (len(model["centroids"][0]), len(row)))
    best, bi = None, 0
    for i, c in enumerate(model["centroids"]):
        d = sum((float(a) - b) ** 2 for a, b in zip(row, c))
        if best is None or d < best:
            best, bi = d, i
    return bi


class Handler(BaseHTTPRequestHandler):
    server_version = "tiny-model/0.1"
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):  # quiet: one line per prediction is logged below
        pass

    def reply(self, code, body, ctype="application/json"):
        data = body if isinstance(body, bytes) else (body if isinstance(body, str) else json.dumps(body)).encode()
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        m = STATE["model"]
        if m:
            self.send_header("X-Model-Version", str(m.get("version", "")))
        if os.environ.get("SERVED_BY"):
            self.send_header("X-Served-By", os.environ["SERVED_BY"])
        self.end_headers()
        self.wfile.write(data)

    def name(self):
        return self.server.model_name

    def ready(self):
        return STATE["model"] is not None

    def do_GET(self):
        n, p = self.name(), self.path.split("?")[0]
        if p in ("/", "/v2/health/live", "/healthz"):
            return self.reply(200, {"status": "alive"})
        if p == "/v2/health/ready":
            return self.reply(200 if self.ready() else 503, {"ready": self.ready()})
        if p == "/v1/models":
            return self.reply(200, {"models": [n] if self.ready() else []})
        if p == "/v1/models/%s" % n:
            return self.reply(200 if self.ready() else 503, {"name": n, "ready": self.ready()})
        if p == "/v2":
            return self.reply(200, {"name": "tiny-model", "version": "0.1", "extensions": []})
        if p == "/v2/models/%s/ready" % n:
            return self.reply(200 if self.ready() else 503, {"name": n, "ready": self.ready()})
        if p == "/v2/models/%s" % n:
            if not self.ready():
                return self.reply(503, {"error": "model %s is not ready" % n})
            m = STATE["model"]
            k = len(m["centroids"][0])
            return self.reply(200, {"name": n, "versions": [str(m.get("version", ""))], "platform": "tiny-centroid",
                                    "inputs": [{"name": "input-0", "datatype": "FP64", "shape": [-1, k]}],
                                    "outputs": [{"name": "predict", "datatype": "INT64", "shape": [-1]}]})
        if p == "/metrics":
            m = STATE["model"] or {}
            txt = ("# TYPE tiny_model_requests_total counter\ntiny_model_requests_total %d\n"
                   "# TYPE tiny_model_errors_total counter\ntiny_model_errors_total %d\n"
                   "# TYPE tiny_model_inflight gauge\ntiny_model_inflight %d\n"
                   "# TYPE tiny_model_ready gauge\ntiny_model_ready %d\n"
                   "tiny_model_info{model=\"%s\",version=\"%s\"} 1\n") % (
                STATE["requests"], STATE["errors"], STATE["inflight"], 1 if self.ready() else 0, n, m.get("version", ""))
            return self.reply(200, txt, "text/plain; version=0.0.4")
        return self.reply(404, {"error": "not found: %s" % p})

    def do_POST(self):
        n, p = self.name(), self.path.split("?")[0]
        length = int(self.headers.get("Content-Length") or 0)
        raw = self.rfile.read(length) if length else b""
        v1, v2 = p == "/v1/models/%s:predict" % n, p == "/v2/models/%s/infer" % n
        if not (v1 or v2):
            if p.startswith("/v1/models/") or p.startswith("/v2/models/"):
                return self.reply(404, {"error": "Model with name %s does not exist." % p.split("/")[3].split(":")[0]})
            return self.reply(404, {"error": "not found: %s" % p})
        if not self.ready():
            return self.reply(503, {"error": "model %s is not ready" % n})
        with LOCK:
            STATE["requests"] += 1
            STATE["inflight"] += 1
        try:
            m = STATE["model"]
            body = json.loads(raw or b"{}")
            cost = float(os.environ.get("PREDICT_COST_MS", "0") or 0)
            if v1:
                rows = body["instances"]
                if cost:
                    burn(cost * len(rows))
                preds = [classify(m, r) for r in rows]
                log("predict v1 n=%d version=%s" % (len(rows), m.get("version")))
                return self.reply(200, {"predictions": preds, "model_version": m.get("version")})
            inp = body["inputs"][0]
            k = len(m["centroids"][0])
            data = inp["data"]
            flat = [x for r in data for x in (r if isinstance(r, list) else [r])]
            rows = [flat[i:i + k] for i in range(0, len(flat), k)]
            if cost:
                burn(cost * len(rows))
            preds = [classify(m, r) for r in rows]
            log("predict v2 n=%d version=%s" % (len(rows), m.get("version")))
            return self.reply(200, {"model_name": n, "model_version": str(m.get("version", "")), "id": body.get("id", ""),
                                    "outputs": [{"name": "predict", "shape": [len(preds)], "datatype": "INT64", "data": preds}]})
        except (KeyError, IndexError, ValueError, TypeError, json.JSONDecodeError) as e:
            with LOCK:
                STATE["errors"] += 1
            return self.reply(400, {"error": "bad request: %s" % e})
        finally:
            with LOCK:
                STATE["inflight"] -= 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--model_name", default=os.environ.get("MODEL_NAME") or os.environ.get("INFERENCE_SERVICE_NAME") or "model")
    ap.add_argument("--model_dir", default="/mnt/models")
    ap.add_argument("--http_port", type=int, default=8080)
    ap.add_argument("--builtin", action="store_true")
    a, _unknown = ap.parse_known_args()
    srv = ThreadingHTTPServer(("0.0.0.0", a.http_port), Handler)
    srv.model_name = a.model_name
    # On SIGTERM keep answering for a few seconds (the Service still lists this pod while endpoints update), then exit.
    grace = float(os.environ.get("TERM_GRACE", "3") or 0)
    signal.signal(signal.SIGTERM, lambda *_: threading.Timer(grace, os._exit, [0]).start())
    threading.Thread(target=load, args=(a.model_dir, a.builtin), daemon=True).start()
    log("serving %s on :%d (model dir %s)" % (a.model_name, a.http_port, a.model_dir))
    srv.serve_forever()


if __name__ == "__main__":
    main()
