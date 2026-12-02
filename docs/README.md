# Start here: documentation guide

This project has one ZIP and one deployment flow. You do not need to read every guide before starting. Choose the path that matches your task.

![Project flow: image publication and application deployment](images/appgateway-package-flow.svg)

## Deploy App Gateway

1. Read the [project overview](../README.md) for the Normal/HA, Compute/Container, and sample/custom choices.
2. Complete the [prerequisites](prerequisites.md) checklist for IAM, Vault, OCIR, network, and permissions.
3. Choose **one** runtime guide: [Compute Instance](compute-deployment-runbook.md) or [Container Instance](container-deployment-runbook.md). Each covers a single node and two-node HA.
4. If deploying two nodes or using an OCI Load Balancer, also read [HA and Load Balancer deployment](ha-deployment.md) before running bootstrap.
5. For the sample header app, leave the three bundled application files unchanged. For a real application, use [custom application configuration](custom-application.md) before bootstrap.

The [detailed deployment flowchart](images/appgateway-deployment-flow.svg) is a visual companion to these steps. Start the generated DevOps pipeline manually after the source has been published.

## Publish an App Gateway image

If a suitable approved image is **already in private OCIR**, skip this section and follow **Deploy App Gateway** above. Otherwise, the image-release owner follows the [image-publication runbook](../release/docs/appgateway-image-publication-runbook.md) first. Image publication and application deployment are separate activities inside the same project ZIP.

## Troubleshoot or update an environment

Use the **Run and verify** and **Updates and cleanup** sections of the selected runtime guide. For LB backend health and failover, use the [HA guide](ha-deployment.md). For application URL patterns and identity headers, use the [custom application guide](custom-application.md).
