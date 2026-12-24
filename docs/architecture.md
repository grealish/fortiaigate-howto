# Architecture and shared requirements

This applies to every variant. It describes FortiAIGate 8.0.2 build 0055 and is based on the
configuration that Fortinet's deployment CLI and Helm chart generate, not on source code.

An editable version of the diagram is in
[fortiaigate-architecture.drawio](fortiaigate-architecture.drawio).

```mermaid
flowchart LR
    client["Users, apps, agents"] -->|HTTPS| edge["TLS edge<br/>nginx / ALB / Ingress"]
    edge -->|/ui| webui["webui :3000"]
    edge -->|/api/| api["api :8000"]
    edge -->|/ai| gw["llm-gateway :8080"]
    gw -->|allowed requests| llm["LLM providers"]
    gw -->|gRPC scan| guardrail["guardrail :50051"]
    guardrail --> policy["policy-guard :50051"]
    guardrail -.-> dlp["dlp-scanner :50051"]
    dlp -.-> triton["triton :8001"]
    policy -.-> vllm["vllm-server :8000"]
    api --> pg[("PostgreSQL")]
    api --> redis[("Redis")]
    gw --> pg
    gw --> redis
    redis --> logd["logd"] --> pg
    lic["license-manager :9443"] --> pg
    lic -->|accelerator inventory| guardrail
    lic -->|licence validation| fds["fds1.fortinet.com:443"]
    classDef gpu stroke-dasharray:4 3
    class dlp,triton,vllm gpu
```

Dashed components only run with a supported GPU.

## What every variant must provide

| Requirement | Compose and Docker Desktop | ECS (planned) | EKS (planned) |
|---|---|---|---|
| TLS edge and path routing | nginx container | ALB | ALB or ingress controller |
| PostgreSQL | Container | RDS | RDS, or the bundled chart |
| Redis, `noeviction`, append-only | Container | ElastiCache | ElastiCache, or the bundled chart |
| `/etc/fortiaigate`, shared by api and llm-gateway | Named volume | EFS | EFS (`ReadWriteMany`) |
| Stable deployment identity | Generated on first start | You supply it | The cluster's own CA |
| Outbound to `fds1.fortinet.com:443` | Yes | NAT or proxy | NAT or proxy |

### Edge routing rules

These come from the generated nginx configuration. Any replacement needs to match them:

| Path | Target | Notes |
|---|---|---|
| `/api/` | api :8000 | |
| `/ui` | webui :3000 | |
| `/ai`, `/ai/...` | llm-gateway :8080 | Do not strip the `/ai` prefix |
| `/` exactly | Redirect to `/ui` | |

Allow 600-second reads and 64 MB request bodies, and do not buffer responses, or long and streamed
completions will break.

### Values you must never lose

| Value | If lost or regenerated |
|---|---|
| `FAIG_MASTER_KEY` | Stored provider credentials can no longer be decrypted |
| Deployment identity (`cluster-id.pem`, or the cluster CA) | Fortinet's guide says never to replace it during recovery |
| PostgreSQL data | Configuration and imported licences are gone |

## GPU support

Fortinet's 8.0.2 release notes list these NVIDIA GPUs as supported:

- **Ada:** L40, L40S, RTX 6000 Ada
- **Hopper:** H100, H200, H800, H20
- **Blackwell:** RTX PRO 5000, 5500 and 6000, B200, B300

The A10G (AWS `g5`), L4 (AWS `g6`), RTX 4090 and older workstation cards are **not** on the list. On
AWS, `g6e` instances carry the L40S with 48 GB per GPU.

Check the release notes for your version, because the list can change.

## Lifecycle notes for 8.0.2

- There is no upgrade path from 8.0.1. Fortinet requires a new installation.
- `/ai/` returns 403 until a licence is imported through the WebUI.
- Licences are stored in PostgreSQL, so they are covered by database backups.
