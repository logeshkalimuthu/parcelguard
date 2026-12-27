# Why a pricing gate?

The brief by Riya Ranjan covers ten projects across AWS, Azure and Google Cloud. I chose one failure a final-year demonstration can reproduce without customers or a paid account. A flawed deployment can be fast, reachable and financially wrong. HTTP status codes, liveness probes and CPU graphs alone do not detect it.

| Idea from the brief | Assessment and decision |
|---|---|
| Static hosting | A basic exercise on its own. GitHub Pages hosts the browser-only Go build so a recruiter can try real calculations. |
| Three-tier app | Useful for transactional data. A deterministic rate calculator can avoid data retention and schema migration risk. |
| Autoscaling and load balancing | Keep both, using Kubernetes Services and a CPU-based HPA. Verify the scale event under real traffic. |
| Serverless contact form | Unrelated to a release decision. Omit the form and customer information. |
| Terraform and Ansible | Retain Terraform for AWS. Managed nodes and immutable containers avoid additional host configuration. |
| Managed Kubernetes | Define EKS with Terraform and exercise the same chart in disposable kind clusters. |
| Prometheus, Grafana and EFK | Keep metrics and dashboards. Use Alloy and Loki for structured shipping logs with namespace-scoped read access. |
| Jenkins pipeline | Separate testing and a gated registry release from infrastructure changes. No unattended AWS apply. |
| GitOps | Argo CD fetches desired chart state. The release proposal is a digest change, not a remote shell into Kubernetes. |
| Blue-green and canary | Use blue-green to give the verifier one unambiguous target. A separate active check tests an edge case and triggers rollback. |

## Research that informed the implementation

- [Google Online Boutique](https://github.com/GoogleCloudPlatform/microservices-demo) demonstrates shipping as a well-defined service. Here the single quote boundary makes pricing invariants independently testable.
- [AWS EKS Workshop](https://github.com/aws-samples/eks-workshop-v2) separates networking, automation and security labs. The infrastructure, bootstrap and release permissions here follow that separation.
- [Argo Rollouts demo](https://github.com/argoproj/rollouts-demo), [blue-green behavior](https://argo-rollouts.readthedocs.io/en/stable/features/bluegreen/) and [Job analysis](https://argo-rollouts.readthedocs.io/en/stable/analysis/job/) informed the active and preview checks. ParcelGuard evaluates price, transit days, revision and response time.
- [kube-prometheus](https://github.com/prometheus-operator/kube-prometheus) illustrates integrating alerts, dashboards and Kubernetes discovery. A PodMonitor avoids counting the same pods twice when both Services point to a stable release.

The customer scenario, UI, tariff fixtures, tests and release lab are original. No third-party PDF or source repository is redistributed.
