# FortiAIGate with plain Docker Compose

Runs FortiAIGate 8.0.2, CPU-only, from one [compose.yaml](compose.yaml). There are no wrapper scripts:
you load the images, fill in `.env` and run `docker compose up -d`.

**Tested with:** build 0055 on Docker Desktop (Engine 29.10, Compose 5.8). A cold start, restarts and
service health were checked. Importing a licence and sending prompts to a model were **not**, and it
has not been run on a Linux server yet.

> **This is not Fortinet's Compose file.** Fortinet provides a deployment CLI that generates its own.
> This one is written for readability, with the same service settings for CPU-only mode. If you need
> Fortinet's support, upgrades or GPU inspection, use the CLI, as the
> [Docker Desktop variant](../docker-desktop/README.md) does.

## Prerequisites

- Docker with Compose 2.23.1 or later, on x86-64
- Outbound HTTPS to Docker Hub and `fds1.fortinet.com`
- 32 GB of RAM recommended by Fortinet. When idle, the stack used under 1 GB
- From Fortinet Support, `FAIG_<component>-V8.0.2-build0055-FORTINET.tar` for `api`, `webui`,
  `llm-gateway`, `logd`, `license_manager`, `guardrail` and `guardrail-scanner`

## 1. Load the images

Once per release, from the folder with the downloads. Bash:

```bash
for c in api webui llm-gateway logd license_manager guardrail guardrail-scanner; do
  docker load -i "FAIG_$c-V8.0.2-build0055-FORTINET.tar"
done
```

PowerShell:

```powershell
foreach ($c in 'api','webui','llm-gateway','logd','license_manager','guardrail','guardrail-scanner') { docker load -i "FAIG_$c-V8.0.2-build0055-FORTINET.tar" }
```

Each one prints `Loaded image: <registry>/<component>:<tag>`. Note the `<registry>` part.

## 2. Create `.env`

From this folder, copy the template:

```shell
cp .env.example .env
```

Append three random secrets. This works in Bash and PowerShell 7. Run it **once only**:

```shell
docker run --rm --entrypoint sh bitnamilegacy/postgresql:17.4.0-debian-12-r19 -c 'for k in FAIG_MASTER_KEY CSRF_SECRET_KEY POSTGRES_PASSWORD; do echo $k=$(openssl rand -hex 32); done' >> .env
```

Then open `.env` and set `FAIG_REGISTRY` to the registry from step 1. Change `HTTPS_PORT` if 443 is
taken.

## 3. Start it

```shell
docker compose up -d
```

Open <https://localhost/ui> and accept the self-signed certificate warning. Then:

1. Create the administrator account.
2. Upload your `.lic` file on the **Licenses** page.
3. Run `docker compose restart api`, as Fortinet's guide asks after first-run setup.

Until a licence is imported, `/ai/` returns 403.

## Everyday commands

| Task | Command |
|---|---|
| Status | `docker compose ps -a` |
| Logs | `docker compose logs -f api` |
| Stop, keeping data | `docker compose down` |
| Apply changes to `.env` | `docker compose up -d` |
| **Delete everything**, including the database | `docker compose down -v` |

`init` and `api-ready` showing `Exited (0)` is normal. The first creates the certificates, the second
waits for the API to be ready.

## Open it to other machines

By default only this machine can connect. To change that:

1. Create the administrator account first, so nobody else can.
2. Set `BIND_ADDRESS=0.0.0.0` in `.env`, then run `docker compose up -d`.
3. Replace the self-signed certificate. Mount your own `tls.crt` and `tls.key` at `/certs` in the
   `nginx` service, in place of the `certs` volume.

## Back it up

You need all three parts to restore. They contain secrets, so store them safely and never commit them.

| Part | How |
|---|---|
| Secrets | Copy `.env` |
| Deployment identity | `docker compose cp api:/var/run/secrets/kubernetes.io/serviceaccount/ca.crt cluster-id.pem` |
| Database, including licences | `docker compose exec postgres sh -c 'PGPASSWORD=$POSTGRESQL_PASSWORD pg_dump -U fortiaigate_postgres_user -d fortiaigate_db -f /tmp/faig.sql'`<br>then `docker compose cp postgres:/tmp/faig.sql faig-backup.sql` |

## Good to know

- **Don't change `FAIG_MASTER_KEY` or `POSTGRES_PASSWORD` after the first start.** The first makes
  stored provider credentials unreadable, and the second no longer matches the existing database.
- **It doesn't share data with a CLI deployment.** Each has its own volumes, and importing one into the
  other is untested. They can run side by side on different ports.
- **GPU services are left out.** ML-based sensitive-data detection is unavailable, and
  natural-language policies fail closed.
- **Linux file permissions:** `nginx.conf` must be readable by other users, which is the default
  after `git clone`.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `required variable … is missing a value` | Finish step 2. The message names the variable |
| `pull access denied`, or a registry lookup error | The images aren't loaded, or `FAIG_REGISTRY` and `FAIG_TAG` don't match `docker image ls` |
| `ports are not available` or `address already in use` | Set another `HTTPS_PORT` |
| `service "init" didn't complete successfully` | Read `docker compose logs init`. Likely causes are a full Docker disk (`docker system df`) or an invalid `TLS_EXTRA_SAN`. Fix it and run `docker compose up -d` again |
| `api-ready` exited with code 1 | Read `docker compose logs api`, fix the cause and run `docker compose up -d` again |
| `Failed to create default configuration` in the API log | Seen on Fortinet's own deployment as well, before setup. The API still starts |
