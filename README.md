
# Netskope Publisher AWS Module
A Terraform Module that creates Netskope Publishers in an AWS VPC.

## Usage

### Single Netskope Publisher
```hcl
provider "aws" {
  region = "us-east-1"
}

module "publisher-aws" {
  source  = "netskopeoss/publisher-aws/netskope"
  version = "0.1.1"

  publisher_name = "<publisher-name>"
  aws_key_name   = "<ssh-key-name>"
  aws_subnet         = "<subnet-id>"
  aws_security_group = "<sg-id>"

}
```

### Multiple Netskope Publishers
```hcl
provider "aws" {
  region = "us-east-1"
}

module "publisher-aws" {
  source  = "netskopeoss/publisher-aws/netskope"
  version = "0.1.1"


  for_each = toset(["01", "02", "03"])

  publisher_name = "<publisher-name>${each.key}"

  aws_key_name   = "<ssh-key-name>"
  aws_subnet         = "<subnet-id>"
  aws_security_group = "<sg-id>"

}
```

### Use SSM Instead of User Data to Register Publishers
```hcl
provider "aws" {
  region = "us-east-1"
}

module "publisher-aws" {
  source  = "netskopeoss/publisher-aws/netskope"
  version = "0.1.1"


  for_each = toset(["01", "02", "03"])

  publisher_name = "<publisher-name>${each.key}"

  aws_key_name   = "<ssh-key-name>"
  aws_subnet           = "<subnet-id>"
  aws_security_group   = "<sg-id>"
  iam_instance_profile = "<ssm-iam-role>"  //Must include IAM Instance Profile with SSM Policy.
  use_ssm              = true

}
```

#### What the SSM document does (Mirai fork)

The document `SSM-Register-<publisher_name>` runs two steps on the new instance:

1. **`patchKernel`** ([scripts/patch-kernel.sh](scripts/patch-kernel.sh)). The Netskope AMI boots an old
   kernel, and the newer ones that unattended-upgrades installs only take effect after a reboot. This step
   installs `linux-aws`. If a reboot is required it exits 194, so SSM reboots the instance and runs the
   step again; on that second pass it purges the kernels that are not running.
2. **`registerPublisher`** runs `npa_publisher_wizard` with the registration token. The publisher
   registers once, already on the new kernel. It skips when `/home/ubuntu/resources/publisherid`
   exists (the wizard writes it) and the instance has been up for more than 30 minutes.

Why both steps leave running publishers alone: SSM can run the association again when this document
changes (seen on 2026-11-11: an execution started 0.5 s after a new document version). A module
upgrade changes the document of every publisher at once, and the association must not reboot or
re-register live publishers.

Guards in `patchKernel`:

- It only acts on a fresh instance (up for less than 30 minutes). A publisher that is already serving
  never reboots, even if the document runs on it again.
- At most 2 reboots per instance.
- It never fails: on an apt error it logs and exits 0, so registration still runs.

The reboots delay the first connection: measured on 2026-12-04, about 14 minutes from launch to
connected (two reboots, and the first boot waits for the apt lock that unattended-upgrades holds while
it upgrades the system). The rotation's health check in `netskope-npa` waits up to 30 minutes. Running publishers keep collecting
kernels that wait for a reboot: this module does not reboot them.

Tests: `bash tests/patch-kernel.test.sh` (the script, with stub commands) and `tofu test` (the step order).

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
|------|---------|
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.1.7 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 3.0 |
| <a name="requirement_netskope"></a> [netskope](#requirement\_netskope) | 0.2.0 |

## Providers

| Name | Version |
|------|---------|
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 3.0 |
| <a name="provider_netskope"></a> [netskope](#provider\_netskope) | 0.2.0 |

## Modules

No modules.

## Resources

| Name | Type |
|------|------|
| [aws_instance.NPAPublisher](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/instance) | resource |
| [aws_ssm_association.register_publishers](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssm_association) | resource |
| [aws_ssm_document.PublisherRegistration](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssm_document) | resource |
| netskope_publishers.Publisher | resource |
| [aws_ami.npa-publisher](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/ami) | data source |

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| <a name="input_ami_id"></a> [ami\_id](#input\_ami\_id) | Publisher AMI ID - Latest will be used if this is not speciified. | `string` | `""` | no |
| <a name="input_associate_public_ip_address"></a> [associate\_public\_ip\_address](#input\_associate\_public\_ip\_address) | Publisher Assigned Public IP or Not | `bool` | `false` | no |
| <a name="input_aws_instance_type"></a> [aws\_instance\_type](#input\_aws\_instance\_type) | AWS Instance Type - t3.medium is the reccomended instance size. | `string` | `"t3.medium"` | no |
| <a name="input_aws_key_name"></a> [aws\_key\_name](#input\_aws\_key\_name) | AWS SSH Key Name | `string` | n/a | yes |
| <a name="input_aws_monitoring"></a> [aws\_monitoring](#input\_aws\_monitoring) | Enable Detailed Monitoring of AWS Instance | `bool` | `true` | no |
| <a name="input_aws_security_group"></a> [aws\_security\_group](#input\_aws\_security\_group) | AWS Security Group Id | `string` | n/a | yes |
| <a name="input_aws_subnet"></a> [aws\_subnet](#input\_aws\_subnet) | AWS Subnet Id | `string` | n/a | yes |
| <a name="input_ebs_optimized"></a> [ebs\_optimized](#input\_ebs\_optimized) | Enable EBS Optimized | `bool` | `true` | no |
| <a name="input_http_endpoint"></a> [http\_endpoint](#input\_http\_endpoint) | Metadata Service enabled or disabled | `string` | `"enabled"` | no |
| <a name="input_http_tokens"></a> [http\_tokens](#input\_http\_tokens) | Metadata Service V2 optional or reuqired - Use SSM set to required | `string` | `"optional"` | no |
| <a name="input_iam_instance_profile"></a> [iam\_instance\_profile](#input\_iam\_instance\_profile) | IAM Instance Profile - IAM Role to allow SSM | `string` | `""` | no |
| <a name="input_publisher_name"></a> [publisher\_name](#input\_publisher\_name) | Publisher Name | `string` | n/a | yes |
| <a name="input_use_ssm"></a> [use\_ssm](#input\_use\_ssm) | Use SSM to Register Publisher - Use if http\_tokens set to required - Must include IAM Instance Profile if used | `bool` | `false` | no |

## Outputs

| Name | Description |
|------|-------------|
| <a name="output_ec2_instance_id"></a> [ec2\_instance\_id](#output\_ec2\_instance\_id) | ID of the EC2 Instance used for the Publisher |
| <a name="output_publisher_id"></a> [publisher\_id](#output\_publisher\_id) | ID of the Publisher |
| <a name="output_publisher_name"></a> [publisher\_name](#output\_publisher\_name) | Name of the Publisher |
| <a name="output_publisher_private_ip"></a> [publisher\_private\_ip](#output\_publisher\_private\_ip) | Private IP of the Publisher |
| <a name="output_publisher_public_ip"></a> [publisher\_public\_ip](#output\_publisher\_public\_ip) | Public IP of the Publisher |
| <a name="output_publisher_token"></a> [publisher\_token](#output\_publisher\_token) | Public IP of the Publisher |
<!-- END_TF_DOCS -->