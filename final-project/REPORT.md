# ACS730 Final Project

**Student:** Chengze Li

**Project:** Integrated Cloud Infrastructure and Automated Deployment

## Demo video

[Watch the recorded demonstration](https://seneca-my.sharepoint.com/:v:/g/personal/cli295_myseneca_ca/IQC0oZ62t9RKQKQbUutPIOQbAfwoHCkI_CjMg690VkDz6vw?e=gq3sCG)

## 1. Architecture Overview

This project integrates Terraform, Ansible, Docker,
Kubernetes, GitHub Actions, and AWS CloudWatch into
a complete automated deployment pipeline.

The application consists of two dependent services:

- A containerized Flask frontend running on Kubernetes.
- A Flask backend running on an Amazon EC2 instance,
  configured and managed by Ansible.

The frontend sends an HTTP request to the backend
/api/status endpoint and returns the backend response
as part of its own JSON response.

If the backend is unavailable, the frontend returns
HTTP 503 instead of reporting a successful integration.

### Architecture Diagram

    GitHub Pull Request
            |
            v
    CI Tests + Security Gate
            |
            v
       Merge to Main
            |
            v
    Self-hosted GitHub Runner
    AWS Instance Profile
            |
            +--> Terraform --> AWS Infrastructure
            |                       |
            |                  EC2 Backend
            |                       |
            +--> Ansible ----------+
            |                       |
            |                  CloudWatch
            |
            +--> Docker Build
                      |
                      v
               kind Kubernetes
                      |
               Frontend Pods (2)
                      |
                      v
              HTTP Backend API

The frontend communicates with the backend through
HTTP, creating a real dependency between the two
services.

## 2. Terraform Infrastructure

The project reuses the Terraform web-infrastructure
module developed in Assignment 1.

Three separate environment configurations are provided:

| Environment | VPC CIDR | EC2 Instances |
|---|---|---|
| Dev | 10.50.0.0/16 | 1 |
| Staging | 10.51.0.0/16 | 1 |
| Production | 10.52.0.0/16 | 2 |

Each environment uses an independent remote state
key in Amazon S3.

Only the development environment was deployed to
control AWS Academy costs.

All three environments passed Terraform validation
and tfsec security scanning.

The infrastructure includes:

- Virtual Private Cloud (VPC).
- Public subnets across two availability zones.
- Internet gateway and route tables.
- Security groups.
- EC2 instances.
- CloudWatch CPU monitoring.
- S3 remote Terraform state.

The EC2 instances use encrypted EBS volumes and
require IMDSv2.

The shared Terraform module was extended while
preserving its original default configuration.

## 3. Configuration Management

Ansible configures the EC2 backend using a reusable
backend role and dynamic AWS EC2 inventory.

The role performs the following operations:

- Installs Python and required dependencies.
- Creates a dedicated non-login service account.
- Creates a Python virtual environment.
- Deploys the Flask backend application.
- Configures Gunicorn as a systemd service.
- Disables the original nginx service.
- Verifies the backend health endpoint.

Ansible connects through AWS Systems Manager
Session Manager instead of SSH.

No inbound SSH rule or stored SSH private key
is required for backend configuration.

During the initial configuration, nginx occupied
port 80 and prevented Gunicorn from serving requests.

The issue was resolved by explicitly stopping and
disabling nginx in the Ansible role.

Two successful Ansible executions demonstrated
idempotency:

| Execution | Changed | Failed |
|---|---|---|
| First successful execution | 1 | 0 |
| Second successful execution | 0 | 0 |

The second execution confirmed that the desired
configuration was already present and did not
require additional changes.

Evidence: evidence/config-layer.txt

## 4. Kubernetes Deployment

The frontend application is based on the containerized
Flask application developed in Lab 4.

The project uses a kind Kubernetes cluster running
on the existing EC2 workstation.

The Kubernetes configuration includes:

- A dedicated final-project namespace.
- A Deployment with two frontend replicas.
- A NodePort Service using port 30080.
- A ConfigMap containing the backend URL.
- Readiness and liveness probes.
- CPU and memory requests and limits.
- Namespace-scoped RBAC permissions.

The deployment service account can update deployments
but cannot read Kubernetes Secrets.

Container images are tagged using the Git commit SHA,
providing traceability between source code and the
running application.

After the first automated deployment, both frontend
pods were running with zero restarts.

The deployed image was:

acs730-final-frontend:sha-3ef61dd96db9

The previous ReplicaSet was scaled down to zero.

Evidence: evidence/kubectl-get-all.txt

## 5. Automated CI/CD Pipeline

The project implements two GitHub Actions workflows:

- final-project-ci.yml
- final-project-deploy.yml

The CI workflow performs frontend unit tests,
Docker build verification, Terraform validation
for all three environments, and tfsec scanning.

The security-gate job is configured as a required
status check on the main branch.

Pull Request #24 passed all 16 repository checks
and was merged without using administrator bypass.

The merge automatically triggered the deployment
workflow on the self-hosted runner.

The deployment workflow performs:

1. AWS credential verification.
2. Terraform security scanning.
3. Terraform initialization, planning, and application.
4. Ansible backend configuration.
5. Backend health verification.
6. Docker image building.
7. Loading the image into kind.
8. Kubernetes configuration and rolling deployment.
9. Frontend health and two-service integration tests.

The first automated deployment completed successfully
in 1 minute and 52 seconds.

This was a deployment into an existing environment,
not a complete cold-start measurement.

Pull Request:
https://github.com/lcz111/acs730-coursework/pull/24

Deployment run:
https://github.com/lcz111/acs730-coursework/actions/runs/49706324615

Documentation-only and evidence-only changes are
excluded from the deployment trigger to prevent
unnecessary infrastructure recreation.

Evidence: evidence/pipeline-merge-deploy.txt

### Final Recorded Demonstration

The recorded demonstration successfully updated the
frontend from version v1 to version v2 through a
real Git commit, push, pull request, and merge.

Pull Request #25 passed all 14 CI checks with
zero failures, cancellations, or pending checks.

The merge automatically triggered the deployment
workflow without manual deployment commands.

The deployment job completed successfully in
1 minute and 46 seconds.

Final deployment details:

- Pull Request: #25
- CI Run: 49725093000
- Deployment Run: 49725414158
- Merge Commit: b49ecfe1cb1bbb4c3e33f93ffd3009999c9cdd60
- Container Image: acs730-final-frontend:sha-b49ecfe1cb1b
- Frontend Version: v2
- Backend Version: v1
- Frontend Replicas: 2/2 Running
- Pod Restarts: 0
- Integration Status: Both services healthy
- CloudWatch Alarm State: OK
- CPU Alarm Threshold: 80 percent

Pull Request:
https://github.com/lcz111/acs730-coursework/pull/25

Deployment Run:
https://github.com/lcz111/acs730-coursework/actions/runs/49725414158

Before recording, both EC2 public IP addresses
changed. The Terraform security group and Kubernetes
backend configuration were updated to restore
connectivity. These network configuration changes
were included in the demonstration pull request.

The recorded deployment demonstrates an automated
update of an existing environment. A complete
cold-start deployment has not yet been verified.

## 6. Credential and Security Model

The self-hosted runner uses the EC2 instance profile
to obtain temporary AWS credentials.

The AWS CLI credential source is the IAM role
associated with the workstation.

No permanent AWS access keys are required by
the final-project deployment workflow.

Ansible uses Systems Manager Session Manager
for remote configuration.

Kubernetes deployment operations use a short-lived
service account token and namespace-scoped RBAC.

The backend security group permits HTTP traffic
only from the workstation's public IP address.

The Terraform module was extended to disable
automatic subnet public IP assignment and restrict
outbound traffic to TCP ports 80 and 443 for
the final-project environments.

An explicit tfsec exception is retained for public
egress because the instances require access to AWS
Systems Manager and software repositories.

The exception applies to the shared security group
resource rather than an individual destination.

This is a limitation of the laboratory design.

In production, I would use private subnets,
VPC endpoints, controlled outbound access,
and a more narrowly scoped security exception.

The final tfsec scan passed at the HIGH severity
threshold for all three environments.

The security scan acts as a CI gate rather than
only generating a security report.

Evidence:

- evidence/credential-model.txt
- evidence/security-scan-before.txt
- evidence/security-scan.txt
- evidence/branch-protection.json

## 7. Monitoring and Application Verification

Amazon CloudWatch monitors CPU utilization
of the backend EC2 instance.

Alarm name:

acs730-final-chengzeli-dev-cpu-high

The alarm threshold is 80 percent CPU utilization.

The alarm was in the OK state during verification.

Six actual CPU metric datapoints were collected
using the AWS CLI.

The latest collected datapoint had an average
CPU utilization of approximately 2.16 percent
and a maximum of approximately 5.49 percent.

Application health is verified separately through
Kubernetes probes and HTTP integration tests.

The frontend successfully returned a response
containing the backend service name, environment,
hostname, version, and Ansible management status.

Both services reported status "ok".

The frontend health endpoint verifies the frontend
process, while the root endpoint verifies actual
communication with the backend.

Evidence:

- evidence/monitoring.txt
- evidence/monitoring-metrics.txt
- evidence/app-response.txt

## 8. Design Decision and Trade-off

I chose a self-hosted runner with an EC2 instance
profile instead of a GitHub-hosted runner with
manually refreshed AWS session credentials.

The self-hosted runner provides direct access to
the local kind cluster and automatically obtains
temporary AWS credentials through the instance profile.

This reduces credential management overhead and
allows Terraform, Ansible, Docker, and Kubernetes
deployment operations to run in one workflow.

The trade-off is that the workstation must remain
available and has additional operational and
security responsibilities.

A self-hosted runner in a public repository also
requires careful workflow restrictions.

Pull request CI for this project runs on GitHub-hosted
runners, while the final deployment runs only after
a push to main.

However, this does not provide complete isolation
from every repository workflow or host-level risk.

The runner also retains access to the local
administrative Kubernetes configuration for
generating deployment credentials.

In production, I would use isolated ephemeral
runners and GitHub Actions OIDC federation.

The AWS IAM trust policy would restrict the
OIDC audience to sts.amazonaws.com and restrict
the subject to the approved repository and branch:

repo:lcz111/acs730-coursework:ref:refs/heads/main

The deployment role would grant only the permissions
required by the infrastructure deployment.

This approach would reduce credential exposure
and improve isolation between deployment jobs.

## 9. Limitations and Future Improvements

The current project uses public HTTP connectivity
between the Kubernetes frontend and EC2 backend.

Although the security group restricts inbound traffic
to the workstation's public IP address, this address
can change after an EC2 stop and start operation.

During development, this occurred and required
a Terraform security group update.

The current Kubernetes cluster is single-node.
Two frontend replicas provide application-level
redundancy but not node-level high availability.

The Ansible collections reported a compatibility
warning with the installed Ansible version, although
the configuration and idempotency tests succeeded.

The GitHub Actions workflow also reported a Node.js
deprecation warning associated with actions/checkout@v4,
but the deployment completed successfully.

For a production implementation, I would use:

- Private network connectivity and HTTPS.
- More narrowly scoped IAM permissions.
- Isolated and ephemeral deployment runners.
- A managed Kubernetes platform such as Amazon EKS.
- Centralized application logging and alerting.
- Automated application-level availability monitoring.
- An immutable backend AMI built with Packer.

## 10. Retrospective

The most valuable topic for this project was
Week 10: CI/CD to Kubernetes.

It demonstrated how infrastructure provisioning,
configuration management, container images, and
Kubernetes deployment can be integrated into a
repeatable automated delivery process.

The project also reinforced the importance of
idempotency, temporary credentials, security gates,
and observable deployment results.

My next step would be to implement a production-style
deployment using GitHub OIDC, isolated runners,
private networking, and Amazon EKS.

## 11. Deployment Evidence

| Evidence | File |
|---|---|
| Terraform application | evidence/terraform-apply.txt |
| Ansible idempotency | evidence/config-layer.txt |
| Automated deployment | evidence/pipeline-merge-deploy.txt |
| Credential model | evidence/credential-model.txt |
| Kubernetes resources | evidence/kubectl-get-all.txt |
| Application response | evidence/app-response.txt |
| Security scan | evidence/security-scan.txt |
| Required checks | evidence/branch-protection.json |
| Pull request checks | evidence/pr-checks.txt |
| Pull request merge | evidence/pr-merge.json |
| CloudWatch monitoring | evidence/monitoring.txt |
| CPU metrics | evidence/monitoring-metrics.txt |

## 12. Resource Cleanup

Resource cleanup will be performed after the
demonstration recording.

The development infrastructure will be destroyed
using Terraform.

The staging and production environments were
configured and validated but were not deployed.

The shared coursework workstation and existing
course infrastructure were preserved.

Final cleanup evidence is provided in the
Final Resource Cleanup Results section below.

## Final Resource Cleanup Results

After the successful recorded demonstration, the
Dev environment was destroyed using Terraform.

Terraform reported:

Resources: 0 added, 0 changed, 10 destroyed.

The following resources were successfully removed:

- Backend EC2 instance
- CloudWatch CPU alarm
- Security group
- Two public subnets
- Route table
- Two route table associations
- Internet gateway
- VPC

The Terraform state was verified to be empty.

The manually created SSM parameter
/acs730/final-project/app-config was also deleted.

The final-project Kubernetes namespace was deleted,
while the existing kind cluster was preserved.

Only the Dev environment was deployed.
No remote state files were found for Staging or
Production.

The original ACS730 workstation, GitHub Actions
runner, and shared Terraform state bucket were
preserved.

Cleanup evidence:

- evidence/cleanup-plan.txt
- evidence/cleanup.txt
- evidence/cleanup-verification.txt

The backend EC2 instance was confirmed terminated,
while the ACS730 workstation remained running.
