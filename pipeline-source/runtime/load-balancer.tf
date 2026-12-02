resource "oci_core_network_security_group" "lb" {
  count          = var.lb_mode == "New OCI Load Balancer" ? 1 : 0
  compartment_id = var.compartment_ocid
  vcn_id         = data.oci_core_subnet.runtime.vcn_id
  display_name   = "${var.deployment_name}-lb"
}

resource "oci_core_network_security_group_security_rule" "lb_ingress" {
  for_each                  = var.lb_mode == "New OCI Load Balancer" ? toset(var.allowed_ingress_cidrs) : toset([])
  network_security_group_id = oci_core_network_security_group.lb[0].id
  direction                 = "INGRESS"
  protocol                  = "6"
  source                    = each.value
  source_type               = "CIDR_BLOCK"
  tcp_options {
    destination_port_range {
      min = var.lb_listener_port
      max = var.lb_listener_port
    }
  }
}

resource "oci_core_network_security_group_security_rule" "lb_egress" {
  count                     = var.lb_mode == "New OCI Load Balancer" ? 1 : 0
  network_security_group_id = oci_core_network_security_group.lb[0].id
  direction                 = "EGRESS"
  protocol                  = "all"
  destination               = "0.0.0.0/0"
  destination_type          = "CIDR_BLOCK"
}

resource "oci_load_balancer_load_balancer" "appgateway" {
  count                      = var.lb_mode == "New OCI Load Balancer" ? 1 : 0
  compartment_id             = var.compartment_ocid
  display_name               = "${var.deployment_name}-lb"
  shape                      = "flexible"
  is_private                 = false
  subnet_ids                 = [var.lb_subnet_id]
  network_security_group_ids = [oci_core_network_security_group.lb[0].id]
  shape_details {
    minimum_bandwidth_in_mbps = 10
    maximum_bandwidth_in_mbps = 100
  }
}

resource "oci_load_balancer_backend_set" "appgateway" {
  count            = local.managed_listener ? 1 : 0
  load_balancer_id = local.lb_id
  name             = local.backend_set_name
  policy           = "ROUND_ROBIN"
  health_checker {
    protocol            = "HTTP"
    port                = var.gateway_https_port
    url_path            = "/cloudgate/v1/about"
    return_code         = 200
    interval_ms         = 10000
    timeout_in_millis   = 3000
    is_force_plain_text = false
  }
  ssl_configuration {
    verify_peer_certificate = false
  }
}

resource "oci_load_balancer_certificate" "smoke" {
  count              = local.managed_listener && var.deploy_smoke_backend ? 1 : 0
  load_balancer_id   = local.lb_id
  certificate_name   = "${var.deployment_name}-smoke"
  public_certificate = base64decode(data.oci_secrets_secretbundle.tls_cert.secret_bundle_content[0].content)
  private_key        = base64decode(data.oci_secrets_secretbundle.tls_key.secret_bundle_content[0].content)
}

resource "oci_load_balancer_rule_set" "ssl_header" {
  count            = local.managed_listener ? 1 : 0
  load_balancer_id = local.lb_id
  name             = "${replace(var.deployment_name, "-", "_")}_ssl_header"
  items {
    action = "ADD_HTTP_REQUEST_HEADER"
    header = "is_ssl"
    value  = "ssl"
  }
}

resource "oci_load_balancer_listener" "appgateway" {
  count                    = local.managed_listener ? 1 : 0
  load_balancer_id         = local.lb_id
  name                     = "${var.deployment_name}-https"
  default_backend_set_name = oci_load_balancer_backend_set.appgateway[0].name
  port                     = var.lb_listener_port
  protocol                 = "HTTP"
  rule_set_names           = [oci_load_balancer_rule_set.ssl_header[0].name]
  ssl_configuration {
    certificate_name        = var.deploy_smoke_backend ? oci_load_balancer_certificate.smoke[0].certificate_name : null
    certificate_ids         = var.deploy_smoke_backend ? null : [var.lb_certificate_id]
    verify_peer_certificate = false
  }
}
