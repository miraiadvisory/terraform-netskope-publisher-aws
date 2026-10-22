# The AMI change trigger must follow the AMI the instance actually uses: with a
# pinned ami_id, a newer Netskope AMI must not replace the registration token
# (that would re-register a publisher whose instance is not being replaced).
mock_provider "aws" {
  override_data {
    target = data.aws_ami.npa-publisher
    values = { id = "ami-latest" }
  }
}
mock_provider "netskope" {}
mock_provider "null" {}

variables {
  publisher_name     = "npa-test"
  aws_key_name       = "key"
  aws_subnet         = "subnet-1"
  aws_security_group = "sg-1"
  use_ssm            = true
}

run "pinned_ami_drives_instance_and_trigger" {
  command = plan
  variables {
    ami_id = "ami-pinned"
  }
  assert {
    condition     = aws_instance.NPAPublisher.ami == "ami-pinned"
    error_message = "instance must use the pinned AMI"
  }
  assert {
    condition     = null_resource.ami_change.triggers.ami_id == "ami-pinned"
    error_message = "ami_change must follow the pinned AMI, not the latest one"
  }
}

run "latest_ami_when_not_pinned" {
  command = plan
  assert {
    condition     = null_resource.ami_change.triggers.ami_id == "ami-latest"
    error_message = "without ami_id, ami_change follows the latest AMI"
  }
}

run "instance_id_output" {
  command = apply
  variables {
    ami_id = "ami-pinned"
  }
  assert {
    condition     = output.instance_id == aws_instance.NPAPublisher.id
    error_message = "instance_id output must expose the EC2 instance id"
  }
}
