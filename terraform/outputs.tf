output "pod_id" {
  description = "RunPod pod identifier."
  value       = runpod_pod.autoresearch.id
}

output "volume_id" {
  description = "Network volume identifier."
  value       = runpod_network_volume.data.id
}

output "gpu_type" {
  description = "GPU type allocated to the pod."
  value       = var.gpu_type_ids
}

output "connect_info" {
  description = "How to connect to the pod."
  value       = <<-EOT
    Pod "${var.pod_name}" is deploying.

    1. Visit https://www.runpod.io/console/pods to see status & get SSH/HTTP URLs.
    2. SSH:     Use the SSH command shown in the RunPod console.
    3. Jupyter: Open the HTTP port 8888 URL, token = "autoresearch".
    4. Logs:    ssh into pod → tail -f /workspace/autoresearch/startup.log
  EOT
}
