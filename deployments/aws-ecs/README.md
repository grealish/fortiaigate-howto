# FortiAIGate on AWS ECS

> **Status: design only.** Nothing here has been built or tested. Fortinet publishes a Docker Compose
> CLI and a Helm chart for 8.0.2, but nothing for ECS, so this variant is a translation of the Compose
> file and carries the most support risk.

## Proposed shape

```mermaid
flowchart LR
    user["Apps and admins"] -->|HTTPS, ACM certificate| alb["ALB"]
    subgraph vpc["VPC, private subnets"]
        subgraph fargate["ECS on Fargate"]
            webui["webui"]
            api["api"]
            gw["llm-gateway"]
            guard["guardrail"]
            policy["policy-guard"]
            lic["license-manager"]
            logd["logd"]
        end
        subgraph ec2["ECS on EC2, g6e (GPU phase)"]
            dlp["dlp-scanner"]
            triton["triton"]
            vllm["vllm-server"]
        end
        rds[("RDS PostgreSQL")]
        cache[("ElastiCache")]
        efs[("EFS")]
    end
    alb --> webui & api & gw
    gw --> guard --> policy
    guard -.-> dlp -.-> triton
    policy -.-> vllm
    api & gw & logd --> rds & cache
    lic --> rds
    api & gw --- efs
    gw -->|NAT| llm["LLM providers"]
    lic -->|NAT| fds["fds1.fortinet.com"]
```

## Mapping from Compose

| Compose | ECS | Watch out for |
|---|---|---|
| nginx | ALB path rules | Raise the idle timeout to 600 s. Redirect `/` to `/ui`. Keep the `/ai` prefix |
| Service names | Service Connect or Cloud Map | Services find each other by name, including `license-manager` with a hyphen |
| postgres | RDS PostgreSQL 17 | The app has `POSTGRES_SSL_ENABLED`; test it against RDS certificates |
| redis | ElastiCache | Must use `noeviction`. It also queues logs, so eviction or data loss drops log entries |
| `faig-etc` volume | EFS with an access point | Match the containers' user ID |
| `.env` secrets | Secrets Manager | Never regenerate `FAIG_MASTER_KEY` |
| `cluster-id.pem` and namespace files | See below | The hardest part |
| `logd-api-ready` | Retries, or a dependency check | ECS cannot make one service wait for another |

### The identity files

`api`, `llm-gateway`, `logd` and `license-manager` read two files from
`/var/run/secrets/kubernetes.io/serviceaccount/`: `ca.crt`, a stable identity, and `namespace`. ECS can
only inject secrets as environment variables, and most of these images have no shell to write the files
at startup.

Proposal: a small init container in each task writes both files from Secrets Manager to a shared task
volume, and the main container waits for it to succeed.

### GPUs

Fargate does not support GPUs or a custom shared-memory size, and Triton needs both. The GPU services
therefore need EC2 capacity. `g6e` (L40S) is the smallest AWS family listed in ECS's GPU documentation
that is also on Fortinet's supported list.

## Suggested build order

1. ECR repositories and image push
2. VPC, RDS, ElastiCache, EFS and secrets
3. CPU-only services on Fargate, then the same health checks as the Docker Desktop variant
4. Licence import and an end-to-end prompt test
5. GPU capacity and the three GPU services

## Decisions to make first

- Terraform, CDK or CloudFormation?
- Is an ECS deployment acceptable to Fortinet Support?
- Does each service tolerate more than one replica? The Helm chart runs two license-manager replicas
  and one of everything else by default.
