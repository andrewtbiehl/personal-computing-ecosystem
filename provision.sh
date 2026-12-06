set -e

source ~/personal-computing-ecosystem/provisioning.env
source "$HOME/personal-computing-ecosystem/profiles/$TARGET_PROFILE/profile.env"

# Assign the static IP address `192.168.1.1` to the Ethernet adapter interface.
ip address add 192.168.1.1/24 dev "$ADAPTER_INTERFACE"
ip link set dev "$ADAPTER_INTERFACE" up

# Shut down both the DHCP server and the HTTP server and then reset the adapter
# interface configuration.
cleanup() {
  set +e
  kill "$DHCP_PID"
  kill "$HTTP_PID"
  rm /tmp/dnsmasq.leases
  ip address delete 192.168.1.1/24 dev "$ADAPTER_INTERFACE"
}
trap cleanup EXIT

# Start up the DHCP server bound to the Ethernet adapter interface.
dnsmasq \
  --interface="$ADAPTER_INTERFACE" \
  --dhcp-boot=http://192.168.1.1:8000/preseed.txt \
  --dhcp-range=192.168.1.2,192.168.1.2,2m \
  --dhcp-option=6,192.168.1.1 \
  --dhcp-leasefile=/tmp/dnsmasq.leases \
  --no-hosts \
  --port=0 \
  --no-daemon &
DHCP_PID=$!

# Start up an HTTP server that serves the contents of this repository.
python3 -m http.server --directory ~/personal-computing-ecosystem &
HTTP_PID=$!

# Prepare the provisioning computer to trigger the automatic OS installation (on the
# target computer), wait until the target computer restarts, and then run all post-
# installation setup steps.
until grep --quiet "nixos" /tmp/dnsmasq.leases 2>/dev/null; do sleep 5; done
until sshpass -p dummy-password ssh -o StrictHostKeyChecking=no \
  -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 root@192.168.1.2 true \
  2>/dev/null; do sleep 5; done
sshpass -p dummy-password ssh -o StrictHostKeyChecking=no \
  -o UserKnownHostsFile=/dev/null root@192.168.1.2 \
  "INTERNAL_DRIVE_ID='$INTERNAL_DRIVE_ID' KERNEL_PARAMETERS=$(printf '%q' "$KERNEL_PARAMETERS") bash" \
  < ~/personal-computing-ecosystem/os-installation-setup.sh
until grep --quiet "debian" /tmp/dnsmasq.leases 2>/dev/null; do sleep 5; done
until ssh -i ~/personal-computing-ecosystem/provisioning-key \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  -o ConnectTimeout=5 root@192.168.1.2 true 2>/dev/null; do sleep 5; done
ROOT_PASSWORD="$ROOT_PASSWORD" USER_PASSWORD="$USER_PASSWORD" \
TARGET_PROFILE="$TARGET_PROFILE" ansible-playbook \
  --inventory 192.168.1.2, --user root \
  --private-key ~/personal-computing-ecosystem/provisioning-key \
  --ssh-common-args='-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null' \
  ~/personal-computing-ecosystem/os-post-installation-setup.yaml
ansible-playbook \
  --inventory 192.168.1.2, --user root \
  --private-key ~/personal-computing-ecosystem/provisioning-key \
  --ssh-common-args='-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null' \
  ~/personal-computing-ecosystem/os-post-installation-cleanup.yaml
