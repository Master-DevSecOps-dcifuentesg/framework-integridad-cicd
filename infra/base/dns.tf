# ---------------------------------------------------------------------------------------------------
# DNS del dominio en Route 53. Reemplaza una delegación colgante: el registro de .site apuntaba a
# servidores de Route 53 sin zona alojada (SERVFAIL), lo que permitía a un tercero tomar control del
# dominio creando zonas hasta obtener esos servidores. Tras crear la zona, los NS de salida deben
# configurarse en el registrador (Namecheap → Custom DNS).
# ---------------------------------------------------------------------------------------------------
variable "dominio" {
  type    = string
  default = "comunidad360.site"
}

resource "aws_route53_zone" "dominio" {
  name    = var.dominio
  comment = "framework-integridad-cicd"
}

# fulcio, rekor, ctlog y tuf bajo sigstore.<dominio>, todos hacia la IP elástica de la EC2 de Sigstore.
resource "aws_route53_record" "sigstore" {
  for_each = toset(["fulcio", "rekor", "ctlog", "tuf"])
  zone_id  = aws_route53_zone.dominio.zone_id
  name     = "${each.key}.sigstore.${var.dominio}"
  type     = "A"
  ttl      = 300
  records  = [aws_eip.sigstore.public_ip]
}

# Autorización de emisión de certificados: solo Let's Encrypt puede emitir para el dominio.
resource "aws_route53_record" "caa" {
  zone_id = aws_route53_zone.dominio.zone_id
  name    = var.dominio
  type    = "CAA"
  ttl     = 3600
  records = ["0 issue \"letsencrypt.org\""]
}

output "dns_nameservers" {
  description = "Configurar en Namecheap: Domain List → Manage → Nameservers → Custom DNS."
  value       = aws_route53_zone.dominio.name_servers
}
