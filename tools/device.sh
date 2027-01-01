#!/bin/bash
# Git Bash. DEVICE=địa chỉ máy, KEY=khoá SSH (mặc định ~/.ssh/id_rsa)
#   device.sh run 'LỆNH' | install FILE.deb | get FILE_TRÊN_MÁY ĐÍCH
: "${DEVICE:?đặt DEVICE là địa chỉ IP của iPhone hoặc iPad}"
O="-i ${KEY:-$HOME/.ssh/id_rsa} -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=10 -o HostKeyAlgorithms=+ssh-rsa -o LogLevel=ERROR"
T=root@$DEVICE
case "$1" in
run) timeout "${LIMIT:-60}" ssh -n $O $T "$2" ;;
install) timeout 40 scp -O $O "$2" $T:/tmp/vidi.deb && timeout 60 ssh -n $O $T 'dpkg -i /tmp/vidi.deb && rm /tmp/vidi.deb && su mobile -c uicache' ;;
get) timeout 40 scp -O $O "$T:$2" "$3" ;;
*) echo "device.sh run 'LỆNH' | install FILE.deb | get FILE ĐÍCH"; exit 2 ;;
esac
