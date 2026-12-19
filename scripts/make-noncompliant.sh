#!/usr/bin/env bash
# Turn the guardrail demo into a non-compliant change: drop the tags, open the bucket, open SSH to the internet.
f="$1"
python - "$f" <<'PY'
import sys
p = sys.argv[1]
s = open(p).read()
s = s.replace('  bucket = "ecrp-team-reports-example"\n  tags   = local.tags\n', '  bucket = "ecrp-team-reports-example"\n')
s = s.replace("block_public_acls       = true", "block_public_acls       = false")
s = s.replace("block_public_policy     = true", "block_public_policy     = false")
s = s.replace('''  ingress {
    description = "HTTPS from the office"''', '''  ingress {
    description = "SSH for debugging"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS from the office"''')
open(p, "w", newline="\n").write(s)
PY
