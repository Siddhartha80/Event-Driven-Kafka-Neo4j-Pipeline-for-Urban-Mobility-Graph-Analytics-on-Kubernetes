# Event-Driven Kafka-Neo4j Pipeline for Urban Mobility Graph Analytics on Kubernetes

Streaming pipeline that sends NYC taxi trips (March 2022, Bronx) from a Python producer through Kafka and Kafka Connect into a Neo4j graph. Everything runs on Kubernetes (Minikube) from declarative YAML and a Helm chart, so the whole stack can be created, tested and destroyed with a few commands.

Built for **CSE 511: Data Processing at Scale** (Arizona State University).

## Architecture

```mermaid
flowchart LR
    P["Python producer<br/>(host)"] -- "localhost:9092<br/>port-forward" --> K
    subgraph M["Minikube cluster"]
        Z["ZooKeeper<br/>zookeeper-service:2181"] --- K["Kafka broker<br/>kafka-service:9092 / 29092"]
        K -- "topic nyc_taxicab_data<br/>kafka-service:29092" --> C["Kafka Connect<br/>Neo4j sink"]
        C -- "bolt://neo4j-service:7687" --> N[("Neo4j + GDS<br/>Helm release<br/>my-neo4j-release")]
    end
    N -- "7474 / 7687<br/>port-forward" --> U["Browser / Python client"]
```

| Component | Role | In-cluster address |
| --- | --- | --- |
| ZooKeeper | Coordinates the Kafka broker | `zookeeper-service:2181` |
| Kafka | Ingests trip events from the producer | `kafka-service:9092` (host), `kafka-service:29092` (cluster) |
| Kafka Connect + Neo4j sink | Consumes `nyc_taxicab_data` and writes to Neo4j | runs in `kafka-neo4j-connector` |
| Neo4j (Helm) + Graph Data Science | Stores the trip graph for analytics | `neo4j-service:7474` (HTTP), `neo4j-service:7687` (Bolt) |

More detail is in [docs/architecture.md](docs/architecture.md).

## Data and graph model

The producer reads the NYC TLC yellow taxi file for March 2022, keeps trips that start and end in the Bronx with `trip_distance > 0.1` and `fare_amount > 2.5`, and publishes one JSON message per trip:

```json
{"trip_distance": 1.5, "PULocationID": 3, "DOLocationID": 20, "fare_amount": 8.0}
```

The sink connector turns each message into graph structure:

```cypher
MERGE (p:Location {name: toInteger(event.PULocationID)})
MERGE (d:Location {name: toInteger(event.DOLocationID)})
MERGE (p)-[:TRIP {distance: toFloat(event.trip_distance), fare: toFloat(event.fare_amount)}]->(d)
```

Taxi zones become `Location` nodes, and trips become `TRIP` relationships carrying distance and fare. Because the sink uses `MERGE`, identical trips are stored once, so the relationship count can be lower than the message count.

## Repository layout

```
.
├── k8s/
│   ├── zookeeper-setup.yaml         # ZooKeeper Deployment + Service
│   ├── kafka-setup.yaml             # Kafka Deployment + Service
│   ├── neo4j-values.yaml            # Helm values: Neo4j + Graph Data Science
│   └── kafka-neo4j-connector.yaml   # Kafka Connect Neo4j sink Deployment
├── scripts/
│   ├── deploy.sh                    # Deploys the whole stack in order and waits for readiness
│   ├── port-forward.sh              # Opens the Kafka and Neo4j port forwards
│   └── teardown.sh                  # Removes everything this project created
├── docs/
│   ├── architecture.md              # Data flow, networking and design decisions
│   ├── setup-windows-wsl2.md        # Installing the toolchain on Windows with WSL2
│   └── troubleshooting.md           # Problems seen in practice and their fixes
└── README.md
```

### Files not included

Some files were supplied by the course and are not mine to republish. To run the full pipeline you need these from the course starter pack:

| File | Purpose |
| --- | --- |
| `neo4j-service.yaml` | Cluster Service for Neo4j (`neo4j-service`). Put it in `k8s/`. |
| `data_producer.py` | Reads the Parquet file and publishes trips to Kafka. |
| `tester.py` | Checks the deployment and the data flow end to end. |
| `yellow_tripdata_2022-03.parquet` | Public NYC TLC data, downloaded below. |

The Parquet file is large and is ignored by git.

## Prerequisites

- Docker (Docker Desktop with WSL2 integration on Windows)
- [Minikube](https://minikube.sigs.k8s.io/), `kubectl` and [Helm](https://helm.sh/)
- Python 3 with `confluent-kafka`, `pyarrow`, `pandas` and `neo4j`
- About 6 GB of memory available to Minikube

Windows users can follow [docs/setup-windows-wsl2.md](docs/setup-windows-wsl2.md).

## Quick start

```bash
# 1. Start a cluster
minikube start --driver=docker --cpus=4 --memory=6144 --disk-size=30g

# 2. Deploy ZooKeeper, Kafka, Neo4j and the connector
#    (requires neo4j-service.yaml in k8s/, see "Files not included")
./scripts/deploy.sh

# 3. Forward Kafka and Neo4j to localhost (leave this terminal open)
./scripts/port-forward.sh
```

In a second terminal, prepare Python and the data, then send the trips:

```bash
python3 -m venv .venv && source .venv/bin/activate
python3 -m pip install confluent-kafka pyarrow pandas neo4j
curl -LO https://d37ci6vzurychx.cloudfront.net/trip-data/yellow_tripdata_2022-03.parquet

python3 data_producer.py     # wait for "all done"
```

The producer waits 0.25 seconds after each message, so a full run takes a while. Once it prints `all done`, give the sink a short time to catch up, then run `python3 tester.py`.

### Manual deployment

`scripts/deploy.sh` runs these steps in order:

```bash
kubectl apply -f k8s/zookeeper-setup.yaml
kubectl rollout status deployment/zookeeper-deployment --timeout=600s

kubectl apply -f k8s/kafka-setup.yaml
kubectl rollout status deployment/kafka-deployment --timeout=600s

helm repo add neo4j https://helm.neo4j.com/neo4j
helm repo update
helm install my-neo4j-release neo4j/neo4j -f k8s/neo4j-values.yaml
kubectl apply -f k8s/neo4j-service.yaml
kubectl rollout status statefulset/my-neo4j-release --timeout=600s

kubectl apply -f k8s/kafka-neo4j-connector.yaml
kubectl rollout status deployment/kafka-neo4j-connector --timeout=600s
kubectl logs -f deployment/kafka-neo4j-connector   # wait for: "Neo4j sink connector and tasks are running."
```

## Verifying the pipeline

Open Neo4j Browser at <http://localhost:7474> (user `neo4j`, password `processingpipeline`) and run:

```cypher
MATCH (n:Location) RETURN count(n) AS locations;
MATCH ()-[t:TRIP]->() RETURN count(t) AS trips;
MATCH (a:Location)-[t:TRIP]->(b:Location)
RETURN a.name AS pickup, b.name AS dropoff, t.distance, t.fare LIMIT 10;
```

Check that the Graph Data Science plugin loaded:

```bash
kubectl exec my-neo4j-release-0 -- cypher-shell -u neo4j -p processingpipeline "RETURN gds.version();"
```

To read the raw events from Kafka:

```bash
kubectl exec deployment/kafka-deployment -- kafka-console-consumer \
  --bootstrap-server localhost:9092 --topic nyc_taxicab_data --from-beginning --max-messages 5
```

## Design notes

- **Two Kafka listeners.** `PLAINTEXT` advertises `localhost:9092` for clients on the host through a port forward. `PLAINTEXT_INTERNAL` advertises `kafka-service:29092` for in-cluster clients such as Kafka Connect.
- **Readiness probe on the internal port.** Kafka reports ready only when the in-cluster listener accepts connections, so the connector never starts against a broker that is not ready.
- **`enableServiceLinks: false`.** Stops Kubernetes injecting `KAFKA_*` variables named after services, which can collide with the Confluent images' own configuration.
- **Graph Data Science through Helm.** The `NEO4J_PLUGINS` environment variable downloads the plugin at startup, and `dbms.security.procedures.unrestricted` allows `gds.*` procedures. The pod therefore needs internet access on first start.
- **Resources.** Neo4j is set to 1 CPU and 2 Gi, which is above the Helm chart's minimum of 0.5 CPU and 2 GB.

## Verified environment

The deployment was brought up and checked on:

| Tool | Version |
| --- | --- |
| Windows with WSL2 | Ubuntu 22.04 |
| Minikube | v1.39.0 (Kubernetes v1.37) |
| kubectl | v1.37.3 |
| Helm | v4.3.2 |
| Neo4j image | 2026.10.2 (GDS 2026.10.2) |
| Kafka and ZooKeeper images | Confluent Platform 7.3.3 |

All four workloads (ZooKeeper, Kafka, Neo4j and the connector) reached `1/1 Running`, and the GDS version query returned successfully.

## Limitations

- Single-node, single-broker setup with replication factor 1, meant for local development and testing.
- The Neo4j password is stored in plain text in the Helm values and release ConfigMap. Use `neo4j.passwordFromSecret` for anything beyond a local test.
- Messages are sent one at a time with a flush, which favors simple delivery checks over throughput.
- Only March 2022 Bronx trips are loaded.

## Possible extensions

- Run graph algorithms such as PageRank or BFS over the trip graph with Graph Data Science.
- Measure ingestion throughput and latency under different producer rates.
- Add more Kafka partitions and connector tasks.
- Move credentials into Kubernetes Secrets.

## Acknowledgements

Course project for CSE 511: Data Processing at Scale at Arizona State University. The starter files, test harness and project specification were provided by the course.
