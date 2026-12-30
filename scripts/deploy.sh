#!/usr/bin/env bash
# Deploy ZooKeeper, Kafka, Neo4j (Helm) and the Kafka-Neo4j sink connector,
# waiting for each component to become ready before starting the next one.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
K8S="$ROOT/k8s"
RELEASE="my-neo4j-release"
TIMEOUT="600s"

for tool in kubectl helm; do
  command -v "$tool" >/dev/null || { echo "Missing required tool: $tool" >&2; exit 1; }
done

if [ ! -f "$K8S/neo4j-service.yaml" ]; then
  echo "Missing $K8S/neo4j-service.yaml (course-supplied file, see README: Files not included)." >&2
  exit 1
fi

kubectl get nodes >/dev/null 2>&1 || {
  echo "Cannot reach the cluster. Start it first: minikube start --driver=docker" >&2
  exit 1
}

echo "==> ZooKeeper"
kubectl apply -f "$K8S/zookeeper-setup.yaml"
kubectl rollout status deployment/zookeeper-deployment --timeout="$TIMEOUT"

echo "==> Kafka"
kubectl apply -f "$K8S/kafka-setup.yaml"
kubectl rollout status deployment/kafka-deployment --timeout="$TIMEOUT"

echo "==> Neo4j"
helm repo add neo4j https://helm.neo4j.com/neo4j --force-update >/dev/null
helm repo update >/dev/null
if helm status "$RELEASE" >/dev/null 2>&1; then
  echo "Helm release $RELEASE already exists, skipping install."
else
  helm install "$RELEASE" neo4j/neo4j -f "$K8S/neo4j-values.yaml"
fi
kubectl apply -f "$K8S/neo4j-service.yaml"
kubectl rollout status statefulset/"$RELEASE" --timeout="$TIMEOUT"

echo "==> Kafka-Neo4j connector"
kubectl apply -f "$K8S/kafka-neo4j-connector.yaml"
kubectl rollout status deployment/kafka-neo4j-connector --timeout="$TIMEOUT"

echo "==> Waiting for the sink connector to report that its tasks are running"
for _ in $(seq 1 60); do
  if kubectl logs deployment/kafka-neo4j-connector 2>/dev/null | grep -q "tasks are running"; then
    echo "Connector is ready."
    kubectl get pods
    exit 0
  fi
  sleep 5
done

echo "The connector did not report ready within 5 minutes. Inspect it with:" >&2
echo "  kubectl logs deployment/kafka-neo4j-connector" >&2
exit 1
