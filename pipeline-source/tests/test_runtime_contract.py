#!/usr/bin/env python3
"""Static contract checks for the Compute runtime bootstrap."""

from pathlib import Path
import unittest


RUNTIME = Path(__file__).resolve().parents[1] / "runtime"


class ComputeRuntimeContractTests(unittest.TestCase):
    def test_compute_shape_and_cloud_init_contract(self) -> None:
        terraform = (RUNTIME / "main.tf").read_text()
        cloud_init = (RUNTIME / "compute-cloud-init.sh.tftpl").read_text()

        self.assertIn('shape               = "VM.Standard.E4.Flex"', terraform)
        self.assertIn("ssh_authorized_keys", terraform)
        self.assertIn('destination_port_range {\n      min = 22', terraform)
        self.assertIn("--auth instance_principal", cloud_init)
        self.assertIn("podman login", cloud_init)
        self.assertIn("iam-appgateway.service", cloud_init)
        self.assertIn("/var/log/iam-appgateway-bootstrap.log", cloud_init)
        self.assertIn("python36-oci-cli", cloud_init)
        self.assertNotIn("podman oci-cli jq", cloud_init)
        self.assertIn("--entrypoint id '${image}' -u nginx", cloud_init)
        self.assertIn('chown "$appgateway_uid:$appgateway_gid"', cloud_init)
        self.assertIn("--add-port='${gateway_https_port}/tcp'", cloud_init)
        self.assertIn("retry timeout -k 5s 15s firewall-cmd --state", cloud_init)
        self.assertIn("retry timeout -k 5s 15s firewall-cmd --permanent --add-port=", cloud_init)
        self.assertIn("retry timeout -k 5s 15s firewall-cmd --reload", cloud_init)
        self.assertNotIn("&& firewall-cmd --state", cloud_init)
        self.assertIn("gateway_https_port  = var.gateway_https_port", terraform)

    def test_cloud_init_never_embeds_ocir_credentials(self) -> None:
        cloud_init = (RUNTIME / "compute-cloud-init.sh.tftpl").read_text()
        self.assertIn("ocir_secret_id", cloud_init)
        self.assertNotIn("ocir_username", cloud_init)
        self.assertNotIn("ocir_auth_token", cloud_init)

    def test_dnsless_private_subnet_and_lb_listener_contract(self) -> None:
        terraform = (RUNTIME / "main.tf").read_text()
        load_balancer = (RUNTIME / "load-balancer.tf").read_text()

        self.assertNotIn("hostname_label", terraform)
        self.assertIn('name             = "${replace(var.deployment_name, "-", "_")}_ssl_header"', load_balancer)
        listener = load_balancer.split('resource "oci_load_balancer_listener" "appgateway"', 1)[1]
        self.assertIn('protocol                 = "HTTP"', listener)
        self.assertIn('verify_peer_certificate = false', listener)

    def test_single_and_ha_runtime_counts_and_sample_gate(self) -> None:
        terraform = (RUNTIME / "main.tf").read_text()
        locals_tf = (RUNTIME / "locals.tf").read_text()

        self.assertIn('replica_count     = var.deployment_topology == "HA" ? 2 : 1', locals_tf)
        self.assertIn('count               = local.is_container ? local.replica_count : 0', terraform)
        self.assertIn('count               = local.is_compute ? local.replica_count : 0', terraform)
        self.assertIn('for_each = var.deploy_smoke_backend ? [1] : []', terraform)
        self.assertIn('count            = local.managed_lb ? local.replica_count : 0', terraform)


if __name__ == "__main__":
    unittest.main()
