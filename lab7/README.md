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
