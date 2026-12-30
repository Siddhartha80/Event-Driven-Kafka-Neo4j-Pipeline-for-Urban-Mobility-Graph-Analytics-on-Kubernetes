# Troubleshooting

Start with:

```bash
kubectl get pods
kubectl describe pod <pod-name>
kubectl logs <pod-name>
kubectl logs <pod-name> --previous     # for pods that restarted
```

## Environment

| Symptom | Cause and fix |
| --- | --- |
| Prompt shows `docker-desktop:/tmp/...` | You opened Docker Desktop's internal WSL system. `exit`, then `wsl -d Ubuntu-22.04`. |
| `docker` command could not be found in this WSL 2 distro | Docker Desktop WSL integration is off for this distro. Enable it, quit Docker Desktop, run `wsl --shutdown`, restart both. |
| `RSRC_OVER_ALLOC_MEM` from Minikube | Requested memory is above what Docker can use. Lower `--memory`, for example to 6144. |
| `connection refused` from `kubectl` after a restart | Minikube stopped. Start Docker Desktop, then `minikube start`. Your deployments are kept. |
| `ModuleNotFoundError: No module named 'confluent_kafka'` | The virtual environment is not active. Run `source .venv/bin/activate`, or reinstall the packages with it active. |
| Port already in use | Another Neo4j or Kafka is running locally, for example an old Docker container. Stop it. |

## Cluster

| Symptom | What to check |
| --- | --- |
| Pod stays `Pending` | Read the Events in `kubectl describe pod`. Usually not enough CPU or memory: recreate Minikube with more. |
| `ImagePullBackOff` | Image name and tag, and internet access. The connector tag must match your CPU architecture. |
| Service has no endpoints | `kubectl get endpoints <service>` is empty when the selector does not match the pod labels, or the pod is not Ready. |
| Kafka restarts repeatedly | First error in its logs, ZooKeeper endpoints, and the `KAFKA_*` environment values. |
| Helm: `cannot re-use a name` | The release exists. Use `helm upgrade my-neo4j-release neo4j/neo4j -f k8s/neo4j-values.yaml`, or uninstall it first. |
| Neo4j rejects the password after you changed it | The old password lives on the data volume. Remove the release and its PVC, then install again. |
| A load balancer for Neo4j stays `<pending>` | Normal on Minikube. The pipeline uses `neo4j-service`. |

## Connector

| Symptom | What to check |
| --- | --- |
| Pod restarts or never becomes Ready | Read the first error in `kubectl logs deployment/kafka-neo4j-connector`. The startup script exits when Kafka Connect or a task fails. |
| Rollout finished but nothing arrives in Neo4j | Wait for the log line `Neo4j sink connector and tasks are running.` Then check the topic with `kafka-console-consumer`. |
| Connection errors to Kafka or Neo4j | The connector expects `kafka-service:29092` and `bolt://neo4j-service:7687`. Confirm both services have endpoints. |

## Producer and data

| Symptom | What to check |
| --- | --- |
| Producer cannot reach Kafka | The Kafka port forward must be running on `localhost:9092`. |
| Producer is slow | It sleeps 0.25 seconds between messages by design. |
| Neo4j shows fewer trips than messages sent | The sink merges identical trips, so duplicates are stored once. |
| Neo4j login fails from Python | The Neo4j port forward must be running on `localhost:7687`. |
| Parquet file is tiny or unreadable | The download failed. Delete it and download again. |

## Starting over

```bash
scripts/teardown.sh        # remove what this project deployed
minikube delete            # erase the whole local cluster
```

`minikube delete` removes everything inside the cluster. Your files on disk are kept.
