#!/usr/bin/env bash
# Phase 3: remove everything this project created in AWS. Idempotent; safe to re-run.
. "$(dirname "$0")/env.sh"
cd "$ROOT"
if [ -f "$LOCAL/tf-outputs.json" ] && [ -s "$KUBECONFIG_EKS" ]; then
  export KUBECONFIG="$(winpath "$KUBECONFIG_EKS")"
  if kubectl version --request-timeout=15s >/dev/null 2>&1; then
    log "deregister the runner scale set (no runner stays registered on GitHub)"
    helm uninstall eks-ephemeral -n arc-runners --wait --timeout 5m 2>/dev/null || true
    helm uninstall arc -n arc-systems --wait 2>/dev/null || true
    log "delete Argo CD applications and LoadBalancer services"
    kubectl -n argocd delete applicationset --all --wait=true --timeout=3m 2>/dev/null || true
    kubectl -n argocd delete application --all --wait=true --timeout=3m 2>/dev/null || true
    kubectl delete svc -A --field-selector spec.type=LoadBalancer --wait=true --timeout=5m 2>/dev/null || true
    helm uninstall cluster-autoscaler -n kube-system 2>/dev/null || true
  fi
fi
OUT="$LOCAL/tf-outputs.json"
if [ -f "$OUT" ]; then
  B=$(python -c "import json;print(json.load(open('$(winpath "$OUT")'))['cache_bucket']['value'])" | tr -d '\r')
  log "empty s3://$B"; aws s3 rm "s3://$B" --recursive --region "$AWS_REGION" >/dev/null 2>&1 || true
fi
# Fallback: load balancers the cloud controller created for this cluster can outlive their Service and block the VPC.
for lb in $(aws elb describe-load-balancers --region "$AWS_REGION" --query 'LoadBalancerDescriptions[].LoadBalancerName' --output text 2>/dev/null); do
  if aws elb describe-tags --region "$AWS_REGION" --load-balancer-names "$lb" --query 'TagDescriptions[0].Tags[].Key' --output text | grep -q "kubernetes.io/cluster/$PROJECT"; then
    log "deleting leftover load balancer $lb"; aws elb delete-load-balancer --region "$AWS_REGION" --load-balancer-name "$lb"
  fi
done
sleep 30
for sg in $(aws ec2 describe-security-groups --region "$AWS_REGION" --filters "Name=tag-key,Values=kubernetes.io/cluster/$PROJECT" "Name=group-name,Values=k8s-elb-*" --query 'SecurityGroups[].GroupId' --output text 2>/dev/null); do
  log "deleting leftover security group $sg"; aws ec2 delete-security-group --region "$AWS_REGION" --group-id "$sg" || true
done
log "terraform destroy infra/live"
OPIP="$(cat "$LOCAL/operator-ip" 2>/dev/null || echo 127.0.0.1)"
(cd infra/live && terraform init -input=false >/dev/null && terraform destroy -input=false -auto-approve -var "operator_cidr=$OPIP/32")
# GitHub: remove any self-hosted runner left registered.
for id in $(gh api "repos/$GITHUB_OWNER/$GITHUB_REPO/actions/runners" -q '.runners[].id'); do
  gh api -X DELETE "repos/$GITHUB_OWNER/$GITHUB_REPO/actions/runners/$id" || true
done
log "destroy complete"
