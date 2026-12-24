# FortiAIGate deployment examples

How to deploy [Fortinet FortiAIGate](https://docs.fortinet.com/product/fortiaigate/8.0) 8.0.2 in
different environments, from a laptop lab to AWS.

FortiAIGate is an AI gateway. Applications, users and agents send their LLM requests to it instead
of straight to a model provider. It applies access control and guardrails, forwards what is allowed,
and logs the traffic.

> **Unofficial.** This is a community example, not a Fortinet product, and Fortinet does not support
> it. You need your own FortiAIGate release files and licence. This repository contains neither.

## Deployment variants

| Variant | Status | Good for | GPU inspection |
|---|---|---|---|
| [Docker Compose](deployments/docker-compose/README.md) | **Working** (8.0.2 build 0055) | The quickest start: one file and `docker compose up` | No, CPU-only |
| [Docker Desktop with Fortinet's CLI](deployments/docker-desktop/README.md) | **Working** (8.0.2 build 0055, Windows 11) | Staying on Fortinet's own tooling for upgrades and backups | No, CPU-only |
| [AWS ECS](deployments/aws-ecs/README.md) | Design only | Teams on AWS who don't run Kubernetes | Planned, on EC2 GPU instances |
| [AWS EKS](deployments/aws-eks/README.md) | Design only | Production; closest to Fortinet's Helm chart | Planned, on GPU nodes |

Start with Docker Compose. The AWS variants build on the same
[architecture and shared requirements](docs/architecture.md).

## Use case: a governed entry point for LLM traffic

A team has several applications calling model providers directly, each with its own API key. Nobody
can say which data leaves the company, or what it costs. With a gateway in front:

1. Provider credentials live in the gateway, not in each application.
2. Applications call `https://<gateway>/ai/...` with a key issued by the gateway.
3. Prompts and responses are checked against guardrails before they are passed on.
4. Requests are logged in one place, and can be forwarded to a SIEM over syslog.

## CPU-only or GPU?

| Capability | CPU-only | With a supported GPU |
|---|---|---|
| WebUI, management API, routing, logging | Yes | Yes |
| Pattern (regex) guardrails | Yes | Yes |
| ML-based sensitive-data detection (Triton) | No | Yes |
| Natural-language policies (vLLM) | No; these detectors **fail closed** | Yes |

Check the supported GPU list in the
[architecture notes](docs/architecture.md#gpu-support) before you buy or rent one. Many common cards
are not on it.

## What is not in this repository

Fortinet's images, Helm chart, deployment CLI, documentation and licence files. Download them from
[Fortinet Support](https://support.fortinet.com) under your own agreement. `.gitignore` blocks the
usual file names, but check `git status` before you push.

FortiAIGate, FortiCare and FortiGuard are trademarks of Fortinet, Inc.
