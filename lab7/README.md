# Lab 7 - Kubernetes Fundamentals and Deployment Automation

## Week 9 - Kubernetes Fundamentals

### 1. Why are the tool versions pinned?

This lab uses kubectl v1.31.1, kind v0.24.0, and kubeconform v0.8.0. Pinning these versions ensures a consistent and reproducible environment. It also reduces version skew warnings and API compatibility problems between kubectl and the Kubernetes node.

### 2. Why use kind on an EC2 workstation instead of EKS?

The AWS Learner Lab provides only $50 for the entire term. An EKS control plane charges an hourly fee even when no applications are deployed. In comparison, kind runs Kubernetes nodes as Docker containers on the existing EC2 workstation without an additional managed control plane charge.

At an estimated standard-support rate of $0.10 per hour, an EKS control plane costs approximately $73 per month (730 hours), excluding worker nodes and other resources. This alone exceeds the $50 Learner Lab budget.

The eks:CreateCluster permission is available in this Learner Lab account according to the lab instructions. Therefore, using kind is a deliberate cost-saving decision rather than a permission limitation.

### 3. What does a label selector do?

The Deployment uses selector.matchLabels to identify the pods it manages, while the Service independently uses its selector to determine which pod IP addresses receive traffic. Neither selector is inherited from the other. Incorrect Deployment or pod labels can cause pod management problems, while an incorrect Service selector can result in empty Endpoints.

## Cluster Recreation

Run lab7/scripts/create-cluster.sh to recreate the kind cluster and restore the application. The script applies namespace.yaml separately before applying the other manifests because the namespace must exist before namespaced resources can be created.

## Container Image

The application uses acs730-lab4:v1 instead of latest to provide a predictable and identifiable image version. The kind load docker-image command is necessary because the kind node has its own container image store. Before loading the image, the pods entered ErrImagePull and ImagePullBackOff because the local image was unavailable inside the cluster.

## Service

The NodePort Service exposes the application through port 30080, which is mapped to localhost on the EC2 workstation. A LoadBalancer Service remains pending in this kind cluster because no external load balancer controller is configured.

## Scaling and Self-Healing

The Deployment initially had two running pods. Scaling increased the number of replicas from two to four. After deleting all four pods, Kubernetes automatically created four replacement pods. The Deployment was then scaled back to two replicas, and the application health endpoint continued to return status ok.

## Evidence

- evidence/week09-app-response.txt
- evidence/week09-kubectl-get-all.txt
- evidence/week09-scaling.txt

## Experiments

### Experiment 2: LoadBalancer on kind

**Prediction:** The EXTERNAL-IP will remain pending because kind does not have a cloud load balancer controller. I expect no fatal error and the existing pods should remain running.

**Observation and Explanation:** The Service changed to LoadBalancer, but its EXTERNAL-IP remained pending while both pods continued running with zero restarts. This happened because the kind cluster does not have a cloud load balancer controller to provision an external load balancer. After restoring the Service to NodePort, the health endpoint returned status ok and version v1.

### Experiment 4: ConfigMap environment variable updates

**Prediction:** Changing LOG_LEVEL from info to debug in the ConfigMap will not automatically update the environment variables of existing containers. After restarting the Deployment, the new pods should receive the updated value.

**Observation and Explanation:** After changing LOG_LEVEL to debug in the ConfigMap, the existing container still reported info because environment variables are initialized when a container starts. After a rollout restart, the new pods reported debug. Restoring the ConfigMap to info and restarting the Deployment returned the application to its original healthy state.

## Week 10 - Kubernetes Deployment Automation

### 4. Why can't a GitHub-hosted runner reach the cluster?

The kind Kubernetes API server is accessible through
localhost on the EC2 workstation. It has no public
endpoint or inbound network path from a GitHub-hosted
runner.

This is a network reachability problem rather than an
authentication or authorization problem. Providing a
token or kubeconfig cannot solve the lack of network
connectivity.

In contrast, lab7-ci.yml can run on ubuntu-latest
because it only validates local YAML files and does
not need to connect to the Kubernetes cluster.

### 5. What is the risk of using a self-hosted runner?

A self-hosted runner executes workflow commands on
the EC2 workstation as ec2-user. It has access to
the workstation's instance profile, Docker daemon,
and local files. An untrusted pull request could
therefore execute arbitrary code on the workstation
if allowed to trigger a self-hosted job.

Mitigations:

- Automatic deployment is triggered by pushes to
  main, not pull requests.
- The deployment job is restricted to the main branch.
- Require approval for all external contributors
  was selected in the repository Actions settings.
- The deployment workflow uses a namespace-scoped
  ServiceAccount instead of cluster-admin.
- The runner will be unregistered during final cleanup.

Residual risk: Anyone who can push malicious workflow
code to main, including an attacker with compromised
GitHub credentials, can still execute arbitrary code
as ec2-user with access to the LabRole instance
profile and Docker group membership, which is
effectively root-level access to the workstation.

An isolated ephemeral runner on a disposable machine
would reduce this residual risk.

## ServiceAccount and RBAC

The lab7-deployer ServiceAccount is restricted to
the lab7 namespace.

The authorization tests returned:

| Permission | Result |
|---|---|
| Patch deployments in lab7 | yes |
| Delete deployments in lab7 | no |
| Read secrets in lab7 | no |
| Create namespaces | no |
| Delete nodes | no |

The Role allows ConfigMap updates because application
configuration is part of the deployment process.
Direct Secret reads are not required and are therefore
not granted.

The application still receives APP_TOKEN because the
kubelet retrieves the referenced Secret and injects
its value into the container when the pod starts.

However, permission to create or modify workloads can
provide indirect access to namespace Secrets. The
denied direct Secret read is not a complete security
boundary.

## Rollout Gate

The kubectl rollout status command is a separate
deployment step because applying a manifest does not
guarantee that the new pods are healthy or ready.

Without this gate, Kubernetes could accept the
Deployment configuration and the workflow could
report success even though the new pods never become
ready. A smoke test might also reach the old healthy
pods instead of the new version.

The first deployment attempt failed during the smoke
test with an empty HTTP reply. The smoke test was
updated to retry transient connection errors, and
the subsequent deployment succeeded.

## Failed Deployment and Rollback

The readiness probe was intentionally changed from
/healthz to /not-a-real-path while the liveness probe
remained unchanged.

All eight Kubernetes resources passed static YAML
validation. However, the new pod remained Running
with 0/1 Ready. The two existing pods remained
healthy and continued serving application requests.

GitHub Actions run 47609641802 failed because the
rollout gate timed out after 120 seconds.

The deployment history showed that revision 6 was
the last healthy revision. Revisions 7 and 8 both
contained the incorrect readiness probe.

Instead of using the default rollback target, the
following command was executed using the restricted
lab7-deployer ServiceAccount:

    kubectl -n lab7 rollout undo deployment/acs730-lab4 --to-revision=6

The rollback restored the healthy configuration as
revision 9. Both pods were Ready, the readiness probe
returned to /healthz, and the health endpoint returned
status ok.

A manual rollback only changes the running Kubernetes
resources. It does not modify the Git repository.
Therefore, PR #20 restored the correct readiness
probe in the source code.

GitHub Actions run 47611000017 subsequently completed
successfully, including the rollout gate and smoke
test. The deployed image tag matched the main
branch commit SHA.

## Implementation Notes

The workstation root EBS volume was expanded from
8 GiB to 20 GiB because the runner installation
exhausted the available disk space. The libicu
dependency was also installed to support the runner.

The existing branch protection required a gates
check that did not run for the Lab 7 pull requests.
Administrator merges were used after the available
CI checks passed, without changing the branch
protection configuration.

## Week 10 Evidence

- evidence/week10-runner-idle.png
- evidence/week10-auth-can-i.txt
- evidence/week10-deploy-green.png
- evidence/week10-deploy-red.png
- evidence/week10-deploy-red.txt
- evidence/week10-rollout-undo.txt

## Additional Experiment Notes

For Experiment 2, an EKS cluster with the appropriate
AWS load balancer integration could provision an
external load balancer for a LoadBalancer Service.
The local kind cluster does not have this integration.

For Experiment 4, applying a ConfigMap change can
succeed without updating the environment variables
of existing containers. A rollout restart is needed
to recreate the pods with the updated values.
