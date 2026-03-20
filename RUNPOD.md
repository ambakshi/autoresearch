# Running Autoresearch on RunPod.io

This guide covers deploying the autoresearch autonomous ML experimentation loop on
[RunPod.io](https://www.runpod.io/) GPU cloud, using Terraform for reproducible
infrastructure.

---

## Table of Contents

1. [Prerequisites](#prerequisites)
2. [Architecture Overview](#architecture-overview)
3. [Quick Start (Manual — No Terraform)](#quick-start-manual--no-terraform)
4. [Terraform Deployment](#terraform-deployment)
5. [Connecting to Your Pod](#connecting-to-your-pod)
6. [Running Experiments](#running-experiments)
7. [Persistent Storage & Data Management](#persistent-storage--data-management)
8. [Cost Optimization](#cost-optimization)
9. [Teardown](#teardown)
10. [Troubleshooting](#troubleshooting)
11. [Reference: GPU Selection Guide](#reference-gpu-selection-guide)

---

## Prerequisites

| Requirement | Details |
|---|---|
| **RunPod account** | Sign up at [runpod.io](https://www.runpod.io/) and add billing |
| **RunPod API key** | Generate at [Settings → API Keys](https://www.runpod.io/console/user/settings) |
| **Terraform** | `>= 1.0` — [install guide](https://developer.hashicorp.com/terraform/install) |
| **SSH key** | Upload your public key at [RunPod SSH settings](https://www.runpod.io/console/user/settings) |
| **Git** | To clone this repo onto the pod (or use `rsync`) |

### Install Terraform (if needed)

```bash
# macOS
brew install terraform

# Linux (amd64)
curl -fsSL https://releases.hashicorp.com/terraform/1.9.8/terraform_1.9.8_linux_amd64.zip \
  -o /tmp/terraform.zip && sudo unzip -o /tmp/terraform.zip -d /usr/local/bin/

# Verify
terraform -version
```

---

## Architecture Overview

```
┌────────────────────────────────────────────────────┐
│                   RunPod Cloud                     │
│                                                    │
│  ┌──────────────────────┐   ┌──────────────────┐  │
│  │     GPU Pod           │   │  Network Volume  │  │
│  │  (H100 / A100 80GB)  │──▶│   /workspace     │  │
│  │                       │   │                  │  │
│  │  • Python 3.10 + uv   │   │  • Git repo      │  │
│  │  • PyTorch 2.9 CUDA   │   │  • Cached data   │  │
│  │  • train.py running   │   │  • Tokenizer     │  │
│  │  • Jupyter Lab :8888  │   │  • results.tsv   │  │
│  └──────────────────────┘   └──────────────────┘  │
│                                                    │
│  Network volume persists across pod stop/restart.  │
│  Container disk is ephemeral.                      │
└────────────────────────────────────────────────────┘
```

**Why a network volume?** The dataset (~1.5 GB for 10 shards), trained tokenizer,
and experiment results are stored on a persistent network volume that survives pod
termination. You only download data once, even if you destroy and recreate the pod.

---

## Quick Start (Manual — No Terraform)

If you prefer the RunPod web console over Terraform:

### 1. Create a Network Volume

1. Go to [Storage → Network Volumes](https://www.runpod.io/console/user/storage)
2. Click **Create Network Volume**
3. Settings:
   - **Name**: `autoresearch-vol`
   - **Size**: 50 GB
   - **Data Center**: Pick one with H100 availability (e.g., `US-TX-3`)
4. Click **Create**

### 2. Deploy a GPU Pod

1. Go to [Pods](https://www.runpod.io/console/pods) → **Deploy**
2. Settings:
   - **GPU**: NVIDIA H100 80GB (1×) — or A100 80GB as fallback
   - **Template**: Start from `runpod/pytorch:2.4.0-py3.10-cuda12.4.1-devel-ubuntu22.04`
   - **Container Disk**: 30 GB
   - **Network Volume**: Select `autoresearch-vol` (mounted at `/workspace`)
   - **Expose Ports**: `8888/http`, `22/tcp`
   - **Environment Variables**:
     ```
     PYTORCH_ALLOC_CONF=expandable_segments:True
     HF_HUB_DISABLE_PROGRESS_BARS=1
     ```
3. Click **Deploy**

### 3. SSH In and Set Up

```bash
# SSH into the pod (get the command from RunPod console)
ssh root@<pod-ip> -p <port> -i ~/.ssh/your_key

# Install uv
curl -LsSf https://astral.sh/uv/install.sh | sh
source ~/.bashrc

# Clone the repo
cd /workspace
git clone <your-repo-url> autoresearch
cd autoresearch

# Install dependencies
uv sync

# Point data cache to persistent volume
export XDG_CACHE_HOME=/workspace/cache

# Download data + train tokenizer (~2 minutes)
uv run prepare.py --num-shards 10

# Run baseline training (5 minutes)
uv run train.py
```

---

## Terraform Deployment

The `terraform/` directory contains a complete IaC setup that creates the network
volume, GPU pod, and runs the startup script automatically.

### 1. Configure

```bash
cd terraform/

# Copy the example variables file
cp terraform.tfvars.example terraform.tfvars
```

Edit `terraform.tfvars`:

```hcl
# REQUIRED: Set your API key (or export RUNPOD_API_KEY instead)
runpod_api_key = "rp_xxxxxxxxxxxxxxxx"

# Set your git repo URL so the pod auto-clones on boot
git_repo_url = "https://github.com/your-user/autoresearch.git"
git_branch   = "main"

# Adjust as needed
pod_name       = "autoresearch"
data_center_id = "US-TX-3"
volume_size_gb = 50
num_data_shards = 10
```

> **Security tip**: Prefer `export RUNPOD_API_KEY=rp_xxx` over putting the key in
> `terraform.tfvars` to avoid accidentally committing it. The provider reads
> `RUNPOD_API_KEY` automatically.

### 2. Deploy

```bash
# Initialize Terraform (downloads the RunPod provider)
terraform init

# Preview what will be created
terraform plan

# Deploy (creates network volume + GPU pod)
terraform apply
```

Terraform will output connection info when the apply completes. The pod takes 1–3
minutes to boot, pull the image, and run the startup script.

### 3. Verify

```bash
# Check outputs
terraform output

# Watch startup progress (once SSH is available)
ssh root@<pod-ip> -p <port> -i ~/.ssh/your_key \
  "tail -f /workspace/startup.log"
```

---

## Connecting to Your Pod

### SSH

The SSH command is shown in the [RunPod console](https://www.runpod.io/console/pods)
under your pod's **Connect** button:

```bash
ssh root@<pod-ip> -p <port> -i ~/.ssh/your_key
```

### Jupyter Lab

If `enable_jupyter = true` (the default), Jupyter Lab runs on port 8888.

1. Click the **Connect** button on your pod in the RunPod console
2. Open the HTTP 8888 link
3. Token: `autoresearch`

### File Transfer

```bash
# Upload files to the pod
rsync -avz --progress ./ root@<pod-ip>:/workspace/autoresearch/ \
  -e "ssh -p <port> -i ~/.ssh/your_key"

# Download results from the pod
rsync -avz root@<pod-ip>:/workspace/autoresearch/results.tsv ./results.tsv \
  -e "ssh -p <port> -i ~/.ssh/your_key"
```

---

## Running Experiments

Once connected to the pod:

```bash
cd /workspace/autoresearch

# Ensure cache points to persistent volume
export XDG_CACHE_HOME=/workspace/cache

# Single 5-minute training run
uv run train.py

# View results
cat results.tsv
```

### Running the Autonomous Loop

The intended workflow (as described in `program.md`) is for an AI agent to:

1. Edit `train.py` (architecture, hyperparameters)
2. Commit the change
3. Run `uv run train.py`
4. Parse the output (`val_bpb`, `peak_vram_mb`)
5. Keep or discard the change based on whether `val_bpb` improved
6. Repeat

To run this manually or with an agent:

```bash
# Create a branch for experiments
git checkout -b autoresearch/overnight-run

# Run training (captures output for parsing)
uv run train.py 2>&1 | tee run.log

# Extract key metrics
grep "^val_bpb:" run.log
grep "^peak_vram_mb:" run.log
```

### Monitoring GPU Usage

```bash
# Real-time GPU monitoring
watch -n1 nvidia-smi

# One-shot check
nvidia-smi --query-gpu=name,memory.used,memory.total,utilization.gpu \
  --format=csv,noheader
```

---

## Persistent Storage & Data Management

### What Goes Where

| Path | Storage Type | Persists? | Contents |
|---|---|---|---|
| `/workspace/` | Network Volume | ✅ Yes | Repo, data cache, results |
| `/workspace/cache/autoresearch/data/` | Network Volume | ✅ Yes | Downloaded parquet shards |
| `/workspace/cache/autoresearch/tokenizer/` | Network Volume | ✅ Yes | Trained tokenizer |
| `/workspace/autoresearch/results.tsv` | Network Volume | ✅ Yes | Experiment log |
| `/` (container root) | Container Disk | ❌ No | OS, pip cache, tmp |

### Re-using Data Across Pod Lifecycles

Because data lives on the network volume, you can:

1. **Stop** the pod (billing stops for GPU, volume billed at ~$0.07/GB/month)
2. **Start** a new pod with the same `network_volume_id`
3. All data, tokenizer, and results are immediately available — no re-download

### Backing Up Results

```bash
# From your local machine
scp -P <port> -i ~/.ssh/your_key \
  root@<pod-ip>:/workspace/autoresearch/results.tsv ./results-backup.tsv

# Or push to git from the pod
cd /workspace/autoresearch
git add results.tsv
git commit -m "experiment results $(date +%Y-%m-%d)"
git push origin autoresearch/overnight-run
```

---

## Cost Optimization

### Estimated Costs (as of 2026)

| Resource | Typical Price | Notes |
|---|---|---|
| H100 80GB (Secure) | ~$3.29/hr | Best for Flash Attention 3 |
| H100 80GB (Community) | ~$2.39/hr | Cheaper but no network volume |
| A100 80GB (Secure) | ~$1.64/hr | Good fallback; FA2 instead of FA3 |
| Network Volume | ~$0.07/GB/month | 50 GB ≈ $3.50/month |

### Tips

1. **Stop when idle**: `terraform destroy` (or stop via console) when not running
   experiments. The network volume persists separately.

2. **Use Community cloud for one-off runs**: If you don't need persistent storage
   between runs, set `cloud_type = "COMMUNITY"` and remove the network volume
   resource. Use `volume_in_gb` on the pod instead.

3. **Right-size the volume**: 50 GB is generous for 10 shards. If you only keep
   default settings, 20 GB is sufficient.

4. **Overnight batch**: The project is designed for ~12 experiments/hour. An 8-hour
   overnight run on H100 costs ~$26 and produces ~100 experiments.

---

## Teardown

### Destroy Everything (Pod + Volume)

```bash
cd terraform/
terraform destroy
```

### Destroy Pod Only (Keep Volume for Later)

If you want to keep your cached data and results:

```bash
# Remove just the pod
terraform destroy -target=runpod_pod.autoresearch
```

To re-create the pod later:
```bash
terraform apply
```

The pod will reattach to the existing network volume with all your data intact.

### Via RunPod Console

1. Go to [Pods](https://www.runpod.io/console/pods) → select your pod → **Terminate**
2. Go to [Storage](https://www.runpod.io/console/user/storage) → delete the volume
   (only if you want to lose all cached data)

---

## Troubleshooting

### Pod won't start / no GPU available

RunPod GPU availability varies by data center. Try:

```hcl
# In terraform.tfvars — expand your DC and GPU options
data_center_id = ""   # Let RunPod pick any DC
gpu_type_ids = [
  "NVIDIA H100 80GB HBM3",
  "NVIDIA H100 SXM",
  "NVIDIA A100 80GB PCIe",
  "NVIDIA A100-SXM4-80GB",
  "NVIDIA L40S",
]
```

### `uv sync` fails

The base image may not have the exact Python 3.10 version. Fix:

```bash
# Install Python 3.10 via uv
uv python install 3.10
uv sync
```

### CUDA out of memory

The default configuration targets ~45 GB VRAM. If on a 40 GB GPU:

```python
# In train.py, reduce these:
DEPTH = 6               # was 8
DEVICE_BATCH_SIZE = 64   # was 128
```

### Network volume not mounting

- Network volumes **only work with `SECURE` cloud** pods
- The pod must be in the **same data center** as the volume
- Verify in RunPod console: Storage → your volume → check the DC

### Training runs slower than expected

```bash
# Check GPU clock speed and thermal throttling
nvidia-smi -q -d CLOCK,TEMPERATURE

# Check MFU in training output — should be ~35-40% on H100
grep "mfu_percent" run.log
```

### Pod SSH not working

1. Ensure your SSH public key is uploaded at [RunPod Settings](https://www.runpod.io/console/user/settings)
2. Ensure port `22/tcp` is in `expose_ports`
3. Use the exact SSH command from the RunPod console Connect button

---

## Reference: GPU Selection Guide

| GPU | VRAM | Flash Attn | $/hr (approx) | Recommendation |
|---|---|---|---|---|
| **H100 80GB** | 80 GB | FA3 (Hopper) | $2.39–3.29 | ⭐ Best — native FA3 support |
| **H200** | 141 GB | FA3 (Hopper) | $3.99+ | Overkill for this project |
| **A100 80GB** | 80 GB | FA2 (fallback) | $1.64–1.89 | Good — slightly slower |
| **A100 40GB** | 40 GB | FA2 (fallback) | $1.22–1.44 | Tight — reduce batch/depth |
| **L40S** | 48 GB | FA2 (fallback) | $0.74–0.99 | Budget option — works with defaults |
| **RTX 4090** | 24 GB | FA2 (fallback) | $0.39–0.69 | Too small at default config |

The project auto-detects GPU capability and selects the appropriate attention kernel.
H100/H200 (Hopper architecture, compute capability 9.0) get Flash Attention 3;
all others fall back to community FA2 kernels.
