# Infraestructura en AWS (etapa EKS)

Dos *stacks* de Terraform, para que el crédito disponible (plan gratuito, USD 100) alcance:

| Stack | Ciclo de vida | Contenido | Costo |
|---|---|---|---|
| `base/` | Permanente | VPC con subredes públicas (sin NAT), repositorio ECR, EC2 de Sigstore (c7i-flex.large) con IP elástica | ~USD 0,09/h encendida; ~USD 6/mes detenida |
| `sesion/` | Se crea y destruye en cada sesión | Dos clústeres EKS idénticos (C2 y C3), un nodo t3.small cada uno | ~USD 0,25/h |

La EC2 de Sigstore se **detiene** entre sesiones en lugar de destruirse: sus llaves (Rekor, TUF, CA de
Fulcio) deben sobrevivir, o toda la evidencia previa deja de verificar (bitácora, H11). La IP elástica
mantiene fijo el destino de los registros DNS.

```bash
# una vez
cd infra/base && terraform init && terraform apply
# en cada sesión de trabajo
cd infra/sesion && terraform init && terraform apply     # ~15 min
...
terraform destroy                                         # al terminar, siempre
aws ec2 stop-instances --instance-ids "$(terraform -chdir=../base output -raw sigstore_instance_id)"
```

Presupuesto: `tesis-framework-integridad`, USD 60/mes, alertas al 50/80/100 % (real) y 100 % (pronosticado).
