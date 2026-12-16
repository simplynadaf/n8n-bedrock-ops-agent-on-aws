#!/bin/bash
# acme-web-01: a tiny fake web server that writes real log lines to CloudWatch Logs.
# It also ships a "nightly report job" that eats all the CPU, so the demo has a real incident.
set -u
mkdir -p /opt/acme
cat > /opt/acme/log.sh <<'EOF'
#!/bin/bash
# usage: log.sh "message"  -> one line in CloudWatch Logs group /acme/web-01, stream app
TOKEN=$(curl -s -X PUT http://169.254.169.254/latest/api/token -H "X-aws-ec2-metadata-token-ttl-seconds: 300")
REGION=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/placement/region)
MSG=$(printf '%s %s' "$(date -u +%H:%M:%S)" "$1" | sed 's/"/\\"/g')
aws logs put-log-events --region "$REGION" --log-group-name /acme/web-01 --log-stream-name app \
  --log-events "[{\"timestamp\":$(date +%s%3N),\"message\":\"$MSG\"}]" >/dev/null 2>&1
EOF
cat > /opt/acme/web.sh <<'EOF'
#!/bin/bash
# health line every 20 s with the real load average and the real time a small request takes
/opt/acme/log.sh "INFO web: acme-web started after boot"
while true; do
  start=$(date +%s%N)
  head -c 2000000 /dev/urandom | sha256sum >/dev/null
  ms=$(( ($(date +%s%N) - start) / 1000000 ))
  load=$(cut -d' ' -f1 /proc/loadavg)
  if awk "BEGIN{exit !($load > 1.5)}"; then level=WARN; else level=INFO; fi
  /opt/acme/log.sh "$level web: GET /checkout 200 in ${ms}ms (load average $load)"
  sleep 20
done
EOF
cat > /opt/acme/report-job.sh <<'EOF'
#!/bin/bash
# the "nightly invoice report" someone started by hand at the wrong time: uses every CPU
n=$(nproc)
/opt/acme/log.sh "INFO report-builder: nightly invoice rebuild started by ops-user with $n workers (expected 45 min)"
for i in $(seq 1 "$n"); do (exec -a report-builder sha256sum /dev/zero) & done
for p in 10 20 30 40; do sleep 60; /opt/acme/log.sh "INFO report-builder: still rebuilding invoices, ${p}% done"; done
wait
EOF
chmod +x /opt/acme/*.sh
cat > /etc/systemd/system/acme-web.service <<'EOF'
[Unit]
Description=acme web health logger
After=network-online.target
[Service]
ExecStart=/opt/acme/web.sh
Restart=always
[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now acme-web.service
/opt/acme/log.sh "INFO web: acme-web-01 booted, serving traffic"
