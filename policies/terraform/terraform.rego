# Guardrails on Terraform plans (terraform show -json). Each rule returns a message naming the resource.
package terraform

import rego.v1

taggable := {
	"aws_s3_bucket", "aws_security_group", "aws_instance", "aws_eks_cluster", "aws_eks_node_group",
	"aws_vpc", "aws_subnet", "aws_ecr_repository", "aws_internet_gateway", "aws_route_table",
}

required_tags := {"Project", "Ephemeral", "ManagedBy", "Owner"}

changes contains rc if {
	some rc in input.resource_changes
	some action in rc.change.actions
	action in {"create", "update"}
}

as_object(x) := x if is_object(x)

else := {}

tag_keys(after) := {k |
	some src in ["tags", "tags_all"]
	some k, _ in as_object(object.get(after, src, {}))
}

# 1. Every taggable resource carries the four ownership tags.
deny contains msg if {
	some rc in changes
	rc.type in taggable
	missing := required_tags - tag_keys(rc.change.after)
	count(missing) > 0
	msg := sprintf("%s is missing required tags %v", [rc.address, sort(missing)])
}

# 2a. No public S3 bucket: public access blocks must block everything.
deny contains msg if {
	some rc in changes
	rc.type == "aws_s3_bucket_public_access_block"
	some setting in ["block_public_acls", "block_public_policy", "ignore_public_acls", "restrict_public_buckets"]
	rc.change.after[setting] != true
	msg := sprintf("%s sets %s = false: S3 buckets must not be public", [rc.address, setting])
}

# 2b. No public canned ACLs.
deny contains msg if {
	some rc in changes
	rc.type == "aws_s3_bucket_acl"
	rc.change.after.acl in {"public-read", "public-read-write", "authenticated-read"}
	msg := sprintf("%s uses the public ACL %q", [rc.address, rc.change.after.acl])
}

# 2c. Every new bucket comes with a public access block.
deny contains msg if {
	buckets := [rc.address | some rc in changes; rc.type == "aws_s3_bucket"; "create" in rc.change.actions]
	blocks := [rc.address | some rc in changes; rc.type == "aws_s3_bucket_public_access_block"]
	count(buckets) > count(blocks)
	msg := sprintf("%d new bucket(s) %v but only %d public access block(s)", [count(buckets), buckets, count(blocks)])
}

opens_ssh(from, to, proto) if {
	proto in {"-1", "all"}
}

opens_ssh(from, to, proto) if {
	proto in {"tcp", "6"}
	from <= 22
	to >= 22
}

# 3. No security group opens SSH to the internet (inline rules, standalone rules, VPC ingress rules).
deny contains msg if {
	some rc in changes
	rc.type == "aws_security_group"
	some rule in object.get(rc.change.after, "ingress", [])
	"0.0.0.0/0" in object.get(rule, "cidr_blocks", [])
	opens_ssh(rule.from_port, rule.to_port, rule.protocol)
	msg := sprintf("%s opens SSH (22) to 0.0.0.0/0", [rc.address])
}

deny contains msg if {
	some rc in changes
	rc.type == "aws_security_group_rule"
	rc.change.after.type == "ingress"
	"0.0.0.0/0" in object.get(rc.change.after, "cidr_blocks", [])
	opens_ssh(rc.change.after.from_port, rc.change.after.to_port, rc.change.after.protocol)
	msg := sprintf("%s opens SSH (22) to 0.0.0.0/0", [rc.address])
}

deny contains msg if {
	some rc in changes
	rc.type == "aws_vpc_security_group_ingress_rule"
	rc.change.after.cidr_ipv4 == "0.0.0.0/0"
	opens_ssh(object.get(rc.change.after, "from_port", 0), object.get(rc.change.after, "to_port", 65535), rc.change.after.ip_protocol)
	msg := sprintf("%s opens SSH (22) to 0.0.0.0/0", [rc.address])
}
