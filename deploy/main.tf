# --------------------------------------------------------------------------- #
#  Provider – authenticates via RUNPOD_API_KEY env var or the variable
# --------------------------------------------------------------------------- #
provider "runpod" {
}


module "runpod_job" {
  source = "../terraform"

  # Job configuration
  #name    = "example-job"
  #image   = "docker.io/library/python:3.9-slim"
  #command = ["python", "-c", "print('Hello, RunPod!')"]
  #gpu     = "A100"
  #cpu     = 4
  #memory  = "16Gi"

  pod_name       = "autoresearch"
  cloud_type     = "SECURE"  # SECURE required for network volumes
  data_center_id = "US-TX-3" # Pick a DC with H100 availability

  # GPU selection – ordered by preference; RunPod picks the first available.
  gpu_type_ids = [
    "NVIDIA H100 80GB HBM3",
    "NVIDIA H100 SXM",
    "NVIDIA A100 80GB PCIe",
    "NVIDIA A100-SXM4-80GB",
  ]

  gpu_count         = 1
  container_disk_gb = 30
  volume_size_gb    = 50 # Persistent storage for data + results

  # Set to your repo URL so the pod auto-clones on boot.
  git_repo_url    = "https://github.com/ambakshi/autoresearch.git"
  git_branch      = "runpod"
  num_data_shards = 10 # 10 shards ≈ 1.5 GB; -1 for all 6542

  enable_jupyter = true
}
