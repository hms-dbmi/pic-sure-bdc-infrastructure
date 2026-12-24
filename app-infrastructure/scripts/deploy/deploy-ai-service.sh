#!/bin/bash
set -euo pipefail

# Runs as root, but the container belongs to AI_USER and its rootless Podman (set up in ai_service-user_data.sh), so the workbench can
# start sandboxes without root. A deploy that does not come up healthy puts the previous image and env file back and exits non-zero.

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

AI_USER=picsure-ai
CONTAINER_NAME=pic-sure-ai-service
IMAGE=localhost/$CONTAINER_NAME
JAVA_OPTS="-Xms256m -Xmx1g -Djava.net.preferIPv4Stack=true -XX:-HeapDumpOnOutOfMemoryError"

if ! ai_uid=$(id -u "$AI_USER"); then
  echo "ERROR: user $AI_USER does not exist; this host was not set up by ai_service-user_data.sh." >&2
  exit 1
fi
ai_home=$(getent passwd "$AI_USER" | cut -d: -f6)
env_file="$ai_home/ai-service.env"
unit_dir="$ai_home/.config/containers/systemd"
unit_file="$unit_dir/$CONTAINER_NAME.container"

# Podman refuses to run from a directory its user cannot enter.
cd /

as_ai_user() {
  runuser -u "$AI_USER" -- env HOME="$ai_home" XDG_RUNTIME_DIR="/run/user/$ai_uid" "$@"
}

s3_copy() {
  for i in {1..5}; do
    sudo /usr/bin/aws --region us-east-1 s3 cp "$@" --no-progress && return 0
    sleep 30
  done
  echo "ERROR: aws s3 cp failed after 5 attempts: $*" >&2
  exit 1
}

image_id() {
  as_ai_user podman image inspect --format '{{.Id}}' "$1" 2>/dev/null || true
}

s3_copy "s3://${stack_s3_bucket}/configs/ai-service/${target_stack}/ai-service.env" "/opt/picsure/ai-service.env"
s3_copy "s3://${stack_s3_bucket}/${target_stack}/containers/pic-sure-ai-service.tar.gz" "/opt/picsure/pic-sure-ai-service.tar.gz"

workbench=false
if grep -qx 'AI_WORKBENCH_ENABLED=true' /opt/picsure/ai-service.env; then
  workbench=true
  sandbox_image=$(sed -n 's/^AI_WORKBENCH_SANDBOX_IMAGE=//p' /opt/picsure/ai-service.env)
  if [[ ! "$sandbox_image" =~ ^sha256:[0-9a-f]{64}$ ]]; then
    echo "ERROR: AI_WORKBENCH_SANDBOX_IMAGE in ai-service.env is not a full image id." >&2
    exit 1
  fi
  if [[ -z "$(image_id "$sandbox_image")" ]]; then
    s3_copy "s3://${stack_s3_bucket}/${target_stack}/containers/pic-sure-sandbox.tar.gz" "/opt/picsure/pic-sure-sandbox.tar.gz"
    loaded=$(as_ai_user podman load < /opt/picsure/pic-sure-sandbox.tar.gz)
    rm -f /opt/picsure/pic-sure-sandbox.tar.gz
    echo "$loaded"
    if [[ -z "$(image_id "$sandbox_image")" ]]; then
      loaded_name=$(sed -n 's/^Loaded image: *//p' <<<"$loaded" | tail -n 1)
      echo "ERROR: the sandbox image in S3 is not the pinned one. Pinned: $sandbox_image. Loaded: sha256:$(image_id "$loaded_name")" >&2
      [[ -z "$loaded_name" ]] || as_ai_user podman image rm "$loaded_name" || true
      exit 1
    fi
  fi
fi

new_name=$(as_ai_user podman load < /opt/picsure/pic-sure-ai-service.tar.gz | sed -n 's/^Loaded image: *//p' | tail -n 1)
rm -f /opt/picsure/pic-sure-ai-service.tar.gz
new_id=$(image_id "$new_name")
if [[ -z "$new_id" ]]; then
  echo "ERROR: podman load did not name the image it loaded." >&2
  exit 1
fi

old_id=$(image_id "$IMAGE:current")
backup=$(mktemp -d)
trap 'rm -rf "$backup"' EXIT
if [[ -n "$old_id" ]]; then
  cp -p "$env_file" "$backup/env"
  cp -p "$unit_file" "$backup/unit"
fi

write_unit() {
  cat <<UNIT
[Unit]
Description=pic-sure-ai-service

[Container]
Image=$IMAGE:current
ContainerName=$CONTAINER_NAME
EnvironmentFile=$env_file
Environment="JAVA_OPTS=$JAVA_OPTS"
PublishPort=8080:8080
Pull=never
LogDriver=journald
PodmanArgs=--log-opt tag=$CONTAINER_NAME
UNIT
  if [[ "$workbench" == true ]]; then
    # keep-id makes the image's uid 1000 this host user, the only one who may open the socket. SELinux refuses the socket to a labelled
    # container, so labelling is off for this one container.
    cat <<UNIT
Volume=%t/podman/podman.sock:/var/run/docker.sock
UserNS=keep-id:uid=1000,gid=1000
SecurityLabelDisable=true
UNIT
  fi
  cat <<UNIT

[Service]
Restart=always
RestartSec=5

[Install]
WantedBy=default.target
UNIT
}

start_and_check() {
  as_ai_user systemctl --user daemon-reload || return 1
  # Wait for the old container to go first, or its health check would pass for the new one.
  as_ai_user systemctl --user stop "$CONTAINER_NAME.service" || return 1
  as_ai_user systemctl --user start --no-block "$CONTAINER_NAME.service" || return 1
  for _ in {1..36}; do
    sleep 5
    if [[ "$(as_ai_user podman inspect --format '{{.Image}}' "$CONTAINER_NAME" 2>/dev/null)" == "$1" ]] &&
      curl --silent --fail --max-time 5 --output /dev/null http://127.0.0.1:8080/ai/actuator/health/liveness; then
      return 0
    fi
  done
  return 1
}

install -d -o "$AI_USER" -g "$AI_USER" -m 700 "$ai_home/.config" "$ai_home/.config/containers" "$unit_dir"
install -o "$AI_USER" -g "$AI_USER" -m 600 /opt/picsure/ai-service.env "$env_file"
rm -f /opt/picsure/ai-service.env
write_unit > "$backup/new-unit"
install -o "$AI_USER" -g "$AI_USER" -m 600 "$backup/new-unit" "$unit_file"
restorecon -R "$ai_home/.config" "$env_file"
as_ai_user podman tag "$new_id" "$IMAGE:current"
# Drop the name it was loaded with, so the image is cleaned up once a later deploy replaces it.
as_ai_user podman untag "$new_id" "$new_name"

if start_and_check "$new_id"; then
  echo "$CONTAINER_NAME is running image $new_id."
  # Only untagged images go; the sandbox image keeps its name.
  as_ai_user podman image prune -f || true
  exit 0
fi

echo "ERROR: $CONTAINER_NAME did not become healthy with image $new_id." >&2
journalctl "_UID=$ai_uid" --no-pager -n 100 || true

if [[ -z "$old_id" ]]; then
  echo "ERROR: there is no previous version to go back to, so nothing is left running." >&2
  # Otherwise the next deploy would take this broken one for the version to go back to.
  as_ai_user systemctl --user stop "$CONTAINER_NAME.service" || true
  rm -f "$unit_file" "$env_file"
  as_ai_user systemctl --user daemon-reload || true
  as_ai_user podman untag "$new_id" || true
  exit 1
fi

echo "Putting back the previous image $old_id and its env file." >&2
as_ai_user podman tag "$old_id" "$IMAGE:current"
install -o "$AI_USER" -g "$AI_USER" -m 600 "$backup/env" "$env_file"
install -o "$AI_USER" -g "$AI_USER" -m 600 "$backup/unit" "$unit_file"
restorecon "$env_file" "$unit_file"
if start_and_check "$old_id"; then
  echo "The previous version is running again. This deploy failed." >&2
else
  echo "ERROR: the previous version did not become healthy either." >&2
fi
exit 1
