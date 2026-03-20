terraform {
  required_version = ">= 1.0"

  required_providers {
    runpod = {
      source  = "decentralized-infrastructure/runpod"
      version = ">= 1.0"
    }
  }
}

# --------------------------------------------------------------------------- #
#  Provider – authenticates via RUNPOD_API_KEY env var or the variable
# --------------------------------------------------------------------------- #
provider "runpod" {
  api_key = var.runpod_api_key
}

# --------------------------------------------------------------------------- #
#  Persistent network volume – survives pod stop / restart / termination
# --------------------------------------------------------------------------- #
resource "runpod_network_volume" "data" {
  name           = "${var.pod_name}-vol"
  size           = var.volume_size_gb
  data_center_id = var.data_center_id
}

# --------------------------------------------------------------------------- #
#  Startup script rendered from template
# --------------------------------------------------------------------------- #
locals {
  startup_script = templatefile("${path.module}/templates/startup.sh.tftpl", {
    git_repo_url    = var.git_repo_url
    git_branch      = var.git_branch
    num_data_shards = var.num_data_shards
    enable_jupyter  = var.enable_jupyter
    volume_path     = var.volume_mount_path
  })
}

# --------------------------------------------------------------------------- #
#  GPU Pod
# --------------------------------------------------------------------------- #
resource "runpod_pod" "autoresearch" {
  name         = var.pod_name
  image_name   = var.container_image
  gpu_type_ids = var.gpu_type_ids
  gpu_count    = var.gpu_count
  cloud_type   = var.cloud_type

  container_disk_in_gb = var.container_disk_gb
  network_volume_id    = runpod_network_volume.data.id

  support_public_ip = true
  ports             = var.expose_ports

  env = {
    PYTORCH_ALLOC_CONF           = "expandable_segments:True"
    HF_HUB_DISABLE_PROGRESS_BARS = "1"
    AUTORESEARCH_DATA_DIR        = "${var.volume_mount_path}/cache/autoresearch"
    JUPYTER_TOKEN                = "autoresearch"
  }

  docker_start_cmd = ["bash", "-c", local.startup_script]
}
