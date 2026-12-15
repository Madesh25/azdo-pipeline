# Azure DevOps delivery pipeline

[![ci](https://github.com/Madesh25/azdo-pipeline/actions/workflows/ci.yml/badge.svg)](https://github.com/Madesh25/azdo-pipeline/actions/workflows/ci.yml)

A multi-stage Azure Pipeline that tests, scans and ships a container to Azure Container Apps, with staging and an approved production stage.

```mermaid
flowchart LR
  A[Push to main] --> B[Test: lint, unit tests, secret and config scan]
  B --> C[Build: image, vulnerability gate, SBOM, push]
  C --> D[Staging: deploy, smoke test, rollback]
  D --> E{Approval}
  E --> F[Prod: same image digest]
```

## Design choices

- **Build once, promote by digest.** Staging and prod run the exact same image.
- **No stored secrets.** The service connection uses workload identity federation, and the apps pull with a managed identity.
- **Scan before push.** A fixable HIGH or CRITICAL finding stops the image reaching the registry.
- **Pinned tools with checksums**, because Trivy releases were tampered with in March 2026.
- **Automatic rollback** to the previous image if the new version does not answer. It restores the image and version, not changes to `infra/app.bicep`.
- **Least scope.** The pipeline's identity is limited to one resource group.

## Set up

1. Push this folder to a GitHub repo.
2. Create an Azure DevOps organisation and project. Link your Azure subscription under Organization settings > Billing to get the free hosted job. If Parallel jobs still shows 0, request it at https://aka.ms/azpipelines-parallelism-request.
3. Run `az login`, then `./scripts/setup.sh <unique-acr-name>`. Put the same name in `acrName` in `azure-pipelines.yml` and push.
4. Project settings > Service connections > New > Azure Resource Manager. Choose workload identity federation, scope it to resource group `rg-portfolio-azdo`, and name it `sc-portfolio`.
5. Pipelines > Environments: create `staging` and `prod`. On `prod`, add an Approvals check and a Branch control check for `refs/heads/main`.
6. Pipelines > New pipeline > GitHub > your repo > Existing YAML file > `azure-pipelines.yml`. Permit the service connection and environments when asked.

## Drills

- **Gate:** add `urllib3==1.26.5` to `app/requirements.txt`. The build should fail before the push. Remove it.
- **Rollback:** after one good release, add `if os.getenv("APP_ENV") == "staging": raise SystemExit("drill")` under the imports in `app/app.py`. Staging should fail and return to the previous version. Remove it.

## Cost and teardown

Container Apps scale to zero here, but the Basic container registry bills daily even when idle. Check current prices, take your screenshots, then run `./scripts/destroy.sh`. It should end with `Clean`.

## What this project demonstrates

- A multi-stage Azure Pipeline: test, build, staging and production, written as YAML templates.
- Quality gates before anything ships: lint, unit tests, secret and config scans, and a vulnerability gate on the image.
- Supply-chain basics: an SBOM for every image, and production deploys the exact image digest that passed staging.
- Safe releases: a smoke test on staging with automatic rollback, and a manual approval before production.
- Infrastructure as code with Bicep for Azure Container Apps, plus scripted setup and teardown.

## What a successful run looks like

| Step | You should see |
|---|---|
| Setup | `scripts/setup.sh` creates the resource group, registry and container apps |
| All stages | Test, Build, Staging and Prod are green in one run |
| Prod approval | The Prod stage waits for approval, then deploys the same image digest as staging |
| Gate drill | Adding the old `urllib3` makes the build fail before the push |
| Rollback drill | A failing staging release returns to the previous version |
| Teardown | `./scripts/destroy.sh` ends with `Clean` |

## Local checks

```
pip install -r app/requirements-dev.txt
ruff check app && python -m pytest app/tests && bash tests/test_deploy.sh
```
