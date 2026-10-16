output "region" {
  value = var.region
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "subredes_publicas" {
  value = module.vpc.public_subnets
}

output "ecr_repositorio" {
  value = aws_ecr_repository.app.repository_url
}

output "rol_github_publicacion" {
  description = "Rol que asume el workflow de GitHub Actions para publicar en ECR."
  value       = one(aws_iam_role.github_publicacion[*].arn)
}

output "sigstore_instance_id" {
  value = aws_instance.sigstore.id
}

output "sigstore_ip_publica" {
  description = "Destino de los registros A de fulcio, rekor, ctlog y tuf."
  value       = aws_eip.sigstore.public_ip
}

output "usuario_publicacion_ecr" {
  value = aws_iam_user.publicacion_ecr.name
}
