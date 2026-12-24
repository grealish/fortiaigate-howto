# FortiAIGate on AWS EKS

> **Status: design only.** Nothing here has been built or tested. The notes come from reading
> Fortinet's 8.0.2 Helm chart.

This is the most natural production target: Fortinet ships a Helm chart, and it has defaults for the
AWS load balancer.

## Proposed shape

```mermaid
flowchart LR
    user["Apps and admins"] -->|HTTPS, ACM certificate| alb["ALB<br/>AWS Load Balancer Controller"]
    subgraph eks["EKS cluster"]
        subgraph general["General nodes"]
            core["webui, api, llm-gateway<br/>guardrail, logd, license-manager x2"]
        end
        subgraph gpu["GPU nodes, g6e (GPU phase)"]
            engines["triton, vllm-server"]
        end
    end
    alb --> core
    core -.-> engines
    core --> rds[("RDS PostgreSQL")]
    core --> cache[("ElastiCache")]
    core --- efs[("EFS, ReadWriteMany")]
    core -->|NAT| out["LLM providers<br/>fds1.fortinet.com"]
```

## What the chart needs on AWS

| Area | Chart behaviour | What to do |
|---|---|---|
| GPU | `fortiaigate.gpu.enabled` is `true` by default | Set it to `false` for the first, CPU-only phase |
| Shared storage | One `ReadWriteMany` claim | Install the EFS CSI driver. EBS volumes won't satisfy this |
| Bundled databases | PostgreSQL and Redis default to the **same shared claim** | Don't put PostgreSQL on EFS. Use RDS, or give each database its own EBS volume |
| External databases | Hosts are fixed to `<release>-postgresql` and `<release>-redis-master` | Create `ExternalName` services with those names, or patch the ConfigMap. Check TLS host names |
| Ingress | `ingress.className: alb` applies ALB defaults, with an **internet-facing** scheme | Setting any annotation replaces all the defaults, so restate every one you need |
| ALB timeout | Not set by the chart | Raise the idle timeout to 600 s for long completions |
| TLS | Ships a default certificate **and private key** | Always replace them. Every copy of the chart has the same key |
| Master key | Generated on install, then read back from the cluster | With GitOps, create the secret yourself and set `api.masterKeyExistingSecret` |

The master key point matters. Tools that render charts without access to the cluster can't read the
existing key, so they generate a new one each time, which makes stored credentials unreadable.

### GPUs

Triton and vLLM each request one `nvidia.com/gpu`, and the chart has options for them to share a card.
Use `g6e` (L40S) nodes and the NVIDIA device plugin. The chart's tuning profiles cover the RTX PRO 6000
and B200, so expect to adjust the values for an L40S. Its default profile assumes 96 GB per card.

## Suggested build order

1. ECR repositories and image push
2. EKS cluster, load balancer controller and EFS CSI driver
3. RDS, ElastiCache and secrets
4. CPU-only install, then the same health checks as the Docker Desktop variant
5. Licence import and an end-to-end prompt test
6. GPU nodes and GPU inspection

## Decisions to make first

- How is the chart delivered: directly with Helm, or through a GitOps platform?
- RDS and ElastiCache, or the bundled databases for a simpler lab?
- Public or internal load balancer? For a gateway holding provider credentials, internal is the safer
  default.
