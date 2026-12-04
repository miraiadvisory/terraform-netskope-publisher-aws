# The registration document patches the kernel before it registers the publisher
# (INFRA-1890): the publisher must connect once, already on the new kernel.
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
  ami_id             = "ami-pinned"
}

run "kernel_step_runs_before_registration" {
  command = apply
  assert {
    condition = [
      for s in jsondecode(aws_ssm_document.PublisherRegistration[0].content).mainSteps : s.name
    ] == ["patchKernel", "registerPublisher"]
    error_message = "patchKernel must be the first step and registerPublisher the second"
  }
  assert {
    condition     = strcontains(jsondecode(aws_ssm_document.PublisherRegistration[0].content).mainSteps[0].inputs.runCommand[0], "MAX_UPTIME_SECONDS")
    error_message = "the kernel step must carry the uptime guard of scripts/patch-kernel.sh"
  }
  assert {
    condition     = startswith(jsondecode(aws_ssm_document.PublisherRegistration[0].content).mainSteps[1].inputs.runCommand[0], "if [ -s /home/ubuntu/resources/publisherid ]")
    error_message = "registerPublisher must first skip a publisher that is already registered and running"
  }
}
