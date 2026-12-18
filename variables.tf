variable "instance_count" {
  description = "Number of Nginx containers to deploy"
  type        = number
  default     = 3
}

variable "nginx_version" {
  description = "Nginx Docker image version to deploy"
  type        = string
  default     = "1.30.9-alpine"
}
