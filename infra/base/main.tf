data "aws_availability_zones" "disponibles" {
  state = "available"
}

data "aws_caller_identity" "actual" {}

# ---------------------------------------------------------------------------------------------------
# Red: solo subredes públicas. Un NAT Gateway costaría ~USD 0,045/h por sí solo; los nodos y la EC2 de
# Sigstore obtienen IP pública y su exposición se limita con grupos de seguridad.
# ---------------------------------------------------------------------------------------------------
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "6.7.3"

  name = var.nombre
  cidr = "10.40.0.0/16"

  # EKS exige subredes en al menos dos zonas de disponibilidad.
  azs            = slice(data.aws_availability_zones.disponibles.names, 0, 2)
  public_subnets = ["10.40.0.0/20", "10.40.16.0/20"]

  map_public_ip_on_launch = true
  enable_nat_gateway      = false
  enable_dns_hostnames    = true
}

# ---------------------------------------------------------------------------------------------------
# Registro OCI: ECR, con TLS y CA pública. Etiquetas MUTABLES por diseño: el escenario A1 consiste
# precisamente en reescribir una etiqueta.
# ---------------------------------------------------------------------------------------------------
resource "aws_ecr_repository" "app" {
  name                 = "app-referencia"
  image_tag_mutability = "MUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = false
  }
}

# ---------------------------------------------------------------------------------------------------
# Identidad del pipeline: GitHub Actions obtiene credenciales de AWS por OIDC (sin secretos de larga
# duración) solo desde el workflow de la rama autorizada, y solo puede publicar en el repositorio ECR.
# ---------------------------------------------------------------------------------------------------
resource "aws_iam_openid_connect_provider" "github" {
  count          = var.crear_oidc_github ? 1 : 0
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

data "aws_iam_policy_document" "confianza_github" {
  count = var.crear_oidc_github ? 1 : 0
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [one(aws_iam_openid_connect_provider.github[*].arn)]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_repo}:ref:refs/heads/${var.github_rama}"]
    }
  }
}

resource "aws_iam_role" "github_publicacion" {
  count              = var.crear_oidc_github ? 1 : 0
  name               = "${var.nombre}-github-publicacion"
  assume_role_policy = data.aws_iam_policy_document.confianza_github[0].json
}

data "aws_iam_policy_document" "publicacion_ecr" {
  statement {
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }
  statement {
    actions = [
      "ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer",
      "ecr:InitiateLayerUpload", "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage",
      "ecr:DescribeImages", "ecr:ListImages",
    ]
    resources = [aws_ecr_repository.app.arn]
  }
}

resource "aws_iam_role_policy" "github_publicacion" {
  count  = var.crear_oidc_github ? 1 : 0
  role   = aws_iam_role.github_publicacion[0].id
  policy = data.aws_iam_policy_document.publicacion_ecr.json
}

# ---------------------------------------------------------------------------------------------------
# Alternativa forzada a OIDC: la organización prohíbe crear proveedores OIDC (SCP), y GHCR no implementa
# la API de referrers de OCI 1.1 que exige la verificación de bundles. El workflow publica en ECR con la
# llave de un usuario IAM cuyo único permiso es publicar en este repositorio.
#
# Es una credencial de larga duración, justo lo que la tesis desaconseja (OWASP CICD-SEC-6); se documenta
# como desviación, con alcance mínimo, y se elimina al terminar el experimento. La firma sigue siendo
# keyless: esta llave solo da acceso al registro, no a la identidad de firma.
#
# La llave NO se crea aquí: Terraform la guardaría en texto claro en el estado. Se crea con
# scripts/aws-llave-publicacion.sh, que la envía directamente a los secretos de GitHub Actions.
# ---------------------------------------------------------------------------------------------------
resource "aws_iam_user" "publicacion_ecr" {
  name = "${var.nombre}-publicacion-ecr"
}

resource "aws_iam_user_policy" "publicacion_ecr" {
  user   = aws_iam_user.publicacion_ecr.name
  policy = data.aws_iam_policy_document.publicacion_ecr.json
}
