# Compute deployment

Compute runs the approved App Gateway image with Podman on Oracle Linux 8 x86_64. The Terraform runtime shape is `VM.Standard.E4.Flex`. HA uses two independent VMs. Each VM retrieves the same wallet, internal TLS material, and OCIR credentials from OCI Vault during cloud-init. The project does not install App Gateway directly on the host OS.

## Inputs

Set `runtime_type` to `Compute Instance` in `deployment.json`. Supply `compute_image_ocid` for a current Oracle Linux 8 x86_64 platform image in the deployment region. The Console's **Create instance > Change image > Oracle Linux 8** selector shows the compatible image OCID; cancel the manual instance creation after recording it. The image must match `VM.Standard.E4.Flex`. [OCI platform images](https://docs.oracle.com/en-us/iaas/Content/Compute/References/images.htm)

Optional SSH: set `enable_compute_ssh=true` and `compute_ssh_public_key_file` to an existing OpenSSH `.pub` file. Set `compute_ssh_allowed_cidr` to the actual source of traffic reaching the VM: the administrator's public `/32` for direct access, or the Bastion private endpoint `/32` for OCI Bastion access. Bastion is only needed when SSH is enabled for a private VM (always HA, or Normal with private access); this project does not create one. Use an RSA key if the client environment rejects Ed25519 in FIPS mode.

For HA, set `deployment_topology=HA`, choose a private subnet and new or existing OCI public LB, and provide both availability domains. See [HA deployment](ha-deployment.md). For Normal mode, one VM is deployed with the selected access mode.

## Step-by-step deployment

1. Complete the [deployment prerequisites](prerequisites.md). Confirm the approved private OCIR image exists, the IAM administrator app and selected Vault/key are ready, and DevOps policies are in place. For HA, verify the private subnet can reach IAM, Vault, and OCIR and that the public LB is in the same VCN.
2. Obtain an Oracle Linux 8 **x86_64** platform image OCID in the deployment region. In OCI Console, start **Compute > Create instance > Change image**, select Oracle Linux 8, copy the image OCID, then cancel. Alternatively, in Cloud Shell run:

   ```bash
   oci compute image list --compartment-id '<compartment-ocid>' \
     --operating-system 'Oracle Linux' --operating-system-version '8' \
     --shape 'VM.Standard.E4.Flex' --lifecycle-state AVAILABLE \
     --sort-by TIMECREATED --sort-order DESC --limit 1 \
     --query 'data[0].{Name:"display-name",OCID:id}' --output table
   ```

3. Extract the full-project ZIP into a **new** Cloud Shell directory. Replace the filename with the archive you uploaded:

   ```bash
   work_dir="$HOME/appgateway-compute-$(date +%Y%m%d%H%M%S)"
   mkdir -p "$work_dir"
   unzip -oq "$HOME/oci-iam-appgateway-normal-ha-stack.zip" -d "$work_dir"
   cd "$work_dir/oci-iam-appgateway-normal-ha-stack"
   cp deployment.example.json deployment.json
   ```

4. Edit `deployment.json` with your values. Set `runtime_type` to `Compute Instance` and `compute_image_ocid` to the OCID from step 2. `container_size` is a project OCPU/memory profile, not an OCI shape name.

   | Choice | Normal, one VM | HA, two VMs |
   | --- | --- | --- |
   | `deployment_topology` | `Normal` | `HA` |
   | `access_mode` | Public direct, new OCI LB, existing OCI LB, or External Load Balancer | New or existing OCI LB |
   | `subnet_id` | Public for direct access; private for OCI LB access | Regional private subnet that prohibits public IPs |
   | `assign_public_ip` | `true` only for Public direct | `false` |
   | `secondary_availability_domain` | Ignored | Second VM's AD; use another AD when available |
   | `lb_subnet_id` | Only for a new OCI LB | Only for a new OCI LB; existing-LB subnet is read from OCI |
   | `existing_load_balancer_id` | Existing-LB mode only | Existing-LB mode only |
   | `existing_load_balancer_backend_set_name` | Existing-LB mode only | Not used; a new set/listener is created on the LB |

5. For smoke mode, leave all three `pipeline-source/config/` files unchanged. For a real application, edit them as described in [Custom application configuration](custom-application.md). A custom deployment using a new LB or HA existing LB requires `lb_certificate_id` for an OCI Certificates Service certificate. A Normal deployment attaching to an existing LB uses its preconfigured listener certificate. Smoke mode uses a generated self-signed certificate.
6. Optional SSH: set `enable_compute_ssh=true`, provide an OpenSSH `.pub` path in `compute_ssh_public_key_file`, and allow the actual SSH source in `compute_ssh_allowed_cidr` (ideally `/32`). For OCI Bastion, use its private endpoint IP here and allow the administrator's public IP on the Bastion itself. A private instance also needs a private network path. Cloud Shell Private Network Access supplies that path but not a missing login key; OCI Bastion Managed SSH can supply a temporary key when the Bastion agent plugin is running. [OCI Bastion Managed SSH](https://docs.oracle.com/en-us/iaas/Content/Bastion/Tasks/create-session-managed-ssh.htm)
7. From the project root run `bash scripts/bootstrap-devops.sh --settings deployment.json`. Enter the IAM administrator client ID/secret and OCIR username/auth token when prompted. Authenticate the source push with your OCI DevOps Git username and Git auth token. Wait for **source and configuration were published**. If only the Git push fails, correct authentication and run `bash scripts/bootstrap-devops.sh --repository-url '<printed-repository-url>'`; do not repeat initial bootstrap just to publish files.
8. In OCI Console, open **Developer Services > DevOps > Projects**, select the generated project/pipeline, choose **Start manual run**, verify `OPERATION=APPLY` and the pre-filled values, then run it. Compute cloud-init may continue after the DevOps build reports success.

## Run and verify

After the build run, confirm one or two Compute instances exist as selected. On **every** VM, wait for `sudo cloud-init status --wait`, then check `systemctl is-active iam-appgateway` and `ss -ltn | grep ':4443 '`. Smoke mode also requires `iam-appgateway-sample` to be active; custom mode must not deploy it. For LB access, verify the listener, certificate, backend set, and **Health = Healthy** for every backend. `Active` alone is not a health result. DNS must point the landing hostname to the public IP of the LB or direct VM; this project does not change DNS.

Before DNS is configured, smoke mode can be checked with the configured hostname and public IP:

```bash
curl -k -I --resolve appgateway.example.com:4443:<public-ip> \
  https://appgateway.example.com:4443/
```

An unauthenticated sample request should redirect to the IAM domain. Complete sign-in in a browser and verify the header sample. A custom deployment needs its origin to be reachable from **both** VMs in HA; a placeholder origin proves provisioning only, not end-to-end access.

For troubleshooting, connect to the instance and inspect:

```bash
sudo cloud-init status --long
sudo tail -n 200 /var/log/iam-appgateway-bootstrap.log
sudo systemctl status iam-appgateway --no-pager
sudo journalctl -u iam-appgateway -n 100 --no-pager
sudo podman ps -a
sudo firewall-cmd --list-ports
```

Cloud-init can take several minutes while installing packages and pulling the image. If App Gateway is active locally but the connection is refused, verify NSG/security-list rules and the host firewall for the backend HTTPS port. If the host cannot contact Vault, IAM, OCIR, or OCI authentication endpoints, check subnet DNS and egress routes. Do not publish client secrets or wallet contents in support logs.

### Stalled Compute bootstrap

If cloud-init stays in `running` after the image pull, inspect the process tree for a stalled `firewall-cmd --state`. This version bounds and retries firewall commands; older deployments may still contain an unbounded check. Use an authorized private access path, such as an OCI Bastion Managed SSH session. Cloud Shell Private Network Access can reach a private instance but does not supply an SSH login key if none was installed at launch.

```bash
sudo ps -eo pid,etime,cmd | grep '/var/lib/cloud/instance/scripts/part-001'
sudo pstree -ap <part-001-pid>
```

If an old firewall check is stuck, stop **only its `firewall-cmd` PID** and let the original script finish. Do not rerun bootstrap while its original process is active. Check `systemctl is-active iam-appgateway iam-appgateway-sample` and `ss -ltn` afterward. If the interrupted check caused the port step to be skipped, open the configured App Gateway backend port on the guest firewall, then verify the LB backend is Healthy:

```bash
sudo firewall-cmd --permanent --add-port=4443/tcp
sudo firewall-cmd --reload
```

Replace `4443` if the deployment uses a different backend port. An enabled backend is not necessarily healthy; check the LB's **Health** column.

Custom applications use the three [application configuration](custom-application.md) files and do not deploy a local sample backend.

## Updates and cleanup

To publish changes to the **same** environment, run `bash scripts/bootstrap-devops.sh --repository-url '<application-source-repository-url>'`, then start its existing pipeline. Initial bootstrap creates new credential secrets and should not be repeated only to update files. For a separate environment, use a distinct deployment name and JSON file. `OPERATION=DESTROY` removes pipeline-managed runtime resources, including backend attachments it created, but generated Vault secrets remain under Vault retention. The selected existing LB and any customer-owned listener/backend set or origin application remain customer-owned.
