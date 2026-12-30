#!/usr/bin/env bash
# Remove everything this project deployed. The cluster itself is left running.
# For a completely clean start, run `minikube delete` afterwards.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
K8S="$ROOT/k8s"

kubectl delete -f "$K8S/kafka-neo4j-connector.yaml" --ignore-not-found
[ -f "$K8S/neo4j-service.yaml" ] && kubectl delete -f "$K8S/neo4j-service.yaml" --ignore-not-found
helm uninstall my-neo4j-release 2>/dev/null || echo "Helm release my-neo4j-release not found."
kubectl delete -f "$K8S/kafka-setup.yaml" --ignore-not-found
kubectl delete -f "$K8S/zookeeper-setup.yaml" --ignore-not-found

# Neo4j data lives on a PersistentVolumeClaim that Helm does not remove.
kubectl delete pvc --all --ignore-not-found
echo "Done."
