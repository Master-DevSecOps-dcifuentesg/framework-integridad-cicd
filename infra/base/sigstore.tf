# ---------------------------------------------------------------------------------------------------
# Instancia autogestionada de Sigstore: una EC2 con k3s que reutiliza los charts y scripts del
# laboratorio local. Queda fuera de los clústeres de C2 y C3 para no introducir carga asimétrica entre
# condiciones. Se administra por SSM (sin SSH ni llaves) y se DETIENE entre sesiones: sus llaves deben
# persistir (bitácora, H11).
# ---------------------------------------------------------------------------------------------------
data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "aws_security_group" "sigstore" {
  name = "${var.nombre}-sigstore"
  # Las descripciones de grupos de seguridad solo admiten ASCII sin apostrofos.
  description = "Sigstore (Fulcio, Rekor, CT-Log, TUF) por HTTPS; HTTP solo para el reto ACME"
  vpc_id      = module.vpc.vpc_id

  # Los runners de GitHub Actions no tienen un rango de IP estable: HTTPS debe quedar abierto.
  ingress {
    description = "HTTPS (servicios de Sigstore)"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    description = "HTTP (reto ACME HTTP-01 y redireccion a HTTPS)"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

data "aws_iam_policy_document" "confianza_ec2" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "sigstore" {
  name               = "${var.nombre}-sigstore"
  assume_role_policy = data.aws_iam_policy_document.confianza_ec2.json
}

resource "aws_iam_role_policy_attachment" "sigstore_ssm" {
  role       = aws_iam_role.sigstore.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "sigstore" {
  name = "${var.nombre}-sigstore"
  role = aws_iam_role.sigstore.name
}

resource "aws_instance" "sigstore" {
  ami = data.aws_ssm_parameter.al2023.value
  # El plan gratuito solo admite tipos elegibles para la capa gratuita; c7i-flex.large (4 GiB) es el
  # menor con memoria holgada para MySQL y los servicios de Sigstore.
  instance_type          = "c7i-flex.large"
  subnet_id              = module.vpc.public_subnets[0]
  vpc_security_group_ids = [aws_security_group.sigstore.id]
  iam_instance_profile   = aws_iam_instance_profile.sigstore.name

  metadata_options {
    http_tokens = "required" # IMDSv2
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = 30
    encrypted   = true
  }

  # k3s con versión fijada. Traefik se deshabilita: el TLS lo termina Caddy (configuración posterior).
  user_data = <<-EOT
    #!/bin/bash
    set -euo pipefail
    curl -sfL https://get.k3s.io | INSTALL_K3S_VERSION="v1.36.4+k3s1" sh -s - --disable traefik --write-kubeconfig-mode 600
  EOT

  # La AMI se resuelve al crear; no recrear la instancia (y perder las llaves) por una AMI nueva.
  lifecycle {
    ignore_changes = [ami, user_data]
  }

  tags = { Name = "${var.nombre}-sigstore" }
}

resource "aws_eip" "sigstore" {
  instance = aws_instance.sigstore.id
  domain   = "vpc"
  tags     = { Name = "${var.nombre}-sigstore" }
}
