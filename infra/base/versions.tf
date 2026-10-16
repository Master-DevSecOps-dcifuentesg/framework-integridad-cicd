terraform {
  required_version = ">= 1.14"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.69" }
  }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      proyecto = "framework-integridad-cicd"
      stack    = "base"
    }
  }
}
