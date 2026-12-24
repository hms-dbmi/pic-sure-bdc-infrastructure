#!/bin/bash
set -euo pipefail

# Tag the instance so 'Await Initialization' can gate on the outcome. Any
# failure exits through the trap and tags InitComplete=failed instead of
# leaving the instance half-configured but tagged successful.
tag_init_complete() {
  INSTANCE_ID=$(curl -H "X-aws-ec2-metadata-token: $(curl -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600")" --silent http://169.254.169.254/latest/meta-data/instance-id)
  sudo /usr/bin/aws --region=us-east-1 ec2 create-tags --resources "$INSTANCE_ID" --tags Key=InitComplete,Value="$1"
}
trap 'rc=$?; [ "$rc" -eq 0 ] || tag_init_complete failed' EXIT

stack_s3_bucket="${stack_s3_bucket}"
environment_name="${environment_name}"
env_private_dns_name="${env_private_dns_name}"
gss_prefix="${gss_prefix}"
target_stack="${target_stack}"

echo "export STACK_S3_BUCKET=$stack_s3_bucket" >> /etc/environment
echo "export ENVIRONMENT_NAME=$environment_name" >> /etc/environment
echo "export ENV_PRIVATE_DNS_NAME=$env_private_dns_name" >> /etc/environment
echo "export GSS_PREFIX=$gss_prefix" >> /etc/environment
echo "export TARGET_STACK=$target_stack" >> /etc/environment

echo "ENABLE_PODMAN=true" | sudo tee -a /opt/srce/startup.config
echo "SPLUNK_INDEX=hms_aws_$gss_prefix" | sudo tee -a /opt/srce/startup.config
echo "NESSUS_GROUP=$${gss_prefix}_$${target_stack}" | sudo tee -a /opt/srce/startup.config

sudo sh /opt/srce/scripts/start-gsstools.sh

# Fail closed: if all attempts fail, abort (the EXIT trap tags InitComplete=failed).
s3_copy() {
  for i in {1..5}; do
    sudo /usr/bin/aws --region us-east-1 s3 cp "$@" --no-progress && return 0
    sleep 30
  done
  echo "ERROR: aws s3 cp failed after 5 attempts: $*" >&2
  exit 1
}

# --- The user that runs pic-sure-ai-service and the workbench's sandboxes, with rootless Podman ---
AI_USER=picsure-ai

# Cohort rows reach the sandboxes' storage and memory, so nothing may be written to swap or a core dump.
swapoff -a
sed -i '/[[:space:]]swap[[:space:]]/d' /etc/fstab
echo 'kernel.core_pattern=|/bin/false' > /etc/sysctl.d/99-picsure-ai.conf
sysctl -p /etc/sysctl.d/99-picsure-ai.conf

# The encrypted data volume (ai-service-instance.tf) becomes the user's home, where rootless Podman keeps its images and volumes. It is the
# one disk with no partitions, file system or mount.
data_disks=$(lsblk --noheadings --paths --nodeps --output NAME,TYPE | awk '$2 == "disk" { print $1 }' | while read -r disk; do
  [ "$(lsblk --noheadings --output NAME "$disk" | wc -l)" -eq 1 ] && ! blkid -p "$disk" >/dev/null 2>&1 && echo "$disk"
  true
done)
if [ "$(echo "$data_disks" | grep -c .)" -ne 1 ]; then
  echo "ERROR: expected exactly one empty data disk, found: $${data_disks:-none}" >&2
  lsblk >&2
  exit 1
fi
mkfs.xfs -L picsure-ai "$data_disks"
mkdir -p "/home/$AI_USER"
echo "LABEL=picsure-ai /home/$AI_USER xfs defaults,nodev,nosuid 0 0" >> /etc/fstab
udevadm settle
mount "/home/$AI_USER"

# The golden image does not give new users their own group by default, so ask for one.
useradd --user-group --home-dir "/home/$AI_USER" --no-create-home --shell /sbin/nologin "$AI_USER"
chown "$AI_USER:$AI_USER" "/home/$AI_USER"
chmod 700 "/home/$AI_USER"
if ! grep -q "^$AI_USER:" /etc/subuid || ! grep -q "^$AI_USER:" /etc/subgid; then
  echo "ERROR: $AI_USER has no subuid or subgid range, which rootless Podman needs." >&2
  exit 1
fi

# Sandbox output goes to the AI service only. deploy-ai-service.sh sets journald for the AI service's own container.
install -d -o "$AI_USER" -g "$AI_USER" -m 700 "/home/$AI_USER/.config" "/home/$AI_USER/.config/containers"
printf '[containers]\nlog_driver = "none"\n' > "/home/$AI_USER/.config/containers/containers.conf"
chown "$AI_USER:$AI_USER" "/home/$AI_USER/.config/containers/containers.conf"
restorecon -R "/home/$AI_USER"

# A user session gets only the memory and pids controllers by default, and a sandbox started with --cpus is then refused. This has to be in
# place before lingering starts the user's systemd.
mkdir -p /etc/systemd/system/user@.service.d
printf '[Service]\nDelegate=cpu cpuset io memory pids\n' > /etc/systemd/system/user@.service.d/delegate.conf
systemctl daemon-reload
loginctl enable-linger "$AI_USER"
ai_uid=$(id -u "$AI_USER")
for i in {1..30}; do
  [ -S "/run/user/$ai_uid/systemd/private" ] && break
  sleep 1
done
(cd / && runuser -u "$AI_USER" -- env HOME="/home/$AI_USER" XDG_RUNTIME_DIR="/run/user/$ai_uid" systemctl --user enable --now podman.socket)

# The host firewall drops incoming traffic by default. A rootless container's port is an ordinary listener on the host, so unlike the other
# hosts' ports it needs an input rule. The security group limits who can reach it to the wildfly host.
nft add rule inet filter input tcp dport 8080 accept
nft list ruleset > /etc/nftables/nftables.rules
systemctl restart nftables

sudo mkdir -p /opt/picsure
s3_copy "s3://${stack_s3_bucket}/${target_stack}/scripts/deploy-ai-service.sh" "/opt/picsure/deploy-ai-service.sh"
sudo chmod +x /opt/picsure/deploy-ai-service.sh

# Exits non-zero when the container is not running, which tags the instance failed.
sudo /opt/picsure/deploy-ai-service.sh --stack_s3_bucket "${stack_s3_bucket}" --target_stack "${target_stack}"

tag_init_complete true

echo "user-data progress starting update"
sudo yum -y update --allowerasing || echo "WARNING: yum update failed (non-fatal)"
