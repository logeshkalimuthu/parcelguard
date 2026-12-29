# ParcelGuard

[![Verify delivery](https://github.com/logeshkalimuthu/parcelguard/actions/workflows/verify.yml/badge.svg)](https://github.com/logeshkalimuthu/parcelguard/actions/workflows/verify.yml) · [Try the shipping calculator](https://logeshkalimuthu.github.io/parcelguard/) · [System design](docs/architecture.md)

A shipping API can return **HTTP 200** and still charge the wrong amount. ParcelGuard uses independent price checks to decide whether a Kubernetes release should keep serving traffic.

## Reproduce a rollback

Use Python 3.14 in a virtual environment.

```sh
python -m pip install -r requirements.txt
python -m unittest -v
python app.py
```

Open the [local release lab](http://127.0.0.1:8080/#lab) and choose **Heavy parcel overcharge**. Four preview checks pass. The fifth check sends a 30 kg express parcel to New Delhi. The candidate quotes ₹1,718.64 instead of ₹1,708.64. The router switches back and verifies the previous release.

![Local release rehearsal showing the rollback decision](docs/images/rollback.png)

## Inspect the implementation

| Question | Evidence |
| --- | --- |
| How are quotes calculated? | [Python rate engine](pricing.py) uses integer paise and 500 g bands. |
| Who checks the result? | [Independent HTTP verifier](verify.py) compares price, transit time and latency with known cases. |
| What changes in Kubernetes? | [Argo Rollouts analysis](deploy/chart/templates/analysis.yaml) runs checks around promotion. The [cluster test](scripts/cluster-test.sh) exercises recovery. |
| How is infrastructure tested? | [Terraform tests](infra/tests/safety.tftest.hcl) check the AWS configuration with mocks. |
| How do I inspect metrics? | [Prometheus rules](monitoring/rules.yml) and a [Grafana dashboard](monitoring/dashboard.json) track the service. |

The browser demo uses a generated rate table. The local lab runs separate HTTP handlers. The [delivery workflow](.github/workflows/verify.yml) exercises Kubernetes in a disposable cluster. None of these require a paid AWS deployment.

The delayed check deliberately illustrates a risk. A bad quote can reach users between promotion and rollback. In production, test known expensive cases before switching traffic as well.
