#!/usr/bin/env bash
# Phase 2: create the AWS showcase from infra/live and install the platform on EKS and the k3s host.
. "$(dirname "$0")/env.sh"
cd "$ROOT"
aws sts get-caller-identity --profile "$AWS_PROFILE" --query Arn --output text >/dev/null
OPERATOR_IP="$(curl -fsS https://checkip.amazonaws.com | tr -d '\r\n')"; echo "$OPERATOR_IP" > "$LOCAL/operator-ip"
if ! grep -q '^Cloud window start: 20' PROGRESS.md; then
  sed -i "s/^Cloud window start: .*/Cloud window start: $(date -u +%FT%TZ)/" PROGRESS.md
fi
log "terraform apply infra/live"
(cd infra/live && terraform init -input=false >/dev/null \
  && terraform plan -input=false -var "operator_cidr=$OPERATOR_IP/32" -out=tfplan >/dev/null && terraform show -json tfplan > plan.json)
log "Conftest gate on the live plan"
bash scripts/conftest.sh test --no-color -p policies/terraform --namespace terraform infra/live/plan.json | tee "$LOCAL/reports/cloud-conftest.txt"
(cd infra/live && terraform apply -input=false tfplan && terraform output -json > "$(winpath "$LOCAL/tf-outputs.json")")
OUT="$(winpath "$LOCAL/tf-outputs.json")"
o() { python -c "import json;v=json.load(open('$OUT'))['$1']['value'];print(v$2)" | tr -d '\r'; }
CLUSTER=$(o cluster_name ""); ECR_RUNNER=$(o ecr_repositories "['ecrp-runner']")
aws eks update-kubeconfig --name "$CLUSTER" --region "$AWS_REGION" --kubeconfig "$(winpath "$KUBECONFIG_EKS")" >/dev/null
export KUBECONFIG="$(winpath "$KUBECONFIG_EKS")"
kubectl wait node --all --for=condition=Ready --timeout=10m

log "runner image to ECR"
export DOCKER_CONFIG="$(winpath "$LOCAL/docker")"; mkdir -p "$LOCAL/docker"; [ -f "$LOCAL/docker/config.json" ] || echo '{}' > "$LOCAL/docker/config.json"
aws ecr get-login-password --region "$AWS_REGION" | docker login "${ECR_RUNNER%%/*}" -u AWS --password-stdin >/dev/null
docker image inspect ecrp-runner:2.339.1 >/dev/null 2>&1 || docker build -t ecrp-runner:2.339.1 --label project=ecrp platform/arc/runner
docker tag ecrp-runner:2.339.1 "$ECR_RUNNER:2.339.1" && docker push -q "$ECR_RUNNER:2.339.1"
docker rmi "$ECR_RUNNER:2.339.1" >/dev/null

log "cluster-autoscaler"
helm upgrade --install --wait cluster-autoscaler cluster-autoscaler --repo https://kubernetes.github.io/autoscaler --version 9.61.0 \
  -n kube-system -f platform/autoscaler-values.yaml \
  --set "rbac.serviceAccount.annotations.eks\.amazonaws\.com/role-arn=$(o autoscaler_role_arn "")"

bash scripts/platform-up.sh cloud
kubectl apply -f platform/artifactory/cloud-lb.yaml >/dev/null
for i in $(seq 1 60); do LB=$(kubectl -n artifactory get svc artifactory-internal -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'); [ -n "$LB" ] && break; sleep 10; done
echo "$LB" > "$LOCAL/artifactory-lb"

log "Ansible over SSM on the k3s host"
cat > "$LOCAL/inventory-cloud.yml" <<YAML
all:
  children:
    k3s:
      hosts:
        k3s-onprem:
          ansible_connection: amazon.aws.aws_ssm
          ansible_aws_ssm_instance_id: $(o k3s_instance_id "")
          ansible_aws_ssm_region: $AWS_REGION
          ansible_aws_ssm_bucket_name: $(o cache_bucket "")
          ansible_become: true
          patch_reboot: false
          k3s_registry_name: $LB:8082
          k3s_registry_endpoint: http://$LB:8082
          k3s_access_file: /local/k3s-argocd.json
YAML
printf 'k3s_registry_password: "%s"\n' "$(cat "$LOCAL/artifactory-password")" > "$LOCAL/ansible-secrets.yml"
aws ssm wait instance-information-available 2>/dev/null || sleep 30
bash scripts/ansible.sh /local/inventory-cloud.yml site.yml --check -e @/local/ansible-secrets.yml > "$LOCAL/reports/cloud-ansible-check.txt" 2>&1 || true
bash scripts/ansible.sh /local/inventory-cloud.yml site.yml -e @/local/ansible-secrets.yml | tee "$LOCAL/reports/cloud-ansible-run.txt"
bash scripts/argocd-clusters.sh cloud
bash scripts/seed.sh cloud
log "cloud showcase deployed"
