# Onspring DevOps Challenge
DevOps technical assessment project.

## Overview

This project uses **Terraform** and **Docker** to provision a local Nginx HTTP server that serves an `index.html` page. The configuration is declarative: Terraform defines the desired image and container resources, while a Dockerfile packages the HTML into a custom Nginx image.

The implementation demonstrates the challenge's core Infrastructure as Code (IaC) concepts, including repeatable provisioning, parameterized configuration, horizontal scaling, and predictable replacement when content changes. It was developed and tested locally using Ubuntu on **WSL2** with **Docker Desktop**.

## Project structure

```text
onspring-devops/
├── main.tf        # Docker provider, image build, content tracking, and containers
├── variables.tf   # Configurable container count and Nginx version
├── Dockerfile     # Builds an Nginx image containing index.html
├── index.html     # Site served by Nginx
└── README.md
```

The Dockerfile uses a build argument to select the base Nginx image and copies `index.html` to `/usr/share/nginx/html/index.html`. The version supplied by Terraform is used at build time.

## Prerequisites

- Terraform CLI installed and available in the terminal
- Docker Desktop or a compatible running Docker engine, accessible from the terminal
- A local copy of this project with the `Dockerfile` and `index.html` present
- Available host ports starting at **8080** for the configured number of containers

The example was tested from the Ubuntu terminal in WSL2. No cloud account or cloud-init setup is required for this Docker-based implementation.

## Configuration

The input variables in `variables.tf` are:

| Variable | Default | Purpose |
| --- | --- | --- |
| `instance_count` | `3` | Number of identical Nginx containers to deploy |
| `nginx_version` | `"1.30.9-alpine"` | Nginx base-image version used by the Docker build |

Terraform uses the `kreuzwerker/docker` provider with the constraint `~> 4.0`, which permits compatible releases in the 4.x series. The provider uses its default Docker connection settings.

## Deploy

From the project directory (for example, `~/onspring-devops` in WSL2):

```bash
terraform init
terraform fmt
terraform validate
terraform plan
terraform apply
```

Review the planned actions before approving `terraform apply`. The first apply builds the custom Nginx image and creates the requested containers.

Verify the running containers:

```bash
docker ps
```

With `instance_count = 3`, the containers are:

| Container | Host port | Nginx container port |
| --- | --- | --- |
| `onspring-web-0` | `8080` | `80` |
| `onspring-web-1` | `8081` | `80` |
| `onspring-web-2` | `8082` | `80` |

Open `http://localhost:8080`, `http://localhost:8081`, and `http://localhost:8082` to verify that each container serves the site. If the browser shows stale content after a deployment, reload without using its cached page.

To override the instance count for **that invocation**, supply it for both planning and applying:

```bash
terraform plan -var="instance_count=2"
terraform apply -var="instance_count=2"
```

Alternatively, change the default or use a `.tfvars` file. Consistently supply the intended value on later runs so Terraform does not revert to the default.

## Design decisions: how and why

### 1. Local Docker with Terraform

I chose Terraform with local Docker containers to demonstrate provisioning and lifecycle management without requiring access to a cloud environment. The `docker_image` and `docker_container` resources express the desired infrastructure in code, allowing the deployment to be reviewed with `terraform plan` and applied consistently. This is a local container demonstration rather than a cloud VM deployment; it does not use cloud-init.

### 2. Horizontal scaling with `count`

I chose Terraform's **`count`** meta-argument because the deployment consists of identical Nginx containers that differ only in their names and host ports. A single `instance_count` variable controls how many are created. `count.index` generates a unique name (`onspring-web-0`, etc.) and a corresponding host port (`8080 + count.index`).

`for_each` would be more appropriate if the containers needed separate, stable identities or different per-instance configurations. For this quantity-based scaling requirement, `count` is simpler. The approach avoids collisions **among these managed instances**, provided the selected ports are not already occupied by other processes. Each instance remains directly accessible on its own port; this does **not** add a load balancer or automatic traffic distribution.

### 3. Configurable Nginx version

The `nginx_version` variable specifies the Nginx base-image tag instead of relying on `latest`. Terraform passes it to the Docker build through `build_args`, so the version can be changed without editing the Dockerfile or resource definition. This keeps the selection explicit and makes upgrades deliberate.

A version tag provides a chosen release but is not immutable: tags can be republished. Pinning an image by digest would provide stricter reproducibility if required.

### 4. Package HTML in a custom image

I chose a custom image rather than mounting a working-directory file into a long-running container. The Dockerfile copies `index.html` into the image's Nginx web root, so a deployed container includes the page it serves. This makes the image a self-contained deployment artifact and ties content changes to an intentional rebuild.

The `docker_image.nginx` resource tracks SHA-256 hashes of **both** `index.html` and `Dockerfile` using `triggers`. A change to either file causes Terraform to plan an image rebuild.

### 5. Recreate containers instead of updating them in place

I chose **recreation** when HTML changes, rather than editing the contents of existing running containers. Two mechanisms make the behavior explicit:

1. `docker_image.nginx.triggers` detects an HTML or Dockerfile change and rebuilds the image so the new content is packaged.
2. `terraform_data.html_version.triggers_replace` records a SHA-256 hash of `index.html`. When that hash changes, Terraform plans to replace the tracking resource, and `docker_container.web` uses `lifecycle.replace_triggered_by` to explicitly replace all container instances.

The two checks have distinct responsibilities: **image rebuild** and **container replacement**. The image ID dependency can also lead to container replacement when the image changes, but the lifecycle rule makes the intended HTML-change behavior explicit for this exercise.

**Tradeoff:** Recreating containers can temporarily interrupt service. This project does not implement rolling replacement or load balancing. An in-place alternative, such as a bind mount, could update static HTML without replacing containers, but mounted content changes would not by themselves constitute a Terraform-managed deployment.

## Testing the update workflow

The configuration was tested using a **temporary, harmless `index.html`** while awaiting clarification about the supplied challenge attachment.

1. Provisioned three Nginx containers using `terraform apply`; verified host ports `8080`, `8081`, and `8082`.
2. Confirmed the custom image served the temporary `index.html` rather than the default Nginx welcome page.
3. Changed the test page content from **Test Page Version 2** to **Test Page Version 3**.
4. Ran `terraform plan`; it showed **5 to add, 0 to change, 5 to destroy**, consistent with replacement of one image, one `terraform_data` resource, and three containers.
5. Applied the changes and verified that **all three ports displayed Test Page Version 3**.

To repeat the test, update the safe local `index.html`, save it, run `terraform plan`, inspect the proposed replacements, and then run `terraform apply`. Verify the HTTP response using a browser at each exposed port.

The successful test demonstrates the complete image-rebuild and container-recreation path for HTML changes. The Dockerfile hash also provides a rebuild trigger for Dockerfile changes, although a separate Dockerfile-change test is not documented here.

## Replacing the temporary HTML

The challenge-provided HTML attachment was flagged by antivirus software. **It has not been used in this deployment pending clarification from Onspring.** Once a safe, verified copy is available, replace the temporary `index.html` and repeat `terraform plan` / `terraform apply`; the same content-change workflow is designed to rebuild the image and recreate the containers.

If the supplied page depends on additional local JavaScript, CSS, images, or other assets, those assets must also be included in the image build. As written, the Dockerfile and file hash triggers cover `index.html` and the Dockerfile, not arbitrary additional assets.

## Cleanup

To remove the Terraform-managed containers and image resources:

```bash
terraform destroy
```

Review and approve the destroy plan. The `keep_locally = false` setting permits Terraform to remove the managed custom image from local storage when destroyed.

## References

- [Terraform Docker provider: `docker_image` resource](https://registry.terraform.io/providers/kreuzwerker/docker/latest/docs/resources/image)
- [Terraform: `terraform_data` resource](https://developer.hashicorp.com/terraform/language/resources/terraform-data)
- [Terraform: lifecycle meta-argument](https://developer.hashicorp.com/terraform/language/meta-arguments/lifecycle)
- [Docker: Nginx official image usage](https://github.com/docker-library/docs/blob/master/nginx/content.md)
