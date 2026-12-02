# Custom application configuration

The default `pipeline-source/config/` files deploy the sample header application. Change any of the following three files to select custom mode; the sample backend is then omitted from both Compute and Container runtimes.

Work in the extracted full-project folder **before** running initial bootstrap. To update an existing environment, edit the same files and republish with `bash scripts/bootstrap-devops.sh --repository-url '<application-source-repository-url>'`; initial bootstrap is not needed again. Review all three files even though changing any one switches mode: the unchanged sample URLs and headers are not suitable for a customer application.

1. `application.properties`: set a unique application name, external HTTPS landing URL, and reachable HTTP(S) origin URL. The origin is the real application or its application load balancer, not the App Gateway LB. Keep `appgateway_tls_mode=generated` for an internal self-signed App Gateway certificate, or use `vault` with certificate and key secret OCIDs.
2. `app_resources.csv`: provide protected resource names, paths, and `oauth` or `public` access modes. Keep the header row `ResourceName,ResourceURL,AccessMode`.
3. `header_mappings.json`: map the HTTP header names expected by the application to OCI IAM identity expressions.

For example, a generic application expecting a username header could use:

```properties
application_name=Customer Portal
application_landing_url=https://portal.example.com:4443/
application_origin_url=https://portal.internal.example.com:8443/
appgateway_tls_mode=generated
appgateway_tls_cert_secret_ocid=
appgateway_tls_key_secret_ocid=
```

```csv
ResourceName,ResourceURL,AccessMode
portal,/.*,oauth
health,/health.*,public
```

```json
[{"X-Authenticated-User":"$subject.user.userName"}]
```

These values are examples, not application-specific defaults. The landing hostname is what the browser uses for App Gateway or the LB; the origin URL is the **existing protected application**. Do not use `127.0.0.1` or `localhost` as a custom origin. Preserve the `:4443` landing port in this release. The pipeline validates JSON/CSV syntax and URL shape before creating IAM resources, but it cannot prove that a placeholder origin actually serves traffic.

`oauth` protects a URL path; `public` permits access without sign-in. Header names and identity expressions must match the target application's documented integration. For PeopleSoft, JDE, or OAS, start with the linked Oracle guide and adapt the path patterns and headers instead of copying this generic example.

For an OCI LB, the `lb_listener_port` in `deployment.json` must equal the port in `application_landing_url`. Supply a matching OCI Certificates Service certificate OCID in `lb_certificate_id` when this deployment creates a listener. Both App Gateway nodes use the same origin URL. The origin must itself be available and reachable from both private runtime nodes for end-to-end HA.

For **Normal + existing LB**, the pipeline attaches one backend to a named existing backend set and does not create a listener; the pre-existing listener certificate, `is_ssl: ssl` header behavior, and health check are customer-managed. For **new LB** or **HA + existing LB**, the pipeline creates a listener and requires `lb_certificate_id` in custom mode. The front-end certificate can differ from the App Gateway's internal certificate. `appgateway_tls_mode=vault` selects an existing PEM certificate/key pair from Vault for App Gateway itself; otherwise a self-signed internal pair is generated. Review the [HA guide](ha-deployment.md) before selecting an existing LB.

After deployment, confirm the Enterprise Application and App Gateway are active, the resource rules and header mappings match these files, and **no sample backend** was deployed. Test reachability from each runtime to the origin. Sign in through the landing hostname and verify the origin receives the expected headers. In HA, confirm both LB backends are Healthy and repeat the application test after temporarily taking one backend out of service during an approved test window.

Application integration examples: [PeopleSoft](https://docs.oracle.com/en/learn/oci-iam-auth-peoplesoft/index.html#introduction), [JD Edwards](https://www.oracle.com/webfolder/technetwork/tutorials/jdedwards/White%20Papers/JDESSO-Using-OCI-MS-Entra-ID.pdf), and [OAS](https://docs.oracle.com/en/learn/appgw-oas-iamdomain/index.html#task-3-deploy-the-app-gateway-docker-image). Adapt the headers and URL paths to the actual application; the examples are not universal defaults.
