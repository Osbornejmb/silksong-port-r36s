#!/bin/bash
# vm.sh start | stop | run <command>: the virtual handheld. SSH is on port 2222 of this computer only.
cd "${SILKSONG_LAB:-$(dirname "$(readlink -f "$0")")}" || exit 1
[ -f disk.qcow2 ] || { echo "No virtual handheld in $PWD. Run make-vm.sh first."; exit 1; }
run() {
  ssh -q -i key -p 2222 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 root@127.0.0.1 "$@"
}
running() { [ -f qemu.pid ] && kill -0 "$(cat qemu.pid)" 2>/dev/null; }

case $1 in
start)
  if ! running; then
    # 2 GB, because here the CPU draws the graphics. in-vm.sh takes 1 GB of it away for everything before the real game.
    setsid qemu-system-aarch64 -M virt,gic-version=host -cpu host -accel kvm -smp 4 -m 2048 -nographic \
      -drive if=pflash,format=raw,readonly=on,file=code.fd -drive if=pflash,format=raw,file=vars.fd \
      -drive if=virtio,format=qcow2,file=disk.qcow2 -drive if=virtio,format=raw,file=card.img \
      -drive if=virtio,format=raw,file=seed.img \
      -netdev user,id=n,hostfwd=tcp:127.0.0.1:2222-:22 -device virtio-net-pci,netdev=n,romfile= \
      -pidfile qemu.pid > console.log 2>&1 < /dev/null &
  fi
  for i in $(seq 60); do run true < /dev/null && exit 0; sleep 2; done
  echo "It did not start. The end of $PWD/console.log:"; tail -5 console.log; exit 1 ;;
stop)
  # Always stop it this way. Killing it can damage the card.
  running || exit 0
  pid=$(cat qemu.pid)
  run 'sync; systemctl poweroff' < /dev/null
  for i in $(seq 90); do kill -0 "$pid" 2>/dev/null || exit 0; sleep 1; done
  echo "It is still running."; exit 1 ;;
run) shift; run "$@" ;;
*) echo "Usage: vm.sh start | stop | run <command>"; exit 1 ;;
esac
