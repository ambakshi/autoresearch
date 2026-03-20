variable "runpod_api_key" {
  description = "RunPod API key. Set via RUNPOD_API_KEY env var or terraform.tfvars."
  type        = string
  sensitive   = true
  default     = null
}

variable "pod_name" {
  description = "Name for the GPU pod."
  type        = string
  default     = "autoresearch"
}

variable "gpu_type_ids" {
  description = <<-EOT
    Ordered list of acceptable GPU types. RunPod picks the first available.
    The project targets ≥45 GB VRAM; H100 is ideal (Flash Attention 3 / Hopper).
    A100 80 GB works but falls back to community FA kernels.
  EOT
  type        = list(string)
  default = [
    "NVIDIA H100 80GB HBM3",
    "NVIDIA H100 SXM",
    "NVIDIA A100 80GB PCIe",
    "NVIDIA A100-SXM4-80GB",
  ]
}

variable "gpu_count" {
  description = "Number of GPUs (this project is single-GPU only)."
  type        = number
  default     = 1
}

variable "cloud_type" {
  description = "SECURE (dedicated) or COMMUNITY (spot-like, cheaper). SECURE required for network volumes."
  type        = string
  default     = "SECURE"

  validation {
    condition     = contains(["SECURE", "COMMUNITY"], var.cloud_type)
    error_message = "cloud_type must be SECURE or COMMUNITY."
  }
}

variable "data_center_id" {
  description = "Data center for the network volume (pod inherits the volume's DC). Leave empty to let RunPod pick."
  type        = string
  default     = "US-TX-3"
}

variable "container_image" {
  description = "Docker image with CUDA 12.x + Python 3.10. The default RunPod PyTorch image works well."
  type        = string
  default     = "runpod/pytorch:2.4.0-py3.10-cuda12.4.1-devel-ubuntu22.04"
}

variable "container_disk_gb" {
  description = "Ephemeral container disk size in GB (for OS, pip cache, etc.)."
  type        = number
  default     = 30
}

variable "volume_size_gb" {
  description = "Persistent network volume size in GB (stores datasets, tokenizer, results)."
  type        = number
  default     = 50
}

variable "volume_mount_path" {
  description = "Mount path for the network volume inside the pod."
  type        = string
  default     = "/workspace"
}

variable "expose_ports" {
  description = "Ports to expose. 22/tcp for SSH, 8888/http for Jupyter."
  type        = list(string)
  default     = ["8888/http", "22/tcp"]
}

variable "git_repo_url" {
  description = "Git repository URL to clone into the pod."
  type        = string
  default     = ""
}

variable "git_branch" {
  description = "Git branch to check out."
  type        = string
  default     = "main"
}

variable "num_data_shards" {
  description = "Number of training data shards to download (10 default, -1 for all 6542)."
  type        = number
  default     = 10
}

variable "enable_jupyter" {
  description = "Start a Jupyter Lab server on port 8888."
  type        = bool
  default     = true
}
