output "clusteres" {
  value = { for k, m in module.eks : k => m.cluster_name }
}

output "kubeconfig" {
  description = "Comandos para registrar los contextos de kubectl."
  value       = [for k, m in module.eks : "aws eks update-kubeconfig --region ${data.terraform_remote_state.base.outputs.region} --name ${m.cluster_name} --alias eks-${k}"]
}
