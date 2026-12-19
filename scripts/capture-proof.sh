#!/usr/bin/env bash
# Capture proof for a phase: phase1 (local) or phase2 (cloud). Screenshots are taken headless with Playwright.
. "$(dirname "$0")/env.sh"
PHASE="${1:-phase1}"
cd "$ROOT"
R="$LOCAL/reports"
redact() { sed -E -e 's/[0-9]{12}/<account-id>/g' -e 's/(gh[opsu]_)[A-Za-z0-9]+/\1<redacted>/g' -e 's/AKIA[A-Z0-9]{16}/<access-key>/g' \
  -e "s/${OPERATOR_IP:-__none__}/<operator-ip>/g"; }
shoot() { (cd scripts/proof && PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1 node shoot.mjs "$1"); }
REPO="$GITHUB_OWNER/$GITHUB_REPO"

if [ "$PHASE" = phase1 ]; then
  export KUBECONFIG="$(winpath "$KUBECONFIG_LOCAL")"
  P=proof/phase1-local; mkdir -p $P/tests $P/logs $P/screenshots
  for t in go-test python-test terraform-test tflint conftest helm-lint ansible-check summary; do
    [ -f "$R/$t.txt" ] && redact < "$R/$t.txt" > "$P/tests/$t.txt"
  done
  B="$R/burst-local"
  { cat "$B/summary.txt"; echo; echo "== jobs (name, conclusion, started, completed)"; cat "$B/actions-jobs.tsv"; echo; echo "== recent runs"; cat "$B/actions-runs.txt"; } | redact > $P/logs/actions-runs.txt
  { echo "== runner pods sampled every 5 s (elapsed_s,runner_pods,desired_runners,run_status)"; cat "$B/scale.csv"; echo; echo "== arc-runners events"; cat "$B/pod-events.txt"; } > $P/logs/runner-pods.txt
  cp "$B/listener.log" $P/logs/arc-listener.log
  redact < "$R/conftest-blocked.txt" > $P/logs/conftest-blocked.txt
  redact < "$R/ansible-run.txt" > $P/logs/ansible-run.txt
  { echo "== terraform plan (infra/github)"; cat "$R/github-plan.txt"; echo; echo "== apply"; cat "$R/github-apply.txt"; echo; echo "== plan after apply (drift check)"; cat "$R/github-drift.txt"; } | redact > $P/logs/github-plan.txt
  git log --reverse --format='%h %ad %s' --date=iso -- platformctl > $P/logs/tdd-history.txt
  { echo "\$ k3s kubectl get nodes -o wide"; MSYS_NO_PATHCONV=1 docker exec ecrp-onprem k3s kubectl get nodes -o wide
    echo; echo "\$ k3s kubectl -n sample-app get pods,svc -o wide"; MSYS_NO_PATHCONV=1 docker exec ecrp-onprem k3s kubectl -n sample-app get pods,svc -o wide
    echo; echo "\$ curl kind (EKS stand-in) http://127.0.0.1:30080/"; curl -s http://127.0.0.1:30080/; echo
    echo "\$ curl k3s on-prem stand-in http://127.0.0.1:30081/"; curl -s http://127.0.0.1:30081/; echo
    echo; echo "\$ kubectl -n argocd get applications"; kubectl -n argocd get applications; } > $P/logs/k3s-nodes.txt
  kubectl -n kafka port-forward svc/ecrp-bridge-service 18080:8080 >/dev/null 2>&1 & PF=$!; sleep 4
  { echo "\$ kafka-console-consumer --topic build-events --from-beginning (last 25)"
    MSYS_NO_PATHCONV=1 kubectl -n kafka exec ecrp-dual-0 -- /opt/kafka/bin/kafka-console-consumer.sh --bootstrap-server localhost:9092 \
      --topic build-events --from-beginning --timeout-ms 10000 2>/dev/null | tail -25
    echo; echo "\$ platformctl stats"; KAFKA_BRIDGE_URL=http://127.0.0.1:18080 "$LOCAL/platformctl.exe" stats
    echo; echo "\$ platformctl runners status"; GITHUB_TOKEN="$(gh auth token)" "$LOCAL/platformctl.exe" runners status --owner "$GITHUB_OWNER" --repo "$GITHUB_REPO"
    echo; echo "\$ platformctl new-repo-config --repo payments-api --team payments --max-runners 4 --checks ci,lint"
    "$LOCAL/platformctl.exe" new-repo-config --repo payments-api --team payments --max-runners 4 --checks ci,lint; } > $P/logs/kafka-events.txt 2>&1
  kill $PF 2>/dev/null || true
  { echo "\$ helm list -A"; helm list -A; echo; echo "\$ kubectl get pods -A"; kubectl get pods -A; } > $P/logs/helm-status.txt
  AUTH="admin:$(cat "$LOCAL/artifactory-password")"
  { echo "\$ GET /artifactory/api/repositories"; curl -s -u "$AUTH" http://127.0.0.1:30082/artifactory/api/repositories
    echo; echo "\$ GET docker-local sample-app tags"; curl -s -u "$AUTH" http://127.0.0.1:30082/artifactory/api/docker/docker-local/v2/sample-app/tags/list
    echo; echo "\$ GET generic-local sample-app tarballs"; curl -s -u "$AUTH" "http://127.0.0.1:30082/artifactory/api/storage/generic-local/sample-app?list&deep=1"; } > $P/logs/artifactory.txt
  { echo "\$ kubectl -n arc-runners logs (runner-health CronJob, last runs)"
    for j in $(kubectl -n arc-runners get jobs -o name | grep runner-health | tail -3); do kubectl -n arc-runners logs "$j" 2>/dev/null; done; } > $P/logs/runner-health.txt
  # alerting.txt is captured while the alert fires, right after the headline burst; keep that copy.
  [ -f $P/logs/alerting.txt ] || { echo "\$ GET alertmanager /api/v2/alerts"; curl -s http://127.0.0.1:30093/api/v2/alerts
    echo; echo "\$ Prometheus rule state"; curl -s 'http://127.0.0.1:30090/api/v1/rules?type=alert'
    echo; echo "\$ kubectl -n monitoring logs deploy/oncall-webhook (pages received)"; kubectl -n monitoring logs deploy/oncall-webhook; } > $P/logs/alerting.txt
  RUN=$(cat "$B/run-id.txt"); CI_RUN=$(gh run list -R "$REPO" -w ci.yml -b main -L 1 --json databaseId -q '.[0].databaseId')
  BLOCK_RUN=$(gh run list -R "$REPO" -w infra-plan.yml -b demo/noncompliant -L 1 --json databaseId -q '.[0].databaseId')
  gh run view "$BLOCK_RUN" -R "$REPO" --log-failed 2>/dev/null | grep -E 'FAIL|tests,' | sed 's/^.*Z //' >> $P/logs/conftest-blocked.txt || true
  START=$(( $(date -d "$(head -1 "$B/actions-jobs.tsv" | cut -f3)" +%s) - 180 ))000; END=$(( $(date +%s) ))000
  cat > "$LOCAL/shots.json" <<JSON
[
 {"url":"http://127.0.0.1:30082/ui/login/","file":"../../$P/screenshots/03-artifactory.png","login":{"user":"admin","pass":"$(cat "$LOCAL/artifactory-password")"},"after":"http://127.0.0.1:30082/ui/repos/tree/General/docker-local/sample-app","delay":9000},
 {"url":"https://github.com/$REPO/actions/runs/$RUN","file":"../../$P/screenshots/01-actions-burst.png","full":true,"delay":5000},
 {"url":"http://127.0.0.1:30030/d/ci-runners/ci-runners?orgId=1&from=$START&to=$END&kiosk","file":"../../$P/screenshots/02-grafana-scale.png","delay":9000},
 {"url":"http://127.0.0.1:30443/applications?view=tree","file":"../../$P/screenshots/04-argocd.png","delay":7000},
 {"url":"https://github.com/$REPO/actions/runs/$CI_RUN","file":"../../$P/screenshots/05-ci.png","delay":5000},
 {"url":"https://github.com/$REPO/actions/runs/$BLOCK_RUN","file":"../../$P/screenshots/06-conftest-blocked.png","delay":5000},
 {"url":"http://127.0.0.1:30443/applications/argocd/sample-app-k3s-onprem?view=tree","file":"../../$P/screenshots/07-argocd-k3s-app.png","delay":7000}
]
JSON
  shoot "$(winpath "$LOCAL/shots.json")"
  rm -f "$LOCAL/shots.json"
fi
if [ "$PHASE" = phase2 ]; then
  export KUBECONFIG="$(winpath "$KUBECONFIG_EKS")"
  OPERATOR_IP="$(cat "$LOCAL/operator-ip")"
  P=proof/phase2-cloud; mkdir -p $P/tests $P/logs $P/screenshots
  OUT="$(winpath "$LOCAL/tf-outputs.json")"
  o() { python -c "import json;print(json.load(open('$OUT'))['$1']['value']$2)" | tr -d '\r'; }
  B="$R/burst-cloud"
  { cat "$B/summary.txt"; echo; echo "== jobs"; cat "$B/actions-jobs.tsv"; echo; echo "== recent runs"; cat "$B/actions-runs.txt"; } | redact > $P/tests/cloud-burst.txt
  { echo "== runner pods sampled every 5 s (elapsed_s,runner_pods,desired_runners,run_status)"; cat "$B/scale.csv"
    echo; echo "== arc-runners events"; cat "$B/pod-events.txt"
    echo; echo "== nodes now"; kubectl get nodes -L role,node.kubernetes.io/instance-type
    echo; echo "== cluster-autoscaler: runner node group scale-up/down"; kubectl -n kube-system logs deploy/cluster-autoscaler-aws-cluster-autoscaler --tail=3000 2>/dev/null | grep -iE 'scale-up|scale up|ScaleUp|scale_down|Scale-down|removing node|Final scale-up plan' | tail -25
  } | redact > $P/logs/cloud-runner-pods.txt
  EKS_URL="http://$(kubectl -n sample-app get svc sample-app -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')"
  K3S_URL="http://$(o k3s_public_ip ""):30080"
  { echo "\$ curl EKS (LoadBalancer)"; curl -s -m 10 "$EKS_URL/"; echo; echo "\$ curl k3s host on EC2 (NodePort)"; curl -s -m 10 "$K3S_URL/"; echo
    echo; echo "\$ kubectl -n argocd get applications"; kubectl -n argocd get applications
    echo; echo "\$ kubectl -n argocd get secret -l argocd.argoproj.io/secret-type=cluster"; kubectl -n argocd get secret -l argocd.argoproj.io/secret-type=cluster
  } | redact | sed -E 's/[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+:30080/<k3s-public-ip>:30080/g' > $P/tests/cloud-smoke.txt
  redact < "$R/cloud-ansible-run.txt" > $P/logs/cloud-ansible-run.txt
  kubectl -n kafka port-forward svc/ecrp-bridge-service 18080:8080 >/dev/null 2>&1 & PF1=$!
  kubectl -n artifactory port-forward svc/artifactory 18082:8082 >/dev/null 2>&1 & PF2=$!
  kubectl -n monitoring port-forward svc/monitoring-grafana 13000:80 >/dev/null 2>&1 & PF3=$!
  kubectl -n argocd port-forward svc/argocd-server 18443:80 >/dev/null 2>&1 & PF4=$!
  trap 'kill $PF1 $PF2 $PF3 $PF4 2>/dev/null' EXIT
  sleep 6
  { echo "\$ platformctl stats (Kafka on EKS through the Strimzi bridge)"; KAFKA_BRIDGE_URL=http://127.0.0.1:18080 "$LOCAL/platformctl.exe" stats
    echo; echo "\$ last build events"; MSYS_NO_PATHCONV=1 kubectl -n kafka exec ecrp-dual-0 -- /opt/kafka/bin/kafka-console-consumer.sh --bootstrap-server localhost:9092 --topic build-events --from-beginning --timeout-ms 10000 2>/dev/null | tail -8
  } > $P/logs/cloud-kafka-events.txt 2>&1
  AUTH="admin:$(cat "$LOCAL/artifactory-password")"
  { echo "\$ Artifactory on EKS: sample-app tags"; curl -s -u "$AUTH" http://127.0.0.1:18082/artifactory/api/docker/docker-local/v2/sample-app/tags/list
    echo; echo "\$ generic-local"; curl -s -u "$AUTH" "http://127.0.0.1:18082/artifactory/api/storage/generic-local/sample-app?list&deep=1"
    echo; echo "\$ ECR mirror (aws ecr describe-images)"; aws ecr describe-images --region "$AWS_REGION" --repository-name eks-ci-runner-platform/sample-app --query 'imageDetails[].[imageTags[0],imagePushedAt,imageSizeInBytes]' --output text
    echo; echo "\$ S3 build cache"; aws s3 ls "s3://$(o cache_bucket "")/" --region "$AWS_REGION"
  } 2>&1 | redact > $P/logs/cloud-artifacts.txt
  { echo "== terraform outputs"; python -c "import json;d=json.load(open('$OUT'));[print(k,'=',v['value']) for k,v in d.items()]"
    echo; echo "== EKS"; aws eks describe-cluster --name "$(o cluster_name "")" --region "$AWS_REGION" --query 'cluster.[name,version,status,platformVersion]' --output text
    aws eks list-nodegroups --cluster-name "$(o cluster_name "")" --region "$AWS_REGION" --output text
    for ng in system runners; do aws eks describe-nodegroup --cluster-name "$(o cluster_name "")" --nodegroup-name $ng --region "$AWS_REGION" --query 'nodegroup.[nodegroupName,instanceTypes[0],scalingConfig.minSize,scalingConfig.maxSize,scalingConfig.desiredSize,status]' --output text; done
    echo; echo "== EC2 instances tagged Project=$PROJECT"; aws ec2 describe-instances --region "$AWS_REGION" --filters "Name=tag:Project,Values=$PROJECT" "Name=instance-state-name,Values=running" --query 'Reservations[].Instances[].[InstanceId,InstanceType,Tags[?Key==`Name`]|[0].Value,MetadataOptions.HttpTokens,KeyName]' --output text
    echo; echo "== ECR"; aws ecr describe-repositories --region "$AWS_REGION" --query "repositories[?starts_with(repositoryName,'$PROJECT/')].repositoryName" --output text
    echo; echo "== IAM roles (IRSA)"; aws iam list-roles --query "Roles[?starts_with(RoleName,'$PROJECT')].RoleName" --output text
    echo; echo "== VPC"; aws ec2 describe-vpcs --region "$AWS_REGION" --filters "Name=tag:Project,Values=$PROJECT" --query 'Vpcs[].[VpcId,CidrBlock]' --output text
    echo; echo "== NAT gateways (expected none)"; aws ec2 describe-nat-gateways --region "$AWS_REGION" --filter "Name=tag:Project,Values=$PROJECT" --query 'NatGateways[].NatGatewayId' --output text
    echo; echo "== load balancers"; kubectl get svc -A --field-selector spec.type=LoadBalancer
    echo; echo "== helm releases"; helm list -A
    echo; echo "== pods"; kubectl get pods -A -o wide
  } 2>&1 | redact > $P/resources.txt
  RUN=$(cat "$B/run-id.txt")
  START=$(( $(date -d "$(head -1 "$B/actions-jobs.tsv" | cut -f3)" +%s) - 300 ))000; END=$(date +%s)000
  cat > "$LOCAL/shots.json" <<JSON
[
 {"url":"https://github.com/$REPO/actions/runs/$RUN","file":"../../$P/screenshots/01-cloud-actions-burst.png","full":true,"delay":5000},
 {"url":"http://127.0.0.1:13000/d/ci-runners/ci-runners?orgId=1&from=$START&to=$END&kiosk","file":"../../$P/screenshots/02-cloud-grafana-scale.png","delay":9000},
 {"url":"http://127.0.0.1:18443/applications","file":"../../$P/screenshots/03-cloud-argocd.png","delay":7000},
 {"url":"http://127.0.0.1:18082/ui/login/","file":"../../$P/screenshots/04-cloud-artifactory.png","login":{"user":"admin","pass":"$(cat "$LOCAL/artifactory-password")"},"after":"http://127.0.0.1:18082/ui/repos/tree/General/docker-local/sample-app","delay":9000}
]
JSON
  shoot "$(winpath "$LOCAL/shots.json")" || true
  rm -f "$LOCAL/shots.json"
fi
log "proof captured for $PHASE"
