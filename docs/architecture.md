# ParcelGuard architecture

A quote can return HTTP 200 and still lose money. Each release has to reproduce independently specified prices, delivery times and a latency objective over real HTTP before and after promotion. The probe is a separate process. Blue-green releases let one selector route all new traffic to the last healthy version after a failed check.

```mermaid
flowchart LR
  Commit[GitHub] --> CI[Jenkins tests and scans]
  CI -->|push immutable image| Registry[ECR]
  CI -->|review release digest| Commit
  Commit --> CD[Argo CD]
  CD -->|reconcile Helm| R[Argo Rollouts]
  R -->|select| A[Active service]
  R -->|select| P[Preview service]
  U[Browser via port-forward] --> A
  A --> Blue[Stable pods]
  P --> Green[Candidate pods]
  Registry -.pull.-> Green
  R --> J[AnalysisRun and Job]
  J -->|pre| P
  J -->|post| A
  J -->|exit status| R
  H[Metrics Server and HPA] -->|scale| R
  Blue -->|metrics| M[Prometheus]
  Green -->|metrics| M
  M --> G[Grafana]
  Blue -->|JSON stdout| Logs[Central log collector]
  Green -->|JSON stdout| Logs
```

## Trust and failure boundaries

The service is stateless. Tariffs use integer paise, fictional Indian delivery zones and half-kilogram increments. No addresses, accounts, external rates or database are required. The browser and API share a single origin. The app needs no cloud identity or Kubernetes API access. The probe gets a fixed cluster service name and no credentials. Version and fault mode are deployment settings. No public fault-injection endpoint exists.

Terraform owns the AWS network, IAM, ECR, cluster, node group and budget. Cluster bootstrap installs controllers. Argo CD owns desired application resources. Rollouts owns service revision selectors. HPA owns replica count. Keeping the last two fields out of Git reconciliation prevents a controller fight.

Local mode runs the same service and verifier without a cluster. The release rehearsal starts isolated loopback HTTP servers, changes an in-process route and records the decision. Only the cluster drill validates Kubernetes reconciliation and rollback.
