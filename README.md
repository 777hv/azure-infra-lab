# azure-infra-lab

[![CI](https://github.com/777hv/azure-infra-lab/actions/workflows/ci.yml/badge.svg)](https://github.com/777hv/azure-infra-lab/actions/workflows/ci.yml)

Laboratorio de operación en Azure: scripts de PowerShell, infraestructura como código y Kubernetes, aplicados a mi app [Encuestas de satisfacción](https://github.com/777hv/Encuesta-Satisfaccion) desplegada en Azure App Service.

| Parte | Estado |
| --- | --- |
| `scripts/`: PowerShell para revisar, leer logs y operar la app | ✅ Listo, con pruebas Pester |
| `terraform/`: VNet, NSG, Storage y Key Vault con RBAC | ✅ Listo |
| `k8s/`: la API y SQL Server en Kubernetes (kind) | ✅ Listo |
| `helm/`: la misma app empaquetada con Helm | ✅ Listo |
| `.github/workflows/`: Pester, `terraform validate` y `helm lint` en cada PR | ✅ Listo |
| `monitoring/`: Prometheus y Grafana con Helm, alertas y tablero como código | ✅ Listo |

## Scripts de PowerShell

Funcionan en Windows PowerShell 5.1 y PowerShell 7. Los que tocan Azure usan [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli) (`winget install Microsoft.AzureCLI` y luego `az login`).

### `Test-AppHealth.ps1`: ¿la app responde?

```powershell
.\scripts\Test-AppHealth.ps1 -Url https://encuestas-777-ebfwazbjengahbf6.brazilsouth-01.azurewebsites.net
```

```text
Url        : https://encuestas-777-ebfwazbjengahbf6.brazilsouth-01.azurewebsites.net/
CodigoHttp : 200
TiempoMs   : 1167
Sano       : True
Detalle    : OK
```

Sale con código `1` si la app no responde 2xx, así sirve en un pipeline o en una tarea programada.

### `Get-AppLogs.ps1`: logs en vivo o descargados

```powershell
.\scripts\Get-AppLogs.ps1 -ResourceGroup <grupo> -AppName encuestas-777            # en vivo (Ctrl+C)
.\scripts\Get-AppLogs.ps1 -ResourceGroup <grupo> -AppName encuestas-777 -Download  # .zip en .\logs
```

Antes hay que activar el registro en el App Service (una sola vez):

```powershell
az webapp log config --resource-group <grupo> --name encuestas-777 --application-logging filesystem --docker-container-logging filesystem --level information
```

### `Set-AppState.ps1`: iniciar, detener o reiniciar

```powershell
.\scripts\Set-AppState.ps1 -ResourceGroup <grupo> -AppName encuestas-777 -Action Restart -WhatIf   # modo de prueba: no cambia nada
.\scripts\Set-AppState.ps1 -ResourceGroup <grupo> -AppName encuestas-777 -Action Restart           # pide confirmación
```

Pide confirmación antes de actuar y muestra el estado antes y después.

## Terraform

Crea todo en un grupo de recursos propio (`rg-infralab`), separado de la app de encuestas: `terraform destroy` no toca nada más.

| Recurso | Configuración |
| --- | --- |
| VNet `10.10.0.0/16` + subnet `snet-app` `10.10.1.0/24` | Red privada del laboratorio |
| NSG `nsg-app` asociado a la subnet | Solo permite HTTPS (443) desde internet |
| Storage Account + contenedor `logs` | TLS 1.2 mínimo, sin acceso público a blobs |
| Key Vault | Permisos con RBAC; el usuario que ejecuta Terraform recibe el rol *Key Vault Secrets Officer* |

```powershell
cd terraform
Copy-Item terraform.tfvars.example terraform.tfvars   # pon tu subscription_id
terraform init
terraform plan -out plan.tfplan     # revisar qué se va a crear
terraform apply plan.tfplan
terraform destroy                   # borrar el laboratorio al terminar
```

Probar el Key Vault guardando y leyendo un secreto:

```powershell
$kv = terraform output -raw key_vault
az keyvault secret set --vault-name $kv --name prueba --value "hola"
az keyvault secret show --vault-name $kv --name prueba --query value -o tsv
```

## Kubernetes

La API de encuestas y SQL Server corriendo en un clúster local con [kind](https://kind.sigs.k8s.io/), en el namespace `encuestas`.

| Manifiesto | Objetos |
| --- | --- |
| `00-namespace.yaml` | Namespace `encuestas` |
| `10-sql.yaml` | PersistentVolumeClaim, Deployment de SQL Server (estrategia `Recreate`) y Service `sql` |
| `20-api.yaml` | ConfigMap, Deployment de la API con 2 réplicas y probes, y Service `api` |

Las contraseñas van en un Secret que se crea con `kubectl` y nunca se sube a git.

```powershell
# 1. Clúster y la imagen de la API (desde el repo Encuesta-Satisfaccion)
kind create cluster --name infralab
docker build -t encuestas-api:lab ..\encuestas-satisfaccion
kind load docker-image encuestas-api:lab --name infralab

# 2. Namespace y secreto
kubectl apply -f k8s/00-namespace.yaml
kubectl create secret generic encuestas-secretos -n encuestas `
  --from-literal=SA_PASSWORD='<clave-fuerte>' --from-literal=ADMIN_CLAVE='<clave-admin>'

# 3. SQL Server, la API y revisar que todo arranque
kubectl apply -f k8s/
kubectl get pods -n encuestas -w

# 4. Migraciones: abrir un túnel al SQL del clúster y aplicarlas desde el repo de la API
kubectl port-forward -n encuestas svc/sql 14330:1433
dotnet ef database update -p src/Encuestas.Infrastructure -s src/Encuestas.Api `
  --connection "Server=localhost,14330;Database=EncuestasDb;User Id=sa;Password=<clave-fuerte>;TrustServerCertificate=True"

# 5. Probar la API
kubectl port-forward -n encuestas svc/api 8080:80
Invoke-RestMethod http://localhost:8080/api/encuestas -Headers @{ 'X-Clave-Admin' = '<clave-admin>' }
```

Comandos para revisar y diagnosticar:

```powershell
kubectl get all -n encuestas
kubectl describe pod -n encuestas -l app=api      # eventos: por qué no arranca un pod
kubectl logs -n encuestas -l app=api --tail=50     # logs de la API
kubectl rollout restart deployment/api -n encuestas
kind delete cluster --name infralab                # borrar todo
```

## Helm

El chart [`helm/encuestas`](helm/encuestas) empaqueta los mismos manifiestos de `k8s/`. Réplicas, imágenes, recursos y configuración se cambian en [`values.yaml`](helm/encuestas/values.yaml) o con `--set`, sin editar plantillas.

- El disco de SQL tiene `helm.sh/resource-policy: keep`: `helm uninstall` no borra los datos.
- La API reinicia sus pods sola si cambia el ConfigMap (anotación `checksum/config`).

```powershell
# Validar sin instalar
helm lint helm/encuestas
helm template encuestas helm/encuestas

# Instalar en su propio namespace (el Secret se crea antes, igual que en k8s/)
kubectl create namespace encuestas-helm
kubectl create secret generic encuestas-secretos -n encuestas-helm `
  --from-literal=SA_PASSWORD='<clave-fuerte>' --from-literal=ADMIN_CLAVE='<clave-admin>'
helm install encuestas helm/encuestas -n encuestas-helm
# Migraciones: igual que el paso 4 de Kubernetes, con -n encuestas-helm

# Cambiar réplicas, ver el historial y deshacer
helm upgrade encuestas helm/encuestas -n encuestas-helm --set api.replicas=3
helm history encuestas -n encuestas-helm
helm rollback encuestas 1 -n encuestas-helm
```

## Monitoreo

[kube-prometheus-stack](https://github.com/prometheus-community/helm-charts/tree/main/charts/kube-prometheus-stack) instala Prometheus (guarda las métricas), Grafana (las grafica), kube-state-metrics (estado de los objetos de Kubernetes) y el Prometheus Operator, que permite declarar alertas como recursos de Kubernetes (`PrometheusRule`).

- [`monitoring/values.yaml`](monitoring/values.yaml) lo ajusta a kind en un portátil: sin Alertmanager, retención de 2 días, límites de memoria bajos, y sin los componentes del plano de control que kind no expone.
- El chart `encuestas` trae sus propias alertas y un tablero de Grafana en [`templates/monitoring.yaml`](helm/encuestas/templates/monitoring.yaml), apagados por defecto (`monitoring.enabled`).

| Alerta | Se dispara cuando |
| --- | --- |
| `EncuestasApiCaida` | La API lleva 1 minuto sin réplicas disponibles |
| `EncuestasApiDegradada` | La API lleva 5 minutos con menos réplicas de las configuradas |
| `EncuestasPodReiniciando` | Un pod se reinició más de 2 veces en 10 minutos |

```powershell
# 1. Clave de Grafana en un Secret (nunca en el repo)
kubectl create namespace monitoring
kubectl create secret generic grafana-admin -n monitoring `
  --from-literal=admin-user=admin --from-literal=admin-password='<clave-fuerte>'

# 2. Instalar el stack con versión fija
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm install monitoreo prometheus-community/kube-prometheus-stack --version 96.3.0 `
  -n monitoring -f monitoring/values.yaml
kubectl get pods -n monitoring -w

# 3. Activar alertas y tablero de la app
helm upgrade encuestas helm/encuestas -n encuestas-helm --reuse-values --set monitoring.enabled=true

# 4. Abrir Grafana (http://localhost:3000, tablero "Encuestas - API y SQL") y Prometheus (http://localhost:9090/alerts)
kubectl port-forward -n monitoring svc/monitoreo-grafana 3000:80
kubectl port-forward -n monitoring svc/monitoreo-kube-prometheus-prometheus 9090:9090
```

Probar una alerta: apagar la API, esperar a que `EncuestasApiCaida` pase a *firing* y volver a encenderla.

```powershell
kubectl scale deployment api -n encuestas-helm --replicas=0
kubectl scale deployment api -n encuestas-helm --replicas=2
```

Desinstalar: `helm uninstall monitoreo -n monitoring` (los CRD del operator quedan; se borran con `kubectl get crd -o name | Select-String monitoring.coreos.com | ForEach-Object { kubectl delete $_ }`).

## Pruebas

Las pruebas usan [Pester 5](https://pester.dev) y no llaman a Azure ni a internet (todo se simula con `Mock`).

```powershell
Install-Module Pester -MinimumVersion 5.0 -Scope CurrentUser -Force -SkipPublisherCheck
Invoke-Pester .\tests -Output Detailed
```
