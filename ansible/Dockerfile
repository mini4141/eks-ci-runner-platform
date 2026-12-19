# Ansible control node in a container: ansible-core, the docker and SSM connection plugins, AWS session manager plugin.
FROM python:3.12-slim
ARG ANSIBLE_CORE=2.20.*
RUN apt-get update && apt-get install -y --no-install-recommends curl ca-certificates \
 && curl -fsSL https://s3.amazonaws.com/session-manager-downloads/plugin/latest/ubuntu_64bit/session-manager-plugin.deb -o /tmp/smp.deb \
 && dpkg -i /tmp/smp.deb && rm /tmp/smp.deb \
 && curl -fsSL https://download.docker.com/linux/static/stable/x86_64/docker-27.5.1.tgz | tar -xz -C /tmp && mv /tmp/docker/docker /usr/local/bin/ && rm -rf /tmp/docker \
 && rm -rf /var/lib/apt/lists/*
RUN pip install --no-cache-dir "ansible-core==${ANSIBLE_CORE}" boto3==1.40.* \
 && ansible-galaxy collection install "community.docker:>=4.0.0,<5.0.0" "amazon.aws:>=9.0.0,<11.0.0" "community.aws:>=9.0.0,<11.0.0" "ansible.posix:>=2.0.0,<3.0.0" -p /usr/share/ansible/collections
WORKDIR /work
ENV ANSIBLE_HOST_KEY_CHECKING=False ANSIBLE_STDOUT_CALLBACK=default ANSIBLE_FORCE_COLOR=0
