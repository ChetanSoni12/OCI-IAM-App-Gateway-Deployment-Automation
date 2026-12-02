# OCI IAM App Gateway deployment

OCI IAM App Gateway lets an application delegate authentication to an OCI IAM Identity Domain and receive identity headers after sign-in. This is the complete project for image publication and application deployment. It extends the single-node workflow with a two-node HA option; the same source and bootstrap are used for every path below.

An approved, versioned App Gateway image is published to private OCIR using `platform/` and `release/`. For each environment, the operator supplies a JSON settings file and three application configuration files. The bootstrap creates an isolated OCI DevOps project and pipeline. After the operator starts a manual build run, DevOps creates the IAM objects, wallet, TLS material, and selected OCI runtime. Customer credentials are not baked into the reusable image.

**First time here?** Follow the [documentation guide](docs/README.md) to find only the guides needed for your deployment.

![OCI IAM App Gateway project flow](docs/images/appgateway-package-flow.svg)

The flow above shows both jobs in this project. Image publication is done when a suitable approved version is not yet in private OCIR; application deployment is repeated for each isolated environment. The [deployment flowchart](docs/images/appgateway-deployment-flow.svg) shows the bootstrap and manual build run in more detail.

## Project contents

| Path | Purpose |
| --- | --- |
| `platform/` and `release/` | Release infrastructure, source, and the [image-publication runbook](release/docs/appgateway-image-publication-runbook.md) |
| `scripts/bootstrap-devops.sh` and `foundation-stack/` | Collect deployment inputs and create one DevOps project, repository, pipeline, logs, Vault credential secrets, and state bucket per environment |
| `pipeline-source/` | Code published to the deployment repository; configures IAM, wallet/TLS, and the selected runtime |
| `deployment.example.json` | Template for one environment's non-secret deployment choices |
| `docs/` | [Prerequisites](docs/prerequisites.md), [Compute](docs/compute-deployment-runbook.md), [Container](docs/container-deployment-runbook.md), [custom application](docs/custom-application.md), and [HA/LB](docs/ha-deployment.md) guides |

`oci-iam-appgateway-normal-ha-stack.zip` is the full project distribution. There is no separate HA, Compute, Container, or pipeline-source ZIP to choose for a new deployment. Upload the same ZIP for a different environment and give that environment its own deployment name and settings file.

## Deployment choices

| Topology | Runtime | Access |
| --- | --- | --- |
| Normal | One Compute or Container Instance | Public direct, new OCI public LB, existing OCI public LB, or externally managed routing |
| HA | Two Compute or Container Instances | New or existing OCI public LB only; runtimes use a private subnet |

For HA, both nodes use the same IAM App Gateway registration and local copies of its wallet. The backend application is not duplicated by this project. A custom application's origin must be reachable from both nodes. The topology is fixed when first deployed; changing Normal to HA is a future enhancement.

## Supported deployment paths

Choose **one** value from each column. All combinations in a row are configured through the same `deployment.json` and `pipeline-source/config/` files; there is no separate HA ZIP.

| Topology | Runtime | Application | Access choices |
| --- | --- | --- | --- |
| Normal (one node) | Compute Instance | Sample or custom | Public direct, new OCI LB, existing OCI LB, or externally managed routing |
| Normal (one node) | Container Instance | Sample or custom | Public direct, new OCI LB, existing OCI LB, or externally managed routing |
| HA (two nodes) | Compute Instance | Sample or custom | New OCI public LB or existing OCI public LB |
| HA (two nodes) | Container Instance | Sample or custom | New OCI public LB or existing OCI public LB |

The sample application is selected by leaving all three bundled configuration files unchanged. Editing any one selects custom mode and omits the sample backend. For custom mode the origin application already exists; this project does not deploy PeopleSoft, OAS, JDE, or another customer application.

## What the deployment creates

The bootstrap creates the isolated DevOps foundation and records credentials as Vault secrets. A manual pipeline run creates the target Identity Domain Enterprise Application, protected resources and header mappings, App Gateway registration, wallet, and TLS material. Terraform deploys one or two instances of the chosen runtime, its runtime network rules, and the selected OCI LB resources or backend attachment. In sample mode it also deploys the header sample. A custom deployment connects to a customer-owned origin instead.

The pipeline does not create the customer's application or change public DNS. A new OCI LB is provisioned by the deployment; an existing OCI LB remains customer-owned. See [HA/LB deployment](docs/ha-deployment.md) for the exact listener and backend-set behavior.

**Existing LB behavior differs by topology:** Normal adds one private-IP backend to a named, existing backend set; the customer-owned listener and its TLS/header settings must already be suitable. HA creates a dedicated listener and backend set on the selected public LB, then adds both private-IP backends. It requires an unused listener port. Neither path replaces unrelated LB resources. See [HA deployment](docs/ha-deployment.md) and the [prerequisites](docs/prerequisites.md#network-requirements).

## Prepare

1. Confirm the versioned App Gateway image is in your private OCIR repository. If it is not, use the [image-publication runbook](release/docs/appgateway-image-publication-runbook.md) to create the shared release platform and publish it first.
2. Review [prerequisites](docs/prerequisites.md), including DevOps dynamic-group policies, network routes, Vault, and certificate requirements.
3. Copy `deployment.example.json` to a deployment-specific JSON file and fill in your tenancy values. Do not put passwords, client secrets, or OCIR auth tokens in this file.
4. For the sample header application, leave the three `pipeline-source/config/` files unchanged. For a custom application, edit `application.properties`, `app_resources.csv`, and `header_mappings.json`; see [custom configuration](docs/custom-application.md).
5. Keep the landing URL on HTTPS port `4443`. This release does not configure a different frontend/backend port pair.

The files you edit for each deployment are:

| File | Purpose |
| --- | --- |
| `deployment.json` (copied from `deployment.example.json`) | Topology, runtime, compartment, VCN subnet, LB choice, Vault/key, IAM domain URL, image path/tag, and optional Compute SSH |
| `pipeline-source/config/application.properties` | Application name, HTTPS landing URL, origin URL, and App Gateway TLS selection |
| `pipeline-source/config/app_resources.csv` | Protected/public URL patterns and access modes |
| `pipeline-source/config/header_mappings.json` | Identity headers sent to the origin |

Only the JSON file contains infrastructure choices. The three files under `pipeline-source/config/` stay unchanged for the sample. Use [custom application configuration](docs/custom-application.md) for a real origin. Credentials are entered at bootstrap and stored in the selected Vault; do not write them into these files.

## Deploy

Run from the project root in OCI Cloud Shell or a workstation configured with OCI CLI, Terraform, Git, jq, Python 3, and access to the selected tenancy:

```bash
bash scripts/bootstrap-devops.sh --settings deployment.json
```

The script validates the configuration, asks for the IAM administrator client ID and secret plus OCIR username and auth token without storing them in the JSON file, creates Vault secrets, creates the isolated DevOps foundation, and publishes the bundled source into its OCI Code Repository. Authenticate the Git push with an OCI auth token when prompted. Open the output DevOps build pipeline and choose **Start Manual Run**. Do not start the run before source publication succeeds.

For a later source/configuration update, use `bash scripts/bootstrap-devops.sh --repository-url '<repository URL>'`; do not repeat the initial bootstrap merely to publish files. Repeating the initial bootstrap creates new credential secrets. The source-only command updates the existing repository without creating a second project. Review the pipeline parameters before the next manual run.

The DevOps run writes runtime Terraform state to a private Object Storage bucket. This is **not Resource Manager state**. Terraform run by DevOps tracks Compute or Container Instances, NSGs, LB resources, and backend attachments there. IAM-domain objects are tracked separately in deployment metadata. A failed run is investigated in the DevOps build log and must not be described as a completed deployment.

Treat the state bucket as sensitive: Terraform can retain Vault secret bundle data, including wallet and TLS material, in state. Restrict bucket access, protect its backups, and do not publish state or DevOps logs containing secret material to Git or support tickets.

For a new environment, choose a new `deployment_name` and repeat bootstrap. For a source or application-file update to an existing environment, use the `--repository-url` form above and start another run in that environment's pipeline. The same project source can therefore serve separate development, test, and production environments without sharing runtime state. Do not change a running deployment from Normal to HA; deploy HA under a separate name.

## Verify

- Confirm the build run succeeds and the App Gateway registration and Enterprise Application are active in the target domain.
- Check that the expected one or two runtimes are active.
- For LB mode, verify the listener, backend set, backend health, and certificate. The LB uses `/cloudgate/v1/about` on the App Gateway backend port.
- Test the public application hostname and complete an IAM sign-in. The sample backend should show forwarded headers. A custom application's backend must be online for a complete browser test.

See [Compute deployment](docs/compute-deployment-runbook.md) and [Container deployment](docs/container-deployment-runbook.md) for runtime troubleshooting. HA Compute and Container Instance smoke modes have been exercised in OCI with both LB backends healthy and an IAM redirect observed. The Compute test required manual recovery from a stalled firewall command; the updated automatic firewall retry logic and existing-LB mode still require live validation before production use.

Start with [deployment prerequisites](docs/prerequisites.md). Then follow the [Compute runbook](docs/compute-deployment-runbook.md) or [Container runbook](docs/container-deployment-runbook.md); each covers one-node and HA deployment. Use the [HA guide](docs/ha-deployment.md) for LB-specific preparation and checks. When the approved image does not yet exist, an image-release owner follows the [image-publication runbook](release/docs/appgateway-image-publication-runbook.md) first.

For a Cloud Shell upload, `bash scripts/package-config-stack.sh` creates one ZIP beside this folder. Extract it into a new directory and run `scripts/bootstrap-devops.sh` from the extracted project root.
