# Architecture

## Data flow

1. The **producer** (Python, on the host) reads the March 2022 NYC yellow taxi Parquet file, keeps Bronx-to-Bronx trips and sends each one to Kafka as a JSON message on the `nyc_taxicab_data` topic.
2. **Kafka** stores the messages. A single broker coordinated by **ZooKeeper** is enough for local development.
3. **Kafka Connect**, running the Neo4j sink connector, consumes the topic from inside the cluster and runs a Cypher statement for every message.
4. **Neo4j** stores the result as a graph of `Location` nodes joined by `TRIP` relationships. The Graph Data Science plugin is installed for later analytics.

## Components and manifests

| Manifest | Kubernetes objects | Notes |
| --- | --- | --- |
| `k8s/zookeeper-setup.yaml` | Service `zookeeper-service`, Deployment `zookeeper-deployment` | Client port 2181, 1000m CPU and 1000Mi memory limit |
| `k8s/kafka-setup.yaml` | Service `kafka-service`, Deployment `kafka-deployment` | Ports 9092 and 29092, image `confluentinc/cp-kafka:7.3.3` |
| `k8s/neo4j-values.yaml` | Helm release `my-neo4j-release` | StatefulSet with a 2Gi data volume, GDS through `NEO4J_PLUGINS` |
| `k8s/kafka-neo4j-connector.yaml` | Deployment `kafka-neo4j-connector` | Course connector image, started with `/bin/sh ./init.sh` |
| `neo4j-service.yaml` (course-supplied) | Service `neo4j-service` | Selects the pod labelled `app: neo4j-standalone`, ports 7474 and 7687 |

The Neo4j Service finds its pod through the label `app: neo4j-standalone`, which the Helm chart sets from `neo4j.name`. That is why `neo4j.name` must be `neo4j-standalone`.

## Networking

Two different clients reach Kafka, so the broker has two listeners:

| Listener | Advertised address | Used by |
| --- | --- | --- |
| `PLAINTEXT` | `localhost:9092` | The producer on the host, through `kubectl port-forward svc/kafka-service 9092:9092` |
| `PLAINTEXT_INTERNAL` | `kafka-service:29092` | Kafka Connect inside the cluster |

Kafka tells every client to reconnect to the advertised address, which is why a client on the host must see Kafka at `localhost:9092`. A single listener could not serve both clients correctly.

Neo4j is reached the same two ways: the connector uses `bolt://neo4j-service:7687` inside the cluster, and the host uses a port forward on 7474 and 7687.

```
host                                   Minikube cluster
────                                   ────────────────
producer ──localhost:9092──(forward)──► kafka-service:9092
                                        kafka-service:29092 ◄── Kafka Connect
browser  ──localhost:7474──(forward)──► neo4j-service:7474            │
client   ──localhost:7687──(forward)──► neo4j-service:7687 ◄──────────┘
```

## Design decisions

- **`KAFKA_AUTO_CREATE_TOPICS_ENABLE=true`.** The topic is created on first use, so no separate setup step is needed.
- **`KAFKA_OFFSETS_TOPIC_REPLICATION_FACTOR=1`.** A single broker cannot hold more than one replica.
- **Readiness probe on port 29092.** Kafka counts as ready only when the listener that Kafka Connect uses is accepting connections.
- **`enableServiceLinks: false`.** Kubernetes would otherwise add environment variables such as `KAFKA_PORT` for the `kafka-service` Service. These can clash with settings the Confluent image reads.
- **Idempotent writes.** The sink uses `MERGE`, so replaying the same messages does not create duplicate nodes or relationships.
- **Sequential rollout.** Each component starts only after the one it depends on is ready, which avoids crash loops during startup.

## Failure and recovery

| Event | Effect | Recovery |
| --- | --- | --- |
| Pod crashes | Kubernetes restarts it | Automatic |
| Computer sleeps or Docker restarts | Minikube may stop | `minikube start`, then `kubectl get pods` |
| Port forward window closed | Producer and tests cannot connect | Run `scripts/port-forward.sh` again |
| Neo4j data needed afresh | Old data persists on the volume | `scripts/teardown.sh`, or `minikube delete` |
