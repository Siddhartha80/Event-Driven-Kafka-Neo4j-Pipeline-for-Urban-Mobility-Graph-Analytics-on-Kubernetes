# Setup on Windows with WSL2

These steps prepare a Windows machine to run the pipeline. All commands after step 3 run in the Ubuntu terminal, not PowerShell.

## 1. WSL2 and Ubuntu

In PowerShell as Administrator:

```powershell
wsl --install -d Ubuntu-22.04
wsl -l -v
```

`wsl -l -v` should list Ubuntu with version 2. If you have several Ubuntu entries, make one the default and open it explicitly:

```powershell
wsl --set-default Ubuntu-22.04
wsl -d Ubuntu-22.04
```

If your prompt shows `docker-desktop` instead of an Ubuntu prompt, you opened Docker Desktop's internal system. Run `exit` and start Ubuntu with the command above.

## 2. Docker Desktop

Install Docker Desktop, then open **Settings → Resources → WSL integration**, switch on your Ubuntu distribution and choose **Apply & restart**. If Ubuntu is not listed, use **Refetch distros**.

Check it from Ubuntu:

```bash
cd ~
docker run hello-world
uname -m          # x86_64 means amd64; aarch64 means arm64
```

If `docker` is "not found in this WSL 2 distro", the integration is not enabled yet. After enabling it, quit Docker Desktop, run `wsl --shutdown` in PowerShell, reopen Docker Desktop and Ubuntu, and test again.

## 3. kubectl, Minikube and Helm

```bash
sudo apt update && sudo apt install -y curl zip python3-pip python3-venv

# kubectl
curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
sudo install kubectl /usr/local/bin/kubectl

# Minikube
curl -LO https://storage.googleapis.com/minikube/releases/latest/minikube-linux-amd64
sudo install minikube-linux-amd64 /usr/local/bin/minikube

# Helm
curl -fsSL -o get_helm.sh https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-4
bash get_helm.sh

kubectl version --client; minikube version; helm version
```

On ARM64 machines, replace `amd64` with `arm64` in the download links and use the `arm64` tag of the connector image in `k8s/kafka-neo4j-connector.yaml`.

## 4. Start Minikube

```bash
minikube start --driver=docker --cpus=4 --memory=6144 --disk-size=30g
kubectl get nodes          # STATUS should be Ready
```

Minikube cannot request more memory than Docker can offer. If it stops with `RSRC_OVER_ALLOC_MEM`, lower `--memory` below the limit it reports. Keep it at 6144 or above for Neo4j, or raise the WSL2 limit in `%UserProfile%\.wslconfig`.

## 5. Project folder

Work inside the Linux home directory, not under `/mnt/c`. File access is faster, and paths with spaces cause fewer problems.

```bash
git clone https://github.com/Siddhartha80/Event-Driven-Kafka-Neo4j-Pipeline-for-Urban-Mobility-Graph-Analytics-on-Kubernetes.git
cd Event-Driven-Kafka-Neo4j-Pipeline-for-Urban-Mobility-Graph-Analytics-on-Kubernetes

python3 -m venv .venv
source .venv/bin/activate
python3 -m pip install confluent-kafka pyarrow pandas neo4j
curl -LO https://d37ci6vzurychx.cloudfront.net/trip-data/yellow_tripdata_2022-03.parquet
ls -lh *.parquet           # tens of MB, not a tiny error page
```

Add the course-supplied `neo4j-service.yaml` to `k8s/` and `data_producer.py` to the project root, then continue with the [README](../README.md#quick-start).

Run `source .venv/bin/activate` in every new terminal that runs Python.

## Files copied from Windows

Files copied from Windows can bring `*:Zone.Identifier` marker files with them. They are harmless and can be removed:

```bash
rm -- *:Zone.Identifier
```
