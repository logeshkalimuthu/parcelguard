# Five-minute project demonstration

**0:00 to 0:45 · Show the business problem.** Open the [public desk](https://logeshkalimuthu.github.io/parcelguard/). Quote a standard 2 kg parcel from Chennai to Mumbai. The total should be ₹148.68. Select New Delhi, 30 kg and Express to get ₹1,708.64. Explain that a ₹10 overcharge can return HTTP 200. The demo uses illustrative rates and never takes payment.

**0:45 to 1:45 · Show the failure.** Run `.\start.ps1 -Monitoring` on Windows before the presentation. Open the [local release lab](http://127.0.0.1:8080/#lab). Choose **Heavy parcel overcharge** and run it. Four preview prices pass. The active check expects 170864 paise and receives 171864. The router switches back to blue and verifies five quotes again. Try **Correct prices** to show a promotion. This rehearsal runs local HTTP handlers. The next step demonstrates the real Kubernetes controller.

**1:45 to 3:00 · Show cluster evidence.** In the [successful CI job](https://github.com/logeshkalimuthu/parcelguard/actions/runs/52076363379/job/161022860971), expand the rollout test. Find the lines about GitOps sync, promotion, rollback and replacement. Show the failed post-promotion AnalysisRun next to the successful preview for the same revision. Show 6 ready replicas and 407,235 responses with zero failures during the load phase.

**3:00 to 4:00 · Show monitoring.** Open [Grafana](http://127.0.0.1:3030/d/parcelguard/shipping). If it is quiet, run the load command in the [guide](operations.md). Explain why the 60-second rate graph smooths an eight-second burst. Prometheus server-side timing excludes the round trip. The verifier and load client include it.

**4:00 to 5:00 · Discuss engineering tradeoffs.** Show the [diagram](architecture.svg). Explain the difference between a service-selector rollback and reverting desired state in Git, the extra capacity blue-green consumes, and why the AWS profile was validated without paid infrastructure.

## Resume

**ParcelGuard | Go, Kubernetes, Terraform, Jenkins, Argo CD, Argo Rollouts, Prometheus, Grafana**

- Built a shipping API and blue-green delivery pipeline that caught an incorrect HTTP 200 price and automatically restored the stable Kubernetes release.
- Verified pod replacement and HPA scaling from 2 to 6 replicas in a disposable cluster. Recorded 407,235 synthetic requests with zero failures in a 105-second load test.
- Published a Go WebAssembly demo and validated an AWS EKS and ECR configuration with Terraform mock tests, budget alerts and restricted API access.

## Interview questions

**Why use Go and a single service?** The rate engine is deterministic. Sharing it between HTTP and WebAssembly prevents browser and server tariff drift. One service makes release and scaling behavior easier to isolate.

**Why integer paise?** Financial totals should not depend on binary floating-point rounding. Compute the subtotal in paise and round the illustrative tax once. Test the one-gram change from 500 to 501 grams.

**What detects a silent pricing bug?** A separate Job submits known requests and compares the response to hand-calculated totals and transit days. It never imports the pricing implementation. A reviewed verifier image can remain pinned while the candidate changes.

**Can anyone receive a bad quote?** Yes, during the interval between promotion and a failed active check. The demonstration deliberately reserves the heavy-parcel case for that window. A real release should also test all known high-value cases before switching. Add shadow requests and transaction reconciliation for risks a finite suite misses.

**Why warm up the connection?** The first CI run measured 1,008 ms including initial setup. Readiness now has its own two-second bound. All price checks retain the 750 ms deadline. Cold connections still matter to users and deserve separate instrumentation.

**Why no Istio or Ansible?** Blue-green uses ordinary Kubernetes Service selectors. There is no weighted-routing requirement or long-lived application host to configure. Adding either would increase resource use and operational surface.

**How do Argo CD and Rollouts cooperate?** Argo CD applies the chart from Git. Rollouts updates the Service hash and orchestrates Jobs. HPA changes replicas. Argo CD ignores those two dynamic fields during reconciliation. Git still specifies the intended image.

**Why can the pipeline be green when an AnalysisRun failed?** The failing revision is deliberate. CI verifies both the negative decision and return of the active Service selector to the exact last stable ReplicaSet, then requires successful recovery and subsequent load.

**Does HPA add EC2 instances?** No. HPA changes the Rollout replica count. The AWS profile limits the managed node group to two nodes. Insufficient capacity leaves pods pending. Cluster Autoscaler or Karpenter would require their own spending limits.

**What would you change for production?** Private nodes, identity-aware HTTPS ingress, workload identity for CNI, external alert routing, replicated telemetry, an independent verifier release policy, immutable backups and measured cross-zone recovery targets.
