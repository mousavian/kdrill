# Runs in a short pod (the KServe storage-initializer image has boto3): creates the bucket `models` in the lab's MinIO
# and uploads the model files mounted from the ConfigMap kdrill-models (keys iris-v1.json, iris-v2.json).
import os, boto3
s3 = boto3.client("s3", endpoint_url="http://minio:9000", aws_access_key_id=os.environ["MINIO_ROOT_USER"],
                  aws_secret_access_key=os.environ["MINIO_ROOT_PASSWORD"], region_name="us-east-1")
try:
    s3.create_bucket(Bucket="models")
except Exception as e:  # already there
    print("bucket:", e)
for v in ("v1", "v2"):
    with open("/models/iris-%s.json" % v, "rb") as f:
        s3.put_object(Bucket="models", Key="iris/%s/model.json" % v, Body=f.read())
print(sorted(o["Key"] for o in s3.list_objects_v2(Bucket="models")["Contents"]))
