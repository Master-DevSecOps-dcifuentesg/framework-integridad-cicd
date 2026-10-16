# ---------------------------------------------------------------------------------------------------
# Clústeres de las condiciones C2 (Kyverno) y C3 (Policy-Controller). Ambos se generan a partir del
# MISMO bloque con for_each: misma versión, mismo tipo y número de nodos, misma red y mismos complementos.
# La paridad (criterio de validez VE1) queda garantizada por construcción, salvo el controlador de
# admisión que se instala después.
# ---------------------------------------------------------------------------------------------------
locals {
  condiciones = toset(["c2-kyverno", "c3-policy-controller"])
}

module "eks" {
  source   = "terraform-aws-modules/eks/aws"
  version  = "21.29.0"
  for_each = local.condiciones

  name               = "tesis-fi-${each.key}"
  kubernetes_version = var.kubernetes_version

  vpc_id     = data.terraform_remote_state.base.outputs.vpc_id
  subnet_ids = data.terraform_remote_state.base.outputs.subredes_publicas

  # API accesible solo desde la estación de trabajo.
  endpoint_public_access       = true
  endpoint_public_access_cidrs = var.acceso_api_cidrs

  enable_cluster_creator_admin_permissions = true

  # IRSA exige crear un proveedor OIDC en IAM, que la organización de la cuenta prohíbe con una SCP.
  # Los controladores obtienen credenciales de ECR del rol del nodo (ver metadata_options).
  enable_irsa = false

  addons = {
    vpc-cni    = { before_compute = true }
    kube-proxy = {}
    coredns    = {}
  }

  eks_managed_node_groups = {
    nodos = {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = ["t3.small"]
      min_size       = 1
      max_size       = 1
      desired_size   = 1

      # Los controladores obtienen credenciales de ECR del metadato de la instancia; con contenedores en
      # la ruta, IMDSv2 necesita un salto adicional.
      metadata_options = {
        http_endpoint               = "enabled"
        http_tokens                 = "required"
        http_put_response_hop_limit = 2
      }
    }
  }
}
