# Hoppscotch

Hoppscotch Community Edition autohospedado con Docker Compose, PostgreSQL y
Cloudflare Tunnel. Sigue el mismo patron operativo de los proyectos `n8n` y
`taskview`.

Version inicial fijada: `2026.10.1`.

## Estructura

| Archivo | Uso |
|---|---|
| `compose.local.yml` + `.env.local.example` | Local; usa PostgreSQL de `local-infra-dev` |
| `compose.yml` + `.env.example` | VPS; PostgreSQL propio y Cloudflare Tunnel |
| `scripts/init-db.sh` | Crea el rol y la base local sin destruir datos |
| `scripts/generate-secrets.sh` | Genera password de BD y clave de cifrado |
| `scripts/backup.sh` / `restore.sh` | Respaldo y restauracion de PostgreSQL |
| `scripts/deploy.sh` | Instalacion y actualizacion completa en el VPS |

## Arquitectura

Se usa la imagen oficial AIO y acceso por subrutas. Un solo hostname publica
todos los componentes y tambien permite conectar el cliente de escritorio.

```text
Internet
   |
   v
Cloudflare -> Cloudflare Tunnel
                    |
                    v
             hoppscotch:80
                |-- /          App
                |-- /admin     Administracion
                `-- /backend   API + GraphQL + WebSocket
                    |
                    v
              postgres:5432 (red interna)
```

## Plan de ejecucion

1. Probar localmente contra `local-infra-dev`.
2. Reclamar el primer usuario administrador y validar una coleccion.
3. Crear el tunel y hostname en Cloudflare.
4. Desplegar en VPS, verificar salud y acceso HTTPS.
5. Configurar autenticacion/SMTP desde `/admin` y programar backups.

## Local

Requisitos:

- Docker Desktop con Compose V2.
- `local-infra-dev` levantado y su red `local-infra-dev_default` creada.
- Git Bash o WSL para ejecutar los scripts Bash.

```bash
cp .env.local.example .env
```

Completa `DB_ADMIN_USER` y `DB_ADMIN_PASSWORD` con los valores de
`local-infra-dev/.env`. Luego:

```bash
docker compose -f compose.local.yml --profile tools run --rm db-init
docker compose -f compose.local.yml up -d
docker compose -f compose.local.yml ps
```

| Componente | URL |
|---|---|
| App | http://localhost:3080 |
| Admin | http://localhost:3080/admin |
| Backend | http://localhost:3080/backend |

La primera cuenta que inicia sesion en `/admin` recibe privilegios de
administrador. Hazlo antes de compartir el acceso.

Para apagar conservando datos:

```bash
docker compose -f compose.local.yml down
```

No uses `down -v` si deseas conservar datos.

### Tunel local opcional

1. Crea un tunel local en Cloudflare.
2. Publica un hostname HTTPS hacia `http://hoppscotch:80`.
3. Cambia en `.env` las URLs `http://localhost:3080` por el dominio HTTPS y
   `VITE_BACKEND_WS_URL` por `wss://DOMINIO/backend/graphql`.
4. Coloca el token en `LOCAL_CLOUDFLARE_TUNNEL_TOKEN`.

```bash
docker compose -f compose.local.yml --profile tunnel up -d
```

## VPS

Requisito recomendado por Hoppscotch: al menos 1 CPU y 2 GB de RAM para
ejecutar las imagenes ya construidas.

### 1. Cloudflare Tunnel

Cloudflare Zero Trust -> Networks -> Tunnels -> Create a tunnel `hoppscotch`.

Agrega un Public Hostname:

| Hostname | Service |
|---|---|
| `hoppscotch.slasdevelopments.com` | `http://hoppscotch:80` |

Cloudflare termina HTTPS; ningun puerto de Hoppscotch ni PostgreSQL se publica
directamente en el VPS.

### 2. Variables

```bash
cp .env.example .env
bash scripts/generate-secrets.sh
nano .env
```

Si cambias el dominio, actualiza `HOPPSCOTCH_URL`,
`VITE_BACKEND_WS_URL` y el hostname de Cloudflare.

### 3. Despliegue

Desde el repositorio:

```bash
bash scripts/deploy.sh
```

Cuando el repositorio exista en GitHub, tambien puede instalarse en una VPS
nueva con:

```bash
curl -fsSL https://raw.githubusercontent.com/johannhsdev/hoppscotch/main/scripts/deploy.sh | bash
```

El script crea `.env`, genera secretos, solicita el token del tunel, descarga
imagenes, inicia PostgreSQL, ejecuta migraciones y espera el healthcheck.

### 4. Primer ingreso

Abre `https://hoppscotch.slasdevelopments.com/admin`. La primera persona que
inicia sesion obtiene el rol administrador. Desde alli configura proveedores de
autenticacion y SMTP. Despues abre la app en la raiz del dominio.

## Backup y restore

```bash
bash scripts/backup.sh
bash scripts/restore.sh backups/hoppscotch_FECHA.dump
```

Cron diario a las 03:00:

```cron
0 3 * * * cd /ruta/hoppscotch && bash scripts/backup.sh >> backups/backup.log 2>&1
```

La retencion se controla con `BACKUP_RETENTION_DAYS` (14 por defecto).

## Actualizar

1. Cambia `HOPPSCOTCH_VERSION` en `.env` solo despues de revisar la version.
2. Ejecuta:

```bash
bash scripts/deploy.sh
```

La migracion se ejecuta antes de reiniciar la aplicacion. Haz un backup antes de
un salto mayor de version.

## Comandos utiles

```bash
docker compose ps
docker compose logs -f hoppscotch
docker compose logs -f cloudflared
docker compose run --rm migration
```

## Referencias oficiales

- https://docs.hoppscotch.io/documentation/self-host/community-edition/install-and-build
- https://docs.hoppscotch.io/documentation/self-host/community-edition/setup-and-access
- https://github.com/hoppscotch/hoppscotch/releases

## Licencia

Hoppscotch Community Edition se distribuye bajo licencia MIT.
