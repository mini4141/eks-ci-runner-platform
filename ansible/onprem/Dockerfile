# Local stand-in for the on-prem server: plain Ubuntu 24.04 with Python, configured only by Ansible.
FROM ubuntu:24.04
RUN apt-get update && apt-get install -y --no-install-recommends python3 python3-apt ca-certificates curl iptables procps telnet \
 && rm -rf /var/lib/apt/lists/* && (dbus-uuidgen > /etc/machine-id 2>/dev/null || cat /proc/sys/kernel/random/uuid | tr -d - > /etc/machine-id)
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh
ENTRYPOINT ["/entrypoint.sh"]
CMD ["sleep", "infinity"]
