# FortiAIGate on Docker Desktop with Fortinet's CLI

Runs FortiAIGate 8.0.2 on one Windows machine, in CPU-only mode, using Fortinet's own Docker Compose
CLI. Suitable for evaluation, not production.

Just want it running? The [plain Docker Compose variant](../docker-compose/README.md) is simpler. Use
this one to stay on Fortinet's own tooling, with its guided upgrades and backups.

**Tested with:** build 0055, CLI 0.6.3, Windows 11, Docker Desktop with Engine 29.10, PowerShell 7,
14 CPU cores and about 15 GB of RAM for Docker. Testing covered deployment and service health. It did
**not** cover importing a licence or sending prompts to a model.

## Why there is a helper container

Fortinet's CLI is a Bash script for Linux servers. It needs a terminal, a non-root user and access to
Docker. Rather than depend on a WSL distribution, this example runs the unmodified CLI in a small
container that talks to Docker Desktop.

```mermaid
flowchart LR
    ps["PowerShell<br/>faig.ps1"] --> helper["Helper container<br/>runs Fortinet's CLI"]
    helper -->|Docker socket| engine["Docker Desktop engine"]
    helper --- vol[("faig-deploy-data<br/>settings, secrets, certificates")]
    engine -->|bind mounts from the volume| stack["FortiAIGate stack"]
```

The volume is mounted in the helper at the same path the engine uses for it. That way, relative paths
in the generated Compose file mean the same thing to both.

> The helper can control your Docker engine through its socket. Treat that as administrator access.

If you have a Linux server, you don't need any of this. Run Fortinet's CLI on it directly.

## Prerequisites

- Docker Desktop in Linux container mode, on an x86-64 machine
- [PowerShell 7](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows)
- At least 60 GB free for Docker (the CLI refuses less) and 8 or more CPU cores
- 32 GB of RAM recommended by Fortinet. 15 GB was enough to start the idle stack
- Ports 443 and 8081 free
- Outbound HTTPS to Docker Hub and `fds1.fortinet.com`
- In one folder, from Fortinet Support, for the same version and build:
  - `FAIG_deploy-docker-compose-cli-V…-FORTINET.tar.gz`
  - `FAIG_<component>-V…-FORTINET.tar` for `api`, `webui`, `llm-gateway`, `logd`, `license_manager`,
    `guardrail` and `guardrail-scanner`

You can skip `custom-triton`, `faig-models` and `vllm-server`. They need a GPU and add about 42 GB.

## Deploy

Run these from `deployments/docker-desktop/scripts`.

**1. Load the images.**

```powershell
.\Import-Images.ps1 -ReleasePath C:\Downloads\fortiaigate
```

**2. Build the helper and create the state volume.**

```powershell
.\Initialize-Helper.ps1 -ReleasePath C:\Downloads\fortiaigate
```

For another build, add `-Version` and `-Build` to both commands.

**3. Start the CLI.** On the first run it checks the machine, then opens a setup wizard.

```powershell
.\faig.ps1
```

| Prompt | Answer |
|---|---|
| Where are the FortiAIGate images? | **3**, Already imported into Docker |
| Release | Enter |
| HTTPS port | Enter for 443, or another free port |
| HTTP redirect port | Enter for 8081 |
| Bind HTTP redirect to 127.0.0.1 only | Enter for Yes |
| Enable GPU content inspection | **2**, No |
| LLM gateway memory in GB | **4** if Docker has less than 32 GB, otherwise Enter for 8 |
| Log retention storage budget | Enter for 16 |
| Deployment namespace | Enter |
| Use a FortiCare proxy | Enter for No, unless your network needs one |

A RAM warning is fine. A `FAIL` stops the CLI and prints a fix.

**4. Deploy.** At the main menu choose **3**, accept the recovery archive, and type `APPLY`. When it
finishes, choose **6** to exit. The stack keeps running.

**5. Check it.**

```powershell
.\Test-Deployment.ps1
```

If you chose another HTTPS port, add `-HttpsPort 9443`.

> Use this script rather than the CLI's own **Status and health** page. The CLI tests
> `127.0.0.1:443`, which inside the helper is the helper itself, so its route checks report `FAIL`
> even when the stack is healthy.

## First run

1. Open <https://localhost/ui> and accept the self-signed certificate warning.
2. Create the administrator account.
3. On the **Licenses** page, upload your `.lic` file.
4. Restart the API, as Fortinet's guide asks:

   ```powershell
   .\faig.ps1 compose restart api
   ```

Until a licence is imported, `/ai/` returns 403.

HTTPS is published on all network interfaces, so other machines that can reach yours may open the
setup page. Create the administrator account straight away, or block the port in Windows Firewall.

## Day-to-day use

| Task | Command |
|---|---|
| Menu: backups, upgrades, TLS, support bundle | `.\faig.ps1` |
| Container status | `.\faig.ps1 compose ps -a` |
| Logs for one service | `.\faig.ps1 compose logs --tail 100 api` |
| Stop, keeping data | `.\faig.ps1 compose stop` |
| Start again | `.\faig.ps1 compose start` |

`logd-api-ready` showing `Exited (0)` is normal. It is a one-time startup check.

### Back up the recovery archive

The archive holds the master key, passwords and deployment identity. Anyone who has it can decrypt
your stored credentials, so keep it somewhere safe and never commit it. To copy it out:

```powershell
docker run --rm -v faig-deploy-data:/state:ro -v "${HOME}:/out" alpine sh -c 'cp /state/faig_deployment_assistant_data/exports/*.tar.gz /out/'
```

It does not contain the database. Use the CLI menu, **5** then **2**, for that.

## Remove it

Run `.\faig.ps1`, choose **4**, then:

- **4** removes the containers and keeps your data.
- **5** deletes the containers and all FortiAIGate data. This can't be undone.

The `faig-deploy-data` volume stays either way, with your secrets, recovery archive and backups in it.
Once you're sure you don't need them, delete it with `docker volume rm faig-deploy-data`.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `No usable … archive` from `Import-Images.ps1` | Check the version, the build and that no download is 0 bytes. Names ending in ` (1)` are handled |
| `Docker disk: 0 GB free` | Docker's data folder is on a full disk. Free space, or move Docker's disk image |
| Port 443 is in use | Run the wizard again (menu **2**, then **1**), pick another port, then deploy again |
| `/ui` returns 502 | Normal for a short time after starting. If it continues, check the `webui` and `nginx` logs |
| `interactive terminal input is required` | Run `faig.ps1` in a real terminal, without redirecting its input or output |
