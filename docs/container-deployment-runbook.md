# Container Instance deployment

OCI Container Instances runs the approved private-OCIR App Gateway image without a managed VM. Normal mode creates one Container Instance; HA creates two independent Container Instances. Both receive the same IAM App Gateway registration and wallet content, but each has its own local mounted copy.

## Inputs

Set `runtime_type` to `Container Instance` and choose `container_size` as `Development`, `Standard`, or `Production`. These are project profiles, not OCI shape names. The runtime uses `CI.Standard.E4.Flex`; the profile determines OCPUs and memory. The approved OCIR image must be x86_64/amd64 for this shape.

For HA, set `deployment_topology=HA`, use a private runtime subnet, and choose `New OCI Load Balancer` or `Existing OCI Load Balancer`. See [HA deployment](ha-deployment.md). A private subnet needs routes to OCIR and the OCI IAM domain according to the customer's network design. Private-image pull also requires the OCIR username/auth token captured by bootstrap and stored in Vault.

## Step-by-step deployment

1. Complete the [deployment prerequisites](prerequisites.md). Confirm an approved **amd64** App Gateway image exists in private OCIR; the deployment IAM administrator app, Vault/key, DevOps permissions, VCN, and subnets are ready. OCI Container Instances cannot use an `arm64` image with `CI.Standard.E4.Flex`.
2. In OCI Cloud Shell, extract the full-project ZIP into a new directory. Replace the archive filename with the one you uploaded:

   ```bash
   work_dir="$HOME/appgateway-container-$(date +%Y%m%d%H%M%S)"
   mkdir -p "$work_dir"
   unzip -oq "$HOME/oci-iam-appgateway-normal-ha-stack.zip" -d "$work_dir"
   cd "$work_dir/oci-iam-appgateway-normal-ha-stack"
   cp deployment.example.json deployment.json
   ```

3. Edit `deployment.json`. Set `runtime_type` to `Container Instance` and select `container_size`. Leave `compute_image_ocid` and Compute SSH fields blank/false. Choose topology and access:

   | Choice | Normal, one Container Instance | HA, two Container Instances |
   | --- | --- | --- |
   | `deployment_topology` | `Normal` | `HA` |
   | `access_mode` | Public direct, new OCI LB, existing OCI LB, or External Load Balancer | New or existing OCI LB |
   | `subnet_id` | Public for direct access; private for OCI LB access | Regional private subnet that prohibits public IPs |
   | `assign_public_ip` | `true` only for Public direct | `false` |
   | `secondary_availability_domain` | Ignored | Second Container Instance's AD |
   | `lb_subnet_id` | Only for a new OCI LB | Only for a new OCI LB; existing-LB subnet is read from OCI |
   | `existing_load_balancer_id` | Existing-LB mode only | Existing-LB mode only |
   | `existing_load_balancer_backend_set_name` | Existing-LB mode only | Not used; a new set/listener is created on the LB |

4. For the sample header app, leave the three `pipeline-source/config/` files unchanged. For a real application, edit all three per [Custom application configuration](custom-application.md). A custom application using a new LB or HA existing LB needs `lb_certificate_id` for a matching OCI Certificates Service certificate. Normal existing-LB mode keeps its customer-owned listener and certificate. Smoke mode uses a generated self-signed certificate.
5. Run `bash scripts/bootstrap-devops.sh --settings deployment.json` from the project root. Enter the IAM administrator client ID/secret and OCIR username/auth token when prompted. The bootstrap stores them in the selected Vault, creates an isolated DevOps project and pipeline, and publishes source. When Git asks for credentials, use an OCI DevOps Git username and its Git auth token. Wait for **source and configuration were published**; if the push alone fails, fix Git authentication and republish with `bash scripts/bootstrap-devops.sh --repository-url '<printed-repository-url>'` rather than repeating initial bootstrap.
6. In OCI Console, open **Developer Services > DevOps > Projects**, choose the generated project and build pipeline, select **Start manual run**, review the pre-filled parameters (`OPERATION=APPLY`), and run it. A successful build is the first checkpoint, not proof that both containers and LB backends are healthy.

## Run and verify

After the build run succeeds, verify one or two Container Instances exist as selected and each `appgateway` container is Active. In smoke mode, each instance should also have an active `header-sample` container. In custom mode there must be **no** `header-sample` container. In the IAM domain, confirm the Enterprise Application and App Gateway registration are active and that resources/headers match the three config files. For LB access, check the listener, certificate, backend set, and **Health = Healthy** for every backend; `Active` alone is not a health result. The stack does not change DNS.

For the sample, test the landing hostname against the public Container IP (direct mode) or LB public IP before configuring DNS:

```bash
curl -k -I --resolve appgateway.example.com:4443:<public-ip> \
  https://appgateway.example.com:4443/
```

An unauthenticated request should redirect to the selected IAM domain. Complete sign-in in a browser and confirm the sample app displays identity headers. For a real application, verify its origin is reachable from **each** runtime subnet and test the protected paths and injected headers. A placeholder origin can prove provisioning, not application access.

Container Instances do not provide normal SSH access. Use the OCI Console container logs and work requests for troubleshooting. Check image architecture, private-OCIR authorization, wallet/TLS mounts, IAM connectivity, runtime NSG, LB backend port, and `/cloudgate/v1/about` health checks. Restarting a Container Instance can recreate its ephemeral storage; Vault remains the durable secret source. [OCI restart behavior](https://docs.oracle.com/en-us/iaas/Content/container-instances/restarting-a-container-instance.htm)

Troubleshoot in this order: inspect the DevOps build step and Terraform work request; confirm the private image tag and `amd64` architecture; check the container lifecycle and logs; verify Vault-sourced wallet/TLS mounts and IAM-domain connectivity; confirm subnet ingress from the LB and LB health-check port/path. For a `401 invalid_session`, compare runtime environment values, IAM App Gateway host, enterprise-app landing hostname, and wallet registration before changing networking. For a connection refusal, verify that the App Gateway process is listening and the backend health check can reach it.

Custom applications use the three [application configuration](custom-application.md) files and do not deploy a local sample backend.

## Updates and cleanup

To update source or the three application files for this environment, run `bash scripts/bootstrap-devops.sh --repository-url '<application-source-repository-url>'`, then start another run in its **existing** pipeline. Do not repeat initial bootstrap solely to publish files because it creates new credential secrets. Use a new deployment name for a separate environment. `OPERATION=DESTROY` removes pipeline-managed runtime resources; review Vault secret retention and any customer-owned LB or origin application separately.
