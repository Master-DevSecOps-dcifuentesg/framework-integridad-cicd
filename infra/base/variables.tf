variable "region" {
  type    = string
  default = "us-east-2"
}

variable "nombre" {
  type    = string
  default = "tesis-fi"
}

variable "github_repo" {
  description = "Repositorio cuyo workflow de construcción puede publicar en ECR (org/repo)."
  type        = string
  default     = "Master-DevSecOps-dcifuentesg/framework-integridad-cicd"
}

variable "github_rama" {
  type    = string
  default = "main"
}

variable "crear_oidc_github" {
  description = <<-EOT
    Crear el proveedor OIDC de GitHub y el rol de publicación en ECR. Desactivado: la organización a la
    que pertenece la cuenta lo prohíbe con una SCP (iam:CreateOpenIDConnectProvider, denegación explícita).
  EOT
  type        = bool
  default     = false
}
