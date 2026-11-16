#!/bin/bash
set -euo pipefail

while [[ $# -gt 0 ]]; do
  case $1 in
    --stack_s3_bucket)
      stack_s3_bucket="$2"
      shift 2
      ;;
    --target_stack)
      target_stack="$2"
      shift 2
      ;;
    *)
      echo "Unknown argument: $1"
      exit 1
      ;;
  esac
done

if [[ -f /etc/environment ]]; then
  set -a
  source /etc/environment
  set +a
fi

stack_s3_bucket=${stack_s3_bucket:-${STACK_S3_BUCKET:-}}
target_stack=${target_stack:-${TARGET_STACK:-}}

if [[ -z "$stack_s3_bucket" || -z "$target_stack" ]]; then
  echo "Error: --stack_s3_bucket and --target_stack are required."
  exit 1
fi

s3_copy() {
  for i in {1..5}; do
    sudo /usr/bin/aws --region us-east-1 s3 cp "$@" --no-progress && return 0
    sleep 30
  done
  echo "ERROR: aws s3 cp failed after 5 attempts: $*" >&2
  exit 1
}

s3_copy "s3://${stack_s3_bucket}/configs/ai-service/${target_stack}/ai-service.env" "/opt/picsure/ai-service.env"
s3_copy "s3://${stack_s3_bucket}/${target_stack}/containers/pic-sure-ai-service.tar.gz" "/opt/picsure/pic-sure-ai-service.tar.gz"

CONTAINER_NAME="pic-sure-ai-service"
AI_SERVICE_IMAGE=$(podman load < /opt/picsure/pic-sure-ai-service.tar.gz | cut -d ' ' -f 3)
JAVA_OPTS="-Xms256m -Xmx1g -Djava.net.preferIPv4Stack=true -XX:-HeapDumpOnOutOfMemoryError"

sudo systemctl stop container-$CONTAINER_NAME.service 2>/dev/null || true
podman rm -f $CONTAINER_NAME || true

podman create --name=$CONTAINER_NAME \
    --log-opt tag=$CONTAINER_NAME \
    -p 8080:8080 \
    --env-file /opt/picsure/ai-service.env \
    -e JAVA_OPTS="$JAVA_OPTS" "$AI_SERVICE_IMAGE"

podman generate systemd --name $CONTAINER_NAME --restart-policy=always --files
sudo mv container-$CONTAINER_NAME.service /etc/systemd/system/
sudo restorecon -v /etc/systemd/system/container-$CONTAINER_NAME.service
sudo systemctl daemon-reload
sudo systemctl enable container-$CONTAINER_NAME.service
sudo systemctl start --no-block container-$CONTAINER_NAME.service

echo "Waiting for container to initialize..."
sleep 10

echo "Verifying container-$CONTAINER_NAME.service status..."
sudo systemctl is-enabled container-$CONTAINER_NAME.service
sudo systemctl status container-$CONTAINER_NAME.service --no-pager || true

echo "--- Journald logs for container-$CONTAINER_NAME.service ---"
sudo journalctl -u container-$CONTAINER_NAME.service --no-pager -n 50 || true

if ! podman ps --format '{{.Names}}' | grep -q "^${CONTAINER_NAME}$"; then
  echo "ERROR: Container '$CONTAINER_NAME' is not running after startup."
  echo "--- Container state ---"
  podman inspect --format '{{json .State}}' "$CONTAINER_NAME" 2>&1 || true
  exit 1
fi
