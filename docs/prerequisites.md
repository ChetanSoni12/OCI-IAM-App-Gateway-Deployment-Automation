# Deployment Prerequisites

Complete this checklist before running `bash scripts/bootstrap-devops.sh --settings deployment.json`.

## Approved Image Prerequisite

This deployment consumes an existing, approved App Gateway image. It does not
download App Gateway software from an IAM Identity Domain or build the shared
image.

- If the private OCIR repository already contains the approved versioned
  `amd64` image, record its repository path and tag and continue below.
- If the image is not available, a release administrator must first complete
  the [App Gateway image publication runbook](appgateway-image-publication-runbook.md).

Image publication is shared preparation and is normally performed once per
approved App Gateway version, not once per application deployment.

## Required OCI Resources

- OCI region and deployment compartment
- Availability domain
- Existing VCN and a runtime subnet chosen for the access mode
- Existing OCI Vault and active master encryption key
- Private OCIR repository containing the approved App Gateway image
- OCI IAM Identity Domain
- IAM confidential application authorized to administer App Gateway resources
- OCI username and auth token used for private OCIR login
- OCI DevOps Git username and a separate OCI auth token used as the HTTPS Git password
- Terraform, OCI CLI, Git, jq, Python 3, and `zip` (only when packaging locally)

Additional Compute requirements:

- Oracle Linux 8 x86_64 platform image OCID
- Compute runtime dynamic group and policy
- Optional RSA OpenSSH public key and trusted SSH source CIDR
- OCI Bastion or another private administrative path for a private subnet

Additional Container Instance requirement:

- Container Instance dynamic group and private-OCIR repository policy

## Values to Collect

| Category | Required values |
|---|---|
| Deployment | Region, compartment OCID, unique deployment name, Normal or HA topology, runtime type, availability domain(s) |
| Network | Runtime subnet OCID (not VCN OCID), access mode, public-IP choice, allowed ingress CIDRs |
| IAM | Identity Domain URL, administrator client ID, administrator client secret |
| Vault | Vault OCID and key OCID |
| OCIR | Repository path, approved image tag, pull username, auth token |
| Compute only | Oracle Linux 8 x86_64 image OCID, optional SSH public-key path and allowed SSH source CIDR (usually `/32`) |
| New OCI LB | Regional public LB subnet OCID and HTTPS listener port |
| Existing OCI LB | Public Load Balancer OCID and HTTPS listener port; bootstrap reads its regional public subnet from OCI. Normal mode also needs an existing backend set name |
| Custom application with a managed OCI LB listener | Existing OCI Certificates Service certificate OCID matching the landing hostname; Normal mode attaching to an existing backend set does not create a listener |

Use the Identity Domain base URL without an API path:

```text
https://idcs-xxxxxxxx.identity.oraclecloud.com
```

For public access, restrict App Gateway and SSH ingress to trusted CIDRs. For
direct SSH, use the administrator's public IP `/32`. For SSH through OCI
Bastion to a private Compute instance, use the Bastion private endpoint IP
`/32` as the instance's SSH source; the administrator's public IP belongs in
the Bastion allowlist instead.

> **Security note:** `0.0.0.0/0` permits access from every IPv4 address. Use it
> only for a temporary smoke test when necessary. For normal deployments,
> specify trusted client, load balancer, or corporate network CIDRs. Never use
> `0.0.0.0/0` for SSH.

## Network Requirements

The selected subnet must provide outbound HTTPS access to the target IAM
Identity Domain, OCI Vault and Secrets services, private OCIR, and Oracle Linux
repositories for Compute deployments.

| Access mode | Network expectation |
|---|---|
| Public direct | Subnet permits public VNIC addresses and a public IP is assigned |
| New OCI Load Balancer | Public LB subnet and private runtime subnet in the same VCN; pipeline creates the listener and backends |
| Existing OCI Load Balancer | Public LB with one regional subnet and a private runtime subnet in the same VCN; HA requires a free listener port and creates a dedicated listener/backend set; Normal attaches to a named existing backend set and relies on its listener, TLS, `is_ssl` header, and health check |
| External Load Balancer | Customer configures the load balancer, health check, DNS, and network path |

Enter the **runtime subnet OCID**, not a VCN OCID; bootstrap reads the VCN from that subnet. Use a public runtime subnet for Public direct, and a private runtime subnet for either OCI LB mode or HA. With an External Load Balancer in Normal mode, choose public or private according to the customer's routing design; the project does not configure that LB. A subnet that prohibits public VNIC addresses cannot use Public direct. HA requires a regional private runtime subnet and does not support external LB or public-direct access. The public LB's subnet and the runtime subnet must be in the same VCN. This release requires port `4443` for the App Gateway landing URL and managed LB listener.

OCI Bastion is relevant only when SSH access to a **private Compute VM** is needed. HA Compute is always private; a Normal Compute deployment can also be private. Public direct Compute can use SSH directly when enabled and permitted by network rules. Container Instances do not provide SSH access.

## Application Configuration

The files under `pipeline-source/config/` define the protected application:

| File | Purpose |
|---|---|
| `application.properties` | Application name, landing URL, origin URL, and TLS mode |
| `app_resources.csv` | Protected paths and `oauth` or `public` access behavior |
| `header_mappings.json` | Identity attributes forwarded as HTTP headers |

### Included sample application

Leave all three files unchanged. The deployment creates the Header
Authentication Sample backend with these defaults:

```properties
application_name=Header Authentication Sample
application_landing_url=https://appgateway.example.com:4443/
application_origin_url=http://127.0.0.1:8080/
```

### Customer application

Update all application-specific values before bootstrap:

```properties
application_name=My Enterprise Application
application_landing_url=https://sso.example.com:4443/
application_origin_url=https://application.internal.example.com/
```

The origin URL must be reachable from the runtime subnet and cannot use
localhost or a loopback address. Review `app_resources.csv` and
`header_mappings.json` for the target application instead of retaining sample
rules accidentally.

Changing any of the three files selects custom mode. Custom mode deploys App
Gateway only; it does not deploy the included sample backend. The pipeline can
complete when the origin URL is syntactically valid but unavailable, but the
browser request will fail after authentication until the origin becomes
reachable.

Deployment names must be 3-31 characters, begin with a lowercase letter, and
contain only lowercase letters, numbers, and hyphens. Use a new deployment name
and a unique `application_name` when deliberately creating a separate test.

### PeopleSoft ERP example

The following example follows Oracle's PeopleSoft App Gateway pattern. Replace
the landing hostname, PIA site, and origin with real values for an end-to-end
deployment.

`application.properties`:

```properties
application_name=PeopleSoft ERP Test
application_landing_url=https://peoplesoft-appgateway.example.com:4443/psc/peoplesoft01_22/EMPLOYEE/ERP/c/NUI_FRAMEWORK.PT_LANDINGPAGE.GBL?
application_origin_url=http://192.0.2.10:8000/

appgateway_tls_mode=generated
appgateway_tls_cert_secret_ocid=
appgateway_tls_key_secret_ocid=
```

`192.0.2.10` is a documentation-only address. It is suitable for validating
deployment orchestration but cannot validate PeopleSoft application access.

`app_resources.csv`:

```csv
ResourceName,ResourceURL,AccessMode
default,/.*,oauth
psc,/psc/peoplesoft01_22/EMPLOYEE/ERP/c/NUI_FRAMEWORK.PT_LANDINGPAGE.GBL.*,oauth
```

`oauth` represents the App Gateway **Form or Access Token** authentication
method used for managed resources.

`header_mappings.json`:

```json
[
  {"OAM_REMOTE_USER": "$subject.user.userName"},
  {"PS_SSO_UID": "$subject.user.userName"},
  {"HTTP_REMOTE_USERID": "$subject.user.userName"},
  {"HTTP_OAM_REMOTE_USER": "$subject.user.userName"}
]
```

For PeopleSoft HCM, replace the `ERP` path segment with `HRMS`. PeopleSoft must
also be configured to consume the selected SSO headers; this automation does
not modify the PeopleSoft application itself.

For customer-provided App Gateway TLS material, store the PEM certificate and
private key as Vault secrets and set:

```properties
appgateway_tls_mode=vault
appgateway_tls_cert_secret_ocid=ocid1.vaultsecret...
appgateway_tls_key_secret_ocid=ocid1.vaultsecret...
```

Otherwise, leave `appgateway_tls_mode=generated` to create a self-signed App Gateway certificate. The smoke LB uses that generated certificate and browsers will warn. A custom deployment supplies `lb_certificate_id` for its frontend certificate. In this release the LB-to-App-Gateway SSL configuration does not verify the backend certificate; use a trusted backend certificate and configure verification for a production hardening pass.

## IAM Dynamic Groups and Policies

Replace placeholders with the actual identity-domain-qualified dynamic group
names and compartment names.

A dynamic group in a secondary IAM domain can match OCI resources only in that
domain's compartment. If the DevOps pipeline or runtime is in another
compartment, create its matching group in the Default domain and use
`'Default'/'<group>'` in the policy, or place that resource in the secondary
domain's compartment. This is separate from the release-platform group.

### DevOps build runners

Dynamic group matching rule:

```text
ALL {resource.type = 'devopsbuildpipeline', resource.compartment.id = '<deployment-compartment-ocid>'}
```

Policies:

```text
Allow dynamic-group '<domain>'/'<build-dynamic-group>' to manage objects in compartment <state-compartment>
Allow dynamic-group '<domain>'/'<build-dynamic-group>' to read objectstorage-namespaces in tenancy
Allow dynamic-group '<domain>'/'<build-dynamic-group>' to read secret-bundles in compartment <vault-compartment>
Allow dynamic-group '<domain>'/'<build-dynamic-group>' to manage secret-family in compartment <vault-compartment>
Allow dynamic-group '<domain>'/'<build-dynamic-group>' to use vaults in compartment <vault-compartment>
Allow dynamic-group '<domain>'/'<build-dynamic-group>' to use keys in compartment <vault-compartment>
Allow dynamic-group '<domain>'/'<build-dynamic-group>' to manage virtual-network-family in compartment <network-compartment>
Allow dynamic-group '<domain>'/'<build-dynamic-group>' to manage compute-container-family in compartment <runtime-compartment>
Allow dynamic-group '<domain>'/'<build-dynamic-group>' to manage instance-family in compartment <runtime-compartment>
Allow dynamic-group '<domain>'/'<build-dynamic-group>' to manage load-balancers in compartment <load-balancer-compartment>
```

### Compute runtime

Dynamic group matching rule:

```text
ALL {instance.compartment.id = '<runtime-compartment-ocid>'}
```

Policy:

```text
Allow dynamic-group '<domain>'/'<compute-runtime-dynamic-group>' to read secret-bundles in compartment <vault-compartment>
```

### Container Instance runtime

The deployment supplies the Vault-stored OCIR username and auth token as
`BASIC` image-pull credentials. The private-OCIR policy below remains part of
the documented setup; the two authorization methods have not been tested
separately, so do not remove the policy based only on a successful pull. This
group is for image access, not for the application process inside the container.

Dynamic group matching rule:

```text
ALL {resource.type = 'computecontainerinstance', resource.compartment.id = '<runtime-compartment-ocid>'}
```

Policy:

```text
Allow dynamic-group '<domain>'/'<container-runtime-dynamic-group>' to read repos in compartment <ocir-repository-compartment>
```

## Final Readiness Check

- Required OCIDs and credentials have been collected.
- Dynamic groups and policies are active.
- Subnet ingress and outbound paths match the selected access mode.
- The approved OCIR image and tag exist.
- The IAM administrator confidential application belongs to the target domain.
- The three application files represent either the unchanged sample or the intended customer application.
