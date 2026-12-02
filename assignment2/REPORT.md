# ACS730 Assignment 2
## Configuration Management and Golden AMI

**Student:** Chengze Li
**Date:** December 2, 2026

## 1. Introduction

This assignment compares runtime configuration management
using Terraform and Ansible with immutable infrastructure
using Packer Golden AMIs.

The objective is to evaluate deployment automation,
configuration consistency, idempotency, security,
deployment speed, and operational maintenance.

## 2. Dynamic Inventory

The amazon.aws.aws_ec2 inventory plugin dynamically
discovers running EC2 instances using the following tags:

- Course: ACS730
- Assignment: assignment2
- Role: web

Matching instances are automatically assigned to the
role_web group. No static host list or hardcoded instance
IP address is required.

Evidence: [inventory-graph.txt](evidence/inventory-graph.txt)

## 3. Ansible Role

The webserver role was created using ansible-galaxy init.

The role contains tasks, defaults, handlers, and Jinja2
templates. It installs Python 3, creates a dedicated system
user and group, configures the web directory, deploys an
HTML page, and creates a systemd service.

The service is enabled and started automatically.
A handler restarts the service when its configuration changes.

The web server runs under a non-root system account
and listens on HTTP port 80.

## 4. Idempotency

The same playbook was executed twice against the same
EC2 instance.

| Metric | First Run | Second Run |
|---|---:|---:|
| OK | 9 | 8 |
| Changed | 7 | 0 |
| Unreachable | 0 | 0 |
| Failed | 0 | 0 |

The first execution configured the required resources.
The second execution achieved changed=0 because the
desired configuration was already present.

This demonstrates that the Ansible role is idempotent.

Evidence:

- [idempotency-run1.txt](evidence/idempotency-run1.txt)
- [idempotency-run2.txt](evidence/idempotency-run2.txt)

## 5. CI/CD Pipeline Integration

The GitHub Actions workflow integrates Terraform and
Ansible into a single deployment pipeline.

The pipeline initializes and validates Terraform,
creates and applies the execution plan, waits for SSM
connectivity, discovers EC2 instances through dynamic
inventory, executes Ansible, and verifies HTTP availability.

### Connection Method: Option A - AWS Systems Manager

Option A was selected because AWS Systems Manager allows
Ansible to configure EC2 instances without opening
inbound SSH port 22.

The community.aws.aws_ssm connection plugin uses the
existing S3 bucket for temporary file transfers.

Temporary AWS credentials are stored in GitHub Environment
Secrets rather than in the repository.

This approach reduces the network attack surface and
eliminates the need for long-lived SSH private keys.

The GitHub-hosted deployment workflow completed
successfully, including the HTTP health check.

Workflow Run ID: 46928346671.

Evidence: [pipeline-run.png](evidence/pipeline-run.png)

## 6. Golden AMI

Packer was used to create a Golden AMI based on
Amazon Linux 2023.

The same Ansible webserver role was reused during
the image-building process. The web server and its
systemd service were configured and enabled before
the AMI was created.

Instances launched from the Golden AMI do not require
additional Ansible configuration to provide the web service.

| Property | Value |
|---|---|
| Base AMI | ami-000d209a4fc9822c4 |
| Golden AMI | ami-0e61dfbbc47451896 |
| Snapshot | snap-07644afb039a3550c |
| AMI Status | Available |
| Visibility | Private |
| Build Duration | 334 seconds |

### Troubleshooting

The first Packer build failed because AWS Learner Lab
enforced a Service Control Policy that explicitly denied
the ec2:ModifyImageAttribute operation.

The build log showed that Packer attempted to modify
the AMI description after creating the image.

Packer automatically deregistered the failed AMI,
deleted its snapshot, and terminated the build instance.

Removing the optional ami_description parameter resolved
the issue without bypassing the organization's security
policy. The second build completed successfully.

Evidence: [golden-ami.png](evidence/golden-ami.png)

### Supplementary Evidence Collection

The original Golden AMI (ami-0e61dfbbc47451896) was used
for the measured boot-to-ready experiment of 13 seconds.

After the initial cleanup, a second Golden AMI was built
using the same Ansible role to capture the missing
describe-images evidence.

| Property | Supplementary Build |
|---|---|
| AMI ID | ami-003dc328bc220ed6f |
| AMI Name | acs730-a2-golden-webserver-20261202191629 |
| Build Duration | 4 minutes 37 seconds |
| State at Capture | available |
| Snapshot ID | snap-0d44cc513b73187f2 |
| Creation Time (UTC) | 2026-12-02T19:19:17Z |

The Packer security group was changed to an input variable
to avoid retaining a deleted security group ID.

The supplementary build does not replace the original
performance measurement. The measured results remain
84 seconds for Terraform + Ansible and 13 seconds for
the original Golden AMI.

The rendered HTML was also read directly from the
redeployed EC2 instance through Ansible and Session Manager.

Evidence:

- [Original Packer build](evidence/packer-build-original.txt)
- [Supplementary Packer build](evidence/packer-build.txt)
- [AMI description](evidence/ami-describe.json)
- [Rendered template](evidence/template-rendered.txt)
- [Role directory structure](evidence/role-tree.txt)
- [Ansible boot measurement](evidence/boot-to-ready-ansible.txt)
- [Golden AMI boot measurement](evidence/boot-to-ready-golden.txt)

## 7. Boot-time Comparison

Two fresh EC2 instances were launched using the same
instance type, subnet, security group, and web server
configuration.

The measurement started at EC2 LaunchTime and ended
when HTTP status 200 and the expected web page content
were observed.

| Measurement | Terraform + Ansible | Golden AMI |
|---|---|---|
| Instance ID | HOST-ANSIBLE-TEST | HOST-GOLDEN-TEST |
| Instance Type | t3.micro | t3.micro |
| Launch Time (UTC) | 17:59:27 | 18:00:53 |
| HTTP Ready (UTC) | 18:00:51 | 18:01:06 |
| HTTP Status | 200 | 200 |
| Runtime Configuration | Required | Not required |
| Total Time | 84 seconds | 13 seconds |

Time saved: 84 - 13 = 71 seconds.

Time reduction: (84 - 13) / 84 x 100 = 84.52%.

The Golden AMI required approximately one-sixth of
the deployment time of Terraform and Ansible.

These results represent one measurement per deployment
method rather than an average of multiple experiments.
The 334-second Packer build time is excluded from the
instance launch-time measurement.

Evidence:
[boot-time-comparison.txt](evidence/boot-time-comparison.txt)

## 8. Comparison and Recommendations

### Scenario A: Dozens of Deployments per Day

For an organization that deploys dozens of instances
every day, I recommend using Packer Golden AMIs.

The experiment showed that the Golden AMI reduced
deployment time from 84 seconds to 13 seconds.
This improvement is valuable for frequent deployments,
auto-scaling, and rapid instance replacement.

Golden AMIs also improve consistency because software,
dependencies, and configuration are prepared before
deployment. This reduces runtime dependencies and the
risk of configuration failures during instance startup.

However, Golden AMIs require an image-building pipeline,
snapshot storage, version management, and regular
rebuilding to include security patches.

For frequent deployments, these additional maintenance
requirements are justified because the same image can
be reused across many instances.

### Scenario B: One Deployment per Month

For an organization that deploys approximately once
per month, I recommend Terraform and Ansible.

Although runtime configuration took longer, the
additional 71 seconds is relatively insignificant
for infrequent deployments.

Ansible provides greater flexibility because configuration
changes can be applied directly without rebuilding an AMI.
Its idempotent behavior also allows existing instances
to be updated while maintaining the desired configuration.

This approach reduces the operational overhead of
maintaining multiple AMI versions and snapshots.

However, runtime configuration depends on network
connectivity, package repositories, and successful
playbook execution.

For infrequent deployments, flexibility and reduced
image-management overhead generally outweigh the
slower deployment time.

### Overall Comparison

| Factor | Terraform + Ansible | Golden AMI |
|---|---|---|
| Deployment Time | Slower | Faster |
| Configuration Timing | After launch | Before launch |
| Flexibility | High | Requires image rebuild |
| Runtime Dependencies | More | Fewer |
| Image Maintenance | Lower | Higher |
| Configuration Consistency | Depends on runtime execution | High |
| Recommended Frequency | Infrequent | Frequent |

A hybrid approach is also effective. Ansible can configure
the Golden AMI during the Packer build, while Terraform
provisions instances from the resulting image.

## 9. Cleanup

All dedicated Assignment 2 infrastructure was removed
after the final successful deployment and evidence collection.

| Resource | Resource ID | Final Status |
|---|---|---|
| Original Terraform EC2 | HOST-ANSIBLE-TEST | Terminated |
| Golden AMI test EC2 | HOST-GOLDEN-TEST | Terminated |
| Redeployed Terraform EC2 | HOST-REDEPLOYED | Terminated |
| Original Security Group | sg-0a3f4e43389c4a91a | Deleted |
| Final Security Group | sg-0c904c3de20cd731d | Deleted |
| Original Golden AMI | ami-0e61dfbbc47451896 | Deregistered |
| Original Snapshot | snap-07644afb039a3550c | Deleted |
| Supplementary Golden AMI | ami-003dc328bc220ed6f | Deregistered |
| Supplementary Snapshot | snap-0d44cc513b73187f2 | Deleted |

The final Terraform destroy successfully removed two
managed resources. Terraform state list returned no resources.

AWS CLI verification confirmed that no active Assignment 2
EC2 instances, tagged security groups, AMIs, snapshots,
or tagged EBS volumes remained.

The course cleanup-check.sh script was also executed.
It reported no owned AMIs, snapshots, unattached volumes,
or additional running EC2 instances beyond the existing
course workstation.

The existing launch-wizard-1 security group was preserved
because it was not identified as an Assignment 2 resource.

Shared infrastructure, including the workstation, S3 state
bucket, VPC, subnet, and IAM instance profile, was preserved.

### Final Pipeline Verification

The final deployment workflow (Run 46956653564) initially
failed during Terraform initialization because the previous
AWS Learner Lab session was explicitly denied access.

After restarting the lab session and refreshing the temporary
AWS credentials and GitHub environment secrets, the same
workflow completed successfully.

The final successful deployment was verified before cleanup.

### Reproducibility

The Packer security group and boot-time measurement resource
identifiers are now runtime input parameters.

The parameterized measurement script passed Bash syntax
validation. The original measured results were retained
without performing another timing experiment.

Future executions require valid AWS session credentials,
an active Terraform security group, and a newly built AMI.

Evidence:

- [Cleanup execution](evidence/cleanup.txt)
- [Final cleanup check](evidence/cleanup-check.txt)
- [Successful final pipeline](https://github.com/lcz111/acs730-coursework/actions/runs/46956653564)

### Evidence Redaction

Historical EC2 instance IDs and host IP addresses in the
submitted evidence have been consistently replaced with
identifiable aliases to comply with the repository requirements.

Original evidence was retained locally outside the repository.
AMI IDs, snapshot IDs, timestamps, task results, HTTP status
codes, and measured deployment durations remain unchanged.

The two idempotency logs retain the same host alias to
demonstrate that both runs targeted the same instance.

## 10. Conclusion

This assignment demonstrated the integration of Terraform,
Ansible, GitHub Actions, AWS Systems Manager, and Packer.

The Ansible role demonstrated idempotency with zero changes
during the second execution. The deployment pipeline
successfully automated provisioning, configuration,
and HTTP verification.

The Golden AMI reduced the measured deployment time
by 84.52 percent.

Golden AMIs are recommended for frequent and standardized
deployments, while Terraform and Ansible are suitable
for infrequent deployments requiring greater flexibility.

The appropriate approach depends on deployment frequency,
security, recovery requirements, maintenance complexity,
and operational costs.
