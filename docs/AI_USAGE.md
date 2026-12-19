# AI usage

The repository was built with an AI coding agent (Claude Code) working from `CLAUDE.md` and `SPECS.md`.

- **What the agent did:** wrote the Terraform modules and tests, Rego policies and fixtures, Helm values and manifests, Ansible roles, the Go CLI (test first: each failing test committed before its code), the Python health check, workflows and scripts; ran everything locally and in AWS; captured the proof.
- **How output was checked:** every layer runs in `scripts/test-all.sh` and in CI; behaviour was verified against live systems, not only tests (20-job burst with sampled pod counts, Kafka events read back, both clusters curled for the same version, an alert that actually fired and paged, a blocked plan on a real branch).
- **Human decisions:** the user accepted the JFrog Container Registry EULA; the agent made technical choices alone and logged them in `docs/DECISIONS.md`.
- **Problems the agent hit and fixed:** Artifactory refusing Derby and racing its master key, containerd not passing pull credentials to a registry mirror, an Ansible heredoc that never terminated, a zombie k3s process without an init, ARC duplicating the listener metrics port, lock files with Windows-only checksums.
