#!/usr/bin/env bash
# Output redacts the account id. Exit non-zero if anything billable tagged Project=eks-ci-runner-platform remains, or a self-hosted runner is still registered.
. "$(dirname "$0")/env.sh"
exec > >(sed -E 's/[0-9]{12}/<account-id>/g') 2>&1
fail=0
echo "== tagging API: resources tagged Project=$PROJECT in $AWS_REGION"
arns=$(aws resourcegroupstaggingapi get-resources --region "$AWS_REGION" --tag-filters "Key=Project,Values=$PROJECT" \
  --query 'ResourceTagMappingList[].ResourceARN' --output text | tr '\t' '\n' | sed '/^$/d')
for a in $arns; do
  # The index lags; confirm each hit with a direct describe before failing.
  case "$a" in
    *:eks:*:cluster/*) aws eks describe-cluster --name "${a##*/}" --region "$AWS_REGION" >/dev/null 2>&1 && { echo "LIVE $a"; fail=1; } || echo "stale index entry: $a";;
    *:ec2:*:instance/*) st=$(aws ec2 describe-instances --instance-ids "${a##*/}" --region "$AWS_REGION" --query 'Reservations[].Instances[].State.Name' --output text 2>/dev/null)
       [ -n "$st" ] && [ "$st" != terminated ] && { echo "LIVE $a ($st)"; fail=1; } || echo "stale index entry: $a ($st)";;
    *:ec2:*:volume/*) aws ec2 describe-volumes --volume-ids "${a##*/}" --region "$AWS_REGION" >/dev/null 2>&1 && { echo "LIVE $a"; fail=1; } || echo "stale index entry: $a";;
    *:ec2:*:security-group-rule/*) aws ec2 describe-security-group-rules --security-group-rule-ids "${a##*/}" --region "$AWS_REGION" >/dev/null 2>&1 && { echo "LIVE $a"; fail=1; } || echo "stale index entry: $a";;
    *:ec2:*:security-group/*) aws ec2 describe-security-groups --group-ids "${a##*/}" --region "$AWS_REGION" >/dev/null 2>&1 && { echo "LIVE $a"; fail=1; } || echo "stale index entry: $a";;
    *) echo "unconfirmed $a"; fail=1;;
  esac
done
[ -z "$arns" ] && echo "none"
chk() { local what="$1"; shift; local n; n=$("$@" 2>/dev/null | sed '/^None$/d;/^$/d' | wc -l); echo "$what: $n"; [ "$n" -eq 0 ] || fail=1; }
chk "EKS clusters named $PROJECT" aws eks list-clusters --region "$AWS_REGION" --query "clusters[?@=='$PROJECT']" --output text
chk "EC2 instances tagged (not terminated)" aws ec2 describe-instances --region "$AWS_REGION" --filters "Name=tag:Project,Values=$PROJECT" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query 'Reservations[].Instances[].InstanceId' --output text
chk "EBS volumes tagged" aws ec2 describe-volumes --region "$AWS_REGION" --filters "Name=tag:Project,Values=$PROJECT" --query 'Volumes[].VolumeId' --output text
chk "load balancers in the project VPC" bash -c "for v in \$(aws ec2 describe-vpcs --region $AWS_REGION --filters Name=tag:Project,Values=$PROJECT --query 'Vpcs[].VpcId' --output text); do aws elb describe-load-balancers --region $AWS_REGION --query \"LoadBalancerDescriptions[?VPCId=='\$v'].LoadBalancerName\" --output text; aws elbv2 describe-load-balancers --region $AWS_REGION --query \"LoadBalancers[?VpcId=='\$v'].LoadBalancerName\" --output text; done"
chk "ECR repositories $PROJECT/*" aws ecr describe-repositories --region "$AWS_REGION" --query "repositories[?starts_with(repositoryName,'$PROJECT/')].repositoryName" --output text
chk "S3 buckets $PROJECT-*" aws s3api list-buckets --query "Buckets[?starts_with(Name,'$PROJECT-')].Name" --output text
chk "VPCs tagged" aws ec2 describe-vpcs --region "$AWS_REGION" --filters "Name=tag:Project,Values=$PROJECT" --query 'Vpcs[].VpcId' --output text
chk "NAT gateways in tagged VPCs" aws ec2 describe-nat-gateways --region "$AWS_REGION" --filter "Name=tag:Project,Values=$PROJECT" "Name=state,Values=pending,available" --query 'NatGateways[].NatGatewayId' --output text
chk "self-hosted runners on GitHub" gh api "repos/$GITHUB_OWNER/$GITHUB_REPO/actions/runners" -q '.runners[].name'
if [ "$fail" -eq 0 ]; then echo "RESULT: nothing billable remains"; else echo "RESULT: resources remain"; fi
exit $fail
