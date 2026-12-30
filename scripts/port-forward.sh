#!/usr/bin/env bash
# Forward Kafka (9092) and Neo4j (7474 HTTP, 7687 Bolt) to localhost.
# Keep this running while the producer and tests execute. Ctrl+C stops both.
set -euo pipefail

trap 'kill 0' EXIT

kubectl port-forward svc/kafka-service 9092:9092 &
kubectl port-forward svc/neo4j-service 7474:7474 7687:7687 &

wait
