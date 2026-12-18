# Configure the Docker provider allowing version updates within the 4.x release series.
terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 4.0"
    }
  }
}

# Configure the Docker connection. Terraform will use the provider's default Docker connection settings.
provider "docker" {}

/*
Build a custom Nginx image using a configurable version to support
version pinning. Include the HTML content and rebuild the image
when the HTML or Dockerfile changes.
*/
resource "docker_image" "nginx" {
  name         = "onspring-nginx:${var.nginx_version}"
  keep_locally = false

  build {
    context = path.module
    tag     = ["onspring-nginx:${var.nginx_version}"]

    build_args = {
      NGINX_VERSION = var.nginx_version
    }
  }

  triggers = {
    html_hash       = filesha256("${path.module}/index.html")
    dockerfile_hash = filesha256("${path.module}/Dockerfile")
  }
}

/*
Track changes to index.html using a SHA-256 hash to trigger
container replacement when the HTML content changes.
*/
resource "terraform_data" "html_version" {
  triggers_replace = filesha256("${path.module}/index.html")
}

/*
Create Nginx containers using a configurable instance count to support horizontal
scaling. Each container uses the same Docker image and is assigned a unique name
and host port to avoid collisions. Containers are replaced when changes to the
HTML content are detected through the terraform_data resource.
*/
resource "docker_container" "web" {
  count = var.instance_count

  name  = "onspring-web-${count.index}"
  image = docker_image.nginx.image_id

  ports {
    internal = 80
    external = 8080 + count.index
    protocol = "tcp"
  }

  must_run = true

  lifecycle {
    replace_triggered_by = [
      terraform_data.html_version
    ]
  }
}
