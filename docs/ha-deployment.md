# High-availability deployment

Set `deployment_topology` to `HA`, choose `Compute Instance` or `Container Instance`, and provide a private `subnet_id`. Set `assign_public_ip` to `false`. Provide `availability_domain` and `secondary_availability_domain`; the latter can be the same AD in a one-AD region, but this release does not automatically separate fault domains.

Choose one `access_mode`:

- `New OCI Load Balancer`: supply `lb_subnet_id` for a public regional subnet. The pipeline creates the public LB, HTTPS listener, rule set, backend set, health check, and two private-IP backends.
- `Existing OCI Load Balancer`: supply `existing_load_balancer_id`. Bootstrap reads its single regional public subnet from OCI. The pipeline creates a dedicated listener, backend set, and two private-IP backends. It fails if the listener port is occupied. It does not update unrelated listeners. A multi-subnet existing LB is not supported in this release.

Use `lb_listener_port=4443`; this release requires the landing URL and App Gateway backend to use port 4443 as well. The LB uses the self-signed App Gateway certificate for smoke mode; browsers will warn. In custom mode select an existing OCI Certificates Service certificate through `lb_certificate_id`. Both runtimes use local copies of the same wallet and internal TLS material. Oracle's [App Gateway HA guidance](https://docs.oracle.com/en-us/iaas/Content/Identity/appgateways/set-high-availability.htm) specifies the same IAM App Gateway registration, client ID, and secret for both nodes. Do not create a second registration for the second node.

The LB health checker is HTTP over the backend SSL connection at `/cloudgate/v1/about`; the rule set adds `is_ssl: ssl`. Verify both backends healthy before testing authentication. OCI LB access rules and the private runtime subnet must permit LB-to-runtime traffic. A private subnet also needs outbound connectivity to IAM and required OCI services, normally through NAT and/or Service Gateway routes according to the tenancy network design.

Changing an existing Normal deployment to HA is not supported; create a separate deployment. An OCI LB only provides App Gateway tier failover. The protected application and its origin path require their own HA design.

Before changing the image version of a running HA deployment, review Oracle's [HA upgrade guidance](https://docs.oracle.com/en-us/iaas/Content/Identity/appgateways/upgrade-for_cloudgate.htm). Different App Gateway versions can be incompatible with each other's session data; publishing a new image alone does not update existing nodes.

## Select one of four HA paths

| Runtime | Sample application | Custom application |
| --- | --- | --- |
| Two Compute VMs | Keep all three config files unchanged; each VM runs the sample service | Edit all three files; neither VM runs the sample service; supply an existing origin |
| Two Container Instances | Keep all three config files unchanged; each instance includes the sample container | Edit all three files; neither instance includes the sample container; supply an existing origin |

Each row works with a **new** or **existing** public OCI LB. Use `runtime_type` to choose the row, `deployment_topology=HA`, and `access_mode` to choose the LB. Use the [Compute](compute-deployment-runbook.md) or [Container](container-deployment-runbook.md) runbook for extraction, bootstrap, and pipeline steps. There is one project ZIP and one `scripts/bootstrap-devops.sh` for all paths.

Before bootstrap, verify the runtime subnet is regional, private, and in the same VCN as the public LB subnet. Enter two AD values; use different ADs where available. A region with one AD can place both nodes in that AD, but this version does not assign separate fault domains. For an existing LB, select one with a single regional public subnet and a free `4443` listener port. Bootstrap derives its subnet; do not copy it into `lb_subnet_id`. The deployment creates only its own named listener, rule set, backend set, certificate (smoke mode), and backend entries. Custom mode requires an existing OCI Certificates Service certificate OCID for the new listener.

After the DevOps run succeeds, verify **both** runtime instances, **both** App Gateway processes/containers, and both LB backend Health values. The health endpoint is `/cloudgate/v1/about`; an instance marked Active but unhealthy does not meet the HA objective. Test authentication through the public LB hostname. In an approved test window, make one backend unavailable and confirm the other remains Healthy and serves a fresh sign-in; restore the first backend afterward. This proves App Gateway tier failover only. The origin application, IAM domain, DNS, and LB are separate dependencies.

## HA smoke test using an existing private image

If the versioned App Gateway image is already in private OCIR, do not recreate the release platform. Start with the deployment project ZIP and its `deployment.example.json` file. Keep the sample files under `pipeline-source/config/` unchanged.

In your copy of `deployment.example.json`, set `deployment_topology` to `HA`, choose `runtime_type` as `Compute Instance` or `Container Instance`, set `access_mode` to `New OCI Load Balancer` or `Existing OCI Load Balancer`, set `assign_public_ip` to `false`, and supply a private runtime `subnet_id`. Supply both availability domains; use different ones where the region permits. For a new LB, supply a public `lb_subnet_id`; for an existing LB, also supply `existing_load_balancer_id`. Keep `lb_listener_port` at `4443`. Set the compartment, IAM domain URL, Vault/key, image repository path/tag, and Compute image OCID if applicable. The bootstrap asks for IAM administrator and OCIR credentials interactively.

Review the [deployment prerequisites](prerequisites.md), including the deployment DevOps dynamic group and its policies. The release-platform dynamic group does not grant deployment-runner access. Then run `bash scripts/bootstrap-devops.sh --settings deployment.json` from the extracted project root. After source publication succeeds, open the reported DevOps pipeline and choose **Start manual run**.

Confirm the build succeeds, both runtimes are active, and both LB backends are healthy. Test the application hostname in a browser. An unauthenticated request should redirect to the selected IAM domain; finish sign-in and confirm the sample header app loads. A successful Terraform apply by itself does not prove that both backends can serve authenticated traffic.
