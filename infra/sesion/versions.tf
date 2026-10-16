terraform {
  required_version = ">= 1.14"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.69" }
  }
}

provider "aws" {
  region = data.terraform_remote_state.base.outputs.region
  default_tags {
    tags = {
      proyecto = "framework-integridad-cicd"
      stack    = "sesion"
    }
  }
}

data "terraform_remote_state" "base" {
  backend = "local"
  config  = { path = "${path.module}/../base/terraform.tfstate" }
}
