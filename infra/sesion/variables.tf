variable "acceso_api_cidrs" {
  description = "Rangos autorizados a usar la API de Kubernetes de los clústeres (la IP de la estación de trabajo)."
  type        = list(string)
}

variable "kubernetes_version" {
  type    = string
  default = "1.36"
}
